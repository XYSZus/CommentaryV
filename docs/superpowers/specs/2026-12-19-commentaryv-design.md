# CommentaryV — Design

Date: 2026-12-19
Status: Draft for approval

## 1. Intent

An iPhone app that watches a casual pickleball game through the phone camera and gives **live, pro-broadcast-style commentary** through the phone speaker, for fun while playing with friends. Afterwards, the user reviews the game and shares video clips with the commentary baked in.

Target device: **iPhone 17 Pro Max**. Personal use only.

### Goals
- Live spoken commentary during play, with hype and energy, sounding like a pro broadcast.
- Works fully **on-device** — no internet needed at the court.
- Supports **singles and doubles**.
- Robust to **other courts nearby** (their paddle pops must not trigger commentary).
- Records the game with commentary audio included, ready to share.
- Guesses rally winners; user corrects after the game.
- Always uses the **iPhone's built-in microphone**, even when Bluetooth earbuds or a speaker are connected.
- Can add commentary to a **pre-recorded video**, not only live games.
- Saves video and commentary as **separate files**, so a game's commentary can be edited and the video re-made afterwards.
- User can **edit the phrase bank** (the master list of lines) and **edit one game's commentary**.

### Non-goals
- Reading the score aloud (user decision).
- Cloud AI / online services.
- Android, iPad, multi-camera, live streaming.
- Exact shot-type classification every shot (e.g. naming "third-shot drop" reliably) — commentary stays accurate by being a little general.

### Anti-goals (would be a failure even if it "works")
- Commentary reacting to pops from other courts.
- Talking over itself, or obvious line repetition.
- Confidently announcing the wrong rally winner live.
- Phone overheating / dying before a normal session (~1 hour) ends.

## 2. Constraints

- User has **Windows PC only**, **no Mac**, **no paid Apple Developer account**.
- Build: **GitHub Actions macOS runners** produce an unsigned `.ipa`. Repo is **public** so build minutes are free (my call — nothing private in the code).
- Install: **Sideloadly** on Windows, signed with the user's free Apple ID.
  - App expires after **7 days** → reinstall (~2 min).
  - Free-account limits: max 3 sideloaded apps, no paid-only entitlements (none are needed: camera, microphone, Photos are all allowed).
- No simulator/Xcode locally → each test loop is ~10–15 min (push → cloud build → sideload). Design so most logic is testable without a device (unit tests run on the cloud runner).
- App must stay in the foreground with screen awake during a game (disable idle timer).

## 3. Approaches considered

| Approach | Trade-off | Decision |
|---|---|---|
| **A. Native Swift app, cloud-built on GitHub, sideloaded** | Full speed (Neural Engine, Vision, Core ML), commentary voice can be recorded into the video live. Costs: 7-day reinstall, slow test loop. | **Chosen by user** |
| B. Web app (PWA in Safari) | No install, fast iteration; but slower, hotter, no Neural Engine, voice can't be captured into the video live. | Rejected |
| C. Rented cloud Mac | Faster iteration, but monthly cost and same 7-day limit. | Rejected |

Commentary text source: **original phrase bank written by Claude** (not scraped real commentary — copyright and match-specific). User's idea of a "pre-built commentary database" is kept; on-device LLM generation is not used.

## 4. Game setup (user flow)

```
┌──────────────────────────────┐
│  New Game                    │
│  Mode:  (•) Doubles ( ) Singles
│  Team A (left):  Alex, Ben   │
│  Team B (right): Chris, Dan  │
│  Voice: [Hype ▼]             │
│  [ Check camera framing ]    │
│        [ START ]             │
└──────────────────────────────┘
```

- Mode: singles or doubles.
- Names: Team A = left side of the net on screen, Team B = right side. Names are optional (fallback "Team A"/"Team B").
- Voice style: **Hype announcer** or **Calm analyst**.

### Phone position (user decision + my proposal)
- On a stand at the **side of the court, level with the net** (user's preference), low height.
- Recommended: ~4–5 m back from the sideline, as high as the stand allows (chest height ~1.5 m helps a lot with doubles occlusion).
- Landscape orientation.

### Lens selection and framing guidance (user requirement)
The app chooses the **best lens and zoom** for the current position, and **tells the user how to move the phone** when no lens gives a good view.

- Available on 17 Pro Max: 0.5× ultra wide, 1× main, telephoto (plus digital zoom between).
- **Framing check** step:
  1. App detects the court (net and lines). If auto-detection is unsure, the user taps the 4 court corners and the net posts on screen to confirm.
  2. App picks the narrowest lens/zoom where the **whole court plus a safety margin** (players standing behind the baseline) fits. Narrower = bigger players = better tracking.
  3. If nothing fits, the app gives plain instructions, e.g.:
     - "Move back about 1 m — the left baseline is cut off."
     - "Turn the phone slightly right — the net should be in the middle."
     - "Raise the phone — near players block the far side."
     - "Tilt down — too much sky in the picture."
     - "Hold the phone level — the court is tilted."
  4. Green "Good view ✓" when ready.
- **During play**: if the view shifts (stand bumped, phone slipped), the app pauses commentary and shows/speaks a short "Camera moved — please check the view" with the same instructions.

## 5. During play

### Detection (how the app follows the game)
- **Players**: Apple Vision body-pose detection on the video. Only people **inside the court area** (from the framing step) count as players; people on other courts or walking by are ignored.
- **Hits**: a hit counts only when a **paddle pop (microphone)** and a **swing by a player on our court (camera, wrist/arm speed)** happen within ~100 ms of each other.
- **Other-court filtering** (user concern):
  - Pop + swing coincidence (main filter).
  - Loudness learning: the first rallies calibrate our court's typical pop level; much quieter pops count less.
  - Rally rhythm: our hits alternate sides of the net with a plausible tempo.
- **Rally**: start (serve), end (no hit for a few seconds / players reset), shot count, pace (soft vs hard pops + swing speed), kitchen-line play (players near the net).
- **Ball**: tracked where possible at 60 fps to help guess which side the rally ended on. Not required for hit detection.
- **Rally winner guess** with a confidence level, from: which side hit last, last ball position, player reactions/reset.

### Commentary
- **Phrase bank**: original lines in pro broadcast style, stored as a data file in the app.
  - Organized by **event × intensity (low / medium / high)**.
  - Events (initial set): game start, serve, short calls during rally, dink battle, speed-up / hard exchange, net play, long-rally milestones, rally end (confident winner), rally end (neutral), between-points banter, game end.
  - Name slots: "{player} with the put-away!", "{team} takes it!".
  - Pickleball vocabulary: kitchen, dink, drop, drive, erne, ATP, speed-up, reset, put-away.
  - Size: roughly 400–600 lines across both voice styles (builder may adjust).
- **Rules**:
  - Never talk over itself; short calls only when a gap allows, rally-end reaction always.
  - No repeat of a line used recently (recent-history window).
  - Announce the rally winner **only when confidence is high**; otherwise a neutral line.
  - Never read the score aloud.
- **Voice**: iPhone built-in offline voices (AVSpeechSynthesizer), English only (user decision).

### Audio routing (user requirement)
- **Input is always the iPhone built-in microphone**, even when Bluetooth earbuds or a Bluetooth speaker are connected.
- **Output** goes to whatever is connected (iPhone speaker, Bluetooth earbuds or speaker).
- Use the high-quality Bluetooth output mode (A2DP), not the phone-call mode (HFP): HFP would switch input to the earbuds' microphone and make the commentary sound muffled.
- Re-apply the built-in mic on every audio route change (earbuds connecting or disconnecting mid-game).
- Show a small "🎤 iPhone mic" badge on the play screen; warn if the built-in mic can't be selected.
- Expected Bluetooth output delay ~0.2 s — acceptable for commentary.
- Side benefit: with earbuds or a speaker placed away from the phone, commentary echo into the mic is much lower.

### Screen during play
```
┌──────────────────────────────┐
│  [ live camera view ]        │
│  🔴 REC   Rally: 9 shots      │
│  "What a dink battle!"       │
│  A 5 – 3 B (small)  🎤 iPhone mic  [⏸] │
└──────────────────────────────┘
```

### Recording and saved files (user requirement)
Each game is saved as a folder of separate files:
- **Clean video** — court sound only, no commentary.
- **Commentary script** — every line spoken, its start time, which rally it belongs to, its event and intensity, and voice style (data file, e.g. JSON).
- **Commentary audio** — the spoken lines as one audio track, aligned to the video.
- **Game data** — players, mode, rallies, winner guesses and corrections.
- **Finished video** — clean video + commentary mixed, made right after the game (takes a minute or two). Saving clean + commentary separately during play and mixing afterwards uses about half the storage of recording two videos live (my call).

Default 1080p 60 fps to limit heat and file size (my call); 4K optional in settings.

## 5b. Pre-recorded video mode (user requirement)

- User picks a video from Photos or Files.
- Court setup: user confirms the court corners and net posts on the first frame (lens selection does not apply). If the angle is poor, the app warns ("Far side too small — results may be rough").
- The same analysis runs on the video (pop + swing matching, rallies, winner guesses).
- Produces the same files as a live game and opens the same review screen.
- Works best with videos shot from a similar side-of-net position.

## 6. After the game

### Review screen
```
┌─────────────────────────────────┐
│ Game 1 · Doubles · 11–7         │
│ Rally 1   ▶  Team A ✓   [A][B]  │
│ Rally 2   ▶  Team B ?   [A][B]  │  ← "?" = app unsure
│ Rally 3   ▶  Team A ✓   [A][B]  │
│        [ Save & Share ]         │
└─────────────────────────────────┘
```
- Each rally: replay, guessed winner, tap to fix. Unsure rallies marked "?".
- Score recalculates after fixes (shown on screen only).

### Editing a game's commentary (user requirement)
- Per rally, the user can **change** a line's text, **delete** it, **add** a new one, or **move** its timing.
- Switch the voice style for the whole game.
- Fixing a rally winner offers to swap the rally-end line to match (e.g. "Team B takes it!").
- "Re-make video" regenerates the commentary audio from the edited script and produces a new finished video. The clean video is never changed.

### Editing the phrase bank (user requirement)
- **In the app**: browse lines by event and intensity; edit, add, turn off lines; add custom lines with name slots (nicknames, inside jokes).
- **On the PC**: export the phrase bank as a file, edit it on Windows, import it back. Import validates the file and reports any bad lines instead of failing silently.
- "Reset to default" restores the built-in bank; user's own lines are kept separately so app updates don't overwrite them.

### Sharing (user decision)
Three share options; the **default is chosen in Settings** (user requirement):
- **Highlight clip** — auto-made (1–2 min) from the best rallies (longest, most intense), with commentary.
- **Selected segments** — user picks rallies in the review screen (checkbox per rally) and can trim a segment's start/end; the app joins them into one clip.
- **Whole game** — the full finished video.

Behaviour:
- "Share" uses the default from Settings; a small "Other options" lets the user pick a different one for this game without changing the setting (my call).
- Clips are made from the finished video (with any edited commentary), saved to Photos, and opened in the iPhone share sheet.
- Settings also holds the highlight clip length (e.g. 1 / 2 / 3 min) (my call).

### Story mode export (user requirement)
A picture story of the game, readable without watching video: still frames with the commentary as captions, plus the score.

```
┌─────────────┐ ┌─────────────┐ ┌─────────────┐ ┌─────────────┐
│ GAME 1      │ │ [photo]     │ │ [photo]     │ │ FINAL       │
│ Doubles     │ │             │ │             │ │ A 11 – 7 B  │
│ Alex & Ben  │ │ "18-shot    │ │ "ERNE! Ben  │ │ Longest     │
│  vs         │ │  dink war!" │ │  ends it!"  │ │ rally: 22   │
│ Chris & Dan │ │ A 3 – 2 B   │ │ A 9 – 6 B   │ │ Rallies: 31 │
│ 19 Dec 2026 │ │ Rally 7     │ │ Rally 24    │ │ MVP rally ▶ │
└─────────────┘ └─────────────┘ └─────────────┘ └─────────────┘
   cover          moments (one per highlight rally)     summary
```

- **Cover page**: mode, team names, date (location optional).
- **Moment pages**: one per highlight rally (same rallies the highlight clip uses, or the user's selected segments). Each shows a still frame from the peak of the rally (e.g. the winning shot), the commentary line as a caption, the score at that point, and the rally number.
- **Summary page**: final score, number of rallies, longest rally, a few fun stats (e.g. most intense rally).
- Score here comes from the corrected game data. Showing the score in the story is fine; commentary still never reads it aloud.
- **Editing before export** (my call): swap the still frame (scrub within the rally), edit the caption, add/remove pages.
- **Output format** (my call): a set of portrait (9:16) images — easy to swipe in chats and post as stories — saved to Photos and sent via the share sheet. Option in Settings for a single long image or a PDF instead.
- Story mode is a fourth share option alongside highlight clip / selected segments / whole game, and can be chosen as the default in Settings.

## 7. Build order

Each stage is installed and tested at the court before the next.

1. **Foundation**: camera with lens selection, built-in-mic audio routing, voice, setup and review screens; separate-file saving (clean video, script, commentary audio) and finished-video mixing; rallies marked by hand.
2. **Framing guidance**: court detection / corner tapping, best-lens choice, move-the-phone instructions, camera-moved warning.
3. **Sound**: pop detection, loudness calibration, rally start/end from audio.
4. **Vision**: player pose tracking inside the court, pop + swing matching, other-court filtering.
5. **Commentary**: full phrase bank, intensity, voice styles, timing and no-repeat rules.
6. **Scoring**: winner guess with confidence, review-screen corrections.
7. **Editing**: per-game commentary editing + re-make video; phrase bank editor, export/import.
8. **Pre-recorded video mode**: import, court setup on first frame, offline analysis.
9. **Sharing**: share setting, whole-game share, selected segments, highlight clip generation.
10. **Story mode**: picture story export (cover, moment pages, summary), page editing, image/PDF output.

## 8. Risks and open points for the builder

- **Speaker echo**: the commentary voice is picked up by the microphone. Pop detection must ignore it (speech is not pop-shaped, but verify; consider suppressing detection of our own output).
- **Heat/battery**: continuous video + Vision + recording for ~1 hour. Process analysis on downscaled frames and at reduced rate where possible; monitor thermal state and degrade gracefully (e.g. lower analysis rate) instead of stopping.
- **Low side view occlusion** in doubles: when a player is hidden, fall back to sound + last known position.
- **Court auto-detection** may fail on worn or multi-colored courts → the corner-tapping fallback is required, not optional.
- **Testing without a device loop**: keep detection, rally logic and commentary selection in plain Swift modules with unit tests that run on the GitHub runner; use recorded sample clips/audio as test inputs.

## 9. Language
- English only (user decision).
