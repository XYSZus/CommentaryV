import Testing
import Foundation
@testable import CommentaryCore

func script(lines: [(start: Double, dur: Double)]) -> CommentaryScript {
    CommentaryScript(voiceStyle: .hype, lines: lines.map {
        CommentaryLine(text: "x", start: $0.start, duration: $0.dur, event: .rallyCall, intensity: .medium)
    })
}

@Test func clampedDropsAndTrimsLinesPastDuration() {
    let c = script(lines: [(start: 10, dur: 2), (start: 59, dur: 3), (start: 61, dur: 1)]).clamped(toDuration: 60)
    #expect(c.lines.count == 2)
    #expect(c.lines[1].duration == 1)
}

@Test func silencePadding() {
    #expect(silenceFramesNeeded(lineStart: 2, framesWritten: 44_100, sampleRate: 44_100) == 44_100)
    #expect(silenceFramesNeeded(lineStart: 0.5, framesWritten: 44_100, sampleRate: 44_100) == 0)
}
