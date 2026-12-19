import AVFoundation
import CommentaryCore

/// Keeps the audio input on the iPhone's built-in mic, whatever else is connected.
@MainActor
final class AudioRouting: ObservableObject {
    @Published private(set) var usingBuiltInMic = false
    private var observers: [NSObjectProtocol] = []

    func activate() throws {
        let session = AVAudioSession.sharedInstance()
        // No .allowBluetooth: that would switch Bluetooth earbuds to the low-quality HFP mode.
        try session.setCategory(.playAndRecord, mode: .default, options: [.allowBluetoothA2DP, .defaultToSpeaker])
        try session.setActive(true)
        applyPreferredInput()
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        for name in [AVAudioSession.routeChangeNotification, AVAudioSession.interruptionNotification] {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                if note.name == AVAudioSession.interruptionNotification,
                   let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                   AVAudioSession.InterruptionType(rawValue: raw) == .began { return }
                Task { @MainActor in self?.applyPreferredInput() }
            }
            observers.append(token)
        }
    }

    func deactivate() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func applyPreferredInput() {
        let session = AVAudioSession.sharedInstance()
        let inputs = session.availableInputs ?? []
        let ports = inputs.map { InputPort(uid: $0.uid, kind: Self.kind($0.portType)) }
        if let pick = preferredInput(from: ports), let desc = inputs.first(where: { $0.uid == pick.uid }) {
            try? session.setPreferredInput(desc)
        }
        usingBuiltInMic = session.currentRoute.inputs.contains { $0.portType == .builtInMic }
    }

    private static func kind(_ type: AVAudioSession.Port) -> InputPortKind {
        switch type {
        case .builtInMic: return .builtInMic
        case .bluetoothHFP: return .bluetoothHFP
        case .headsetMic: return .headsetMic
        case .usbAudio: return .usb
        default: return .other
        }
    }
}
