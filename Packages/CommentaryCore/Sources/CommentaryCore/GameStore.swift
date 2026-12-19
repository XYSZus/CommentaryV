import Foundation

public struct GameFolder: Equatable, Sendable {
    public let url: URL
    public init(url: URL) { self.url = url }
    public var cleanVideo: URL { url.appendingPathComponent("clean.mov") }
    public var script: URL { url.appendingPathComponent("script.json") }
    public var commentaryAudio: URL { url.appendingPathComponent("commentary.caf") }
    public var gameData: URL { url.appendingPathComponent("game.json") }
    public var finishedVideo: URL { url.appendingPathComponent("finished.mp4") }
}

public enum GameStatus: Equatable, Sendable { case needsExport, ready }

public final class GameStore: Sendable {
    public let root: URL
    public init(root: URL) { self.root = root }

    private static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }

    private static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    public func createGame(_ setup: GameSetup) throws -> GameFolder {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss"
        var url = root.appendingPathComponent(f.string(from: setup.date), isDirectory: true)
        var n = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = root.appendingPathComponent("\(f.string(from: setup.date))-\(n)", isDirectory: true)
            n += 1
        }
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return GameFolder(url: url)
    }

    public func save(_ record: GameRecord, to folder: GameFolder) throws {
        let data = try Self.encoder().encode(record)
        try data.write(to: folder.gameData, options: .atomic)
    }

    public func load(_ folder: GameFolder) throws -> GameRecord {
        let data = try Data(contentsOf: folder.gameData)
        return try Self.decoder().decode(GameRecord.self, from: data)
    }

    public func status(_ folder: GameFolder) -> GameStatus {
        FileManager.default.fileExists(atPath: folder.finishedVideo.path) ? .ready : .needsExport
    }

    public func listGames() throws -> [GameFolder] {
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        let items = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        return items
            .filter { FileManager.default.fileExists(atPath: $0.appendingPathComponent("game.json").path) }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
            .map { GameFolder(url: root.appendingPathComponent($0.lastPathComponent, isDirectory: true)) }
    }
}
