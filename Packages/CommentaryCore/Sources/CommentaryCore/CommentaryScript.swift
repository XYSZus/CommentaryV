import Foundation

public enum CommentaryEvent: String, Codable, CaseIterable, Sendable {
    case gameStart, serve, rallyCall, dinkBattle, speedUp, netPlay, rallyMilestone
    case rallyEndWinner, rallyEndNeutral, betweenPoints, gameEnd
}

public enum Intensity: Int, Codable, CaseIterable, Sendable { case low = 1, medium, high }

public struct CommentaryLine: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var text: String
    public var start: TimeInterval
    public var duration: TimeInterval
    public var rallyID: Int?
    public var event: CommentaryEvent
    public var intensity: Intensity

    public init(id: UUID = UUID(), text: String, start: TimeInterval, duration: TimeInterval,
                rallyID: Int? = nil, event: CommentaryEvent, intensity: Intensity) {
        self.id = id; self.text = text; self.start = start; self.duration = duration
        self.rallyID = rallyID; self.event = event; self.intensity = intensity
    }
}

public struct CommentaryScript: Codable, Equatable, Sendable {
    public var voiceStyle: VoiceStyle
    public var lines: [CommentaryLine]

    public init(voiceStyle: VoiceStyle, lines: [CommentaryLine]) {
        self.voiceStyle = voiceStyle; self.lines = lines
    }

    /// Drops lines starting at or after `duration`; trims a line that runs past it.
    public func clamped(toDuration duration: TimeInterval) -> CommentaryScript {
        var kept: [CommentaryLine] = []
        for var line in lines where line.start < duration {
            line.duration = min(line.duration, duration - line.start)
            kept.append(line)
        }
        return CommentaryScript(voiceStyle: voiceStyle, lines: kept)
    }
}

/// Frames of silence to write so a line starts at `lineStart`; 0 if already past it.
public func silenceFramesNeeded(lineStart: TimeInterval, framesWritten: Int64, sampleRate: Double) -> Int64 {
    max(0, Int64((lineStart * sampleRate).rounded()) - framesWritten)
}
