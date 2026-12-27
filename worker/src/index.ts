// Jerox Cloudflare Worker AI Proxy
// Endpoints:
//   GET  /health
//   POST /v1/chat  (streaming SSE or JSON, strictly allow-listed)
//
// Privacy: Never stores or logs prompts, images, replies, raw install IDs, or raw IPs.

import {
  DailyQuotaDO,
  DurableObjectQuotaStore,
  quotaHeaders,
} from "./quota.ts";
import type { DONamespaceLike, QuotaSnapshot, QuotaStore } from "./quota.ts";
import {
  BODY_LIMIT_ASK_IMAGE_BYTES,
  buildUpstreamBody,
  isValidInstallID,
  parseChatPayload,
  parsePositiveInt,
  sha256Hex,
} from "./validation.ts";
import type { LimitsConfig } from "./validation.ts";

export { DailyQuotaDO };

export interface Env {
  UPSTREAM_URL: string;
  UPSTREAM_MODEL: string;
  UPSTREAM_API_KEY: string;
  USER_DAILY_LIMIT?: string;
  IP_DAILY_LIMIT?: string;
  GLOBAL_DAILY_LIMIT?: string;
  UPSTREAM_TIMEOUT_MS?: string;
  QUOTA_DO?: DONamespaceLike;
}

export interface HandlerDeps {
  quotaStore?: QuotaStore;
  fetchImpl?: typeof fetch;
  now?: () => Date;
  log?: (event: string, meta?: Record<string, string | number>) => void;
}

const SERVICE_VERSION = "1.0.0";

const BASE_HEADERS: Record<string, string> = {
  "Cache-Control": "no-store",
  "X-Content-Type-Options": "nosniff",
};

function jsonResponse(
  status: number,
  body: unknown,
  extraHeaders: Record<string, string> = {},
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      ...BASE_HEADERS,
      ...extraHeaders,
    },
  });
}

function errorResponse(
  status: number,
  code: string,
  message: string,
  extraHeaders: Record<string, string> = {},
  quota?: QuotaSnapshot,
): Response {
  const payload: Record<string, unknown> = { error: { code, message } };
  if (quota) payload.quota = quota;
  return jsonResponse(status, payload, extraHeaders);
}

function getLimits(env: Env): LimitsConfig {
  return {
    userDailyLimit: parsePositiveInt(env.USER_DAILY_LIMIT, 25),
    ipDailyLimit: parsePositiveInt(env.IP_DAILY_LIMIT, 60),
    globalDailyLimit: parsePositiveInt(env.GLOBAL_DAILY_LIMIT, 5000),
    upstreamTimeoutMs: parsePositiveInt(env.UPSTREAM_TIMEOUT_MS, 30_000),
  };
}

function getClientIP(request: Request): string {
  const cfIP = request.headers.get("CF-Connecting-IP");
  if (cfIP && cfIP.trim()) return cfIP.trim();
  const forwarded = request.headers.get("X-Forwarded-For");
  if (forwarded && forwarded.trim()) {
    return forwarded.split(",")[0].trim();
  }
  return "unknown";
}

function extractReplyFromJSON(data: unknown): string | null {
  if (!data || typeof data !== "object") return null;
  const obj = data as Record<string, unknown>;
  if (Array.isArray(obj.choices) && obj.choices.length > 0) {
    const first = obj.choices[0] as Record<string, unknown>;
    const msg = first?.message as Record<string, unknown> | undefined;
    if (typeof msg?.content === "string") {
      const trimmed = msg.content.trim();
      return trimmed.length > 0 ? trimmed : null;
    }
  }
  return null;
}

function createNormalizedSSEStream(
  upstreamBody: ReadableStream<Uint8Array>,
  quota: QuotaSnapshot,
): ReadableStream<Uint8Array> {
  const encoder = new TextEncoder();
  const decoder = new TextDecoder();

  return new ReadableStream<Uint8Array>({
    async start(controller) {
      const reader = upstreamBody.getReader();
      let buffer = "";
      let finished = false;

      const emitDone = () => {
        if (finished) return;
        finished = true;
        controller.enqueue(
          encoder.encode(`data: ${JSON.stringify({ done: true, quota })}\n\n`),
        );
        controller.enqueue(encoder.encode("data: [DONE]\n\n"));
      };

      try {
        while (true) {
          const { value, done } = await reader.read();
          if (done) break;
          buffer += decoder.decode(value, { stream: true });

          const lines = buffer.split(/\r?\n/);
          buffer = lines.pop() ?? "";

          for (const rawLine of lines) {
            const line = rawLine.trim();
            if (!line.startsWith("data:")) continue;
            const payload = line.slice(5).trim();
            if (!payload) continue;
            if (payload === "[DONE]") {
              emitDone();
              continue;
            }
            try {
              const parsed = JSON.parse(payload) as Record<string, unknown>;
              const choices = parsed.choices;
              if (Array.isArray(choices) && choices.length > 0) {
                const first = choices[0] as Record<string, unknown>;
                const deltaObj = first?.delta as Record<string, unknown> | undefined;
                if (typeof deltaObj?.content === "string" && deltaObj.content.length > 0) {
                  controller.enqueue(
                    encoder.encode(
                      `data: ${JSON.stringify({ delta: deltaObj.content })}\n\n`,
                    ),
                  );
                }
              }
            } catch {
              // Ignore malformed upstream SSE chunks instead of crashing the stream.
            }
          }
        }
        emitDone();
        controller.close();
      } catch (err) {
        controller.error(err);
      } finally {
        reader.releaseLock();
      }
    },
  });
}

async function readBodyWithinLimit(
  request: Request,
  maxBytes: number,
): Promise<{ ok: true; text: string; byteLength: number } | { ok: false }> {
  const contentLength = request.headers.get("Content-Length");
  if (contentLength) {
    const declared = Number.parseInt(contentLength, 10);
    if (Number.isFinite(declared) && declared > maxBytes) {
      return { ok: false };
    }
  }

  if (!request.body) {
    return { ok: true, text: "", byteLength: 0 };
  }

  const reader = request.body.getReader();
  const chunks: Uint8Array[] = [];
  let total = 0;

  try {
    while (true) {
      const { value, done } = await reader.read();
      if (done) break;
      total += value.byteLength;
      if (total > maxBytes) {
        await reader.cancel();
        return { ok: false };
      }
      chunks.push(value);
    }
  } finally {
    reader.releaseLock();
  }

  const merged = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    merged.set(chunk, offset);
    offset += chunk.byteLength;
  }

  return {
    ok: true,
    text: new TextDecoder().decode(merged),
    byteLength: total,
  };
}

export async function handleRequest(
  request: Request,
  env: Env,
  deps: HandlerDeps = {},
): Promise<Response> {
  const url = new URL(request.url);
  const path = url.pathname;
  const limits = getLimits(env);
  const fetchImpl = deps.fetchImpl ?? fetch;
  const nowFn = deps.now ?? (() => new Date());
  const log = deps.log ?? (() => {});

  // 1. Health endpoint
  if (path === "/health") {
    if (request.method !== "GET") {
      return errorResponse(405, "method_not_allowed", "Use GET for /health.");
    }
    return jsonResponse(200, {
      ok: true,
      service: "jerox-ai-proxy",
      version: SERVICE_VERSION,
      limits: {
        perUserDaily: limits.userDailyLimit,
        perIpDaily: limits.ipDailyLimit,
        globalDaily: limits.globalDailyLimit,
      },
    });
  }

  // 2. Chat endpoint
  if (path !== "/v1/chat") {
    return errorResponse(404, "not_found", "Endpoint not found.");
  }

  if (request.method !== "POST") {
    return errorResponse(405, "method_not_allowed", "Use POST for /v1/chat.");
  }

  const contentType = (request.headers.get("Content-Type") ?? "").toLowerCase();
  if (!contentType.includes("application/json")) {
    return errorResponse(
      415,
      "unsupported_media_type",
      "Content-Type must be application/json.",
    );
  }

  const installID = request.headers.get("X-Jerox-Install-ID");
  if (!isValidInstallID(installID)) {
    return errorResponse(
      400,
      "invalid_install_id",
      "Header 'X-Jerox-Install-ID' must be a valid UUID v4.",
    );
  }

  const bodyRead = await readBodyWithinLimit(request, BODY_LIMIT_ASK_IMAGE_BYTES);
  if (!bodyRead.ok) {
    return errorResponse(
      413,
      "payload_too_large",
      "Request body exceeds the maximum allowed size.",
    );
  }

  let parsedJSON: unknown;
  try {
    parsedJSON = JSON.parse(bodyRead.text);
  } catch {
    return errorResponse(400, "invalid_json", "Request body is not valid JSON.");
  }

  const validated = parseChatPayload(parsedJSON, bodyRead.byteLength);
  if (!validated.ok) {
    return errorResponse(
      validated.error.status,
      validated.error.code,
      validated.error.message,
    );
  }

  const quotaStore: QuotaStore | undefined =
    deps.quotaStore ??
    (env.QUOTA_DO ? new DurableObjectQuotaStore(env.QUOTA_DO) : undefined);

  if (!quotaStore) {
    return errorResponse(
      500,
      "misconfigured",
      "Quota storage is not configured.",
    );
  }

  // Hash identifiers before keying storage (privacy: never store raw IDs or IPs).
  const [userHash, ipHash] = await Promise.all([
    sha256Hex(installID.trim().toLowerCase()),
    sha256Hex(getClientIP(request)),
  ]);

  const quotaResult = await quotaStore.consume(userHash, ipHash, limits, nowFn());
  if (!quotaResult.allowed) {
    log("quota_denied", { code: quotaResult.code, type: validated.value.type });
    return errorResponse(
      429,
      quotaResult.code,
      quotaResult.message,
      {
        "Retry-After": String(quotaResult.retryAfterSeconds),
        ...quotaHeaders(quotaResult.quota),
      },
      quotaResult.quota,
    );
  }

  if (!env.UPSTREAM_URL || !env.UPSTREAM_MODEL || !env.UPSTREAM_API_KEY) {
    return errorResponse(
      500,
      "misconfigured",
      "Upstream AI configuration is incomplete.",
      quotaHeaders(quotaResult.quota),
      quotaResult.quota,
    );
  }

  const upstreamPayload = buildUpstreamBody(validated.value, env.UPSTREAM_MODEL);
  const controller = new AbortController();
  const timeout = setTimeout(
    () => controller.abort(),
    limits.upstreamTimeoutMs,
  );

  let upstreamResponse: Response;
  try {
    upstreamResponse = await fetchImpl(env.UPSTREAM_URL, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${env.UPSTREAM_API_KEY}`,
        "Content-Type": "application/json",
        "X-Title": "Jerox",
      },
      body: JSON.stringify(upstreamPayload),
      signal: controller.signal,
    });
  } catch (err) {
    clearTimeout(timeout);
    const isAbort =
      err instanceof Error &&
      (err.name === "AbortError" || err.message.toLowerCase().includes("abort"));
    if (isAbort) {
      log("upstream_timeout", { type: validated.value.type });
      return errorResponse(
        504,
        "upstream_timeout",
        "The AI service took too long to respond.",
        quotaHeaders(quotaResult.quota),
        quotaResult.quota,
      );
    }
    log("upstream_error", { type: validated.value.type });
    return errorResponse(
      502,
      "upstream_error",
      "The AI service is temporarily unavailable.",
      quotaHeaders(quotaResult.quota),
      quotaResult.quota,
    );
  } finally {
    clearTimeout(timeout);
  }

  if (!upstreamResponse.ok) {
    log("upstream_status", {
      status: upstreamResponse.status,
      type: validated.value.type,
    });
    return errorResponse(
      502,
      "upstream_error",
      "The AI service is temporarily unavailable.",
      quotaHeaders(quotaResult.quota),
      quotaResult.quota,
    );
  }

  const headers = quotaHeaders(quotaResult.quota);

  // Streaming SSE path
  if (validated.value.stream) {
    if (!upstreamResponse.body) {
      return errorResponse(
        502,
        "upstream_error",
        "The AI service returned an empty stream.",
        headers,
        quotaResult.quota,
      );
    }
    log("chat_ok", { type: validated.value.type, stream: 1 });
    return new Response(
      createNormalizedSSEStream(upstreamResponse.body, quotaResult.quota),
      {
        status: 200,
        headers: {
          "Content-Type": "text/event-stream; charset=utf-8",
          Connection: "keep-alive",
          ...BASE_HEADERS,
          ...headers,
        },
      },
    );
  }

  // Non-streaming JSON path
  let upstreamJSON: unknown;
  try {
    upstreamJSON = await upstreamResponse.json();
  } catch {
    return errorResponse(
      502,
      "upstream_error",
      "The AI service returned an invalid response.",
      headers,
      quotaResult.quota,
    );
  }

  const reply = extractReplyFromJSON(upstreamJSON);
  if (!reply) {
    return errorResponse(
      502,
      "upstream_error",
      "The AI service returned an empty reply.",
      headers,
      quotaResult.quota,
    );
  }

  log("chat_ok", { type: validated.value.type, stream: 0 });
  return jsonResponse(200, { reply, quota: quotaResult.quota }, headers);
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    return handleRequest(request, env);
  },
};
