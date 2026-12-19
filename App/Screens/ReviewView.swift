import SwiftUI
import AVKit
import CommentaryCore

struct ReviewView: View {
    let folder: GameFolder
    @Environment(\.dismiss) private var dismiss
    @State private var record: GameRecord?
    @State private var player = AVPlayer()
    @State private var status: GameStatus = .needsExport
    @State private var exporting = false
    @State private var exportProgress = 0.0
    @State private var message: String?

    private var scores: [Score] {
        guard let record else { return [] }
        return ScoreEngine.replay(record.setup, winners: record.rallies.map(\.winner))
    }

    var body: some View {
        NavigationStack {
            if let record {
                List {
                    Section {
                        VideoPlayer(player: player).frame(height: 220).listRowInsets(EdgeInsets())
                        HStack {
                            Text("\(record.setup.teamName(.a)) vs \(record.setup.teamName(.b))").bold()
                            Spacer()
                            if let last = scores.last { Text(last.display(mode: record.setup.mode)).monospacedDigit() }
                        }
                    }
                    Section("Rallies") {
                        if record.rallies.isEmpty { Text("No rallies were marked.").foregroundStyle(.secondary) }
                        ForEach(Array(record.rallies.enumerated()), id: \.element.id) { index, rally in
                            HStack {
                                Button { play(from: rally.start) } label: { Image(systemName: "play.fill") }
                                    .buttonStyle(.borderless)
                                Text("#\(rally.id)").bold()
                                Text(winnerText(rally, record.setup)).foregroundStyle(.secondary)
                                Spacer()
                                Button("A") { correct(index, .a) }.buttonStyle(.bordered).tint(rally.winner == .a ? .blue : .gray)
                                Button("B") { correct(index, .b) }.buttonStyle(.bordered).tint(rally.winner == .b ? .blue : .gray)
                            }
                        }
                    }
                    Section("Finished video") {
                        if exporting {
                            ProgressView(value: exportProgress)
                        } else {
                            Button(status == .ready ? "Make video again" : "Make video") { Task { await makeVideo() } }
                            if status == .ready {
                                Button("Save to Photos") { Task { await savePhotos() } }
                            }
                        }
                        Text(status == .ready ? "Ready" : "Needs video").font(.caption).foregroundStyle(.secondary)
                    }
                    if let message { Section { Text(message) } }
                }
                .navigationTitle("Review")
                .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Done") { dismiss() } } }
            } else {
                ProgressView().task { load() }
            }
        }
    }

    private func load() {
        record = try? Storage.store.load(folder)
        status = Storage.store.status(folder)
        player.replaceCurrentItem(with: AVPlayerItem(url: status == .ready ? folder.finishedVideo : folder.cleanVideo))
    }

    private func play(from start: TimeInterval) {
        player.seek(to: CMTime(seconds: start, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        player.play()
    }

    private func winnerText(_ rally: Rally, _ setup: GameSetup) -> String {
        guard let w = rally.winner else { return "not marked" }
        return setup.teamName(w) + (rally.correctedWinner != nil ? " (fixed)" : "")
    }

    private func correct(_ index: Int, _ side: TeamSide) {
        guard var r = record else { return }
        r.rallies[index].correctedWinner = side
        record = r                       // scores are recomputed from every rally
        try? Storage.store.save(r, to: folder)
    }

    private func makeVideo() async {
        exporting = true; exportProgress = 0; message = nil
        do {
            _ = try await FinishedVideoExporter.export(folder: folder) { p in
                Task { @MainActor in exportProgress = p }
            }
            status = Storage.store.status(folder)
            player.replaceCurrentItem(with: AVPlayerItem(url: folder.finishedVideo))
        } catch { message = error.localizedDescription }
        exporting = false
    }

    private func savePhotos() async {
        do { try await FinishedVideoExporter.saveToPhotos(folder.finishedVideo); message = "Saved to Photos." }
        catch { message = error.localizedDescription }
    }
}
