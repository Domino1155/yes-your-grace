/**
 * Accounts and cloud saves (2026-12-23): HTTP routes.
 *
 *   POST /auth/register   body { username, password }
 *                         -> 200 { ok, token, account: { id, username, createdAt } }
 *                            400 { ok:false, error: "bad_username" | "bad_password" }
 *                            409 { ok:false, error: "username_taken" }
 *   POST /auth/login      body { username, password }
 *                         -> 200 { ok, token, account }
 *                            401 { ok:false, error: "wrong_login" }
 *   POST /auth/logout     Authorization: Bearer <token>  -> 200 { ok }
 *   GET  /auth/me         Authorization: Bearer <token>  -> 200 { ok, account, cloud }
 *                            401 { ok:false, error: "no_session" }
 *   POST /profile/sync    Authorization: Bearer <token>  body { profile: {...} }
 *                         -> 200 { ok, profile, key, created, merged, updatedAt }
 *                            401 { ok:false, error: "no_session" }
 *                            400 { ok:false, error: "bad_body" }
 *   OPTIONS on any path   -> 204 with CORS headers
 *
 * The session token is sent in the `Authorization: Bearer <token>` header.
 * CORS allows any origin (the game page and the API share one origin on the
 * Fly.io deployment; other copies of the page use `?server=`). Request bodies
 * are size-limited and every client address gets a small request budget.
 * ~/cloud is the player's profile (the same row as their online profile).
 */
import type { IncomingMessage, ServerResponse } from "node:http";
import type { Logger } from "../logger.js";
import type { Account, AccountStore } from "../persistence/AccountStore.js";
import type { ProfileStore } from "../persistence/ProfileStore.js";

const AUTH_BODY_LIMIT = 4 * 1024;
const SYNC_BODY_LIMIT = 64 * 1024;
const AUTH_RATE_LIMIT = 20;
const AUTH_RATE_WINDOW_MS = 10 * 60_000;
const SYNC_RATE_LIMIT = 120;
const SYNC_RATE_WINDOW_MS = 60_000;
const MAX_TRACKED_CLIENTS = 2000;

export interface AccountApiOptions {
  now?: () => number;
  logger?: Logger;
}

export type AccountHandler = (req: IncomingMessage, res: ServerResponse) => boolean;

interface RateState {
  windowStart: number;
  count: number;
}

function corsHeaders(): Record<string, string> {
  return {
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
    "Access-Control-Allow-Headers": "content-type, authorization",
  };
}

function sendJson(res: ServerResponse, status: number, body: unknown, extra: Record<string, string> = {}): void {
  if (res.headersSent) return;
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

/** The token from `Authorization: Bearer <token>`, or "". */
export function bearerToken(req: IncomingMessage): string {
  const header = req.headers.authorization;
  const raw = Array.isArray(header) ? header[0] : header;
  if (typeof raw !== "string") return "";
  const match = /^Bearer\s+(\S+)$/i.exec(raw.trim());
  return match?.[1] ?? "";
}

function publicAccount(account: Account): { id: string; username: string; createdAt: number } {
  return { id: account.id, username: account.username, createdAt: account.createdAt };
}

/**
 * Builds the request handler for the account and cloud-save routes. Returns
 * false for other paths so the caller can continue with the next handler.
 */
export function createAccountHandler(accounts: AccountStore, profiles: ProfileStore, options: AccountApiOptions = {}): AccountHandler {
  const now = options.now ?? (() => Date.now());
  const logger = options.logger ?? null;
  const authClients = new Map<string, RateState>();
  const syncClients = new Map<string, RateState>();

  const allowed = (table: Map<string, RateState>, req: IncomingMessage, limit: number, windowMs: number): { ok: boolean; retryAfterSec: number } => {
    const key = clientAddress(req);
    const nowMs = now();
    const state = table.get(key);
    if (!state || nowMs - state.windowStart >= windowMs) {
      if (table.size >= MAX_TRACKED_CLIENTS) {
        for (const [addr, s] of table) {
          if (nowMs - s.windowStart >= windowMs) table.delete(addr);
        }
      }
      table.set(key, { windowStart: nowMs, count: 1 });
      return { ok: true, retryAfterSec: 0 };
    }
    if (state.count >= limit) {
      return { ok: false, retryAfterSec: Math.max(1, Math.ceil((state.windowStart + windowMs - nowMs) / 1000)) };
    }
    state.count += 1;
    return { ok: true, retryAfterSec: 0 };
  };

  const handleRegister = async (req: IncomingMessage, res: ServerResponse): Promise<void> => {
    const gate = allowed(authClients, req, AUTH_RATE_LIMIT, AUTH_RATE_WINDOW_MS);
    if (!gate.ok) {
      bad(res, 429, "rate_limited", { "Retry-After": String(gate.retryAfterSec) });
      return;
    }
    const raw = await readBody(req, AUTH_BODY_LIMIT);
    if (raw === null) {
      bad(res, 413, "too_large");
      return;
    }
    const body = parseJsonObject(raw);
    if (!body) {
      bad(res, 400, "bad_body");
      return;
    }
    const result = await accounts.register(body.username, body.password, now());
    if (!result.ok) {
      bad(res, result.error === "username_taken" ? 409 : 400, result.error);
      return;
    }
    logger?.info("Account created", { username: result.session.account.username });
    sendJson(res, 200, { ok: true, token: result.session.token, account: publicAccount(result.session.account) });
  };

  const handleLogin = async (req: IncomingMessage, res: ServerResponse): Promise<void> => {
    const gate = allowed(authClients, req, AUTH_RATE_LIMIT, AUTH_RATE_WINDOW_MS);
    if (!gate.ok) {
      bad(res, 429, "rate_limited", { "Retry-After": String(gate.retryAfterSec) });
      return;
    }
    const raw = await readBody(req, AUTH_BODY_LIMIT);
    if (raw === null) {
      bad(res, 413, "too_large");
      return;
    }
    const body = parseJsonObject(raw);
    if (!body) {
      bad(res, 400, "bad_body");
      return;
    }
    const result = await accounts.login(body.username, body.password, now());
    if (!result.ok) {
      bad(res, 401, "wrong_login");
      return;
    }
    sendJson(res, 200, { ok: true, token: result.session.token, account: publicAccount(result.session.account) });
  };

  const handleLogout = async (req: IncomingMessage, res: ServerResponse): Promise<void> => {
    const token = bearerToken(req);
    if (token) await accounts.logout(token);
    sendJson(res, 200, { ok: true });
  };

  const handleMe = async (req: IncomingMessage, res: ServerResponse): Promise<void> => {
    const token = bearerToken(req);
    const session = token ? await accounts.sessionFor(token, now()) : null;
    if (!session) {
      bad(res, 401, "no_session");
      return;
    }
    const row = await profiles.accountRow(session.account.id);
    sendJson(res, 200, {
      ok: true,
      account: publicAccount(session.account),
      cloud: { hasSave: row !== null, updatedAt: row ? row.updatedAt : null },
    });
  };

  const handleSync = async (req: IncomingMessage, res: ServerResponse): Promise<void> => {
    const token = bearerToken(req);
    const session = token ? await accounts.sessionFor(token, now()) : null;
    if (!session) {
      bad(res, 401, "no_session");
      return;
    }
    const gate = allowed(syncClients, req, SYNC_RATE_LIMIT, SYNC_RATE_WINDOW_MS);
    if (!gate.ok) {
      bad(res, 429, "rate_limited", { "Retry-After": String(gate.retryAfterSec) });
      return;
    }
    const raw = await readBody(req, SYNC_BODY_LIMIT);
    if (raw === null) {
      bad(res, 413, "too_large");
      return;
    }
    const body = parseJsonObject(raw);
    if (!body || !body.profile || typeof body.profile !== "object" || Array.isArray(body.profile)) {
      bad(res, 400, "bad_body");
      return;
    }
    const incoming = body.profile as Record<string, unknown>;
    const result = await profiles.syncCloudProfile(session.account.id, incoming, incoming.profileKey);
    sendJson(res, 200, {
      ok: true,
      key: result.key,
      profile: result.profile,
      created: result.created,
      merged: result.merged,
      updatedAt: result.updatedAt,
    });
  };

  const run = (work: () => Promise<void>, res: ServerResponse): void => {
    void work().catch((error: unknown) => {
      logger?.warn("Account request failed", { error: error instanceof Error ? error.message : String(error) });
      bad(res, 500, "server_error");
    });
  };

  return (req: IncomingMessage, res: ServerResponse): boolean => {
    let url: URL;
    try {
      url = new URL(req.url ?? "/", "http://localhost");
    } catch {
      return false;
    }
    const pathname = url.pathname;
    const routes = new Set(["/auth/register", "/auth/login", "/auth/logout", "/auth/me", "/profile/sync"]);
    if (!routes.has(pathname)) return false;
    const method = req.method ?? "GET";
    if (method === "OPTIONS") {
      res.writeHead(204, { ...corsHeaders(), "Access-Control-Max-Age": "600", "Content-Length": 0 });
      res.end();
      return true;
    }
    if (pathname === "/auth/me") {
      if (method !== "GET") {
        bad(res, 405, "method_not_allowed", { Allow: "GET, OPTIONS" });
        return true;
      }
      run(() => handleMe(req, res), res);
      return true;
    }
    if (method !== "POST") {
      bad(res, 405, "method_not_allowed", { Allow: "POST, OPTIONS" });
      return true;
    }
    if (pathname === "/auth/register") run(() => handleRegister(req, res), res);
    else if (pathname === "/auth/login") run(() => handleLogin(req, res), res);
    else if (pathname === "/auth/logout") run(() => handleLogout(req, res), res);
    else run(() => handleSync(req, res), res);
    return true;
  };
}
