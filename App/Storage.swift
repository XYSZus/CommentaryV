import Foundation
import CommentaryCore

enum Storage {
    static let store: GameStore = {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return GameStore(root: docs.appendingPathComponent("Games", isDirectory: true))
    }()
}

struct ReviewTarget: Identifiable {
    let folder: GameFolder
    var id: URL { folder.url }
}

struct PlaySession: Identifiable {
    let id = UUID()
    let setup: GameSetup
}
