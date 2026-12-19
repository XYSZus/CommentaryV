import Foundation

public struct Phrase: Codable, Equatable, Sendable {
    public var id: String
    public var event: CommentaryEvent
    public var intensity: Intensity
    public var style: VoiceStyle
    public var text: String
    public var enabled: Bool

    public init(id: String, event: CommentaryEvent, intensity: Intensity, style: VoiceStyle,
                text: String, enabled: Bool = true) {
        self.id = id; self.event = event; self.intensity = intensity
        self.style = style; self.text = text; self.enabled = enabled
    }
}

public struct PhraseBank: Codable, Equatable, Sendable {
    public var version: Int
    public var phrases: [Phrase]

    public init(version: Int, phrases: [Phrase]) { self.version = version; self.phrases = phrases }

    public func candidates(event: CommentaryEvent, intensity: Intensity, style: VoiceStyle,
                           hasPlayer: Bool, hasTeam: Bool) -> [Phrase] {
        phrases.filter { p in
            p.enabled && p.event == event && p.intensity == intensity && p.style == style
                && (hasPlayer || !p.text.contains("{player}"))
                && (hasTeam || !p.text.contains("{team}"))
        }
    }

    public static func fill(_ text: String, player: String?, team: String?) -> String {
        text.replacingOccurrences(of: "{player}", with: player ?? "")
            .replacingOccurrences(of: "{team}", with: team ?? "")
    }

    /// The starter bank shipped inside the package.
    public static func loadDefault() throws -> PhraseBank {
        guard let url = Bundle.module.url(forResource: "phrasebank.default", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode(PhraseBank.self, from: Data(contentsOf: url))
    }
}
