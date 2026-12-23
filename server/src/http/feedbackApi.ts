/**
 * Player feedback and automatic error reports (2026-12-23).
 *
 *   POST /feedback       body { message, category?, contact?, context? }
 *                        -> { ok, id, at, kind: "feedback" }
 *   POST /error-report   body { message, source?, stack?, context? }
 *                        -> { ok, id, at, kind: "error" }
 *   GET  /reports?key=<FEEDBACK_KEY>&kind=&limit=50
 *                        -> { ok, total, entries[] } (newest first)
 *   OPTIONS on any path  -> 204 with CORS headers
 *
 * The game page and this API share one origin on the Fly.io deployment, so the
 * feedback button and the automatic error reports work without setup. Every
 * POST body is limited in size, the message is required, the context object is
 * cleaned and clamped by the store, and each client address gets a small
 * per-minute budget. Reading the reports back needs FEEDBACK_KEY on the
 * server; without it GET /reports answers 404.
 */
import type { IncomingMessage, ServerResponse } from "node:http";
import { FeedbackStore, type FeedbackEntry, type ReportKind } from "../persistence/FeedbackStore.js";

const DEFAULT_MAX_BODY_BYTES = 16 * 1024;
const DEFAULT_RATE_LIMIT = 30;
const DEFAULT_RATE_WINDOW_MS = 60_000;
const MAX_FEEDBACK_CHARS = 1000;
const MAX_ERROR_CHARS = 2000;
const MAX_CONTACT_CHARS = 80;
const MAX_STACK_CHARS = 2000;
const FEEDBACK_CATEGORIES = new Set(["bug", "idea", "other"]);
const ERROR_SOURCES = new Set(["script", "promise", "console", "other"]);
const MAX_TRACKED_CLIENTS = 2000;

export interface FeedbackApiOptions {
  /** Secret for GET /reports (FEEDBACK_KEY). Empty: reading over HTTP is off. */
  adminKey?: string;
  now?: () => number;
  /** POST reports allowed per client address per window. */
  rateLimit?: number;
  rateWindowMs?: number;
  maxBodyBytes?: number;
}

export type FeedbackHandler = (req: IncomingMessage, res: ServerResponse) => boolean;

interface RateState {
  windowStart: number;
  count: number;
}

function corsHeaders(): Record<string, string> {
  return {
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
    "Access-Control-Allow-Headers": "content-type",
  };
}

function sendJson(res: ServerResponse, status: number, body: unknown, extra: Record<string, string> = {}): void {
  const payload = Buffer.from(JSON.stringify(body), "utf8");
  res.writeHead(status, {
    "Content-Type": "application/json; charset=utf-8",
    "Content-Length": payload.length,
    "Cache-Control": "no-store",
    "X-Content-Type-Options": "nosniff",
    ...corsHeaders(),
    ...extra,
  });
  res.end(payload);
}

function bad(res: ServerResponse, status: number, error: string, extra: Record<string, string> = {}): void {
  sendJson(res, status, { ok: false, error }, extra);
}

function readBody(req: IncomingMessage, maxBytes: number): Promise<string | null> {
  return new Promise((resolve) => {
    const chunks: Buffer[] = [];
    let size = 0;
    let done = false;
    req.on("data", (chunk: Buffer) => {
      if (done) return;
      size += chunk.length;
      if (size > maxBytes) {
        done = true;
        resolve(null);
        return;
      }
      chunks.push(chunk);
    });
    req.on("end", () => {
      if (!done) resolve(Buffer.concat(chunks).toString("utf8"));
    });
    req.on("error", () => {
      if (!done) resolve(null);
    });
  });
}

function parseJsonObject(raw: string): Record<string, unknown> | null {
  try {
    const parsed: unknown = JSON.parse(raw);
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) return null;
    return parsed as Record<string, unknown>;
  } catch {
    return null;
  }
}

function clientAddress(req: IncomingMessage): string {
  const forwarded = req.headers["x-forwarded-for"];
  const first = Array.isArray(forwarded) ? forwarded[0] : forwarded;
  if (typeof first === "string" && first.trim() !== "") return (first.split(",")[0] ?? "").trim().slice(0, 60);
  return (req.socket.remoteAddress ?? "unknown").slice(0, 60);
}

function cleanText(value: unknown, maxLength: number): string {
  if (typeof value !== "string") return "";
  return value
    .replace(/[\u0000-\u0008\u000b-\u001f\u007f]/g, " ")
    .replace(/\r\n?/g, "\n")
    .replace(/[ \t]+/g, " ")
    .trim()
    .slice(0, maxLength);
}

/**
 * Builds the request handler for `/feedback`, `/error-report` and `/reports`.
 * Returns false for other paths so the caller can continue with static files.
 */
export function createFeedbackHandler(store: FeedbackStore, options: FeedbackApiOptions = {}): FeedbackHandler {
  const adminKey = (options.adminKey ?? "").trim();
  const now = options.now ?? (() => Date.now());
  const rateLimit = Math.max(1, Math.floor(options.rateLimit ?? DEFAULT_RATE_LIMIT));
  const rateWindowMs = Math.max(1000, Math.floor(options.rateWindowMs ?? DEFAULT_RATE_WINDOW_MS));
  const maxBodyBytes = Math.max(256, Math.floor(options.maxBodyBytes ?? DEFAULT_MAX_BODY_BYTES));
  const clients = new Map<string, RateState>();

  const allowed = (req: IncomingMessage): { ok: boolean; retryAfterSec: number } => {
    const key = clientAddress(req);
    const nowMs = now();
    const state = clients.get(key);
    if (!state || nowMs - state.windowStart >= rateWindowMs) {
      if (clients.size >= MAX_TRACKED_CLIENTS) {
        for (const [addr, s] of clients) {
          if (nowMs - s.windowStart >= rateWindowMs) clients.delete(addr);
        }
      }
      clients.set(key, { windowStart: nowMs, count: 1 });
      return { ok: true, retryAfterSec: 0 };
    }
    if (state.count >= rateLimit) {
      return { ok: false, retryAfterSec: Math.max(1, Math.ceil((state.windowStart + rateWindowMs - nowMs) / 1000)) };
    }
    state.count += 1;
    return { ok: true, retryAfterSec: 0 };
  };

  const handlePost = (req: IncomingMessage, res: ServerResponse, pathname: string): void => {
    void (async () => {
      const gate = allowed(req);
      if (!gate.ok) {
        bad(res, 429, "Too many reports. Try again later.", { "Retry-After": String(gate.retryAfterSec) });
        return;
      }
      const raw = await readBody(req, maxBodyBytes);
      if (raw === null) {
        bad(res, 413, "Request body is too large.");
        return;
      }
      const body = parseJsonObject(raw);
      if (!body) {
        bad(res, 400, "Expected a JSON object.");
        return;
      }
      const isError = pathname === "/error-report";
      const message = cleanText(body.message, isError ? MAX_ERROR_CHARS : MAX_FEEDBACK_CHARS);
      if (!message) {
        bad(res, 400, isError ? "An error message is required." : "A feedback message is required.");
        return;
      }
      let category = "other";
      let contact = "";
      let stack = "";
      if (isError) {
        const source = typeof body.source === "string" ? body.source.trim().toLowerCase() : "";
        category = ERROR_SOURCES.has(source) ? source : "other";
        stack = cleanText(body.stack, MAX_STACK_CHARS);
      } else {
        const rawCategory = typeof body.category === "string" ? body.category.trim().toLowerCase() : "";
        category = FEEDBACK_CATEGORIES.has(rawCategory) ? rawCategory : "other";
        contact = cleanText(body.contact, MAX_CONTACT_CHARS);
      }
      const kind: ReportKind = isError ? "error" : "feedback";
      const entry = store.add({ kind, message, category, contact, stack, context: body.context });
      if (!entry) {
        bad(res, 400, "The report could not be stored.");
        return;
      }
      sendJson(res, 200, { ok: true, id: entry.id, at: entry.at, kind: entry.kind });
    })();
  };

  const handleList = (req: IncomingMessage, res: ServerResponse, url: URL): void => {
    if (!adminKey) {
      bad(res, 404, "Reports are not enabled.");
      return;
    }
    const key = (url.searchParams.get("key") ?? "").trim();
    if (key !== adminKey) {
      bad(res, 403, "Wrong reports key.");
      return;
    }
    const limitRaw = Number(url.searchParams.get("limit") ?? "50");
    const limit = Number.isFinite(limitRaw) ? limitRaw : 50;
    const kindRaw = (url.searchParams.get("kind") ?? "").trim().toLowerCase();
    const kind: ReportKind | null = kindRaw === "feedback" || kindRaw === "error" ? kindRaw : null;
    const entries: FeedbackEntry[] = store.list({ limit, kind });
    sendJson(res, 200, { ok: true, total: store.count, entries });
  };

  return (req: IncomingMessage, res: ServerResponse): boolean => {
    let url: URL;
    try {
      url = new URL(req.url ?? "/", "http://localhost");
    } catch {
      return false;
    }
    const pathname = url.pathname;
    if (pathname !== "/feedback" && pathname !== "/error-report" && pathname !== "/reports") return false;
    const method = req.method ?? "GET";
    if (method === "OPTIONS") {
      res.writeHead(204, { ...corsHeaders(), "Access-Control-Max-Age": "600", "Content-Length": 0 });
      res.end();
      return true;
    }
    if (pathname === "/reports") {
      if (method !== "GET") {
        bad(res, 405, "Use GET /reports.", { Allow: "GET, OPTIONS" });
        return true;
      }
      handleList(req, res, url);
      return true;
    }
    if (method !== "POST") {
      bad(res, 405, `Use POST ${pathname}.`, { Allow: "POST, OPTIONS" });
      return true;
    }
    handlePost(req, res, pathname);
    return true;
  };
}
