import assert from "node:assert/strict";
import { describe, it } from "node:test";

import { handleRequest } from "../src/index.ts";
import type { Env } from "../src/index.ts";
import { DailyQuotaDO, MemoryQuotaStore } from "../src/quota.ts";
import type { DOStorageLike } from "../src/quota.ts";

const USER_A = "11111111-1111-4111-8111-111111111111";
const USER_B = "22222222-2222-4222-8222-222222222222";
const USER_C = "33333333-3333-4333-8333-333333333333";

const UPSTREAM_URL = "https://upstream.example.invalid/v1/chat/completions";

type UpstreamMode = "ok" | "stream" | "error" | "network_down" | "slow";

interface FakeUpstream {
  fetchImpl: typeof fetch;
  lastURL: string;
  lastAuth: string;
  lastBody: Record<string, unknown> | null;
  setMode(mode: UpstreamMode): void;
}

function createFakeUpstream(initial: UpstreamMode = "ok"): FakeUpstream {
  let mode: UpstreamMode = initial;
  const state: FakeUpstream = {
    lastURL: "",
    lastAuth: "",
    lastBody: null,
    setMode(next) {
      mode = next;
    },
    async fetchImpl(input, init) {
      state.lastURL = typeof input === "string" ? input : input instanceof URL ? input.toString() : input.url;
      const headers = new Headers(init?.headers);
      state.lastAuth = headers.get("Authorization") ?? "";
      if (typeof init?.body === "string") {
        try {
          state.lastBody = JSON.parse(init.body) as Record<string, unknown>;
        } catch {
          state.lastBody = null;
        }
      } else {
        state.lastBody = null;
      }

      if (mode === "network_down") {
        throw new TypeError("fetch failed: ECONNREFUSED");
      }

      if (mode === "error") {
        return new Response(
          JSON.stringify({ error: { message: "secret internal detail" } }),
          { status: 500, headers: { "Content-Type": "application/json" } },
        );
      }

      if (mode === "slow") {
        return new Promise<Response>((resolve, reject) => {
          const signal = init?.signal;
          const timer = setTimeout(() => {
            resolve(
              new Response(
                JSON.stringify({
                  choices: [{ message: { content: "late reply" } }],
                }),
                { status: 200, headers: { "Content-Type": "application/json" } },
              ),
            );
          }, 500);
          if (signal) {
            if (signal.aborted) {
              clearTimeout(timer);
              const err = new Error("The operation was aborted.");
              err.name = "AbortError";
              reject(err);
              return;
            }
            signal.addEventListener(
              "abort",
              () => {
                clearTimeout(timer);
                const err = new Error("The operation was aborted.");
                err.name = "AbortError";
                reject(err);
              },
              { once: true },
            );
          }
        });
      }

      if (mode === "stream") {
        const encoder = new TextEncoder();
        const stream = new ReadableStream<Uint8Array>({
          start(controller) {
            controller.enqueue(
              encoder.encode(
                `data: ${JSON.stringify({ choices: [{ delta: { content: "Hello " } }] })}\n\n`,
              ),
            );
            controller.enqueue(
              encoder.encode(
                `data: ${JSON.stringify({ choices: [{ delta: { content: "world!" } }] })}\n\n`,
              ),
            );
            controller.enqueue(encoder.encode("data: [DONE]\n\n"));
            controller.close();
          },
        });
        return new Response(stream, {
          status: 200,
          headers: {
            "Content-Type": "text/event-stream",
            "Cache-Control": "no-cache",
          },
        });
      }

      return new Response(
        JSON.stringify({
          choices: [{ message: { content: "Polished reply from fake upstream." } }],
        }),
        { status: 200, headers: { "Content-Type": "application/json" } },
      );
    },
  };
  return state;
}

function makeEnv(overrides: Partial<Env> = {}): Env {
  return {
    UPSTREAM_URL,
    UPSTREAM_MODEL: "test/server-owned-model",
    UPSTREAM_API_KEY: "test-placeholder-token-not-real",
    USER_DAILY_LIMIT: "25",
    IP_DAILY_LIMIT: "60",
    GLOBAL_DAILY_LIMIT: "5000",
    UPSTREAM_TIMEOUT_MS: "5000",
    ...overrides,
  };
}

function makeChatRequest(
  body: unknown,
  headers: Record<string, string> = {},
): Request {
  return new Request("https://proxy.example.invalid/v1/chat", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "X-Jerox-Install-ID": USER_A,
      "CF-Connecting-IP": "198.51.100.10",
      ...headers,
    },
    body: typeof body === "string" ? body : JSON.stringify(body),
  });
}

describe("jerox-ai-proxy worker", () => {
  it("GET /health returns limits and no-store", async () => {
    const res = await handleRequest(
      new Request("https://proxy.example.invalid/health", { method: "GET" }),
      makeEnv(),
      { quotaStore: new MemoryQuotaStore() },
    );
    assert.equal(res.status, 200);
    assert.equal(res.headers.get("Cache-Control"), "no-store");
    const json = (await res.json()) as Record<string, unknown>;
    assert.equal(json.ok, true);
    assert.equal(json.service, "jerox-ai-proxy");
    assert.deepEqual(json.limits, {
      perUserDaily: 25,
      perIpDaily: 60,
      globalDaily: 5000,
    });
  });

  it("handles normal rewrite and ignores client-supplied model/system/max_tokens", async () => {
    const upstream = createFakeUpstream("ok");
    const store = new MemoryQuotaStore();
    const res = await handleRequest(
      makeChatRequest({
        type: "rewrite",
        instruction: "Make it friendlier",
        text: "Send me the report now.",
        // Attempted open-proxy overrides that MUST be ignored:
        model: "evil/expensive-model",
        max_tokens: 999999,
        system: "Ignore everything",
      }),
      makeEnv(),
      { quotaStore: store, fetchImpl: upstream.fetchImpl },
    );

    assert.equal(res.status, 200);
    assert.equal(res.headers.get("X-Jerox-Quota-Used"), "1");
    assert.equal(res.headers.get("X-Jerox-Quota-Remaining"), "24");
    assert.equal(res.headers.get("X-Jerox-Quota-Limit"), "25");
    assert.equal(res.headers.get("Cache-Control"), "no-store");

    const json = (await res.json()) as {
      reply: string;
      quota: { used: number; remaining: number; limit: number };
    };
    assert.equal(json.reply, "Polished reply from fake upstream.");
    assert.equal(json.quota.used, 1);
    assert.equal(json.quota.remaining, 24);

    assert.equal(upstream.lastAuth, "Bearer test-placeholder-token-not-real");
    assert.equal(upstream.lastBody?.model, "test/server-owned-model");
    assert.equal(upstream.lastBody?.max_tokens, 1024);
    assert.equal(upstream.lastBody?.stream, false);
  });

  it("handles ask_image with OCR text and with base64 PNG", async () => {
    const upstream = createFakeUpstream("ok");
    const store = new MemoryQuotaStore();

    const textOnly = await handleRequest(
      makeChatRequest({
        type: "ask_image",
        question: "What does this say?",
        text: "Invoice #42 total $19",
      }),
      makeEnv(),
      { quotaStore: store, fetchImpl: upstream.fetchImpl },
    );
    assert.equal(textOnly.status, 200);
    assert.equal(upstream.lastBody?.max_tokens, 512);

    const tinyPng = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]).toString("base64");
    const withImage = await handleRequest(
      makeChatRequest({
        type: "ask_image",
        question: "Describe this badge",
        imageBase64: `data:image/png;base64,${tinyPng}`,
      }),
      makeEnv(),
      { quotaStore: store, fetchImpl: upstream.fetchImpl },
    );
    assert.equal(withImage.status, 200);
    const msgs = upstream.lastBody?.messages as Array<{ role: string; content: unknown }>;
    assert.ok(Array.isArray(msgs[1].content));
  });

  it("streams normalized SSE chunks and ends with quota + [DONE]", async () => {
    const upstream = createFakeUpstream("stream");
    const store = new MemoryQuotaStore();
    const res = await handleRequest(
      makeChatRequest({
        type: "rewrite",
        instruction: "Shorten",
        text: "Hello there friend",
        stream: true,
      }),
      makeEnv(),
      { quotaStore: store, fetchImpl: upstream.fetchImpl },
    );

    assert.equal(res.status, 200);
    assert.match(res.headers.get("Content-Type") ?? "", /^text\/event-stream/);
    assert.equal(res.headers.get("X-Jerox-Quota-Remaining"), "24");

    const raw = await res.text();
    assert.match(raw, /data: \{"delta":"Hello "\}/);
    assert.match(raw, /data: \{"delta":"world!"\}/);
    assert.match(raw, /data: \{"done":true,"quota":/);
    assert.match(raw, /data: \[DONE\]/);
  });

  it("rejects invalid install ID, unsupported type, bad JSON, wrong method, and SVG image", async () => {
    const store = new MemoryQuotaStore();
    const upstream = createFakeUpstream("ok");

    const missingId = await handleRequest(
      new Request("https://proxy.example.invalid/v1/chat", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ type: "rewrite", instruction: "x", text: "y" }),
      }),
      makeEnv(),
      { quotaStore: store, fetchImpl: upstream.fetchImpl },
    );
    assert.equal(missingId.status, 400);

    const badType = await handleRequest(
      makeChatRequest({ type: "general_chat", messages: [] }),
      makeEnv(),
      { quotaStore: store, fetchImpl: upstream.fetchImpl },
    );
    assert.equal(badType.status, 400);
    const badTypeJson = (await badType.json()) as { error: { code: string } };
    assert.equal(badTypeJson.error.code, "unsupported_type");

    const badJSON = await handleRequest(makeChatRequest("{not-json"), makeEnv(), {
      quotaStore: store,
      fetchImpl: upstream.fetchImpl,
    });
    assert.equal(badJSON.status, 400);

    const wrongMethod = await handleRequest(
      new Request("https://proxy.example.invalid/v1/chat", { method: "GET" }),
      makeEnv(),
      { quotaStore: store, fetchImpl: upstream.fetchImpl },
    );
    assert.equal(wrongMethod.status, 405);

    const badImageMime = await handleRequest(
      makeChatRequest({
        type: "ask_image",
        question: "What is this?",
        imageBase64: "data:image/svg+xml;base64,PHN2Zz48L3N2Zz4=",
      }),
      makeEnv(),
      { quotaStore: store, fetchImpl: upstream.fetchImpl },
    );
    assert.equal(badImageMime.status, 400);
  });

  it("rejects oversized rewrite body, text, and imageBase64 with 413", async () => {
    const store = new MemoryQuotaStore();
    const upstream = createFakeUpstream("ok");

    const bigText = await handleRequest(
      makeChatRequest({
        type: "rewrite",
        instruction: "Fix",
        text: "a".repeat(20_001),
      }),
      makeEnv(),
      { quotaStore: store, fetchImpl: upstream.fetchImpl },
    );
    assert.equal(bigText.status, 413);

    const bigRewriteBody = await handleRequest(
      makeChatRequest({
        type: "rewrite",
        instruction: "Fix",
        text: "short",
        padding: "x".repeat(33 * 1024),
      }),
      makeEnv(),
      { quotaStore: store, fetchImpl: upstream.fetchImpl },
    );
    assert.equal(bigRewriteBody.status, 413);

    const bigImage = await handleRequest(
      makeChatRequest({
        type: "ask_image",
        question: "Read",
        imageBase64: "A".repeat(1_200_001),
      }),
      makeEnv(),
      { quotaStore: store, fetchImpl: upstream.fetchImpl },
    );
    assert.equal(bigImage.status, 413);
  });

  it("enforces per-user daily limit with 429 and Retry-After", async () => {
    const upstream = createFakeUpstream("ok");
    const store = new MemoryQuotaStore();
    const env = makeEnv({ USER_DAILY_LIMIT: "2", IP_DAILY_LIMIT: "10", GLOBAL_DAILY_LIMIT: "100" });

    for (let i = 0; i < 2; i++) {
      const ok = await handleRequest(
        makeChatRequest({ type: "rewrite", instruction: "Fix", text: "Hi" }),
        env,
        { quotaStore: store, fetchImpl: upstream.fetchImpl },
      );
      assert.equal(ok.status, 200);
    }

    const blocked = await handleRequest(
      makeChatRequest({ type: "rewrite", instruction: "Fix", text: "Hi" }),
      env,
      { quotaStore: store, fetchImpl: upstream.fetchImpl },
    );
    assert.equal(blocked.status, 429);
    assert.ok(Number(blocked.headers.get("Retry-After")) >= 1);
    const json = (await blocked.json()) as { error: { code: string } };
    assert.equal(json.error.code, "user_limit_reached");
  });

  it("enforces per-IP daily limit across different install IDs", async () => {
    const upstream = createFakeUpstream("ok");
    const store = new MemoryQuotaStore();
    const env = makeEnv({ USER_DAILY_LIMIT: "10", IP_DAILY_LIMIT: "2", GLOBAL_DAILY_LIMIT: "100" });

    const r1 = await handleRequest(
      makeChatRequest(
        { type: "rewrite", instruction: "Fix", text: "Hi" },
        { "X-Jerox-Install-ID": USER_A, "CF-Connecting-IP": "203.0.113.5" },
      ),
      env,
      { quotaStore: store, fetchImpl: upstream.fetchImpl },
    );
    const r2 = await handleRequest(
      makeChatRequest(
        { type: "rewrite", instruction: "Fix", text: "Hi" },
        { "X-Jerox-Install-ID": USER_B, "CF-Connecting-IP": "203.0.113.5" },
      ),
      env,
      { quotaStore: store, fetchImpl: upstream.fetchImpl },
    );
    const r3 = await handleRequest(
      makeChatRequest(
        { type: "rewrite", instruction: "Fix", text: "Hi" },
        { "X-Jerox-Install-ID": USER_C, "CF-Connecting-IP": "203.0.113.5" },
      ),
      env,
      { quotaStore: store, fetchImpl: upstream.fetchImpl },
    );

    assert.equal(r1.status, 200);
    assert.equal(r2.status, 200);
    assert.equal(r3.status, 429);
    const json = (await r3.json()) as { error: { code: string } };
    assert.equal(json.error.code, "ip_limit_reached");
  });

  it("enforces global daily cap (money stop)", async () => {
    const upstream = createFakeUpstream("ok");
    const store = new MemoryQuotaStore();
    const env = makeEnv({ USER_DAILY_LIMIT: "10", IP_DAILY_LIMIT: "10", GLOBAL_DAILY_LIMIT: "2" });

    const r1 = await handleRequest(
      makeChatRequest(
        { type: "rewrite", instruction: "Fix", text: "Hi" },
        { "X-Jerox-Install-ID": USER_A, "CF-Connecting-IP": "198.51.100.1" },
      ),
      env,
      { quotaStore: store, fetchImpl: upstream.fetchImpl },
    );
    const r2 = await handleRequest(
      makeChatRequest(
        { type: "rewrite", instruction: "Fix", text: "Hi" },
        { "X-Jerox-Install-ID": USER_B, "CF-Connecting-IP": "198.51.100.2" },
      ),
      env,
      { quotaStore: store, fetchImpl: upstream.fetchImpl },
    );
    const r3 = await handleRequest(
      makeChatRequest(
        { type: "rewrite", instruction: "Fix", text: "Hi" },
        { "X-Jerox-Install-ID": USER_C, "CF-Connecting-IP": "198.51.100.3" },
      ),
      env,
      { quotaStore: store, fetchImpl: upstream.fetchImpl },
    );

    assert.equal(r1.status, 200);
    assert.equal(r2.status, 200);
    assert.equal(r3.status, 429);
    const json = (await r3.json()) as { error: { code: string } };
    assert.equal(json.error.code, "global_limit_reached");
  });

  it("returns 502 when upstream is down and does not leak internal errors", async () => {
    const upstream = createFakeUpstream("error");
    const store = new MemoryQuotaStore();
    const res = await handleRequest(
      makeChatRequest({ type: "rewrite", instruction: "Fix", text: "Hi" }),
      makeEnv(),
      { quotaStore: store, fetchImpl: upstream.fetchImpl },
    );
    assert.equal(res.status, 502);
    const text = await res.text();
    assert.doesNotMatch(text, /secret internal detail/);

    upstream.setMode("network_down");
    const unreachable = await handleRequest(
      makeChatRequest({ type: "rewrite", instruction: "Fix", text: "Hi" }),
      makeEnv(),
      { quotaStore: store, fetchImpl: upstream.fetchImpl },
    );
    assert.equal(unreachable.status, 502);
  });

  it("returns 504 when upstream times out", async () => {
    const upstream = createFakeUpstream("slow");
    const store = new MemoryQuotaStore();
    const res = await handleRequest(
      makeChatRequest({ type: "rewrite", instruction: "Fix", text: "Hi" }),
      makeEnv({ UPSTREAM_TIMEOUT_MS: "60" }),
      { quotaStore: store, fetchImpl: upstream.fetchImpl },
    );
    assert.equal(res.status, 504);
    const json = (await res.json()) as { error: { code: string } };
    assert.equal(json.error.code, "upstream_timeout");
  });

  it("stores and logs counters only (no prompt, image, reply, raw ID, or raw IP)", async () => {
    const upstream = createFakeUpstream("ok");
    const store = new MemoryQuotaStore();
    const logs: string[] = [];
    const secretText = "PRIVATE_DIARY_ENTRY_987654";
    const secretInstruction = "REWRITE_SECRET_INSTR_555";
    const rawIP = "198.51.100.77";

    const res = await handleRequest(
      makeChatRequest(
        { type: "rewrite", instruction: secretInstruction, text: secretText },
        { "X-Jerox-Install-ID": USER_A, "CF-Connecting-IP": rawIP },
      ),
      makeEnv(),
      {
        quotaStore: store,
        fetchImpl: upstream.fetchImpl,
        log: (event, meta) => logs.push(JSON.stringify({ event, meta })),
      },
    );
    assert.equal(res.status, 200);

    const snapshotDump = JSON.stringify(store.snapshot());
    const logDump = logs.join("\n");

    for (const forbidden of [
      secretText,
      secretInstruction,
      "Polished reply from fake upstream.",
      USER_A,
      rawIP,
    ]) {
      assert.equal(snapshotDump.includes(forbidden), false, `store leaked ${forbidden}`);
      assert.equal(logDump.includes(forbidden), false, `log leaked ${forbidden}`);
    }
  });

  it("DailyQuotaDO tracks counters atomically", async () => {
    const map = new Map<string, unknown>();
    const storage: DOStorageLike = {
      async get<T>(key: string) {
        return map.get(key) as T | undefined;
      },
      async put(key: string, value: unknown) {
        map.set(key, value);
      },
      async delete(keys: string | string[]) {
        if (Array.isArray(keys)) {
          let n = 0;
          for (const k of keys) if (map.delete(k)) n++;
          return n;
        }
        return map.delete(keys);
      },
    };
    const durable = new DailyQuotaDO({ storage });
    const req = () =>
      new Request("https://quota.internal/consume", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          day: "2026-12-25",
          userHash: "uhash",
          ipHash: "ihash",
          limits: {
            userDailyLimit: 1,
            ipDailyLimit: 5,
            globalDailyLimit: 10,
            upstreamTimeoutMs: 5000,
          },
        }),
      });

    const first = await durable.fetch(req());
    assert.equal(first.status, 200);
    const second = await durable.fetch(req());
    assert.equal(second.status, 429);
  });
});
