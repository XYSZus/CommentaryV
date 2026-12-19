import SwiftUI
import CommentaryCore

struct PlayView: View {
    let setup: GameSetup
    var onFinished: (GameFolder) -> Void
    @StateObject private var model = PlayModel()
    @State private var lens: Lens = .wide
    @State private var stopping = false

    var body: some View {
        PlayContent(model: model, setup: setup, lens: $lens, stopping: $stopping, onFinished: onFinished)
            .task { model.prepare(lens: lens) }
    }
}

private struct PlayContent: View {
    @ObservedObject var model: PlayModel
    @ObservedObject var audio: AudioRouting
    let setup: GameSetup
    @Binding var lens: Lens
    @Binding var stopping: Bool
    var onFinished: (GameFolder) -> Void

    init(model: PlayModel, setup: GameSetup, lens: Binding<Lens>, stopping: Binding<Bool>,
         onFinished: @escaping (GameFolder) -> Void) {
        self.model = model; self.audio = model.audio; self.setup = setup
        self._lens = lens; self._stopping = stopping; self.onFinished = onFinished
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            CameraPreview(session: model.camera.previewSession).ignoresSafeArea()
            VStack {
                HStack(alignment: .top) {
                    if model.isRecording {
                        Label(timeString(model.elapsed), systemImage: "record.circle.fill")
                            .foregroundStyle(.red).bold()
                    }
                    Spacer()
                    if audio.usingBuiltInMic {
                        Label("iPhone mic", systemImage: "mic.fill").foregroundStyle(.white)
                    } else {
                        Label("Not using iPhone mic", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                    }
                    Spacer()
                    if let score = model.score {
                        Text(score.display(mode: setup.mode)).font(.title2.monospacedDigit().bold())
                    }
                }
                .padding(10).background(.black.opacity(0.45))
                Spacer()
                if !model.lastLine.isEmpty {
                    Text("“\(model.lastLine)”").font(.headline).padding(8)
                        .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 10))
                }
                controls
            }
            .foregroundStyle(.white)
        }
        .alert("Problem", isPresented: Binding(get: { model.errorMessage != nil },
                                               set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK") {}
        } message: { Text(model.errorMessage ?? "") }
        .onAppear { model.onInterrupted = { Task { await stop() } } }
    }

    @ViewBuilder private var controls: some View {
        HStack(spacing: 12) {
            Picker("Lens", selection: $lens) {
                ForEach(Lens.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented).frame(width: 190)
            .disabled(model.isRecording)
            .onChange(of: lens) { _, new in model.changeLens(new) }
            Spacer()
            if model.isRecording {
                Button("Rally start") { model.rallyStarted() }
                Button("Point \(setup.teamName(.a))") { model.pointTo(.a) }
                Button("Point \(setup.teamName(.b))") { model.pointTo(.b) }
                Button("Stop", role: .destructive) { Task { await stop() } }.disabled(stopping)
            } else {
                Button("Start recording") {
                    Task {
                        do { try await model.start(setup: setup) }
                        catch { model.errorMessage = error.localizedDescription }
                    }
                }
            }
        }
        .buttonStyle(.borderedProminent)
        .padding(10).background(.black.opacity(0.45))
    }

    private func stop() async {
        guard !stopping else { return }
        stopping = true
        do { onFinished(try await model.stop()) }
        catch { model.errorMessage = error.localizedDescription; stopping = false }
    }

    private func timeString(_ t: TimeInterval) -> String {
        String(format: "%02d:%02d", Int(t) / 60, Int(t) % 60)
    }
}
