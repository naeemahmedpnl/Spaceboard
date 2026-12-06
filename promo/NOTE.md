# Spaceboard reel: notes

`spaceboard-reel-sound.mp4`: 20 s, 1080×1920, 30 fps, H.264, with AAC stereo sound at 48 kHz. `spaceboard-reel.mp4` is the same picture with no sound. The source is `index.html`, which can be edited.

## The idea
The whole film is one Space Map board, the same tiles the app draws, and it changes in a single continuous shot. It opens on one tile, "Xcode 47.8 GB", magnified until it fills the screen. The camera pulls back to show the full board. Real project files land on the things they use. Safe items get marked and go into one orange "Move to Trash" button, and the drive's free space goes up. What is left over then reflows into the Spaceboard mark: tiles plus one dashed empty slot. The logo appears because of what happened before it. A competitor could not use this film: it is built from Spaceboard's own map, labels, button and mark.

## Beats (frames at 30 fps)
| frames | role | what it buys | picture |
|---|---|---|---|
| 0–66 | hook | the viewer recognises the pain | Xcode tile at full width, "Where did my disk go?" |
| 66–170 | turn | the cause is their dev tools | pull back to 7 groups, which split into 24 real items; "Your dev tools left it here." |
| 170–330 | proof | it is smart, not a blind cleaner | `build.gradle` → NDK 26.3, `Podfile` → CocoaPods specs repo, `.nvmrc` → Node v20.19.4 each land and get "In use" (camera pushes in on each one); the newest iOS runtime is kept; Safe / Re-download / Review labels cascade over the rest |
| 330–510 | payoff | it is safe and it works | 9 items get checkmarks, the button counts up to 43.04 GB, the cursor presses it, the tiles fly in and leave dashed outlines, a menu-bar item counts 107.9 → 150.9 GB; "Everything goes to the Trash, and you can put it back." |
| 510–600 | cta | the name | the remaining tiles reflow into the BoardMark, then "Spaceboard" and "Clean up what your dev tools left behind." |

## What is real and what is illustrative
- **Real:**
  - Every size and name comes from this Mac's read-only scan (SelfCheck, 6 Dec 2026): iOS runtimes 8.71 / 8.49 / 8.07 GB, Pixel 9 8.95 GB, NDK 29.0 / 26.3, Gradle caches 5.38 / 4.48 GB, Chrome 9.1 / 4.27 / 3.04 GB, specs repo 5.94 GB, npm 3.85 GB, Node v20.19.4 1.28 GB, editors 1.69 / 0.92 / 0.42 GB.
  - Free space 107.9 GB is real. 150.9 GB is that number plus the 43.04 GB marked, so it is what cleaning those items would give. I did not actually clean anything.
  - The colours (Theme.swift), the BoardMark geometry, the safety labels and the "Move to Trash" action are all from the app.
- **Illustrative:**
  - The "Other … files" tiles are each group's remainder. The film's grouping (Browsers, Packages, Editors) is simplified from the app's sidebar.
  - The project files that land on tiles are the kinds of files Spaceboard really reads (build.gradle, Podfile, .nvmrc). They are not taken from a specific project. No project names appear.
  - The UI is rebuilt in HTML from the app's tokens. It is not a screen capture.
- Font: SF Pro Rounded / SF Mono, copied from `/System/Library/Fonts` into `fonts/`. Apple's licence allows these fonts for Apple-platform UI. **Check this before using the ad publicly, or switch to a font with a clear licence (for example Inter, which is in `runtime/fonts`).**

## Checks (numbers from the scripts)
- `look.py` **did not run** because numpy and Pillow are not installed, and ffmpeg is missing too. I did not install anything. Instead, `tools/frames.mjs` (Chrome DevTools) dumps every frame and `tools/encode.swift` (AVFoundation) encodes the MP4 and prints these checks:
  - **G0:** 600 frames, 20.0 s, writer status completed. Spotlight reads 1080×1920, H.264, 20 s.
  - **G2:** flat frames (luma sd < 4): 0, longest run 0.
  - **G3:** end hold 17 frames = 0.57 s. That is under 1.4 s, and just under 0.6 s, so the film ends while still slightly in motion. The final shot (frames 510–600) is 3.0 s, which is 15% of the film.
  - Longest unchanged run anywhere: 17 frames (the end). Frame-to-frame change median 0.70, IQR 0.18–2.98. These are mean absolute luma on 0–255, **not** look.py's motion band, so they are not comparable to it.
- **G5** (`lint.mjs`): **PASS.** One WARN: C5 mono micro-label on the `Podfile` chip while it shrinks in flight. It is a real file name, used as the object of the beat. An earlier version FAILED C6 because the button and the menu bar were full-width bars at the bottom. Both were narrowed.
- `Motion.selfTest`: ok, 24 samples, 293 elements, 0 mismatches.
- **G1 (by eye):** the hook tile and the proof push-ins are readable: tile labels are about 0.03–0.05 H once the camera magnifies them. At full-board scale (2–5.5 s and 11–17 s) the item names are small (about 1.4% H). Those moments read as a pattern of colours plus the caption, not as text.
- **G4 (by eye):** one board throughout. During the payoff, the button and then the menu-bar item are the only second object, and each is clearly secondary.

## One sentence per sampled frame (final render)
- 0.3 s: magnified blue Xcode tile, "47.8 GB", with the question typing in on top.
- 3 s: the camera pulls back, and the Android, Gradle, Browsers and Packages group tiles come in.
- 4.3 s: the board is split into item tiles under "Your dev tools left it here."
- 6.7 s: zoomed in on the Android area as `build.gradle` flies toward NDK 26.3.
- 7.9 s: the CocoaPods specs repo gets "In use" with a white outline.
- 10 s: the full board with Safe / Re-download / Review labels.
- 12.2 s: orange checkmarks on 9 tiles, the orange button reads "Move 43.04 GB to Trash", and the cursor arrives.
- 14 s: tiles shrink into the button and leave dashed outlines.
- 15.7 s: the menu-bar item with the drive icon counts up past 140 GB.
- 17.7 s: five tiles and one dashed slot settle into the mark.
- 19.97 s: the mark, "Spaceboard" and the line, centred on the dark canvas.

## Sound
`tools/sound.swift` synthesizes the whole soundtrack: no samples, no paid service, nothing downloaded. Each sound sits on a frame from the film's `window.__events`.
- **Music:** 112.5 bpm, so one beat is exactly 16 frames.
  - The chords run F → Dm → Bb → C, one every 4 beats, with a warm pad and a bass that ducks when the kick hits.
  - The intro (0–2 s) has a soft pulse and one tick per word of the question. The beat drops in at the pull-out (frame 64).
- **Silence before the hits:**
  - The beat stops at frame 400, so the press at 404 lands in near-silence: −30 dB around a −20 dB click.
  - The beat stops again at 500, and a riser builds into the mark at frame 546. The chord resolves on F exactly when the logo lands.
- **Sound effects:**
  - Ticks on the tile cascade and on the labels; a "tok" plus a high bell for each file that lands as "In use".
  - The checkmarks climb a pentatonic scale.
  - The press is a click and a release. The tiles are pulled into the button with a whoosh and land on a low thump.
  - The counter ticks, then a three-note bell plays at 150.9 GB.
- **Levels (from the script):** peak −1.0 dBFS, RMS −13.3 dBFS. RMS by 0.2 s window: intro −17 to −26, main section −10 to −16, final hit −7.
  - This is RMS, not LUFS. With no `look.py` there is no true-peak or LUFS figure. Expect roughly −12 to −13 LUFS, slightly louder than the −14 that platforms normalise to.
- **Not heard by me:** I checked levels and placement with numbers only. Listen to it once before posting.

## Still to improve
- Item names at full-board scale are small for a phone. A version with fewer, bigger tiles (only the 12 largest) would read better.
- The reflow at 17.2–17.6 s looks briefly busy while the other tiles leave.
- To use `look.py` (the official gates), ffmpeg and numpy/Pillow have to be installed first.

## Re-render
```bash
cp /System/Library/Fonts/SFNSRounded.ttf /System/Library/Fonts/SFNSMono.ttf fonts/   # not in git: Apple fonts may not be redistributed
node tools/frames.mjs "$PWD/index.html" "$PWD/frames" 30      # Node 22+ (needs a global WebSocket)
swift tools/encode.swift frames spaceboard-reel.mp4 30
swiftc -O tools/sound.swift -o /tmp/sbsound && /tmp/sbsound audio/mix.wav
afconvert -f m4af -d aac -b 256000 audio/mix.wav audio/mix.m4a
swift tools/mux.swift spaceboard-reel.mp4 audio/mix.m4a spaceboard-reel-sound.mp4
```
