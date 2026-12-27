// Atomic daily quota tracking.
// Privacy contract: stores integer counters ONLY, keyed by UTC day + SHA-256 hash.
// Never stores prompts, images, replies, raw install IDs, or raw IP addresses.

import type { LimitsConfig } from "./validation.ts";

export interface QuotaSnapshot {
  day: string;
  used: number;
  limit: number;
  remaining: number;
  resetAt: string;
}

export type QuotaResult =
  | { allowed: true; quota: QuotaSnapshot }
  | {
      allowed: false;
      code: "user_limit_reached" | "ip_limit_reached" | "global_limit_reached";
      message: string;
      retryAfterSeconds: number;
      quota: QuotaSnapshot;
    };

export interface QuotaStore {
  consume(
    userHash: string,
    ipHash: string,
    limits: LimitsConfig,
    now?: Date,
  ): Promise<QuotaResult>;
}

export function utcDayKey(now: Date = new Date()): string {
  return now.toISOString().slice(0, 10);
}

export function nextUtcMidnight(now: Date = new Date()): Date {
  return new Date(
    Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate() + 1, 0, 0, 0, 0),
  );
}

export function secondsUntilReset(now: Date = new Date()): number {
  const diffMs = nextUtcMidnight(now).getTime() - now.getTime();
  return Math.max(1, Math.ceil(diffMs / 1000));
}

export function quotaHeaders(quota: QuotaSnapshot): Record<string, string> {
  return {
    "X-Jerox-Quota-Limit": String(quota.limit),
    "X-Jerox-Quota-Used": String(quota.used),
    "X-Jerox-Quota-Remaining": String(quota.remaining),
    "X-Jerox-Quota-Reset": quota.resetAt,
  };
}

/**
 * In-memory quota store for deterministic local unit tests.
 */
export class MemoryQuotaStore implements QuotaStore {
  private readonly counts = new Map<string, number>();

  async consume(
    userHash: string,
    ipHash: string,
    limits: LimitsConfig,
    now: Date = new Date(),
  ): Promise<QuotaResult> {
    const day = utcDayKey(now);
    const resetAt = nextUtcMidnight(now).toISOString();
    const retryAfterSeconds = secondsUntilReset(now);

    const globalKey = `g:${day}`;
    const ipKey = `ip:${day}:${ipHash}`;
    const userKey = `u:${day}:${userHash}`;

    const globalUsed = this.counts.get(globalKey) ?? 0;
    const ipUsed = this.counts.get(ipKey) ?? 0;
    const userUsed = this.counts.get(userKey) ?? 0;

    if (globalUsed >= limits.globalDailyLimit) {
      return {
        allowed: false,
        code: "global_limit_reached",
        message: "Jerox AI daily service limit has been reached. Try again after UTC midnight or add your own API key in Settings.",
        retryAfterSeconds,
        quota: {
          day,
          used: Math.min(userUsed, limits.userDailyLimit),
          limit: limits.userDailyLimit,
          remaining: Math.max(0, limits.userDailyLimit - userUsed),
          resetAt,
        },
      };
    }

    if (ipUsed >= limits.ipDailyLimit) {
      return {
        allowed: false,
        code: "ip_limit_reached",
        message: "Daily limit reached for this network. Try again tomorrow or add your own API key in Settings.",
        retryAfterSeconds,
        quota: {
          day,
          used: Math.min(userUsed, limits.userDailyLimit),
          limit: limits.userDailyLimit,
          remaining: Math.max(0, limits.userDailyLimit - userUsed),
          resetAt,
        },
      };
    }

    if (userUsed >= limits.userDailyLimit) {
      return {
        allowed: false,
        code: "user_limit_reached",
        message: `You reached today's free limit of ${limits.userDailyLimit} requests. Try again tomorrow or add your own API key in Settings.`,
        retryAfterSeconds,
        quota: {
          day,
          used: userUsed,
          limit: limits.userDailyLimit,
          remaining: 0,
          resetAt,
        },
      };
    }

    const nextUserUsed = userUsed + 1;
    this.counts.set(globalKey, globalUsed + 1);
    this.counts.set(ipKey, ipUsed + 1);
    this.counts.set(userKey, nextUserUsed);

    return {
      allowed: true,
      quota: {
        day,
        used: nextUserUsed,
        limit: limits.userDailyLimit,
        remaining: Math.max(0, limits.userDailyLimit - nextUserUsed),
        resetAt,
      },
    };
  }

  /** Inspection helper for privacy tests: returns a copy of stored keys/values. */
  snapshot(): Record<string, number> {
    return Object.fromEntries(this.counts.entries());
  }
}

/**
 * Minimal Durable Object storage interface so this module compiles without @cloudflare/workers-types.
 */
export interface DOStorageLike {
  get<T = unknown>(key: string): Promise<T | undefined>;
  put(key: string, value: unknown): Promise<void>;
  delete(keys: string | string[]): Promise<boolean | number>;
}

export interface DOStateLike {
  storage: DOStorageLike;
}

export interface DONamespaceLike {
  idFromName(name: string): unknown;
  get(id: unknown): { fetch(input: string | Request, init?: RequestInit): Promise<Response> };
}

/**
 * Cloudflare Durable Object for atomic daily counters.
 * One instance per UTC day (`idFromName(utcDayKey())`) guarantees the global money stop
 * cannot be overshot by concurrent requests across PoPs.
 */
export class DailyQuotaDO {
  private readonly storage: DOStorageLike;

  constructor(state: DOStateLike) {
    this.storage = state.storage;
  }

  async fetch(request: Request): Promise<Response> {
    if (request.method !== "POST") {
      return new Response("Method Not Allowed", { status: 405 });
    }

    const body = (await request.json()) as {
      day: string;
      userHash: string;
      ipHash: string;
      limits: LimitsConfig;
    };

    const now = new Date();
    const day = body.day || utcDayKey(now);
    const resetAt = nextUtcMidnight(now).toISOString();
    const retryAfterSeconds = secondsUntilReset(now);

    const globalKey = `g:${day}`;
    const ipKey = `ip:${day}:${body.ipHash}`;
    const userKey = `u:${day}:${body.userHash}`;

    const [globalRaw, ipRaw, userRaw] = await Promise.all([
      this.storage.get<number>(globalKey),
      this.storage.get<number>(ipKey),
      this.storage.get<number>(userKey),
    ]);

    const globalUsed = globalRaw ?? 0;
    const ipUsed = ipRaw ?? 0;
    const userUsed = userRaw ?? 0;
    const limits = body.limits;

    let result: QuotaResult;
    if (globalUsed >= limits.globalDailyLimit) {
      result = {
        allowed: false,
        code: "global_limit_reached",
        message: "Jerox AI daily service limit has been reached. Try again after UTC midnight or add your own API key in Settings.",
        retryAfterSeconds,
        quota: {
          day,
          used: Math.min(userUsed, limits.userDailyLimit),
          limit: limits.userDailyLimit,
          remaining: Math.max(0, limits.userDailyLimit - userUsed),
          resetAt,
        },
      };
    } else if (ipUsed >= limits.ipDailyLimit) {
      result = {
        allowed: false,
        code: "ip_limit_reached",
        message: "Daily limit reached for this network. Try again tomorrow or add your own API key in Settings.",
        retryAfterSeconds,
        quota: {
          day,
          used: Math.min(userUsed, limits.userDailyLimit),
          limit: limits.userDailyLimit,
          remaining: Math.max(0, limits.userDailyLimit - userUsed),
          resetAt,
        },
      };
    } else if (userUsed >= limits.userDailyLimit) {
      result = {
        allowed: false,
        code: "user_limit_reached",
        message: `You reached today's free limit of ${limits.userDailyLimit} requests. Try again tomorrow or add your own API key in Settings.`,
        retryAfterSeconds,
        quota: {
          day,
          used: userUsed,
          limit: limits.userDailyLimit,
          remaining: 0,
          resetAt,
        },
      };
    } else {
      const nextUserUsed = userUsed + 1;
      await Promise.all([
        this.storage.put(globalKey, globalUsed + 1),
        this.storage.put(ipKey, ipUsed + 1),
        this.storage.put(userKey, nextUserUsed),
      ]);
      result = {
        allowed: true,
        quota: {
          day,
          used: nextUserUsed,
          limit: limits.userDailyLimit,
          remaining: Math.max(0, limits.userDailyLimit - nextUserUsed),
          resetAt,
        },
      };
    }

    return new Response(JSON.stringify(result), {
      status: result.allowed ? 200 : 429,
      headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
    });
  }
}

export class DurableObjectQuotaStore implements QuotaStore {
  private readonly namespace: DONamespaceLike;

  constructor(namespace: DONamespaceLike) {
    this.namespace = namespace;
  }

  async consume(
    userHash: string,
    ipHash: string,
    limits: LimitsConfig,
    now: Date = new Date(),
  ): Promise<QuotaResult> {
    const day = utcDayKey(now);
    const id = this.namespace.idFromName(day);
    const stub = this.namespace.get(id);
    const response = await stub.fetch("https://quota.internal/consume", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ day, userHash, ipHash, limits }),
    });
    return (await response.json()) as QuotaResult;
  }
}
