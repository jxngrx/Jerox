# Changelog

All notable changes to Jerox are listed here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added
- Settings → Mouse: replace the pointer with a dot and a 3D companion (rabbit, cat, penguin or block miner) that runs after it, taps it when you click (both hands on right-click, a jump on middle-click), and falls asleep when you stop.

- Settings → Features: tools are now small downloads (images, PDFs, screen & QR, media, text, developer, color, resources, finance, and the engines for offline speech and rewriting). A feature works as soon as it is downloaded, without a restart. If you already use an offline model, its engine is fetched at the first launch.
- The full-screen player shows the original cover from Apple's music catalogue instead of the small one apps provide.
- Settings → Models → Jerox AI Proxy (off by default): rewrite and circle to ask without your own key, through a Cloudflare Worker you deploy from `worker/`.
- Settings → Notch → Tabs: choose which tabs the open notch shows.

### Changed
- The app download is much smaller: features moved out and debug symbols are stripped.
- The open notch starts with Jerox, Media, AI, Tray and Clipboard, a dashboard without to-dos, water and plant, and three buttons in its header. Everything else can be switched back on.
- Less work in the background: a sleeping cursor companion is drawn 4 times a second, AI session logs are read only when they change, volume changes are reported by macOS instead of polled, and processor numbers are sampled less while the notch is closed.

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
