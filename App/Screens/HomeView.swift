import SwiftUI
import CommentaryCore

struct HomeView: View {
    @State private var games: [(folder: GameFolder, record: GameRecord, status: GameStatus)] = []
    @State private var showSetup = false
    @State private var play: PlaySession?
    @State private var review: ReviewTarget?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { showSetup = true } label: {
                        Label("New Game", systemImage: "plus.circle.fill").font(.title3.bold())
                    }
                }
                Section("Saved games") {
                    if games.isEmpty { Text("No games yet.").foregroundStyle(.secondary) }
                    ForEach(games, id: \.folder.url) { game in
                        Button { review = ReviewTarget(folder: game.folder) } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text("\(game.record.setup.teamName(.a)) vs \(game.record.setup.teamName(.b))").bold()
                                    Text("\(game.record.setup.date.formatted(date: .abbreviated, time: .shortened)) · \(game.record.setup.mode.rawValue)")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(game.status == .ready ? "Ready" : "Needs video")
                                    .font(.caption.bold())
                                    .padding(6)
                                    .background(game.status == .ready ? Color.green.opacity(0.25) : Color.orange.opacity(0.25),
                                                in: Capsule())
                            }
                        }
                        .foregroundStyle(.primary)
                    }
                }
            }
            .navigationTitle("CommentaryV")
        }
        .onAppear(perform: reload)
        .sheet(isPresented: $showSetup) {
            SetupView { setup in
                showSetup = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { play = PlaySession(setup: setup) }
            }
        }
        .fullScreenCover(item: $play) { session in
            PlayView(setup: session.setup) { folder in
                play = nil
                reload()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { review = ReviewTarget(folder: folder) }
            }
        }
        .fullScreenCover(item: $review, onDismiss: reload) { target in
            ReviewView(folder: target.folder)
        }
    }

    private func reload() {
        let store = Storage.store
        games = ((try? store.listGames()) ?? []).compactMap { folder in
            guard let record = try? store.load(folder) else { return nil }
            return (folder, record, store.status(folder))
        }
    }
}
