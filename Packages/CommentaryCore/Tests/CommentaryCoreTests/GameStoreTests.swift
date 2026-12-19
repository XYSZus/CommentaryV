import Testing
import Foundation
@testable import CommentaryCore

func tempDir() -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

func sampleSetup(date: Date = Date(timeIntervalSince1970: 1_800_000_000)) -> GameSetup {
    GameSetup(mode: .doubles, teamA: [Player(name: "Alex"), Player(name: "Ben")],
              teamB: [Player(name: "Cara"), Player(name: "Dan")],
              firstServer: .a, voiceStyle: .hype, date: date)
}

@Test func saveThenLoadRoundTrips() throws {
    let store = GameStore(root: tempDir())
    let folder = try store.createGame(sampleSetup())
    let record = GameRecord(setup: sampleSetup(),
        rallies: [Rally(id: 1, start: 2, end: 9, guessedWinner: .a, confidence: 1, correctedWinner: nil)],
        recordingDuration: 60)
    try store.save(record, to: folder)
    #expect(try store.load(folder) == record)
}

@Test func loadsGameWithoutFinishedVideoAsNeedsExport() throws {
    let store = GameStore(root: tempDir())
    let folder = try store.createGame(sampleSetup())
    try store.save(GameRecord(setup: sampleSetup(), rallies: [], recordingDuration: 5), to: folder)
    #expect(store.status(folder) == .needsExport)
    FileManager.default.createFile(atPath: folder.finishedVideo.path, contents: Data([0]))
    #expect(store.status(folder) == .ready)
}

@Test func listGamesNewestFirst() throws {
    let store = GameStore(root: tempDir())
    let older = sampleSetup(date: Date(timeIntervalSince1970: 1_800_000_000))
    let newer = sampleSetup(date: Date(timeIntervalSince1970: 1_800_000_060))
    let f1 = try store.createGame(older)
    try store.save(GameRecord(setup: older, rallies: [], recordingDuration: 1), to: f1)
    let f2 = try store.createGame(newer)
    try store.save(GameRecord(setup: newer, rallies: [], recordingDuration: 1), to: f2)
    #expect(try store.listGames() == [f2, f1])
}

@Test func teamNameFallsBackWhenNoNames() {
    var s = sampleSetup(); s.teamB = []
    #expect(s.teamName(.b) == "Team B")
    #expect(sampleSetup().teamName(.a) == "Alex & Ben")
}
