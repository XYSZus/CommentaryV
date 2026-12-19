import AVFoundation
import UIKit

enum Lens: String, CaseIterable, Identifiable {
    case ultraWide = "0.5×", wide = "1×", telephoto = "Tele"
    var id: String { rawValue }
    var deviceType: AVCaptureDevice.DeviceType {
        switch self {
        case .ultraWide: return .builtInUltraWideCamera
        case .wide: return .builtInWideAngleCamera
        case .telephoto: return .builtInTelephotoCamera
        }
    }
}

enum CameraError: LocalizedError {
    case lensUnavailable, notRecording
    var errorDescription: String? {
        switch self {
        case .lensUnavailable: return "This lens is not available on this iPhone."
        case .notRecording: return "Nothing is being recorded."
        }
    }
}

/// Films 1080p60 with the chosen lens and writes clean.mov (HEVC video + AAC court sound).
final class CameraRecorder: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate,
                            AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    @Published var lens: Lens = .wide
    let session = AVCaptureSession()
    var previewSession: AVCaptureSession { session }
    var onInterrupted: (() -> Void)?

    private let queue = DispatchQueue(label: "commentaryv.capture")
    private let videoOutput = AVCaptureVideoDataOutput()
    private let audioOutput = AVCaptureAudioDataOutput()
    private var configured = false

    // Touched only on `queue`.
    private var writer: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var audioInput: AVAssetWriterInput?
    private var sessionStarted = false
    private var firstPTS = CMTime.zero
    private var lastPTS = CMTime.zero

    override init() {
        super.init()
        NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification,
                                               object: nil, queue: .main) { [weak self] _ in self?.interrupted() }
        NotificationCenter.default.addObserver(forName: AVCaptureSession.wasInterruptedNotification,
                                               object: session, queue: .main) { [weak self] _ in self?.interrupted() }
    }

    private func interrupted() { onInterrupted?() }

    func configure(lens: Lens) throws {
        guard let device = AVCaptureDevice.default(lens.deviceType, for: .video, position: .back) else {
            throw CameraError.lensUnavailable
        }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.automaticallyConfiguresApplicationAudioSession = false
        session.inputs.forEach(session.removeInput)

        try device.lockForConfiguration()
        let wanted = device.formats.filter { f in
            let d = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
            return d.width == 1920 && d.height == 1080
                && f.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= 60 }
        }
        if let format = wanted.first {
            device.activeFormat = format
            device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 60)
            device.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: 60)
        }
        device.unlockForConfiguration()

        session.addInput(try AVCaptureDeviceInput(device: device))
        if let mic = AVCaptureDevice.default(for: .audio) {
            let micInput = try AVCaptureDeviceInput(device: mic)
            if session.canAddInput(micInput) { session.addInput(micInput) }
        }
        if !configured {
            videoOutput.setSampleBufferDelegate(self, queue: queue)
            videoOutput.alwaysDiscardsLateVideoFrames = false
            audioOutput.setSampleBufferDelegate(self, queue: queue)
            if session.canAddOutput(videoOutput) { session.addOutput(videoOutput) }
            if session.canAddOutput(audioOutput) { session.addOutput(audioOutput) }
            configured = true
        }
        if let connection = videoOutput.connection(with: .video), connection.isVideoRotationAngleSupported(0) {
            connection.videoRotationAngle = 0   // landscape, sensor-native
        }
        DispatchQueue.main.async { self.lens = lens }
    }

    func startRunning() { queue.async { if !self.session.isRunning { self.session.startRunning() } } }
    func stopRunning() { queue.async { if self.session.isRunning { self.session.stopRunning() } } }

    /// Returns the host time at which recording was requested (used to align commentary).
    func startRecording(to url: URL) throws -> CFTimeInterval {
        try? FileManager.default.removeItem(at: url)
        let w = try AVAssetWriter(outputURL: url, fileType: .mov)
        let v = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc, AVVideoWidthKey: 1920, AVVideoHeightKey: 1080,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 14_000_000]])
        v.expectsMediaDataInRealTime = true
        let a = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVNumberOfChannelsKey: 1,
            AVSampleRateKey: 44_100, AVEncoderBitRateKey: 96_000])
        a.expectsMediaDataInRealTime = true
        w.add(v); w.add(a)
        guard w.startWriting() else { throw w.error ?? CameraError.notRecording }
        let started = CACurrentMediaTime()
        queue.sync {
            writer = w; videoInput = v; audioInput = a
            sessionStarted = false; firstPTS = .zero; lastPTS = .zero
        }
        return started
    }

    func stopRecording() async throws -> TimeInterval {
        try await withCheckedThrowingContinuation { cont in
            queue.async {
                guard let w = self.writer, w.status == .writing else {
                    self.writer = nil
                    cont.resume(returning: self.sessionStarted ? CMTimeGetSeconds(self.lastPTS - self.firstPTS) : 0)
                    return
                }
                let duration = self.sessionStarted ? CMTimeGetSeconds(self.lastPTS - self.firstPTS) : 0
                self.videoInput?.markAsFinished()
                self.audioInput?.markAsFinished()
                self.writer = nil
                w.finishWriting {
                    if let error = w.error, w.status == .failed { cont.resume(throwing: error) }
                    else { cont.resume(returning: duration) }
                }
            }
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard let w = writer, w.status == .writing else { return }
        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        if output === videoOutput {
            if !sessionStarted {
                w.startSession(atSourceTime: pts)
                sessionStarted = true; firstPTS = pts
            }
            if let input = videoInput, input.isReadyForMoreMediaData {
                input.append(sampleBuffer); lastPTS = pts
            }
        } else if output === audioOutput, sessionStarted, pts >= firstPTS {
            if let input = audioInput, input.isReadyForMoreMediaData { input.append(sampleBuffer) }
        }
    }
}
