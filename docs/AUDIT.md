# Jerox Notch — Phase 0 Engineering Audit

Date: 2026-12-25
Stack: **Native Swift / SwiftUI + AppKit** (`MACOSX_DEPLOYMENT_TARGET = 15.1`, universal macOS target, SDK 26.5)

## 1. Architecture Summary

- **Entry & Lifecycle:** `Jerox/App/JeroxApp.swift`, `AppDelegate.swift` (+ extensions for Clipboard, Dictation, Onboarding, Panel, Permissions, Rephrase, ScreenText, StatusMenu, Studio, Updates).
- **Notch Window:** Single borderless `NotchPanel: NSPanel` managed by `Jerox/Notch/NotchWindowController.swift` (one panel total, not one per display).
- **State Flow:** Single monolithic `@Observable final class NotchState` (`Jerox/Notch/NotchModel.swift:556`) holding mode, tab, geometry, artwork, playback position, CPU/RAM/disk telemetry, battery, calendar events, todos, shelf items, AI sessions, focus timer, and HUD state.
- **Notch Shell & Tabs:** `Jerox/Notch/NotchView.swift`, `NotchSurfaceBackground.swift`, `Views/NotchDockBar.swift`, plus tab views (`NotchHomeDashboardView`, `NotchMediaPlayerView`, `NotchAISessionsView`, `NotchCalendarView`, `NotchCountdownsView`, `NotchFinanceView`, `NotchTrayView`, `NotchTypewriterView`, `NotchNotchPlusToolsView`, `NotchSystemAnalyticsView`, `NotchWidgetGalleryView`, `NotchFullscreenPlayerView`, `JeroxWindowSwitcher`).
- **Vendored Dependencies (`Vendor/`):**
  - `Sparkle.xcframework` (`LICENSE-sparkle.txt` — MIT)
  - `llama.xcframework` (`LICENSE-llama.cpp` — MIT)
  - `whisper.xcframework` (`LICENSE-whisper.cpp` — MIT)
  - `MediaRemoteAdapter` (`Jerox/Resources/mediaremote-adapter.pl`, `Jerox/Notch/MediaRemote/*`)
- **Non-native / Private API note:** `TrackpadTouchService.swift` dynamically loads private `MultitouchSupport.framework`; `MediaRemoteAdapter` uses `/usr/bin/perl` with private MediaRemote.

---

## 2. Feature Matrix vs Prompt

| Feature | Status | Notes |
|---|---|---|
| Single non-activating panel per display, fixed max size | **Partial / Missing** | Single `NSPanel` only; resized dynamically on every open/close/tab switch. |
| Click-through empty panel regions (`ignoresMouseEvents`) | **Missing** | `p.ignoresMouseEvents = false` permanently (`NotchWindowController.swift:352`). |
| Unified `NotchState` machine & `MotionTokens.swift` | **Partial** | `NotchMode` exists, but lacks `hoverHint`, `compactActivity`, `dropTarget`, and centralized `MotionTokens`. |
| Top ears when closed (configurable presets & live preview) | **Partial** | `NotchShape` supports ear radii (`NotchModel.swift:464`), but no dedicated closed-ear toggle/presets/Dynamic Island disable explanation. |
| `NotchModule` protocol (disabled = 0 CPU, 0 permissions) | **Missing** | Modules are hard-switched in `NotchView.swift`. |
| Home bento (14+ drag-to-reorder resizable widgets) | **Partial** | Has toggles & Widget Gallery (`NotchWidgetGalleryView`), not full 14-widget drag-to-reorder resize grid. |
| Music & lyrics (Apple Music/Spotify + LRCLIB) | **Partial** | `MediaRemoteAdapter` + player UI exist; LRCLIB synced lyrics fetch & opt-in disclosure missing. |
| Party Mode (full-screen kinetic lyrics) | **Partial** | `NotchFullscreenPlayerView` exists; kinetic depth lyric sync not implemented. |
| Files tray (bookmarks, AirDrop, URL download, convert) | **Done / Partial** | Drag/drop, Quick Look, convert, AirDrop exist; persistent security-scoped bookmarks across relaunches need verification. |
| Floating file pockets (horizontal shake trigger) | **Missing** | Not implemented yet. |
| Clipboard history (exclusions, concealed/transient skip) | **Partial** | History, search, pin, delete, image preview exist; needs formal unit tests & explicit exclusions audit. |
| Calendar & meetings (EventKit + one-click Join) | **Done** | `NotchCalendarView` + `NotchCalendarService`. |
| To-do & focus (Today/Week/Completed, 24-pill drag timer) | **Partial** | Todos + focus dial timer exist; Today/Week/Completed + natural-language entry missing. |
| Live Activities (priority queue, split view, swipe dismiss) | **Partial** | Individual closed wings exist; priority queue + split view missing. |
| AI agent monitor (Antigravity, Claude, ChatGPT) | **Done / Partial** | Live transcript parsing + Side Edge Dock exist; formal prompt/code non-storage audit needed. |
| Teleprompter (below camera, voice scroll, mirror, share-hide) | **Partial** | Manual auto-scroll prompter exists in `NotchNotchPlusToolsView.swift`; voice-follow scroll & mirror/screen-share hide missing. |
| Typewriter (Cream/Kraft/Noir, lamp, synthesized keys) | **Done** | `NotchTypewriterView.swift`. |
| Tools (notes, CPU, shell runner with Stop button) | **Partial** | Shell runner exists (`NotchNotchPlusToolsView.swift`); needs a Stop/cancel button. |
| Countdowns | **Done** | `NotchCountdownsView.swift`. |
| Finance watchlist (NSE/BSE, US, gold, FX, last updated) | **Partial** | Yahoo Finance chart JSON prototype exists (`NotchFinanceView.swift`); needs "last updated" timestamp + formal data-source proposal before finalizing. |
| Standby (ambient closed-notch vs idle view) | **Partial** | Closed-notch Standby modes (`Minimal`, `Clock`, `Battery`, `CPU`, `Ticker`) implemented. |
| iMessage | **Missing (Proposal Only)** | Intentionally unbuilt; requires Full Disk Access. |
| System HUD replacement, Audio switcher, Camera mirror | **Done / Partial** | HUD interceptor + Mirror + Audio devices exist; restore-on-quit verification & keyboard backlight pending. |
| Privacy indicators (camera/mic/screen) | **Missing** | Not implemented. |
| Command bar (fuzzy search) | **Done** | `NotchCommandPalette.swift`. |
| Per-app profiles, full-screen rules, App Intents, Backup | **Missing** | Not implemented. |
| Themes (Classic Black / Liquid Glass / 16 accents) | **Partial** | Solid, Liquid Glass, Aurora, 6 presets + custom color; needs 16 curated presets + album-art match option. |
| Localization (String Catalog: English + Hindi) | **Missing** | No `.xcstrings` String Catalog yet. |
| Universal build, signing, notarization | **Done** | `scripts/release.sh` + GitHub Actions workflow exist. |

---

## 3. Root Causes of Animation Lag (with file & line references)

1. **`NSPanel` frame resized synchronously during transitions:**
   - `Jerox/Notch/NotchWindowController.swift:370-391` (`syncPanelFrame()`, `repositionPanel()`, `panel?.setFrame(..., display: true)`).
   - Delayed shrink via `DispatchQueue.main.asyncAfter(deadline: .now() + 0.42)` at lines `266` and `493`.
2. **Multiple conflicting animation curves fighting each other:**
   - `Jerox/Notch/NotchView.swift:238-247` stacks **10 separate `.animation(...)` modifiers** on the root container.
   - Competing `withAnimation(...)` curves across `NotchWindowController.swift:242, 258, 480, 485, 567`, `NotchDockBar.swift:23, 65, 79`, `NotchAISessionsView.swift:103, 122, 219`, `NotchTypewriterView.swift:192, 254, 272`, `NotchSideAIDockController.swift:188, 208, 275, 291, 333`.
3. **Expanded content reflows at every intermediate frame:**
   - `Jerox/Notch/NotchView.swift:175-182` constrains `openContent` directly inside `.frame(width: targetSize.width, height: targetSize.height)` instead of laying out once at final size and masking.
4. **Monolithic `@Observable final class NotchState`:**
   - `Jerox/Notch/NotchModel.swift:556` mixes fast-changing ticks (playback position, CPU, focus countdown) with layout/mode/artwork state, causing broad SwiftUI invalidation.
5. **Animated blur & live materials on the notch shell:**
   - `Jerox/Notch/NotchSurfaceBackground.swift:63` animates `.blur(radius: mode == .closed ? 1.6 : 2.2)` on the ambient rim stroke.
   - `NotchSurfaceBackground.swift:125` and `NotchDockBar.swift:113` use `.ultraThinMaterial` / `.glassEffect`.
6. **Continuous timers & `TimelineView` running while closed / idle:**
   - `Jerox/Notch/NotchServices.swift:395`: `0.22s` polling timer (4.5 Hz) running continuously.
   - `Jerox/Notch/NotchServices.swift:94`: `1.0s` playback tick timer.
   - `Jerox/Notch/NotchConnectivityMonitor.swift:51`: `2.0s` polling timer.
   - `Jerox/Notch/NotchServices.swift:241`: `2.5s` polling timer.
   - `Jerox/Notch/AI/AISessionMonitor.swift:16`: `4.0s` polling timer.
   - `Jerox/Notch/NotchServices.swift:339`: `8.0s` polling timer.
   - `Jerox/Notch/NotchSurfaceBackground.swift:77`: `TimelineView(.animation(minimumInterval: 1.0 / 30.0))` runs continuously when `theme == .aurora` (even if panel is not visible).
   - `Jerox/Notch/NotchView.swift:379`: `TimelineView(.periodic(from: .now, by: 30))` for closed clock standby.
7. **Scattered `DispatchQueue.main.asyncAfter` choreography:**
   - `NotchWindowController.swift:266, 456, 465, 493, 496, 616` and `NotchSideAIDockController.swift:284, 297`.
8. **Mouse pass-through missing:**
   - `NotchWindowController.swift:352` sets `p.ignoresMouseEvents = false` permanently; empty regions inside the `NSPanel` intercept clicks.

---

## 4. Baseline Measurements (Instruments)

- **Not measured in this Phase 0 pass:** Running interactive Xcode Instruments (`Animation Hitches`, `SwiftUI`, `Time Profiler`) with 20 open/close cycles and 60s closed idle on a Release build requires GUI instrumentation outside this non-interactive shell.
- Before finalizing Phase 1 pass criteria, we will build a **Release** binary and capture headless `xctrace record` or manual Instruments metrics on this Mac mini (no physical notch — drawn notch & floating island primary target).

---

## Next Step

Phase 0 audit is complete with **no source code changes made**.
Reply **"next"** to start **Phase 1: Rebuild the animation engine**.
