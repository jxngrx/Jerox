<p align="center">
  <a href="https://jerox.jxngrx.com"><img src="assets/readme/hero.webp" width="100%" alt="The Jerox notch open at the top of a Mac: a song, processor, memory, battery and disk, a focus timer and to-dos. Below it: Your notch has a job now."></a>
</p>

<h1 align="center">Jerox</h1>

<p align="center">
  A free, open source Mac app that puts music, messages, files, AI sessions and everything you copy in the notch.<br>
  It also rewrites, dictates, reads your screen, and brings 81 small tools that run on your Mac.
</p>

<p align="center">
  <a href="https://github.com/jxngrx/Jerox/releases/latest"><img alt="Download the latest version" src="https://img.shields.io/github/v/release/jxngrx/Jerox?label=Download%20for%20Mac&style=for-the-badge&color=0068d6"></a>
  <a href="https://jerox.jxngrx.com"><img alt="Website" src="https://img.shields.io/badge/Website-jerox.jxngrx.com-5a3170?style=for-the-badge"></a>
</p>

<p align="center">
  <a href="LICENSE"><img alt="MIT License" src="https://img.shields.io/badge/license-MIT-black"></a>
  <img alt="macOS 15.1 or later" src="https://img.shields.io/badge/macOS-15.1%2B-black">
  <img alt="Apple silicon and Intel" src="https://img.shields.io/badge/Apple%20silicon%20%26%20Intel-black">
</p>

<p align="center">
  <a href="#the-notch">Notch</a> ·
  <a href="#where-you-type">Typing</a> ·
  <a href="#breaks">Breaks</a> ·
  <a href="#widgets">Widgets</a> ·
  <a href="#jerox-studio">Studio</a> ·
  <a href="#face-unlock">Face unlock</a> ·
  <a href="#privacy">Privacy</a> ·
  <a href="#build-it-yourself">Build</a>
</p>

---

## Install

1. Download the `.dmg` from the [latest release](https://github.com/jxngrx/Jerox/releases/latest) and drag Jerox into Applications. Prefer an installer? Take the `.pkg`.
2. Open Jerox. A short tour shows the shortcuts and asks for the permissions you need.

Jerox lives in the menu bar and the notch, with no Dock icon while you work. No notch on your Mac or screen? Jerox draws one, or a floating island. New versions are offered inside the app.

## The notch

Point at it and it opens. Swipe between tabs, and choose which ones you want in **Settings → Notch**.

<table>
  <tr>
    <td width="50%"><img src="assets/readme/music.webp" alt="The music tab with lyrics beside the player"></td>
    <td width="50%"><img src="assets/readme/ai.webp" alt="A Claude session with its last answer and a reply field"></td>
  </tr>
  <tr>
    <td valign="top"><b>Music and lyrics.</b> Control the song, and let the lyrics follow it. Tap a line to jump to it.</td>
    <td valign="top"><b>AI sessions.</b> See what Claude and other coding agents are doing, and reply from the notch.</td>
  </tr>
  <tr>
    <td><img src="assets/readme/tray.webp" alt="The tray holding three files with convert buttons"></td>
    <td><img src="assets/readme/message.webp" alt="A message in the notch with a reply button"></td>
  </tr>
  <tr>
    <td valign="top"><b>File tray.</b> Drop files, pick them up later. Convert them or remove a background on the way.</td>
    <td valign="top"><b>Notifications.</b> They wait in line in the notch, one at a time, instead of covering your work.</td>
  </tr>
  <tr>
    <td><img src="assets/readme/countdowns.webp" alt="A trip countdown and a tea timer as round dials"></td>
    <td><img src="assets/readme/system.webp" alt="Processor, memory, disk, network and battery with graphs"></td>
  </tr>
  <tr>
    <td valign="top"><b>Countdowns.</b> Timers and dates, set with a wheel. A sound and a message tell you when time is up.</td>
    <td valign="top"><b>Your Mac's health.</b> Processor, memory, disk, network and battery.</td>
  </tr>
</table>

Also in the notch: calendar with a Join button, to-dos that sync with Apple Reminders both ways, stock and crypto prices, clipboard, a typewriter for quick notes, a calculator, a teleprompter, rain and ocean sounds, and volume and brightness beside the camera.

### Full-screen and lock-screen player

<img src="assets/readme/player.webp" width="100%" alt="The full-screen player with large lyrics over the cover">

Full-size covers and large lyrics. The same player shows on your lock screen while music plays.

## Where you type

Press a shortcut in any app. Jerox does the job and puts the result back at your cursor.

<img src="assets/readme/typing.webp" width="100%" alt="Clipboard history, the rewrite menu, the dictation bar and circle to ask">

| Job | Shortcut | What happens |
|---|---|---|
| **Clipboard history** | <kbd>⌃⌥⌘V</kbd> | The list opens at the cursor. Type to filter, <kbd>↩</kbd> pastes, <kbd>⇧↩</kbd> pastes plain text, <kbd>⌘P</kbd> pins. |
| **Rewrite** | <kbd>⌘⇧R</kbd> | Select text, pick a tone, and the new version replaces it. |
| **Dictate** | <kbd>⌃⌥⌘D</kbd> | Speak, and text appears at your cursor. Apple Speech shows it live; a downloaded Whisper model works fully offline. |
| **Read the screen** | <kbd>⌃⌥⌘T</kbd> | Drag over anything and get its text. Click to copy. |
| **Circle to ask** | hold <kbd>⌃⌥</kbd> | Circle something on the screen and ask about it. |
| **Open Studio** | <kbd>⌃⌥⌘J</kbd> | All 81 tools in one window. |

You can change the shortcuts in Settings. Rewriting and circle to ask use your own key for OpenRouter, OpenAI, Anthropic or Hugging Face. Rewriting also works offline with a downloaded model.

## Breaks

<img src="assets/readme/breaks.webp" width="100%" alt="Four break reminders: un-shrimp yourself, look far away, I'm getting thirsty, breathe with me">

Short reminders for posture, eyes, water and breathing. Take one and you earn points, levels and a streak. They come on a timer; Jerox doesn't watch you.

## Widgets

<img src="assets/readme/gallery.webp" width="100%" alt="The widget gallery with live previews">

Choose what the notch shows from a gallery with live previews. Want something else? Describe it to Claude, ChatGPT or Gemini, paste the answer into Jerox, and watch the preview. Widgets you add can't load anything from the internet.

## Pointer pets

<img src="assets/readme/pets.webp" width="100%" alt="A rabbit, a cat, a penguin and a block miner">

A rabbit, cat, penguin or block miner runs after your pointer, taps what you click, and falls asleep when you stop. You can also turn the pointer into a circle or a crosshair.

## Jerox Studio

<img src="assets/readme/studio.webp" width="100%" alt="Jerox Studio with a drop area and tool groups">

81 tools that run on your Mac. Most groups are small downloads, so you only keep what you use.

| Group | Some of the tools |
|---|---|
| **Images** (12) | Convert, resize, crop, compress, remove background, blur faces, strip location data, make app icons |
| **PDFs** (11) | Merge, split, reorder, compress, sign, lock, watermark, turn into images or text |
| **Screen & QR** (7) | Screenshots, screen text, color picker, floating reference picture, make and scan QR codes |
| **Audio & video** (9) | Transcribe, trim, compress, make GIFs, extract audio, grab a frame, text to speech |
| **Text** (9) | Change case, clean up, compare, find and replace, preview Markdown, rewrite with AI |
| **Developer** (15) | JSON, JSON to Swift or TypeScript, Base64, JWT, hashes, regex, timestamps, cron, cURL to code |
| **Color** (6) | Convert, check contrast, palettes, gradients, units, fonts |
| **Files** (10) | ZIP, bulk rename, find duplicates, checksums, disk use, keep awake, local ports |
| **Resources** (2) | Cheat sheets, saved snippets |

## Face unlock

<img src="assets/readme/face.webp" width="100%" alt="Look, blink, and a tick">

Look at the camera and blink to unlock the lock screen, answer password windows, or approve `sudo` in Terminal. It's called **Face ID** in Settings and is off until you set it up.

> [!IMPORTANT]
> This uses the normal Mac camera. It is a convenience and **less secure than Touch ID**. Your face data and Mac password stay in this Mac's Keychain.

## Make it yours

<img src="assets/readme/settings.webp" width="100%" alt="Notch settings with a live preview, shapes, colors and finishes">

Notch or island, six colors or your own, solid or glass, which tabs and alerts to show, and how big it opens. The preview follows every change.

## Privacy

| Stays on your Mac | Goes online only when you use it |
|---|---|
| Everything you copy | Rewriting and circle to ask: to the AI service you choose, with your key |
| Dictation and screen reading | Lyrics (LRCLIB) and song covers (Apple) |
| Notification texts | Prices and YouTube numbers, if you add those widgets |
| Faces, your Mac password and API keys, in the Keychain | Updates, features and models you download |

There is no account.

### Permissions

macOS asks the first time you use each feature.

| Permission | Needed for |
|---|---|
| Accessibility | Pasting back into the app you were using, notifications in the notch |
| Microphone, Speech Recognition | Dictation |
| Screen Recording | Reading text on the screen, screenshots, circle to ask |
| Calendar, Reminders, Camera | Optional: calendar tab, to-do sync, face unlock |

## Build it yourself

```sh
git clone https://github.com/jxngrx/Jerox.git
cd Jerox
make run      # builds with Xcode and opens the app
```

Or open `Jerox.xcodeproj` in Xcode and press Run. You don't need an Apple developer account. To sign with your own team, copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` and set your team ID; git ignores that file. Ad-hoc builds change their signature every time, so macOS may ask for Accessibility again after a rebuild.

```sh
make test     # self-checks for the logic, without the Xcode project or signing
```

<details>
<summary><b>Where things are</b></summary>

```
Jerox/            The app
  App/            Start, menu bar, windows
  Notch/          The notch: tabs, player, tray, AI sessions, widgets
  Clipboard/      History and the list at the cursor
  Rephrase/       Prompts, AI services, offline models
  Dictation/      Speech, Whisper models, dictation bar
  ScreenText/     Reading text from the screen
  FaceID/         Face unlock
  Mouse/          Pointer shapes and pets
  Tools/          Tool catalog and engines
  Packs/          Loads the downloadable features
  Settings/       Settings window
  Harness/        Test mode with invented content; takes the pictures on this page
Packs/            Downloadable features
worker/           Optional AI proxy for Cloudflare, off by default
site/             jerox.jxngrx.com
scripts/          Releases, feature packs, test mode
Vendor/           whisper.cpp, llama.cpp and Sparkle, with licenses
docs/             Releasing and updates
```

</details>

Releases are made by pushing a `vX.Y.Z` tag. See [docs/RELEASING.md](docs/RELEASING.md) and the [changelog](CHANGELOG.md).

## Contributing

Ideas, bug reports and pull requests are welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md) and the [Code of Conduct](CODE_OF_CONDUCT.md). Report security problems as described in [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE). Other people's work inside Jerox is listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

<p align="center"><sub>Pictures show the real app with invented content. Made by <a href="https://jxngrx.com">jxngrx.com</a>.</sub></p>
