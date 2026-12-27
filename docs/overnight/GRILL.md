# GRILL — JX-1 Jerox Cloudflare Worker AI Proxy

Unattended grill-me session run before writing any code. Every decision is structured as a design tree worked in rounds: each round asks every question whose prerequisites are already settled, then answers it with a recommendation and evidence from `TASK.md`, `_inputs/tickets/WORKFLOW.md`, `_inputs/tickets/JX-1.md`, and the baseline repository in `project/`.

---

## Round 1: Environment, Constraints & Scope Boundaries

### Q1. How do we handle building and testing `project/worker/` in an offline sandbox with no network access?
- **Recommendation:** Write `project/worker/` in standard TypeScript with **zero runtime dependencies** and a clean Cloudflare Worker entrypoint (`src/index.ts`), plus full Wrangler configuration (`wrangler.toml`, `tsconfig.json`, `package.json`). Test it locally using **Node 24's built-in TypeScript execution and `node:test`** (`node --test`) against a local in-process fake HTTP upstream server (`node:http`).
- **Evidence:**
  - Verified toolchain in this sandbox: `node v24.15.0`, `npm 11.13.0`, `swift 6.3.3`.
  - Prompt constraint: *"Your sandbox has no network and cannot read or write outside this folder."*
  - Because `npm install` cannot fetch `wrangler`, `vitest`, or `@cloudflare/workers-types`, relying on npm packages to run tests would block the acceptance check (*"Worker tests pass locally with a fake upstream"*). Zero runtime deps means both `node --test` (offline) and `wrangler deploy` (online, by the user) work cleanly.

### Q2. How do we handle official Cloudflare docs and current published pricing with no network?
- **Recommendation:** Do **not** fabricate live API prices or claim to have fetched pages today. In `project/worker/README.md`, cite the canonical official Cloudflare docs URLs (Workers Limits, Durable Objects / Pricing, Secrets, Streaming) and provide an exact, parameterized monthly cost model at **100, 1,000, and 10,000 daily active users** with explicit formulas and clearly marked `TODO(user)` placeholders where current live pricing rates must be confirmed before deploying.
- **Evidence:**
  - `_inputs/tickets/WORKFLOW.md`: *"Do not invent facts: no made-up clients, reviews, prices, numbers or awards. Leave a clearly marked `TODO(user)` instead."*
  - `_inputs/tickets/JX-1.md`: *"Use official Cloudflare docs for current limits and APIs, and cite them in the README"* and *"README estimates monthly cost at 100, 1,000 and 10,000 daily users from current published prices, with links."*
  - Offline sandbox cannot verify live pricing pages on 2026-12-25.

### Q3. Can we run `xcodebuild` within the disk budget?
- **Recommendation:** Always run `df -h /` before building. Current free space is **3.7 GiB** (just above the 3 GB threshold). If still ≥ 3 GB when building, run `make ci` (or `xcodebuild ... CODE_SIGNING_ALLOWED=NO build`) and immediately delete `project/build/` after confirming the result. If it drops below 3 GB, skip `xcodebuild`, run `swiftc -typecheck` on modified files, and record that clearly in `DONE.md`.
- **Evidence:**
  - `df -h /` returned `3.7Gi` available on `/`.
  - `_inputs/tickets/WORKFLOW.md`: *"Run `df -h /` before every build. Below 3 GB free, do not build: type-check with `swiftc -typecheck` and say so. Build inside the task folder only, and delete the build output straight after checking it."*

### Q4. How do we keep `CHANGES.patch` cleanly mergeable with parallel Jerox tickets?
- **Recommendation:** Put all Worker code in `project/worker/` and all new Swift proxy logic in a single new file `project/Jerox/Rephrase/JeroxProxy.swift`. Only touch existing files with minimal, surgical hooks (`AIRequest.swift`, `NotchCircleAskController.swift`, `SettingsView.swift`, `Makefile`, `ClipboardHistory.swift`) and list every hook in `DONE.md`.
- **Evidence:**
  - `_inputs/tickets/WORKFLOW.md`: *"Jerox tickets run in parallel on separate copies. Put new code in the folder the ticket names. Touch existing files only for small hooks, and list each hook in DONE.md, so the patches can be merged one after another."*
  - `project/Jerox.xcodeproj/project.pbxproj` line 55 uses `PBXFileSystemSynchronizedRootGroup`, so adding `project/Jerox/Rephrase/JeroxProxy.swift` requires **zero edits** to `project.pbxproj`.

---

## Round 2: Worker API Contract & Proxy Hardening

### Q5. What HTTP endpoints and methods should the Worker expose?
- **Recommendation:** Exactly two endpoints:
  - `GET /health` → returns `200 OK` JSON `{ status: "ok", service: "jerox-ai-proxy", version: "1.0.0" }` with no upstream call and no secrets.
  - `POST /v1/chat` → executes an allow-listed AI task (`rewrite` or `ask_image`), supports streaming SSE (`stream: true`) and JSON (`stream: false`).
  - Every other route returns `404`; wrong method returns `405`.
  - **No wildcard CORS headers** (Jerox is a native macOS app using `URLSession`, not a browser app; omitting CORS discourages drive-by browser reuse).
- **Evidence:**
  - `_inputs/tickets/JX-1.md` Milestone 1: *"`POST /v1/chat` with streaming, `GET /health`."*
  - `project/PRODUCT.md`: *"Native Mac app. Not web, iOS, or Android."*

### Q6. How do we ensure the Worker cannot act as an open general-purpose LLM proxy?
- **Recommendation:** Do **not** accept arbitrary `messages`, `system`, `model`, `temperature`, `url`, or `max_tokens` fields from the client. Instead, accept a strict discriminated schema:
  - `type: "rewrite"` with `text` (required, string, ≤ 20,000 chars), optional `instruction` (string, ≤ 1,000 chars; must be a rewrite directive, otherwise defaults to a concise grammar/clarity rewrite), optional `stream` (boolean).
  - `type: "ask_image"` with `question` (required, string, ≤ 1,000 chars), optional `ocrText` (string, ≤ 20,000 chars), optional `imageBase64` (string, ≤ 1,200,000 chars) + `imageMediaType` (`"image/png" | "image/jpeg" | "image/webp"`), optional `stream` (boolean). At least one of `ocrText` or `imageBase64` must be non-empty.
  - Unknown `type` values → `400 Bad Request` (`error.code = "unsupported_type"`).
  - Extra unknown top-level fields are ignored (never forwarded to upstream).
  - The Worker always constructs the upstream `model`, `max_tokens`, and server-owned `system` prompt itself.
- **Evidence:**
  - `_inputs/tickets/JX-1.md` Milestone 2: *"an allow-list of request types (rewrite, ask about image). It must not work as an open general proxy."*
  - `project/Jerox/Rephrase/AIRequest.swift` line 15 already caps cloud text input at `20_000` characters.
  - `project/Jerox/Notch/NotchCircleAskController.swift` lines 536-540 show Circle-to-Ask currently sends OCR text + question; supporting both `ocrText` and optional `imageBase64` lets it work with both text-only and vision upstreams.

### Q7. How should upstream provider configuration work?
- **Recommendation:** Configure `UPSTREAM_URL` (e.g. `https://openrouter.ai/api/v1/chat/completions`) and `UPSTREAM_MODEL` (e.g. `google/gemma-4-31b-it:free` or user's chosen model) as `[vars]` in `wrangler.toml`, and `UPSTREAM_API_KEY` solely as a Worker secret (`wrangler secret put UPSTREAM_API_KEY`). Speak the standard OpenAI-compatible Chat Completions format (request + SSE `data: ...` / `data: [DONE]` streaming), which works out of the box with OpenRouter, OpenAI, Groq, Fireworks, and Hugging Face Router.
- **Evidence:**
  - `_inputs/tickets/JX-1.md` Milestone 1: *"Upstream model and URL are set in config."*
  - `project/Jerox/Rephrase/AIProviders.swift` lines 36-54 already targets OpenAI-compatible `/v1/chat/completions` for 3 of 4 providers (`openrouter`, `openai`, `huggingface`).

### Q8. What exact streaming and non-streaming response formats should `POST /v1/chat` return?
- **Recommendation:**
  - Always include quota response headers on `200` and `429`:
    - `X-Jerox-Limit-User`
    - `X-Jerox-Remaining-User`
    - `X-Jerox-Reset` (UTC ISO-8601 timestamp for next midnight reset)
  - When `stream: false` (default): `200 OK`, `application/json`:
    ```json
    {
      "reply": "...",
      "quota": { "limit": 25, "remaining": 24, "resetAt": "2026-12-26T00:00:00.000Z" }
    }
    ```
  - When `stream: true`: `200 OK`, `text/event-stream; charset=utf-8`, `Cache-Control: no-store`:
    - Emits normalized SSE events as upstream chunks arrive: `data: {"delta":"..."}\n\n`
    - Ends with `data: {"done":true,"quota":{...}}\n\n` followed by `data: [DONE]\n\n`
    - If upstream drops mid-stream, emits `data: {"error":{"code":"upstream_error","message":"Upstream stream interrupted."}}\n\n` and closes cleanly.
- **Evidence:**
  - Ticket requires streaming on `POST /v1/chat`, quota display in the Swift client (*"Show what is left today"*), and clean error handling when upstream is down.

---

## Round 3: Protection, Limits & Privacy

### Q9. How should the anonymous install ID be formatted and validated?
- **Recommendation:** Require HTTP header `X-Jerox-Install-ID` containing a valid UUID v4 (strict case-insensitive regex). Missing or malformed header returns `400 Bad Request` (`error.code = "invalid_install_id"`). On the Worker, hash the ID with **SHA-256** (optionally combined with a `COUNTER_SALT` secret if configured) before forming storage keys so even hashed identifiers are not trivially reversible.
- **Evidence:**
  - `_inputs/tickets/JX-1.md` Milestone 2: *"Anonymous install ID, per-ID and per-IP daily limits"*.
  - No user accounts or login exist in Jerox (`PRODUCT.md`).

### Q10. What default limits and caps should `wrangler.toml` set?
- **Recommendation:** All configurable via Worker env vars with safe defaults:
  - `DAILY_LIMIT_PER_ID`: `25` requests / UTC day
  - `DAILY_LIMIT_PER_IP`: `60` requests / UTC day (allows multiple Macs behind one office/home NAT while throttling ID-rotation abuse)
  - `DAILY_LIMIT_GLOBAL`: `5000` requests / UTC day (hard money stop)
  - `MAX_BODY_BYTES_REWRITE`: `32768` (32 KB)
  - `MAX_BODY_BYTES_IMAGE`: `1572864` (1.5 MB)
  - `MAX_TEXT_CHARS`: `20000`
  - `MAX_INSTRUCTION_CHARS`: `1000`
  - `MAX_QUESTION_CHARS`: `1000`
  - `MAX_IMAGE_BASE64_CHARS`: `1200000` (~900 KB decoded)
  - `MAX_OUTPUT_TOKENS_REWRITE`: `1024`
  - `MAX_OUTPUT_TOKENS_IMAGE`: `512`
  - `UPSTREAM_TIMEOUT_MS`: `30000`
- **Evidence:**
  - `AIRequest.swift` line 15 sets the client text cap at `20_000` chars.
  - Bounding both input bytes (checked on `Content-Length` AND actual body bytes) and output tokens (`max_tokens` forced server-side) protects the operator's bill against abusive payloads.

### Q11. What storage backend should enforce daily counters?
- **Recommendation:** Abstract counters behind a tiny `QuotaStore` interface (`checkAndConsume({ idHash, ipHash, day, limits })`).
  - Provide `MemoryQuotaStore` for local tests (zero external deps, deterministic UTC clock injection).
  - Provide `DailyQuotaDO` (Cloudflare Durable Object) in `project/worker/src/quota.ts` for production so global/per-ID/per-IP increments are **strongly atomic** (unlike KV, which is eventually consistent and can overshoot the global money stop under concurrency).
  - Order of check: global cap → per-IP cap → per-ID cap. Only increment when allowed; when a limit is hit, return `429` with a clear `error.code` (`global_limit_reached`, `ip_limit_reached`, or `user_limit_reached`) and `Retry-After` seconds until next UTC midnight.
- **Evidence:**
  - `_inputs/tickets/JX-1.md` Milestone 2: *"a global daily cap as a money stop"*.
  - Strong consistency matters specifically for a hard money stop.

### Q12. What privacy guarantees must the Worker enforce?
- **Recommendation:**
  - **Zero content persistence:** Only integer request counters are written to storage, keyed by `day:global`, `day:ip:<sha256>`, `day:id:<sha256>`.
  - **Zero content logging:** Never pass `request`, `body`, `text`, `instruction`, `question`, `imageBase64`, `reply`, or raw upstream error payloads to `console.log`/`console.error`. Any operational log contains only `{ event, status, type, durationMs }` (no prompt, no image, no reply, no install ID, no raw IP).
  - **No secret leakage:** Never reflect `UPSTREAM_API_KEY` or `COUNTER_SALT` in any response or error message.
  - Set `Cache-Control: no-store` on `/v1/chat` responses.
- **Evidence:**
  - `_inputs/tickets/JX-1.md` Milestone 3: *"No prompt, image or reply is stored or logged. Store counters only."*

---

## Round 4: Swift Client Behavior & UX

### Q13. What is the exact provider selection order in the Swift client?
- **Recommendation:** Implement a pure-Foundation resolver function `resolveAIProvider(...)` in `project/Jerox/Rephrase/JeroxProxy.swift`:
  1. **On-device model** when available: `selectedProvider == .local && localModelAvailable` (never silently fails over to cloud if the user explicitly picked offline and forgot to download — if offline is explicitly selected with no model, throw the existing offline-model prompt; WAIT — re-read the ticket carefully: *"Order: on-device model when available, then the user's own key when set, then the Jerox proxy."*).
     So:
     - If an on-device rewrite model is **selected & downloaded** (`SpeechCatalog.activeRephrase != nil`) → use **on-device**.
     - Else if the user has an **API key set** for their selected online provider (and `selectedProvider != .local`) → use **user's own key**.
     - Else if the user has **opted into the Jerox proxy** (`jeroxProxyEnabled == true`) → use **Jerox proxy**.
     - Else if `selectedProvider == .local` → throw `"Download an offline model in Settings → Models."`
     - Else → throw `"Add a \(title) key or turn on the Jerox proxy in Settings → Models."`
- **Evidence:**
  - Matches `_inputs/tickets/JX-1.md` Milestone 4 word-for-word while preserving existing behavior for users who explicitly pick offline mode or bring their own key.

### Q14. Where should the anonymous install ID live on macOS?
- **Recommendation:** Store it in Keychain via the existing `APIKey` helper (`APIKey.read("jeroxProxyInstallID")` / `APIKey.write(...)`), lazily generating a lowercase `UUID().uuidString` on first proxy call.
- **Evidence:**
  - `project/Jerox/Rephrase/APIKey.swift` already provides `read`/`write` backed by macOS Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`).
  - Reusing `APIKey` avoids duplicating Keychain boilerplate. Note: keep `generateInstallID` / header building pure-Foundation so `make test` can run it without touching the Keychain.

### Q15. How should the proxy URL be configured in the Swift client before the user deploys?
- **Recommendation:** Define a single default placeholder constant `JeroxProxy.defaultBaseURL = "TODO_DEPLOY_WORKER_URL"` (not a fake live domain!) and allow overriding via `UserDefaults` key `jeroxProxyURL`. If the URL is unset/placeholder when the user tries to call the proxy, return a clear error: `"Jerox proxy URL is not configured yet. Deploy project/worker and set the URL in Settings → Models."` Also show an optional Worker URL field right inside the Settings → Models proxy section (or collapsed/advanced? Better to show a compact single line so the user can test immediately after deploying!).
- **Evidence:**
  - `_inputs/tickets/WORKFLOW.md`: *"Do not invent facts... Leave a clearly marked `TODO(user)` instead."*
  - `_inputs/tickets/JX-1.md` Milestone 5: *"Do not deploy. Do not create accounts."*

### Q16. What should the Settings → Models UI show for the Jerox proxy?
- **Recommendation:** Add a compact `"Jerox proxy"` group in `SettingsView.swift` under `.models` (right after `"Rephrase"`):
  - Toggle: `"Use Jerox proxy when no key is set"` (default `false` — strictly opt-in).
  - One plain disclosure sentence right below the toggle: `"When enabled, text you rewrite or ask about leaves your Mac."`
  - Remaining counter line: e.g. `"18 of 25 left today"` (or `"Not used yet today"` before the first response header arrives; resets display when `resetAt` is in the past).
  - Optional `Proxy URL` field so the user can paste their deployed `*.workers.dev` URL after running `wrangler deploy`.
- **Evidence:**
  - `_inputs/tickets/JX-1.md` Milestone 4: *"The proxy is opt-in with one plain sentence saying text leaves the Mac. Show what is left today, and a clear message at the limit."*
  - Matches `SettingsView.swift` conventions (`group(...)`, `row(...)`, `switchToggle(...)`, `line { field(...) }`).

### Q17. Should `NotchCircleAskController` send the screenshot image or OCR text to the proxy?
- **Recommendation:** Keep OCR text as the primary context (matches existing `NotchCircleAskController.swift` lines 536-540, which only sends OCR text), and pass `task: .askImage` into `requestAI(instruction:text:task:)`. That sends `type: "ask_image"` to the Worker without uploading screen pixels unnecessarily, while the Worker still supports optional `imageBase64` for future vision requests (and tests cover `ask_image` payload validation and size caps).
- **Evidence:**
  - `project/Jerox/Notch/NotchCircleAskController.swift` currently does Vision OCR locally and only sends text to `requestAI`.
  - `project/PRODUCT.md`: *"The Mac does the listening and the reading. The network is only for a rephrase they asked for."* Minimizing data sent off-device aligns with Jerox's privacy principle.

### Q18. Should `requestAI` in Swift stream or use non-streaming JSON?
- **Recommendation:** Keep `requestAI(instruction:text:task:) async throws -> String` using `stream: false` JSON from the Worker so all 5 call sites stay untouched and minimal, while implementing full SSE streaming in the Worker (`stream: true`) and testing it end-to-end against a fake streaming upstream. Also include a clean `parseProxyError(...)` and `parseQuotaHeaders(...)` helper in `JeroxProxy.swift` with pure-Foundation self-checks.
- **Evidence:**
  - Every caller in `project/Jerox/` (`AppModel.swift`, `AppDelegate+Dictation.swift`, `NotchCircleAskController.swift`, `TextStudioView.swift`, `SettingsView.swift`) awaits a single `String` return value from `requestAI`.
  - Keeps the patch minimal and easy to merge alongside parallel Jerox tickets.
