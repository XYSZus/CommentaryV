import AVFoundation
import CommentaryCore

/// Speaks commentary live and writes the same speech to commentary.caf, timed to the recording.
@MainActor
final class CommentarySpeaker {
    private let bank: PhraseBank
    private let style: VoiceStyle
    private let synthesizer = AVSpeechSynthesizer()
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let outFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 44_100, channels: 1, interleaved: false)!
    private var file: AVAudioFile?
    private var framesWritten: Int64 = 0
    private var recordingStart: CFTimeInterval = 0
    private var lines: [CommentaryLine] = []
    private var synthesizing = false
    private var pendingBuffers = 0
    private var configObserver: NSObjectProtocol?

    var isSpeaking: Bool { synthesizing || pendingBuffers > 0 }
    var lastLineText: String? { lines.last?.text }

    init(bank: PhraseBank, style: VoiceStyle) {
        self.bank = bank
        self.style = style
    }

    func begin(recordingStartHostTime: CFTimeInterval, audioURL: URL) throws {
        recordingStart = recordingStartHostTime
        try? FileManager.default.removeItem(at: audioURL)
        file = try AVAudioFile(forWriting: audioURL, settings: outFormat.settings,
                               commonFormat: .pcmFormatFloat32, interleaved: false)
        framesWritten = 0
        lines = []
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: outFormat)
        try engine.start()
        player.play()
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                try? self.engine.start()
                self.player.play()
            }
        }
    }

    func say(event: CommentaryEvent, intensity: Intensity, rallyID: Int?, player playerName: String?, team: String?) {
        guard !isSpeaking, file != nil else { return }
        var pool = bank.candidates(event: event, intensity: intensity, style: style,
                                   hasPlayer: playerName != nil, hasTeam: team != nil)
        if pool.isEmpty {
            for other in Intensity.allCases where pool.isEmpty {
                pool = bank.candidates(event: event, intensity: other, style: style,
                                       hasPlayer: playerName != nil, hasTeam: team != nil)
            }
        }
        guard let phrase = pool.randomElement() else { return }
        let text = PhraseBank.fill(phrase.text, player: playerName, team: team)
        let start = CACurrentMediaTime() - recordingStart
        let line = CommentaryLine(text: text, start: start, duration: 0, rallyID: rallyID,
                                  event: event, intensity: intensity)
        lines.append(line)
        render(text, lineIndex: lines.count - 1)
    }

    private func render(_ text: String, lineIndex: Int) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = Self.bestEnglishVoice()
        utterance.rate = style == .hype ? 0.55 : 0.47
        utterance.pitchMultiplier = style == .hype ? 1.15 : 0.95
        synthesizing = true
        var converter: AVAudioConverter?
        var padded = false
        let lineStart = lines[lineIndex].start
        synthesizer.write(utterance) { [weak self] buffer in
            guard let pcm = buffer as? AVAudioPCMBuffer else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if pcm.frameLength == 0 {
                        self.synthesizing = false
                        return
                    }
                    if converter == nil { converter = AVAudioConverter(from: pcm.format, to: self.outFormat) }
                    guard let converted = self.convert(pcm, with: converter) else { return }
                    if !padded {
                        padded = true
                        self.padSilence(until: lineStart)
                    }
                    try? self.file?.write(from: converted)
                    self.framesWritten += Int64(converted.frameLength)
                    self.lines[lineIndex].duration = Double(self.framesWritten) / self.outFormat.sampleRate - lineStart
                    self.pendingBuffers += 1
                    self.player.scheduleBuffer(converted) {
                        DispatchQueue.main.async { MainActor.assumeIsolated { self.pendingBuffers -= 1 } }
                    }
                }
            }
        }
    }

    private func padSilence(until lineStart: TimeInterval) {
        let needed = silenceFramesNeeded(lineStart: lineStart, framesWritten: framesWritten,
                                         sampleRate: outFormat.sampleRate)
        guard needed > 0,
              let silence = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: AVAudioFrameCount(needed)) else { return }
        silence.frameLength = AVAudioFrameCount(needed)   // zero-filled
        try? file?.write(from: silence)
        framesWritten += needed
    }

    private func convert(_ input: AVAudioPCMBuffer, with converter: AVAudioConverter?) -> AVAudioPCMBuffer? {
        guard let converter else { return nil }
        let ratio = outFormat.sampleRate / input.format.sampleRate
        let capacity = AVAudioFrameCount(Double(input.frameLength) * ratio) + 32
        guard let out = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: capacity) else { return nil }
        var supplied = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if supplied { status.pointee = .noDataNow; return nil }
            supplied = true
            status.pointee = .haveData
            return input
        }
        return error == nil && out.frameLength > 0 ? out : nil
    }

    func finish(scriptURL: URL, recordingDuration: TimeInterval) throws -> CommentaryScript {
        synthesizer.stopSpeaking(at: .immediate)
        synthesizing = false
        player.stop()
        engine.stop()
        if let configObserver { NotificationCenter.default.removeObserver(configObserver) }
        configObserver = nil
        file = nil
        let script = CommentaryScript(voiceStyle: style, lines: lines).clamped(toDuration: recordingDuration)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(script).write(to: scriptURL, options: .atomic)
        return script
    }

    private static func bestEnglishVoice() -> AVSpeechSynthesisVoice? {
        let english = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == "en-US" }
        return english.max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: "en-US")
    }
}
