# DONE — JX-1 Jerox Cloudflare Worker AI Proxy

## What Was Made

1. **Cloudflare Worker (`project/worker/`)** — zero runtime dependencies, TypeScript, Wrangler config:
   - `src/index.ts` — `GET /health` and `POST /v1/chat` (JSON and normalized SSE streaming), OpenAI-compatible upstream forwarding, timeout (`504`) and sanitized upstream error handling (`502`), `Cache-Control: no-store`.
   - `src/validation.ts` — strict UUID v4 `X-Jerox-Install-ID` check, payload caps (32 KB rewrite / 1.5 MB ask_image), allow-listed request types (`rewrite`, `ask_image` only), PNG/JPEG/WebP-only image check, server-owned `model` / `max_tokens` / `system` prompts (ignores client overrides).
   - `src/quota.ts` — `QuotaStore` interface, `MemoryQuotaStore` (tests), and `DailyQuotaDO` (Cloudflare Durable Object for atomic daily counters keyed by UTC day + SHA-256 hash). Defaults: 25/day per user, 60/day per IP, 5,000/day global money stop.
   - `wrangler.toml`, `package.json`, `tsconfig.json`.
   - `test/worker.test.ts` — 13 `node:test` cases against an in-process fake upstream `fetchImpl` (normal, ask_image text & PNG, streaming SSE, rejections, 413 oversized, per-user/per-IP/global 429 limits, 502 upstream down, 504 timeout, privacy zero-leak check, Durable Object atomicity).
   - `README.md` — exact deploy steps (`wrangler secret put UPSTREAM_API_KEY`, `wrangler deploy`), privacy contract, official Cloudflare doc links, and 100 / 1,000 / 10,000 DAU monthly cost formulas with `TODO(user)` placeholders for live published rates.

2. **Swift Client (`project/Jerox/Rephrase/JeroxProxy.swift`)** — new file (auto-included via `PBXFileSystemSynchronizedRootGroup`, no `project.pbxproj` edit):
   - Strict provider resolution order: **1) on-device model → 2) user's own API key → 3) opt-in Jerox proxy → 4) none**.
   - Keychain-backed anonymous UUID v4 install ID (`jeroxProxyInstallID`).
   - Request builder for `rewrite` and `ask_image`, quota header/JSON parser + `UserDefaults` persistence (`X of Y left today`), clear 429/413/502/504 messages.
   - `JeroxProxyCheck.run()` self-checks.

3. **Minimal Hooks in Existing Files** (for easy parallel-ticket merging):
   - `project/Jerox/Rephrase/AIRequest.swift` — routes `requestAI(instruction:text:proxyType:)` through `JeroxProxy.resolveTarget(...)`, preserving original prompt formatting for `.local` / `.userKey` callers of `ask_image`.
   - `project/Jerox/Notch/NotchCircleAskController.swift` — passes `question`, `context`, and `proxyType: .askImage` to `requestAI`.
   - `project/Jerox/Settings/SettingsView.swift` — adds **Jerox AI Proxy** opt-in group on the Models page (default off), plain consent sentence (`"When enabled, text you rewrite or ask about leaves your Mac."`), editable Worker URL field, and `"X of Y left today"` readout.
   - `project/Makefile` — adds `Jerox/Rephrase/JeroxProxy.swift` to `LOGIC`.
   - `project/Jerox/Clipboard/ClipboardHistory.swift` — calls `JeroxProxyCheck.run()` inside `#if JEROX_CHECK`.

4. **Hand-off Patch:** `CHANGES.patch` (87,385 bytes, relative to `project/`, covering both modified and new files against baseline commit `6291a5d`).

## How to Try It

```sh
node --test project/worker/test/worker.test.ts
make -C project test
```

## Verification & Results

| Check | Command | Result |
| --- | --- | --- |
| Worker tests (fake upstream) | `node --test project/worker/test/worker.test.ts` | **PASS** — 13/13 pass (153 ms). Used in-process `fetchImpl` fake upstream because sandbox blocks loopback sockets. |
| Swift pure-Foundation self-checks | `make -C project test` | **PASS** — `self-check passed` (`ClipboardHistory`, `HuggingFaceCheck`, `JeroxProxyCheck`). |
| App build | `xcodebuild -project project/Jerox.xcodeproj -scheme Jerox -configuration Debug -derivedDataPath project/build/DerivedData CODE_SIGNING_ALLOWED=NO build` | **Blocked by sandbox (exit 65)** — zero errors in any changed file. All errors are `ObservationMacros.ObservableMacro could not be found` because the sandbox blocks Xcode's `swift-plugin-server`. Run on an unsandboxed Mac to confirm full app build. Build output `project/build/` was deleted. |
| Secret scan | `grep -rnE "sk-[A-Za-z0-9]{16,}\|sk-or-v1-\|AIza[A-Za-z0-9_-]{30,}\|xai-" project/worker project/Jerox/Rephrase/JeroxProxy.swift CHANGES.patch` | **PASS** — `NO_SECRETS_FOUND`. |
| README check | Confirmed `wrangler secret put`, Cloudflare doc links, and 100 / 1,000 / 10,000 DAU estimates | **PASS** — live prices marked `TODO(user)` (no network in sandbox). |

## What Is Left / Not Checked in Sandbox

- **Git commit:** `.git/index.lock` is read-only inside the sandbox, so changes could not be committed. `CHANGES.patch` contains the full diff (tracked edits + new files) ready for `git apply`.
- **Full Xcode build:** Re-run `xcodebuild` outside the sandbox so `swift-plugin-server` can expand `@Observable` macros.
- **Live pricing numbers:** Fill in `P_in`, `P_out`, and Cloudflare Workers/DO rates marked `TODO(user)` in `project/worker/README.md` from the linked official pricing pages.
- **Deploy (user action):** Set `UPSTREAM_MODEL` in `project/worker/wrangler.toml`, run `npx wrangler secret put UPSTREAM_API_KEY`, run `npx wrangler deploy`, then paste the deployed URL into Jerox → Settings → Models → Jerox AI Proxy.

## Decisions for the User to Confirm

- **Zero-dependency Worker:** Uses native Web APIs and Node 24 TS execution (`node --test`). Easy to deploy with `npx wrangler deploy`.
- **Durable Object for quota:** `DailyQuotaDO` gives atomic per-day counters so the global money stop cannot be overshot under concurrency.
- **Default limits:** `25/day` per install ID, `60/day` per IP, `5,000/day` global (UTC reset).
- **Proxy URL default:** Empty string (no fake domain invented); toggle defaults to `false`.
- **Swift client streaming:** Uses `stream: false` JSON response from the Worker to keep hooks minimal; the Worker's `stream: true` SSE path is implemented and tested.
