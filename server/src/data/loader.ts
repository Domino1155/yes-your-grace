import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import type { ZodType } from "zod";
import {
  balanceSchema,
  buffsSchema,
  civiliansSchema,
  enemiesSchema,
  heroesSchema,
  lootSchema,
  missionsSchema,
  progressionSchema,
  trainingSchema,
  type BalanceData,
  type BuffsData,
  type CiviliansData,
  type EnemiesData,
  type HeroesData,
  type LootData,
  type MissionsData,
  type ProgressionData,
  type TrainingData,
} from "./schemas.js";

/** Phase 5: playable-slice encounter layouts (waves, civilians, loot containers). */
export interface EncounterLootPlacement {
  id: string;
  containerId: string;
  x: number;
}

/** Traversal terrain: jump-over solids, one-way decks and stairs (see sim/terrain.ts). */
export interface EncounterTerrain {
  solids?: Array<{ id?: string; x0: number; x1: number; top: number }>;
  platforms?: Array<{ id?: string; x0: number; x1: number; y: number }>;
  stairs?: Array<{ id?: string; x0: number; y0: number; x1: number; y1: number }>;
}

export interface EncounterLayout {
  id: string;
  missionId: string;
  sectionId?: string;
  name: string;
  width: number;
  groundY: number;
  heroSpawnX: number;
  terrain?: EncounterTerrain;
  waves: Array<{
    id: string;
    trigger: string;
    triggerX: number;
    delaySeconds: number;
    spawns: Array<Record<string, unknown>>;
  }>;
  civilians: Array<Record<string, unknown>>;
  loot?: EncounterLootPlacement[];
}

export interface EncountersData {
  schemaVersion: number;
  dataVersion?: string;
  encounters: EncounterLayout[];
}

export interface GameData {
  balance: BalanceData;
  heroes: HeroesData;
  enemies: EnemiesData;
  buffs: BuffsData;
  loot: LootData;
  civilians: CiviliansData;
  missions: MissionsData;
  training: TrainingData;
  encounters: EncountersData;
  progression: ProgressionData;
}

export class GameDataError extends Error {
  readonly issues: string[];

  constructor(issues: string[]) {
    super(`Game data validation failed with ${issues.length} issue(s):\n- ${issues.join("\n- ")}`);
    this.name = "GameDataError";
    this.issues = issues;
  }
}

export function resolveDataDir(explicitDir?: string): string {
  const candidates = [
    explicitDir,
    process.env.DATA_DIR,
    path.resolve(process.cwd(), "../shared/data"),
    path.resolve(process.cwd(), "shared/data"),
  ].filter((value): value is string => Boolean(value));

  for (const candidate of candidates) {
    const resolved = path.resolve(candidate);
    if (existsSync(path.join(resolved, "heroes.json"))) {
      return resolved;
    }
  }

  throw new Error(
    `Cannot find shared/data. Checked: ${candidates.map((c) => path.resolve(c)).join(", ")}. ` +
      "Run from the repository root or server folder, or set DATA_DIR.",
  );
}

function readJsonFile<T>(dataDir: string, fileName: string, schema: ZodType<T>): T {
  const filePath = path.join(dataDir, fileName);
  let raw: unknown;

  try {
    raw = JSON.parse(readFileSync(filePath, "utf8"));
  } catch (error) {
    throw new GameDataError([`${fileName}: cannot parse JSON (${(error as Error).message})`]);
  }

  const result = schema.safeParse(raw);
  if (!result.success) {
    const issues = result.error.issues.map((issue) => {
      const location = issue.path.length > 0 ? issue.path.join(".") : "(root)";
      return `${fileName}:${location}: ${issue.message}`;
    });
    throw new GameDataError(issues);
  }

  return result.data;
}

function readEncounterFile(dataDir: string): EncountersData {
  const fileName = "encounters.json";
  let raw: unknown;
  try {
    raw = JSON.parse(readFileSync(path.join(dataDir, fileName), "utf8"));
  } catch (error) {
    throw new GameDataError([`${fileName}: cannot parse JSON (${(error as Error).message})`]);
  }
  const issues: string[] = [];
  const record = (raw ?? {}) as Record<string, unknown>;
  const list = record.encounters;
  if (!Array.isArray(list) || list.length === 0) {
    throw new GameDataError([`${fileName}: encounters must be a non-empty array.`]);
  }
  for (const entry of list) {
    const id = String((entry as Record<string, unknown>)?.id ?? "(missing id)");
    const e = entry as Record<string, unknown>;
    if (typeof e.id !== "string" || typeof e.missionId !== "string" || typeof e.name !== "string") {
      issues.push(`${fileName}: encounter "${id}" needs id, missionId and name strings.`);
    }
    if (typeof e.width !== "number" || e.width <= 0 || typeof e.groundY !== "number" || typeof e.heroSpawnX !== "number") {
      issues.push(`${fileName}: encounter "${id}" needs numeric width, groundY and heroSpawnX.`);
    }
    if (!Array.isArray(e.waves) || !Array.isArray(e.civilians)) {
      issues.push(`${fileName}: encounter "${id}" needs waves and civilians arrays.`);
    }
  }
  if (issues.length > 0) throw new GameDataError(issues);
  return raw as EncountersData;
}

function validateEncounters(data: GameData): string[] {
  const issues: string[] = [];
  const containerIds = new Set(data.loot.containers.map((c) => c.id));
  const missionIds = new Set(data.missions.missions.map((m) => m.id));
  const enemyIds = new Set(data.enemies.enemies.map((e) => e.id));
  const civilianTypeIds = new Set(data.civilians.types.map((t) => t.id));
  const rewardTableIds = new Set(data.civilians.rewardTables.map((t) => t.id));
  for (const enc of data.encounters.encounters) {
    const prefix = `encounters.json:${enc.id}`;
    if (!missionIds.has(enc.missionId)) issues.push(`${prefix} references missing mission "${enc.missionId}".`);
    if (enc.waves.length === 0) issues.push(`${prefix} needs at least one wave.`);
    for (const wid of duplicates(enc.waves.map((w) => w.id))) issues.push(`${prefix} has duplicate wave id "${wid}".`);
    for (const wave of enc.waves) {
      for (const spawn of wave.spawns) {
        const enemyId = String(spawn.enemyId ?? "");
        if (!enemyIds.has(enemyId)) issues.push(`${prefix} wave "${wave.id}" references missing enemy "${enemyId}".`);
      }
    }
    for (const cid of duplicates(enc.civilians.map((c) => String(c.id ?? "")))) {
      issues.push(`${prefix} has duplicate civilian placement id "${cid}".`);
    }
    for (const civ of enc.civilians) {
      const typeId = String(civ.civilianTypeId ?? "");
      if (!civilianTypeIds.has(typeId)) issues.push(`${prefix} civilian "${String(civ.id)}" references missing type "${typeId}".`);
      const tableId = String(civ.rewardTableId ?? "");
      if (!rewardTableIds.has(tableId)) issues.push(`${prefix} civilian "${String(civ.id)}" references missing reward table "${tableId}".`);
    }
    if (enc.loot !== undefined) {
      const lootIds = enc.loot.map((l) => l.id);
      for (const lid of duplicates(lootIds)) issues.push(`${prefix} has duplicate loot placement id "${lid}".`);
      for (const loot of enc.loot) {
        if (!containerIds.has(loot.containerId)) issues.push(`${prefix} loot "${loot.id}" references missing container "${loot.containerId}".`);
        if (typeof loot.x !== "number" || loot.x < 0 || loot.x > enc.width) issues.push(`${prefix} loot "${loot.id}" must be inside the encounter width.`);
      }
    }
    if (enc.terrain !== undefined) {
      const terrain = enc.terrain;
      if (terrain === null || typeof terrain !== "object") {
        issues.push(`${prefix} terrain must be an object.`);
      } else {
        for (const s of terrain.solids ?? []) {
          if (!(s.x1 > s.x0) || s.x0 < 0 || s.x1 > enc.width || !(s.top < enc.groundY)) {
            issues.push(`${prefix} terrain solid "${String(s.id ?? "?")}" needs 0 <= x0 < x1 <= width and top < groundY.`);
          }
        }
        for (const p of terrain.platforms ?? []) {
          if (!(p.x1 > p.x0) || p.x0 < 0 || p.x1 > enc.width || !(p.y < enc.groundY)) {
            issues.push(`${prefix} terrain platform "${String(p.id ?? "?")}" needs 0 <= x0 < x1 <= width and y < groundY.`);
          }
        }
        for (const r of terrain.stairs ?? []) {
          if (!(r.x1 > r.x0) || r.x0 < 0 || r.x1 > enc.width || !(r.y0 <= enc.groundY) || !(r.y1 <= enc.groundY)) {
            issues.push(`${prefix} terrain stair "${String(r.id ?? "?")}" needs 0 <= x0 < x1 <= width and y0/y1 <= groundY.`);
          }
        }
      }
    }
  }
  return issues;
}

function duplicates(values: string[]): string[] {
  const seen = new Set<string>();
  const repeated = new Set<string>();
  for (const value of values) {
    if (seen.has(value)) repeated.add(value);
    seen.add(value);
  }
  return [...repeated];
}

function validateCrossReferences(data: GameData): string[] {
  const issues: string[] = [];
  const { balance, heroes, enemies, buffs, loot, civilians, missions, training, progression } = data;
  const rules = balance.rules;

  // Balance and party scaling.
  const partySizes = balance.partySizeScaling.map((s) => s.partySize).sort((a, b) => a - b);
  if (partySizes.join(",") !== "1,2,3,4") {
    issues.push("balance.json: partySizeScaling must define party sizes 1, 2, 3 and 4 exactly once.");
  }
  for (const scaling of balance.partySizeScaling) {
    if (scaling.enemyDamage !== 1 || scaling.bossDamage !== 1) {
      issues.push(
        `balance.json: party size ${scaling.partySize} must not scale enemy or boss damage (expected 1.0).`,
      );
    }
  }

  // Heroes.
  for (const id of duplicates(heroes.heroes.map((h) => h.id))) {
    issues.push(`heroes.json: duplicate hero id "${id}".`);
  }
  for (const id of duplicates(heroes.heroes.flatMap((h) => h.abilities.map((a) => a.id)))) {
    issues.push(`heroes.json: ability id "${id}" must be globally unique.`);
  }
  for (const hero of heroes.heroes) {
    const primaries = hero.abilities.filter((a) => a.inputSlot === "primary");
    if (primaries.length !== 1) {
      issues.push(`heroes.json: hero "${hero.id}" must have exactly one primary ability.`);
    }
    const slots = hero.abilities.map((a) => a.inputSlot);
    if (new Set(slots).size !== slots.length) {
      issues.push(`heroes.json: hero "${hero.id}" uses an input slot more than once.`);
    }
    const abilityIds = hero.abilities.map((a) => a.id);
    if (new Set(abilityIds).size !== abilityIds.length) {
      issues.push(`heroes.json: hero "${hero.id}" has duplicate ability ids.`);
    }
    if (!(hero.stats.maxStamina > 0)) {
      issues.push(`heroes.json: hero "${hero.id}" needs a positive stats.maxStamina pool.`);
    }
  }

  // Ability shapes used by the combat framework (Phase 2).
  const abilityRequirements: Record<string, string[]> = {
    projectile: ["projectileSpeed", "range"],
    melee_arc: ["range", "arcDegrees"],
    area_barrage: ["radius", "ticks", "durationSeconds", "damageScale"],
    area_heal: ["radius", "healing"],
    shield: ["shield", "durationSeconds"],
    self_buff: ["durationSeconds", "buffModifiers"],
    area_freeze: ["radius", "freezeSeconds"],
  };
  for (const hero of heroes.heroes) {
    for (const ability of hero.abilities) {
      const required = abilityRequirements[ability.kind];
      if (!required) continue;
      for (const field of required) {
        if ((ability as Record<string, unknown>)[field] === undefined) {
          issues.push(
            `heroes.json: hero "${hero.id}" ability "${ability.id}" (kind ${ability.kind}) needs "${field}".`,
          );
        }
      }
    }
  }

  // Enemies and factions.
  for (const id of duplicates(enemies.enemies.map((e) => e.id))) {
    issues.push(`enemies.json: duplicate enemy id "${id}".`);
  }
  for (const id of duplicates(enemies.factions.map((f) => f.id))) {
    issues.push(`enemies.json: duplicate faction id "${id}".`);
  }
  const enemyById = new Map(enemies.enemies.map((enemy) => [enemy.id, enemy]));
  for (const faction of enemies.factions) {
    for (const enemyId of faction.enemyIds) {
      const enemy = enemyById.get(enemyId);
      if (!enemy) {
        issues.push(`enemies.json: faction "${faction.id}" references missing enemy "${enemyId}".`);
      } else if (enemy.factionId !== faction.id) {
        issues.push(`enemies.json: enemy "${enemyId}" is listed in faction "${faction.id}" but has another factionId.`);
      }
    }
  }
  for (const enemy of enemies.enemies) {
    if (!enemies.factions.some((f) => f.id === enemy.factionId)) {
      issues.push(`enemies.json: enemy "${enemy.id}" references missing faction "${enemy.factionId}".`);
    }
    if (enemy.tier === "boss" && !enemy.boss) {
      issues.push(`enemies.json: boss enemy "${enemy.id}" must define a boss block.`);
    }
    if (enemy.tier === "boss" && !enemy.poise) {
      issues.push(`enemies.json: boss enemy "${enemy.id}" must define poise for stagger reactions.`);
    }
    if (enemy.tier !== "boss" && enemy.boss) {
      issues.push(`enemies.json: non-boss enemy "${enemy.id}" must not define a boss block.`);
    }
    if (enemy.tier !== "boss" && enemy.phases) {
      issues.push(`enemies.json: non-boss enemy "${enemy.id}" must not define boss phases.`);
    }
    const attackIds = new Set(enemy.attacks.map((a) => a.id));
    if (attackIds.size !== enemy.attacks.length) {
      issues.push(`enemies.json: enemy "${enemy.id}" has duplicate attack ids.`);
    }
    const abilityIds = new Set(enemy.behaviors.map((b) => b.id));
    if (abilityIds.size !== enemy.behaviors.length) {
      issues.push(`enemies.json: enemy "${enemy.id}" has duplicate behavior ids.`);
    }
    const attackById = new Map(enemy.attacks.map((a) => [a.id, a]));
    for (const phase of enemy.phases ?? []) {
      const keys = Object.keys(phase.attackWeights ?? {});
      if (keys.length === 0) issues.push(`enemies.json: enemy "${enemy.id}" phase "${phase.id}" needs attackWeights.`);
      for (const key of keys) {
        const weighted = attackById.get(key);
        if (!weighted) {
          issues.push(`enemies.json: enemy "${enemy.id}" phase "${phase.id}" weights unknown attack "${key}".`);
        } else if (weighted.minPhase > 1 && phase.hpAtOrBelowPercent === 100) {
          issues.push(`enemies.json: enemy "${enemy.id}" phase "${phase.id}" weights "${key}" before its minPhase ${weighted.minPhase}.`);
        }
      }
    }
    for (const attack of enemy.attacks) {
      if (attack.kind === "melee_arc" && (!attack.range || !attack.arcDegrees)) {
        issues.push(`enemies.json: melee attack "${enemy.id}.${attack.id}" needs range and arcDegrees.`);
      }
      if (attack.kind === "projectile" && (!attack.projectileSpeed || !attack.range)) {
        issues.push(`enemies.json: projectile attack "${enemy.id}.${attack.id}" needs range and projectileSpeed.`);
      }
      if (attack.kind === "charge" && (!attack.chargeSpeed || !attack.range)) {
        issues.push(`enemies.json: charge attack "${enemy.id}.${attack.id}" needs range and chargeSpeed.`);
      }
      if (attack.telegraphSeconds <= 0) {
        issues.push(`enemies.json: attack "${enemy.id}.${attack.id}" needs a readable telegraph.`);
      }
      if (attack.dealsDamage === false && (attack.baseDamage !== 0 || attack.damageScale !== 0)) {
        issues.push(
          `enemies.json: non-damaging attack "${enemy.id}.${attack.id}" must set baseDamage and damageScale to 0.`,
        );
      }
      if (attack.kind === "self_buff") {
        if (!attack.buffModifiers || Object.keys(attack.buffModifiers).length === 0) {
          issues.push(`enemies.json: self buff "${enemy.id}.${attack.id}" needs buffModifiers.`);
        }
        if (!attack.durationSeconds || attack.durationSeconds <= 0) {
          issues.push(`enemies.json: self buff "${enemy.id}.${attack.id}" needs durationSeconds above zero.`);
        }
        if (attack.dealsDamage !== false) {
          issues.push(`enemies.json: self buff "${enemy.id}.${attack.id}" must set dealsDamage to false.`);
        }
      }
      if (attack.kind === "summon_allies") {
        if (!attack.summons || attack.summons.length === 0) {
          issues.push(`enemies.json: summon attack "${enemy.id}.${attack.id}" needs summons.`);
        }
        if (attack.dealsDamage !== false) {
          issues.push(`enemies.json: summon attack "${enemy.id}.${attack.id}" must set dealsDamage to false.`);
        }
        if (attack.maxUses === undefined) {
          issues.push(`enemies.json: summon attack "${enemy.id}.${attack.id}" needs maxUses to bound spawning.`);
        }
      }
      if (attack.kind === "projectile" && attack.splashRadius !== undefined && attack.splashRadius > 0 && !(attack.splashDamageScale && attack.splashDamageScale > 0)) {
        issues.push(`enemies.json: explosive projectile "${enemy.id}.${attack.id}" needs splashDamageScale above zero.`);
      }
      for (const summon of attack.summons ?? []) {
        const ally = enemyById.get(summon.enemyId);
        if (!ally) {
          issues.push(`enemies.json: attack "${enemy.id}.${attack.id}" summons missing enemy "${summon.enemyId}".`);
        } else if (ally.tier === "boss") {
          issues.push(`enemies.json: attack "${enemy.id}.${attack.id}" must not summon boss "${summon.enemyId}".`);
        } else if (ally.factionId !== enemy.factionId) {
          issues.push(`enemies.json: attack "${enemy.id}.${attack.id}" summons "${summon.enemyId}" from another faction.`);
        }
      }
    }
    if (enemy.phases) {
      const hpThresholds = enemy.phases.map((p) => p.hpAtOrBelowPercent);
      for (let i = 1; i < hpThresholds.length; i += 1) {
        if ((hpThresholds[i] ?? 0) >= (hpThresholds[i - 1] ?? 0)) {
          issues.push(`enemies.json: boss "${enemy.id}" phase HP thresholds must strictly decrease.`);
        }
      }
      const attackById = new Map(enemy.attacks.map((a) => [a.id, a]));
      for (const phase of enemy.phases) {
        for (const [attackId, weight] of Object.entries(phase.attackWeights)) {
          const attack = attackById.get(attackId);
          if (!attack) {
            issues.push(`enemies.json: boss "${enemy.id}" phase "${phase.id}" references missing attack "${attackId}".`);
            continue;
          }
          if (weight > 0) {
            issues.push(
              ...(attack.minPhase > Number(phase.id.replace(/\D/g, ""))
                ? [`enemies.json: boss "${enemy.id}" phase "${phase.id}" weights locked attack "${attackId}".`]
                : []),
            );
          }
        }
      }
    }
  }

  // Buffs.
  const buffIds = new Set(buffs.buffs.map((b) => b.id));
  for (const id of duplicates([...buffIds])) {
    issues.push(`buffs.json: duplicate buff id "${id}".`);
  }
  for (const buff of buffs.buffs) {
    if (Object.keys(buff.modifiers).length === 0) {
      issues.push(`buffs.json: buff "${buff.id}" needs at least one modifier.`);
    }
  }

  const validRewards = new Set<string>(["nothing", "potion", "mana"]);
  for (const id of buffIds) validRewards.add(`buff:${id}`);
  for (const future of progression.save.futureUnlocks) validRewards.add(`future:${future.id}`);

  // Phase 7: save system rules.
  {
    const save = progression.save;
    const heroIds = new Set(heroes.heroes.map((h) => h.id));
    if (save.maxPotions !== rules.maxPotions) {
      issues.push(`progression.json: save.maxPotions (${save.maxPotions}) must equal balance.json rules.maxPotions (${rules.maxPotions}).`);
    }
    if (save.startingPotions > save.maxPotions) {
      issues.push("progression.json: save.startingPotions must not exceed save.maxPotions.");
    }
    for (const id of duplicates(save.heroes.map((h) => h.heroId))) {
      issues.push(`progression.json: duplicate hero id "${id}" in save.heroes.`);
    }
    for (const hero of save.heroes) {
      if (!heroIds.has(hero.heroId)) issues.push(`progression.json: save.heroes references missing hero "${hero.heroId}".`);
    }
    for (const hero of heroes.heroes) {
      if (!save.heroes.some((h) => h.heroId === hero.id)) issues.push(`progression.json: save.heroes is missing hero "${hero.id}".`);
    }
    if (!save.heroes.some((h) => h.unlocked) && heroes.heroes.length > 0) {
      issues.push("progression.json: at least one hero must be unlocked in a new profile.");
    }
    for (let i = 1; i < save.levels.length; i += 1) {
      if ((save.levels[i] ?? 0) <= (save.levels[i - 1] ?? 0)) issues.push("progression.json: save.levels must strictly increase.");
    }
    if (save.levels[0] !== 0) issues.push("progression.json: save.levels must start at 0.");
    for (const id of duplicates(save.futureUnlocks.map((f) => f.id))) {
      issues.push(`progression.json: duplicate future unlock id "${id}".`);
    }
    const hasNothing = loot.lootTables.some((t) => t.entries.some((e) => e.reward === "nothing" && e.weight > 0));
    if (!hasNothing) issues.push("loot.json: at least one loot table must be able to give nothing (not every object holds loot).");
  }

  const validateLootTable = (
    fileName: string,
    table: { id: string; entries: Array<{ reward: string; weight: number }> },
    nonZeroRequired: boolean,
  ): void => {
    const totalWeight = table.entries.reduce((sum, entry) => sum + entry.weight, 0);
    if (totalWeight <= 0) {
      issues.push(`${fileName}: table "${table.id}" must have total weight above zero.`);
    }
    for (const entry of table.entries) {
      if (!validRewards.has(entry.reward)) {
        issues.push(`${fileName}: table "${table.id}" references unknown reward "${entry.reward}".`);
      }
    }
    if (nonZeroRequired && table.entries.every((entry) => entry.weight === 0)) {
      issues.push(`${fileName}: table "${table.id}" has no possible reward.`);
    }
  };

  // Loot.
  for (const id of duplicates(loot.containers.map((c) => c.id))) {
    issues.push(`loot.json: duplicate container id "${id}".`);
  }
  for (const id of duplicates(loot.lootTables.map((t) => t.id))) {
    issues.push(`loot.json: duplicate loot table id "${id}".`);
  }
  const lootTableIds = new Set(loot.lootTables.map((t) => t.id));
  for (const table of loot.lootTables) validateLootTable("loot.json", table, true);
  for (const container of loot.containers) {
    if (!lootTableIds.has(container.lootTableId)) {
      issues.push(`loot.json: container "${container.id}" references missing loot table "${container.lootTableId}".`);
    }
    if (container.openMethod === "interact" && container.interactHoldSeconds === undefined) {
      issues.push(`loot.json: interactable container "${container.id}" needs interactHoldSeconds.`);
    }
  }

  // Civilians.
  for (const id of duplicates(civilians.types.map((t) => t.id))) {
    issues.push(`civilians.json: duplicate civilian type id "${id}".`);
  }
  for (const id of duplicates(civilians.rewardTables.map((t) => t.id))) {
    issues.push(`civilians.json: duplicate reward table id "${id}".`);
  }
  const civilianTypeIds = new Set(civilians.types.map((t) => t.id));
  const civilianRewardTableIds = new Set(civilians.rewardTables.map((t) => t.id));
  for (const table of civilians.rewardTables) validateLootTable("civilians.json", table, true);
  for (const type of civilians.types) {
    if (!civilianRewardTableIds.has(type.rewardTableId)) {
      issues.push(
        `civilians.json: type "${type.id}" references missing reward table "${type.rewardTableId}".`,
      );
    }
  }

  // Phase 2 training arena.
  for (const id of duplicates(training.dummies.map((d) => d.id))) {
    issues.push(`training.json: duplicate dummy id "${id}".`);
  }
  const trainingDummyIds = new Set(training.dummies.map((d) => d.id));
  const trainingBuffIds = new Set(buffs.buffs.map((b) => b.id));
  for (const spawn of training.spawns) {
    if (!trainingDummyIds.has(spawn.dummyId)) {
      issues.push(`training.json: spawn references missing dummy "${spawn.dummyId}".`);
    }
  }
  for (const pedestal of training.pedestals) {
    if (!trainingBuffIds.has(pedestal.buffId)) {
      issues.push(`training.json: pedestal references missing buff "${pedestal.buffId}".`);
    }
  }
  const arena = training.arena;
  for (const spawn of training.spawns) {
    if (spawn.x < 0 || spawn.x > arena.width || spawn.y > arena.height) {
      issues.push(`training.json: spawn of "${spawn.dummyId}" is outside the arena.`);
    }
  }
  if (arena.spawnX < 0 || arena.spawnX > arena.width) {
    issues.push("training.json: arena.spawnX is outside the arena.");
  }
  for (const dummy of training.dummies) {
    if (dummy.role === "sparring" && dummy.attacks.length === 0) {
      issues.push(`training.json: sparring dummy "${dummy.id}" needs at least one attack.`);
    }
  }

  // Mission progression.
  if (missions.startMissionId !== missions.missions[0]?.id) {
    issues.push("missions.json: startMissionId must point to the first mission in progression order.");
  }
  for (const id of duplicates(missions.missions.map((m) => m.id))) {
    issues.push(`missions.json: duplicate mission id "${id}".`);
  }
  for (const id of duplicates(missions.missions.map((m) => String(m.order)))) {
    issues.push(`missions.json: duplicate mission order "${id}".`);
  }
  const orders = missions.missions.map((m) => m.order).sort((a, b) => a - b);
  for (let i = 0; i < orders.length; i += 1) {
    if (orders[i] !== i + 1) {
      issues.push("missions.json: mission order values must be contiguous starting at 1.");
      break;
    }
  }
  const missionById = new Map(missions.missions.map((m) => [m.id, m]));
  if (!missionById.has(missions.startMissionId)) {
    issues.push(`missions.json: startMissionId "${missions.startMissionId}" does not exist.`);
  }
  for (const mission of missions.missions) {
    const prefix = `missions.json: mission "${mission.id}"`;
    if (mission.nextMissionId !== null) {
      if (mission.nextMissionId === mission.id) {
        issues.push(`${prefix} must not point to itself as nextMissionId.`);
      } else if (!missionById.has(mission.nextMissionId)) {
        issues.push(`${prefix} references missing nextMissionId "${mission.nextMissionId}".`);
      }
    }
    const sectionIds = mission.sections.map((s) => s.id);
    for (const id of duplicates(sectionIds)) issues.push(`${prefix} has duplicate section id "${id}".`);
    const sectionById = new Map(mission.sections.map((s) => [s.id, s]));
    const waveIds = mission.sections.flatMap((s) => s.waves.map((w) => w.id));
    for (const id of duplicates(waveIds)) issues.push(`${prefix} has duplicate wave id "${id}".`);
    const placementIds = mission.sections.flatMap((s) => s.loot.map((l) => l.placementId));
    for (const id of duplicates(placementIds)) issues.push(`${prefix} has duplicate loot placement id "${id}".`);

    const targetSeconds = mission.sections.reduce((sum, s) => sum + s.targetSeconds, 0);
    const targetMinutes = targetSeconds / 60;
    if (targetMinutes < mission.estimatedMinutes.min || targetMinutes > mission.estimatedMinutes.max) {
      issues.push(
        `${prefix} section targets total ${targetMinutes.toFixed(1)} minutes, outside ` +
          `${mission.estimatedMinutes.min}-${mission.estimatedMinutes.max}.`,
      );
    }

    // Replay rewards: medal thresholds and rank ladder.
    if (mission.medals) {
      const medals = mission.medals;
      const maxScore = medals.points.gold * 4;
      if (medals.points.silver >= medals.points.gold || medals.points.bronze >= medals.points.silver) {
        issues.push(`${prefix} medals.points must fall from gold to silver to bronze.`);
      }
      for (let i = 0; i < medals.ranks.length; i += 1) {
        const rank = medals.ranks[i];
        const previous = i > 0 ? medals.ranks[i - 1] : undefined;
        if (!rank) continue;
        if (i === 0 && rank.minScore > maxScore) {
          issues.push(`${prefix} medals.ranks[0].minScore is above the maximum medal score ${maxScore}.`);
        }
        if (previous && rank.minScore >= previous.minScore) {
          issues.push(`${prefix} medals.ranks must have strictly falling minScore values.`);
        }
      }
      if (medals.ranks[medals.ranks.length - 1]?.minScore !== 0) {
        issues.push(`${prefix} medals.ranks must end at minScore 0 so every clear gets a rank.`);
      }
      for (const id of duplicates(medals.ranks.map((r) => r.id))) {
        issues.push(`${prefix} has duplicate medal rank id "${id}".`);
      }
      const cats = medals.categories;
      const wants: Array<[string, "lower" | "higher"]> = [
        ["time", "lower"],
        ["downs", "lower"],
        ["civilians", "higher"],
        ["containers", "higher"],
      ];
      for (const [key, direction] of wants) {
        const cat = cats[key as keyof typeof cats];
        if (cat.direction !== direction) {
          issues.push(`${prefix} medals.categories.${key}.direction must be "${direction}".`);
        }
        const ordered = direction === "lower" ? cat.gold <= cat.silver && cat.silver <= cat.bronze : cat.gold >= cat.silver && cat.silver >= cat.bronze;
        if (!ordered) {
          issues.push(`${prefix} medals.categories.${key} thresholds must run from gold to bronze (${direction} is better).`);
        }
      }
      const containerTotal = mission.sections.reduce((sum, s) => sum + s.loot.length, 0);
      if (cats.time.gold <= 0) issues.push(`${prefix} medals.categories.time.gold must be above 0 seconds.`);
      if (cats.civilians.gold > mission.civilians.length || cats.civilians.gold < 1) {
        issues.push(`${prefix} medals.categories.civilians.gold must be 1..${mission.civilians.length}.`);
      }
      if (cats.containers.gold > containerTotal || cats.containers.gold < 1) {
        issues.push(`${prefix} medals.categories.containers.gold must be 1..${containerTotal}.`);
      }
    }

    let totalEnemies = 0;
    for (const section of mission.sections) {
      for (const wave of section.waves) {
        for (const spawn of wave.spawns) {
          const enemy = enemyById.get(spawn.enemyId);
          if (!enemy) {
            issues.push(`${prefix} section "${section.id}" wave "${wave.id}" references missing enemy "${spawn.enemyId}".`);
            continue;
          }
          totalEnemies += spawn.count;
          if (enemy.tier === "boss" && section.id !== mission.boss.sectionId) {
            issues.push(`${prefix} spawns boss "${enemy.id}" outside the boss section.`);
          }
          if (section.id === mission.boss.sectionId && enemy.tier !== "boss") {
            issues.push(`${prefix} boss section "${section.id}" must not spawn regular enemies.`);
          }
        }
      }
      for (const lootPlacement of section.loot) {
        if (!loot.containers.some((c) => c.id === lootPlacement.containerId)) {
          issues.push(
            `${prefix} section "${section.id}" references missing loot container "${lootPlacement.containerId}".`,
          );
        }
        if (!lootPlacement.spawnPoint.startsWith(`${section.id}.`)) {
          issues.push(
            `${prefix} loot "${lootPlacement.placementId}" spawnPoint should start with "${section.id}.".`,
          );
        }
      }
    }
    if (totalEnemies < 1) issues.push(`${prefix} has no enemies.`);

    const bossSection = sectionById.get(mission.boss.sectionId);
    if (!bossSection) {
      issues.push(`${prefix} boss section "${mission.boss.sectionId}" does not exist.`);
    } else if (bossSection.kind !== "boss") {
      issues.push(`${prefix} boss section "${mission.boss.sectionId}" must have kind "boss".`);
    }
    const bossEnemy = enemyById.get(mission.boss.enemyId);
    if (!bossEnemy) {
      issues.push(`${prefix} references missing boss enemy "${mission.boss.enemyId}".`);
    } else {
      if (bossEnemy.tier !== "boss") issues.push(`${prefix} boss "${bossEnemy.id}" is not tier "boss".`);
      const bossSpawns = bossSection?.waves.flatMap((w) => w.spawns).filter((s) => s.enemyId === bossEnemy.id) ?? [];
      if (bossSpawns.length !== 1 || bossSpawns[0]?.count !== 1) {
        issues.push(`${prefix} must spawn its boss exactly once in the boss section.`);
      }
      if (bossEnemy.boss && bossEnemy.boss.intro.cinematicId !== mission.boss.introCinematicId) {
        issues.push(`${prefix} introCinematicId must match enemy boss.intro.cinematicId.`);
      }
      if (bossEnemy.boss && mission.boss.stopEnemySpawnsOnDeath !== bossEnemy.boss.death.stopEnemySpawns) {
        issues.push(`${prefix} stopEnemySpawnsOnDeath must match the boss death config.`);
      }
    }

    if (!mission.sections.some((s) => s.kind === "intro")) {
      issues.push(`${prefix} needs an intro section.`);
    }
    if (mission.civilians.length < 1) {
      issues.push(`${prefix} needs at least one civilian rescue opportunity.`);
    }
    for (const id of duplicates(mission.civilians.map((c) => c.id))) {
      issues.push(`${prefix} has duplicate civilian placement id "${id}".`);
    }
    for (const civilian of mission.civilians) {
      if (!civilianTypeIds.has(civilian.civilianTypeId)) {
        issues.push(`${prefix} civilian "${civilian.id}" references missing type "${civilian.civilianTypeId}".`);
      }
      if (!civilianRewardTableIds.has(civilian.rewardTableId)) {
        issues.push(`${prefix} civilian "${civilian.id}" references missing reward table "${civilian.rewardTableId}".`);
      }
      const section = sectionById.get(civilian.sectionId);
      if (!section) {
        issues.push(`${prefix} civilian "${civilian.id}" references missing section "${civilian.sectionId}".`);
      }
      if (!civilian.spawnPoint.startsWith(`${civilian.sectionId}.`)) {
        issues.push(`${prefix} civilian "${civilian.id}" spawnPoint should start with "${civilian.sectionId}.".`);
      }
    }
  }

  return issues;
}

export function loadGameData(explicitDir?: string): GameData {
  const dataDir = resolveDataDir(explicitDir);

  const parsed: GameData = {
    balance: readJsonFile(dataDir, "balance.json", balanceSchema),
    heroes: readJsonFile(dataDir, "heroes.json", heroesSchema),
    enemies: readJsonFile(dataDir, "enemies.json", enemiesSchema),
    buffs: readJsonFile(dataDir, "buffs.json", buffsSchema),
    loot: readJsonFile(dataDir, "loot.json", lootSchema),
    civilians: readJsonFile(dataDir, "civilians.json", civiliansSchema),
    missions: readJsonFile(dataDir, "missions.json", missionsSchema),
    training: readJsonFile(dataDir, "training.json", trainingSchema),
    encounters: readEncounterFile(dataDir),
    progression: readJsonFile(dataDir, "progression.json", progressionSchema),
  };

  const issues = [...validateCrossReferences(parsed), ...validateEncounters(parsed)];
  if (issues.length > 0) throw new GameDataError(issues);

  return parsed;
}

export function dataSummary(data: GameData): Record<string, number> {
  const mission = data.missions.missions[0];
  const enemySpawns =
    mission?.sections.reduce(
      (sectionSum, section) =>
        sectionSum + section.waves.reduce((waveSum, wave) => waveSum + wave.spawns.reduce((sum, s) => sum + s.count, 0), 0),
      0,
    ) ?? 0;
  return {
    heroes: data.heroes.heroes.length,
    abilities: data.heroes.heroes.reduce((sum, hero) => sum + hero.abilities.length, 0),
    enemyArchetypes: data.enemies.enemies.length,
    buffs: data.buffs.buffs.length,
    lootContainers: data.loot.containers.length,
    lootTables: data.loot.lootTables.length,
    civilianTypes: data.civilians.types.length,
    missions: data.missions.missions.length,
    missionEnemySpawns: enemySpawns,
    missionCivilians: mission?.civilians.length ?? 0,
    missionTargetMinutes: mission ? mission.sections.reduce((sum, s) => sum + s.targetSeconds, 0) / 60 : 0,
    trainingDummies: data.training.dummies.length,
    trainingSpawns: data.training.spawns.length,
    buffPedestals: data.training.pedestals.length,
    encounters: data.encounters.encounters.length,
    encounterLoot: data.encounters.encounters.reduce((sum, e) => sum + (e.loot?.length ?? 0), 0),
    futureUnlocks: data.progression.save.futureUnlocks.length,
    levels: data.progression.save.levels.length,
  };
}
