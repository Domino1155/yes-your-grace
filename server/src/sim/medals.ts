/**
 * Replay rewards: medal and rank rules for a finished mission run.
 *
 * Every number comes from stats the mission already records: the clear time
 * (`durationSeconds`), rescued civilians, opened containers and hero downs.
 * The rules live in `missions.json` (`medals` block). The client mirrors
 * these functions in `client/src/core/medal_rules.gd`, so solo and online
 * profiles keep the same per-hero records.
 */

export type MedalTier = "gold" | "silver" | "bronze" | "none";
export type MedalCategoryKey = "time" | "civilians" | "containers" | "downs";

/** Display and storage order of the four medal categories. */
export const MEDAL_CATEGORIES: readonly MedalCategoryKey[] = ["time", "civilians", "containers", "downs"];
export const MEDAL_TIERS: readonly MedalTier[] = ["gold", "silver", "bronze", "none"];

export interface MedalCategoryRules {
  label: string;
  direction: "lower" | "higher";
  gold: number;
  silver: number;
  bronze: number;
}

export interface MedalRankRule {
  id: string;
  title: string;
  minScore: number;
}

export interface MedalRules {
  version: number;
  points: { gold: number; silver: number; bronze: number };
  ranks: MedalRankRule[];
  categories: Record<MedalCategoryKey, MedalCategoryRules>;
}

/** The run numbers the medals are built from. */
export interface MedalRun {
  seconds: number;
  civiliansRescued: number;
  containersOpened: number;
  downs: number;
}

export interface MedalResult {
  medals: Record<MedalCategoryKey, MedalTier>;
  score: number;
  maxScore: number;
  rank: string;
  rankTitle: string;
}

/** Per-hero record saved in a profile for one mission. */
export interface HeroRecord {
  clears: number;
  bestSeconds: number;
  score: number;
  rank: string;
  rankTitle: string;
  medals: Record<MedalCategoryKey, MedalTier>;
}

export interface HeroRecordUpdate {
  record: HeroRecord;
  newBestTime: boolean;
  newBestScore: boolean;
}

function finiteAtLeast(value: unknown, fallback: number): number {
  return typeof value === "number" && Number.isFinite(value) ? Math.max(0, value) : Math.max(0, fallback);
}

function intAtLeast(value: unknown, fallback: number, minimum = 0): number {
  return typeof value === "number" && Number.isFinite(value) ? Math.max(minimum, Math.floor(value)) : Math.max(minimum, fallback);
}

function round2(value: number): number {
  return Math.round(value * 100) / 100;
}

/** True when the value has a well-formed medals block from missions.json. */
export function hasMedalRules(rules: unknown): rules is MedalRules {
  if (!rules || typeof rules !== "object") return false;
  const r = rules as Partial<MedalRules>;
  if (!r.points || !Array.isArray(r.ranks) || r.ranks.length === 0 || !r.categories) return false;
  for (const key of MEDAL_CATEGORIES) {
    const cat = r.categories[key];
    if (!cat || (cat.direction !== "lower" && cat.direction !== "higher")) return false;
    if (![cat.gold, cat.silver, cat.bronze].every((n) => typeof n === "number" && Number.isFinite(n))) return false;
  }
  return true;
}

/** Medal tier for one category: gold beats silver beats bronze; lower or higher is better. */
export function medalTier(category: MedalCategoryKey, value: number, rules: MedalCategoryRules): MedalTier {
  const better = (threshold: number): boolean => (rules.direction === "lower" ? value <= threshold : value >= threshold);
  if (better(rules.gold)) return "gold";
  if (better(rules.silver)) return "silver";
  if (better(rules.bronze)) return "bronze";
  return "none";
}

const FALLBACK_RANK: MedalRankRule = { id: "D", title: "RECRUIT", minScore: 0 };

/** Lowest rank of the ladder (minScore 0). */
export function lowestRank(rules: MedalRules | null | undefined): MedalRankRule {
  if (!rules || rules.ranks.length === 0) return FALLBACK_RANK;
  return rules.ranks[rules.ranks.length - 1] ?? FALLBACK_RANK;
}

/** Rank for a medal score: the first rank whose minScore the score reaches. */
export function rankForScore(rules: MedalRules, score: number): MedalRankRule {
  for (const rank of rules.ranks) {
    if (score >= rank.minScore) return rank;
  }
  return lowestRank(rules);
}

export function emptyMedals(): Record<MedalCategoryKey, MedalTier> {
  return { time: "none", civilians: "none", containers: "none", downs: "none" };
}

/** Evaluates the four medals, the medal score and the rank for one successful run. */
export function evaluateMedals(rules: unknown, run: MedalRun): MedalResult | null {
  if (!hasMedalRules(rules)) return null;
  const seconds = round2(finiteAtLeast(run.seconds, 0));
  const civilians = intAtLeast(run.civiliansRescued, 0);
  const containers = intAtLeast(run.containersOpened, 0);
  const downs = intAtLeast(run.downs, 0);
  const medals = emptyMedals();
  medals.time = medalTier("time", seconds, rules.categories.time);
  medals.civilians = medalTier("civilians", civilians, rules.categories.civilians);
  medals.containers = medalTier("containers", containers, rules.categories.containers);
  medals.downs = medalTier("downs", downs, rules.categories.downs);
  let score = 0;
  for (const key of MEDAL_CATEGORIES) {
    const tier = medals[key];
    if (tier !== "none") score += rules.points[tier];
  }
  const rank = rankForScore(rules, score);
  return {
    medals,
    score,
    maxScore: rules.points.gold * MEDAL_CATEGORIES.length,
    rank: rank.id,
    rankTitle: rank.title,
  };
}

/** Normalizes any stored value into a valid per-hero record. */
export function normalizeHeroRecord(raw: unknown, rules?: MedalRules | null): HeroRecord {
  const floor = lowestRank(rules);
  const base: HeroRecord = {
    clears: 0,
    bestSeconds: 0,
    score: 0,
    rank: floor.id,
    rankTitle: floor.title,
    medals: emptyMedals(),
  };
  if (!raw || typeof raw !== "object") return base;
  const source = raw as Record<string, unknown>;
  const maxScore = rules ? rules.points.gold * MEDAL_CATEGORIES.length : 12;
  const score = Math.min(maxScore, intAtLeast(source.score, 0));
  const rank = rules ? rankForScore(rules, score) : null;
  const medals = emptyMedals();
  if (source.medals && typeof source.medals === "object") {
    const rawMedals = source.medals as Record<string, unknown>;
    for (const key of MEDAL_CATEGORIES) {
      const tier = rawMedals[key];
      if (typeof tier === "string" && (MEDAL_TIERS as readonly string[]).includes(tier)) medals[key] = tier as MedalTier;
    }
  }
  return {
    clears: intAtLeast(source.clears, 0),
    bestSeconds: round2(finiteAtLeast(source.bestSeconds, 0)),
    score,
    rank: rank ? rank.id : typeof source.rank === "string" && /^[A-Z][A-Z0-9_-]{0,7}$/.test(source.rank) ? source.rank : base.rank,
    rankTitle: rank ? rank.title : base.rankTitle,
    medals,
  };
}

/**
 * Merges one successful run into a hero record: clears always count up, the
 * best time keeps the lowest clear time and the medals keep the best score.
 */
export function mergeHeroRecord(existingInput: HeroRecord | undefined, secondsInput: number, result: MedalResult): HeroRecordUpdate {
  const existing = existingInput ?? normalizeHeroRecord(null);
  const seconds = round2(finiteAtLeast(secondsInput, 0));
  const newBestTime = existing.bestSeconds <= 0 || seconds < existing.bestSeconds;
  const bestSeconds = existing.bestSeconds > 0 ? Math.min(existing.bestSeconds, seconds) : seconds;
  const newBestScore = result.score > existing.score;
  const keepNew = newBestScore || existing.score <= 0;
  const record: HeroRecord = {
    clears: existing.clears + 1,
    bestSeconds,
    score: keepNew ? result.score : existing.score,
    rank: keepNew ? result.rank : existing.rank,
    rankTitle: keepNew ? result.rankTitle : existing.rankTitle,
    medals: keepNew ? { ...result.medals } : { ...existing.medals },
  };
  return { record, newBestTime, newBestScore };
}
