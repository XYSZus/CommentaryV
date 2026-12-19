import SwiftUI
import AVFoundation
import CommentaryCore

struct SetupView: View {
    var onStart: (GameSetup) -> Void
    @State private var mode: MatchMode = .doubles
    @State private var a1 = ""
    @State private var a2 = ""
    @State private var b1 = ""
    @State private var b2 = ""
    @State private var firstServer: TeamSide = .a
    @State private var style: VoiceStyle = .hype
    @State private var denied = false

    var body: some View {
        NavigationStack {
            Form {
                Picker("Game", selection: $mode) {
                    Text("Doubles").tag(MatchMode.doubles)
                    Text("Singles").tag(MatchMode.singles)
                }.pickerStyle(.segmented)
                Section("Team A (left side)") {
                    TextField("Player 1 (optional)", text: $a1)
                    if mode == .doubles { TextField("Player 2 (optional)", text: $a2) }
                }
                Section("Team B (right side)") {
                    TextField("Player 1 (optional)", text: $b1)
                    if mode == .doubles { TextField("Player 2 (optional)", text: $b2) }
                }
                Picker("Serves first", selection: $firstServer) {
                    Text("Team A").tag(TeamSide.a)
                    Text("Team B").tag(TeamSide.b)
                }.pickerStyle(.segmented)
                Picker("Commentator", selection: $style) {
                    Text("Hype").tag(VoiceStyle.hype)
                    Text("Calm").tag(VoiceStyle.calm)
                }.pickerStyle(.segmented)
                Button("START") { Task { await start() } }
                    .font(.title3.bold())
            }
            .navigationTitle("New Game")
            .alert("CommentaryV needs camera and microphone access", isPresented: $denied) {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Turn on Camera and Microphone for CommentaryV in Settings, then try again.")
            }
        }
    }

    private func start() async {
        guard await PlayModel.requestPermissions() else { denied = true; return }
        func players(_ names: [String]) -> [Player] {
            names.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.map(Player.init)
        }
        let setup = GameSetup(mode: mode,
                              teamA: players(mode == .doubles ? [a1, a2] : [a1]),
                              teamB: players(mode == .doubles ? [b1, b2] : [b1]),
                              firstServer: firstServer, voiceStyle: style,
                              date: Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded()))
        onStart(setup)
    }
}
