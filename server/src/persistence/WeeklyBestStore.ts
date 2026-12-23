/**
 * Replay rewards + 2026-12-23 (accounts, cloud saves and database): the
 * online weekly best-time list.
 *
 * The store keeps the best clear time of each player for each mission and
 * hero in the current ISO week (UTC, Monday 00:00 to next Monday 00:00). It
 * keeps the current week in memory and persists every change to the database
 * table `weekly_bests` (one row per week, mission, hero and player identity).
 * Only the current week is listed; rows of older weeks are deleted on the
 * next record, so the list starts again every Monday.
 */
import path from "node:path";
import type { Db } from "../db/db.js";
import { openDatabase } from "../db/db.js";

const DAY_MS = 24 * 60 * 60 * 1000;
const MAX_NAME_LENGTH = 24;
const MAX_ID_LENGTH = 64;
const DEFAULT_LIMIT = 10;
const MAX_ENTRIES_PER_WEEK = 2000;

export interface WeekWindow {
  /** ISO week id, for example "2026-W52". */
  weekId: string;
  /** Monday 00:00:00 UTC of this week (epoch ms). */
  weekStartMs: number;
  /** Next Monday 00:00:00 UTC (epoch ms). */
  weekEndMs: number;
}

export interface WeeklyBestEntry {
  name: string;
  heroId: string;
  seconds: number;
  at: number;
  /** Hero rank id from the mission medal rules ("S".."D"). */
  rank: string;
  /** Medal score of that run. */
  score: number;
}

interface StoredEntry extends WeeklyBestEntry {
  missionId: string;
  weekId: string;
  identity: string;
}

interface RankedEntry extends WeeklyBestListEntry {
  identity: string;
}

export interface WeeklyBestRecordInput {
  missionId: string;
  heroId: string;
  name: string;
  /** Stable player identity (profile key when present). */
  identity: string;
  seconds: number;
  rank: string;
  score: number;
}

export interface WeeklyBestListEntry {
  place: number;
  name: string;
  heroId: string;
  seconds: number;
  rank: string;
  score: number;
}

export interface WeeklyBestYou {
  place: number;
  seconds: number;
  heroId: string;
}

export interface WeeklyBestList extends WeekWindow {
  missionId: string;
  /** Hero id filter that was applied, or null for all heroes. */
  heroId: string | null;
  entries: WeeklyBestListEntry[];
  total: number;
  you: WeeklyBestYou | null;
}

export interface WeeklyBestStoreOptions {
  /** Shared database handle. */
  db?: Db | null;
  /** SQLite file path (convenience for tests and tools). Ignored when `db` is given. */
  path?: string | null;
  now?: () => number;
  /** Number of entries returned by list (default 10). */
  limit?: number;
}

export interface WeeklyBestRecordResult {
  entry: WeeklyBestListEntry | null;
  improved: boolean;
  week: WeekWindow;
}

interface WeeklyRow {
  week_id: string;
  mission_id: string;
  hero_id: string;
  identity: string;
  name: string;
  seconds: number | string;
  at: number | string;
  rank: string;
  score: number | string;
}

function finiteAtLeast(value: unknown, fallback: number): number {
  return typeof value === "number" && Number.isFinite(value) ? Math.max(0, value) : Math.max(0, fallback);
}

function cleanText(value: unknown, maxLength: number): string {
  if (typeof value !== "string") return "";
  // Drop control characters, collapse spaces and cut to the limit.
  return value
    .replace(/[\u0000-\u001f\u007f]/g, " ")
    .replace(/\s+/g, " ")
    .trim()
    .slice(0, maxLength);
}

function cleanIdentity(value: unknown): string {
  const text = cleanText(value, MAX_ID_LENGTH);
  return text.replace(/[^a-zA-Z0-9_:-]/g, "");
}

function cleanRank(value: unknown): string {
  const text = typeof value === "string" ? value.trim().toUpperCase() : "";
  return /^[A-Z][A-Z0-9_-]{0,7}$/.test(text) ? text : "D";
}

/** ISO week window (UTC) that contains `nowMs`. */
export function isoWeekWindow(nowMs: number): WeekWindow {
  const date = new Date(nowMs);
  const dayStart = Date.UTC(date.getUTCFullYear(), date.getUTCMonth(), date.getUTCDate());
  const mondayOffset = (date.getUTCDay() + 6) % 7; // Monday = 0 ... Sunday = 6
  const weekStartMs = dayStart - mondayOffset * DAY_MS;
  const weekEndMs = weekStartMs + 7 * DAY_MS;
  // ISO week number: the Thursday of the week decides the ISO year and week.
  const thursday = new Date(weekStartMs + 3 * DAY_MS);
  const isoYear = thursday.getUTCFullYear();
  const firstThursday = new Date(Date.UTC(isoYear, 0, 4));
  const firstOffset = (firstThursday.getUTCDay() + 6) % 7;
  firstThursday.setUTCDate(firstThursday.getUTCDate() - firstOffset + 3);
  const week = 1 + Math.round((thursday.getTime() - firstThursday.getTime()) / (7 * DAY_MS));
  return { weekId: `${isoYear}-W${String(week).padStart(2, "0")}`, weekStartMs, weekEndMs };
}

function entryFromRow(row: WeeklyRow, weekId: string): StoredEntry {
  return {
    missionId: cleanText(row.mission_id, MAX_ID_LENGTH),
    weekId: cleanText(row.week_id, 16) || weekId,
    identity: cleanIdentity(row.identity),
    name: cleanText(row.name, MAX_NAME_LENGTH) || "HERO",
    heroId: cleanText(row.hero_id, MAX_ID_LENGTH),
    seconds: Math.round(finiteAtLeast(Number(row.seconds), 0) * 100) / 100,
    at: Math.round(finiteAtLeast(Number(row.at), 0)),
    rank: cleanRank(row.rank),
    score: Math.max(0, Math.floor(finiteAtLeast(Number(row.score), 0))),
  };
}

export class WeeklyBestStore {
  private readonly now: () => number;
  private readonly explicitDb: Db | null;
  private readonly filePath: string | null;
  private readonly limit: number;
  private db: Db | null = null;
  private initPromise: Promise<void> | null = null;
  /** Entries per week id (current week only). */
  private weeks = new Map<string, StoredEntry[]>();
  private writeCount = 0;
  private loadError = "";
  private pending: Promise<void> = Promise.resolve();

  constructor(options: WeeklyBestStoreOptions = {}) {
    this.now = options.now ?? (() => Date.now());
    this.explicitDb = options.db ?? null;
    this.filePath = options.path ? path.resolve(options.path) : null;
    this.limit = Math.max(1, Math.floor(options.limit ?? DEFAULT_LIMIT));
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

  /** Entries of the current week held in memory. */
  get currentCount(): number {
    return this.weeks.get(isoWeekWindow(this.now()).weekId)?.length ?? 0;
  }

  /** Attaches the database, creates tables when needed and loads the current week. */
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

  /** Reads the current week from the database. */
  async reload(): Promise<void> {
    if (!this.db) return;
    this.weeks.clear();
    this.loadError = "";
    try {
      const week = isoWeekWindow(this.now());
      const rows = await this.db.all<WeeklyRow>(
        "SELECT week_id, mission_id, hero_id, identity, name, seconds, at, rank, score FROM weekly_bests WHERE week_id = ? ORDER BY at ASC",
        [week.weekId],
      );
      const entries: StoredEntry[] = [];
      for (const row of rows) {
        const entry = entryFromRow(row, week.weekId);
        if (!entry.missionId || !entry.heroId || !entry.identity) continue;
        entries.push(entry);
      }
      if (entries.length > 0) this.weeks.set(week.weekId, entries.slice(0, MAX_ENTRIES_PER_WEEK));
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

  private queueWrite(work: () => Promise<void>): void {
    this.pending = this.pending.then(work).catch((error: unknown) => {
      this.loadError = (error as Error).message;
    });
  }

  /** Writes one entry and drops the rows of older weeks. */
  private persistEntry(entry: StoredEntry): void {
    const db = this.db;
    if (!db) return;
    const row: WeeklyRow = {
      week_id: entry.weekId,
      mission_id: entry.missionId,
      hero_id: entry.heroId,
      identity: entry.identity,
      name: entry.name,
      seconds: entry.seconds,
      at: entry.at,
      rank: entry.rank,
      score: entry.score,
    };
    this.queueWrite(async () => {
      await db.run("DELETE FROM weekly_bests WHERE week_id <> ?", [row.week_id]);
      await db.run(
        "INSERT INTO weekly_bests (week_id, mission_id, hero_id, identity, name, seconds, at, rank, score) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?) " +
          "ON CONFLICT(week_id, mission_id, hero_id, identity) DO UPDATE SET name = excluded.name, seconds = excluded.seconds, at = excluded.at, rank = excluded.rank, score = excluded.score",
        [row.week_id, row.mission_id, row.hero_id, row.identity, row.name, row.seconds, row.at, row.rank, row.score],
      );
    });
  }

  /**
   * Records a successful clear time. Keeps the best (lowest) time of each
   * identity for each mission and hero in the current week.
   */
  record(input: WeeklyBestRecordInput): WeeklyBestRecordResult {
    const nowMs = this.now();
    const week = isoWeekWindow(nowMs);
    const missionId = cleanText(input.missionId, MAX_ID_LENGTH);
    const heroId = cleanText(input.heroId, MAX_ID_LENGTH);
    const identity = cleanIdentity(input.identity) || "guest";
    const seconds = Math.round(finiteAtLeast(input.seconds, 0) * 100) / 100;
    const name = cleanText(input.name, MAX_NAME_LENGTH) || "HERO";
    const rank = cleanRank(input.rank);
    const score = Math.max(0, Math.floor(finiteAtLeast(input.score, 0)));
    if (!missionId || !heroId) return { entry: null, improved: false, week };

    // Only the current week is kept; an old week is dropped when a new one starts.
    for (const id of [...this.weeks.keys()]) {
      if (id !== week.weekId) this.weeks.delete(id);
    }
    const entries = this.weeks.get(week.weekId) ?? [];
    const index = entries.findIndex((e) => e.missionId === missionId && e.heroId === heroId && e.identity === identity);
    const prev = index >= 0 ? entries[index] : undefined;
    if (prev) {
      if (seconds > prev.seconds || (seconds === prev.seconds && score <= prev.score)) {
        // Same or slower time: keep the stored best, but refresh the display name.
        if (name !== prev.name) {
          prev.name = name;
          this.weeks.set(week.weekId, entries);
          this.writeCount += 1;
          this.persistEntry(prev);
        }
        return { entry: this.mineFor(week, missionId, identity), improved: false, week };
      }
      entries[index] = { missionId, weekId: week.weekId, identity, name, heroId, seconds, at: nowMs, rank, score };
    } else {
      if (entries.length >= MAX_ENTRIES_PER_WEEK) {
        return { entry: null, improved: false, week };
      }
      entries.push({ missionId, weekId: week.weekId, identity, name, heroId, seconds, at: nowMs, rank, score });
    }
    this.weeks.set(week.weekId, entries);
    this.writeCount += 1;
    this.persistEntry(entries[index >= 0 ? index : entries.length - 1] as StoredEntry);
    return { entry: this.mineFor(week, missionId, identity), improved: true, week };
  }

  /** Current week's best-time list for one mission, best (lowest) time first. */
  list(missionIdInput: string, options: { heroId?: string | null; identity?: string | null; limit?: number } = {}): WeeklyBestList {
    const week = isoWeekWindow(this.now());
    const missionId = cleanText(missionIdInput, MAX_ID_LENGTH);
    const heroId = options.heroId ? cleanText(options.heroId, MAX_ID_LENGTH) : null;
    const identity = cleanIdentity(options.identity ?? "");
    const rows = this.ranked(week, missionId, heroId);
    const shown = rows.slice(0, Math.max(1, options.limit ?? this.limit));
    const youRow = identity ? rows.find((r) => r.identity === identity) : undefined;
    return {
      weekId: week.weekId,
      weekStartMs: week.weekStartMs,
      weekEndMs: week.weekEndMs,
      missionId,
      heroId,
      entries: shown.map(({ identity: _identity, ...row }) => row),
      total: rows.length,
      you: youRow ? { place: youRow.place, seconds: youRow.seconds, heroId: youRow.heroId } : null,
    };
  }

  /** This player's line for the mission in the given week (any hero), or null. */
  private mineFor(week: WeekWindow, missionId: string, identity: string): WeeklyBestListEntry | null {
    const row = this.ranked(week, missionId, null).find((r) => r.identity === identity);
    if (!row) return null;
    const { identity: _identity, ...entry } = row;
    return entry;
  }

  /** One line per player (best time across heroes), best time first, with places. */
  private ranked(week: WeekWindow, missionId: string, heroId: string | null): RankedEntry[] {
    const all = (this.weeks.get(week.weekId) ?? []).filter(
      (e) => e.missionId === missionId && (heroId === null || e.heroId === heroId),
    );
    // One line per player: the best (lowest) time across heroes; ties keep the earlier run.
    const best = new Map<string, StoredEntry>();
    for (const e of all) {
      const prev = best.get(e.identity);
      if (!prev || e.seconds < prev.seconds || (e.seconds === prev.seconds && e.at < prev.at)) best.set(e.identity, e);
    }
    const sorted = [...best.values()].sort((a, b) => a.seconds - b.seconds || a.at - b.at || a.name.localeCompare(b.name));
    return sorted.map((e, i) => ({
      place: i + 1,
      name: e.name,
      heroId: e.heroId,
      seconds: e.seconds,
      rank: e.rank,
      score: e.score,
      identity: e.identity,
    }));
  }
}
