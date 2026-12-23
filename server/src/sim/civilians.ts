/**
 * Realmbreakers - captured civilian rescue system (TypeScript port of
 * client/src/combat/civilian_manager.gd). Pure logic on top of CombatEngine.
 * Only the rope hurtbox is a combatant; the civilian never takes damage.
 */

import { CombatEngine, Combatant, CombatRules, Rng, buffDefFromData, clamp, type Dict, type EngineEvent } from "./combat.js";

export const STATE_TIED = "tied";
export const STATE_FREED = "freed";
export const STATE_RESCUED = "rescued";

export const PHASE_CAPTURED = "captured";
export const PHASE_ROPE_DAMAGED = "rope_damaged";
export const PHASE_FREED = "freed";
export const PHASE_WAITING = "waiting";
export const PHASE_REWARDED = "rewarded";

const DEFAULT_WAITING_ANIM = "freed_idle";
const DEFAULT_REST_ANIM = "rescued_idle";

export interface CivilianRecord {
  id: string;
  name: string;
  role: string;
  typeId: string;
  type: Dict;
  x: number;
  y: number;
  facing: number;
  state: string;
  phase: string;
  ropeId: string;
  rope: Combatant;
  ropeMax: number;
  rewardTableId: string;
  rewardTable: Dict;
  allowMultiple: boolean;
  invulnerable: boolean;
  claimedBy: string;
  reward: Dict;
  anim: string;
  animTime: number;
  hitTime: number;
  indicator: boolean;
  waitingForStand: boolean;
  claims: number;
}

function typeAnim(ctype: Dict, block: string, key: string, fallback: string): string {
  const b: Dict = ctype?.[block] ?? {};
  const name = String(b[key] ?? "");
  return name !== "" ? name : fallback;
}

export class CivilianManager {
  rules: CombatRules;
  engine: CombatEngine | null = null;
  rng: Rng;
  types = new Map<string, Dict>();
  rewardTables = new Map<string, Dict>();
  buffDefs = new Map<string, Dict>();
  civilians: CivilianRecord[] = [];
  byId = new Map<string, CivilianRecord>();
  byRope = new Map<string, CivilianRecord>();
  rewardLog: Dict[] = [];
  animLengths = new Map<string, number>();
  ropeHitReaction = 0.25;
  freedStandSeconds = 0.9;
  rewardedThanksSeconds = 1.0;
  onEvent: (ev: EngineEvent) => void = () => {};

  constructor(civData: Dict, buffsData: Dict, rules: CombatRules, rng: Rng, engine: CombatEngine | null = null) {
    this.rules = rules;
    this.rng = rng;
    for (const entry of civData?.types ?? []) if (entry && typeof entry === "object") this.types.set(String(entry.id ?? ""), entry);
    for (const entry of civData?.rewardTables ?? []) if (entry && typeof entry === "object") this.rewardTables.set(String(entry.id ?? ""), entry);
    for (const entry of buffsData?.buffs ?? []) if (entry && typeof entry === "object") this.buffDefs.set("buff:" + String(entry.id ?? ""), buffDefFromData(entry));
    if (engine) this.engine = engine;
  }

  animLength(name: string, fallback: number): number {
    return Math.max(0.05, this.animLengths.get(name) ?? fallback);
  }

  addCivilian(placement: Dict, pos: { x: number; y: number }, face = 1): CivilianRecord {
    let typeId = String(placement.civilianTypeId ?? "");
    let ctype: Dict = this.types.get(typeId) ?? {};
    if (Object.keys(ctype).length === 0 && this.types.size > 0) {
      typeId = String(this.types.keys().next().value);
      ctype = this.types.get(typeId) as Dict;
    }
    const id = String(placement.id ?? `civilian_${this.civilians.length + 1}`);
    const tableId = String(placement.rewardTableId ?? ctype.rewardTableId ?? "");
    const ropeId = "rope_" + id;
    const rope = Combatant.fromRope(ropeId, ctype, this.rules);
    const box: Dict = ctype.ropeHurtbox ?? {};
    rope.bodySize = { x: Number(box.width ?? 30), y: Number(box.height ?? 52) };
    if (this.engine) this.engine.addCombatant(rope, pos, face);
    else {
      rope.position = { x: pos.x, y: pos.y };
      rope.groundY = pos.y;
      rope.facing = face;
    }
    const rec: CivilianRecord = {
      id,
      name: String(placement.name ?? ctype.name ?? "Captive"),
      role: String(placement.role ?? "villager"),
      typeId,
      type: ctype,
      x: pos.x,
      y: pos.y,
      facing: face >= 0 ? 1 : -1,
      state: STATE_TIED,
      phase: PHASE_CAPTURED,
      ropeId,
      rope,
      ropeMax: Math.max(1, Number(ctype.ropeHitPoints ?? 24)),
      rewardTableId: tableId,
      rewardTable: this.rewardTables.get(tableId) ?? {},
      allowMultiple: Boolean(ctype.allowMultipleClaims),
      invulnerable: ctype.civilianInvulnerable !== false,
      claimedBy: "",
      reward: {},
      anim: "",
      animTime: 0,
      hitTime: 0,
      indicator: false,
      waitingForStand: false,
      claims: 0,
    };
    this.setAnim(rec, typeAnim(ctype, "ropeState", "idleAnimation", "tied_idle"));
    this.civilians.push(rec);
    this.byId.set(id, rec);
    this.byRope.set(ropeId, rec);
    return rec;
  }

  /** Engine events: rope damage / rope death. Called by the mission sim for every engine event. */
  onEngineEvent(ev: EngineEvent): void {
    const target = ev.target;
    if (!(target instanceof Combatant) || !target.isRope) return;
    const rec = this.byRope.get(target.id);
    if (!rec) return;
    const type = String(ev.type ?? "");
    if (type === "damage") {
      if (rec.state !== STATE_TIED) return;
      rec.hitTime = this.ropeHitReaction;
      this.syncRopePhase(rec);
      this.setAnim(rec, typeAnim(rec.type, "ropeState", "hitAnimation", "rope_hit"));
      this.emit({
        type: "rope_hit",
        civilianId: rec.id,
        ropeId: target.id,
        ropeHp: target.stats.hp,
        ropeMax: rec.ropeMax,
        amount: Number(ev.amount ?? 0),
        sourceId: String(ev.source_id ?? ""),
        position: target.center(),
      });
    } else if (type === "death") {
      this.breakRope(rec, String(ev.source_id ?? ""), false);
    }
  }

  private syncRopePhase(rec: CivilianRecord): void {
    if (rec.state !== STATE_TIED) return;
    if (rec.rope.stats.hp < rec.ropeMax - 0.001) rec.phase = PHASE_ROPE_DAMAGED;
  }

  private breakRope(rec: CivilianRecord, sourceId: string, remote: boolean): void {
    if (rec.state !== STATE_TIED) return;
    const rope = rec.rope;
    if (rope.alive) {
      rope.stats.hp = 0;
      rope.alive = false;
    }
    rec.state = STATE_FREED;
    rec.phase = PHASE_FREED;
    rec.indicator = false;
    rec.hitTime = 0;
    rec.waitingForStand = false;
    rec.animTime = 0;
    this.setAnim(rec, typeAnim(rec.type, "ropeState", "breakAnimation", "rope_break"));
    this.emit({ type: "rope_broken", civilianId: rec.id, ropeId: rope.id, ropeHp: 0, ropeMax: rec.ropeMax, sourceId, remote, position: this.center(rec) });
    this.emit({ type: "civilian_freed", civilianId: rec.id, state: STATE_FREED, phase: PHASE_FREED, remote, position: this.center(rec) });
    this.emitState(rec, remote);
  }

  private center(rec: CivilianRecord): { x: number; y: number } {
    return { x: rec.x, y: rec.y - 26 };
  }

  tryClaim(player: Combatant | null, playerId = ""): Dict {
    if (!player) return { ok: false, reason: "no_player", civilianId: "" };
    const pid = playerId !== "" ? playerId : player.id;
    const reach = this.rules ? this.rules.interactRange : 80;
    let best: CivilianRecord | null = null;
    let bestD = Infinity;
    for (const rec of this.civilians) {
      if (rec.phase !== PHASE_WAITING) continue;
      const d = Math.abs(rec.x - player.position.x);
      if (d <= reach && d < bestD) {
        bestD = d;
        best = rec;
      }
    }
    if (best) return this.claim(best, player, pid);
    best = null;
    bestD = Infinity;
    for (const rec of this.civilians) {
      const d = Math.abs(rec.x - player.position.x);
      if (d <= reach && d < bestD) {
        bestD = d;
        best = rec;
      }
    }
    if (best) {
      if (best.phase === PHASE_REWARDED) return { ok: false, reason: "already_claimed", civilianId: best.id };
      return { ok: false, reason: "not_ready", civilianId: best.id };
    }
    best = null;
    bestD = Infinity;
    for (const rec of this.civilians) {
      if (rec.phase !== PHASE_WAITING && rec.phase !== PHASE_FREED) continue;
      const d = Math.abs(rec.x - player.position.x);
      if (d < bestD) {
        bestD = d;
        best = rec;
      }
    }
    if (best) return { ok: false, reason: "too_far", civilianId: best.id, distance: bestD };
    return { ok: false, reason: "none", civilianId: "" };
  }

  private claim(rec: CivilianRecord, player: Combatant, pid: string): Dict {
    if (rec.phase === PHASE_REWARDED) return { ok: false, reason: "already_claimed", civilianId: rec.id };
    if (rec.phase !== PHASE_WAITING) return { ok: false, reason: "not_ready", civilianId: rec.id };
    const reward = this.rollReward(rec.rewardTable, player);
    rec.claimedBy = pid;
    rec.reward = reward;
    rec.claims += 1;
    rec.state = STATE_RESCUED;
    rec.phase = PHASE_REWARDED;
    rec.indicator = false;
    rec.animTime = 0;
    this.setAnim(rec, typeAnim(rec.type, "rewardState", "animation", "thank_you"));
    let applied: Dict = {};
    if (String(reward.kind ?? "") === "potion") {
      player.potions = Math.min(this.rules ? this.rules.maxPotions : 3, player.potions + 1);
      applied = { kind: "potion", potions: player.potions };
    } else if (String(reward.kind ?? "") === "buff") {
      const def = this.buffDefs.get(String(reward.id ?? ""));
      if (def) {
        const action = player.applyBuff(def, "civilian:" + rec.id);
        applied = { kind: "buff", buffId: String(reward.buffId ?? ""), action, name: String(def.name ?? "") };
      }
    }
    const entry = { civilianId: rec.id, playerId: pid, reward, applied };
    this.rewardLog.push(entry);
    this.emit({ type: "reward_granted", civilianId: rec.id, playerId: pid, reward, applied, position: { x: rec.x, y: rec.y - 34 } });
    this.emit({ type: "civilian_rescued", civilianId: rec.id, playerId: pid, state: STATE_RESCUED, phase: PHASE_REWARDED, reward, remote: false, position: this.center(rec) });
    this.emitState(rec, false);
    return { ok: true, reason: "", civilianId: rec.id, reward, playerId: pid, applied };
  }

  rollReward(table: Dict, player: Combatant | null): Dict {
    const entries: Dict[] = [];
    for (const entry of table?.entries ?? []) if (entry && typeof entry === "object") entries.push(entry);
    if (entries.length === 0) return { kind: "none", id: "nothing", name: "Nothing", color: "#9aa9c2" };
    const atCapacity = Boolean(player && this.rules && player.potions >= this.rules.maxPotions);
    let picks: Dict[] = entries;
    let rerolled = false;
    if (atCapacity && String(table.potionAtCapacity ?? "") === "reroll_among_buffs") {
      const buffEntries = entries.filter((e) => String(e.reward ?? "").startsWith("buff:"));
      if (buffEntries.length > 0) {
        picks = buffEntries;
        rerolled = true;
      }
    }
    let total = 0;
    for (const entry of picks) total += Math.max(0, Number(entry.weight ?? 0));
    if (total <= 0) return { kind: "none", id: "nothing", name: "Nothing", color: "#9aa9c2" };
    const roll = this.rng.randf() * total;
    let acc = 0;
    let chosen = String(picks[picks.length - 1]?.reward ?? "");
    for (const entry of picks) {
      acc += Math.max(0, Number(entry.weight ?? 0));
      if (roll < acc) {
        chosen = String(entry.reward ?? "");
        break;
      }
    }
    const reward = this.describeReward(chosen);
    reward.rerolled = rerolled;
    return reward;
  }

  describeReward(raw: string): Dict {
    if (raw === "potion") return { kind: "potion", id: "potion", name: "Health Potion", color: "#e05a5a", durationSeconds: 0 };
    if (raw.startsWith("buff:")) {
      const buffId = raw.slice(5);
      const def = this.buffDefs.get(raw) ?? {};
      return {
        kind: "buff",
        id: raw,
        buffId,
        name: String(def.name ?? buffId),
        color: String(def.color ?? "#e2b85b"),
        durationSeconds: Number(def.durationSeconds ?? 0),
      };
    }
    return { kind: "none", id: raw, name: "Nothing", color: "#9aa9c2" };
  }

  update(delta: number): void {
    for (const rec of this.civilians) {
      rec.animTime += delta;
      if (rec.hitTime > 0) rec.hitTime = Math.max(0, rec.hitTime - delta);
      const ctype = rec.type;
      if (rec.state === STATE_TIED) {
        if (rec.hitTime > 0) this.setAnim(rec, typeAnim(ctype, "ropeState", "hitAnimation", "rope_hit"), false);
        else this.setAnim(rec, typeAnim(ctype, "ropeState", "idleAnimation", "tied_idle"), false);
      } else if (rec.phase === PHASE_FREED) {
        const breakAnim = typeAnim(ctype, "ropeState", "breakAnimation", "rope_break");
        const standAnim = typeAnim(ctype, "freedState", "animation", "rescue_stand");
        const breakLen = this.animLength(breakAnim, 0.5);
        const standLen = this.animLength(standAnim, this.freedStandSeconds);
        if (rec.animTime >= breakLen + standLen) {
          rec.phase = PHASE_WAITING;
          rec.indicator = Boolean(ctype.freedState?.interactionIndicator ?? true);
          this.setAnim(rec, typeAnim(ctype, "freedState", "waitingAnimation", DEFAULT_WAITING_ANIM));
          this.emit({
            type: "civilian_waiting",
            civilianId: rec.id,
            state: STATE_FREED,
            phase: PHASE_WAITING,
            indicator: rec.indicator,
            position: this.center(rec),
          });
          this.emitState(rec, false);
        } else if (rec.animTime >= breakLen) {
          this.setAnim(rec, standAnim, false);
        }
      } else if (rec.phase === PHASE_WAITING) {
        this.setAnim(rec, typeAnim(ctype, "freedState", "waitingAnimation", DEFAULT_WAITING_ANIM), false);
        rec.indicator = Boolean(ctype.freedState?.interactionIndicator ?? true);
      } else if (rec.phase === PHASE_REWARDED) {
        const thanks = typeAnim(ctype, "rewardState", "animation", "thank_you");
        const thanksLen = this.animLength(thanks, this.rewardedThanksSeconds);
        if (rec.animTime >= thanksLen) this.setAnim(rec, typeAnim(ctype, "rewardState", "restAnimation", DEFAULT_REST_ANIM), false);
      }
    }
  }

  private setAnim(rec: CivilianRecord, anim: string, resetTime = true): void {
    if (rec.anim !== anim) {
      rec.anim = anim;
      if (resetTime) rec.animTime = 0;
    }
  }

  private emit(ev: EngineEvent): void {
    this.onEvent(ev);
  }

  private emitState(rec: CivilianRecord, remote: boolean): void {
    this.emit({
      type: "civilian_state",
      civilianId: rec.id,
      state: rec.state,
      phase: rec.phase,
      ropeHp: rec.rope.stats.hp,
      ropeMax: rec.ropeMax,
      claimedBy: rec.claimedBy,
      reward: rec.reward,
      remote,
    });
  }

  getCivilian(id: string): CivilianRecord | null {
    return this.byId.get(id) ?? null;
  }

  /**
   * Co-op checkpoint restore: marks a civilian as already rescued without
   * rolling a reward or emitting events. The rope is removed from the fight.
   */
  restoreRescued(id: string, claimedBy = ""): boolean {
    const rec = this.byId.get(id);
    if (!rec) return false;
    rec.claimedBy = claimedBy;
    rec.state = STATE_RESCUED;
    rec.phase = PHASE_REWARDED;
    rec.indicator = false;
    rec.hitTime = 0;
    rec.waitingForStand = false;
    rec.animTime = 0;
    rec.rope.stats.hp = 0;
    rec.rope.alive = false;
    this.setAnim(rec, typeAnim(rec.type, "rewardState", "restAnimation", DEFAULT_REST_ANIM));
    return true;
  }

  rescuedCount(): number {
    return this.civilians.filter((c) => c.state === STATE_RESCUED).length;
  }

  allRescued(): boolean {
    return this.civilians.length > 0 && this.rescuedCount() === this.civilians.length;
  }
}
