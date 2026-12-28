// Strict request validation and server-owned prompt builders for Jerox AI Proxy.
// Prevents the Worker from acting as an open general-purpose LLM proxy.

export type RequestType = "rewrite" | "ask_image";

export interface LimitsConfig {
  userDailyLimit: number;
  ipDailyLimit: number;
  globalDailyLimit: number;
  upstreamTimeoutMs: number;
}

export const BODY_LIMIT_REWRITE_BYTES = 32 * 1024; // 32 KB
export const BODY_LIMIT_ASK_IMAGE_BYTES = 1_536 * 1024; // 1.5 MB
export const MAX_TEXT_CHARS = 20_000;
export const MAX_INSTRUCTION_CHARS = 1_000;
export const MAX_QUESTION_CHARS = 1_000;
export const MAX_IMAGE_BASE64_CHARS = 1_200_000;
export const MAX_TOKENS_REWRITE = 1024;
export const MAX_TOKENS_ASK_IMAGE = 512;

export const ALLOWED_IMAGE_MIME = new Set([
  "image/png",
  "image/jpeg",
  "image/webp",
]);

const UUID_V4_RE =
  /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

const BASE64_RE = /^[A-Za-z0-9+/]+={0,2}$/;

export interface RewriteRequest {
  type: "rewrite";
  text: string;
  instruction: string;
  stream: boolean;
}

export interface AskImageRequest {
  type: "ask_image";
  question: string;
  text: string;
  imageBase64?: string;
  imageMime?: "image/png" | "image/jpeg" | "image/webp";
  stream: boolean;
}

export type ValidatedChatRequest = RewriteRequest | AskImageRequest;

export interface ValidationError {
  status: number;
  code: string;
  message: string;
}

export function isValidInstallID(value: string | null): value is string {
  if (!value) return false;
  return UUID_V4_RE.test(value.trim());
}

export function parsePositiveInt(
  raw: string | undefined,
  fallback: number,
): number {
  if (!raw) return fallback;
  const parsed = Number.parseInt(raw, 10);
  return Number.isFinite(parsed) && parsed > 0 ? parsed : fallback;
}

export async function sha256Hex(input: string): Promise<string> {
  const bytes = new TextEncoder().encode(input);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  const arr = new Uint8Array(digest);
  let out = "";
  for (let i = 0; i < arr.length; i++) {
    out += arr[i].toString(16).padStart(2, "0");
  }
  return out;
}

export function parseChatPayload(
  raw: unknown,
  byteLength: number,
): { ok: true; value: ValidatedChatRequest } | { ok: false; error: ValidationError } {
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) {
    return {
      ok: false,
      error: {
        status: 400,
        code: "invalid_json",
        message: "Request body must be a JSON object.",
      },
    };
  }

  const obj = raw as Record<string, unknown>;
  const type = obj.type;
  const stream = obj.stream === true;

  if (type === "rewrite") {
    if (byteLength > BODY_LIMIT_REWRITE_BYTES) {
      return {
        ok: false,
        error: {
          status: 413,
          code: "payload_too_large",
          message: "Rewrite request body exceeds the 32 KB limit.",
        },
      };
    }

    const text = typeof obj.text === "string" ? obj.text : "";
    const instruction = typeof obj.instruction === "string" ? obj.instruction.trim() : "";

    if (!text.trim()) {
      return {
        ok: false,
        error: {
          status: 400,
          code: "missing_text",
          message: "Field 'text' is required.",
        },
      };
    }
    if (text.length > MAX_TEXT_CHARS) {
      return {
        ok: false,
        error: {
          status: 413,
          code: "text_too_large",
          message: `Field 'text' exceeds the ${MAX_TEXT_CHARS} character limit.`,
        },
      };
    }
    if (!instruction) {
      return {
        ok: false,
        error: {
          status: 400,
          code: "missing_instruction",
          message: "Field 'instruction' is required.",
        },
      };
    }
    if (instruction.length > MAX_INSTRUCTION_CHARS) {
      return {
        ok: false,
        error: {
          status: 413,
          code: "instruction_too_large",
          message: `Field 'instruction' exceeds the ${MAX_INSTRUCTION_CHARS} character limit.`,
        },
      };
    }

    return {
      ok: true,
      value: { type: "rewrite", text, instruction, stream },
    };
  }

  if (type === "ask_image") {
    if (byteLength > BODY_LIMIT_ASK_IMAGE_BYTES) {
      return {
        ok: false,
        error: {
          status: 413,
          code: "payload_too_large",
          message: "ask_image request body exceeds the 1.5 MB limit.",
        },
      };
    }

    const question = typeof obj.question === "string" ? obj.question.trim() : "";
    const text = typeof obj.text === "string" ? obj.text : "";
    const rawImage = typeof obj.imageBase64 === "string" ? obj.imageBase64.trim() : "";

    if (!question) {
      return {
        ok: false,
        error: {
          status: 400,
          code: "missing_question",
          message: "Field 'question' is required.",
        },
      };
    }
    if (question.length > MAX_QUESTION_CHARS) {
      return {
        ok: false,
        error: {
          status: 413,
          code: "question_too_large",
          message: `Field 'question' exceeds the ${MAX_QUESTION_CHARS} character limit.`,
        },
      };
    }
    if (text.length > MAX_TEXT_CHARS) {
      return {
        ok: false,
        error: {
          status: 413,
          code: "text_too_large",
          message: `Field 'text' exceeds the ${MAX_TEXT_CHARS} character limit.`,
        },
      };
    }

    let imageBase64: string | undefined;
    let imageMime: "image/png" | "image/jpeg" | "image/webp" | undefined;

    if (rawImage) {
      let encoded = rawImage;
      let mime = typeof obj.imageMime === "string" ? obj.imageMime.trim().toLowerCase() : "image/png";

      if (rawImage.startsWith("data:")) {
        const commaIdx = rawImage.indexOf(",");
        if (commaIdx === -1) {
          return {
            ok: false,
            error: {
              status: 400,
              code: "invalid_image",
              message: "Invalid image data URL.",
            },
          };
        }
        const meta = rawImage.slice(5, commaIdx);
        const parts = meta.split(";");
        mime = (parts[0] || "").trim().toLowerCase();
        if (!parts.includes("base64")) {
          return {
            ok: false,
            error: {
              status: 400,
              code: "invalid_image",
              message: "Image data URL must be base64-encoded.",
            },
          };
        }
        encoded = rawImage.slice(commaIdx + 1).trim();
      }

      if (!ALLOWED_IMAGE_MIME.has(mime)) {
        return {
          ok: false,
          error: {
            status: 400,
            code: "unsupported_image_type",
            message: "Only PNG, JPEG, and WebP images are supported.",
          },
        };
      }
      if (encoded.length > MAX_IMAGE_BASE64_CHARS) {
        return {
          ok: false,
          error: {
            status: 413,
            code: "image_too_large",
            message: `Field 'imageBase64' exceeds the ${MAX_IMAGE_BASE64_CHARS} character limit.`,
          },
        };
      }
      const compact = encoded.replace(/\s+/g, "");
      if (!compact || !BASE64_RE.test(compact)) {
        return {
          ok: false,
          error: {
            status: 400,
            code: "invalid_image",
            message: "Image payload is not valid base64.",
          },
        };
      }
      imageBase64 = compact;
      imageMime = mime as "image/png" | "image/jpeg" | "image/webp";
    }

    if (!text.trim() && !imageBase64) {
      return {
        ok: false,
        error: {
          status: 400,
          code: "missing_context",
          message: "ask_image requires either 'text' (OCR) or 'imageBase64'.",
        },
      };
    }

    return {
      ok: true,
      value: {
        type: "ask_image",
        question,
        text,
        imageBase64,
        imageMime,
        stream,
      },
    };
  }

  return {
    ok: false,
    error: {
      status: 400,
      code: "unsupported_type",
      message: "Field 'type' must be 'rewrite' or 'ask_image'.",
    },
  };
}

/**
 * Server-owned upstream request body builder.
 * Ignores any client-supplied model, system prompt, temperature, or max_tokens.
 */
export function buildUpstreamBody(
  req: ValidatedChatRequest,
  model: string,
): Record<string, unknown> {
  if (req.type === "rewrite") {
    return {
      model,
      stream: req.stream,
      max_tokens: MAX_TOKENS_REWRITE,
      messages: [
        {
          role: "system",
          content:
            "You are Jerox's text rewriting assistant. Follow the user's rewrite instruction faithfully. Return only the rewritten text without preamble or extra commentary.",
        },
        {
          role: "user",
          content: `Instruction: ${req.instruction}\n\nText:\n${req.text}`,
        },
      ],
    };
  }

  const systemContent =
    "You are Jerox's Circle-to-Ask assistant. Answer clearly and concisely based only on the circled screen content. Start directly with the answer.";

  if (req.imageBase64 && req.imageMime) {
    const parts: Array<Record<string, unknown>> = [
      {
        type: "text",
        text: req.text.trim()
          ? `Question: ${req.question}\n\nDetected screen text:\n${req.text}`
          : `Question: ${req.question}`,
      },
      {
        type: "image_url",
        image_url: {
          url: `data:${req.imageMime};base64,${req.imageBase64}`,
        },
      },
    ];
    return {
      model,
      stream: req.stream,
      max_tokens: MAX_TOKENS_ASK_IMAGE,
      messages: [
        { role: "system", content: systemContent },
        { role: "user", content: parts },
      ],
    };
  }

  return {
    model,
    stream: req.stream,
    max_tokens: MAX_TOKENS_ASK_IMAGE,
    messages: [
      { role: "system", content: systemContent },
      {
        role: "user",
        content: `Question: ${req.question}\n\nCircled text:\n${req.text}`,
      },
    ],
  };
}
