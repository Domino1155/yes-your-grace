/**
 * Phase 7 + 2026-12-23 (accounts, cloud saves and database): player profile
 * persistence for multiplayer AND the player's cloud save.
 *
 * A profile holds potion inventory, progression (XP, level, lifetime stats),
 * unlocked heroes, completed missions, replay records (best time, medals,
 * rank) and future unlock items. The server owns the profile: during online
 * play clients only send a stable profile key in `hello`, and potions used or
 * collected and future items picked up come from the authoritative
 * simulation, never from the client.
 *
 * Storage: a SQLite or PostgreSQL database (see `db/db.ts`). One row per
 * profile key in `profiles`:
 *   profile_key  PRIMARY KEY — the key the client sends in `hello`
 *   account_id   the owning account id, or NULL for a guest profile
 *   data         the profile as JSON
 *   updated_at   epoch ms
 *
 * The store keeps profiles in memory for fast synchronous reads (the lobby
 * simulation needs them) and writes each change to the database in order on a
 * small promise chain. `flush()` waits until every write has finished (the
 * server flushes on shutdown). `init()` loads the rows from the database; a
 * store created without a database (no `db` and no `path`) stays in memory
 * only, which is what unit tests of pure logic use.
 *
 * Cloud saves (`syncCloud`): when a signed-in player sends their local profile
 * the server merges it with the stored profile (best of both, see
 * `mergeProfiles`) and saves the result under one profile key. The same row is
 * the player's cloud save and their online profile.
 */
import { randomBytes } from "node:crypto";
import path from "node:path";
import type { Db, SqlParam } from "../db/db.js";
import { openDatabase } from "../db/db.js";
import type { GameData } from "../data/loader.js";
import { evaluateMedals, hasMedalRules, mergeHeroRecord, normalizeHeroRecord, type HeroRecord, type MedalRules } from "../sim/medals.js";

export interface ProfileCompletion {
  count: number;
  bestSeconds: number;
}

export interface ProfileStats {
  missionsCompleted: number;
  missionsFailed: number;
  banditsDefeated: number;
  bossesDefeated: number;
  civiliansRescued: number;
  containersOpened: number;
  pickupsCollected: number;
  deaths: number;
  playSeconds: number;
}

export interface PlayerProfile {
  version: number;
  potions: number;
  xp: number;
  level: number;
  unlockedHeroes: string[];
  completedMissions: Record<string, ProfileCompletion>;
  /** Replay rewards: per mission, per hero best time, medals and rank. */
  records: Record<string, Record<string, HeroRecord>>;
  stats: ProfileStats;
  futureUnlocks: Record<string, number>;
  updatedAt: number;
}

export interface MissionRecordInput {
  missionId: string;
  heroId: string;
  result: "success" | "failed";
  seconds: number;
  stats: {
    banditsDefeated: number;
    civiliansRescued: number;
    containersOpened: number;
    pickupsCollected: number;
    deaths?: number;
    /** Team downs of the finished mission (online results carry `downs`, not `deaths`). */
    downs?: number;
  };
  potions: number;
  futureUnlocks?: Record<string, number>;
}

export interface MissionRecordResult {
  profile: PlayerProfile;
  xpGained: number;
  levelBefore: number;
  levelAfter: number;
  levelUp: boolean;
  /** Replay rewards: the hero record after a successful run (absent for failed runs or without medal rules). */
  heroRecord?: HeroRecord;
  newBestTime?: boolean;
  newBestScore?: boolean;
}

export interface ProfileStoreOptions {
  /** Shared database handle (preferred: one database for every store). */
  db?: Db | null;
  /** SQLite file path (convenience for tests and tools). Ignored when `db` is given. */
  path?: string | null;
  now?: () => number;
}

export interface CloudSyncResult {
  /** Profile key the account row uses (the client adopts it). */
  key: string;
  /** The merged profile, with `profileKey` included for the client. */
  profile: PlayerProfile & { profileKey: string };
  /** True when a new row was created (first cloud save of this account). */
  created: boolean;
  /** True when stored data (the account save and/or a guest row) was merged in. */
  merged: boolean;
  updatedAt: number;
}

const PROFILE_KEY_PATTERN = /^[a-zA-Z0-9_-]{8,64}$/;

/** Returns a valid profile key (8-64 chars of [a-zA-Z0-9_-]) or "" when invalid. */
export function sanitizeProfileKey(value: unknown): string {
  if (typeof value !== "string") return "";
  return PROFILE_KEY_PATTERN.test(value) ? value : "";
}

function newProfileKey(): string {
  return `rb_${randomBytes(10).toString("hex")}`;
}

function intAtLeast(value: unknown, fallback: number, min = 0): number {
  const n = typeof value === "number" && Number.isFinite(value) ? Math.trunc(value) : fallback;
  return Math.max(min, n);
}

function finiteAtLeast(value: unknown, fallback: number): number {
  const n = typeof value === "number" && Number.isFinite(value) ? value : fallback;
  return Math.max(0, n);
}

/** Level from XP: 1 + the number of level thresholds reached (levels start at 0). */
export function levelForXp(xp: number, levels: number[]): number {
  let level = 1;
  for (let i = 1; i < levels.length; i += 1) {
    if (xp >= (levels[i] ?? Number.POSITIVE_INFINITY)) level = i + 1;
    else break;
  }
  return level;
}

/** XP earned by one mission run, from progression.json save.xp. */
export function xpForMission(data: GameData, input: Pick<MissionRecordInput, "result" | "stats">): number {
  const table = data.progression.save.xp;
  let xp = 0;
  xp += intAtLeast(input.stats.banditsDefeated, 0) * table.bandit;
  xp += intAtLeast(input.stats.civiliansRescued, 0) * table.civilian;
  xp += intAtLeast(input.stats.containersOpened, 0) * table.container;
  xp += intAtLeast(input.stats.pickupsCollected, 0) * table.pickup;
  if (input.result === "success") xp += table.boss + table.missionComplete;
  return Math.max(0, Math.trunc(xp));
}

/** A new profile with the starting inventory and the default hero roster. */
export function defaultProfile(data: GameData, nowMs: number): PlayerProfile {
  const save = data.progression.save;
  return {
    version: save.version,
    potions: Math.min(save.startingPotions, save.maxPotions),
    xp: 0,
    level: 1,
    unlockedHeroes: save.heroes.filter((h) => h.unlocked).map((h) => h.heroId),
    completedMissions: {},
    records: {},
    stats: {
      missionsCompleted: 0,
      missionsFailed: 0,
      banditsDefeated: 0,
      bossesDefeated: 0,
      civiliansRescued: 0,
      containersOpened: 0,
      pickupsCollected: 0,
      deaths: 0,
      playSeconds: 0,
    },
    futureUnlocks: {},
    updatedAt: nowMs,
  };
}

/**
 * Normalizes any stored or received value into a valid profile: potions are
 * clamped to 0..maxPotions, unknown heroes, missions and future unlocks are
 * dropped, and every number is a non-negative integer.
 */
export function normalizeProfile(raw: unknown, data: GameData, nowMs: number): PlayerProfile {
  const save = data.progression.save;
  const base = defaultProfile(data, nowMs);
  if (!raw || typeof raw !== "object") return base;
  const source = raw as Record<string, unknown>;
  const knownHeroes = new Set(data.heroes.heroes.map((h) => h.id));
  const knownMissions = new Set(data.missions.missions.map((m) => m.id));
  const knownFuture = new Set(save.futureUnlocks.map((f) => f.id));

  const potions = Math.min(save.maxPotions, intAtLeast(source.potions, base.potions));
  const xp = intAtLeast(source.xp, 0);
  let unlockedHeroes = base.unlockedHeroes;
  if (Array.isArray(source.unlockedHeroes)) {
    const listed = new Set(source.unlockedHeroes.filter((id): id is string => typeof id === "string" && knownHeroes.has(id)));
    unlockedHeroes = save.heroes.filter((h) => h.unlocked || listed.has(h.heroId)).map((h) => h.heroId);
  }

  const completedMissions: Record<string, ProfileCompletion> = {};
  if (source.completedMissions && typeof source.completedMissions === "object") {
    for (const [missionId, value] of Object.entries(source.completedMissions as Record<string, unknown>)) {
      if (!knownMissions.has(missionId) || !value || typeof value !== "object") continue;
      const rec = value as Record<string, unknown>;
      completedMissions[missionId] = {
        count: intAtLeast(rec.count, 0),
        bestSeconds: Math.round(finiteAtLeast(rec.bestSeconds, 0) * 100) / 100,
      };
    }
  }

  // Replay rewards: per mission, per hero records (best time, medals, rank).
  const records: Record<string, Record<string, HeroRecord>> = {};
  if (source.records && typeof source.records === "object") {
    for (const [missionId, heroEntries] of Object.entries(source.records as Record<string, unknown>)) {
      if (!knownMissions.has(missionId) || !heroEntries || typeof heroEntries !== "object") continue;
      const mission = data.missions.missions.find((m) => m.id === missionId);
      const rules = mission && hasMedalRules(mission.medals) ? (mission.medals as MedalRules) : null;
      const missionRecords: Record<string, HeroRecord> = {};
      for (const [heroId, value] of Object.entries(heroEntries as Record<string, unknown>)) {
        if (!knownHeroes.has(heroId) || !value || typeof value !== "object") continue;
        missionRecords[heroId] = normalizeHeroRecord(value, rules);
      }
      if (Object.keys(missionRecords).length > 0) records[missionId] = missionRecords;
    }
  }

  const rawStats = source.stats && typeof source.stats === "object" ? (source.stats as Record<string, unknown>) : {};
  const stats: ProfileStats = {
    missionsCompleted: intAtLeast(rawStats.missionsCompleted, 0),
    missionsFailed: intAtLeast(rawStats.missionsFailed, 0),
    banditsDefeated: intAtLeast(rawStats.banditsDefeated, 0),
    bossesDefeated: intAtLeast(rawStats.bossesDefeated, 0),
    civiliansRescued: intAtLeast(rawStats.civiliansRescued, 0),
    containersOpened: intAtLeast(rawStats.containersOpened, 0),
    pickupsCollected: intAtLeast(rawStats.pickupsCollected, 0),
    deaths: intAtLeast(rawStats.deaths, 0),
    playSeconds: Math.round(finiteAtLeast(rawStats.playSeconds, 0) * 100) / 100,
  };

  const futureUnlocks: Record<string, number> = {};
  if (source.futureUnlocks && typeof source.futureUnlocks === "object") {
    for (const [id, value] of Object.entries(source.futureUnlocks as Record<string, unknown>)) {
      if (!knownFuture.has(id)) continue;
      const count = intAtLeast(value, 0);
      if (count > 0) futureUnlocks[id] = count;
    }
  }

  return {
    version: save.version,
    potions,
    xp,
    level: levelForXp(xp, save.levels),
    unlockedHeroes,
    completedMissions,
    records,
    stats,
    futureUnlocks,
    updatedAt: intAtLeast(source.updatedAt, nowMs),
  };
}

/** Keeps the better of two hero records: higher score, then lower best time, then more clears. */
function betterRecord(a: HeroRecord, b: HeroRecord): HeroRecord {
  if (b.score !== a.score) return b.score > a.score ? b : a;
  const aTime = a.bestSeconds > 0 ? a.bestSeconds : Number.POSITIVE_INFINITY;
  const bTime = b.bestSeconds > 0 ? b.bestSeconds : Number.POSITIVE_INFINITY;
  if (bTime !== aTime) return bTime < aTime ? b : a;
  return b.clears > a.clears ? b : a;
}

/**
 * Cloud-save merge: combines two profiles of the same player (for example the
 * browser save and the server save) without losing progress.
 *   - XP: the higher value; level follows from XP
 *   - potions: from the profile with the newer `updatedAt` (spending matters)
 *   - unlocked heroes: union, plus the default roster
 *   - completed missions: per mission, the higher count and the lower best time
 *   - hero records: per mission and hero, the better record (score, then time)
 *   - lifetime stats: the higher value of each counter
 *   - future unlocks: the higher count per item
 * Both inputs are normalized first; `updatedAt` of the result is `nowMs`.
 */
export function mergeProfiles(data: GameData, first: unknown, second: unknown, nowMs: number): PlayerProfile {
  // With no profile on one side, the other side is the whole save (a fresh
  // default profile must never count as "newer" and overwrite the potions).
  const hasFirst = first !== null && first !== undefined && typeof first === "object";
  const hasSecond = second !== null && second !== undefined && typeof second === "object";
  if (!hasFirst || !hasSecond) {
    const only = normalizeProfile(hasFirst ? first : hasSecond ? second : null, data, nowMs);
    return { ...only, updatedAt: nowMs };
  }
  const a = normalizeProfile(first, data, nowMs);
  const b = normalizeProfile(second, data, nowMs);
  const save = data.progression.save;
  const knownHeroes = new Set(data.heroes.heroes.map((h) => h.id));

  const xp = Math.max(a.xp, b.xp);
  const newer = b.updatedAt > a.updatedAt ? b : a;
  const unlocked = new Set([...a.unlockedHeroes, ...b.unlockedHeroes]);
  const unlockedHeroes = save.heroes.filter((h) => h.unlocked || unlocked.has(h.heroId)).map((h) => h.heroId);

  const completedMissions: Record<string, ProfileCompletion> = {};
  for (const missionId of new Set([...Object.keys(a.completedMissions), ...Object.keys(b.completedMissions)])) {
    const left = a.completedMissions[missionId];
    const right = b.completedMissions[missionId];
    const count = Math.max(left?.count ?? 0, right?.count ?? 0);
    const times = [left?.bestSeconds ?? 0, right?.bestSeconds ?? 0].filter((t) => t > 0);
    const bestSeconds = times.length > 0 ? Math.min(...times) : 0;
    completedMissions[missionId] = { count, bestSeconds };
  }

  const records: Record<string, Record<string, HeroRecord>> = {};
  for (const missionId of new Set([...Object.keys(a.records), ...Object.keys(b.records)])) {
    const out: Record<string, HeroRecord> = {};
    const left = a.records[missionId] ?? {};
    const right = b.records[missionId] ?? {};
    for (const heroId of new Set([...Object.keys(left), ...Object.keys(right)])) {
      if (!knownHeroes.has(heroId)) continue;
      const lr = left[heroId];
      const rr = right[heroId];
      out[heroId] = lr && rr ? betterRecord(lr, rr) : ((lr ?? rr) as HeroRecord);
    }
    if (Object.keys(out).length > 0) records[missionId] = out;
  }

  const stats: ProfileStats = {
    missionsCompleted: Math.max(a.stats.missionsCompleted, b.stats.missionsCompleted),
    missionsFailed: Math.max(a.stats.missionsFailed, b.stats.missionsFailed),
    banditsDefeated: Math.max(a.stats.banditsDefeated, b.stats.banditsDefeated),
    bossesDefeated: Math.max(a.stats.bossesDefeated, b.stats.bossesDefeated),
    civiliansRescued: Math.max(a.stats.civiliansRescued, b.stats.civiliansRescued),
    containersOpened: Math.max(a.stats.containersOpened, b.stats.containersOpened),
    pickupsCollected: Math.max(a.stats.pickupsCollected, b.stats.pickupsCollected),
    deaths: Math.max(a.stats.deaths, b.stats.deaths),
    playSeconds: Math.max(a.stats.playSeconds, b.stats.playSeconds),
  };

  const futureUnlocks: Record<string, number> = {};
  for (const id of new Set([...Object.keys(a.futureUnlocks), ...Object.keys(b.futureUnlocks)])) {
    futureUnlocks[id] = Math.max(a.futureUnlocks[id] ?? 0, b.futureUnlocks[id] ?? 0);
  }

  return {
    version: save.version,
    potions: newer.potions,
    xp,
    level: levelForXp(xp, save.levels),
    unlockedHeroes,
    completedMissions,
    records,
    stats,
    futureUnlocks,
    updatedAt: nowMs,
  };
}

interface ProfileRow {
  profile_key: string;
  account_id: string | null;
  data: string;
  updated_at: number | string;
}

function parseStoredProfile(row: ProfileRow | undefined, data: GameData, nowMs: number): PlayerProfile | null {
  if (!row) return null;
  try {
    return normalizeProfile(JSON.parse(String(row.data)), data, nowMs);
  } catch {
    return null;
  }
}

export class ProfileStore {
  readonly data: GameData;
  private readonly now: () => number;
  private readonly explicitDb: Db | null;
  private readonly filePath: string | null;
  private db: Db | null = null;
  private initPromise: Promise<void> | null = null;
  private readonly profiles = new Map<string, PlayerProfile>();
  private writeCount = 0;
  private loadError = "";
  private pending: Promise<void> = Promise.resolve();

  constructor(data: GameData, options: ProfileStoreOptions = {}) {
    this.data = data;
    this.now = options.now ?? (() => Date.now());
    this.explicitDb = options.db ?? null;
    this.filePath = options.path ? path.resolve(options.path) : null;
  }

  /** Number of profiles currently held in memory. */
  get size(): number {
    return this.profiles.size;
  }

  /** Writes performed so far (memory or database). */
  get writes(): number {
    return this.writeCount;
  }

  get path(): string | null {
    return this.filePath;
  }

  get error(): string {
    return this.loadError;
  }

  /** True when a database is attached (false for a memory-only test store). */
  get persistent(): boolean {
    return this.db !== null;
  }

  /**
   * Attaches the database (when needed), creates the tables and loads every
   * profile into memory. A corrupt SQLite file falls back to an empty
   * in-memory database and reports the error in `error`.
   */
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
    await this.reload();
  }

  /** Re-reads all profiles from the database. */
  async reload(): Promise<void> {
    if (!this.db) return;
    try {
      const rows = await this.db.all<ProfileRow>("SELECT profile_key, account_id, data, updated_at FROM profiles");
      this.profiles.clear();
      for (const row of rows) {
        const key = sanitizeProfileKey(row.profile_key);
        if (!key) continue;
        const profile = parseStoredProfile(row, this.data, this.now());
        if (profile) this.profiles.set(key, profile);
      }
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

  private persistRow(key: string, profile: PlayerProfile): void {
    const db = this.db;
    if (!db) return;
    const json = JSON.stringify(profile);
    this.queueWrite(async () => {
      await db.run(
        "INSERT INTO profiles (profile_key, account_id, data, updated_at) VALUES (?, NULL, ?, ?) " +
          "ON CONFLICT(profile_key) DO UPDATE SET data = excluded.data, updated_at = excluded.updated_at",
        [key, json, profile.updatedAt],
      );
    });
  }

  private deleteRow(key: string): void {
    const db = this.db;
    if (!db) return;
    this.queueWrite(async () => {
      await db.run("DELETE FROM profiles WHERE profile_key = ?", [key]);
    });
  }

  /** Returns a copy of the stored profile, or the default profile for a new key. */
  get(key: string): PlayerProfile {
    const clean = sanitizeProfileKey(key);
    const existing = clean ? this.profiles.get(clean) : undefined;
    if (!existing) return defaultProfile(this.data, this.now());
    return structuredClone(existing);
  }

  /** Potions the profile carries into a mission, or null when the key is not valid. */
  potionsFor(key: string): number | null {
    if (!sanitizeProfileKey(key)) return null;
    return this.get(key).potions;
  }

  private store(key: string, profile: PlayerProfile): void {
    const clean = sanitizeProfileKey(key);
    if (!clean) return;
    this.profiles.set(clean, structuredClone(profile));
    this.writeCount += 1;
    this.persistRow(clean, profile);
  }

  /**
   * Applies a mid-mission potion snapshot (player left or dropped while the
   * mission was active). Future unlock items are counted once at mission end.
   */
  applyMissionSnapshot(key: string, snapshot: { potions: number }): PlayerProfile | null {
    const clean = sanitizeProfileKey(key);
    if (!clean) return null;
    const profile = this.get(clean);
    profile.potions = Math.min(this.data.progression.save.maxPotions, intAtLeast(snapshot.potions, profile.potions));
    profile.updatedAt = this.now();
    this.store(clean, profile);
    return profile;
  }

  /** Records a finished mission: potions kept, XP, level, completion, future items, stats. */
  recordMission(key: string, input: MissionRecordInput): MissionRecordResult {
    const clean = sanitizeProfileKey(key);
    const profile = this.get(clean);
    const save = this.data.progression.save;
    const levelBefore = levelForXp(profile.xp, save.levels);
    const xpGained = xpForMission(this.data, input);
    profile.potions = Math.min(save.maxPotions, intAtLeast(input.potions, profile.potions));
    profile.xp += xpGained;
    profile.level = levelForXp(profile.xp, save.levels);
    const seconds = Math.round(finiteAtLeast(input.seconds, 0) * 100) / 100;
    let recordUpdate: { record: HeroRecord; newBestTime: boolean; newBestScore: boolean } | null = null;
    if (input.result === "success") {
      const prev = profile.completedMissions[input.missionId];
      const count = (prev?.count ?? 0) + 1;
      const best = prev && prev.bestSeconds > 0 ? Math.min(prev.bestSeconds, seconds) : seconds;
      profile.completedMissions[input.missionId] = { count, bestSeconds: best };
      profile.stats.missionsCompleted += 1;
      profile.stats.bossesDefeated += 1;
      // Replay rewards: per-hero best time, medals and rank (only for a known hero and a mission with medal rules).
      const mission = this.data.missions.missions.find((m) => m.id === input.missionId);
      const rules = mission && hasMedalRules(mission.medals) ? (mission.medals as MedalRules) : null;
      const knownHeroes = new Set(this.data.heroes.heroes.map((h) => h.id));
      const heroId = typeof input.heroId === "string" ? input.heroId : "";
      const evaluated = rules && knownHeroes.has(heroId)
        ? evaluateMedals(rules, {
            seconds,
            civiliansRescued: intAtLeast(input.stats.civiliansRescued, 0),
            containersOpened: intAtLeast(input.stats.containersOpened, 0),
            downs: intAtLeast(input.stats.deaths ?? input.stats.downs ?? 0, 0),
          })
        : null;
      if (rules && evaluated) {
        const missionRecords = profile.records[input.missionId] ?? (profile.records[input.missionId] = {});
        recordUpdate = mergeHeroRecord(missionRecords[heroId], seconds, evaluated);
        missionRecords[heroId] = recordUpdate.record;
      }
    } else {
      profile.stats.missionsFailed += 1;
    }
    profile.stats.banditsDefeated += intAtLeast(input.stats.banditsDefeated, 0);
    profile.stats.civiliansRescued += intAtLeast(input.stats.civiliansRescued, 0);
    profile.stats.containersOpened += intAtLeast(input.stats.containersOpened, 0);
    profile.stats.pickupsCollected += intAtLeast(input.stats.pickupsCollected, 0);
    profile.stats.deaths += intAtLeast(input.stats.deaths, 0);
    profile.stats.playSeconds = Math.round((profile.stats.playSeconds + seconds) * 100) / 100;
    const known = new Set(save.futureUnlocks.map((f) => f.id));
    for (const [id, count] of Object.entries(input.futureUnlocks ?? {})) {
      if (!known.has(id)) continue;
      const n = intAtLeast(count, 0);
      if (n > 0) profile.futureUnlocks[id] = (profile.futureUnlocks[id] ?? 0) + n;
    }
    if (clean) {
      profile.updatedAt = this.now();
      this.store(clean, profile);
    }
    return {
      profile,
      xpGained,
      levelBefore,
      levelAfter: profile.level,
      levelUp: profile.level > levelBefore,
      ...(recordUpdate ? { heroRecord: recordUpdate.record, newBestTime: recordUpdate.newBestTime, newBestScore: recordUpdate.newBestScore } : {}),
    };
  }

  /** Deletes a stored profile (used by tests and profile resets). */
  remove(key: string): void {
    const clean = sanitizeProfileKey(key);
    if (!clean) return;
    if (this.profiles.delete(clean)) this.deleteRow(clean);
  }

  // -------------------------------------------------------------------------
  // Cloud saves (accounts)
  // -------------------------------------------------------------------------

  /** The profile row owned by an account, or null. */
  async accountRow(accountId: string): Promise<{ key: string; profile: PlayerProfile; updatedAt: number } | null> {
    if (!this.db || !accountId) return null;
    const row = await this.db.get<ProfileRow>("SELECT profile_key, account_id, data, updated_at FROM profiles WHERE account_id = ?", [accountId]);
    const profile = parseStoredProfile(row, this.data, this.now());
    if (!row || !profile) return null;
    return { key: row.profile_key, profile, updatedAt: Number(row.updated_at) };
  }

  /**
   * Merges the player's local profile into their account's cloud save and
   * returns the merged profile. Handles the cases:
   *   - the account has a save: merge it with the incoming profile
   *   - the account has no save yet, and the incoming key belongs to a guest
   *     row (for example from earlier online play): that row is claimed
   *   - the account has a save under another key and a guest row exists under
   *     the incoming key: both are merged, the guest row is removed
   *   - the incoming key belongs to another account: it is ignored; the
   *     account keeps its own key
   */
  async syncCloudProfile(accountId: string, incomingRaw: unknown, incomingKeyInput: unknown): Promise<CloudSyncResult> {
    if (!this.db) throw new Error("Cloud saves need a database (call init() first).");
    await this.flush();
    const db = this.db;
    const now = this.now();
    const incoming = normalizeProfile(incomingRaw, this.data, now);
    const incomingKey = sanitizeProfileKey(incomingKeyInput);

    const accountRow = await db.get<ProfileRow>("SELECT profile_key, account_id, data, updated_at FROM profiles WHERE account_id = ?", [accountId]);
    const keyedRow = incomingKey
      ? await db.get<ProfileRow>("SELECT profile_key, account_id, data, updated_at FROM profiles WHERE profile_key = ?", [incomingKey])
      : undefined;

    let rowKey = accountRow?.profile_key ?? "";
    let base: PlayerProfile | null = parseStoredProfile(accountRow, this.data, now);
    let extra: PlayerProfile | null = null;
    let extraKey = "";
    const created = !accountRow;

    if (accountRow) {
      // A guest row on this device under another key joins the account save.
      if (keyedRow && keyedRow.profile_key !== rowKey && (keyedRow.account_id === null || keyedRow.account_id === accountId)) {
        extra = parseStoredProfile(keyedRow, this.data, now);
        extraKey = keyedRow.profile_key;
      }
    } else if (keyedRow && (keyedRow.account_id === null || keyedRow.account_id === accountId)) {
      rowKey = keyedRow.profile_key;
      base = parseStoredProfile(keyedRow, this.data, now);
    } else {
      // Never take over a key that already belongs to another account.
      const takenByOther = keyedRow !== undefined && keyedRow.account_id !== null && keyedRow.account_id !== accountId;
      rowKey = incomingKey && !takenByOther ? incomingKey : newProfileKey();
    }

    let merged = mergeProfiles(this.data, base, incoming, now);
    if (extra) merged = mergeProfiles(this.data, merged, extra, now);
    merged.updatedAt = now;
    const stored = JSON.stringify(merged);

    await db.transaction(async (tx) => {
      await tx.run(
        "INSERT INTO profiles (profile_key, account_id, data, updated_at) VALUES (?, ?, ?, ?) " +
          "ON CONFLICT(profile_key) DO UPDATE SET account_id = excluded.account_id, data = excluded.data, updated_at = excluded.updated_at",
        [rowKey, accountId, stored, now],
      );
      if (extraKey && extraKey !== rowKey) {
        await tx.run("DELETE FROM profiles WHERE profile_key = ? AND (account_id IS NULL OR account_id = ?)", [extraKey, accountId]);
      }
    });

    this.profiles.set(rowKey, structuredClone(merged));
    if (extraKey && extraKey !== rowKey) this.profiles.delete(extraKey);
    this.writeCount += 1;

    return {
      key: rowKey,
      profile: { ...structuredClone(merged), profileKey: rowKey },
      created,
      merged: base !== null || extra !== null,
      updatedAt: now,
    };
  }
}

/** SQL helper used by the legacy JSON import: inserts one stored profile row as-is. */
export async function insertProfileRow(db: Db, key: string, profile: PlayerProfile, accountId: string | null = null): Promise<void> {
  const params: SqlParam[] = [key, accountId, JSON.stringify(profile), profile.updatedAt];
  await db.run(
    "INSERT INTO profiles (profile_key, account_id, data, updated_at) VALUES (?, ?, ?, ?) " +
      "ON CONFLICT(profile_key) DO UPDATE SET data = excluded.data, updated_at = excluded.updated_at",
    params,
  );
}
