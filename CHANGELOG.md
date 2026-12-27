# Changelog

All notable changes to Jerox are listed here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added
- Settings → Mouse: replace the pointer with a dot and a 3D companion (rabbit, cat, penguin or block miner) that runs after it, taps it when you click (both hands on right-click, a jump on middle-click), and falls asleep when you stop.

### Fixed
- Jerox no longer freezes at launch while macOS asks for permission to the screenshot folder.

## [0.1.1]

### Added
- First-run onboarding: one page per job (history, rewrite, dictate, read the screen) and a permissions page with live status. Debug builds can reopen it from Settings → Advanced → Developer.
- Versioned releases: `scripts/release.sh` builds a `.dmg` and a `.pkg` installer; pushing a `v*` tag publishes a GitHub Release.
- Settings shows the app version and build number.
- Sparkle 2 in-app updates from GitHub Releases (Check for Updates…, Settings → Advanced). Settings and the clipboard list are resizable.

### Fixed
- Rewrite shortcut now says to turn on Accessibility instead of doing nothing; the Screen Recording message says a restart is needed.
- Sparkle's Swift Package embed phase resolved to the wrong build product and failed every build (`error: The file “Sparkle” couldn’t be opened`). Vendored `Sparkle.xcframework` under `Vendor/` instead, the same way `whisper.xcframework` is already embedded.

## [0.1.0]

### Added
- Clipboard history at the cursor, with pins, search, and paste as plain text.
- Rewrite in place with built-in and custom prompts (Apple Intelligence or your own key).
- Dictation with Apple Speech or downloadable Whisper models that run offline.
- Read text off the screen.
