# CommentaryV — Plan 1: Foundation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A sideloadable iPhone app that records a pickleball game (chosen lens, 1080p60, iPhone mic only), speaks simple commentary when the user marks rallies by hand, saves each game as separate files, and lets the user fix rally winners and make a finished video with commentary mixed in.

**Architecture:** Pure game logic (models, scoring, commentary script, phrase bank, file layout, mic choice) lives in a Swift package `CommentaryCore` with unit tests that run on GitHub's macOS runner. A thin SwiftUI iOS app uses AVFoundation for camera, audio session, speech and export. The Xcode project is generated from `project.yml` by XcodeGen on the runner, so no Mac is ever needed locally; the workflow outputs an unsigned `.ipa` the user installs with Sideloadly.

**Tech Stack:** Swift 6, SwiftUI, AVFoundation, Photos, Swift Testing, XcodeGen, GitHub Actions (`macos-26`, Xcode 26), Sideloadly (Windows).

**Spec:** `docs/superpowers/specs/2026-12-19-commentaryv-design.md`

## Roadmap (one plan per stage; later plans are written when the previous stage passes its court test)

| Plan | Stage (spec §7) |
|---|---|
| **1 (this)** | Foundation |
| 2 | Framing guidance: court detection / corner tapping, best-lens choice, move-the-phone instructions, camera-moved warning |
| 3 | Sound: pop detection, loudness calibration, rally start/end |
| 4 | Vision: pose tracking inside court, pop + swing matching, other-court filtering |
| 5 | Commentary: full phrase bank (400–600 lines), intensity, voice styles, timing, no-repeat |
| 6 | Scoring: winner guess with confidence |
| 7 | Editing: per-game commentary editing + re-make video; phrase bank editor, export/import |
| 8 | Pre-recorded video mode |
| 9 | Sharing: settings default, whole game, selected segments, highlight clip |
| 10 | Story mode export |

## Global Constraints

- Target device iPhone 17 Pro Max; deployment target iOS 26.0; landscape only during play.
- No network use anywhere in the app.
- Audio **input is always the iPhone built-in microphone**, even when Bluetooth earbuds/speaker are connected; output follows the connected route; Bluetooth output uses A2DP, never HFP (spec §5 Audio routing).
- Recording default **1080p 60 fps** (spec §5 Recording).
- Each game is a folder of separate files: clean video, commentary script, commentary audio, game data, finished video (spec §5 Recording and saved files).
- Commentary **never reads the score aloud**; English only; voices are AVSpeechSynthesizer built-in.
- Rally winner is announced only when confident (hand-marked rallies count as confident).
- App stays foreground with idle timer disabled during play.
- Build: unsigned `.ipa` from GitHub Actions; public repo; bundle id `app.commentaryv.CommentaryV` (Sideloadly re-signs it).
- Scoring (my call, spec silent): traditional side-out scoring, game to 11, win by 2; doubles starts at 0–0–2.

## Review Focus

1. **Bluetooth earbuds connect or disconnect mid-recording** → input must stay (or return to) the built-in mic, recording keeps going. Test: `preferredInputPicksBuiltInEvenWithBluetooth` (Task 4) + court checklist item (Task 8).
2. **Correcting an early rally's winner** → every later score must be recomputed under side-out rules, not just that one rally. Test: `correctingEarlyRallyRecomputesLaterScores` (Task 3).
3. **App interrupted mid-game** (phone call, lock, app backgrounded) → recording stops cleanly, files saved, game opens in review as "needs export". Test: `loadsGameWithoutFinishedVideoAsNeedsExport` (Task 2) + manual check (Task 8).
4. **Commentary line still speaking when recording stops** → finished video must not exceed the clean video length, last line trimmed. Test: `clampedDropsAndTrimsLinesPastDuration` (Task 4).
5. **Camera, microphone or Photos permission denied** → clear message with a button to Settings, no crash, no silent empty recording. Manual check (Task 8).

---

### Task 1: Repository, build pipeline and installable empty app

**Files:**
- Create: `.gitignore` (ignore `*.xcodeproj`, `build/`, `.build/`, `*.ipa`)
- Create: `project.yml`
- Create: `App/CommentaryVApp.swift`, `App/Info.plist`
- Create: `Packages/CommentaryCore/Package.swift`
- Create: `Packages/CommentaryCore/Sources/CommentaryCore/CommentaryCore.swift`
- Test: `Packages/CommentaryCore/Tests/CommentaryCoreTests/SmokeTests.swift`
- Create: `.github/workflows/build.yml`
- Create: `docs/INSTALL.md`

**Interfaces:**
- Produces: package product `CommentaryCore` (library), linked by app target `CommentaryV`; `CommentaryCore.version: String`.

- [ ] **Step 1: Ask the user before any outward step.** `git init`, creating the public GitHub repo and pushing each need the user's explicit OK (user's CLAUDE.md).

- [ ] **Step 2: Write the smoke test**

```swift
import Testing
@testable import CommentaryCore

@Test func coreVersionIsSet() {
    #expect(!CommentaryCore.version.isEmpty)
}
```

- [ ] **Step 3: Create `Package.swift`** (swift-tools-version 6.0, platforms iOS 26 / macOS 15, one library + test target) and `public enum CommentaryCore { public static let version = "0.1.0" }`.

- [ ] **Step 4: Create `project.yml`** — one iOS application target `CommentaryV`, sources `App/`, local package dependency `Packages/CommentaryCore`, deployment target 26.0, bundle id `app.commentaryv.CommentaryV`, `INFOPLIST_FILE: App/Info.plist`, supported orientations landscape left/right, `UIRequiresFullScreen: YES`.

- [ ] **Step 5: `Info.plist` usage strings** (exact copy):
  - `NSCameraUsageDescription`: "CommentaryV films your game to follow the rallies."
  - `NSMicrophoneUsageDescription`: "CommentaryV listens to paddle hits and records court sound."
  - `NSPhotoLibraryAddUsageDescription`: "CommentaryV saves your game videos to Photos."

- [ ] **Step 6: `CommentaryVApp.swift`** — SwiftUI `@main` app showing a placeholder "CommentaryV" title and `CommentaryCore.version`.

- [ ] **Step 7: Workflow `.github/workflows/build.yml`** on push and `workflow_dispatch`, `runs-on: macos-26`, two jobs:
  - `core-tests`: `swift test --package-path Packages/CommentaryCore`
  - `ipa` (needs `core-tests`):
    ```bash
    brew install xcodegen
    xcodegen generate
    xcodebuild -project CommentaryV.xcodeproj -scheme CommentaryV -sdk iphoneos \
      -configuration Release -derivedDataPath build \
      CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
    mkdir Payload && cp -R build/Build/Products/Release-iphoneos/CommentaryV.app Payload/
    zip -qr CommentaryV.ipa Payload
    ```
    then `actions/upload-artifact` with `CommentaryV.ipa`.
  If `macos-26` is not available, use the newest `macos-*` image whose Xcode supports iOS 26 SDK, and select it with `sudo xcode-select`.

- [ ] **Step 8: `docs/INSTALL.md`** — for the user, plain steps: download the `CommentaryV.ipa` artifact from the GitHub Actions run; install Sideloadly + iTunes/iCloud (non-Store versions) on Windows; connect iPhone by cable; drag the ipa into Sideloadly, sign in with Apple ID, Start; on iPhone enable Developer Mode (Settings → Privacy & Security) and trust the profile (Settings → General → VPN & Device Management); reinstall every 7 days.

- [ ] **Step 9: Commit, push, verify.** Expected: both jobs green; artifact `CommentaryV.ipa` present.

- [ ] **Step 10: User installs the ipa with Sideloadly.** Expected: app opens on the iPhone and shows "CommentaryV 0.1.0".

---

### Task 2: Game models and game folder storage

**Files:**
- Create: `Packages/CommentaryCore/Sources/CommentaryCore/Models.swift`
- Create: `Packages/CommentaryCore/Sources/CommentaryCore/GameStore.swift`
- Test: `Packages/CommentaryCore/Tests/CommentaryCoreTests/GameStoreTests.swift`

**Interfaces:**
- Produces:
  - `enum TeamSide: String, Codable { case a, b }` with `var other: TeamSide`
  - `enum MatchMode: String, Codable { case singles, doubles }`
  - `enum VoiceStyle: String, Codable, CaseIterable { case hype, calm }`
  - `struct Player: Codable, Equatable { var name: String }`
  - `struct GameSetup: Codable, Equatable { var mode: MatchMode; var teamA: [Player]; var teamB: [Player]; var firstServer: TeamSide; var voiceStyle: VoiceStyle; var date: Date }` with `func teamName(_ side: TeamSide) -> String` (names joined with " & ", fallback "Team A"/"Team B")
  - `struct Rally: Codable, Identifiable, Equatable { var id: Int; var start: TimeInterval; var end: TimeInterval?; var guessedWinner: TeamSide?; var confidence: Double; var correctedWinner: TeamSide?; var winner: TeamSide? { correctedWinner ?? guessedWinner } }`
  - `struct GameRecord: Codable, Equatable { var setup: GameSetup; var rallies: [Rally]; var recordingDuration: TimeInterval }`
  - `struct GameFolder { let url: URL; var cleanVideo, script, commentaryAudio, gameData, finishedVideo: URL }` — file names `clean.mov`, `script.json`, `commentary.caf`, `game.json`, `finished.mp4`
  - `enum GameStatus: Equatable { case needsExport, ready }`
  - `final class GameStore { init(root: URL); func createGame(_ setup: GameSetup) throws -> GameFolder; func save(_ record: GameRecord, to folder: GameFolder) throws; func load(_ folder: GameFolder) throws -> GameRecord; func status(_ folder: GameFolder) -> GameStatus; func listGames() throws -> [GameFolder] }` — folder name `yyyyMMdd-HHmmss`, newest first.

- [ ] **Step 1: Write the failing tests** (temp directory root)

```swift
@Test func saveThenLoadRoundTrips() throws {
    let store = GameStore(root: tempDir())
    let folder = try store.createGame(sampleSetup())
    let record = GameRecord(setup: sampleSetup(),
        rallies: [Rally(id: 1, start: 2, end: 9, guessedWinner: .a, confidence: 1, correctedWinner: nil)],
        recordingDuration: 60)
    try store.save(record, to: folder)
    #expect(try store.load(folder) == record)
}

@Test func loadsGameWithoutFinishedVideoAsNeedsExport() throws {
    let store = GameStore(root: tempDir())
    let folder = try store.createGame(sampleSetup())
    try store.save(GameRecord(setup: sampleSetup(), rallies: [], recordingDuration: 5), to: folder)
    #expect(store.status(folder) == .needsExport)
    FileManager.default.createFile(atPath: folder.finishedVideo.path, contents: Data([0]))
    #expect(store.status(folder) == .ready)
}

@Test func listGamesNewestFirst() throws { /* create two games with dates 1 min apart; expect newer first */ }

@Test func teamNameFallsBackWhenNoNames() {
    var s = sampleSetup(); s.teamB = []
    #expect(s.teamName(.b) == "Team B")
    #expect(sampleSetup().teamName(.a) == "Alex & Ben")
}
```

- [ ] **Step 2: Run** `swift test --package-path Packages/CommentaryCore` (CI). Expected: FAIL, types not defined.
- [ ] **Step 3: Implement** `Models.swift` and `GameStore.swift` per Interfaces; JSON with `.iso8601` dates, pretty-printed; `save` writes atomically.
- [ ] **Step 4: Run tests.** Expected: PASS.
- [ ] **Step 5: Commit** `add game models and game folder storage`.

---

### Task 3: Score engine (side-out scoring)

**Files:**
- Create: `Packages/CommentaryCore/Sources/CommentaryCore/ScoreEngine.swift`
- Test: `Packages/CommentaryCore/Tests/CommentaryCoreTests/ScoreEngineTests.swift`

**Interfaces:**
- Consumes: `GameSetup`, `TeamSide`, `MatchMode` (Task 2)
- Produces:
  - `struct Score: Equatable { var a: Int; var b: Int; var serving: TeamSide; var serverNumber: Int; var winner: TeamSide? }` with `var display: String` → doubles `"<serving score>–<receiving score>–<serverNumber>"`, singles `"<serving>–<receiving>"`
  - `enum ScoreEngine { static func replay(_ setup: GameSetup, winners: [TeamSide?], pointsToWin: Int = 11) -> [Score] }` — returns the score **after** each rally (same count as `winners`); a `nil` winner (unmarked rally) leaves the score unchanged; rallies after the game is won leave it unchanged.

- [ ] **Step 1: Write the failing tests**

```swift
@Test func doublesStartsAtServerTwo() {
    let s = ScoreEngine.replay(doubles(first: .a), winners: [])
    #expect(s.isEmpty)
    #expect(ScoreEngine.replay(doubles(first: .a), winners: [.a]).last == Score(a: 1, b: 0, serving: .a, serverNumber: 2, winner: nil))
}

@Test func doublesSideOutSequence() {
    let s = ScoreEngine.replay(doubles(first: .a), winners: [.a, .b, .b, .a, .a])
    #expect(s.map(\.display) == ["1–0–2", "0–1–1", "1–1–1", "1–1–2", "1–1–1"])
}

@Test func singlesLosingServeSidesOutImmediately() {
    let s = ScoreEngine.replay(singles(first: .a), winners: [.a, .b, .b])
    #expect(s.map(\.display) == ["1–0", "0–1", "1–1"])
}

@Test func gameEndsOnlyWhenWinningByTwo() {
    // pointsToWin 3 keeps the sequence short; same rule as 11.
    let w: [TeamSide?] = [.a, .a, .b, .b, .b, .a, .a, .a, .a, .b]
    let s = ScoreEngine.replay(doubles(first: .a), winners: w, pointsToWin: 3)
    #expect(s[6].display == "2–2–1")          // side out back to A, 2–2
    #expect(s[7].display == "3–2–1" && s[7].winner == nil)   // 3–2 is not enough
    #expect(s[8].display == "4–2–1" && s[8].winner == .a)    // 4–2 wins
    #expect(s[9] == s[8])                      // rallies after the end change nothing
}

@Test func correctingEarlyRallyRecomputesLaterScores() {
    let before = ScoreEngine.replay(doubles(first: .a), winners: [.a, .a, .b, .a])
    let after  = ScoreEngine.replay(doubles(first: .a), winners: [.b, .a, .b, .a])
    #expect(before.map(\.display) == ["1–0–2", "2–0–2", "0–2–1", "0–2–2"])
    #expect(after.map(\.display)  == ["0–0–1", "0–0–2", "1–0–2", "0–1–1"])
}

@Test func unmarkedRallyLeavesScore() {
    #expect(ScoreEngine.replay(doubles(first: .a), winners: [.a, nil]).map(\.display) == ["1–0–2", "1–0–2"])
}
```

How the expected values follow: doubles starts with A serving at 0–0–2. A rally won by the serving team scores a point; a rally lost by server 1 passes the serve to server 2; a rally lost by server 2 is a side out to the other team's server 1. `display` always puts the serving team's score first. Singles has no server number; losing the serve is an immediate side out.

- [ ] **Step 2: Run tests.** Expected: FAIL.
- [ ] **Step 3: Implement** `ScoreEngine.replay` as a fold over `winners`.
- [ ] **Step 4: Run tests.** Expected: PASS.
- [ ] **Step 5: Commit** `add side-out score engine`.

---

### Task 4: Commentary script, starter phrase bank, mic choice

**Files:**
- Create: `Packages/CommentaryCore/Sources/CommentaryCore/CommentaryScript.swift`
- Create: `Packages/CommentaryCore/Sources/CommentaryCore/PhraseBank.swift`
- Create: `Packages/CommentaryCore/Sources/CommentaryCore/InputChoice.swift`
- Create: `App/Resources/phrasebank.default.json`
- Test: `Packages/CommentaryCore/Tests/CommentaryCoreTests/CommentaryScriptTests.swift`, `PhraseBankTests.swift`, `InputChoiceTests.swift`

**Interfaces:**
- Consumes: `VoiceStyle`, `TeamSide` (Task 2)
- Produces:
  - `enum CommentaryEvent: String, Codable, CaseIterable { case gameStart, serve, rallyCall, dinkBattle, speedUp, netPlay, rallyMilestone, rallyEndWinner, rallyEndNeutral, betweenPoints, gameEnd }`
  - `enum Intensity: Int, Codable, CaseIterable { case low = 1, medium, high }`
  - `struct CommentaryLine: Codable, Identifiable, Equatable { var id: UUID; var text: String; var start: TimeInterval; var duration: TimeInterval; var rallyID: Int?; var event: CommentaryEvent; var intensity: Intensity }`
  - `struct CommentaryScript: Codable, Equatable { var voiceStyle: VoiceStyle; var lines: [CommentaryLine]; func clamped(toDuration: TimeInterval) -> CommentaryScript }` — drops lines with `start >= duration`, trims `duration` of a line that runs past the end.
  - `struct Phrase: Codable, Equatable { var id: String; var event: CommentaryEvent; var intensity: Intensity; var style: VoiceStyle; var text: String; var enabled: Bool }` — text may contain `{player}` and `{team}`.
  - `struct PhraseBank: Codable { var version: Int; var phrases: [Phrase]; func candidates(event: CommentaryEvent, intensity: Intensity, style: VoiceStyle, hasPlayer: Bool, hasTeam: Bool) -> [Phrase]; static func fill(_ text: String, player: String?, team: String?) -> String }` — candidates exclude disabled phrases and phrases whose slot has no value.
  - `enum InputPortKind { case builtInMic, bluetoothHFP, headsetMic, usb, other }`, `struct InputPort: Equatable { var uid: String; var kind: InputPortKind }`, `func preferredInput(from ports: [InputPort]) -> InputPort?` — always the built-in mic, `nil` if absent.
  - `func silenceFramesNeeded(lineStart: TimeInterval, framesWritten: Int64, sampleRate: Double) -> Int64` — frames of silence to pad the commentary track so a line starts at `lineStart`; `0` if already past.

- [ ] **Step 1: Write the failing tests**

```swift
@Test func clampedDropsAndTrimsLinesPastDuration() {
    let s = script(lines: [(start: 10, dur: 2), (start: 59, dur: 3), (start: 61, dur: 1)])
    let c = s.clamped(toDuration: 60)
    #expect(c.lines.count == 2)
    #expect(c.lines[1].duration == 1)
}

@Test func candidatesSkipDisabledAndUnfillableSlots() {
    let bank = PhraseBank(version: 1, phrases: [
        phrase("p1", "{team} takes it!", .rallyEndWinner, enabled: true),
        phrase("p2", "{player} with the put-away!", .rallyEndWinner, enabled: true),
        phrase("p3", "Off!", .rallyEndWinner, enabled: false)])
    let ids = bank.candidates(event: .rallyEndWinner, intensity: .high, style: .hype, hasPlayer: false, hasTeam: true).map(\.id)
    #expect(ids == ["p1"])
}

@Test func fillReplacesSlots() {
    #expect(PhraseBank.fill("{team} takes it!", player: nil, team: "Alex & Ben") == "Alex & Ben takes it!")
}

@Test func defaultBankDecodes() throws { /* decode App/Resources/phrasebank.default.json copied as a test resource; expect ≥ 1 phrase for each of gameStart, rallyEndWinner, rallyEndNeutral, gameEnd in both styles */ }

@Test func preferredInputPicksBuiltInEvenWithBluetooth() {
    let ports = [InputPort(uid: "bt", kind: .bluetoothHFP), InputPort(uid: "mic", kind: .builtInMic)]
    #expect(preferredInput(from: ports)?.uid == "mic")
    #expect(preferredInput(from: [InputPort(uid: "bt", kind: .bluetoothHFP)]) == nil)
}

@Test func silencePadding() {
    #expect(silenceFramesNeeded(lineStart: 2, framesWritten: 44_100, sampleRate: 44_100) == 44_100)
    #expect(silenceFramesNeeded(lineStart: 0.5, framesWritten: 44_100, sampleRate: 44_100) == 0)
}
```

- [ ] **Step 2: Run tests.** Expected: FAIL.
- [ ] **Step 3: Implement** the three source files per Interfaces.
- [ ] **Step 4: Write `phrasebank.default.json`** — a **starter** bank only (the full 400–600 lines are Plan 5): ~8 lines per style for `gameStart`, `rallyEndWinner` (with `{team}`), `rallyEndNeutral`, `gameEnd`; original lines in pro broadcast style; no score numbers in any line. Add it to the test target as a resource too (path in `Package.swift` resources or a copy under `Tests/.../Resources`).
- [ ] **Step 5: Run tests.** Expected: PASS.
- [ ] **Step 6: Commit** `add commentary script, starter phrase bank, mic choice`.

---

### Task 5: Audio session and camera recorder (app layer)

**Files:**
- Create: `App/Capture/AudioRouting.swift`
- Create: `App/Capture/CameraRecorder.swift`

**Interfaces:**
- Consumes: `preferredInput(from:)`, `InputPort` (Task 4); `GameFolder.cleanVideo` (Task 2)
- Produces:
  - `@MainActor final class AudioRouting: ObservableObject { @Published private(set) var usingBuiltInMic: Bool; func activate() throws; func deactivate() }`
    - Category `.playAndRecord`, mode `.default`, options `[.allowBluetoothA2DP, .defaultToSpeaker]` — **not** `.allowBluetooth` (that enables HFP).
    - Map `AVAudioSession.availableInputs` to `InputPort`, `setPreferredInput` to the result of `preferredInput(from:)`.
    - Re-apply on `AVAudioSession.routeChangeNotification` and after `interruptionNotification` ends; update `usingBuiltInMic` from `currentRoute.inputs`.
  - `enum Lens: String, CaseIterable { case ultraWide = "0.5×", wide = "1×", telephoto = "Tele" }`
  - `final class CameraRecorder: NSObject, ObservableObject { @Published var lens: Lens; var previewSession: AVCaptureSession { get }; func configure(lens: Lens) throws; func startRecording(to url: URL) throws -> CFTimeInterval /* host time of first frame, for alignment */; func stopRecording() async throws -> TimeInterval /* duration */ }`
    - `captureSession.automaticallyConfiguresApplicationAudioSession = false` so `AudioRouting` stays in charge.
    - Video format 1920×1080 at 60 fps on the chosen lens's `AVCaptureDevice` (`.builtInUltraWideCamera`, `.builtInWideAngleCamera`, `.builtInTelephotoCamera`); landscape connection.
    - `AVCaptureVideoDataOutput` + `AVCaptureAudioDataOutput` → `AVAssetWriter` (HEVC video, AAC audio) writing `clean.mov`. (Data outputs, not movie file output, because Plans 3–4 analyse the same frames and samples.)
    - On `UIApplication.willResignActiveNotification`, or `AVCaptureSession.wasInterruptedNotification`, finish the writer so the file stays valid.

- [ ] **Step 1: Implement** both files per Interfaces.
- [ ] **Step 2: CI build passes** (push; `ipa` job green). Behaviour is verified on device in Task 8.
- [ ] **Step 3: Commit** `add audio routing and camera recorder`.

---

### Task 6: Live commentary speaker

**Files:**
- Create: `App/Speech/CommentarySpeaker.swift`

**Interfaces:**
- Consumes: `PhraseBank`, `CommentaryLine`, `CommentaryScript`, `silenceFramesNeeded` (Task 4); `GameFolder.commentaryAudio`, `GameFolder.script` (Task 2)
- Produces: `@MainActor final class CommentarySpeaker { init(bank: PhraseBank, style: VoiceStyle); func begin(recordingStartHostTime: CFTimeInterval, audioURL: URL) throws; func say(event: CommentaryEvent, intensity: Intensity, rallyID: Int?, player: String?, team: String?); var isSpeaking: Bool { get }; func finish(scriptURL: URL, recordingDuration: TimeInterval) throws -> CommentaryScript }`
  - Picks a random candidate; if `isSpeaking`, the new line is **skipped** (no overlap; richer queueing is Plan 5).
  - Renders speech with `AVSpeechSynthesizer.write(_:toBufferCallback:)`; English voice (`en-US`, prefer premium/enhanced if installed); hype vs calm differ by rate and pitch (hype: rate 0.55, pitch 1.15; calm: rate 0.47, pitch 0.95 — my call).
  - Each buffer is (a) scheduled on an `AVAudioEngine` player node for live playback and (b) converted with `AVAudioConverter` to 44.1 kHz mono float and appended to `commentary.caf`, after padding with `silenceFramesNeeded` so the line sits at its recording-relative time.
  - `finish` writes `script.json` using `clamped(toDuration:)`.
  - Engine output follows the current route (speaker or Bluetooth A2DP); it must not change the input.

- [ ] **Step 1: Implement** per Interfaces.
- [ ] **Step 2: CI build passes.**
- [ ] **Step 3: Commit** `add live commentary speaker that also writes the commentary track`.

---

### Task 7: Screens — home, setup, play (manual rally marking)

**Files:**
- Create: `App/Screens/HomeView.swift`, `App/Screens/SetupView.swift`, `App/Screens/PlayView.swift`, `App/Screens/CameraPreview.swift`, `App/Screens/PlayModel.swift`
- Modify: `App/CommentaryVApp.swift` (root = `HomeView`)

**Interfaces:**
- Consumes: Tasks 2–6.
- Produces: `@MainActor final class PlayModel: ObservableObject { @Published var rallies: [Rally]; @Published var score: Score?; func start(setup: GameSetup) async throws; func rallyStarted(); func pointTo(_ side: TeamSide); func stop() async throws -> GameFolder }`

Screens (spec §4–5 sketches):
- **Home**: "New Game" button; list of saved games (date, mode, team names, status badge "Needs video" / "Ready"); tap → Review (Task 8).
- **Setup**: Singles/Doubles; Team A (left) and Team B (right) name fields (1 or 2 per mode, optional); who serves first; voice Hype/Calm; START. Asks camera/mic permission here; if denied, show "CommentaryV needs camera and microphone access" with an "Open Settings" button.
- **Play** (landscape): camera preview; lens picker (0.5× / 1× / Tele, disabled while recording); 🔴 REC + timer; "🎤 iPhone mic" badge (red warning "Not using iPhone mic" if `usingBuiltInMic` is false); last spoken line; small score `display`; buttons **Rally start**, **Point A**, **Point B**, **Stop**.
  - Start: create game folder, activate audio, start recording, speaker `begin`, say `gameStart`. Idle timer disabled.
  - Point A/B: close current rally (`guessedWinner` = side, `confidence` = 1), update score via `ScoreEngine.replay`, say `rallyEndWinner` with team name. When `score.winner` is set, say `gameEnd`.
  - Stop: stop recording, speaker `finish`, save `GameRecord`, re-enable idle timer, go to Review.

- [ ] **Step 1: Implement** screens and `PlayModel`.
- [ ] **Step 2: CI build passes.**
- [ ] **Step 3: Commit** `add home, setup and play screens with manual rally marking`.

---

### Task 8: Review, finished video, and on-court verification

**Files:**
- Create: `App/Export/FinishedVideoExporter.swift`
- Create: `App/Screens/ReviewView.swift`
- Create: `docs/TEST-CHECKLIST.md`

**Interfaces:**
- Consumes: Tasks 2–7.
- Produces:
  - `enum FinishedVideoExporter { static func export(folder: GameFolder, progress: @escaping (Double) -> Void) async throws -> URL; static func saveToPhotos(_ url: URL) async throws }`
    - `AVMutableComposition`: video + court audio from `clean.mov`, commentary from `commentary.caf` at time 0; `AVMutableAudioMix` court volume 0.6, commentary 1.0 (my call); export `finished.mp4` (HEVC 1920×1080), length = clean video length.
    - Writes to a temp file first, then moves into place, so an interrupted export never leaves a half `finished.mp4` (keeps `status` honest).

Review screen (spec §6 sketch): header with mode and final score; list of rallies — number, ▶ (plays `clean.mov` from rally start), winner, **[A] [B]** to correct (sets `correctedWinner`, saves, score recomputed via `ScoreEngine.replay`); **Make video** (progress bar) → then **Save to Photos**. Status badge updates.

- [ ] **Step 1: Implement** exporter and Review screen.
- [ ] **Step 2: CI build passes; user installs the ipa.**
- [ ] **Step 3: Write `docs/TEST-CHECKLIST.md`** and run it with the user at the court. Each item: action → expected.
  1. New doubles game, phone on stand at side of net, 0.5× lens → preview shows the court; recording starts; "Here we go…"-type line plays.
  2. Mark 6 rallies with Point A/B → a line after each, score on screen matches side-out scoring, score never spoken.
  3. Connect Bluetooth earbuds mid-game → commentary moves to earbuds, badge still "🎤 iPhone mic", recording continues; disconnect → back to speaker, badge unchanged.
  4. Lock the phone mid-game, unlock → game saved, opens in Review as "Needs video", `clean.mov` plays.
  5. Stop while a line is still being spoken → finished video length equals clean video length.
  6. Review: change rally 1's winner → all later scores update.
  7. Make video → `finished.mp4` has court sound plus commentary at the right moments; Save to Photos works.
  8. Deny camera permission (fresh install) → clear message + Open Settings button, no crash.
  9. 30-minute session → phone warm but app still running; note battery used.
- [ ] **Step 4: Fix anything that fails, re-run the failed items.**
- [ ] **Step 5: Commit** `add review screen, finished video export, test checklist`.
