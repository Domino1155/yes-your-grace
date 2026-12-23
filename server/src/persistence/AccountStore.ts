/**
 * Accounts and sessions (2026-12-23).
 *
 * A player account is a name and a password. The name is 3-20 characters of
 * letters, digits or underscore and unique without regard to case. The
 * password is 8-64 characters and is stored only as a salted scrypt hash
 * (`scrypt$N$r$p$salt$hash`, 16-byte random salt, 32-byte key).
 *
 * Sign-in creates a random session token (192 bits, base64url). The database
 * stores only its SHA-256 hash (`sessions.token_hash`), so a database leak
 * does not leak usable tokens. Sessions expire after 30 days; signing out
 * deletes the session row.
 */
import { createHash, randomBytes, scryptSync, timingSafeEqual } from "node:crypto";
import type { Db } from "../db/db.js";

export const USERNAME_PATTERN = /^[a-zA-Z0-9_]{3,20}$/;
export const PASSWORD_MIN_LENGTH = 8;
export const PASSWORD_MAX_LENGTH = 64;
export const SESSION_TTL_MS = 30 * 24 * 60 * 60 * 1000;

const SCRYPT_N = 16384;
const SCRYPT_R = 8;
const SCRYPT_P = 1;
const SCRYPT_KEY_LENGTH = 32;
const SCRYPT_MAXMEM = 64 * 1024 * 1024;

export interface Account {
  id: string;
  username: string;
  createdAt: number;
  lastLoginAt: number;
}

export interface AccountSession {
  /** Raw session token: sent to the client once and never stored in plain form. */
  token: string;
  account: Account;
  expiresAt: number;
}

export type RegisterResult = { ok: true; session: AccountSession } | { ok: false; error: "bad_username" | "bad_password" | "username_taken" };
export type LoginResult = { ok: true; session: AccountSession } | { ok: false; error: "wrong_login" };

interface AccountRow {
  id: string;
  username: string;
  username_lower: string;
  password_hash: string;
  created_at: number | string;
  last_login_at: number | string;
}

interface SessionRow extends AccountRow {
  token_hash: string;
  expires_at: number | string;
  account_id: string;
}

function accountFromRow(row: AccountRow): Account {
  return {
    id: String(row.id),
    username: String(row.username),
    createdAt: Number(row.created_at),
    lastLoginAt: Number(row.last_login_at),
  };
}

export function cleanUsername(value: unknown): string {
  return typeof value === "string" ? value.trim() : "";
}

/** True for a well-formed account name (3-20 letters, digits or underscore). */
export function validUsername(name: string): boolean {
  return USERNAME_PATTERN.test(name);
}

/** True for an acceptable password length (8-64 characters; any characters allowed). */
export function validPassword(password: unknown): password is string {
  return typeof password === "string" && password.length >= PASSWORD_MIN_LENGTH && password.length <= PASSWORD_MAX_LENGTH;
}

/** Salted scrypt hash: `scrypt$N$r$p$<salt hex>$<hash hex>`. */
export function hashPassword(password: string, salt: Buffer = randomBytes(16)): string {
  const key = scryptSync(password, salt, SCRYPT_KEY_LENGTH, { N: SCRYPT_N, r: SCRYPT_R, p: SCRYPT_P, maxmem: SCRYPT_MAXMEM });
  return `scrypt$${SCRYPT_N}$${SCRYPT_R}$${SCRYPT_P}$${salt.toString("hex")}$${key.toString("hex")}`;
}

/** Checks a password against a stored hash in constant time. */
export function verifyPassword(password: string, stored: string): boolean {
  const parts = stored.split("$");
  if (parts.length !== 6 || parts[0] !== "scrypt") return false;
  const n = Number(parts[1]);
  const r = Number(parts[2]);
  const p = Number(parts[3]);
  const salt = Buffer.from(parts[4] ?? "", "hex");
  const expected = Buffer.from(parts[5] ?? "", "hex");
  if (!Number.isInteger(n) || !Number.isInteger(r) || !Number.isInteger(p) || salt.length === 0 || expected.length === 0) return false;
  try {
    const actual = scryptSync(password, salt, expected.length, { N: n, r, p, maxmem: SCRYPT_MAXMEM });
    return actual.length === expected.length && timingSafeEqual(actual, expected);
  } catch {
    return false;
  }
}

/** SHA-256 hex of a session token (what the database stores). */
export function hashToken(token: string): string {
  return createHash("sha256").update(token, "utf8").digest("hex");
}

function newToken(): string {
  return randomBytes(24).toString("base64url");
}

function newAccountId(): string {
  return `a_${randomBytes(9).toString("hex")}`;
}

export class AccountStore {
  constructor(private readonly db: Db) {}

  private isUniqueViolation(error: unknown): boolean {
    const message = error instanceof Error ? error.message : String(error);
    return /unique/i.test(message) || /duplicate key/i.test(message);
  }

  private async createSession(account: Account, nowMs: number): Promise<AccountSession> {
    const token = newToken();
    const expiresAt = nowMs + SESSION_TTL_MS;
    await this.db.run("INSERT INTO sessions (token_hash, account_id, created_at, expires_at, last_seen_at) VALUES (?, ?, ?, ?, ?)", [
      hashToken(token),
      account.id,
      nowMs,
      expiresAt,
      nowMs,
    ]);
    return { token, account, expiresAt };
  }

  /**
   * Creates an account and signs it in. The name is unique without regard to
   * case. Passwords need 8-64 characters.
   */
  async register(usernameInput: unknown, password: unknown, nowMs: number = Date.now()): Promise<RegisterResult> {
    const username = cleanUsername(usernameInput);
    if (!validUsername(username)) return { ok: false, error: "bad_username" };
    if (!validPassword(password)) return { ok: false, error: "bad_password" };
    const passwordHash = hashPassword(password);
    const account: Account = { id: newAccountId(), username, createdAt: nowMs, lastLoginAt: nowMs };
    try {
      await this.db.transaction(async (tx) => {
        const existing = await tx.get<{ id: string }>("SELECT id FROM accounts WHERE username_lower = ?", [username.toLowerCase()]);
        if (existing) throw new Error("username_taken");
        await tx.run("INSERT INTO accounts (id, username, username_lower, password_hash, created_at, last_login_at) VALUES (?, ?, ?, ?, ?, ?)", [
          account.id,
          account.username,
          username.toLowerCase(),
          passwordHash,
          nowMs,
          nowMs,
        ]);
      });
    } catch (error) {
      if ((error instanceof Error && error.message === "username_taken") || this.isUniqueViolation(error)) {
        return { ok: false, error: "username_taken" };
      }
      throw error;
    }
    const session = await this.createSession(account, nowMs);
    return { ok: true, session };
  }

  /** Signs in with name and password. A wrong name and a wrong password give the same answer. */
  async login(usernameInput: unknown, password: unknown, nowMs: number = Date.now()): Promise<LoginResult> {
    const username = cleanUsername(usernameInput);
    if (!validUsername(username) || typeof password !== "string" || password.length === 0 || password.length > 256) {
      return { ok: false, error: "wrong_login" };
    }
    const row = await this.db.get<AccountRow>(
      "SELECT id, username, username_lower, password_hash, created_at, last_login_at FROM accounts WHERE username_lower = ?",
      [username.toLowerCase()],
    );
    if (!row) {
      // Spend the same work as a real check so timing does not reveal taken names.
      verifyPassword(password, "scrypt$16384$8$1$00000000000000000000000000000000$0000000000000000000000000000000000000000000000000000000000000000");
      return { ok: false, error: "wrong_login" };
    }
    if (!verifyPassword(password, String(row.password_hash))) {
      return { ok: false, error: "wrong_login" };
    }
    const account = accountFromRow(row);
    account.lastLoginAt = nowMs;
    await this.db.run("UPDATE accounts SET last_login_at = ? WHERE id = ?", [nowMs, account.id]);
    await this.db.run("DELETE FROM sessions WHERE account_id = ? AND expires_at <= ?", [account.id, nowMs]);
    const session = await this.createSession(account, nowMs);
    return { ok: true, session };
  }

  /** Returns the account behind a raw session token, or null for an unknown or expired token. */
  async sessionFor(token: string, nowMs: number = Date.now()): Promise<{ account: Account; expiresAt: number } | null> {
    if (typeof token !== "string" || token.length < 16 || token.length > 200) return null;
    const tokenHash = hashToken(token);
    const row = await this.db.get<SessionRow>(
      "SELECT s.token_hash, s.expires_at, s.account_id, a.id, a.username, a.username_lower, a.password_hash, a.created_at, a.last_login_at " +
        "FROM sessions s JOIN accounts a ON a.id = s.account_id WHERE s.token_hash = ?",
      [tokenHash],
    );
    if (!row) return null;
    const expiresAt = Number(row.expires_at);
    if (expiresAt <= nowMs) {
      await this.db.run("DELETE FROM sessions WHERE token_hash = ?", [tokenHash]);
      return null;
    }
    await this.db.run("UPDATE sessions SET last_seen_at = ? WHERE token_hash = ?", [nowMs, tokenHash]);
    return { account: accountFromRow(row), expiresAt };
  }

  /** Deletes one session. Returns true when a session was removed. */
  async logout(token: string): Promise<boolean> {
    if (typeof token !== "string" || token.length < 16 || token.length > 200) return false;
    const removed = await this.db.run("DELETE FROM sessions WHERE token_hash = ?", [hashToken(token)]);
    return removed > 0;
  }

  /** Removes every expired session (housekeeping). Returns the number removed. */
  async removeExpiredSessions(nowMs: number = Date.now()): Promise<number> {
    return this.db.run("DELETE FROM sessions WHERE expires_at <= ?", [nowMs]);
  }

  async count(): Promise<number> {
    const row = await this.db.get<{ n: number | string }>("SELECT COUNT(*) AS n FROM accounts");
    return Number(row?.n ?? 0);
  }

  async byId(id: string): Promise<Account | null> {
    const row = await this.db.get<AccountRow>("SELECT id, username, username_lower, password_hash, created_at, last_login_at FROM accounts WHERE id = ?", [id]);
    return row ? accountFromRow(row) : null;
  }
}
