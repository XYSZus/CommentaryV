import Foundation

public enum InputPortKind: Sendable { case builtInMic, bluetoothHFP, headsetMic, usb, other }

public struct InputPort: Equatable, Sendable {
    public var uid: String
    public var kind: InputPortKind
    public init(uid: String, kind: InputPortKind) { self.uid = uid; self.kind = kind }
}

/// Always the iPhone's built-in microphone; nil if it is not offered.
public func preferredInput(from ports: [InputPort]) -> InputPort? {
    ports.first { $0.kind == .builtInMic }
}
