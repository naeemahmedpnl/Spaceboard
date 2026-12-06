# Spaceboard

A desktop app that finds the disk space your developer tools left behind (old Xcode simulators and runtimes, Android SDK parts, Gradle caches, Flutter and Node versions, package caches, browser and editor caches) and helps you clean it safely.

- It reads your projects (gradle-wrapper, `ndkVersion`, `.fvmrc`, `.nvmrc`, Podfile …) to learn which versions you still use, and marks those **In use**.
- Each item has a label: **Safe**, **Re-download**, **Review** or **Manual**. At first only Safe items are marked.
- Cleaning moves files to the Trash, and History can put them back.
- Tools: Space Map (treemap), Duplicates, Browser Profiles, menu bar item.

Built with Flutter for macOS first, with Windows and Linux support in the same code. The first SwiftUI version is kept on the [`swiftui`](https://github.com/naeemahmedpnl/Spaceboard/tree/swiftui) branch.

## Promo reel

<a href="https://github.com/naeemahmedpnl/Spaceboard/releases/tag/promo-reel-v1"><img src="docs/reel-preview.gif" width="300" alt="Spaceboard promo reel: the Space Map board clears up and turns into the Spaceboard logo"></a>

A silent preview. Click it for the full 20 s video, with sound: [spaceboard-reel-sound.mp4](https://github.com/naeemahmedpnl/Spaceboard/releases/download/promo-reel-v1/spaceboard-reel-sound.mp4) (or the [silent version](https://github.com/naeemahmedpnl/Spaceboard/releases/download/promo-reel-v1/spaceboard-reel.mp4)).

## Build and run

Requires Flutter 3.38 or later (Dart 3.10+). macOS builds need Xcode.

```bash
flutter pub get
flutter run -d macos                 # run while developing
flutter build macos --release        # build/macos/Build/Products/Release/Spaceboard.app
flutter test                         # unit tests for the scanning and cleaning logic
dart run tool/scan_cli.dart          # read-only scan report in the terminal
```

Windows (`flutter build windows`) and Linux (`flutter build linux`) must be built on those systems.

## Project layout

| Folder | What's in it |
|---|---|
| `lib/core/` | Pure Dart, shared by every OS: the scan engine, recipes (one per kind of leftover), project parsers, cleaner, history and keep rules, Space Map, duplicates, browser profiles. No Flutter imports, so it is easy to test. |
| `lib/core/recipes/` | What Spaceboard looks for. Each recipe says which OS it runs on and where to look on each one. Add a feature here. |
| `lib/platform/native.dart` | The few things that need the OS: the Trash, free space, running apps, folder picker, Finder/Explorer, the menu bar. One class per OS. |
| `macos/Runner/MainFlutterWindow.swift` | The macOS side of the `spaceboard/native` channel (Trash, disk, menu bar item, folder picker). |
| `lib/ui/` | The screens: sidebar, Overview, group lists with details, Review, History, Space Map, Duplicates, Browser Profiles, Settings, first-run setup. |
| `test/` | Unit tests that build a fake home folder in a temp folder. |

### Adding a recipe

1. Make a `Recipe` (or a `PathRecipe` for fixed folders) in `lib/core/recipes/`.
2. Give it a safety label, the paths for each OS, and the "what it is / when you clean it" text.
3. Add it to `ScanEngine.allRecipes` in `lib/core/scan_engine.dart`.
4. Add a test in `test/core_test.dart` that puts fake files in a temp home and checks the result.

## Distribution

- **Direct download (macOS):** the app runs outside the App Sandbox (`macos/Runner/*.entitlements`) because it measures and cleans caches across the home folder. Sign it with a Developer ID certificate and notarize it, then ship a DMG.
- **Mac App Store:** needs the App Sandbox, which only allows folders the user picks. That would be a smaller "lite" version.
- **Before publishing:** change the bundle id `com.example.spaceboard.desktop` in `macos/Runner/Configs/AppInfo.xcconfig` to your own reverse-domain id.
- Windows: no Full Disk Access step; items go to the Recycle Bin (restored from there, not from History). Linux: items go to the Trash with `gio trash`. Neither has a tray item yet.

## Reel source

`promo/` holds the 20 s vertical ad: `index.html` (the animation), `tools/` (frame dump, encoder, sound synth, mux) and `NOTE.md` (how it was made and how to re-render it). The rendered videos are in the [Promo reel v1 release](https://github.com/naeemahmedpnl/Spaceboard/releases/tag/promo-reel-v1). `promo/tools/gif.swift` makes the README preview.
