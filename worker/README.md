# Jerox AI Proxy (Cloudflare Worker)

A small, zero-dependency Cloudflare Worker that lets Jerox users run **Rewrite** and **Circle-to-Ask** without providing their own API key. It holds the upstream API key as a Wrangler secret, strictly allow-lists request types so it cannot be abused as an open general-purpose LLM proxy, enforces atomic daily caps via a Durable Object, and stores/logs **integer counters only**.

> **Status:** Not deployed. No accounts created, no API keys stored.

## Endpoints

| Method | Path | Purpose |
| --- | --- | --- |
| `GET` | `/health` | Returns `{ ok, service, version, limits }` with `Cache-Control: no-store`. |
| `POST` | `/v1/chat` | Accepts `{ type: "rewrite" \| "ask_image", ... }` and returns JSON `{ reply, quota }` or SSE stream when `stream: true`. |

All other paths and methods return `404` or `405`.

## Required Headers & Allow-List

- `Content-Type: application/json`
- `X-Jerox-Install-ID: <UUID v4>` (hashed with SHA-256 before keying quota storage)

Allowed request shapes:

1. **`rewrite`** (max body `32 KB`, `text <= 20,000` chars, `instruction <= 1,000` chars, server-forced `max_tokens: 1024`)
   ```json
   { "type": "rewrite", "instruction": "Make it concise", "text": "...", "stream": false }
   ```
2. **`ask_image`** (max body `1.5 MB`, `question <= 1,000` chars, `text <= 20,000` chars, optional `imageBase64 <= 1,200,000` chars for PNG/JPEG/WebP only, server-forced `max_tokens: 512`)
   ```json
   { "type": "ask_image", "question": "What is this?", "text": "OCR text", "stream": false }
   ```

Any client-supplied `model`, `system`, `max_tokens`, or `temperature` fields are ignored. Unknown `type` values return `400 unsupported_type`.

## Limits & Headers

Defaults (configurable in `wrangler.toml` `[vars]`):

- `USER_DAILY_LIMIT = "25"` per hashed install ID / UTC day
- `IP_DAILY_LIMIT = "60"` per hashed client IP (`CF-Connecting-IP`) / UTC day
- `GLOBAL_DAILY_LIMIT = "5000"` total requests / UTC day (hard money stop)
- `UPSTREAM_TIMEOUT_MS = "30000"` (30 seconds)

Responses include:

- `X-Jerox-Quota-Limit`
- `X-Jerox-Quota-Used`
- `X-Jerox-Quota-Remaining`
- `X-Jerox-Quota-Reset` (ISO-8601 UTC midnight)
- `Retry-After` (seconds until UTC midnight on `429`)
- `Cache-Control: no-store`

## Privacy Contract

- Prompts, instructions, questions, OCR text, images, and model replies are **never** stored or logged.
- Raw `X-Jerox-Install-ID` and raw IP addresses are **never** stored or logged; only their SHA-256 hex digests are used to key daily counters in `DailyQuotaDO`.
- `[observability]` is disabled in `wrangler.toml`.
- Upstream errors return sanitized `502`/`504` JSON without leaking upstream bodies or keys.

## Local Testing

Requires Node.js >= 22.18 (uses native TypeScript execution and `node:test`, zero `npm install` needed):

```sh
cd project/worker
npm test
# or directly:
node --test test/worker.test.ts
```

## Deploy Steps (for the user)

1. Install Wrangler (or use `npx wrangler`) and sign in:
   ```sh
   cd project/worker
   npx wrangler login
   ```
2. Review `wrangler.toml` `[vars]`:
   - `UPSTREAM_URL`: OpenAI-compatible chat completions URL (e.g. OpenRouter, OpenAI, Groq, Fireworks, Hugging Face Router).
   - `UPSTREAM_MODEL`: the exact model ID your upstream serves.
   - `USER_DAILY_LIMIT`, `IP_DAILY_LIMIT`, `GLOBAL_DAILY_LIMIT`: tune to match your budget.
3. Store your upstream API key as a **secret** (never commit it to `wrangler.toml`):
   ```sh
   npx wrangler secret put UPSTREAM_API_KEY
   ```
4. Deploy:
   ```sh
   npx wrangler deploy
   ```
5. Smoke test:
   ```sh
   curl https://<your-worker-subdomain>.workers.dev/health
   ```
6. Paste the deployed Worker base URL into Jerox → **Settings → Models → Jerox AI Proxy**, enable the opt-in toggle, and click **Test**.

## Monthly Cost Estimate (100 / 1,000 / 10,000 DAU)

> **Offline sandbox note:** This ticket was completed without network access, so live published prices could **not** be fetched. Do **not** treat placeholders below as verified pricing. Replace every `TODO(user)` with the live rate from the linked official pages before committing to a budget.

### Assumptions (transparent & editable)

- Average requests per active user per day: `R = 8` (below the `25/day` cap; adjust to your actual telemetry once live).
- Average input tokens per request: `T_in = 600` (system prompt + instruction + typical snippet/OCR text).
- Average output tokens per request: `T_out = 250` (typical rewrite or short Circle-to-Ask reply).
- Days per month: `30`.
- Total monthly requests: `M_req = DAU × R × 30`.
- Total monthly input tokens (millions): `M_in = (M_req × T_in) / 1_000_000`.
- Total monthly output tokens (millions): `M_out = (M_req × T_out) / 1_000_000`.

### Formula

```text
Monthly total = Cloudflare Workers plan + Durable Objects overage + (M_in × P_in) + (M_out × P_out)
```

Where:
- `P_in` = upstream input price per 1M tokens — `TODO(user)` (check your chosen model on [OpenRouter Models](https://openrouter.ai/models) or [OpenAI API Pricing](https://openai.com/api/pricing/)).
- `P_out` = upstream output price per 1M tokens — `TODO(user)`.
- **Workers & Durable Objects cost** — `TODO(user)` (verify current included allowances and per-million overages on the official Cloudflare pricing pages linked below).

### Scaling Table (`R = 8`, `T_in = 600`, `T_out = 250`, 30 days)

| Daily Active Users (DAU) | Requests / Day | Requests / Month | Input Tokens / Month | Output Tokens / Month | Cloudflare (Workers + DO) | Upstream LLM Cost | Total / Month |
| ---: | ---: | ---: | ---: | ---: | --- | --- | --- |
| **100** | 800 | 24,000 | 14.4 M | 6.0 M | `TODO(user)` (check Free vs Paid tier) | `14.4 × P_in + 6.0 × P_out` (`TODO(user)`) | `TODO(user)` |
| **1,000** | 8,000 | 240,000 | 144.0 M | 60.0 M | `TODO(user)` (note: raise `GLOBAL_DAILY_LIMIT` above 5,000) | `144.0 × P_in + 60.0 × P_out` (`TODO(user)`) | `TODO(user)` |
| **10,000** | 80,000 | 2,400,000 | 1,440.0 M | 600.0 M | `TODO(user)` (Workers Paid + DO requests/storage) | `1,440.0 × P_in + 600.0 × P_out` (`TODO(user)`) | `TODO(user)` |

Note: At default `GLOBAL_DAILY_LIMIT = 5000`, the hard money stop caps total volume at **150,000 requests/month** regardless of DAU (worst-case tokens at 100% cap: `90.0 M` input + `37.5 M` output/month if every request matches `T_in`/`T_out`).

## Official Cloudflare Documentation References

- Workers Limits: https://developers.cloudflare.com/workers/platform/limits/
- Workers Pricing: https://developers.cloudflare.com/workers/platform/pricing/
- Workers Secrets (`wrangler secret put`): https://developers.cloudflare.com/workers/configuration/secrets/
- Workers Observability / Logging: https://developers.cloudflare.com/workers/observability/
- Durable Objects Overview: https://developers.cloudflare.com/durable-objects/
- Durable Objects Pricing: https://developers.cloudflare.com/durable-objects/platform/pricing/
- Durable Objects Limits: https://developers.cloudflare.com/durable-objects/platform/limits/
- Wrangler Configuration (`wrangler.toml`): https://developers.cloudflare.com/workers/wrangler/configuration/
- Wrangler Commands: https://developers.cloudflare.com/workers/wrangler/commands/
