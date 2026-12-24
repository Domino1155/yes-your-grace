/**
 * Realmbreakers - authoritative multiplayer mission simulation (Phase 5).
 *
 * One MissionSim runs per active room on the server. It owns the whole
 * combat state: heroes, waves, bandit AI, civilians, loot containers, world
 * pickups, revive interactions and the mission outcome. Clients send input
 * intentions only; every damage, heal, mana cost, cooldown, enemy death, loot
 * roll, civilian reward, potion use, revive and mission result is decided
 * here and broadcast through 20 Hz snapshots with sequenced events.
 *
 * The simulation is a direct TypeScript port of the GDScript mission scene
 * (client/src/mission/mission.gd) built on the ported combat core, so the
 * same data drives both. World pickups, loot containers and the revive
 * system are new in Phase 5 and live only here (solo play keeps its own
 * mission scene unchanged).
 */

import type { GameData, EncounterLayout } from "../data/loader.js";
import {
  CombatEngine,
  Combatant,
  CombatRules,
  Rng,
  buffDefFromData,
  VFX_COLORS,
  type Dict,
  type EngineEvent,
} from "./combat.js";
import { makeAIState, updateAI, notifyAIEvent, callForHelpAI, currentAnim, telegraphProgress, pendingAttack, STATE_DEAD, type AIState } from "./ai.js";
import { CivilianManager, STATE_TIED, STATE_RESCUED, PHASE_WAITING, PHASE_FREED, PHASE_CAPTURED, PHASE_REWARDED } from "./civilians.js";
import { Terrain, TERRAIN_NO_IGNORE, type TerrainLayout } from "./terrain.js";
import type { CheckpointInfoV2, MissionResultV2, SnapshotArea, SnapshotCivilian, SnapshotContainer, SnapshotEnemy, SnapshotEvent, SnapshotPickup, SnapshotPlayer, SnapshotProjectile, SnapshotV2 } from "../../../shared/protocol/v2.js";

export type MissionOutcome = "active" | "success" | "failed";

/** Mid-mission rejoin: a returning hero farther than this from every teammate moves to the party. */
export const REJOIN_SNAP_DISTANCE = 140;
/** Mid-mission rejoin: gap between the returning hero and the teammate it stands beside. */
const JOIN_OFFSETS = [-34, 34, -68, 68, -102, 102];

/** Co-op safety nets: wipes at the same checkpoint before a retry gets soft help. */
export const SOFTEN_AFTER_WIPES = 2;
/** Enemy HP multiplier on a soft retry (-20%), bosses included. */
export const SOFTEN_ENEMY_HP_SCALE = 0.8;
/** Extra potions each hero starts with on a soft retry. */
export const SOFTEN_BONUS_POTIONS = 1;
/** Distance from a section start x where the party respawns after a checkpoint retry. */
export const CHECKPOINT_SPAWN_OFFSET = 48;

/** Per-player state carried across a checkpoint retry (keyed by player id). */
export interface CheckpointPlayerState {
  potions: number;
  pickupsCollected: number;
  futureUnlocks: Record<string, number>;
}

/**
 * Co-op checkpoint kept for one section start. The simulation saves it when the
 * party first enters a new section; RoomManager stores the updated record
 * (`checkpointForRetry()`) across the wipe retry and hands it to the new sim.
 */
export interface MissionCheckpoint {
  sectionIndex: number;
  sectionId: string;
  sectionName: string;
  /** Respawn x for the first hero (the other heroes follow at +46 steps). */
  spawnX: number;
  /** Waves that start before this section: restored as spawned and cleared. */
  clearedWaveIds: string[];
  /** Civilians already rescued when the checkpoint was saved. */
  rescuedCivilians: string[];
  /** Loot containers already opened when the checkpoint was saved. */
  openedContainers: string[];
  players: Record<string, CheckpointPlayerState>;
  /** Mission stats carried into the retry (cumulative run totals). */
  stats: { banditsDefeated: number; downs: number; revives: number; potionRevives: number; lootCollected: number; containersOpened: number };
  /** Mission seconds played before the attempt that starts from this checkpoint. */
  elapsed: number;
  /** Wipes at this checkpoint since the party last reached a new section. */
  wipes: number;
  /** 1 when this checkpoint attempt has soft help (-20% enemy HP, +1 potion), else 0. */
  soften: number;
}

export interface MissionInput {
  seq: number;
  move: number;
  aimX: number;
  aimY: number;
  jump: boolean;
  primary: boolean;
  ability: boolean;
  potion: boolean;
  interact: boolean;
  revive: boolean;
  crouch: boolean;
  block: boolean;
  dash: boolean;
}

interface QueuedInput {
  seq: number;
  move: number;
  aimX: number;
  aimY: number;
  revive: boolean;
  interact: boolean;
  jump: boolean;
  primary: boolean;
  ability: boolean;
  potion: boolean;
  crouch: boolean;
  block: boolean;
  dash: boolean;
  interactPressed: boolean;
}

/** Largest input seq accepted as the first packet of a new client input stream. */
const STREAM_START_MAX_SEQ = 30;

export interface MissionPlayer {
  id: string;
  name: string;
  heroId: string;
  spawnX: number;
  c: Combatant;
  connected: boolean;
  input: MissionInput;
  pending: QueuedInput | null;
  lastRawInteract: boolean;
  ackSeq: number;
  /** True until the first input of a new stream (seq 1) arrives after a mission (re)start. */
  awaitStreamStart: boolean;
  reviveTarget: string;
  reviveProgress: number;
  beingRevivedBy: string;
  interactProgress: number;
  interactContainer: string;
  wasCasting: boolean;
  blockedReviveBy: string;
  lastX: number;
  anim: string;
  removeAt: number | null;
  /** Phase 7: per-player counters saved to the profile (future unlocks, pickups). */
  pickupsCollected: number;
  futureUnlocks: Record<string, number>;
  /** True for a server-side CPU companion (it stays near the human players). */
  cpu: boolean;
}

interface WaveState {
  id: string;
  index: number;
  trigger: string;
  triggerX: number;
  delaySeconds: number;
  delayLeft: number;
  spawned: boolean;
  cleared: boolean;
  spawns: Dict[];
  enemyIds: string[];
  def: Dict;
}

interface ContainerState {
  id: string;
  containerId: string;
  def: Dict;
  c: Combatant;
  x: number;
  y: number;
  opened: boolean;
  holdProgress: number;
  openedBy: string;
}

interface PickupState {
  id: string;
  kind: string;
  buffId: string;
  futureId: string;
  name: string;
  color: string;
  x: number;
  y: number;
  ttl: number;
  claimLock: number;
}

/**
 * Boss arrival cutscene hold. When the boss wave spawns and the encounter's
 * boss block has a `cutscene`, the whole fight freezes (no inputs, no AI, no
 * projectiles, no timers) until every connected player has finished or
 * skipped the cutscene, or until `total` seconds have passed.
 */
export interface BossIntroHold {
  /** Instance id of the boss enemy the cutscene is announcing. */
  enemyId: string;
  /** Wave that spawned the boss. */
  waveId: string;
  /** Seconds left before the hold ends on its own. */
  remaining: number;
  /** Total hold seconds allowed (encounter boss.cutscene.holdSeconds). */
  total: number;
  /** Connected players that finished or skipped the cutscene. */
  acked: Set<string>;
}

const DROP_KEYS = new Set(["target", "caster", "source", "projectile", "area", "def", "c", "aim", "owner", "raw", "snapshot", "ability"]);
const WAVE_GRACE = 0.0001;

function wireValue(v: unknown): unknown {
  if (v === null || v === undefined) return null;
  if (typeof v === "number" || typeof v === "string" || typeof v === "boolean") return v;
  if (Array.isArray(v)) return v.map(wireValue);
  if (typeof v === "object") {
    const rec = v as Dict;
    if (typeof rec.x === "number" && typeof rec.y === "number" && Object.keys(rec).length <= 3) return { x: rec.x, y: rec.y };
    const out: Dict = {};
    for (const [k, val] of Object.entries(rec)) {
      if (DROP_KEYS.has(k) || typeof val === "function") continue;
      if (val instanceof Combatant || k === "stats" || k === "status") continue;
      out[k] = wireValue(val);
    }
    return out;
  }
  return undefined;
}

function wireEvent(ev: Dict): Dict {
  const out: Dict = {};
  for (const [k, val] of Object.entries(ev)) {
    if (DROP_KEYS.has(k) || typeof val === "function") continue;
    out[k] = wireValue(val);
  }
  return out;
}

function sign(v: number): number {
  return v > 0 ? 1 : v < 0 ? -1 : 0;
}

function cloneCheckpoint(cp: MissionCheckpoint): MissionCheckpoint {
  const players: Record<string, CheckpointPlayerState> = {};
  for (const [id, p] of Object.entries(cp.players ?? {})) {
    players[id] = { potions: p.potions, pickupsCollected: p.pickupsCollected, futureUnlocks: { ...p.futureUnlocks } };
  }
  return {
    sectionIndex: cp.sectionIndex,
    sectionId: cp.sectionId,
    sectionName: cp.sectionName,
    spawnX: cp.spawnX,
    clearedWaveIds: [...cp.clearedWaveIds],
    rescuedCivilians: [...cp.rescuedCivilians],
    openedContainers: [...cp.openedContainers],
    players,
    stats: { ...cp.stats },
    elapsed: cp.elapsed,
    wipes: cp.wipes,
    soften: cp.soften,
  };
}

/** Wire summary of a checkpoint record (what the retry gets). */
export function checkpointInfoFrom(cp: MissionCheckpoint): CheckpointInfoV2 {
  const soft = cp.soften > 0;
  return {
    sectionIndex: cp.sectionIndex,
    sectionId: cp.sectionId,
    sectionName: cp.sectionName,
    wipes: cp.wipes,
    soften: soft ? 1 : 0,
    enemyHpPercent: soft ? Math.round(SOFTEN_ENEMY_HP_SCALE * 100) : 100,
    bonusPotions: soft ? SOFTEN_BONUS_POTIONS : 0,
  };
}

export class MissionSim {
  readonly data: GameData;
  readonly rules: CombatRules;
  readonly missionId: string;
  readonly missionName: string;
  readonly encounterId: string;
  readonly encounterName: string;
  readonly encounter: EncounterLayout;
  readonly seed: number;
  readonly width: number;
  readonly groundY: number;
  readonly heroSpawnX: number;
  readonly tickRate: number;
  readonly snapshotRate: number;
  readonly terrain: Terrain | null;

  engine: CombatEngine;
  rng: Rng;
  civilians: CivilianManager;
  players = new Map<string, MissionPlayer>();
  playerOrder: string[] = [];
  enemies: AIState[] = [];
  waves: WaveState[] = [];
  containers = new Map<string, ContainerState>();
  containerOrder: string[] = [];
  pickups: PickupState[] = [];
  buffDefs = new Map<string, Dict>();
  lootTables = new Map<string, Dict>();
  /** Phase 7: future unlock items that loot can hold (progression.json). */
  futureDefs = new Map<string, Dict>();
  heroDefs = new Map<string, Dict>();
  enemyDefs = new Map<string, Dict>();

  /** Active boss arrival cutscene hold, or null when the fight is running. */
  bossIntroHold: BossIntroHold | null = null;

  /** Checkpoint saved when the party entered its current section (null before the first step). */
  checkpoint: MissionCheckpoint | null = null;
  /** True when this simulation was built by restarting from a checkpoint after a wipe. */
  restoredFromCheckpoint = false;
  /** Encounter sections in order: id, display name and start x. */
  readonly sections: Array<{ id: string; name: string; x0: number }> = [];
  private readonly sectionOrder = new Map<string, number>();
  private currentSectionIndex = -1;
  private baseElapsed = 0;
  private softenEnemyScale = 1;
  private softenBonusPotions = 0;

  state: MissionOutcome = "active";
  failReason = "";
  tick = 0;
  time = 0;
  waveClock = 0;
  pendingEvents: SnapshotEvent[] = [];
  eventSeq = 0;
  nextId = 1;
  result: MissionResultV2["stats"] | null = null;

  constructor(data: GameData, options: { encounterId?: string; missionId?: string; seed: number; players: Array<{ id: string; name: string; heroId: string; potions?: number; cpu?: boolean }>; tickRate?: number; snapshotRate?: number; checkpoint?: MissionCheckpoint | null }) {
    this.data = data;
    this.rules = CombatRules.fromBalance(data.balance as unknown as Dict);
    this.rng = new Rng((options.seed ^ 0x51f15e) >>> 0);
    const mission = data.missions.missions.find((m) => m.id === options.missionId) ?? data.missions.missions[0];
    const encounter = data.encounters.encounters.find((e) => e.id === options.encounterId) ?? data.encounters.encounters.find((e) => e.missionId === mission?.id) ?? data.encounters.encounters[0];
    if (!encounter) throw new Error("No encounter layout found in encounters.json");
    this.encounter = encounter;
    this.encounterId = encounter.id;
    this.encounterName = encounter.name;
    this.missionId = mission?.id ?? encounter.missionId;
    this.missionName = mission?.name ?? encounter.name;
    this.seed = options.seed >>> 0;
    this.width = encounter.width;
    this.groundY = encounter.groundY;
    this.heroSpawnX = encounter.heroSpawnX;
    this.tickRate = options.tickRate ?? this.rules.serverSimulationRate ?? 30;
    this.snapshotRate = options.snapshotRate ?? this.rules.snapshotRate ?? 20;
    const terrainLayout = (encounter as unknown as { terrain?: TerrainLayout }).terrain;
    const terrain = terrainLayout ? new Terrain(this.groundY, terrainLayout) : null;
    this.terrain = terrain && !terrain.isEmpty() ? terrain : null;

    // Co-op safety nets: sections are the checkpoint boundaries; a retry after a
    // wipe rebuilds the sim from the checkpoint saved at the current section.
    const rawSections = (encounter as unknown as { sections?: Array<{ id?: unknown; name?: unknown; x0?: unknown }> }).sections;
    if (Array.isArray(rawSections)) {
      for (const s of rawSections) {
        if (!s || typeof s !== "object") continue;
        const x0 = Number(s.x0 ?? 0);
        const id = String(s.id ?? "");
        if (id) this.sectionOrder.set(id, this.sections.length);
        this.sections.push({ id, name: String(s.name ?? ""), x0: Number.isFinite(x0) ? x0 : 0 });
      }
    }
    const restored = options.checkpoint ?? null;
    this.restoredFromCheckpoint = restored !== null;
    this.checkpoint = restored ? cloneCheckpoint(restored) : null;
    this.currentSectionIndex = restored ? Math.max(0, Math.min(Math.max(0, this.sections.length - 1), restored.sectionIndex)) : -1;
    this.baseElapsed = restored ? Math.max(0, restored.elapsed) : 0;
    this.softenEnemyScale = restored && restored.soften > 0 ? SOFTEN_ENEMY_HP_SCALE : 1;
    this.softenBonusPotions = restored && restored.soften > 0 ? SOFTEN_BONUS_POTIONS : 0;

    for (const hero of data.heroes.heroes) this.heroDefs.set(hero.id, hero as unknown as Dict);
    for (const enemy of data.enemies.enemies) this.enemyDefs.set(enemy.id, enemy as unknown as Dict);
    for (const buff of data.buffs.buffs) this.buffDefs.set("buff:" + buff.id, buffDefFromData(buff as unknown as Dict));
    for (const table of data.loot.lootTables) this.lootTables.set(table.id, table as unknown as Dict);
    for (const future of data.progression.save.futureUnlocks) {
      this.futureDefs.set(`future:${future.id}`, future as unknown as Dict);
    }

    this.engine = new CombatEngine(this.rules, this.seed);
    this.engine.loadBuffDefs(data.buffs as unknown as Dict);
    this.engine.bounds = { x: 0, y: 0, w: this.width, h: 360 };
    this.engine.terrain = this.terrain;
    this.engine.onEvent = (ev) => this.onEngineEvent(ev);

    let index = 0;
    for (const p of options.players) {
      const saved = restored?.players[p.id];
      const x = restored ? restored.spawnX + index * 46 : this.heroSpawnX + index * 46;
      this.addHeroPlayer(p, x, this.groundY, saved);
      index += 1;
    }

    const encounterRng = new Rng((this.seed + 101) >>> 0);
    this.civilians = new CivilianManager(data.civilians as unknown as Dict, data.buffs as unknown as Dict, this.rules, encounterRng, this.engine);
    this.civilians.onEvent = (ev) => this.emit(ev);

    let civIdx = 0;
    for (const entry of encounter.civilians) {
      civIdx += 1;
      const place: Dict = { ...entry };
      if (!place.id) place.id = `civ_${civIdx}`;
      const rec = this.civilians.addCivilian(place, { x: Number(place.x ?? 500), y: this.groundY }, 1);
      void rec;
    }

    for (const w of encounter.waves) {
      this.waves.push({
        id: w.id,
        index: this.waves.length + 1,
        trigger: w.trigger,
        triggerX: w.triggerX,
        delaySeconds: w.delaySeconds,
        delayLeft: -1,
        spawned: false,
        cleared: false,
        spawns: w.spawns,
        enemyIds: [],
        def: w as unknown as Dict,
      });
    }

    for (const loot of encounter.loot ?? []) {
      const def = data.loot.containers.find((cd) => cd.id === loot.containerId);
      if (!def) continue;
      const c = Combatant.fromContainer(loot.id, def as unknown as Dict, this.rules, this.rng);
      this.engine.addCombatant(c, { x: loot.x, y: this.groundY }, -1);
      this.containers.set(loot.id, { id: loot.id, containerId: loot.containerId, def: def as unknown as Dict, c, x: loot.x, y: this.groundY, opened: false, holdProgress: 0, openedBy: "" });
      this.containerOrder.push(loot.id);
    }

    if (restored) this.applyCheckpoint(restored);
  }

  /**
   * Builds, places and registers one hero combatant. Phase 7: a stored profile
   * sets the potions carried into the mission; players without a profile (or
   * older clients) start with the full belt. A checkpoint restore uses the
   * potions saved at the section start; a soft retry adds one extra potion.
   */
  private addHeroPlayer(
    entry: { id: string; name: string; heroId: string; potions?: number; cpu?: boolean },
    x: number,
    y: number,
    saved?: { potions: number; pickupsCollected: number; futureUnlocks: Record<string, number> },
  ): MissionPlayer {
    const heroDef = this.heroDefs.get(entry.heroId);
    if (!heroDef) throw new Error(`Unknown hero "${entry.heroId}"`);
    const c = Combatant.fromHero(entry.id, heroDef, this.rules, this.rng);
    c.displayName = entry.name;
    const carried = typeof entry.potions === "number" && Number.isFinite(entry.potions) ? Math.trunc(entry.potions) : this.rules.maxPotions;
    const basePotions = saved ? saved.potions : carried;
    c.potions = Math.max(0, Math.min(this.rules.maxPotions, Math.trunc(basePotions) + this.softenBonusPotions));
    this.engine.addCombatant(c, { x, y }, 1);
    const player: MissionPlayer = {
      id: entry.id,
      name: entry.name,
      heroId: entry.heroId,
      spawnX: x,
      c,
      connected: true,
      input: { seq: 0, move: 0, aimX: x + 100, aimY: y - 30, jump: false, primary: false, ability: false, potion: false, interact: false, revive: false, crouch: false, block: false, dash: false },
      pending: null,
      lastRawInteract: false,
      ackSeq: 0,
      awaitStreamStart: true,
      reviveTarget: "",
      reviveProgress: 0,
      beingRevivedBy: "",
      interactProgress: 0,
      interactContainer: "",
      wasCasting: false,
      blockedReviveBy: "",
      lastX: x,
      anim: "idle",
      removeAt: null,
      pickupsCollected: saved?.pickupsCollected ?? 0,
      futureUnlocks: saved ? { ...saved.futureUnlocks } : {},
      cpu: entry.cpu === true,
    };
    this.players.set(entry.id, player);
    this.playerOrder.push(entry.id);
    return player;
  }

  /**
   * Mid-mission rejoin (2026-12-24): adds a hero to a running mission beside
   * the party at its current position (drop-in after the reconnect grace ended
   * or after a page reload outside the old session).
   */
  addPlayer(entry: { id: string; name: string; heroId: string; potions?: number; cpu?: boolean }): MissionPlayer | null {
    if (this.state !== "active") return null;
    const existing = this.players.get(entry.id);
    if (existing) return existing;
    if (!this.heroDefs.has(entry.heroId)) return null;
    const pos = this.partyJoinPosition();
    const player = this.addHeroPlayer(entry, pos.x, pos.y);
    this.emit({ type: "player_joined", playerId: player.id, name: player.name, heroId: player.heroId, x: Math.round(pos.x * 100) / 100, y: Math.round(pos.y * 100) / 100, position: { x: pos.x, y: pos.y } });
    return player;
  }

  // -------------------------------------------------------------------------
  // Input intake
  // -------------------------------------------------------------------------

  /** Stores a validated input for the next tick. Press edges are OR-merged. */
  queueInput(playerId: string, input: MissionInput): void {
    const p = this.players.get(playerId);
    if (!p || !p.connected) return;
    if (p.awaitStreamStart) {
      // Every mission (re)start begins a new client input stream near seq 1 (30 Hz input).
      // Packets carrying a high seq arrive here only from the previous stream (sent just before
      // the client processed mission.start); they must never move ackSeq, or the new stream
      // would be dropped as stale until its counter caught up with the old one.
      if (input.seq > STREAM_START_MAX_SEQ) return;
      p.awaitStreamStart = false;
      p.ackSeq = 0;
      p.pending = null;
      p.lastRawInteract = false;
    }
    if (input.seq <= p.ackSeq && p.pending === null) return;
    const interactPressed = input.interact && !p.lastRawInteract;
    p.lastRawInteract = input.interact;
    const pending = p.pending;
    if (pending) {
      pending.seq = Math.max(pending.seq, input.seq);
      pending.move = input.move;
      pending.aimX = input.aimX;
      pending.aimY = input.aimY;
      pending.revive = input.revive;
      pending.interact = input.interact;
      pending.jump = pending.jump || input.jump;
      pending.primary = pending.primary || input.primary;
      pending.ability = pending.ability || input.ability;
      pending.potion = pending.potion || input.potion;
      pending.crouch = input.crouch === true;
      pending.block = input.block === true;
      pending.dash = pending.dash || input.dash;
      pending.interactPressed = pending.interactPressed || interactPressed;
    } else {
      p.pending = {
        seq: input.seq,
        move: input.move,
        aimX: input.aimX,
        aimY: input.aimY,
        revive: input.revive,
        interact: input.interact,
        jump: input.jump,
        primary: input.primary,
        ability: input.ability,
        potion: input.potion,
        crouch: input.crouch === true,
        block: input.block === true,
        dash: input.dash,
        interactPressed,
      };
    }
  }

  // -------------------------------------------------------------------------
  // Events
  // -------------------------------------------------------------------------

  private emit(ev: Dict): void {
    this.eventSeq += 1;
    const wired = wireEvent(ev);
    wired.seq = this.eventSeq;
    this.pendingEvents.push(wired as SnapshotEvent);
  }

  private onEngineEvent(ev: EngineEvent): void {
    const target = ev.target;
    if (target instanceof Combatant) {
      if (target.isRope) this.civilians.onEngineEvent(ev);
      let attacked: AIState | null = null;
      for (const st of this.enemies) {
        notifyAIEvent(st, ev);
        if (st.c === target) attacked = st;
      }
      // Shared aggro: an attacked bandit calls the allies posted near it.
      if (attacked && String(ev.type ?? "") === "damage") {
        const radius = Number((attacked.ai as Dict).helpRadius ?? 0);
        callForHelpAI(this.enemies, attacked, String(ev.source_id ?? ""), radius);
      }
    }
    const type = String(ev.type ?? "");
    if (type === "damage" && target instanceof Combatant && target.team === "hero") {
      const p = this.players.get(target.id);
      if (p && p.reviveTarget !== "") this.interruptRevive(p, "damaged");
    }
    if (type === "downed" && target instanceof Combatant) {
      const p = this.players.get(target.id);
      if (p) {
        if (p.reviveTarget !== "") this.interruptRevive(p, "downed");
        p.interactProgress = 0;
        p.interactContainer = "";
        this.statsRecord.downs += 1;
        if (p.beingRevivedBy !== "") {
          const reviver = this.players.get(p.beingRevivedBy);
          if (reviver) this.interruptRevive(reviver, "target_revived");
          p.beingRevivedBy = "";
        }
      }
    }
    if (type === "death" && target instanceof Combatant) {
      if (target.isContainer) {
        const container = this.containers.get(target.id);
        if (container && !container.opened) this.openContainer(container, String(ev.source_id ?? ""), "attack");
      } else if (target.isAiEnemy) {
        this.statsRecord.banditsDefeated += 1;
      }
    }
    this.emit(ev);
  }

  private statsRecord = { banditsDefeated: 0, downs: 0, revives: 0, potionRevives: 0, lootCollected: 0, containersOpened: 0 };

  // -------------------------------------------------------------------------
  // Player state changes from the room
  // -------------------------------------------------------------------------

  setPlayerConnected(playerId: string, connected: boolean): void {
    const p = this.players.get(playerId);
    if (!p) return;
    const wasConnected = p.connected;
    p.connected = connected;
    p.c.inactive = !connected;
    p.removeAt = null;
    if (connected) {
      // A reconnecting client restarts its input stream at seq 1 (mission.start is sent again).
      p.awaitStreamStart = true;
      // Mid-mission rejoin: the party moved on while the player was away, so
      // the returning hero comes back at the party's position.
      if (!wasConnected && this.state === "active" && this.moveHeroToParty(p)) {
        this.emit({
          type: "player_rejoined",
          playerId,
          name: p.name,
          x: Math.round(p.c.position.x * 100) / 100,
          y: Math.round(p.c.position.y * 100) / 100,
          position: { x: p.c.position.x, y: p.c.position.y },
        });
      }
    }
    p.pending = null;
    p.input.jump = false;
    p.input.primary = false;
    p.input.ability = false;
    p.input.potion = false;
    p.input.interact = false;
    p.input.revive = false;
    p.input.crouch = false;
    p.input.block = false;
    p.input.dash = false;
    p.input.move = 0;
    if (!connected) {
      if (p.reviveTarget !== "") this.interruptRevive(p, "disconnected");
      if (p.beingRevivedBy !== "") {
        const reviver = this.players.get(p.beingRevivedBy);
        p.beingRevivedBy = "";
        if (reviver) this.interruptRevive(reviver, "target_lost");
      }
      p.interactProgress = 0;
      p.interactContainer = "";
      this.emit({ type: "player_disconnected", playerId, name: p.name });
    } else {
      this.emit({ type: "player_reconnected", playerId, name: p.name });
    }
  }

  /**
   * World point next to the party for a hero that rejoins a running mission:
   * beside the nearest connected teammate (on the same floor / surface), or
   * the hero spawn when no teammate is connected.
   */
  partyJoinPosition(excludeId = ""): { x: number; y: number } {
    const party = this.activePlayers().filter((p) => p.id !== excludeId);
    if (party.length === 0) return { x: this.heroSpawnX, y: this.groundY };
    const humans = party.filter((p) => !p.cpu);
    const pool = humans.length > 0 ? humans : party;
    const anchor = pool.find((p) => p.c.alive && !p.c.downed) ?? pool[0] as MissionPlayer;
    const ay = anchor.c.position.y;
    const minX = 12;
    const maxX = Math.max(minX, this.width - 12);
    for (const offset of JOIN_OFFSETS) {
      const x = Math.max(minX, Math.min(maxX, anchor.c.position.x + offset));
      if (party.some((p) => Math.abs(p.c.position.x - x) < 22 && Math.abs(p.c.position.y - ay) < 48)) continue;
      const fy = this.floorNear(x, ay);
      if (Math.abs(fy - ay) > 48) continue;
      return { x, y: fy };
    }
    const fallbackX = Math.max(minX, Math.min(maxX, anchor.c.position.x));
    return { x: fallbackX, y: this.floorNear(fallbackX, ay) };
  }

  /** Floor surface at x closest to y (terrain aware; the plain ground without terrain). */
  private floorNear(x: number, y: number): number {
    if (!this.terrain) return this.groundY;
    let best = this.groundY;
    let bestD = Math.abs(this.groundY - y);
    for (const f of this.terrain.surfacesAt(x)) {
      const d = Math.abs(f - y);
      if (d < bestD) {
        best = f;
        bestD = d;
      }
    }
    return best;
  }

  /**
   * Moves a returning hero to the party when the party is no longer beside
   * them. A hero who is still close to a teammate stays where they are.
   */
  private moveHeroToParty(p: MissionPlayer): boolean {
    const party = this.activePlayers().filter((q) => q.id !== p.id);
    if (party.length === 0) return false;
    const near = party.some((q) => Math.abs(q.c.position.x - p.c.position.x) <= REJOIN_SNAP_DISTANCE && Math.abs(q.c.position.y - p.c.position.y) <= 96);
    if (near) return false;
    const pos = this.partyJoinPosition(p.id);
    const c = p.c;
    c.position = { x: pos.x, y: pos.y };
    c.groundY = pos.y;
    c.onGround = true;
    c.jumpVelocity = 0;
    c.knockbackVelocity = { x: 0, y: 0 };
    c.dashTimeLeft = 0;
    c.dropIgnoreY = TERRAIN_NO_IGNORE;
    p.lastX = pos.x;
    p.interactProgress = 0;
    p.interactContainer = "";
    return true;
  }

  removePlayer(playerId: string): void {
    const p = this.players.get(playerId);
    if (!p) return;
    if (p.reviveTarget !== "") this.interruptRevive(p, "left");
    if (p.beingRevivedBy !== "") {
      const reviver = this.players.get(p.beingRevivedBy);
      p.beingRevivedBy = "";
      if (reviver) this.interruptRevive(reviver, "target_lost");
    }
    p.connected = false;
    p.c.inactive = true;
    this.engine.removeCombatant(p.c.id);
    this.players.delete(playerId);
    this.playerOrder = this.playerOrder.filter((id) => id !== playerId);
    this.emit({ type: "player_left", playerId, name: p.name });
  }

  activePlayers(): MissionPlayer[] {
    const out: MissionPlayer[] = [];
    for (const id of this.playerOrder) {
      const p = this.players.get(id);
      if (p && p.connected) out.push(p);
    }
    return out;
  }

  // -------------------------------------------------------------------------
  // Main step
  // -------------------------------------------------------------------------

  step(dt: number): void {
    if (this.state !== "active") return;
    this.tick += 1;
    this.time += dt;

    // 0. Boss arrival cutscene: the fight waits while the players watch.
    if (this.bossIntroHold) {
      this.tickBossIntroHold(dt);
      return;
    }

    // 1. Consume inputs: movement, casts, potions, interactions, revives.
    for (const id of [...this.playerOrder]) {
      const p = this.players.get(id);
      if (!p) continue;
      this.applyPlayerInput(p, dt);
    }
    // 2. Combat core: cooldowns, statuses, casts, areas, projectiles.
    this.engine.update(dt);
    // 3. Revive hold progress (after casts so completions count this tick).
    for (const id of [...this.playerOrder]) {
      const p = this.players.get(id);
      if (!p) continue;
      this.updateRevive(p, dt);
    }
    // 4. Encounter: waves, bandit AI, civilians, loot pickups.
    this.updateWaves(dt);
    for (const st of this.enemies) updateAI(st, this.engine, dt);
    this.civilians.update(dt);
    this.updatePickups(dt);
    // 5. Animation key per player (snapshot hint).
    for (const p of this.players.values()) {
      const c = p.c;
      const dx = Math.abs(c.position.x - p.lastX);
      p.lastX = c.position.x;
      let anim = "idle";
      if (c.downed) anim = "downed";
      else if (c.isFrozen() || c.isStunned()) anim = "idle";
      else if (c.isBlocking()) anim = "block";
      else if (c.dashTimeLeft > 0) anim = "dash";
      else if (this.engine.isCasting(c.id)) anim = "cast";
      else if (!c.onGround) anim = "jump";
      else if (p.reviveTarget !== "" || p.interactContainer !== "") anim = "idle";
      else if (dx > 0.6) anim = "run";
      p.anim = anim;
      p.wasCasting = anim === "cast";
    }
    // 6. Section checkpoints (safety net for a wipe) and mission outcome.
    this.updateSectionCheckpoint();
    this.checkOutcome();
  }

  private applyPlayerInput(p: MissionPlayer, dt: number): void {
    const c = p.c;
    const queued = p.pending;
    p.pending = null;
    let jump = false;
    let primary = false;
    let ability = false;
    let potion = false;
    let dash = false;
    let interactPressed = false;
    if (queued) {
      p.input.seq = queued.seq;
      p.input.move = queued.move;
      p.input.aimX = queued.aimX;
      p.input.aimY = queued.aimY;
      p.input.revive = queued.revive;
      p.input.interact = queued.interact;
      p.input.crouch = queued.crouch;
      p.input.block = queued.block;
      p.ackSeq = queued.seq;
      jump = queued.jump;
      primary = queued.primary;
      ability = queued.ability;
      potion = queued.potion;
      dash = queued.dash;
      interactPressed = queued.interactPressed;
    }
    if (!p.connected) return;

    // Releasing Revive interrupts at input time so the same tick can use a potion or move.
    if (!p.input.revive && p.reviveTarget !== "") this.interruptRevive(p, "released");

    if (c.downed) {
      p.interactProgress = 0;
      p.interactContainer = "";
      p.input.block = false;
      p.input.dash = false;
      return;
    }

    // Revive hold: while Revive is held (in progress or about to start next to a downed
    // teammate) the reviver stands still and cannot attack or use items.
    const wantsRevive = p.input.revive && (p.reviveTarget !== "" || this.findDownedTeammate(p) !== null);
    const aim = this.buildAim(p);

    if (wantsRevive) {
      this.engine.setBlock(c, false);
      this.engine.applyMovement(c, dt, 0, false, false, false);
      this.engine.clampToBounds(c);
      return;
    }

    // Block (right mouse button, held): raises the stamina guard. While blocking
    // the hero cannot move, jump, attack, use an ability or dash.
    this.engine.setBlock(c, p.input.block);

    // Movement (blocked while downed, frozen, stunned, blocking with blocksAttack
    // or during a dash). Crouch stops walking and lets Jump drop through a deck.
    const moveAxis = p.input.crouch ? 0 : p.input.move;
    this.engine.applyMovement(c, dt, moveAxis, jump, false, p.input.crouch);
    this.engine.clampToBounds(c);

    // Dash (Shift): a short stamina burst toward the cursor.
    if (dash) this.engine.tryDash(c, aim);

    // Casts are always sent to the engine, which validates casting state, cooldown and mana.
    if (primary) this.engine.tryCast(c, "primary", aim);
    if (ability) this.engine.tryCast(c, "ability1", aim);
    if (potion) this.usePotion(p);

    // Interact: press edge claims a waiting civilian; holding opens interact containers.
    let claimReason = "";
    if (interactPressed) {
      const claim = this.civilians.tryClaim(c, p.id);
      if (!claim.ok) {
        claimReason = String(claim.reason ?? "none");
        if (claimReason !== "none") {
          this.emit({ type: "interact_failed", playerId: p.id, reason: claimReason, civilianId: String(claim.civilianId ?? "") });
        }
      }
    }
    const holdContainer = p.input.interact && !c.isFrozen() && !c.isStunned() && !c.isBlocking() ? this.nearestInteractContainer(c) : null;
    if (holdContainer) {
      if (p.interactContainer !== holdContainer.id) {
        p.interactContainer = holdContainer.id;
        p.interactProgress = 0;
      }
      p.interactProgress += dt;
      holdContainer.holdProgress = p.interactProgress;
      if (p.interactProgress >= Number(holdContainer.def.interactHoldSeconds ?? 0.6)) {
        p.interactProgress = 0;
        p.interactContainer = "";
        holdContainer.holdProgress = 0;
        this.openContainer(holdContainer, p.id, "interact");
      }
    } else {
      if (p.interactContainer !== "") {
        const prev = this.containers.get(p.interactContainer);
        if (prev) prev.holdProgress = 0;
      }
      p.interactProgress = 0;
      p.interactContainer = "";
      if (interactPressed && claimReason === "none") {
        this.emit({ type: "interact_failed", playerId: p.id, reason: "none" });
      }
    }
  }

  buildAim(p: MissionPlayer): Dict {
    const c = p.c;
    const center = c.center();
    const toX = p.input.aimX - center.x;
    const toY = p.input.aimY - center.y;
    const len2 = toX * toX + toY * toY;
    let dir: { x: number; y: number } = { x: c.facing, y: 0 };
    if (len2 > 4) {
      const l = Math.sqrt(len2);
      dir = { x: toX / l, y: toY / l };
    }
    return { dir, point: { x: p.input.aimX, y: p.input.aimY } };
  }

  private nearestInteractContainer(c: Combatant): ContainerState | null {
    let best: ContainerState | null = null;
    let bestD = this.rules.interactRange;
    for (const id of this.containerOrder) {
      const container = this.containers.get(id);
      if (!container || container.opened) continue;
      if (String(container.def.openMethod ?? "attack") !== "interact") continue;
      if (!container.c.alive) continue;
      const d = Math.abs(container.x - c.position.x);
      if (d <= bestD) {
        bestD = d;
        best = container;
      }
    }
    return best;
  }

  // -------------------------------------------------------------------------
  // Potions and revives
  // -------------------------------------------------------------------------

  private usePotion(p: MissionPlayer): void {
    const c = p.c;
    if (c.downed || !c.isTargetable()) return;
    if (p.reviveTarget !== "") return;
    if (p.beingRevivedBy !== "") return;
    if (c.potions <= 0) {
      this.emit({ type: "potion_failed", playerId: p.id, reason: "no_potions" });
      return;
    }
    // 1) Health potion on a downed teammate in revive range: instant revive.
    let target: MissionPlayer | null = null;
    let bestD = this.rules.reviveRange + 0.001;
    for (const id of this.playerOrder) {
      const mate = this.players.get(id);
      if (!mate || mate === p || !mate.connected || !mate.c.downed) continue;
      const d = Math.abs(mate.c.position.x - c.position.x);
      if (d <= bestD) {
        bestD = d;
        target = mate;
      }
    }
    if (target) {
      const mate = target;
      c.potions -= 1;
      if (mate.beingRevivedBy !== "") {
        const reviver = this.players.get(mate.beingRevivedBy);
        mate.beingRevivedBy = "";
        if (reviver) this.interruptRevive(reviver, "target_revived");
      }
      const info = mate.c.revive(this.rules.potionReviveHpPercent, p.id);
      this.statsRecord.potionRevives += 1;
      this.emit({
        type: "potion_revive",
        playerId: p.id,
        targetId: mate.id,
        targetName: mate.name,
        hp_after: Number(info.hp_after ?? mate.c.stats.hp),
        hp_percent: Number(info.hp_percent ?? this.rules.potionReviveHpPercent),
        potions: c.potions,
        position: mate.c.center(),
      });
      return;
    }
    // 2) Otherwise heal self.
    if (c.stats.hp >= c.stats.maxHp() - 0.01) {
      this.emit({ type: "potion_failed", playerId: p.id, reason: "full_hp" });
      return;
    }
    c.potions -= 1;
    const info = c.healPercent(this.rules.potionHealPercent, p.id, "potion");
    this.emit({
      type: "potion_used",
      playerId: p.id,
      amount: Number(info.amount ?? 0),
      hp_after: c.stats.hp,
      potions: c.potions,
      position: c.center(),
    });
  }

  private findDownedTeammate(p: MissionPlayer): MissionPlayer | null {
    const c = p.c;
    let best: MissionPlayer | null = null;
    let bestD = this.rules.reviveRange + 0.001;
    for (const id of this.playerOrder) {
      const mate = this.players.get(id);
      if (!mate || mate === p || !mate.connected || !mate.c.downed) continue;
      const d = Math.abs(mate.c.position.x - c.position.x);
      if (d <= bestD) {
        bestD = d;
        best = mate;
      }
    }
    return best;
  }

  private updateRevive(p: MissionPlayer, dt: number): void {
    const c = p.c;
    if (!p.connected) return;
    if (p.reviveTarget !== "") {
      const target = this.players.get(p.reviveTarget);
      const invalid = c.downed || !p.input.revive || !target || !target.connected || !target.c.downed || Math.abs(target.c.position.x - c.position.x) > this.rules.reviveRange + 0.001 || c.isFrozen() || c.isStunned();
      if (invalid) {
        let reason = "released";
        if (c.downed) reason = "downed";
        else if (!p.input.revive) reason = "released";
        else if (!target || !target.connected || !target.c.downed) reason = "target_lost";
        else if (Math.abs(target.c.position.x - c.position.x) > this.rules.reviveRange + 0.001) reason = "out_of_range";
        else reason = "disabled";
        this.interruptRevive(p, reason);
        return;
      }
      p.reviveProgress += dt;
      if (p.reviveProgress >= this.rules.reviveHoldSeconds - 0.000001) {
        const progress = Math.min(1, p.reviveProgress / this.rules.reviveHoldSeconds);
        void progress;
        p.reviveTarget = "";
        p.reviveProgress = 0;
        target.beingRevivedBy = "";
        const info = target.c.revive(this.rules.reviveHpPercent, p.id);
        this.statsRecord.revives += 1;
        this.emit({
          type: "revive_completed",
          playerId: p.id,
          playerName: p.name,
          targetId: target.id,
          targetName: target.name,
          hp_after: Number(info.hp_after ?? target.c.stats.hp),
          hp_percent: Number(info.hp_percent ?? this.rules.reviveHpPercent),
          position: target.c.center(),
        });
      }
      return;
    }
    // Not reviving yet: start when the key is held next to a downed teammate.
    if (!p.input.revive) {
      p.blockedReviveBy = "";
      return;
    }
    if (c.downed || !c.isTargetable() || c.isFrozen() || c.isStunned() || this.engine.isCasting(c.id)) return;
    const target = this.findDownedTeammate(p);
    if (!target) {
      p.blockedReviveBy = "";
      return;
    }
    // One reviver per downed player: a second helper cannot start a revive.
    for (const other of this.players.values()) {
      if (other !== p && other.connected && other.reviveTarget === target.id) {
        if (p.blockedReviveBy !== other.id) {
          p.blockedReviveBy = other.id;
          this.emit({ type: "revive_blocked", playerId: p.id, targetId: target.id, byPlayerId: other.id });
        }
        return;
      }
    }
    p.blockedReviveBy = "";
    p.reviveTarget = target.id;
    p.reviveProgress = 0;
    target.beingRevivedBy = p.id;
    p.interactProgress = 0;
    p.interactContainer = "";
    this.emit({ type: "revive_started", playerId: p.id, playerName: p.name, targetId: target.id, targetName: target.name, position: target.c.center(), holdSeconds: this.rules.reviveHoldSeconds });
  }

  interruptRevive(p: MissionPlayer, reason: string): void {
    if (p.reviveTarget === "") return;
    const targetId = p.reviveTarget;
    const target = this.players.get(targetId);
    if (target && target.beingRevivedBy === p.id) target.beingRevivedBy = "";
    const progress = this.rules.reviveHoldSeconds > 0 ? Math.min(1, p.reviveProgress / this.rules.reviveHoldSeconds) : 0;
    p.reviveTarget = "";
    p.reviveProgress = 0;
    this.emit({ type: "revive_interrupted", playerId: p.id, playerName: p.name, targetId, reason, progress });
  }

  // -------------------------------------------------------------------------
  // Waves and bandits
  // -------------------------------------------------------------------------

  private partyHpScale(): number {
    const party = Math.max(1, this.playerOrder.length);
    for (const entry of this.data.balance.partySizeScaling) {
      if (entry.partySize === party) return entry.enemyHp;
    }
    return 1;
  }

  /** Phase 10: boss HP scales on its own column (balance.partySizeScaling.bossHp). */
  private partyBossHpScale(): number {
    const party = Math.max(1, this.playerOrder.length);
    for (const entry of this.data.balance.partySizeScaling) {
      if (entry.partySize === party) return entry.bossHp ?? entry.enemyHp;
    }
    return 1;
  }

  /** Encounter-level HP tuning for regular enemies (full Mission 1 uses 2.0; the slice uses 1.0). */
  private encounterEnemyHpScale(): number {
    const raw = Number((this.encounter as unknown as { enemyHpScale?: number }).enemyHpScale ?? 1);
    return Number.isFinite(raw) && raw > 0 ? raw : 1;
  }

  private waveTriggerReady(w: WaveState): boolean {
    const heroes = this.activePlayers().filter((p) => p.c.isTargetable());
    if (heroes.length === 0) return false;
    if (!heroes.some((p) => p.c.position.x >= w.triggerX)) return false;
    if (w.trigger === "previous_wave_cleared") {
      const prev = w.index - 2;
      if (prev < 0 || prev >= this.waves.length) return true;
      const pw = this.waves[prev];
      return Boolean(pw && pw.spawned && pw.cleared);
    }
    return true;
  }

  private waveAlive(w: WaveState): number {
    let n = 0;
    for (const st of this.enemies) if (st.wave === w.id && st.state !== STATE_DEAD && st.c.alive) n += 1;
    return n;
  }

  /** Seconds the boss arrival cutscene may hold the fight (encounter boss.cutscene.holdSeconds; 0 = no hold). */
  bossCutsceneHoldSeconds(): number {
    const boss = (this.encounter as unknown as { boss?: { cutscene?: { holdSeconds?: unknown } } }).boss;
    const raw = Number(boss?.cutscene?.holdSeconds ?? 0);
    return Number.isFinite(raw) && raw > 0 ? raw : 0;
  }

  /**
   * A player finished or skipped the boss arrival cutscene. The hold ends as
   * soon as every connected player has confirmed. Returns true when a hold
   * was active (the player is recorded; repeats are harmless).
   */
  ackBossCutscene(playerId: string): boolean {
    const hold = this.bossIntroHold;
    if (!hold) return false;
    hold.acked.add(playerId);
    const connected = this.activePlayers();
    if (connected.length > 0 && connected.every((p) => hold.acked.has(p.id))) this.endBossIntroHold("confirmed");
    return true;
  }

  private beginBossIntroHold(waveId: string, enemyId: string): void {
    const total = this.bossCutsceneHoldSeconds();
    if (total <= 0 || this.bossIntroHold) return;
    this.bossIntroHold = { enemyId, waveId, remaining: total, total, acked: new Set<string>() };
    this.emit({ type: "boss_intro_started", waveId, enemyId, seconds: total, at: this.waveClock });
  }

  private tickBossIntroHold(dt: number): void {
    const hold = this.bossIntroHold;
    if (!hold) return;
    hold.remaining = Math.max(0, hold.remaining - dt);
    const connected = this.activePlayers();
    const allAcked = connected.length > 0 && connected.every((p) => hold.acked.has(p.id));
    if (allAcked) {
      this.endBossIntroHold("confirmed");
    } else if (hold.remaining <= 0) {
      this.endBossIntroHold("timeout");
    }
  }

  private endBossIntroHold(reason: "confirmed" | "timeout"): void {
    const hold = this.bossIntroHold;
    if (!hold) return;
    this.bossIntroHold = null;
    this.emit({ type: "boss_intro_finished", waveId: hold.waveId, enemyId: hold.enemyId, reason, at: this.waveClock });
  }

  private spawnWave(w: WaveState): void {
    w.spawned = true;
    const hpScale = this.partyHpScale() * this.encounterEnemyHpScale();
    const bossScale = this.partyBossHpScale();
    let count = 0;
    let bossInst = "";
    for (const entry of w.spawns) {
      const enemyId = String(entry.enemyId ?? "");
      const def = this.enemyDefs.get(enemyId);
      if (!def) continue;
      count += 1;
      const inst = `${w.id}_${enemyId}_${count}`;
      const x = Number(entry.x ?? 0);
      // A spawn may give its own height (for example a guard on a raised deck);
      // most spawns stand on the ground.
      const y = Number(entry.y ?? this.groundY);
      // Phase 10: regular enemies scale with the party HP column and the
      // encounter tuning; the boss uses its own bossHp column. Damage never scales.
      const isBoss = String(def.tier ?? "") === "boss";
      // A soft retry (two wipes at the same checkpoint) gives every enemy 20% less HP.
      const scale = (isBoss ? bossScale : hpScale) * this.softenEnemyScale;
      const st = makeAIState(inst, def, entry, this.rules, scale, w.id);
      st.c.rng = this.rng;
      this.engine.addCombatant(st.c, { x, y }, -1);
      st.c.groundY = y;
      this.enemies.push(st);
      w.enemyIds.push(inst);
      if (isBoss) bossInst = inst;
      this.emit({ type: "enemy_spawned", waveId: w.id, id: inst, enemyId, name: st.c.displayName, x, maxHp: st.c.stats.maxHp(), position: { x, y } });
    }
    if (count > 0) this.emit({ type: "wave_spawned", waveId: w.id, count, at: this.waveClock });
    // A boss with an arrival cutscene freezes the fight until the players are ready.
    if (bossInst !== "") this.beginBossIntroHold(w.id, bossInst);
  }

  private updateWaves(dt: number): void {
    this.waveClock += dt;
    for (const w of this.waves) {
      if (w.spawned) {
        if (!w.cleared && this.waveAlive(w) === 0) {
          w.cleared = true;
          this.emit({ type: "wave_cleared", waveId: w.id, at: this.waveClock });
        }
        continue;
      }
      if (w.delayLeft >= 0) {
        w.delayLeft -= dt;
        if (w.delayLeft <= WAVE_GRACE) {
          w.delayLeft = -1;
          this.spawnWave(w);
        }
        continue;
      }
      if (this.waveTriggerReady(w)) {
        w.delayLeft = Math.max(0, w.delaySeconds);
        this.emit({ type: "wave_armed", waveId: w.id, at: this.waveClock });
      }
    }
  }

  // -------------------------------------------------------------------------
  // Loot containers and world pickups
  // -------------------------------------------------------------------------

  private openContainer(container: ContainerState, openedBy: string, method: string): void {
    if (container.opened) return;
    container.opened = true;
    container.holdProgress = 0;
    container.openedBy = openedBy;
    if (container.c.alive) {
      container.c.alive = false;
      container.c.stats.hp = 0;
    }
    for (const p of this.players.values()) {
      if (p.interactContainer === container.id) {
        p.interactContainer = "";
        p.interactProgress = 0;
      }
    }
    this.statsRecord.containersOpened += 1;
    this.emit({ type: "container_opened", containerId: container.id, containerType: container.containerId, name: container.def.name, openedBy, method, x: container.x, y: container.y, position: { x: container.x, y: container.y } });
    const table = this.lootTables.get(String(container.def.lootTableId ?? ""));
    if (!table) return;
    const rolls = Math.max(1, Math.trunc(Number(table.rolls ?? 1)));
    const pickupCfg: Dict = (this.data.loot as unknown as Dict).worldPickup ?? {};
    const spawned: PickupState[] = [];
    for (let i = 0; i < rolls; i += 1) {
      const reward = this.rollLootEntry(table);
      if (reward.kind === "none") continue;
      const pickupId = `pickup_${this.nextId}`;
      this.nextId += 1;
      const offset = (i - (rolls - 1) / 2) * 24 + (this.rng.randf() - 0.5) * 10;
      const x = Math.max(16, Math.min(this.width - 16, container.x + offset));
      const pickup: PickupState = {
        id: pickupId,
        kind: reward.kind,
        buffId: String(reward.buffId ?? ""),
        futureId: String(reward.futureId ?? ""),
        name: String(reward.name ?? "Item"),
        color: String(reward.color ?? "#e2b85b"),
        x,
        y: this.groundY,
        ttl: Number(pickupCfg.dropLifetimeSeconds ?? 30),
        claimLock: Number(pickupCfg.claimLockSeconds ?? 0.25),
      };
      this.pickups.push(pickup);
      spawned.push(pickup);
      this.emit({ type: "pickup_spawned", pickupId, kind: pickup.kind, buffId: pickup.buffId, futureId: pickup.futureId, name: pickup.name, color: pickup.color, x: pickup.x, y: pickup.y, ttl: pickup.ttl, position: { x: pickup.x, y: pickup.y } });
    }
    void spawned;
  }

  private rollLootEntry(table: Dict): Dict {
    const entries: Dict[] = [];
    for (const entry of table.entries ?? []) if (entry && typeof entry === "object") entries.push(entry);
    if (entries.length === 0) return { kind: "none", buffId: "", name: "Nothing", color: "#9aa9c2" };
    let total = 0;
    for (const entry of entries) total += Math.max(0, Number(entry.weight ?? 0));
    if (total <= 0) return { kind: "none", buffId: "", name: "Nothing", color: "#9aa9c2" };
    const roll = this.rng.randf() * total;
    let acc = 0;
    let chosen = String(entries[entries.length - 1]?.reward ?? "nothing");
    for (const entry of entries) {
      acc += Math.max(0, Number(entry.weight ?? 0));
      if (roll < acc) {
        chosen = String(entry.reward ?? "nothing");
        break;
      }
    }
    if (chosen === "potion") return { kind: "potion", buffId: "", futureId: "", name: "Health Potion", color: "#e05a5a" };
    if (chosen === "mana") {
      return { kind: "mana", buffId: "", futureId: "", name: "Mana Draught", color: "#5b8def" };
    }
    if (chosen.startsWith("future:")) {
      const def = this.futureDefs.get(chosen);
      const futureId = chosen.slice(7);
      return { kind: "future", buffId: "", futureId, name: String(def?.name ?? futureId), color: String(def?.color ?? "#c9a227") };
    }
    if (chosen.startsWith("buff:")) {
      const def = this.buffDefs.get(chosen);
      const buffId = chosen.slice(5);
      return { kind: "buff", buffId, futureId: "", name: String(def?.name ?? buffId), color: String(def?.color ?? "#e2b85b") };
    }
    return { kind: "none", buffId: "", futureId: "", name: "Nothing", color: "#9aa9c2" };
  }

  private updatePickups(dt: number): void {
    const cfg: Dict = (this.data.loot as unknown as Dict).worldPickup ?? {};
    const potionRadius = Number(cfg.potionPickupRadius ?? 34);
    const buffRadius = Number(cfg.buffPickupRadius ?? 34);
    const manaRadius = Number(cfg.manaPickupRadius ?? 34);
    const defaultRadius = Number(cfg.defaultPickupRadius ?? 34);
    const manaRestore = Number(cfg.manaRestoreAmount ?? 40);
    for (let i = this.pickups.length - 1; i >= 0; i -= 1) {
      const pickup = this.pickups[i];
      if (!pickup) continue;
      pickup.ttl -= dt;
      pickup.claimLock = Math.max(0, pickup.claimLock - dt);
      if (pickup.ttl <= 0) {
        this.pickups.splice(i, 1);
        this.emit({ type: "pickup_expired", pickupId: pickup.id, kind: pickup.kind, name: pickup.name, position: { x: pickup.x, y: pickup.y } });
        continue;
      }
      if (pickup.claimLock > 0) continue;
      const radius = pickup.kind === "potion" ? potionRadius : pickup.kind === "buff" ? buffRadius : pickup.kind === "mana" ? manaRadius : defaultRadius;
      let taker: MissionPlayer | null = null;
      let bestD = Infinity;
      for (const id of this.playerOrder) {
        const p = this.players.get(id);
        if (!p || !p.connected || !p.c.isTargetable() || p.c.downed) continue;
        if (pickup.kind === "potion" && p.c.potions >= this.rules.maxPotions) continue;
        // A mana draught stays in the world while the taker's mana is full.
        if (pickup.kind === "mana" && p.c.stats.mana >= p.c.stats.maxMana() - 0.5) continue;
        const d = Math.abs(p.c.position.x - pickup.x);
        if (d <= radius && d < bestD) {
          bestD = d;
          taker = p;
        }
      }
      if (!taker) continue;
      if (pickup.kind === "potion") {
        taker.c.potions = Math.min(this.rules.maxPotions, taker.c.potions + 1);
        this.pickups.splice(i, 1);
        this.statsRecord.lootCollected += 1;
        taker.pickupsCollected += 1;
        this.emit({ type: "pickup_collected", pickupId: pickup.id, kind: "potion", name: pickup.name, color: pickup.color, playerId: taker.id, playerName: taker.name, potions: taker.c.potions, position: { x: pickup.x, y: pickup.y } });
      } else if (pickup.kind === "buff") {
        const def = this.buffDefs.get("buff:" + pickup.buffId);
        this.pickups.splice(i, 1);
        this.statsRecord.lootCollected += 1;
        taker.pickupsCollected += 1;
        let action = "ignored";
        if (def) action = taker.c.applyBuff(def, "loot:" + pickup.id);
        this.emit({ type: "pickup_collected", pickupId: pickup.id, kind: "buff", buffId: pickup.buffId, name: pickup.name, color: pickup.color, playerId: taker.id, playerName: taker.name, action, position: { x: pickup.x, y: pickup.y } });
      } else if (pickup.kind === "mana") {
        const before = taker.c.stats.mana;
        taker.c.stats.mana = Math.min(taker.c.stats.maxMana(), taker.c.stats.mana + manaRestore);
        const restored = taker.c.stats.mana - before;
        this.pickups.splice(i, 1);
        this.statsRecord.lootCollected += 1;
        taker.pickupsCollected += 1;
        this.emit({ type: "pickup_collected", pickupId: pickup.id, kind: "mana", name: pickup.name, color: pickup.color, playerId: taker.id, playerName: taker.name, mana: Math.round(taker.c.stats.mana * 10) / 10, restored: Math.round(restored * 10) / 10, position: { x: pickup.x, y: pickup.y } });
      } else if (pickup.kind === "future") {
        this.pickups.splice(i, 1);
        this.statsRecord.lootCollected += 1;
        taker.pickupsCollected += 1;
        if (pickup.futureId) taker.futureUnlocks[pickup.futureId] = (taker.futureUnlocks[pickup.futureId] ?? 0) + 1;
        this.emit({ type: "pickup_collected", pickupId: pickup.id, kind: "future", futureId: pickup.futureId, name: pickup.name, color: pickup.color, playerId: taker.id, playerName: taker.name, futureUnlocks: { ...taker.futureUnlocks }, position: { x: pickup.x, y: pickup.y } });
      }
    }
  }

  // -------------------------------------------------------------------------
  // Outcome
  // -------------------------------------------------------------------------

  // ---------------------------------------------------------------------------
  // Co-op safety nets: section checkpoints and soft retries
  // ---------------------------------------------------------------------------

  /**
   * Saves a checkpoint the first time the party reaches a new section. The
   * record keeps progress from before the section: waves that start before it
   * are done, rescued civilians stay rescued and opened containers stay open.
   */
  private updateSectionCheckpoint(): void {
    if (this.sections.length === 0) return;
    const connected = this.activePlayers();
    if (connected.length === 0) return;
    let maxX = -Infinity;
    for (const p of connected) if (p.c.position.x > maxX) maxX = p.c.position.x;
    let furthest = 0;
    for (let i = 0; i < this.sections.length; i += 1) {
      const s = this.sections[i];
      if (s && maxX >= s.x0) furthest = i;
    }
    if (furthest <= this.currentSectionIndex) return;
    const sec = this.sections[furthest];
    if (!sec) return;
    this.currentSectionIndex = furthest;
    const players: Record<string, CheckpointPlayerState> = {};
    for (const p of this.players.values()) {
      players[p.id] = { potions: p.c.potions, pickupsCollected: p.pickupsCollected, futureUnlocks: { ...p.futureUnlocks } };
    }
    const openedContainers: string[] = [];
    for (const id of this.containerOrder) {
      const ct = this.containers.get(id);
      if (ct && ct.opened) openedContainers.push(id);
    }
    this.checkpoint = {
      sectionIndex: furthest,
      sectionId: sec.id,
      sectionName: sec.name,
      spawnX: furthest === 0 ? this.heroSpawnX : sec.x0 + CHECKPOINT_SPAWN_OFFSET,
      // Waves of earlier sections are done; waves of the current section replay
      // from its start (waves without a sectionId fall back to their trigger x).
      clearedWaveIds: this.waves
        .filter((w) => {
          const idx = this.sectionOrder.get(String((w.def as Dict).sectionId ?? ""));
          return idx !== undefined ? idx < furthest : w.triggerX < sec.x0;
        })
        .map((w) => w.id),
      rescuedCivilians: this.civilians.civilians.filter((c) => c.state === STATE_RESCUED).map((c) => c.id),
      openedContainers,
      players,
      stats: { ...this.statsRecord },
      elapsed: Math.round((this.baseElapsed + this.time) * 10) / 10,
      wipes: 0,
      // A soft retry stays soft for the whole attempt, even after a new section.
      soften: this.softenBonusPotions > 0 ? 1 : 0,
    };
    this.emit({ type: "checkpoint_reached", sectionIndex: furthest, sectionId: sec.id, sectionName: sec.name, x: this.checkpoint.spawnX, at: Math.round(this.time * 100) / 100 });
  }

  /** Applies a checkpoint record to a freshly built simulation. */
  private applyCheckpoint(cp: MissionCheckpoint): void {
    const cleared = new Set(cp.clearedWaveIds);
    for (const w of this.waves) {
      if (!cleared.has(w.id)) continue;
      w.spawned = true;
      w.cleared = true;
      w.delayLeft = -1;
    }
    for (const id of cp.rescuedCivilians) this.civilians.restoreRescued(id);
    const opened = new Set(cp.openedContainers);
    for (const id of this.containerOrder) {
      if (!opened.has(id)) continue;
      const ct = this.containers.get(id);
      if (!ct) continue;
      ct.opened = true;
      ct.holdProgress = 0;
      ct.c.alive = false;
      ct.c.stats.hp = 0;
    }
    this.statsRecord = { ...cp.stats };
    this.baseElapsed = Math.max(0, cp.elapsed);
  }

  /**
   * Checkpoint record for the next attempt after a wipe: the current section
   * checkpoint, run totals through this wipe and one more wipe counted. Two
   * wipes at the same checkpoint turn on the soft retry (-20% enemy HP, +1 potion).
   */
  checkpointForRetry(): MissionCheckpoint | null {
    const cp = this.checkpoint;
    if (!cp) return null;
    const wipes = cp.wipes + 1;
    const next = cloneCheckpoint(cp);
    next.wipes = wipes;
    next.soften = wipes >= SOFTEN_AFTER_WIPES ? 1 : 0;
    next.stats = { ...this.statsRecord };
    next.elapsed = Math.round((this.baseElapsed + this.time) * 10) / 10;
    return next;
  }

  /** Wire summary of the checkpoint of the current attempt (null before the first step). */
  checkpointInfo(): CheckpointInfoV2 | null {
    return this.checkpoint ? checkpointInfoFrom(this.checkpoint) : null;
  }

  private checkOutcome(): void {
    if (this.state !== "active") return;
    const connected = this.activePlayers();
    const allWavesCleared = this.waves.length > 0 && this.waves.every((w) => w.spawned && w.cleared);
    const allCivilians = this.civilians.allRescued();
    if (allWavesCleared && allCivilians) {
      this.state = "success";
      this.failReason = "all_waves_cleared_and_civilians_rescued";
      this.emit({ type: "mission_success", reason: this.failReason });
      this.emit({ type: "mission_completed", reason: this.failReason });
      return;
    }
    if (connected.length > 0 && connected.every((p) => p.c.downed)) {
      this.state = "failed";
      this.failReason = "all_players_downed";
      this.emit({ type: "mission_failed", reason: this.failReason });
      return;
    }
  }

  finishStats(): MissionResultV2["stats"] {
    return {
      durationSeconds: Math.round((this.baseElapsed + this.time) * 10) / 10,
      banditsDefeated: this.statsRecord.banditsDefeated,
      civiliansRescued: this.civilians.rescuedCount(),
      downs: this.statsRecord.downs,
      revives: this.statsRecord.revives,
      potionRevives: this.statsRecord.potionRevives,
      lootCollected: this.statsRecord.lootCollected,
      containersOpened: this.statsRecord.containersOpened,
    };
  }

  /**
   * Phase 7: per-player profile snapshot for persistence. Potions are the
   * authoritative belt count; futureUnlocks and pickupsCollected are what this
   * player picked up during the mission so far.
   */
  profileSnapshot(playerId: string): { potions: number; futureUnlocks: Record<string, number>; pickupsCollected: number } | null {
    const p = this.players.get(playerId);
    if (!p) return null;
    return {
      potions: Math.max(0, Math.min(this.rules.maxPotions, p.c.potions)),
      futureUnlocks: { ...p.futureUnlocks },
      pickupsCollected: p.pickupsCollected,
    };
  }

  // -------------------------------------------------------------------------
  // Snapshots
  // -------------------------------------------------------------------------

  /** Returns and clears the events accumulated since the previous snapshot. */
  drainEvents(): SnapshotEvent[] {
    const events = this.pendingEvents;
    this.pendingEvents = [];
    return events;
  }

  /** Returns the snapshot payload for one recipient with the shared event list. */
  snapshotFor(playerId: string, snapshotSeq: number, events: SnapshotEvent[]): SnapshotV2 {
    const you = this.players.get(playerId);
    const playersSnap: SnapshotPlayer[] = [];
    for (const id of this.playerOrder) {
      const p = this.players.get(id);
      if (!p) continue;
      const c = p.c;
      const cooldowns: Record<string, number> = {};
      for (const [ab, cd] of c.cooldowns) if (cd > 0) cooldowns[ab] = Math.round(cd * 100) / 100;
      playersSnap.push({
        id: p.id,
        heroId: p.heroId,
        name: p.name,
        x: Math.round(c.position.x * 100) / 100,
        y: Math.round(c.position.y * 100) / 100,
        facing: c.facing,
        hp: Math.round(c.stats.hp * 100) / 100,
        maxHp: Math.round(c.stats.maxHp() * 100) / 100,
        mana: Math.round(c.stats.mana * 100) / 100,
        maxMana: Math.round(c.stats.maxMana() * 100) / 100,
        alive: c.alive,
        downed: c.downed,
        onGround: c.onGround,
        connected: p.connected,
        shield: Math.round(c.status.shieldPool * 100) / 100,
        potions: c.potions,
        moveSpeed: Math.round(c.stats.moveSpeed() * 100) / 100,
        anim: p.anim,
        frozen: c.isFrozen(),
        stunned: c.isStunned(),
        slowPercent: Math.round(c.status.strongestSlowPercent() * 100) / 100,
        buffs: c.status.toDebug().map((b) => ({ id: b.id, name: b.name, remaining: Math.round(b.remaining * 100) / 100, color: b.color })),
        cooldowns,
        stamina: Math.round(c.stats.stamina * 100) / 100,
        maxStamina: Math.round(c.stats.maxStamina() * 100) / 100,
        blocking: c.isBlocking(),
        dashing: c.dashTimeLeft > 0,
      });
    }
    const enemiesSnap: SnapshotEnemy[] = [];
    for (const st of this.enemies) {
      const c = st.c;
      enemiesSnap.push({
        id: st.id,
        enemyId: st.enemyId,
        name: c.displayName,
        tier: st.tier,
        wave: st.wave,
        x: Math.round(c.position.x * 100) / 100,
        y: Math.round(c.position.y * 100) / 100,
        facing: c.facing,
        hp: Math.round(c.stats.hp * 100) / 100,
        maxHp: Math.round(c.stats.maxHp() * 100) / 100,
        alive: c.alive,
        state: st.state,
        anim: currentAnim(st),
        telegraph: Math.round(telegraphProgress(st) * 100) / 100,
        pendingAttack: pendingAttack(st),
        pendingKind: String(st.attack.kind ?? ""),
        attackRadius: Number(st.attack.radius ?? st.attack.triggerRange ?? 0),
        lastAttack: st.lastAttackId,
        frozen: c.isFrozen(),
        stunned: c.isStunned(),
        buffs: c.status.toDebug().map((b) => ({ id: b.id, name: b.name, remaining: Math.round(b.remaining * 100) / 100, color: b.color })),
      });
    }
    const projectilesSnap: SnapshotProjectile[] = this.engine.projectiles.map((pr) => ({
      id: pr.id,
      ownerId: pr.ownerId,
      team: pr.team,
      abilityId: String(pr.ability.id ?? ""),
      x: Math.round(pr.position.x * 10) / 10,
      y: Math.round(pr.position.y * 10) / 10,
      dirX: Math.round(pr.direction.x * 1000) / 1000,
      dirY: Math.round(pr.direction.y * 1000) / 1000,
      speed: pr.speed,
      radius: pr.radius,
      vfx: pr.vfx,
      color: pr.color,
    }));
    const areasSnap: SnapshotArea[] = this.engine.areas.map((a) => ({
      id: a.id,
      ownerId: a.ownerId,
      abilityId: String(a.ability.id ?? ""),
      x: Math.round(a.position.x * 10) / 10,
      y: Math.round(a.position.y * 10) / 10,
      radius: a.radius,
      remaining: Math.round(a.remaining * 100) / 100,
      duration: a.duration,
      ticksDone: a.ticksDone,
      ticksTotal: a.ticksTotal,
      vfx: a.vfx,
      color: a.color,
    }));
    const civiliansSnap: SnapshotCivilian[] = this.civilians.civilians.map((rec) => ({
      id: rec.id,
      name: rec.name,
      role: rec.role,
      typeId: rec.typeId,
      x: rec.x,
      y: rec.y,
      state: rec.state,
      phase: rec.phase,
      ropeHp: Math.round(rec.rope.stats.hp * 100) / 100,
      ropeMax: rec.ropeMax,
      indicator: rec.indicator,
      anim: rec.anim,
      claims: rec.claims,
      claimedBy: rec.claimedBy,
      resumeAnim: false,
      reward: rec.reward && Object.keys(rec.reward).length > 0 ? { kind: String(rec.reward.kind ?? ""), name: String(rec.reward.name ?? ""), color: String(rec.reward.color ?? ""), buffId: rec.reward.buffId ? String(rec.reward.buffId) : undefined } : null,
    }));
    const containersSnap: SnapshotContainer[] = [];
    for (const id of this.containerOrder) {
      const ct = this.containers.get(id);
      if (!ct) continue;
      const col: Dict = ct.def.collision ?? {};
      containersSnap.push({
        id: ct.id,
        containerId: ct.containerId,
        name: String(ct.def.name ?? "Container"),
        x: ct.x,
        y: ct.y,
        width: Number(col.width ?? 32),
        height: Number(col.height ?? 32),
        alive: ct.c.alive,
        openMethod: String(ct.def.openMethod ?? "attack"),
        interactHoldSeconds: Number(ct.def.interactHoldSeconds ?? 0),
        holdProgress: Math.round(ct.holdProgress * 100) / 100,
      });
    }
    const pickupsSnap: SnapshotPickup[] = this.pickups.map((pk) => ({
      id: pk.id,
      kind: pk.kind,
      buffId: pk.buffId,
      name: pk.name,
      color: pk.color,
      x: pk.x,
      y: pk.y,
      ttl: Math.round(pk.ttl * 10) / 10,
    }));
    const wavesSnap = this.waves.map((w) => ({ id: w.id, spawned: w.spawned, cleared: w.cleared, alive: w.spawned ? this.waveAlive(w) : 0 }));
    const banditsAlive = this.enemies.reduce((n, st) => n + (st.state !== STATE_DEAD && st.c.alive ? 1 : 0), 0);
    const wavesCleared = this.waves.filter((w) => w.cleared).length;
    return {
      type: "snapshot",
      tick: this.tick,
      time: Math.round(this.time * 100) / 100,
      snapshotSeq,
      you: {
        playerId,
        ackSeq: you ? you.ackSeq : 0,
        reviveProgress: you ? Math.round(you.reviveProgress * 1000) / 1000 : 0,
        reviveTarget: you ? you.reviveTarget : "",
        beingRevivedBy: you ? you.beingRevivedBy : "",
        interactProgress: you ? Math.round(you.interactProgress * 1000) / 1000 : 0,
        reviveHoldSeconds: this.rules.reviveHoldSeconds,
      },
      mission: {
        state: this.state,
        banditsAlive,
        wavesTotal: this.waves.length,
        wavesCleared,
        rescued: this.civilians.rescuedCount(),
        totalCivilians: this.civilians.civilians.length,
        bossIntro: this.bossIntroHold
          ? { active: true, secondsLeft: Math.round(this.bossIntroHold.remaining * 100) / 100, enemyId: this.bossIntroHold.enemyId }
          : { active: false, secondsLeft: 0, enemyId: "" },
        checkpoint: this.checkpointInfo(),
      },
      players: playersSnap,
      enemies: enemiesSnap,
      projectiles: projectilesSnap,
      areas: areasSnap,
      civilians: civiliansSnap,
      containers: containersSnap,
      pickups: pickupsSnap,
      waves: wavesSnap,
      events,
    };
  }

  /** Static mission.start payload info shared by the gateway. */
  rulesSummary(): {
    maxPotions: number;
    potionHealPercent: number;
    potionReviveHpPercent: number;
    reviveHoldSeconds: number;
    reviveRange: number;
    reviveHpPercent: number;
    interactRange: number;
    interpolationDelayMs: number;
    tickRate: number;
    snapshotRate: number;
  } {
    return {
      maxPotions: this.rules.maxPotions,
      potionHealPercent: this.rules.potionHealPercent,
      potionReviveHpPercent: this.rules.potionReviveHpPercent,
      reviveHoldSeconds: this.rules.reviveHoldSeconds,
      reviveRange: this.rules.reviveRange,
      reviveHpPercent: this.rules.reviveHpPercent,
      interactRange: this.rules.interactRange,
      interpolationDelayMs: this.rules.interpolationDelayMs,
      tickRate: this.tickRate,
      snapshotRate: this.snapshotRate,
    };
  }
}

export { VFX_COLORS, STATE_TIED, STATE_RESCUED, PHASE_WAITING, PHASE_FREED, PHASE_CAPTURED, PHASE_REWARDED };
