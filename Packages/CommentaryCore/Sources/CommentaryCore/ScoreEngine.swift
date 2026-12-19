import Foundation

public struct Score: Equatable, Sendable {
    public var a: Int
    public var b: Int
    public var serving: TeamSide
    public var serverNumber: Int
    public var winner: TeamSide?

    public init(a: Int, b: Int, serving: TeamSide, serverNumber: Int, winner: TeamSide?) {
        self.a = a; self.b = b; self.serving = serving
        self.serverNumber = serverNumber; self.winner = winner
    }

    func points(_ side: TeamSide) -> Int { side == .a ? a : b }

    /// Serving team's score first. Doubles adds the server number (1 or 2); singles has none.
    public func display(mode: MatchMode) -> String {
        let s = points(serving), r = points(serving.other)
        return mode == .doubles ? "\(s)–\(r)–\(serverNumber)" : "\(s)–\(r)"
    }
}

public enum ScoreEngine {
    /// Score after each rally. `nil` winner leaves the score unchanged; rallies after the game is won change nothing.
    public static func replay(_ setup: GameSetup, winners: [TeamSide?], pointsToWin: Int = 11) -> [Score] {
        let doubles = setup.mode == .doubles
        var state = Score(a: 0, b: 0, serving: setup.firstServer, serverNumber: doubles ? 2 : 1, winner: nil)
        var out: [Score] = []
        for w in winners {
            if state.winner == nil, let w {
                if w == state.serving {
                    if w == .a { state.a += 1 } else { state.b += 1 }
                    let mine = state.points(w), theirs = state.points(w.other)
                    if mine >= pointsToWin && mine - theirs >= 2 { state.winner = w }
                } else if doubles && state.serverNumber == 1 {
                    state.serverNumber = 2
                } else {
                    state.serving = state.serving.other
                    state.serverNumber = 1
                }
            }
            out.append(state)
        }
        return out
    }
}
