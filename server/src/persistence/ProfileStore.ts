/**
 * Phase 7: server-validated player profile persistence for multiplayer.
 *
 * A profile holds what Phase 7 saves: potion inventory, player progression
 * (XP, level, lifetime stats), unlocked heroes, completed missions and future
 * unlock items. The server owns the profile: clients only send a stable
 * profile key in `hello`; potions used or collected and future items picked up
 * during a mission come from the authoritative simulation, never from the
 * client. The store keeps profiles in memory and, when a path is configured,
 * writes them to a JSON file (atomic replace) so they survive a server restart.
 */
import { existsSync, mkdirSync, readFileSync, renameSync, writeFileSync } from "node:fs";
import path from "node:path";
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
  /** JSON file for durable profiles. Omit or pass null for an in-memory store. */
  path?: string | null;
  now?: () => number;
}

const PROFILE_KEY_PATTERN = /^[a-zA-Z0-9_-]{8,64}$/;
const FILE_VERSION = 1;

/** Returns a valid profile key (8-64 chars of [a-zA-Z0-9_-]) or "" when invalid. */
export function sanitizeProfileKey(value: unknown): string {
  if (typeof value !== "string") return "";
  return PROFILE_KEY_PATTERN.test(value) ? value : "";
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

export class ProfileStore {
  readonly data: GameData;
  private readonly now: () => number;
  private readonly filePath: string | null;
  private readonly profiles = new Map<string, PlayerProfile>();
  private writeCount = 0;
  private loadError = "";

  constructor(data: GameData, options: ProfileStoreOptions = {}) {
    this.data = data;
    this.now = options.now ?? (() => Date.now());
    this.filePath = options.path ? path.resolve(options.path) : null;
    this.load();
  }

  /** Number of profiles currently held in memory. */
  get size(): number {
    return this.profiles.size;
  }

  /** Writes performed so far (memory or file). */
  get writes(): number {
    return this.writeCount;
  }

  get path(): string | null {
    return this.filePath;
  }

  get error(): string {
    return this.loadError;
  }

  /** Reads the profile file when one is configured. Invalid files are ignored. */
  load(): void {
    this.profiles.clear();
    this.loadError = "";
    if (!this.filePath || !existsSync(this.filePath)) return;
    try {
      const parsed: unknown = JSON.parse(readFileSync(this.filePath, "utf8"));
      if (!parsed || typeof parsed !== "object") return;
      const list = (parsed as Record<string, unknown>).profiles;
      if (!list || typeof list !== "object") return;
      for (const [key, value] of Object.entries(list as Record<string, unknown>)) {
        if (!sanitizeProfileKey(key)) continue;
        this.profiles.set(key, normalizeProfile(value, this.data, this.now()));
      }
    } catch (error) {
      this.loadError = (error as Error).message;
    }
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
    this.persist();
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
    if (this.profiles.delete(clean)) this.persist();
  }

  private persist(): void {
    if (!this.filePath) return;
    try {
      mkdirSync(path.dirname(this.filePath), { recursive: true });
      const payload = {
        version: FILE_VERSION,
        savedAt: this.now(),
        profiles: Object.fromEntries(this.profiles.entries()),
      };
      const tmp = `${this.filePath}.tmp`;
      writeFileSync(tmp, JSON.stringify(payload, null, 2), "utf8");
      renameSync(tmp, this.filePath);
    } catch (error) {
      this.loadError = (error as Error).message;
    }
  }
}
