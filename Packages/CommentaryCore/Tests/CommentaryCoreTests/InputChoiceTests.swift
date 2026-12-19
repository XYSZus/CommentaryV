import Testing
@testable import CommentaryCore

@Test func preferredInputPicksBuiltInEvenWithBluetooth() {
    let ports = [InputPort(uid: "bt", kind: .bluetoothHFP), InputPort(uid: "mic", kind: .builtInMic)]
    #expect(preferredInput(from: ports)?.uid == "mic")
    #expect(preferredInput(from: [InputPort(uid: "bt", kind: .bluetoothHFP)]) == nil)
}
