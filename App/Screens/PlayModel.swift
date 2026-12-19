import AVFoundation
import SwiftUI
import CommentaryCore

enum PlayError: LocalizedError {
    case permissionDenied
    var errorDescription: String? { "CommentaryV needs camera and microphone access." }
}

@MainActor
final class PlayModel: ObservableObject {
    @Published var rallies: [Rally] = []
    @Published var score: Score?
    @Published var lastLine = ""
    @Published var elapsed: TimeInterval = 0
    @Published var isRecording = false
    @Published var errorMessage: String?

    let camera = CameraRecorder()
    let audio = AudioRouting()
    private let store = Storage.store
    private var speaker: CommentarySpeaker?
    private var folder: GameFolder?
    private var setup: GameSetup?
    private var startHost: CFTimeInterval = 0
    private var timer: Timer?
    var onInterrupted: (() -> Void)?

    init() {
        camera.onInterrupted = { [weak self] in
            Task { @MainActor in
                guard let self, self.isRecording else { return }
                self.onInterrupted?()
            }
        }
    }

    static func requestPermissions() async -> Bool {
        let video = await AVCaptureDevice.requestAccess(for: .video)
        let mic = await AVCaptureDevice.requestAccess(for: .audio)
        return video && mic
    }

    func prepare(lens: Lens) {
        do {
            try audio.activate()
            try camera.configure(lens: lens)
            camera.startRunning()
        } catch { errorMessage = error.localizedDescription }
    }

    func changeLens(_ lens: Lens) {
        guard !isRecording else { return }
        do { try camera.configure(lens: lens) } catch { errorMessage = error.localizedDescription }
    }

    func start(setup: GameSetup) async throws {
        guard await Self.requestPermissions() else { throw PlayError.permissionDenied }
        self.setup = setup
        let folder = try store.createGame(setup)
        self.folder = folder
        try audio.activate()
        let bank = try PhraseBank.loadDefault()
        let speaker = CommentarySpeaker(bank: bank, style: setup.voiceStyle)
        self.speaker = speaker
        startHost = try camera.startRecording(to: folder.cleanVideo)
        try speaker.begin(recordingStartHostTime: startHost, audioURL: folder.commentaryAudio)
        isRecording = true
        UIApplication.shared.isIdleTimerDisabled = true
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.elapsed = CACurrentMediaTime() - self.startHost
                if let text = self.speaker?.lastLineText { self.lastLine = text }
            }
        }
        say(.gameStart, .medium, team: nil)
    }

    func rallyStarted() {
        guard isRecording, rallies.last.map({ $0.end != nil }) ?? true else { return }
        rallies.append(Rally(id: rallies.count + 1, start: now()))
    }

    func pointTo(_ side: TeamSide) {
        guard isRecording, let setup else { return }
        if rallies.last?.end != nil || rallies.isEmpty { rallyStarted() }
        let i = rallies.count - 1
        rallies[i].end = now()
        rallies[i].guessedWinner = side
        rallies[i].confidence = 1
        score = ScoreEngine.replay(setup, winners: rallies.map(\.winner)).last
        say(.rallyEndWinner, .high, team: setup.teamName(side))
        if score?.winner != nil { Task { await sayGameEnd() } }
    }

    func stop() async throws -> GameFolder {
        timer?.invalidate(); timer = nil
        isRecording = false
        UIApplication.shared.isIdleTimerDisabled = false
        guard let folder, let setup else { throw CameraError.notRecording }
        let duration = try await camera.stopRecording()
        _ = try speaker?.finish(scriptURL: folder.script, recordingDuration: duration)
        let record = GameRecord(setup: setup, rallies: rallies, recordingDuration: duration)
        try store.save(record, to: folder)
        camera.stopRunning()
        audio.deactivate()
        return folder
    }

    private func now() -> TimeInterval { CACurrentMediaTime() - startHost }

    private func say(_ event: CommentaryEvent, _ intensity: Intensity, team: String?) {
        speaker?.say(event: event, intensity: intensity, rallyID: rallies.last?.id, player: nil, team: team)
        if let text = speaker?.lastLineText { lastLine = text }
    }

    private func sayGameEnd() async {
        for _ in 0..<10 {
            if speaker?.isSpeaking == false { say(.gameEnd, .high, team: nil); return }
            try? await Task.sleep(for: .seconds(1))
        }
    }
}
