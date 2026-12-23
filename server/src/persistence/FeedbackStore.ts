/**
 * Player feedback and automatic error reports (2026-12-23; database-backed
 * since the accounts/cloud-save/database change, same day).
 *
 * The store keeps the newest reports from players in memory and inserts each
 * report into the database table `reports` (SQLite or PostgreSQL), so reports
 * survive a server restart. Each report is clamped and cleaned before it is
 * stored: message text, a small category, an optional contact line and a
 * bounded context object (browser, screen, game state, recent errors).
 *
 * Reading the reports back: `GET /reports?key=<key>` when FEEDBACK_KEY is set
 * on the server, or the database itself / a backup file.
 */
import { randomBytes } from "node:crypto";
import path from "node:path";
import type { Db } from "../db/db.js";
import { openDatabase } from "../db/db.js";

export type ReportKind = "feedback" | "error";

const DEFAULT_MAX_ENTRIES = 500;
const DEFAULT_LIST_LIMIT = 50;
const MAX_LIST_LIMIT = 200;
const MAX_MESSAGE_CHARS = 2000;
const MAX_CONTACT_CHARS = 80;
const MAX_CATEGORY_CHARS = 16;
const MAX_CONTEXT_KEYS = 40;
const MAX_CONTEXT_DEPTH = 3;
const MAX_CONTEXT_STRING = 200;
const MAX_CONTEXT_ITEMS = 20;
const MAX_CONTEXT_JSON = 4000;
const KEY_PATTERN = /^[a-zA-Z0-9_]{1,32}$/;

export interface FeedbackEntry {
  /** Short report id, for example "r_m4x1k2_a1b2c3". */
  id: string;
  kind: ReportKind;
  /** Server time when the report arrived (epoch ms). */
  at: number;
  /** Feedback text or error message. */
  message: string;
  /** Feedback: bug | idea | other. Error: script | promise | console | other. */
  category: string;
  /** Optional contact line (feedback only). */
  contact: string;
  /** Stack trace or extra detail (error reports only). */
  stack: string;
  /** Bounded game state, browser and device details from the client. */
  context: Record<string, unknown>;
}

export interface FeedbackInput {
  kind: ReportKind;
  message: string;
  category?: string;
  contact?: string;
  stack?: string;
  context?: unknown;
}

export interface FeedbackStoreOptions {
  /** Shared database handle. */
  db?: Db | null;
  /** SQLite file path (convenience for tests and tools). Ignored when `db` is given. */
  path?: string | null;
  now?: () => number;
  /** Maximum reports kept (oldest drop first). Default 500. */
  maxEntries?: number;
}

export interface FeedbackListOptions {
  limit?: number;
  kind?: ReportKind | null;
}

/** Single-line text: control characters become spaces, runs collapse, cut to maxLength. */
export function cleanLine(value: unknown, maxLength: number): string {
  if (typeof value !== "string") return "";
  return value
    .replace(/[\u0000-\u001f\u007f]/g, " ")
    .replace(/\s+/g, " ")
    .trim()
    .slice(0, maxLength);
}

/** Multi-line text (messages and stacks): keeps newlines, drops other control characters. */
export function cleanBlock(value: unknown, maxLength: number): string {
  if (typeof value !== "string") return "";
  return value
    .replace(/\r\n?/g, "\n")
    .replace(/[\u0000-\u0008\u000b-\u001f\u007f]/g, " ")
    .replace(/[ \t]+/g, " ")
    .replace(/ \n/g, "\n")
    .replace(/\n{3,}/g, "\n\n")
    .trim()
    .slice(0, maxLength);
}

function cleanValue(value: unknown, depth: number): unknown {
  if (value === null) return null;
  if (typeof value === "string") return cleanLine(value, MAX_CONTEXT_STRING);
  if (typeof value === "number") return Number.isFinite(value) ? Math.round(value * 100) / 100 : 0;
  if (typeof value === "boolean") return value;
  if (Array.isArray(value) && depth < MAX_CONTEXT_DEPTH) {
    return value.slice(0, MAX_CONTEXT_ITEMS).map((item) => cleanValue(item, depth + 1));
  }
  if (value && typeof value === "object" && depth < MAX_CONTEXT_DEPTH) {
    const out: Record<string, unknown> = {};
    let count = 0;
    for (const [key, item] of Object.entries(value as Record<string, unknown>)) {
      if (count >= MAX_CONTEXT_ITEMS) break;
      if (!KEY_PATTERN.test(key)) continue;
      out[key] = cleanValue(item, depth + 1);
      count += 1;
    }
    return out;
  }
  return "";
}

/**
 * Cleans an untrusted context object: simple keys only, bounded depth, items,
 * string length and total JSON size (later keys are dropped when too big).
 */
export function sanitizeContext(value: unknown): Record<string, unknown> {
  if (!value || typeof value !== "object" || Array.isArray(value)) return {};
  const raw = value as Record<string, unknown>;
  const out: Record<string, unknown> = {};
  let keys = 0;
  for (const [key, item] of Object.entries(raw)) {
    if (keys >= MAX_CONTEXT_KEYS) break;
    if (!KEY_PATTERN.test(key)) continue;
    out[key] = cleanValue(item, 1);
    keys += 1;
    if (JSON.stringify(out).length > MAX_CONTEXT_JSON) {
      delete out[key];
      break;
    }
  }
  return out;
}

function cleanCategory(value: unknown): string {
  const text = cleanLine(value, MAX_CATEGORY_CHARS).toLowerCase();
  return /^[a-z][a-z0-9_-]{0,15}$/.test(text) ? text : "other";
}

function newReportId(nowMs: number): string {
  return `r_${nowMs.toString(36)}_${randomBytes(3).toString("hex")}`;
}

interface FeedbackRow {
  id: string;
  seq: number | string;
  at: number | string;
  kind: string;
  category: string;
  message: string;
  contact: string;
  stack: string;
  context: string;
  profile_key: string;
}

/** Cleans one untrusted report row (from the old JSON files or a client). Returns null when it has no message. */
export function normalizeFeedbackEntry(raw: unknown): FeedbackEntry | null {
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) return null;
  const e = raw as Record<string, unknown>;
  const message = cleanBlock(e.message, MAX_MESSAGE_CHARS);
  if (!message) return null;
  const at = typeof e.at === "number" && Number.isFinite(e.at) ? Math.max(0, Math.round(e.at)) : 0;
  const id = cleanLine(e.id, 40) || newReportId(at);
  return {
    id,
    kind: e.kind === "error" ? "error" : "feedback",
    at,
    message,
    category: cleanCategory(e.category),
    contact: cleanLine(e.contact, MAX_CONTACT_CHARS),
    stack: cleanBlock(e.stack, MAX_MESSAGE_CHARS),
    context: sanitizeContext(e.context),
  };
}

function parseContext(raw: unknown): Record<string, unknown> {
  if (typeof raw !== "string" || raw === "") return {};
  try {
    return sanitizeContext(JSON.parse(raw));
  } catch {
    return {};
  }
}

export class FeedbackStore {
  private readonly now: () => number;
  private readonly explicitDb: Db | null;
  private readonly filePath: string | null;
  private readonly maxEntries: number;
  private db: Db | null = null;
  private initPromise: Promise<void> | null = null;
  private entries: FeedbackEntry[] = [];
  private seq = 0;
  private writeCount = 0;
  private loadError = "";
  private pending: Promise<void> = Promise.resolve();

  constructor(options: FeedbackStoreOptions = {}) {
    this.now = options.now ?? (() => Date.now());
    this.explicitDb = options.db ?? null;
    this.filePath = options.path ? path.resolve(options.path) : null;
    this.maxEntries = Math.max(1, Math.floor(options.maxEntries ?? DEFAULT_MAX_ENTRIES));
  }

  get path(): string | null {
    return this.filePath;
  }

  get writes(): number {
    return this.writeCount;
  }

  get error(): string {
    return this.loadError;
  }

  get count(): number {
    return this.entries.length;
  }

  /** True when a database is attached (false for a memory-only test store). */
  get persistent(): boolean {
    return this.db !== null;
  }

  /** Attaches the database, creates tables when needed and loads the stored reports. */
  init(): Promise<void> {
    if (this.initPromise) return this.initPromise;
    this.initPromise = this.openAndLoad();
    return this.initPromise;
  }

  private async openAndLoad(): Promise<void> {
    if (!this.explicitDb && !this.filePath) return;
    if (this.explicitDb) {
      this.db = this.explicitDb;
    } else if (this.filePath) {
      try {
        this.db = await openDatabase({ path: this.filePath });
      } catch (error) {
        this.loadError = (error as Error).message;
        this.db = await openDatabase({ path: ":memory:" });
      }
    }
    const openError = this.loadError;
    await this.reload();
    if (openError) this.loadError = openError;
  }

  /** Re-reads the newest reports from the database, oldest first in memory. */
  async reload(): Promise<void> {
    if (!this.db) return;
    this.entries = [];
    this.loadError = "";
    try {
      const rows = await this.db.all<FeedbackRow>(
        "SELECT id, seq, at, kind, category, message, contact, stack, context, profile_key FROM reports ORDER BY seq ASC",
      );
      let maxSeq = 0;
      for (const row of rows) {
        const entry = normalizeFeedbackEntry({
          id: row.id,
          kind: row.kind,
          at: Number(row.at),
          message: row.message,
          category: row.category,
          contact: row.contact,
          stack: row.stack,
          context: parseContext(row.context),
        });
        if (!entry) continue;
        this.entries.push(entry);
        maxSeq = Math.max(maxSeq, Number(row.seq) || 0);
      }
      if (this.entries.length > this.maxEntries) {
        this.entries = this.entries.slice(this.entries.length - this.maxEntries);
      }
      this.seq = maxSeq;
    } catch (error) {
      this.loadError = (error as Error).message;
    }
  }

  /** Waits until every queued database write has finished. */
  async flush(): Promise<void> {
    await this.pending;
  }

  /** Closes a database this store opened itself (a shared database stays open). */
  async close(): Promise<void> {
    await this.flush();
    if (this.db && !this.explicitDb) await this.db.close();
    this.db = null;
    this.initPromise = null;
  }

  /** Stores one report. Returns null when the message is empty (nothing stored). */
  add(input: FeedbackInput): FeedbackEntry | null {
    const message = cleanBlock(input.message, MAX_MESSAGE_CHARS);
    if (!message) return null;
    const nowMs = this.now();
    const entry: FeedbackEntry = {
      id: newReportId(nowMs),
      kind: input.kind === "error" ? "error" : "feedback",
      at: nowMs,
      message,
      category: cleanCategory(input.category),
      contact: cleanLine(input.contact, MAX_CONTACT_CHARS),
      stack: cleanBlock(input.stack, MAX_MESSAGE_CHARS),
      context: sanitizeContext(input.context),
    };
    this.entries.push(entry);
    if (this.entries.length > this.maxEntries) {
      this.entries = this.entries.slice(this.entries.length - this.maxEntries);
    }
    this.persist(entry);
    return entry;
  }

  /** Reports, newest first. `limit` is clamped to 1..200 (default 50). */
  list(options: FeedbackListOptions = {}): FeedbackEntry[] {
    const wanted = Math.floor(Number(options.limit ?? DEFAULT_LIST_LIMIT));
    const limit = Number.isFinite(wanted) ? Math.min(MAX_LIST_LIMIT, Math.max(1, wanted)) : DEFAULT_LIST_LIMIT;
    const kind = options.kind ?? null;
    const out: FeedbackEntry[] = [];
    for (let i = this.entries.length - 1; i >= 0 && out.length < limit; i -= 1) {
      const entry = this.entries[i];
      if (!entry) continue;
      if (kind && entry.kind !== kind) continue;
      out.push({ ...entry, context: { ...entry.context } });
    }
    return out;
  }

  /** Inserts the report into the database and drops rows past `maxEntries`. */
  private persist(entry: FeedbackEntry): void {
    this.writeCount += 1;
    this.seq += 1;
    const db = this.db;
    if (!db) return;
    const seq = this.seq;
    const keep = this.maxEntries;
    const params = [entry.id, seq, entry.at, entry.kind, entry.category, entry.message, entry.contact, entry.stack, JSON.stringify(entry.context), ""];
    this.pending = this.pending
      .then(async () => {
        await db.run(
          "INSERT INTO reports (id, seq, at, kind, category, message, contact, stack, context, profile_key) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
          params,
        );
        await db.run("DELETE FROM reports WHERE seq NOT IN (SELECT seq FROM reports ORDER BY seq DESC LIMIT ?)", [keep]);
      })
      .catch((error: unknown) => {
        this.loadError = (error as Error).message;
      });
  }
}
