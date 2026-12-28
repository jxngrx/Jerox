# Changelog

All notable changes to Jerox are listed here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.3.2] - 2026-12-28

A new welcome. 0.3.1 was never published as a download, so this is the update after 0.3.0.

### Added
- A new first-run tour in the look of the website. One notch changes shape from step to step and shows the real screens: lyrics, the full-screen player, alerts, countdowns, calendar, widgets, tray, AI sessions, Studio, clipboard, rewrite, dictation, circle to ask and Face ID. Pick a pet, allow access and see your shortcuts on the way. "What's new" after an update uses the same design.
- Settings → Advanced → Welcome tour opens it again.

### Fixed
- On the first start, the permissions window no longer opens on top of the tour, and the tour waits for "hello" to finish.
- Arrow keys and Return typed in other Jerox windows no longer turn the pages of an open tour.

## [0.3.1] - 2026-12-28

The app works the same as 0.3.0. This release brings the new README and website, and a test mode for taking their pictures.

### Changed
- New README with pictures of every part of the app.
- New website in blue, black and gray: a tilted Mac swings flat as you scroll and its notch opens into the real screens. It replaces the screen recording.

### Added
- `scripts/harness.sh site <folder>` takes all pictures for the README and website from the real app with invented content.

## [0.3.0] - 2026-12-28

### Added
- Settings → Mouse: replace the pointer with a dot and a 3D companion (rabbit, cat, penguin or block miner) that runs after it, taps it when you click (both hands on right-click, a jump on middle-click), and falls asleep when you stop.

- Settings → Features: tools are now small downloads (images, PDFs, screen & QR, media, text, developer, color, resources, finance, and the engines for offline speech and rewriting). A feature works as soon as it is downloaded, without a restart. If you already use an offline model, its engine is fetched at the first launch.
- The full-screen player shows the original cover from Apple's music catalogue instead of the small one apps provide.
- Settings → Models → Jerox AI Proxy (off by default): rewrite and circle to ask without your own key, through a Cloudflare Worker you deploy from `worker/`.
- Settings → Notch is grouped into Look, Tabs, Alerts, Control and Size, with pictures to tap and a preview that follows every change.
- Settings → Notch → Tabs: choose which tabs the open notch shows.
- To-dos sync with Apple Reminders both ways, including tasks added on an iPhone. Jerox completes reminders but never deletes them.
- Lyrics button in the music tab: when there are lyrics, the notch grows sideways and follows the song. Tap a line to jump to it. The fullscreen player shows them large in the center.
- The fullscreen player also appears on the lock screen while music plays (Settings → Notch → Tabs). The password field stays free.
- Countdowns are set with scroll wheels and run as dials; a sound and a message in the notch tell when time is up. The closed notch shows the next one to end; AI sessions show there only when nothing else does.
- "hello" is written across the screen when Jerox starts (Settings → General).
- Your own widgets: a live preview, one-click questions for Claude, ChatGPT and Gemini, and four ready-made widgets. Widgets you add cannot load anything from the internet.
- Notifications of all apps appear in the notch, one by one, instead of at the top right (Settings → Notch → Alerts). Texts stay on this Mac.
- New widgets: posture, eye rest, breathing, points and day left. The widget gallery is redesigned with live previews.
- Settings → Face ID (off by default): unlock the lock screen and answer password windows, Touch ID windows, the lock of Apple apps such as Passwords, and sudo in Terminal by looking at the camera and blinking. It starts when you click the notch, or automatically. Add faces, recalibrate them, try it, or delete everything. Faces and the password stay in this Mac's Keychain.
- Coin widget: tap to toss a 3D coin, heads or tails.
- Settings → Mouse: choose a normal, circle or crosshair pointer, with or without a pet.
- Widgets can be customized: goals, times and reminders open with the slider button in the gallery or a right-click on the widget.
- The trackpad screenshot takes the whole screen under the pointer with one tap.
- Breaks for water, eyes and posture are little scenes with points, levels and a streak.

### Changed
- The app download is much smaller: features moved out and debug symbols are stripped.
- The open notch starts with Jerox, Media, AI, Tray and Clipboard, a dashboard without to-dos, water and plant, and three buttons in its header. Everything else can be switched back on.
- Less work in the background: a sleeping cursor companion is drawn 4 times a second, AI session logs are read only when they change, volume changes are reported by macOS instead of polled, and processor numbers are sampled less while the notch is closed.

- Volume and brightness show beside the camera instead of dropping down.
- Mac status shows memory too, and every reading has a graph; disk and battery cover the last day.

### Fixed
- Released builds can ask for the camera, calendar, reminders and control of the music app; macOS refused them silently before.
- Messages no longer replace each other in the notch; they wait for their turn.
- Water reminders no longer stop after a focus session.
- Lyrics load for the first song too, and for videos titled "Artist - Song".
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
