import Foundation

public enum TeamSide: String, Codable, Sendable {
    case a, b
    public var other: TeamSide { self == .a ? .b : .a }
}

public enum MatchMode: String, Codable, Sendable { case singles, doubles }

public enum VoiceStyle: String, Codable, CaseIterable, Sendable { case hype, calm }

public struct Player: Codable, Equatable, Sendable {
    public var name: String
    public init(name: String) { self.name = name }
}

public struct GameSetup: Codable, Equatable, Sendable {
    public var mode: MatchMode
    public var teamA: [Player]
    public var teamB: [Player]
    public var firstServer: TeamSide
    public var voiceStyle: VoiceStyle
    public var date: Date

    public init(mode: MatchMode, teamA: [Player], teamB: [Player], firstServer: TeamSide,
                voiceStyle: VoiceStyle, date: Date) {
        self.mode = mode; self.teamA = teamA; self.teamB = teamB
        self.firstServer = firstServer; self.voiceStyle = voiceStyle; self.date = date
    }

    public func teamName(_ side: TeamSide) -> String {
        let players = (side == .a ? teamA : teamB).map(\.name).filter { !$0.isEmpty }
        if players.isEmpty { return side == .a ? "Team A" : "Team B" }
        return players.joined(separator: " & ")
    }
}

public struct Rally: Codable, Identifiable, Equatable, Sendable {
    public var id: Int
    public var start: TimeInterval
    public var end: TimeInterval?
    public var guessedWinner: TeamSide?
    public var confidence: Double
    public var correctedWinner: TeamSide?
    public var winner: TeamSide? { correctedWinner ?? guessedWinner }

    public init(id: Int, start: TimeInterval, end: TimeInterval? = nil, guessedWinner: TeamSide? = nil,
                confidence: Double = 0, correctedWinner: TeamSide? = nil) {
        self.id = id; self.start = start; self.end = end
        self.guessedWinner = guessedWinner; self.confidence = confidence
        self.correctedWinner = correctedWinner
    }
}

public struct GameRecord: Codable, Equatable, Sendable {
    public var setup: GameSetup
    public var rallies: [Rally]
    public var recordingDuration: TimeInterval

    public init(setup: GameSetup, rallies: [Rally], recordingDuration: TimeInterval) {
        self.setup = setup; self.rallies = rallies; self.recordingDuration = recordingDuration
    }
}
