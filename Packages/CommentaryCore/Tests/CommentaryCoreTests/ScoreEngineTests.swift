import Testing
import Foundation
@testable import CommentaryCore

func doubles(first: TeamSide) -> GameSetup {
    var s = sampleSetup(); s.mode = .doubles; s.firstServer = first; return s
}
func singles(first: TeamSide) -> GameSetup {
    var s = sampleSetup(); s.mode = .singles; s.firstServer = first; return s
}
func shown(_ setup: GameSetup, _ winners: [TeamSide?], to: Int = 11) -> [String] {
    ScoreEngine.replay(setup, winners: winners, pointsToWin: to).map { $0.display(mode: setup.mode) }
}

@Test func doublesStartsAtServerTwo() {
    #expect(ScoreEngine.replay(doubles(first: .a), winners: []).isEmpty)
    #expect(ScoreEngine.replay(doubles(first: .a), winners: [.a]).last
            == Score(a: 1, b: 0, serving: .a, serverNumber: 2, winner: nil))
}

@Test func doublesSideOutSequence() {
    #expect(shown(doubles(first: .a), [.a, .b, .b, .a, .a]) == ["1–0–2", "0–1–1", "1–1–1", "1–1–2", "1–1–1"])
}

@Test func singlesLosingServeSidesOutImmediately() {
    #expect(shown(singles(first: .a), [.a, .b, .b]) == ["1–0", "0–1", "1–1"])
}

@Test func gameEndsOnlyWhenWinningByTwo() {
    let w: [TeamSide?] = [.a, .a, .b, .b, .b, .a, .a, .a, .a, .b]
    let setup = doubles(first: .a)
    let s = ScoreEngine.replay(setup, winners: w, pointsToWin: 3)
    #expect(s[6].display(mode: .doubles) == "2–2–1")
    #expect(s[7].display(mode: .doubles) == "3–2–1" && s[7].winner == nil)
    #expect(s[8].display(mode: .doubles) == "4–2–1" && s[8].winner == .a)
    #expect(s[9] == s[8])
}

@Test func correctingEarlyRallyRecomputesLaterScores() {
    #expect(shown(doubles(first: .a), [.a, .a, .b, .a]) == ["1–0–2", "2–0–2", "0–2–1", "0–2–2"])
    #expect(shown(doubles(first: .a), [.b, .a, .b, .a]) == ["0–0–1", "0–0–2", "1–0–2", "0–1–1"])
}

@Test func unmarkedRallyLeavesScore() {
    #expect(shown(doubles(first: .a), [.a, nil]) == ["1–0–2", "1–0–2"])
}
