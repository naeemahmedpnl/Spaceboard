# Spaceboard

A macOS app that finds the disk space your developer tools left behind (old Xcode simulators and runtimes, Android SDK parts, Gradle caches, Flutter and Node versions, package caches, browser and editor caches) and helps you clean it safely.

- It reads your projects (gradle-wrapper, `ndkVersion`, `.fvmrc`, `.nvmrc`, Podfile …) to learn which versions you still use, and marks those **In use**.
- Each item has a label: **Safe**, **Re-download**, **Review** or **Manual**. At first only Safe items are marked.
- Cleaning moves files to the Trash, and History can put them back.
- Tools: Space Map (treemap), Duplicates, Browser Profiles, menu bar extra.

## Promo reel

<a href="https://github.com/naeemahmedpnl/Spaceboard/releases/tag/promo-reel-v1"><img src="docs/reel-preview.gif" width="300" alt="Spaceboard promo reel: the Space Map board clears up and turns into the Spaceboard logo"></a>

A silent preview. Click it for the full 20 s video, with sound: [spaceboard-reel-sound.mp4](https://github.com/naeemahmedpnl/Spaceboard/releases/download/promo-reel-v1/spaceboard-reel-sound.mp4) (or the [silent version](https://github.com/naeemahmedpnl/Spaceboard/releases/download/promo-reel-v1/spaceboard-reel.mp4)).

## Build

Requires macOS 14+ and Swift 5.10+ (Xcode 15.3 or later).

```bash
scripts/build-app.sh          # builds build/Spaceboard.app (ad-hoc signed)
scripts/preview.sh            # builds and opens a copy with its own bundle id, next to an installed Spaceboard
build/Spaceboard.app/Contents/MacOS/Spaceboard --self-check   # read-only scan report in the terminal
```

## Reel source

`promo/` holds the 20 s vertical ad: `index.html` (the animation), `tools/` (frame dump, encoder, sound synth, mux) and `NOTE.md` (how it was made and how to re-render it). The rendered videos are in the [Promo reel v1 release](https://github.com/naeemahmedpnl/Spaceboard/releases/tag/promo-reel-v1). `promo/tools/gif.swift` makes the README preview.
