import Testing
@testable import CommentaryCore

@Test func coreVersionIsSet() {
    #expect(!CommentaryCore.version.isEmpty)
}
