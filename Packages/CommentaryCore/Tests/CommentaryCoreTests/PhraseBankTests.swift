import Testing
import Foundation
@testable import CommentaryCore

func phrase(_ id: String, _ text: String, _ event: CommentaryEvent, enabled: Bool) -> Phrase {
    Phrase(id: id, event: event, intensity: .high, style: .hype, text: text, enabled: enabled)
}

@Test func candidatesSkipDisabledAndUnfillableSlots() {
    let bank = PhraseBank(version: 1, phrases: [
        phrase("p1", "{team} takes it!", .rallyEndWinner, enabled: true),
        phrase("p2", "{player} with the put-away!", .rallyEndWinner, enabled: true),
        phrase("p3", "Off!", .rallyEndWinner, enabled: false)])
    let ids = bank.candidates(event: .rallyEndWinner, intensity: .high, style: .hype,
                              hasPlayer: false, hasTeam: true).map(\.id)
    #expect(ids == ["p1"])
}

@Test func fillReplacesSlots() {
    #expect(PhraseBank.fill("{team} takes it!", player: nil, team: "Alex & Ben") == "Alex & Ben takes it!")
}

@Test func defaultBankDecodes() throws {
    let bank = try PhraseBank.loadDefault()
    for event in [CommentaryEvent.gameStart, .rallyEndWinner, .rallyEndNeutral, .gameEnd] {
        for style in VoiceStyle.allCases {
            #expect(bank.phrases.contains { $0.event == event && $0.style == style && $0.enabled })
        }
    }
}

@Test func defaultBankNeverMentionsScoreNumbers() throws {
    let bank = try PhraseBank.loadDefault()
    #expect(bank.phrases.allSatisfy { !$0.text.contains(where: \.isNumber) })
}
