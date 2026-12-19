import SwiftUI
import CommentaryCore

@main
struct CommentaryVApp: App {
    var body: some Scene {
        WindowGroup {
            VStack(spacing: 8) {
                Text("CommentaryV").font(.largeTitle.bold())
                Text(CommentaryCore.version).foregroundStyle(.secondary)
            }
        }
    }
}
