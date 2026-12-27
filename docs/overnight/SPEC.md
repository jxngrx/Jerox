# SPEC — JX-1 Jerox Cloudflare Worker AI Proxy

## Goal

Jerox users can run AI rewrite and Circle-to-Ask without supplying their own API key. A small Cloudflare Worker holds the upstream API key as a secret, enforces strict request allow-listing and daily limits (per install ID, per IP, and a global daily cap), and stores/logs counters only — never prompts, images, or replies. Users with an on-device model or their own API key always take priority over the proxy.

## Key Decisions & Rationale

| Area | Decision | Reason |
|------|----------|--------|
| **Worker runtime & deps** | TypeScript with zero runtime dependencies; tested locally with Node 24 (`node --test`) + in-process fake HTTP upstream | Sandbox is offline (`npm install` unavailable); zero deps works identically in `node --test` and `wrangler deploy`. |
| **Worker endpoints** | `GET /health`, `POST /v1/chat` only; no wildcard CORS | Ticket specifies these two routes; Jerox is a native macOS app, not a browser client. |
| **Anti-open-proxy allow-list** | Discriminated `type`: `"rewrite"` or `"ask_image"` only. Server owns `model`, `max_tokens`, and `system` prompt. Unknown fields ignored; unknown `type` → `400`. | Guarantees the Worker cannot be abused as an open general-purpose LLM proxy. |
| **Upstream config** | `UPSTREAM_URL`, `UPSTREAM_MODEL` in `wrangler.toml` `[vars]`; `UPSTREAM_API_KEY` via `wrangler secret put`. OpenAI-compatible `/v1/chat/completions` format. | Works with OpenRouter, OpenAI, Groq, Fireworks, and Hugging Face Router with no code changes. |
| **Streaming** | `stream: true` emits normalized SSE (`{"delta":"..."}`, final `{"done":true,"quota":{...}}`, `[DONE]`); `stream: false` returns `{ reply, quota }`. Both include `X-Jerox-*` quota headers. | Meets streaming requirement and lets clients display daily remaining quota. |
| **Auth & abuse limits** | Required UUID v4 `X-Jerox-Install-ID` header. SHA-256 hashed before keying storage. Defaults: 25/day per ID, 60/day per IP, 5,000/day global cap (UTC reset). | Anonymous per-device limiting + NAT-friendly per-IP defense + hard global money stop. |
| **Counter storage** | `QuotaStore` interface with `DailyQuotaDO` (Durable Object) for atomic production counts and `MemoryQuotaStore` for deterministic local tests. | Prevents race conditions overshooting the global money stop. |
| **Input/output caps** | Body ≤ 32 KB (`rewrite`) / 1.5 MB (`ask_image`); `text` ≤ 20,000 chars; `instruction`/`question` ≤ 1,000 chars; `imageBase64` ≤ 1,200,000 chars (PNG/JPEG/WebP only); `max_tokens` forced server-side (1024 rewrite / 512 ask_image); upstream timeout 30s. | Protects against oversized payloads and runaway token bills. |
| **Privacy** | Zero storage or logging of prompts, images, replies, raw install IDs, or raw IPs. Only integer counters keyed by UTC day + SHA-256 hash. `Cache-Control: no-store`. | Strictly satisfies Milestone 3 and Jerox privacy posture. |
| **Swift provider order** | 1) On-device model (`SpeechCatalog.activeRephrase`) → 2) User's own API key → 3) Jerox proxy (opt-in, default off). | Matches Milestone 4 word-for-word without breaking existing user workflows. |
| **Minimal merge hooks** | New logic in `project/Jerox/Rephrase/JeroxProxy.swift` (auto-picked up via `PBXFileSystemSynchronizedRootGroup`); minimal edits to `AIRequest.swift`, `NotchCircleAskController.swift`, `SettingsView.swift`, `Makefile`, `ClipboardHistory.swift`. | Follows parallel-ticket merge rule in `WORKFLOW.md`. |
| **Proxy URL & opt-in UI** | Dedicated `Bool` toggle (`jeroxProxyEnabled`, default `false`), plain sentence `"When enabled, text you rewrite or ask about leaves your Mac."`, `"X of Y left today"` readout, editable Worker URL field defaulting to empty/`TODO(user)` (no fake domain). | Transparent consent, zero invented URLs, immediate post-deploy usability. |
| **Cost estimates & docs** | `project/worker/README.md` with exact deploy steps, canonical Cloudflare docs links, and transparent monthly cost formulas for 100 / 1,000 / 10,000 DAU with `TODO(user)` where live published rates must be confirmed online. | Obeys `WORKFLOW.md` rule against inventing unverified prices in an offline sandbox. |

## What Will Exist by Morning

1. **`project/worker/`**
   - `wrangler.toml` — Worker config, `[vars]` for upstream URL/model and all caps/limits, Durable Object binding for `DailyQuotaDO`.
   - `package.json` & `tsconfig.json` — scripts (`test`, `typecheck`, `dev`, `deploy`).
   - `src/index.ts` — HTTP router (`GET /health`, `POST /v1/chat`), request validation, privacy-safe error handling, upstream fetch & SSE proxy.
   - `src/quota.ts` — `QuotaStore` interface, `MemoryQuotaStore`, `DailyQuotaDO` (atomic daily counters keyed by UTC day + SHA-256 hash), quota header helper.
   - `src/validation.ts` — strict UUID v4 check, size limits, allow-listed request parser (`rewrite`, `ask_image`), server-owned prompt builders.
   - `test/worker.test.ts` — comprehensive `node:test` suite with a local fake HTTP upstream covering:
     - `GET /health`
     - Normal non-streaming `rewrite` and `ask_image` (with OCR text and with base64 image)
     - Streaming SSE `rewrite` (chunks + final quota + `[DONE]`)
     - Rejections: missing/invalid install ID, unsupported `type` (anti-open-proxy), wrong method, bad JSON
     - Too large: oversized body, oversized `text`, oversized `imageBase64`
     - Over per-user daily limit (`429`, `user_limit_reached`, `Retry-After`)
     - Over per-IP daily limit (`429`, `ip_limit_reached`)
     - Over global daily cap (`429`, `global_limit_reached`)
     - Upstream down (`502`) & upstream timeout (`504`)
     - Privacy check: verifies counter store holds no prompt/image/reply and no sensitive data is logged
   - `README.md` — exact deploy steps (`wrangler secret put UPSTREAM_API_KEY`, `wrangler deploy`), Cloudflare docs citations, privacy contract, and 100 / 1,000 / 10,000 DAU monthly cost model with formulas and `TODO(user)` placeholders for live rate verification.
2. **Swift client (`project/Jerox/`)**
   - `project/Jerox/Rephrase/JeroxProxy.swift` (new) — pure-Foundation provider resolution order, proxy request/payload builder, quota parser & `UserDefaults` persistence, limit/error formatting, Keychain-backed install ID accessor, and `JeroxProxyCheck.run()` self-checks.
   - Minimal hooks in:
     - `project/Jerox/Rephrase/AIRequest.swift`
     - `project/Jerox/Notch/NotchCircleAskController.swift`
     - `project/Jerox/Settings/SettingsView.swift`
     - `project/Makefile`
     - `project/Jerox/Clipboard/ClipboardHistory.swift`
3. **Hand-off artifacts**
   - `CHANGES.patch` generated against baseline commit `6291a5d`.
   - `NOTES.md` updated at each milestone.
   - `DONE.md` with exact verification results, hooks list, and decisions for the user to confirm.

## Out of Scope Tonight

- Deploying the Worker to Cloudflare or creating any Cloudflare/LLM accounts.
- Generating or storing any real API key anywhere.
- Running `npm install` or fetching live web pages (sandbox has no network).
- Adding image-upload capture to `NotchCircleAskController` (it continues to OCR locally and send text with `type: "ask_image"`).
- Switching `requestAI` callers to incremental token streaming UI (Worker streaming is built and tested; Swift client uses `stream: false` JSON to stay minimal).
- Modifying `Jerox.xcodeproj/project.pbxproj` (not needed because of `PBXFileSystemSynchronizedRootGroup`).

## How to Check It Works

1. **Worker tests (offline):**
   `node --test project/worker/test/worker.test.ts` (all tests pass against local fake upstream).
2. **Swift pure-Foundation self-checks:**
   `make -C project test` (runs `ClipboardHistory.selfCheck()`, `HuggingFaceCheck.run()`, and `JeroxProxyCheck.run()`).
3. **App build:**
   Check `df -h /` first. If ≥ 3 GB free, run `xcodebuild -project project/Jerox.xcodeproj -scheme Jerox -configuration Debug -derivedDataPath project/build/DerivedData CODE_SIGNING_ALLOWED=NO build` and delete `project/build/` afterwards. Otherwise run `swiftc -typecheck` and note it in `DONE.md`.
4. **Secret scan:**
   `grep -rnE "sk-[A-Za-z0-9]{16,}|sk-or-v1-|AIza[A-Za-z0-9_-]{30,}|xai-" project/worker project/Jerox/Rephrase/JeroxProxy.swift CHANGES.patch` returns no matches.
5. **README check:**
   Confirm `project/worker/README.md` contains `wrangler secret put`, Cloudflare docs citations, and 100 / 1,000 / 10,000 DAU monthly cost estimates with links.
