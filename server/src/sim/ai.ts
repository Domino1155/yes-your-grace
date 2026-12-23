/**
 * Realmbreakers - enemy AI (TypeScript port of client/src/combat/enemy_ai.gd).
 * One profile-driven state machine for every bandit archetype; all numbers
 * come from enemies.json (ai, attacks, behaviors).
 */

import { CombatEngine, Combatant, CombatRules, clamp, vLen2, vSub, type Dict, type Vec2 } from "./combat.js";
import { TERRAIN_NO_IGNORE } from "./terrain.js";

export const STATE_IDLE = "idle";
export const STATE_PATROL = "patrol";
export const STATE_ALERT = "alert";
export const STATE_PURSUE = "pursue";
export const STATE_WINDUP = "windup";
export const STATE_RECOVER = "recover";
export const STATE_RETURN = "return";
export const STATE_HURT = "hurt";
export const STATE_DEAD = "dead";

export const ALERT_SECONDS = 0.35;
export const PATROL_SPEED_FACTOR = 0.45;
export const RETURN_SPEED_FACTOR = 0.85;
export const FLINCH_SECONDS = 0.24;

export interface AIState {
  id: string;
  wave: string;
  enemyId: string;
  tier: string;
  def: Dict;
  c: Combatant;
  ai: Dict;
  profile: string;
  attacks: Dict[];
  behaviors: Dict[];
  state: string;
  stateTime: number;
  stateTotal: number;
  homeX: number;
  patrolFrom: number;
  patrolTo: number;
  patrolDir: number;
  alerted: boolean;
  provoked: boolean;
  targetId: string;
  slotIndex: number;
  attack: Dict;
  anim: string;
  casts: number;
  hits: number;
  flinches: number;
  lastAttackId: string;
  lastReason: string;
  lastOk?: boolean;
}

function sign(v: number): number {
  return v > 0 ? 1 : v < 0 ? -1 : 0;
}

export function makeAIState(instanceId: string, enemyDef: Dict, spawn: Dict, rules: CombatRules, hpScale = 1.0, waveId = ""): AIState {
  const c = Combatant.fromEnemy(instanceId, enemyDef, rules, hpScale);
  const ai: Dict = enemyDef.ai ?? {};
  const attacks: Dict[] = [];
  for (const entry of enemyDef.attacks ?? []) {
    if (entry && typeof entry === "object" && Math.trunc(Number(entry.minPhase ?? 1)) <= 1) attacks.push(entry);
  }
  const behaviors: Dict[] = [];
  for (const entry of enemyDef.behaviors ?? []) {
    if (entry && typeof entry === "object") behaviors.push(entry);
  }
  const x = Number(spawn.x ?? 0);
  let fromX = Number(spawn.patrolFromX ?? x - 60);
  let toX = Number(spawn.patrolToX ?? x + 60);
  if (toX < fromX) {
    const tmp = fromX;
    fromX = toX;
    toX = tmp;
  }
  return {
    id: instanceId,
    wave: waveId,
    enemyId: c.actorKind,
    tier: String(enemyDef.tier ?? "regular"),
    def: enemyDef,
    c,
    ai,
    profile: String(ai.profile ?? "melee_chaser"),
    attacks,
    behaviors,
    state: STATE_PATROL,
    stateTime: 0,
    stateTotal: 0,
    homeX: x,
    patrolFrom: fromX,
    patrolTo: toX,
    patrolDir: -1,
    alerted: false,
    provoked: false,
    targetId: "",
    slotIndex: -1,
    attack: {},
    anim: "idle",
    casts: 0,
    hits: 0,
    flinches: 0,
    lastAttackId: "",
    lastReason: "",
  };
}

export function abilityAt(st: AIState, slot: number): Dict {
  if (slot >= 0 && slot < st.attacks.length) return st.attacks[slot] as Dict;
  const b = slot - st.attacks.length;
  if (b >= 0 && b < st.behaviors.length) return st.behaviors[b] as Dict;
  return {};
}

function attackAt(st: AIState, index: number): Dict {
  return index >= 0 && index < st.attacks.length ? (st.attacks[index] as Dict) : {};
}

function firstIndexOfKind(st: AIState, kind: string): number {
  for (let i = 0; i < st.attacks.length; i += 1) if (String(st.attacks[i]?.kind ?? "") === kind) return i;
  for (let i = 0; i < st.behaviors.length; i += 1) if (String(st.behaviors[i]?.kind ?? "") === kind) return st.attacks.length + i;
  return -1;
}

function canUse(st: AIState, c: Combatant, slot: number): boolean {
  const ability = abilityAt(st, slot);
  if (!ability || Object.keys(ability).length === 0) return false;
  if (!c.canAct()) return false;
  return c.cooldownOf(String(ability.id ?? "")) <= 0;
}

export function nearestHero(st: AIState, engine: CombatEngine): Combatant | null {
  const c = st.c;
  let best: Combatant | null = null;
  let bestD = Infinity;
  for (const h of engine.combatants) {
    if (h === c || h.team === c.team || !h.isTargetable()) continue;
    const d = Math.abs(h.position.x - c.position.x);
    if (d < bestD) {
      bestD = d;
      best = h;
    }
  }
  return best;
}

export function countNearbyAllies(st: AIState, engine: CombatEngine, radius: number): number {
  const c = st.c;
  let n = 0;
  for (const a of engine.combatants) {
    if (a === c || a.team !== c.team || !a.isTargetable() || !a.isAiEnemy) continue;
    if (Math.abs(a.position.x - c.position.x) <= radius) n += 1;
  }
  return n;
}

function beginAlert(st: AIState, target: Combatant): void {
  st.alerted = true;
  st.targetId = target.id;
  st.state = STATE_ALERT;
  st.stateTime = 0;
  st.stateTotal = ALERT_SECONDS;
  st.anim = "alert";
  st.c.facing = target.position.x >= st.c.position.x ? 1 : -1;
}

function move(st: AIState, engine: CombatEngine, axis: number, delta: number, speedFactor: number, anim: string): void {
  const c = st.c;
  if (Math.abs(axis) < 0.001 || c.stats.moveSpeed() <= 0) {
    st.anim = "idle";
    return;
  }
  const dir = axis > 0 ? 1 : -1;
  const wantX = c.position.x + dir * c.stats.moveSpeed() * speedFactor * delta;
  // A solid obstacle in the way: hop over it instead of standing against it.
  if (engine.terrain && c.onGround) {
    const allowed = engine.terrain.blockX(c.position.x, wantX, c.position.y, c.bodySize.x * 0.5, true);
    if (Math.abs(allowed - wantX) > 0.001) {
      c.jumpVelocity = -engine.jumpSpeed;
      c.onGround = false;
      c.dropIgnoreY = TERRAIN_NO_IGNORE;
    }
  }
  engine.moveActorX(c, wantX);
  c.facing = dir > 0 ? 1 : -1;
  if (!st.alerted && st.state === STATE_PATROL) {
    c.position.x = clamp(c.position.x, st.patrolFrom, st.patrolTo);
  }
  st.anim = anim;
}

function hold(st: AIState, c: Combatant, dirX: number): void {
  if (Math.abs(dirX) > 0.001) c.facing = dirX > 0 ? 1 : -1;
  st.anim = "idle";
}

function patrol(st: AIState, engine: CombatEngine, delta: number): void {
  const c = st.c;
  const fromX = st.patrolFrom;
  const toX = st.patrolTo;
  st.state = STATE_PATROL;
  if (toX - fromX < 4) {
    st.anim = "idle";
    return;
  }
  let dir = st.patrolDir;
  if (dir === 0) dir = -1;
  if (c.position.x <= fromX + 1 && dir < 0) dir = 1;
  else if (c.position.x >= toX - 1 && dir > 0) dir = -1;
  st.patrolDir = dir;
  move(st, engine, dir, delta, PATROL_SPEED_FACTOR, "walk");
}

function startWindup(st: AIState, slot: number, target: Combatant | null): void {
  const c = st.c;
  const ability = abilityAt(st, slot);
  st.slotIndex = slot;
  st.attack = ability;
  st.state = STATE_WINDUP;
  st.stateTime = 0;
  st.stateTotal = Math.max(0, Number(ability.telegraphSeconds ?? 0.3));
  st.anim = String(ability.animation ?? "attack");
  st.lastAttackId = String(ability.id ?? "");
  if (target) c.facing = target.position.x >= c.position.x ? 1 : -1;
}

function faceWindup(st: AIState, target: Combatant | null): void {
  if (target && st.stateTime < st.stateTotal * 0.6) st.c.facing = target.position.x >= st.c.position.x ? 1 : -1;
}

function execute(st: AIState, engine: CombatEngine, target: Combatant | null): void {
  const c = st.c;
  const ability = st.attack;
  const slot = st.slotIndex;
  const aim: Dict = {};
  const kind = String(ability.kind ?? "");
  if (kind === "melee_arc" || kind === "projectile" || kind === "direct_damage") {
    let dir: Vec2 = { x: c.facing, y: 0 };
    if (target) {
      // Shots are aimed from the weapon (bow, hand) to the target centre.
      const from: Vec2 = kind === "projectile" ? c.projectileOrigin(ability) : c.center();
      const toTarget = vSub(target.center(), from);
      if (vLen2(toTarget) > 0.01) {
        const l = Math.hypot(toTarget.x, toTarget.y);
        dir = { x: toTarget.x / l, y: toTarget.y / l };
      }
    }
    aim.dir = dir;
  }
  const result = engine.tryCast(c, `attack${slot}`, aim);
  const ok = Boolean(result.ok);
  st.lastOk = ok;
  st.lastReason = String(result.reason ?? "");
  if (ok) {
    st.casts += 1;
    st.state = STATE_RECOVER;
    st.stateTime = 0;
    st.stateTotal = Math.max(0.05, Number(ability.activeSeconds ?? 0) + Number(ability.recoverySeconds ?? 0.3));
  }
}

function think(st: AIState, engine: CombatEngine, target: Combatant, dist: number, delta: number): void {
  const c = st.c;
  const dx = target.position.x - c.position.x;
  const dirX = Math.abs(dx) > 0.001 ? sign(dx) : c.facing;
  const ai = st.ai;
  switch (st.profile) {
    case "ranged_kiter": {
      const preferred = Number(ai.preferredRange ?? 300);
      const retreatRange = Number(ai.retreatRange ?? 170);
      const retreatPct = Number(ai.retreatSpeedPercent ?? 15);
      const shotRange = Number(attackAt(st, 0).range ?? 500);
      if (canUse(st, c, 0) && dist <= shotRange) {
        startWindup(st, 0, target);
        return;
      }
      if (dist < retreatRange) move(st, engine, -dirX, delta, 1 + retreatPct / 100, "retreat");
      else if (dist > preferred + 60) move(st, engine, dirX, delta, 1, "walk");
      else if (dist < preferred - 40) move(st, engine, -dirX, delta, 0.85, "retreat");
      else hold(st, c, dirX);
      return;
    }
    case "heavy_melee": {
      const slam = firstIndexOfKind(st, "aoe_self");
      if (slam >= 0 && canUse(st, c, slam)) {
        const trigger = Number(abilityAt(st, slam).triggerRange ?? 140);
        if (dist <= trigger) {
          startWindup(st, slam, target);
          return;
        }
      }
      if (canUse(st, c, 0) && dist <= Number(attackAt(st, 0).range ?? 80) * 0.92) {
        startWindup(st, 0, target);
        return;
      }
      const preferred = Number(ai.preferredRange ?? 70);
      if (dist > preferred * 0.8) move(st, engine, dirX, delta, 1, "walk");
      else hold(st, c, dirX);
      return;
    }
    case "commander": {
      const rally = firstIndexOfKind(st, "ally_buff");
      if (rally >= 0 && canUse(st, c, rally)) {
        const beacon = abilityAt(st, rally);
        const radius = Number(beacon.radius ?? 280);
        if (countNearbyAllies(st, engine, radius) >= Math.trunc(Number(beacon.minNearbyAllies ?? 1))) {
          startWindup(st, rally, target);
          return;
        }
      }
      const knife = firstIndexOfKind(st, "projectile");
      if (knife >= 0 && canUse(st, c, knife)) {
        const rmin = Number(ai.rangedMinRange ?? 180);
        const rmax = Math.min(Number(ai.rangedMaxRange ?? 380), Number(attackAt(st, knife).range ?? 360));
        if (dist >= rmin && dist <= rmax) {
          startWindup(st, knife, target);
          return;
        }
      }
      if (canUse(st, c, 0) && dist <= Number(attackAt(st, 0).range ?? 78) * 0.92) {
        startWindup(st, 0, target);
        return;
      }
      const preferred = Number(ai.preferredRange ?? 150);
      if (dist > preferred) move(st, engine, dirX, delta, 1, "walk");
      else if (dist < preferred * 0.62) move(st, engine, -dirX, delta, 0.85, "walk");
      else hold(st, c, dirX);
      return;
    }
    default: {
      if (canUse(st, c, 0) && dist <= Number(attackAt(st, 0).range ?? 56) * 0.9) {
        startWindup(st, 0, target);
        return;
      }
      const preferred = Number(ai.preferredRange ?? 56);
      if (dist > preferred - 6) move(st, engine, dirX, delta, 1, "walk");
      else hold(st, c, dirX);
    }
  }
}

export function updateAI(st: AIState, engine: CombatEngine, delta: number): void {
  const c = st.c;
  if (st.state === STATE_DEAD || !c.alive) {
    st.state = STATE_DEAD;
    st.anim = "die";
    return;
  }
  st.stateTime += delta;
  // Hop physics: an enemy that hopped over an obstacle keeps its jump arc even
  // while it is not walking (wind-up, recovery, hurt, frozen).
  engine.stepActorVertical(c, delta);
  if (c.isFrozen() || c.isStunned()) {
    st.anim = "idle";
    return;
  }
  if (st.state === STATE_HURT) {
    if (st.stateTime < st.stateTotal) {
      st.anim = "hurt";
      return;
    }
    st.state = STATE_PURSUE;
    st.stateTime = 0;
  }

  const target = nearestHero(st, engine);
  const detect = Number(st.ai.detectRange ?? 480);
  let disengage = Number(st.ai.disengageRange ?? 760);
  // A provoked enemy (attacked on purpose) keeps chasing beyond its normal leash.
  if (st.provoked) disengage = Math.max(disengage, Number(st.ai.provokedDisengageRange ?? 900));
  let dist = Infinity;
  if (target) dist = Math.abs(target.position.x - c.position.x);
  const dt = st.stateTime;
  if (!target && (st.state === STATE_WINDUP || st.state === STATE_RECOVER)) {
    st.state = STATE_PURSUE;
    st.stateTime = 0;
    st.anim = "idle";
  }

  switch (st.state) {
    case STATE_WINDUP:
      faceWindup(st, target);
      st.anim = String(st.attack.animation ?? "attack");
      if (dt >= st.stateTotal) execute(st, engine, target);
      return;
    case STATE_RECOVER:
      st.anim = String(st.attack.animation ?? "attack");
      if (dt >= st.stateTotal) {
        st.state = STATE_PURSUE;
        st.stateTime = 0;
      }
      return;
    case STATE_ALERT:
      if (target) c.facing = target.position.x >= c.position.x ? 1 : -1;
      st.anim = "alert";
      if (dt >= st.stateTotal) {
        st.state = target ? STATE_PURSUE : STATE_RETURN;
        st.stateTime = 0;
      }
      return;
    default:
      break;
  }

  if (!target || st.state === STATE_RETURN) {
    if (st.alerted || st.state === STATE_RETURN) {
      const back = st.homeX - c.position.x;
      if (target && dist <= detect) {
        beginAlert(st, target);
        return;
      }
      if (Math.abs(back) > 5) {
        move(st, engine, sign(back), delta, RETURN_SPEED_FACTOR, "walk");
        st.state = STATE_RETURN;
        return;
      }
      c.position.x = st.homeX;
      st.alerted = false;
      st.provoked = false;
      st.targetId = "";
      st.state = STATE_PATROL;
      st.stateTime = 0;
      st.anim = "idle";
      return;
    }
    patrol(st, engine, delta);
    return;
  }

  switch (st.state) {
    case STATE_IDLE:
    case STATE_PATROL:
      if (dist <= detect) beginAlert(st, target);
      else patrol(st, engine, delta);
      break;
    case STATE_PURSUE:
      if (st.alerted && dist > disengage) {
        st.alerted = false;
        st.provoked = false;
        st.state = STATE_RETURN;
        st.stateTime = 0;
        return;
      }
      if (!st.alerted) {
        if (dist <= detect) beginAlert(st, target);
        else patrol(st, engine, delta);
        return;
      }
      st.targetId = target.id;
      think(st, engine, target, dist, delta);
      break;
    default:
      think(st, engine, target, dist, delta);
      break;
  }
}

export function notifyAIEvent(st: AIState, ev: Dict): void {
  const c = st.c;
  if (ev.target !== c) return;
  const type = String(ev.type ?? "");
  if (type === "death") {
    st.state = STATE_DEAD;
    st.anim = "die";
    return;
  }
  if (type === "damage" && st.state !== STATE_DEAD) {
    st.hits += 1;
    // Being attacked always aggroes the enemy, even from outside detectRange.
    provokeAI(st, String(ev.source_id ?? ""));
    if (st.state === STATE_HURT) return;
    const busy = st.state === STATE_WINDUP || st.state === STATE_RECOVER;
    const flinch = FLINCH_SECONDS * (1 - clamp(c.flinchResistance, 0, 1));
    if (flinch >= 0.04 && !busy) {
      st.state = STATE_HURT;
      st.stateTime = 0;
      st.stateTotal = flinch;
      st.anim = "hurt";
      st.flinches += 1;
    }
  }
}

/**
 * Aggro from being attacked: the enemy leaves its patrol and goes after the
 * attacker, even when the attacker is outside its detectRange. It stays
 * provoked (longer leash, ai.provokedDisengageRange) until it gives up.
 */
export function provokeAI(st: AIState, attackerId = ""): void {
  const c = st.c;
  if (st.state === STATE_DEAD || !c.alive) return;
  if (st.profile === "boss") return;
  st.alerted = true;
  st.provoked = true;
  if (attackerId !== "") st.targetId = attackerId;
  if (st.state === STATE_IDLE || st.state === STATE_PATROL || st.state === STATE_RETURN) {
    st.state = STATE_ALERT;
    st.stateTime = 0;
    st.stateTotal = ALERT_SECONDS;
    st.anim = "alert";
  }
}

/**
 * Shared aggro: when one enemy is attacked, every unaware living ally within
 * `radius` (the attacked enemy's ai.helpRadius) is provoked too and joins.
 */
export function callForHelpAI(enemies: AIState[], attacked: AIState, attackerId = "", radius = 0): number {
  if (!(radius > 0)) return 0;
  let n = 0;
  for (const other of enemies) {
    if (other === attacked || other.state === STATE_DEAD || !other.c.alive || other.alerted) continue;
    if (other.profile === "boss") continue;
    if (Math.abs(other.c.position.x - attacked.c.position.x) <= radius) {
      provokeAI(other, attackerId);
      n += 1;
    }
  }
  return n;
}

export function telegraphProgress(st: AIState): number {
  if (st.state !== STATE_WINDUP) return 0;
  if (st.stateTotal <= 0.0001) return 1;
  return clamp(st.stateTime / st.stateTotal, 0, 1);
}

export function pendingAttack(st: AIState): string {
  if (st.state === STATE_WINDUP || st.state === STATE_RECOVER) return String(st.attack.name ?? "");
  return "";
}

export function currentAnim(st: AIState): string {
  if (st.state === STATE_DEAD || !st.c.alive) return "die";
  if (st.state === STATE_HURT) return "hurt";
  if (st.state === STATE_ALERT) return "alert";
  if (st.state === STATE_WINDUP || st.state === STATE_RECOVER) return String(st.attack.animation ?? "attack");
  return st.anim;
}
