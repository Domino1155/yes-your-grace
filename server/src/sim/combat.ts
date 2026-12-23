/**
 * Realmbreakers - authoritative combat core (TypeScript port of the GDScript
 * combat framework in client/src/combat/, Phase 2/4).
 *
 * Rule parity with the client simulation is checked by tests/rules.test.mjs
 * against vectors generated from the GDScript implementation (tests/rules.vectors.json).
 * All hero, enemy, buff and rule numbers come from shared/data.
 */

import { Terrain, TERRAIN_NO_IGNORE } from "./terrain.js";

export type Dict = Record<string, any>;

export interface Vec2 {
  x: number;
  y: number;
}

export function v2(x: number, y: number): Vec2 {
  return { x, y };
}
export function vAdd(a: Vec2, b: Vec2): Vec2 {
  return { x: a.x + b.x, y: a.y + b.y };
}
export function vSub(a: Vec2, b: Vec2): Vec2 {
  return { x: a.x - b.x, y: a.y - b.y };
}
export function vScale(a: Vec2, k: number): Vec2 {
  return { x: a.x * k, y: a.y * k };
}
export function vLen(a: Vec2): number {
  return Math.hypot(a.x, a.y);
}
export function vLen2(a: Vec2): number {
  return a.x * a.x + a.y * a.y;
}
export function vNorm(a: Vec2): Vec2 {
  const l = Math.hypot(a.x, a.y);
  return l > 0 ? { x: a.x / l, y: a.y / l } : { x: 0, y: 0 };
}
export function vDist(a: Vec2, b: Vec2): number {
  return Math.hypot(a.x - b.x, a.y - b.y);
}
export function vDist2(a: Vec2, b: Vec2): number {
  return (a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y);
}

/** Deterministic PRNG (mulberry32). Used for crits and reward rolls. */
export class Rng {
  private state: number;
  constructor(seed: number) {
    this.state = (seed >>> 0) || 1;
  }
  randf(): number {
    let t = (this.state += 0x6d2b79f5);
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  }
}

export function clamp(v: number, lo: number, hi: number): number {
  return v < lo ? lo : v > hi ? hi : v;
}
export function roundHalfUp(v: number): number {
  // GDScript round() rounds half away from zero.
  return v >= 0 ? Math.floor(v + 0.5) : -Math.floor(-v + 0.5);
}

export class CombatRules {
  critMultiplier = 1.5;
  minDamage = 1;
  maxDefenseReduction = 0.75;
  maxDamageReduction = 0.8;
  freezeImmunitySeconds = 6.0;
  bossFreezeSlowPercent = 30.0;
  bossFreezeSlowSeconds = 1.5;
  potionHealPercent = 40.0;
  reviveHpPercent = 35.0;
  maxPotions = 3;
  interactRange = 80.0;
  ropeHitInvulnerabilityEnabled = true;
  ropeHitInvulnerability = 0.12;
  moveSpeedMinFactor = 0.25;
  moveSpeedMaxFactor = 2.5;
  minAttackInterval = 0.05;
  reviveHoldSeconds = 10.0;
  potionReviveHpPercent = 35.0;
  reviveRange = 100.0;
  reconnectGraceSeconds = 45;
  lobbyDisconnectGraceSeconds = 120;
  interpolationDelayMs = 100;
  serverSimulationRate = 30;
  snapshotRate = 20;
  inputSendRate = 30;
  staminaRegenPerSecond = 20.0;
  staminaRegenDelaySeconds = 0.6;
  blockStaminaPerSecond = 15.0;
  blockMinStamina = 10.0;
  blockDamageReduction = 1.0;
  dashStaminaCost = 20.0;
  dashDistance = 110.0;
  dashDurationSeconds = 0.14;
  dashCooldownSeconds = 0.5;

  static fromBalance(balance: Dict): CombatRules {
    const out = new CombatRules();
    const r: Dict = balance?.rules ?? {};
    const num = (key: string, fallback: number): number => (typeof r[key] === "number" ? r[key] : fallback);
    out.critMultiplier = num("critMultiplier", out.critMultiplier);
    out.minDamage = num("minDamage", out.minDamage);
    out.maxDefenseReduction = num("maxDefenseReduction", out.maxDefenseReduction);
    out.maxDamageReduction = num("maxDamageReduction", out.maxDamageReduction);
    out.freezeImmunitySeconds = num("freezeImmunitySeconds", out.freezeImmunitySeconds);
    out.bossFreezeSlowPercent = num("bossFreezeSlowPercent", 0.3) * 100.0;
    out.bossFreezeSlowSeconds = num("bossFreezeSlowSeconds", out.bossFreezeSlowSeconds);
    out.potionHealPercent = num("potionHealPercent", 0.4) * 100.0;
    out.reviveHpPercent = num("reviveHpPercent", 0.35) * 100.0;
    out.maxPotions = Math.trunc(num("maxPotions", out.maxPotions));
    out.interactRange = num("interactRange", out.interactRange);
    out.ropeHitInvulnerabilityEnabled = r.ropeHitInvulnerability !== false;
    out.reviveHoldSeconds = num("reviveHoldSeconds", out.reviveHoldSeconds);
    out.potionReviveHpPercent = num("potionReviveHpPercent", 0.35) * 100.0;
    out.reviveRange = num("reviveRange", out.reviveRange);
    out.reconnectGraceSeconds = num("reconnectGraceSeconds", out.reconnectGraceSeconds);
    out.lobbyDisconnectGraceSeconds = num("lobbyDisconnectGraceSeconds", out.lobbyDisconnectGraceSeconds);
    out.interpolationDelayMs = num("interpolationDelayMs", out.interpolationDelayMs);
    out.serverSimulationRate = num("serverSimulationRate", out.serverSimulationRate);
    out.snapshotRate = num("snapshotRate", out.snapshotRate);
    out.inputSendRate = num("inputSendRate", out.inputSendRate);
    out.staminaRegenPerSecond = num("staminaRegenPerSecond", out.staminaRegenPerSecond);
    out.staminaRegenDelaySeconds = num("staminaRegenDelaySeconds", out.staminaRegenDelaySeconds);
    out.blockStaminaPerSecond = num("blockStaminaPerSecond", out.blockStaminaPerSecond);
    out.blockMinStamina = num("blockMinStamina", out.blockMinStamina);
    out.blockDamageReduction = num("blockDamageReduction", out.blockDamageReduction);
    out.dashStaminaCost = num("dashStaminaCost", out.dashStaminaCost);
    out.dashDistance = num("dashDistance", out.dashDistance);
    out.dashDurationSeconds = Math.max(0.01, num("dashDurationSeconds", out.dashDurationSeconds));
    out.dashCooldownSeconds = num("dashCooldownSeconds", out.dashCooldownSeconds);
    return out;
  }
}

export class CombatStats {
  baseMaxHp = 100;
  baseDamage = 10;
  baseMaxMana = 0;
  baseManaRegen = 0;
  baseMaxStamina = 0;
  baseMoveSpeed = 0;
  baseAttackInterval = 1;
  baseDefense = 0;
  baseCritChance = 0;
  flinchResistance = 0;
  hp = 100;
  mana = 0;
  stamina = 0;
  damagePercent = 0;
  attackSpeedPercent = 0;
  moveSpeedPercent = 0;
  damageReductionPercent = 0;
  bonusMaxHpPercent = 0;
  manaRegenPercent = 0;
  maxDefenseReduction = 0.75;
  maxDamageReduction = 0.8;
  moveSpeedMinFactor = 0.25;
  moveSpeedMaxFactor = 2.5;
  minAttackInterval = 0.05;

  static fromHero(hero: Dict, rules: CombatRules): CombatStats {
    const s = new CombatStats();
    s.applyBlock(hero?.stats ?? {}, rules);
    s.hp = s.maxHp();
    s.mana = s.maxMana();
    s.stamina = s.maxStamina();
    return s;
  }
  static fromEnemy(enemy: Dict, rules: CombatRules, hpScale = 1.0): CombatStats {
    const s = new CombatStats();
    const block: Dict = enemy?.stats ?? {};
    s.applyBlock(block, rules);
    s.flinchResistance = clamp(Number(block.flinchResistance ?? 0), 0, 1);
    s.baseMaxHp = Math.max(1, s.baseMaxHp * Math.max(0.01, hpScale));
    s.hp = s.maxHp();
    s.mana = s.maxMana();
    s.stamina = s.maxStamina();
    return s;
  }
  static fromRopeHp(hp: number): CombatStats {
    const s = new CombatStats();
    s.baseMaxHp = Math.max(1, hp);
    s.hp = s.maxHp();
    s.baseMoveSpeed = 0;
    s.baseDamage = 0;
    s.baseDefense = 0;
    return s;
  }
  static fromContainerHp(hp: number): CombatStats {
    const s = new CombatStats();
    s.baseMaxHp = Math.max(1, hp);
    s.hp = s.maxHp();
    s.baseMoveSpeed = 0;
    s.baseDamage = 0;
    s.baseDefense = 0;
    return s;
  }
  applyBlock(block: Dict, rules: CombatRules): void {
    this.baseMaxHp = Number(block.maxHp ?? block.hp ?? this.baseMaxHp);
    this.baseDamage = Number(block.damage ?? this.baseDamage);
    this.baseMaxMana = Number(block.maxMana ?? this.baseMaxMana);
    this.baseManaRegen = Number(block.manaRegenPerSecond ?? this.baseManaRegen);
    this.baseMaxStamina = Number(block.maxStamina ?? this.baseMaxStamina);
    this.baseMoveSpeed = Number(block.moveSpeed ?? this.baseMoveSpeed);
    this.baseAttackInterval = Math.max(0.05, Number(block.attackIntervalSeconds ?? this.baseAttackInterval));
    this.baseDefense = Number(block.defense ?? this.baseDefense);
    this.baseCritChance = Number(block.critChance ?? this.baseCritChance);
    if (rules) {
      this.maxDefenseReduction = rules.maxDefenseReduction;
      this.maxDamageReduction = rules.maxDamageReduction;
      this.moveSpeedMinFactor = rules.moveSpeedMinFactor;
      this.moveSpeedMaxFactor = rules.moveSpeedMaxFactor;
      this.minAttackInterval = rules.minAttackInterval;
    }
  }
  maxHp(): number {
    return Math.max(1, this.baseMaxHp * (1 + this.bonusMaxHpPercent / 100));
  }
  bonusHp(): number {
    return Math.max(0, this.maxHp() - this.baseMaxHp);
  }
  damage(): number {
    return Math.max(0, this.baseDamage) * (1 + this.damagePercent / 100);
  }
  maxMana(): number {
    return Math.max(0, this.baseMaxMana);
  }
  manaRegen(): number {
    return Math.max(0, this.baseManaRegen * (1 + this.manaRegenPercent / 100));
  }
  maxStamina(): number {
    return Math.max(0, this.baseMaxStamina);
  }
  moveSpeed(): number {
    if (this.baseMoveSpeed <= 0) return 0;
    const factor = clamp(1 + this.moveSpeedPercent / 100, this.moveSpeedMinFactor, this.moveSpeedMaxFactor);
    return this.baseMoveSpeed * factor;
  }
  attackSpeedMultiplier(): number {
    return Math.max(0.1, 1 + this.attackSpeedPercent / 100);
  }
  attackInterval(): number {
    return Math.max(this.minAttackInterval, this.baseAttackInterval / this.attackSpeedMultiplier());
  }
  defense(): number {
    return clamp(this.baseDefense, 0, this.maxDefenseReduction);
  }
  critChance(): number {
    return clamp(this.baseCritChance, 0, 1);
  }
  damageReduction(): number {
    return clamp(this.damageReductionPercent / 100, 0, this.maxDamageReduction);
  }
  clampPools(): void {
    this.hp = clamp(this.hp, 0, this.maxHp());
    this.mana = clamp(this.mana, 0, this.maxMana());
    this.stamina = clamp(this.stamina, 0, this.maxStamina());
  }
  snapshot(): CombatStats {
    return Object.assign(new CombatStats(), this);
  }
}

export interface DamageResult {
  final: number;
  raw: number;
  outgoing: number;
  crit: boolean;
  afterDefense: number;
  afterReduction: number;
  defenseReduction: number;
  damageReduction: number;
}

export function computeDamage(
  attacker: CombatStats | null,
  defender: CombatStats | null,
  ability: Dict,
  rules: CombatRules,
  rng: Rng | null,
  allowCrit = true,
): DamageResult {
  const baseDamage = Number(ability.baseDamage ?? 0);
  const scale = Number(ability.damageScale ?? 0);
  let attackerDamage = 0;
  let attackerPercent = 0;
  let critChance = 0;
  if (attacker != null) {
    attackerDamage = attacker.baseDamage;
    attackerPercent = attacker.damagePercent;
    critChance = attacker.critChance();
  }
  const raw = baseDamage + attackerDamage * scale;
  let outgoing = raw * (1 + attackerPercent / 100);
  let crit = false;
  if (allowCrit && scale > 0 && attacker != null && critChance > 0 && rng != null) {
    if (rng.randf() < critChance) {
      crit = true;
      outgoing *= rules.critMultiplier;
    }
  }
  let usedDefense = 0;
  let usedDr = 0;
  let afterDef = outgoing;
  let afterDr = outgoing;
  if (defender != null) {
    usedDefense = Math.min(defender.defense(), rules.maxDefenseReduction);
    usedDr = Math.min(defender.damageReduction(), rules.maxDamageReduction);
    afterDef = outgoing * (1 - usedDefense);
    afterDr = afterDef * (1 - usedDr);
  }
  const finalAmount = Math.max(rules.minDamage, roundHalfUp(afterDr));
  return {
    final: finalAmount,
    raw,
    outgoing,
    crit,
    afterDefense: afterDef,
    afterReduction: afterDr,
    defenseReduction: usedDefense,
    damageReduction: usedDr,
  };
}

export interface BuffEntry {
  id: string;
  name: string;
  remaining: number;
  duration: number;
  modifiers: Dict;
  color: string;
  icon: string;
}

export interface SlowEntry {
  percent: number;
  remaining: number;
}

export class StatusSet {
  buffs = new Map<string, BuffEntry>();
  slows = new Map<string, SlowEntry>();
  shieldPool = 0;
  shieldTime = 0;
  shieldSource = "";
  shieldName = "";
  freezeRemaining = 0;
  freezeImmunity = 0;
  stunRemaining = 0;
  blocking = false;
  blockAbility: Dict = {};
  blockTime = 0;

  applyBuff(def: Dict): "applied" | "refreshed" {
    const id = String(def.id ?? "buff");
    const duration = Math.max(0.05, Number(def.durationSeconds ?? 5.0));
    const existed = this.buffs.has(id);
    this.buffs.set(id, {
      id,
      name: String(def.name ?? id),
      remaining: duration,
      duration,
      modifiers: { ...(def.modifiers ?? {}) },
      color: String(def.color ?? "#e2b85b"),
      icon: String(def.icon ?? ""),
    });
    return existed ? "refreshed" : "applied";
  }
  strongestSlowPercent(): number {
    let strongest = 0;
    for (const entry of this.slows.values()) strongest = Math.max(strongest, entry.percent);
    return strongest;
  }
  aggregateModifiers(): {
    damagePercent: number;
    attackSpeedPercent: number;
    moveSpeedPercent: number;
    damageReductionPercent: number;
    bonusMaxHpPercent: number;
    manaRegenPercent: number;
  } {
    const out = {
      damagePercent: 0,
      attackSpeedPercent: 0,
      moveSpeedPercent: 0,
      damageReductionPercent: 0,
      bonusMaxHpPercent: 0,
      manaRegenPercent: 0,
    };
    for (const entry of this.buffs.values()) {
      const m = entry.modifiers;
      out.damagePercent += Number(m.damagePercent ?? 0);
      out.attackSpeedPercent += Number(m.attackSpeedPercent ?? 0);
      out.moveSpeedPercent += Number(m.moveSpeedPercent ?? 0);
      out.damageReductionPercent += Number(m.damageReduction ?? 0);
      out.bonusMaxHpPercent += Number(m.bonusMaxHpPercent ?? 0);
      out.manaRegenPercent += Number(m.manaRegenPercent ?? 0);
    }
    out.moveSpeedPercent -= this.strongestSlowPercent();
    if (this.blocking) {
      // A guard block (blocksAttack) negates the whole hit in Combatant.takeDamage;
      // the capped damage reduction stat is only for partial wards.
      if (!Boolean(this.blockAbility.blocksAttack)) {
        out.damageReductionPercent += Number(this.blockAbility.damageReduction ?? 0) * 100;
      }
      out.moveSpeedPercent += Number(this.blockAbility.moveSpeedPercent ?? 0);
    }
    return out;
  }
  tick(delta: number, immunitySeconds: number): { expiredBuffs: string[]; freezeEnded: boolean; stunEnded: boolean; shieldExpired: boolean; blockEnded: boolean; changed: boolean } {
    if (this.freezeImmunity > 0) this.freezeImmunity = Math.max(0, this.freezeImmunity - delta);
    const ev = { expiredBuffs: [] as string[], freezeEnded: false, stunEnded: false, shieldExpired: false, blockEnded: false, changed: false };
    if (this.freezeRemaining > 0) {
      this.freezeRemaining -= delta;
      if (this.freezeRemaining <= 0.000001) {
        this.freezeRemaining = 0;
        this.freezeImmunity = Math.max(this.freezeImmunity, immunitySeconds);
        ev.freezeEnded = true;
      }
    }
    if (this.stunRemaining > 0) {
      this.stunRemaining -= delta;
      if (this.stunRemaining <= 0.000001) {
        this.stunRemaining = 0;
        ev.stunEnded = true;
      }
    }
    let slowsChanged = false;
    for (const [key, entry] of [...this.slows.entries()]) {
      entry.remaining -= delta;
      if (entry.remaining <= 0.000001) {
        this.slows.delete(key);
        slowsChanged = true;
      }
    }
    if (slowsChanged) ev.changed = true;
    for (const [id, entry] of [...this.buffs.entries()]) {
      entry.remaining -= delta;
      if (entry.remaining <= 0.000001) {
        this.buffs.delete(id);
        ev.expiredBuffs.push(id);
        ev.changed = true;
      }
    }
    if (this.shieldPool > 0) {
      this.shieldTime -= delta;
      if (this.shieldTime <= 0.000001) {
        this.shieldPool = 0;
        this.shieldTime = 0;
        this.shieldSource = "";
        this.shieldName = "";
        ev.shieldExpired = true;
      }
    }
    if (this.blocking && this.blockTime > 0) {
      this.blockTime -= delta;
      if (this.blockTime <= 0.000001) {
        this.blockTime = 0;
        this.blocking = false;
        this.blockAbility = {};
        ev.blockEnded = true;
        ev.changed = true;
      }
    }
    return ev;
  }
  toDebug(): Array<{ id: string; name: string; remaining: number; color: string }> {
    const out: Array<{ id: string; name: string; remaining: number; color: string }> = [];
    for (const entry of this.buffs.values()) {
      out.push({ id: entry.id, name: entry.name, remaining: entry.remaining, color: entry.color });
    }
    return out;
  }
}

export type EngineEvent = Dict;

export interface TakeDamageOpts {
  allow_crit?: boolean;
  source_id?: string;
  knockback_dir?: Vec2;
  is_dot?: boolean;
  ability_id?: string;
}

export class Combatant {
  id = "";
  displayName = "";
  team = "hero";
  actorKind = "";
  isBoss = false;
  isRope = false;
  isAiEnemy = false;
  isContainer = false;
  /** Disconnected mission player: not targetable, not attacked, excluded from wipe checks. */
  inactive = false;
  hitImmunity = 0;
  alive = true;
  downed = false;
  rules: CombatRules;
  stats: CombatStats = new CombatStats();
  status = new StatusSet();
  position: Vec2 = { x: 0, y: 0 };
  facing = 1;
  bodySize: Vec2 = { x: 20, y: 42 };
  flinchResistance = 0;
  knockbackVelocity: Vec2 = { x: 0, y: 0 };
  jumpVelocity = 0;
  onGround = true;
  groundY = 320;
  /** Floors at or below this height are skipped while falling after a Crouch + Jump drop. */
  dropIgnoreY = TERRAIN_NO_IGNORE;
  /** Dash state (Shift): a short stamina burst in one direction. */
  dashTimeLeft = 0;
  dashCooldown = 0;
  dashDirX = 1;
  dashSpeed = 0;
  /** Stamina does not regenerate until this delay (seconds) reaches zero. */
  staminaRegenDelay = 0;
  abilities: Dict[] = [];
  abilityBySlot = new Map<string, Dict>();
  primaryAbility: Dict = {};
  cooldowns = new Map<string, number>();
  potions = 0;
  hitFlash = 0;
  lastDamageTaken = 0;
  hitsTaken = 0;
  rng: Rng | null;
  onEvent: (ev: EngineEvent) => void = () => {};
  /** Last action time/name for the snapshot animation key (heroes). */
  lastAction = "";
  lastActionAt = -100;

  constructor(rules: CombatRules, rng: Rng | null = null) {
    this.rules = rules;
    this.rng = rng;
  }

  static fromHero(playerId: string, hero: Dict, rules: CombatRules, rng: Rng | null = null): Combatant {
    const c = new Combatant(rules, rng);
    c.id = playerId;
    c.actorKind = String(hero.id ?? "hero");
    c.displayName = String(hero.name ?? "Hero");
    c.team = "hero";
    c.stats = CombatStats.fromHero(hero, rules);
    c.bodySize = { x: 20, y: 42 };
    c.setAbilities(hero.abilities ?? []);
    return c;
  }

  static fromEnemy(instanceId: string, enemy: Dict, rules: CombatRules, hpScale = 1.0, rng: Rng | null = null): Combatant {
    const c = new Combatant(rules, rng);
    c.id = instanceId;
    c.actorKind = String(enemy.id ?? "enemy");
    c.displayName = String(enemy.name ?? c.actorKind);
    c.team = "enemy";
    c.isBoss = String(enemy.tier ?? "") === "boss";
    c.isAiEnemy = true;
    c.stats = CombatStats.fromEnemy(enemy, rules, hpScale);
    const sprite: Dict = enemy.sprite ?? {};
    c.bodySize = { x: Number(sprite.bodyWidth ?? 28), y: Number(sprite.bodyHeight ?? 52) };
    c.flinchResistance = clamp(c.stats.flinchResistance, 0, 1);
    const list: Dict[] = [];
    for (const entry of enemy.attacks ?? []) if (entry && typeof entry === "object") list.push(entry);
    for (const entry of enemy.behaviors ?? []) if (entry && typeof entry === "object") list.push(entry);
    c.setAbilities(list);
    return c;
  }

  static fromRope(ropeId: string, civilianType: Dict, rules: CombatRules, rng: Rng | null = null): Combatant {
    const c = new Combatant(rules, rng);
    c.id = ropeId;
    c.actorKind = "civilian_rope";
    c.displayName = String(civilianType.name ?? "Rope");
    c.team = "enemy";
    c.isRope = true;
    const box: Dict = civilianType.ropeHurtbox ?? {};
    c.bodySize = { x: Number(box.width ?? 30), y: Number(box.height ?? 52) };
    c.stats = CombatStats.fromRopeHp(Number(civilianType.ropeHitPoints ?? 24));
    return c;
  }

  static fromContainer(id: string, containerDef: Dict, rules: CombatRules, rng: Rng | null = null): Combatant {
    const c = new Combatant(rules, rng);
    c.id = id;
    c.actorKind = "loot_container";
    c.displayName = String(containerDef.name ?? "Container");
    c.team = "enemy";
    c.isContainer = true;
    const col: Dict = containerDef.collision ?? {};
    c.bodySize = { x: Number(col.width ?? 32), y: Number(col.height ?? 32) };
    c.stats = CombatStats.fromContainerHp(Number(containerDef.hitPoints ?? 1));
    return c;
  }

  setAbilities(list: Dict[]): void {
    this.abilities = [];
    this.abilityBySlot.clear();
    this.primaryAbility = {};
    for (const ability of list) {
      this.abilities.push(ability);
      const slot = String(ability.inputSlot ?? "");
      if (slot !== "") this.abilityBySlot.set(slot, ability);
      if (slot === "primary") this.primaryAbility = ability;
    }
    if (!this.primaryAbility) {
      for (const entry of this.abilities) {
        if (["projectile", "melee_arc", "direct_damage", "wand_bolt"].includes(String(entry.kind ?? ""))) {
          this.primaryAbility = entry;
          break;
        }
      }
    }
    if (!this.primaryAbility && this.abilities.length > 0) this.primaryAbility = this.abilities[0] as Dict;
  }

  abilityInSlot(slot: string): Dict {
    const direct = this.abilityBySlot.get(slot);
    if (direct) return direct;
    if (slot === "primary" && this.primaryAbility) return this.primaryAbility;
    if (slot.startsWith("attack")) {
      const index = Number(slot.slice(6));
      if (index >= 0 && index < this.abilities.length) return this.abilities[index] as Dict;
    }
    return {};
  }

  center(): Vec2 {
    return { x: this.position.x, y: this.position.y - this.bodySize.y * 0.5 };
  }
  // World point where this combatant's shots leave the weapon: the feet
  // position raised by the ability's originHeight (pixels above the feet,
  // taken from the bow / staff art). Abilities without it fall back to the
  // body centre. Mirrors Combatant.projectile_origin in the Godot client.
  projectileOrigin(ability: Dict): Vec2 {
    const height = Number(ability.originHeight ?? this.bodySize.y * 0.5);
    return { x: this.position.x, y: this.position.y - height };
  }
  hurtboxRect(): { x: number; y: number; w: number; h: number } {
    return { x: this.position.x - this.bodySize.x * 0.5, y: this.position.y - this.bodySize.y, w: this.bodySize.x, h: this.bodySize.y };
  }
  isTargetable(): boolean {
    return this.alive && !this.downed && !this.inactive;
  }
  isFrozen(): boolean {
    return this.status.freezeRemaining > 0;
  }
  isStunned(): boolean {
    return this.status.stunRemaining > 0;
  }
  isBlocking(): boolean {
    return this.status.blocking;
  }
  blocksAttack(): boolean {
    return this.status.blocking && Boolean(this.status.blockAbility.blocksAttack);
  }
  blocksJump(): boolean {
    return this.status.blocking && Boolean(this.status.blockAbility.blocksJump);
  }
  canAct(): boolean {
    return this.isTargetable() && !this.isFrozen() && !this.isStunned() && !this.isBlocking();
  }
  cooldownOf(abilityId: string): number {
    return this.cooldowns.get(abilityId) ?? 0;
  }
  buffRemaining(buffId: string): number {
    return this.status.buffs.get(buffId)?.remaining ?? 0;
  }

  applyModifiers(): void {
    const agg = this.status.aggregateModifiers();
    this.stats.damagePercent = agg.damagePercent;
    this.stats.attackSpeedPercent = agg.attackSpeedPercent;
    this.stats.moveSpeedPercent = agg.moveSpeedPercent;
    this.stats.damageReductionPercent = agg.damageReductionPercent;
    this.stats.bonusMaxHpPercent = agg.bonusMaxHpPercent;
    this.stats.manaRegenPercent = agg.manaRegenPercent;
    this.stats.clampPools();
  }

  takeDamage(attackerStats: CombatStats | null, ability: Dict, opts: TakeDamageOpts = {}): Dict {
    if (!this.alive || this.downed) return { ignored: true, target_id: this.id };
    if ((this.isRope || this.isContainer) && this.hitImmunity > 0) return { ignored: true, target_id: this.id, immune: true };
    // A raised block (blocksAttack) negates the whole hit: melee, shots, splash,
    // area hits and damage over time. No HP or shield is lost and no knockback applies.
    if (this.blocksAttack()) {
      const blockedInfo: Dict = {
        target: this,
        target_id: this.id,
        display_name: this.displayName,
        amount: 0,
        absorbed: 0,
        hp_damage: 0,
        hp_before: this.stats.hp,
        hp_after: this.stats.hp,
        crit: false,
        damage_type: String(ability.damageType ?? "physical"),
        ability_id: String(opts.ability_id ?? ability.id ?? ""),
        ability_name: String(ability.name ?? ""),
        source_id: String(opts.source_id ?? ""),
        position: this.center(),
        is_dot: Boolean(opts.is_dot),
        shield_broken: false,
        killed: false,
        downed_now: false,
        blocked: true,
      };
      this.emit({ ...blockedInfo, type: "damage" });
      return blockedInfo;
    }
    const allowCrit = opts.allow_crit !== false;
    const result = computeDamage(attackerStats, this.stats, ability, this.rules, this.rng, allowCrit);
    const finalAmount = result.final;
    let shieldBroken = false;
    let absorbed = 0;
    if (this.status.shieldPool > 0) {
      absorbed = Math.min(this.status.shieldPool, finalAmount);
      this.status.shieldPool -= absorbed;
      if (this.status.shieldPool <= 0.0001) {
        this.status.shieldPool = 0;
        this.status.shieldTime = 0;
        this.status.shieldSource = "";
        this.status.shieldName = "";
        shieldBroken = true;
      }
    }
    const hpDamage = finalAmount - absorbed;
    const hpBefore = this.stats.hp;
    this.stats.hp = Math.max(0, this.stats.hp - hpDamage);
    this.hitsTaken += 1;
    this.lastDamageTaken = hpDamage;
    this.hitFlash = 0.14;
    if ((this.isRope || this.isContainer) && this.rules.ropeHitInvulnerabilityEnabled) {
      this.hitImmunity = this.rules.ropeHitInvulnerability;
    }
    const force = Number(ability.knockback ?? 0);
    const dir = opts.knockback_dir;
    if (force > 0 && dir && vLen2(dir) > 0.0001) {
      const n = vNorm(dir);
      const k = force * (1 - clamp(this.flinchResistance, 0, 1));
      this.knockbackVelocity = { x: this.knockbackVelocity.x + n.x * k, y: this.knockbackVelocity.y + n.y * k };
    }
    const info: Dict = {
      target: this,
      target_id: this.id,
      display_name: this.displayName,
      amount: finalAmount,
      absorbed,
      hp_damage: hpDamage,
      hp_before: hpBefore,
      hp_after: this.stats.hp,
      crit: result.crit,
      damage_type: String(ability.damageType ?? "physical"),
      ability_id: String(opts.ability_id ?? ability.id ?? ""),
      ability_name: String(ability.name ?? ""),
      source_id: String(opts.source_id ?? ""),
      position: this.center(),
      is_dot: Boolean(opts.is_dot),
      shield_broken: shieldBroken,
      killed: false,
      downed_now: false,
    };
    if (shieldBroken) this.emit({ type: "shield_broken", target: this, target_id: this.id, action: "broken", pool: 0, position: this.center() });
    if (this.stats.hp <= 0) {
      this.status.blocking = false;
      this.status.blockAbility = {};
      this.dashTimeLeft = 0;
      if (this.team === "hero") {
        this.downed = true;
        info.downed_now = true;
      } else {
        this.alive = false;
        info.killed = true;
      }
    }
    this.emit({ ...info, type: "damage" });
    if (info.downed_now) this.emit({ ...info, type: "downed" });
    else if (info.killed) this.emit({ ...info, type: "death" });
    return info;
  }

  emit(ev: Dict): void {
    this.onEvent(ev);
  }

  heal(amount: number, sourceId = "", abilityId = ""): Dict {
    if (!this.alive || this.downed || amount <= 0) return { ignored: true, applied: 0, target_id: this.id };
    const hpBefore = this.stats.hp;
    this.stats.hp = Math.min(this.stats.maxHp(), this.stats.hp + amount);
    const applied = this.stats.hp - hpBefore;
    const info = {
      target: this,
      target_id: this.id,
      display_name: this.displayName,
      amount: applied,
      requested: amount,
      hp_before: hpBefore,
      hp_after: this.stats.hp,
      source_id: sourceId,
      ability_id: abilityId,
      position: this.center(),
      ignored: applied <= 0,
    };
    if (applied > 0) this.emit({ ...info, type: "heal" });
    return info;
  }
  healPercent(percent: number, sourceId = "", abilityId = ""): Dict {
    return this.heal((this.stats.maxHp() * percent) / 100, sourceId, abilityId);
  }

  revive(hpPercent = -1, sourceId = ""): Dict {
    if (!this.downed) return { ignored: true, target_id: this.id };
    const pct = hpPercent >= 0 ? hpPercent : this.rules.reviveHpPercent;
    this.downed = false;
    this.alive = true;
    this.knockbackVelocity = { x: 0, y: 0 };
    this.jumpVelocity = 0;
    this.onGround = true;
    this.dropIgnoreY = TERRAIN_NO_IGNORE;
    this.position.y = this.groundY;
    this.status.freezeRemaining = 0;
    this.status.stunRemaining = 0;
    this.status.blocking = false;
    this.status.blockAbility = {};
    this.status.slows.clear();
    this.dashTimeLeft = 0;
    this.dashCooldown = 0;
    this.staminaRegenDelay = 0;
    this.stats.hp = Math.max(1, roundHalfUp((this.stats.maxHp() * pct) / 100));
    this.stats.stamina = this.stats.maxStamina();
    this.applyModifiers();
    const info = {
      target: this,
      target_id: this.id,
      hp_percent: pct,
      hp_after: this.stats.hp,
      source_id: sourceId,
      position: this.center(),
    };
    this.emit({ ...info, type: "revived" });
    this.emit({ target: this, target_id: this.id, action: "revived", type: "status_revived" });
    return info;
  }

  addShield(pool: number, duration: number, sourceId = "", shieldName = "Shield"): void {
    if (pool <= 0 || duration <= 0) return;
    this.status.shieldPool = pool;
    this.status.shieldTime = duration;
    this.status.shieldSource = sourceId;
    this.status.shieldName = shieldName;
    this.emit({ target: this, target_id: this.id, action: "applied", pool, duration, source_id: sourceId, name: shieldName, position: this.center(), type: "shield_applied" });
  }

  applyBuff(def: Dict, sourceId = ""): string {
    if (!this.alive || this.downed) return "ignored";
    if (!def || Number(def.durationSeconds ?? 0) <= 0) return "ignored";
    const action = this.status.applyBuff(def);
    this.applyModifiers();
    this.emit({
      target: this,
      target_id: this.id,
      action,
      buff_id: String(def.id ?? ""),
      name: String(def.name ?? ""),
      remaining: this.status.buffs.get(String(def.id ?? ""))?.remaining ?? 0,
      duration: Number(def.durationSeconds ?? 0),
      stacks: 1,
      source_id: sourceId,
      position: this.center(),
      type: action === "refreshed" ? "buff_refreshed" : "buff_applied",
    });
    return action;
  }

  applyFreeze(seconds: number): boolean {
    if (!this.alive || this.downed || seconds <= 0) return false;
    if (this.status.freezeImmunity > 0) return false;
    if (this.isBoss) {
      this.applySlow(this.rules.bossFreezeSlowPercent, this.rules.bossFreezeSlowSeconds, "freeze_boss");
      return false;
    }
    this.status.freezeRemaining = Math.max(this.status.freezeRemaining, seconds);
    this.dashTimeLeft = 0;
    this.stopBlock("frozen");
    this.emit({ target: this, target_id: this.id, action: "frozen", seconds, position: this.center(), type: "status_frozen" });
    return true;
  }
  applySlow(percent: number, seconds: number, key = "slow"): void {
    if (!this.alive || this.downed || percent <= 0 || seconds <= 0) return;
    this.status.slows.set(key, { percent, remaining: seconds });
    this.applyModifiers();
    this.emit({ target: this, target_id: this.id, action: "slowed", percent, seconds, position: this.center(), type: "status_slowed" });
  }
  applyStun(seconds: number, sourceId = ""): void {
    if (!this.alive || this.downed || seconds <= 0) return;
    this.status.stunRemaining = Math.max(this.status.stunRemaining, seconds);
    this.dashTimeLeft = 0;
    this.stopBlock("stunned");
    this.emit({ target: this, target_id: this.id, action: "stunned", seconds, source_id: sourceId, position: this.center(), type: "status_stunned" });
  }
  startBlock(ability: Dict): void {
    if (!this.alive || this.downed) return;
    this.status.blocking = true;
    this.status.blockAbility = { ...ability };
    this.status.blockTime = Number(ability.durationSeconds ?? 0);
    this.applyModifiers();
    this.emit({ target: this, target_id: this.id, action: "started", ability_id: String(ability.id ?? ""), type: "block_started" });
  }
  stopBlock(reason = "released"): void {
    if (!this.status.blocking) return;
    this.status.blocking = false;
    this.status.blockAbility = {};
    this.status.blockTime = 0;
    this.applyModifiers();
    this.emit({ target: this, target_id: this.id, action: "ended", reason, type: "block_ended" });
  }

  update(delta: number): void {
    this.hitFlash = Math.max(0, this.hitFlash - delta);
    this.hitImmunity = Math.max(0, this.hitImmunity - delta);
    if (vLen2(this.knockbackVelocity) > 1) {
      this.position.x += this.knockbackVelocity.x * delta;
      this.position.y += this.knockbackVelocity.y * delta;
      const l = vLen(this.knockbackVelocity);
      const dec = 420 * delta;
      if (l <= dec) this.knockbackVelocity = { x: 0, y: 0 };
      else this.knockbackVelocity = vScale(this.knockbackVelocity, (l - dec) / l);
    } else {
      this.knockbackVelocity = { x: 0, y: 0 };
    }
    for (const [id, cd] of this.cooldowns) this.cooldowns.set(id, Math.max(0, cd - delta));
    this.dashCooldown = Math.max(0, this.dashCooldown - delta);
    // dashTimeLeft counts down inside applyMovement (the dash burst itself),
    // so the total travel distance equals dashDistance exactly.
    if (!this.alive || this.downed) return;
    const ev = this.status.tick(delta, this.rules.freezeImmunitySeconds);
    for (const buffId of ev.expiredBuffs) {
      this.emit({ target: this, target_id: this.id, action: "expired", buff_id: buffId, remaining: 0, stacks: 0, position: this.center(), type: "buff_expired" });
    }
    if (ev.freezeEnded) this.emit({ target: this, target_id: this.id, action: "freeze_ended", position: this.center(), type: "status_freeze_ended" });
    if (ev.stunEnded) this.emit({ target: this, target_id: this.id, action: "stun_ended", position: this.center(), type: "status_stun_ended" });
    if (ev.shieldExpired) this.emit({ target: this, target_id: this.id, action: "expired", pool: 0, position: this.center(), type: "shield_expired" });
    if (ev.blockEnded) this.emit({ target: this, target_id: this.id, action: "ended", reason: "expired", type: "block_ended" });
    if (ev.changed) this.applyModifiers();
    // Hero block: drains stamina while held and ends when the pool is empty.
    const blockStamina = Number(this.status.blockAbility.staminaPerSecond ?? 0);
    if (this.status.blocking && blockStamina > 0) {
      this.staminaRegenDelay = this.rules.staminaRegenDelaySeconds;
      const drain = blockStamina * delta;
      if (this.stats.stamina <= drain + 0.000001) {
        this.stats.stamina = 0;
        this.stopBlock("stamina");
      } else {
        this.stats.stamina -= drain;
      }
    } else {
      this.staminaRegenDelay = Math.max(0, this.staminaRegenDelay - delta);
      if (this.staminaRegenDelay <= 0 && this.stats.stamina < this.stats.maxStamina()) {
        this.stats.stamina = Math.min(this.stats.maxStamina(), this.stats.stamina + this.rules.staminaRegenPerSecond * delta);
      }
    }
    if (!this.status.blocking) {
      this.stats.mana = Math.min(this.stats.maxMana(), this.stats.mana + this.stats.manaRegen() * delta);
    } else {
      this.stats.clampPools();
    }
  }
}

export class CombatProjectile {
  id = 0;
  ownerId = "";
  team = "hero";
  ability: Dict = {};
  ownerStats: CombatStats;
  position: Vec2 = { x: 0, y: 0 };
  direction: Vec2 = { x: 1, y: 0 };
  speed = 400;
  radius = 6;
  maxRange = 500;
  traveled = 0;
  splashRadius = 0;
  splashScale = 0;
  life = 0;
  alive = true;
  vfx = "";
  color = "#ffe6a8";
  constructor(ownerStats: CombatStats) {
    this.ownerStats = ownerStats;
  }
}

export interface AreaState {
  id: number;
  ownerId: string;
  team: string;
  ability: Dict;
  ownerStats: CombatStats;
  position: Vec2;
  radius: number;
  remaining: number;
  duration: number;
  tickInterval: number;
  timer: number;
  ticksTotal: number;
  ticksLeft: number;
  ticksDone: number;
  vfx: string;
  color: string;
}

const ATTACK_COOLDOWN_KINDS = new Set(["melee_arc", "projectile", "direct_damage", "damage_over_time"]);
export const DEFAULT_PROJECTILE_COLOR = "#ffe6a8";
export const VFX_COLORS: Record<string, string> = {
  arrow_shot: "#efe6cf",
  radiant_bolt: "#ffe28a",
  fireball: "#ff9a45",
  sword_slash: "#dfe8f5",
  axe_slash: "#f0b38a",
  volley: "#d8e6a8",
  ice_blast: "#9fe2ff",
  shield: "#ffd76a",
  heal_aoe: "#8ff0a8",
  enrage_aura: "#ff5d47",
  enemy_slash: "#ffb14a",
  enemy_cleave: "#ff9a45",
  enemy_arrow: "#ffd27a",
  enemy_knife: "#ffc06a",
  ground_slam: "#ff8a3d",
  bandit_rally: "#ffd76a",
  rope_cut: "#ffe08a",
  civilian_reward: "#ffe38f",
};

export function buffDefFromData(entry: Dict): Dict {
  return {
    id: String(entry.id ?? "buff"),
    name: String(entry.name ?? entry.id ?? "buff"),
    description: String(entry.description ?? ""),
    durationSeconds: Number(entry.durationSeconds ?? 5),
    modifiers: { ...(entry.modifiers ?? {}) },
    color: String(entry.color ?? "#e2b85b"),
    icon: String(entry.icon ?? ""),
    applyVfx: String(entry.applyVfx ?? ""),
    expireVfx: String(entry.expireVfx ?? ""),
  };
}

export function buffDefFromAbility(ability: Dict): Dict {
  return {
    id: String(ability.buffId ?? String(ability.id ?? "buff") + "_buff"),
    name: String(ability.name ?? "Buff"),
    durationSeconds: Number(ability.durationSeconds ?? 5),
    modifiers: { ...(ability.buffModifiers ?? {}) },
    color: String(ability.color ?? "#e2b85b"),
    applyVfx: String(ability.vfx ?? ""),
    expireVfx: "buff_expire",
  };
}

export function abilityColor(ability: Dict): string {
  if (ability && typeof ability.color === "string") return ability.color;
  const vfx = String(ability?.vfx ?? "");
  return VFX_COLORS[vfx] ?? DEFAULT_PROJECTILE_COLOR;
}

export class CombatEngine {
  rules: CombatRules;
  rng: Rng;
  combatants: Combatant[] = [];
  byId = new Map<string, Combatant>();
  casts: Array<{ id: number; casterId: string; ability: Dict; aim: Dict; remaining: number; total: number }> = [];
  projectiles: CombatProjectile[] = [];
  areas: AreaState[] = [];
  buffDefs = new Map<string, Dict>();
  bounds = { x: 0, y: 0, w: 1280, h: 360 };
  gravity = 1200;
  jumpSpeed = 330;
  sprintMultiplier = 1.5;
  nextId = 1;
  /** Optional level terrain; null keeps the flat single-floor behaviour (arena, tests). */
  terrain: Terrain | null = null;
  onEvent: (ev: EngineEvent) => void = () => {};

  constructor(rules: CombatRules, seed = 20261221) {
    this.rules = rules;
    this.rng = new Rng(seed);
  }

  loadBuffDefs(buffsData: Dict): void {
    this.buffDefs.clear();
    for (const entry of buffsData?.buffs ?? []) {
      const def = buffDefFromData(entry);
      this.buffDefs.set(String(def.id), def);
    }
  }

  addCombatant(c: Combatant, pos: Vec2, face = 1): Combatant {
    c.position = { x: pos.x, y: pos.y };
    c.groundY = pos.y;
    c.facing = face;
    c.rng = this.rng;
    c.onEvent = (ev) => this._handleCombatantEvent(ev);
    this.combatants.push(c);
    this.byId.set(c.id, c);
    return c;
  }

  getCombatant(id: string): Combatant | null {
    return this.byId.get(id) ?? null;
  }

  removeCombatant(id: string): void {
    const c = this.byId.get(id);
    if (!c) return;
    this.byId.delete(id);
    this.combatants = this.combatants.filter((x) => x !== c);
    this.cancelCasts(id, "removed");
  }

  opposing(team: string): Combatant[] {
    return this.combatants.filter((c) => c.team !== team);
  }

  private _handleCombatantEvent(ev: EngineEvent): void {
    if (ev.type === "downed") this.cancelCasts(String(ev.target_id ?? ""), "downed");
    this.onEvent(ev);
  }

  isCasting(id: string): boolean {
    return this.casts.some((c) => c.casterId === id);
  }

  cancelCasts(id: string, reason = "cancelled"): void {
    for (let i = this.casts.length - 1; i >= 0; i -= 1) {
      const entry = this.casts[i];
      if (entry && entry.casterId === id) {
        this.casts.splice(i, 1);
        this.onEvent({ type: "cast_cancelled", caster_id: id, ability_id: String(entry.ability.id ?? ""), ability_name: String(entry.ability.name ?? ""), reason });
      }
    }
  }

  /** Block ability definition for the held hero block (right mouse button). */
  blockAbilityDef(): Dict {
    return {
      id: "block",
      name: "Block",
      kind: "block",
      targeting: "self",
      durationSeconds: 0,
      blocksAttack: true,
      blocksJump: true,
      damageReduction: this.rules.blockDamageReduction,
      staminaPerSecond: this.rules.blockStaminaPerSecond,
      animation: "block",
      vfx: "block",
    };
  }

  /** Same rules as CombatEngine.set_block in GDScript. */
  setBlock(caster: Combatant | null, held: boolean): Dict {
    if (!caster) return { ok: false, reason: "no_caster", blocking: false };
    if (caster.isBlocking()) {
      if (!held) caster.stopBlock("released");
      return { ok: true, blocking: caster.isBlocking() };
    }
    if (!held) return { ok: true, blocking: false };
    if (!caster.isTargetable()) return { ok: false, reason: "downed", blocking: false };
    if (caster.isFrozen()) return { ok: false, reason: "frozen", blocking: false };
    if (caster.isStunned()) return { ok: false, reason: "stunned", blocking: false };
    if (this.isCasting(caster.id)) return { ok: false, reason: "casting", blocking: false };
    if (caster.stats.maxStamina() <= 0) return { ok: false, reason: "no_stamina", blocking: false };
    if (caster.stats.stamina < this.rules.blockMinStamina - 0.0001) return { ok: false, reason: "stamina", blocking: false };
    caster.startBlock(this.blockAbilityDef());
    return { ok: true, blocking: caster.isBlocking() };
  }

  /** Same rules as CombatEngine.try_dash in GDScript. */
  tryDash(caster: Combatant | null, aim: Dict = {}): Dict {
    if (!caster) return { ok: false, reason: "no_caster" };
    if (!caster.isTargetable()) return { ok: false, reason: "downed" };
    if (caster.isFrozen()) return { ok: false, reason: "frozen" };
    if (caster.isStunned()) return { ok: false, reason: "stunned" };
    if (caster.isBlocking()) return { ok: false, reason: "blocking" };
    if (this.isCasting(caster.id)) return { ok: false, reason: "casting" };
    if (caster.dashTimeLeft > 0) return { ok: false, reason: "dashing" };
    if (caster.dashCooldown > 0) return { ok: false, reason: "cooldown", remaining: Math.round(caster.dashCooldown * 100) / 100 };
    if (caster.stats.maxStamina() <= 0) return { ok: false, reason: "no_stamina" };
    if (caster.stats.stamina < this.rules.dashStaminaCost - 0.0001) return { ok: false, reason: "stamina" };
    const dir = (aim.dir ?? { x: caster.facing, y: 0 }) as Vec2;
    let dx = caster.facing < 0 ? -1 : 1;
    if (vLen2(dir) > 0.0001 && Math.abs(dir.x) > 0.01) dx = dir.x > 0 ? 1 : -1;
    caster.stats.stamina = Math.max(0, caster.stats.stamina - this.rules.dashStaminaCost);
    caster.staminaRegenDelay = this.rules.staminaRegenDelaySeconds;
    caster.dashDirX = dx;
    caster.dashTimeLeft = Math.max(0.02, this.rules.dashDurationSeconds);
    caster.dashSpeed = this.rules.dashDistance / Math.max(0.02, this.rules.dashDurationSeconds);
    caster.dashCooldown = this.rules.dashCooldownSeconds;
    caster.facing = dx;
    this.onEvent({
      type: "dash_started",
      caster_id: caster.id,
      team: caster.team,
      direction: { x: dx, y: 0 },
      distance: this.rules.dashDistance,
      duration: this.rules.dashDurationSeconds,
      stamina_cost: this.rules.dashStaminaCost,
      position: caster.center(),
    });
    return {
      ok: true,
      direction: { x: dx, y: 0 },
      distance: this.rules.dashDistance,
      duration: caster.dashTimeLeft,
      cooldown: this.rules.dashCooldownSeconds,
      staminaCost: this.rules.dashStaminaCost,
    };
  }

  effectiveCooldown(caster: Combatant | null, ability: Dict): number {
    const base = Number(ability.cooldownSeconds ?? 0);
    if (base <= 0) return 0;
    if (caster && ATTACK_COOLDOWN_KINDS.has(String(ability.kind ?? ""))) {
      return Math.max(this.rules.minAttackInterval, base / caster.stats.attackSpeedMultiplier());
    }
    return base;
  }

  private _castFailed(caster: Combatant, ability: Dict, reason: string, slot: string): Dict {
    this.onEvent({
      type: "cast_failed",
      caster_id: caster.id,
      ability_id: String(ability.id ?? ""),
      ability_name: String(ability.name ?? ""),
      slot,
      reason,
      position: caster.center(),
      remaining: reason === "cooldown" ? caster.cooldownOf(String(ability.id ?? "")) : 0,
    });
    const out: Dict = { ok: false, reason, abilityId: String(ability.id ?? "") };
    if (reason === "cooldown") out.remaining = caster.cooldownOf(String(ability.id ?? ""));
    return out;
  }

  tryCast(caster: Combatant | null, slot: string, aim: Dict = {}): Dict {
    if (!caster) return { ok: false, reason: "no_caster" };
    if (!caster.isTargetable()) return this._castFailed(caster, {}, "downed", slot);
    const ability = caster.abilityInSlot(slot);
    if (!ability || Object.keys(ability).length === 0) return this._castFailed(caster, {}, "no_ability", slot);
    const abilityId = String(ability.id ?? "");
    if (caster.isFrozen()) return this._castFailed(caster, ability, "frozen", slot);
    if (caster.isStunned()) return this._castFailed(caster, ability, "stunned", slot);
    if (caster.isBlocking()) return this._castFailed(caster, ability, "blocking", slot);
    if (this.isCasting(caster.id)) return this._castFailed(caster, ability, "casting", slot);
    const cooldownLeft = caster.cooldownOf(abilityId);
    if (cooldownLeft > 0) return this._castFailed(caster, ability, "cooldown", slot);
    const cost = Number(ability.manaCost ?? 0);
    if (cost > 0 && caster.stats.mana < cost - 0.0001) return this._castFailed(caster, ability, "mana", slot);
    if (cost > 0) caster.stats.mana = Math.max(0, caster.stats.mana - cost);

    const resolved = this._normalizeAim(caster, ability, { ...aim });
    resolved.source_id = caster.id;
    resolved.ability_id = abilityId;
    const castSeconds = Math.max(0, Number(ability.castSeconds ?? 0));
    if (castSeconds > 0) {
      const entry = { id: this.nextId, casterId: caster.id, ability: { ...ability }, aim: resolved, remaining: castSeconds, total: castSeconds };
      this.nextId += 1;
      this.casts.push(entry);
      this.onEvent({
        type: "cast_started",
        cast_id: entry.id,
        caster_id: caster.id,
        team: caster.team,
        ability_id: abilityId,
        ability_name: String(ability.name ?? ""),
        ability_kind: String(ability.kind ?? ""),
        color: abilityColor(ability),
        vfx: String(ability.vfx ?? ""),
        slot,
        cast_seconds: castSeconds,
        mana_cost: cost,
        target_id: String(resolved.target_id ?? ""),
        position: caster.center(),
      });
      return { ok: true, castId: entry.id, castSeconds, manaCost: cost, abilityId, targetId: String(resolved.target_id ?? "") };
    }
    const result = this._completeCast(caster, ability, resolved);
    return { ok: true, castId: 0, castSeconds: 0, manaCost: cost, abilityId, result };
  }

  private _normalizeAim(caster: Combatant, ability: Dict, aim: Dict): Dict {
    const out: Dict = { ...aim };
    const origin = caster.position;
    let dir: Vec2 = aim.dir ?? { x: caster.facing, y: -0.35 };
    if (vLen2(dir) < 0.0001) dir = { x: caster.facing, y: 0 };
    dir = vNorm(dir);
    out.dir = dir;
    const rangeMax = Number(ability.range ?? 0);
    const targeting = String(ability.targeting ?? "");
    if (targeting === "aimed_point" || targeting === "cursor_area") {
      const defPoint: Vec2 = aim.point ?? vAdd(origin, vScale(dir, rangeMax > 0 ? rangeMax : 200));
      let point: Vec2 = defPoint;
      if (rangeMax > 0) {
        const reach = vSub(point, origin);
        if (vLen(reach) > rangeMax) point = vAdd(origin, vScale(vNorm(reach), rangeMax));
      }
      out.point = point;
      if (Math.abs(dir.x) > 0.05) caster.facing = dir.x > 0 ? 1 : -1;
    } else if (targeting === "cursor_ally_or_self" || targeting === "cursor_ally") {
      const defCursor: Vec2 = aim.point ?? vAdd(origin, vScale(dir, rangeMax > 0 ? Math.min(rangeMax, 160) : 120));
      let cursor: Vec2 = defCursor;
      if (rangeMax > 0) {
        const reach = vSub(cursor, origin);
        if (vLen(reach) > rangeMax) cursor = vAdd(origin, vScale(vNorm(reach), rangeMax));
      }
      out.point = cursor;
      out.target_id = this._pickAlly(caster, cursor, Number(ability.radius ?? 70), rangeMax, String(aim.target_id ?? ""));
      if (Math.abs(dir.x) > 0.05) caster.facing = dir.x > 0 ? 1 : -1;
    } else if (targeting === "aimed_direction") {
      if (Math.abs(dir.x) > 0.05) caster.facing = dir.x > 0 ? 1 : -1;
    }
    return out;
  }

  private _pickAlly(caster: Combatant, cursor: Vec2, pickRadius: number, rangeMax: number, requestedId = ""): string {
    if (requestedId !== "") {
      const requested = this.byId.get(requestedId);
      if (requested && requested.team === caster.team && requested.isTargetable() && this._withinRange(caster, requested, rangeMax)) return requested.id;
    }
    let bestId = caster.id;
    let bestDist = pickRadius;
    for (const c of this.combatants) {
      if (c === caster || c.team !== caster.team || !c.isTargetable()) continue;
      if (!this._withinRange(caster, c, rangeMax)) continue;
      // Only heroes can be shielded/healed; skip ropes and containers (they are enemy team) and inactive players.
      const d = vDist(c.center(), cursor);
      if (d <= bestDist) {
        bestDist = d;
        bestId = c.id;
      }
    }
    return bestId;
  }

  private _withinRange(caster: Combatant, target: Combatant, rangeMax: number): boolean {
    if (rangeMax <= 0) return true;
    return vDist(caster.center(), target.center()) <= rangeMax + 0.5;
  }

  private _completeCast(caster: Combatant, ability: Dict, aim: Dict): Dict {
    const abilityId = String(ability.id ?? "");
    caster.cooldowns.set(abilityId, Math.max(0.001, this.effectiveCooldown(caster, ability)));
    const result = this._applyEffect(caster, ability, aim);
    this.onEvent({
      type: "cast_completed",
      caster_id: caster.id,
      team: caster.team,
      ability_id: abilityId,
      ability_name: String(ability.name ?? ""),
      ability_kind: String(ability.kind ?? ""),
      color: abilityColor(ability),
      vfx: String(ability.vfx ?? ""),
      position: caster.center(),
      aim_point: aim.point ?? caster.center(),
      target_id: String(aim.target_id ?? ""),
      result,
    });
    return result;
  }

  private _updateCasts(delta: number): void {
    for (let i = this.casts.length - 1; i >= 0; i -= 1) {
      const cast = this.casts[i];
      if (!cast) continue;
      const caster = this.byId.get(cast.casterId);
      const ability = cast.ability;
      if (!caster || !caster.isTargetable()) {
        this.casts.splice(i, 1);
        this.onEvent({ type: "cast_cancelled", caster_id: cast.casterId, ability_id: String(ability.id ?? ""), ability_name: String(ability.name ?? ""), reason: "downed" });
        continue;
      }
      if (caster.isFrozen() || caster.isStunned()) {
        this.casts.splice(i, 1);
        const cost = Number(ability.manaCost ?? 0);
        if (cost > 0) caster.stats.mana = Math.min(caster.stats.maxMana(), caster.stats.mana + cost);
        this.onEvent({ type: "cast_cancelled", caster_id: caster.id, ability_id: String(ability.id ?? ""), ability_name: String(ability.name ?? ""), reason: "interrupted" });
        continue;
      }
      cast.remaining -= delta;
      if (cast.remaining <= 0.000001) {
        this.casts.splice(i, 1);
        this._completeCast(caster, ability, cast.aim);
      }
    }
  }

  private _applyEffect(caster: Combatant, ability: Dict, aim: Dict): Dict {
    const kind = String(ability.kind ?? "");
    switch (kind) {
      case "projectile":
        return this._spawnProjectile(caster, ability, aim);
      case "melee_arc":
        return this._resolveMelee(caster, ability, aim);
      case "area_barrage":
        return this._spawnArea(caster, ability, aim);
      case "area_heal":
        return this._resolveAreaHeal(caster, ability, aim);
      case "shield":
        return this._resolveShield(caster, ability, aim);
      case "self_buff":
        return this._resolveSelfBuff(caster, ability);
      case "area_freeze":
        return this._resolveAreaFreeze(caster, ability, aim);
      case "aoe_self":
        return this._resolveAoeSelf(caster, ability);
      case "ally_buff":
        return this._resolveAllyBuff(caster, ability);
      case "block":
        caster.startBlock(ability);
        return { block: true, duration: Number(ability.durationSeconds ?? 0) };
      default:
        return { unsupported: kind };
    }
  }

  private _attackDir(caster: Combatant, aim: Dict): Vec2 {
    let dir: Vec2 = aim.dir ?? { x: caster.facing, y: 0 };
    if (vLen2(dir) < 0.0001) dir = { x: caster.facing, y: 0 };
    dir = vNorm(dir);
    if (Math.abs(dir.x) > 0.05) caster.facing = dir.x > 0 ? 1 : -1;
    return dir;
  }

  private _applyAbilityCc(caster: Combatant, ability: Dict, target: Combatant): void {
    const slowPercent = Number(ability.slowPercent ?? 0);
    const slowSeconds = Number(ability.slowDurationSeconds ?? 0);
    if (slowPercent > 0 && slowSeconds > 0) target.applySlow(slowPercent, slowSeconds, String(ability.id ?? "ability") + "_slow");
    const stun = Number(ability.stunSeconds ?? 0);
    if (stun > 0) target.applyStun(stun, caster.id);
  }

  private _resolveMelee(caster: Combatant, ability: Dict, aim: Dict): Dict {
    const dir = this._attackDir(caster, aim);
    const reach = Number(ability.range ?? 40);
    const halfArc = ((Number(ability.arcDegrees ?? 120) * 0.5) * Math.PI) / 180;
    const attackerStats = caster.stats.snapshot();
    const hits: Dict[] = [];
    const requested = String(aim.target_id ?? "");
    const reqTarget = requested !== "" ? this.byId.get(requested) : undefined;
    const targeted = Boolean(reqTarget && reqTarget.team !== caster.team);
    const targets = targeted && reqTarget ? [reqTarget] : this.opposing(caster.team);
    for (const target of targets) {
      if (!target || !target.isTargetable()) continue;
      const toTarget = vSub(target.center(), caster.center());
      const dist = vLen(toTarget);
      if (dist > reach + target.bodySize.x * 0.4) continue;
      if (!targeted && dist > 6 && dir.x * (toTarget.x / dist) + dir.y * (toTarget.y / dist) < Math.cos(halfArc) - 0.0001) continue;
      const knockDir = dist > 0.001 ? vScale(toTarget, 1 / dist) : dir;
      const info = target.takeDamage(attackerStats, ability, { knockback_dir: knockDir, source_id: caster.id });
      if (!info.ignored) {
        hits.push(info);
        this._applyAbilityCc(caster, ability, target);
      }
    }
    return {
      hits,
      hitCount: hits.length,
      direction: dir,
      origin: caster.center(),
      range: reach,
      arcDegrees: Number(ability.arcDegrees ?? 120),
      vfx: String(ability.vfx ?? ""),
      color: abilityColor(ability),
    };
  }

  private _resolveAreaHeal(caster: Combatant, ability: Dict, aim: Dict): Dict {
    const center: Vec2 = aim.point ?? caster.position;
    const radius = Number(ability.radius ?? 100);
    const amount = Number(ability.healing ?? 0);
    const healed: Dict[] = [];
    for (const c of this.combatants) {
      if (c.team !== caster.team || !c.isTargetable()) continue;
      if (c.isContainer || c.isRope) continue;
      if (vDist(c.center(), center) > radius + c.bodySize.x * 0.4) continue;
      const info = c.heal(amount, caster.id, String(ability.id ?? ""));
      if (!info.ignored) healed.push(info);
    }
    const ev = {
      area_id: 0,
      kind: "heal",
      owner_id: caster.id,
      ability_id: String(ability.id ?? ""),
      ability_name: String(ability.name ?? ""),
      position: center,
      radius,
      duration: 0.55,
      color: abilityColor(ability),
      healed_count: healed.length,
      affected: healed.map((h) => String(h.target_id ?? "")),
    };
    this.onEvent({ ...ev, type: "area_pulse" });
    return { position: center, radius, healed, healedCount: healed.length };
  }

  private _resolveAreaFreeze(caster: Combatant, ability: Dict, aim: Dict): Dict {
    const center: Vec2 = aim.point ?? caster.center();
    const radius = Number(ability.radius ?? 120);
    const freezeSeconds = Number(ability.freezeSeconds ?? 3);
    const attackerStats = caster.stats.snapshot();
    const affected: Dict[] = [];
    const hits: Dict[] = [];
    for (const c of this.opposing(caster.team)) {
      if (!c.isTargetable()) continue;
      if (vDist(c.center(), center) > radius + c.bodySize.x * 0.4) continue;
      const info = c.takeDamage(attackerStats, ability, { knockback_dir: { x: 0, y: 0 }, source_id: caster.id });
      if (info.ignored) continue;
      hits.push(info);
      if (!c.isTargetable()) {
        affected.push({ target_id: c.id, frozen: false, dead: true });
        continue;
      }
      if (c.isBoss) {
        c.applySlow(this.rules.bossFreezeSlowPercent, this.rules.bossFreezeSlowSeconds, "freeze_boss");
        affected.push({ target_id: c.id, frozen: false, slowed: true, slowPercent: this.rules.bossFreezeSlowPercent });
      } else if (c.applyFreeze(freezeSeconds)) {
        affected.push({ target_id: c.id, frozen: true, seconds: freezeSeconds });
      } else {
        this.onEvent({ type: "freeze_immune", target_id: c.id, position: c.center(), ability_id: String(ability.id ?? "") });
        affected.push({ target_id: c.id, frozen: false, immune: true });
      }
      this._applyAbilityCc(caster, ability, c);
    }
    const ev = {
      area_id: 0,
      kind: "freeze",
      owner_id: caster.id,
      ability_id: String(ability.id ?? ""),
      ability_name: String(ability.name ?? ""),
      position: center,
      radius,
      duration: 0.55,
      color: abilityColor(ability),
      affected,
      hits,
      hit_count: hits.length,
      freeze_seconds: freezeSeconds,
    };
    this.onEvent({ ...ev, type: "area_pulse" });
    return { position: center, radius, hits, affected };
  }

  private _resolveAoeSelf(caster: Combatant, ability: Dict): Dict {
    const center: Vec2 = { x: caster.position.x, y: caster.position.y - 2 };
    const radius = Number(ability.radius ?? 100);
    const attackerStats = caster.stats.snapshot();
    const hits: Dict[] = [];
    for (const c of this.opposing(caster.team)) {
      if (!c.isTargetable()) continue;
      if (Math.abs(c.position.x - caster.position.x) > radius + c.bodySize.x * 0.4) continue;
      const dir = { x: c.position.x - caster.position.x, y: 0 };
      const info = c.takeDamage(attackerStats, ability, { knockback_dir: dir, source_id: caster.id });
      if (!info.ignored) {
        hits.push(info);
        this._applyAbilityCc(caster, ability, c);
      }
    }
    const ev = {
      area_id: 0,
      kind: "damage",
      owner_id: caster.id,
      ability_id: String(ability.id ?? ""),
      ability_name: String(ability.name ?? ""),
      position: center,
      radius,
      duration: 0.5,
      color: abilityColor(ability),
      vfx: String(ability.vfx ?? ""),
      hit_count: hits.length,
      affected: hits.map((h) => String(h.target_id ?? "")),
    };
    this.onEvent({ ...ev, type: "area_pulse" });
    return { position: center, radius, hits, hitCount: hits.length };
  }

  private _resolveAllyBuff(caster: Combatant, ability: Dict): Dict {
    const radius = Number(ability.radius ?? 200);
    const def = buffDefFromAbility(ability);
    def.durationSeconds = Number(ability.durationSeconds ?? 5);
    const buffed: Dict[] = [];
    for (const c of this.combatants) {
      if (c === caster || c.team !== caster.team || !c.isTargetable() || !c.isAiEnemy) continue;
      if (Math.abs(c.position.x - caster.position.x) > radius) continue;
      const action = c.applyBuff(def, caster.id);
      if (action !== "ignored") buffed.push({ target_id: c.id, action, name: c.displayName });
    }
    const ev = {
      area_id: 0,
      kind: "rally",
      owner_id: caster.id,
      ability_id: String(ability.id ?? ""),
      ability_name: String(ability.name ?? ""),
      position: caster.center(),
      radius,
      duration: 0.6,
      color: abilityColor(ability),
      vfx: String(ability.vfx ?? ""),
      buffed,
      buffed_count: buffed.length,
    };
    this.onEvent({ ...ev, type: "area_pulse" });
    return { buff_id: String(def.id), duration: Number(def.durationSeconds), buffed, buffedCount: buffed.length };
  }

  private _resolveShield(caster: Combatant, ability: Dict, aim: Dict): Dict {
    let target = caster;
    const requested = String(aim.target_id ?? "");
    if (requested !== "" && requested !== caster.id) {
      const cand = this.byId.get(requested);
      if (cand && cand.team === caster.team && cand.isTargetable() && this._withinRange(caster, cand, Number(ability.range ?? 0))) target = cand;
    }
    const pool = Number(ability.shield ?? 0);
    const duration = Number(ability.durationSeconds ?? 5);
    target.addShield(pool, duration, caster.id, String(ability.name ?? "Shield"));
    return { target_id: target.id, shield: pool, duration };
  }

  private _resolveSelfBuff(caster: Combatant, ability: Dict): Dict {
    const def = buffDefFromAbility(ability);
    const action = caster.applyBuff(def, caster.id);
    return { buff_id: String(def.id), action, duration: Number(def.durationSeconds) };
  }

  private _spawnProjectile(caster: Combatant, ability: Dict, aim: Dict): Dict {
    let dir = this._attackDir(caster, aim);
    // The shot leaves the weapon (bow, staff, hand), not the body centre.
    const origin = caster.projectileOrigin(ability);
    const point = aim.point as Vec2 | undefined;
    if (point) {
      // Aim from the weapon to the cursor point so the shot still flies
      // through the point the player aimed at.
      const toX = point.x - origin.x;
      const toY = point.y - origin.y;
      const len2 = toX * toX + toY * toY;
      if (len2 > 4) {
        const l = Math.sqrt(len2);
        dir = { x: toX / l, y: toY / l };
        if (Math.abs(dir.x) > 0.05) caster.facing = dir.x > 0 ? 1 : -1;
      }
    }
    const p = new CombatProjectile(caster.stats.snapshot());
    p.id = this.nextId;
    this.nextId += 1;
    p.ownerId = caster.id;
    p.team = caster.team;
    p.ability = { ...ability };
    p.position = origin;
    p.direction = dir;
    p.speed = Math.max(1, Number(ability.projectileSpeed ?? 420));
    p.radius = Math.max(1, Number(ability.projectileRadius ?? 6));
    p.maxRange = Math.max(1, Number(ability.range ?? 480));
    p.splashRadius = Number(ability.splashRadius ?? 0);
    p.splashScale = Number(ability.splashDamageScale ?? 0);
    p.vfx = String(ability.vfx ?? "projectile");
    p.color = abilityColor(ability);
    this.projectiles.push(p);
    this.onEvent({
      type: "projectile_spawned",
      projectile_id: p.id,
      owner_id: caster.id,
      team: caster.team,
      ability_id: String(ability.id ?? ""),
      position: p.position,
      direction: dir,
      speed: p.speed,
      radius: p.radius,
      vfx: p.vfx,
      color: p.color,
    });
    return { projectile_id: p.id, direction: dir, speed: p.speed, range: p.maxRange };
  }

  private _splashAbility(ability: Dict): Dict {
    return {
      ...ability,
      damageScale: Number(ability.splashDamageScale ?? 0),
      baseDamage: 0,
      knockback: 0,
      slowPercent: 0,
      stunSeconds: 0,
    };
  }

  private _applyProjectileSplash(p: CombatProjectile, center: Vec2, excludeId: string): Dict[] {
    const hits: Dict[] = [];
    if (p.splashRadius <= 0) return hits;
    const splash = this._splashAbility(p.ability);
    for (const c of this.opposing(p.team)) {
      if (c.id === excludeId || !c.isTargetable()) continue;
      if (vDist(c.center(), center) > p.splashRadius + c.bodySize.x * 0.4) continue;
      const info = c.takeDamage(p.ownerStats, splash, { knockback_dir: vSub(c.center(), center), source_id: p.ownerId, ability_id: String(p.ability.id ?? "") });
      if (!info.ignored) {
        hits.push(info);
        this.onEvent({
          type: "projectile_hit",
          projectile_id: p.id,
          owner_id: p.ownerId,
          ability_id: String(p.ability.id ?? ""),
          target_id: c.id,
          damage: info,
          position: c.center(),
          splash: true,
          direction: p.direction,
        });
      }
    }
    this.onEvent({
      type: "area_pulse",
      area_id: 0,
      kind: "splash",
      owner_id: p.ownerId,
      ability_id: String(p.ability.id ?? ""),
      position: center,
      radius: p.splashRadius,
      duration: 0.3,
      color: p.color,
    });
    return hits;
  }

  private _applyProjectileCc(p: CombatProjectile, target: Combatant): void {
    const slowPercent = Number(p.ability.slowPercent ?? 0);
    const slowSeconds = Number(p.ability.slowDurationSeconds ?? 0);
    if (slowPercent > 0 && slowSeconds > 0) target.applySlow(slowPercent, slowSeconds, String(p.ability.id ?? "projectile") + "_slow");
    const stun = Number(p.ability.stunSeconds ?? 0);
    if (stun > 0) target.applyStun(stun, p.ownerId);
  }

  private _updateProjectiles(delta: number): void {
    for (let i = this.projectiles.length - 1; i >= 0; i -= 1) {
      const p = this.projectiles[i];
      if (!p) continue;
      if (p.alive) {
        const step = p.speed * delta;
        p.life += delta;
        let hitTarget: Combatant | null = null;
        const sampleCount = Math.max(1, Math.ceil(step / Math.max(5, p.radius)));
        const subStep = step / sampleCount;
        for (let s = 0; s < sampleCount; s += 1) {
          p.position.x += p.direction.x * subStep;
          p.position.y += p.direction.y * subStep;
          p.traveled += subStep;
          let best = Infinity;
          for (const c of this.combatants) {
            if (c.team === p.team || !c.isTargetable()) continue;
            const r = c.hurtboxRect();
            if (p.position.x >= r.x - p.radius && p.position.x <= r.x + r.w + p.radius && p.position.y >= r.y - p.radius && p.position.y <= r.y + r.h + p.radius) {
              const d = vDist2(p.position, c.center());
              if (d < best) {
                best = d;
                hitTarget = c;
              }
            }
          }
          if (hitTarget) break;
        }
        if (hitTarget) {
          const info = hitTarget.takeDamage(p.ownerStats, p.ability, { knockback_dir: p.direction, source_id: p.ownerId });
          if (!info.ignored) {
            this.onEvent({
              type: "projectile_hit",
              projectile_id: p.id,
              owner_id: p.ownerId,
              ability_id: String(p.ability.id ?? ""),
              target_id: hitTarget.id,
              damage: info,
              position: p.position,
              splash: false,
              direction: p.direction,
            });
            this._applyProjectileCc(p, hitTarget);
          }
          this._applyProjectileSplash(p, { ...p.position }, hitTarget.id);
          p.alive = false;
        } else if (p.traveled >= p.maxRange) {
          this._applyProjectileSplash(p, { ...p.position }, "");
          p.alive = false;
          this.onEvent({ type: "projectile_expired", projectile_id: p.id, owner_id: p.ownerId, ability_id: String(p.ability.id ?? ""), position: p.position, reason: "range" });
        } else if (p.position.x < this.bounds.x - 32 || p.position.x > this.bounds.x + this.bounds.w + 32) {
          p.alive = false;
          this.onEvent({ type: "projectile_expired", projectile_id: p.id, owner_id: p.ownerId, ability_id: String(p.ability.id ?? ""), position: p.position, reason: "bounds" });
        }
      }
      if (!p.alive) this.projectiles.splice(i, 1);
    }
  }

  private _spawnArea(caster: Combatant, ability: Dict, aim: Dict): Dict {
    const center: Vec2 = aim.point ?? caster.center();
    const ticks = Math.max(1, Math.trunc(Number(ability.ticks ?? 5)));
    const duration = Math.max(0.1, Number(ability.durationSeconds ?? 1));
    let interval = Number(ability.tickIntervalSeconds ?? duration / ticks);
    if (interval <= 0) interval = duration / ticks;
    const a: AreaState = {
      id: this.nextId,
      ownerId: caster.id,
      team: caster.team,
      ability: { ...ability },
      ownerStats: caster.stats.snapshot(),
      position: center,
      radius: Number(ability.radius ?? 120),
      remaining: duration,
      duration,
      tickInterval: interval,
      timer: interval,
      ticksTotal: ticks,
      ticksLeft: ticks,
      ticksDone: 0,
      vfx: String(ability.vfx ?? "area"),
      color: abilityColor(ability),
    };
    this.nextId += 1;
    this.areas.push(a);
    this.onEvent({
      type: "area_spawned",
      area_id: a.id,
      owner_id: caster.id,
      ability_id: String(ability.id ?? ""),
      ability_name: String(ability.name ?? ""),
      position: center,
      radius: a.radius,
      duration,
      ticks,
      tick_interval: interval,
      vfx: a.vfx,
      color: a.color,
    });
    return { area_id: a.id, position: center, radius: a.radius, duration, ticks };
  }

  private _damageAreaTick(a: AreaState): void {
    const ability = a.ability;
    const origin = a.position;
    const hits: Dict[] = [];
    for (const c of this.opposing(a.team)) {
      if (!c.isTargetable()) continue;
      if (vDist(c.center(), origin) > a.radius + c.bodySize.x * 0.4) continue;
      const info = c.takeDamage(a.ownerStats, ability, { knockback_dir: { x: 0, y: 0 }, source_id: a.ownerId });
      if (!info.ignored) {
        hits.push(info);
        const slowPercent = Number(ability.slowPercent ?? 0);
        const slowSeconds = Number(ability.slowDurationSeconds ?? 0);
        if (slowPercent > 0 && slowSeconds > 0) c.applySlow(slowPercent, slowSeconds, String(ability.id ?? "area") + "_slow");
      }
    }
    this.onEvent({
      type: "area_tick",
      area_id: a.id,
      owner_id: a.ownerId,
      ability_id: String(ability.id ?? ""),
      position: origin,
      radius: a.radius,
      tick: a.ticksDone,
      ticks: a.ticksTotal,
      hits,
      hitCount: hits.length,
    });
  }

  private _updateAreas(delta: number): void {
    for (let i = this.areas.length - 1; i >= 0; i -= 1) {
      const a = this.areas[i];
      if (!a) continue;
      a.remaining -= delta;
      a.timer -= delta;
      let guard = 0;
      while (a.timer <= 0.0000001 && a.ticksLeft > 0 && guard < 16) {
        guard += 1;
        a.timer += a.tickInterval;
        a.ticksLeft -= 1;
        a.ticksDone += 1;
        this._damageAreaTick(a);
      }
      if (a.remaining <= 0.0000001 || a.ticksLeft <= 0) {
        this.areas.splice(i, 1);
        this.onEvent({
          type: "area_expired",
          area_id: a.id,
          owner_id: a.ownerId,
          ability_id: String(a.ability.id ?? ""),
          position: a.position,
          radius: a.radius,
          reason: "expired",
        });
      }
    }
  }

  /** Same movement rules as CombatEngine.apply_movement in GDScript. */
  applyMovement(c: Combatant | null, delta: number, axis: number, jump = false, sprint = false, crouch = false): void {
    if (!c || !c.isTargetable()) return;
    let canMove = true;
    if (c.isFrozen() || c.isStunned()) canMove = false;
    if (c.isBlocking() && c.blocksAttack()) canMove = false;
    // Dash (Shift): a fixed-speed burst in the dash direction. Steering, jump
    // and gravity wait until the burst ends.
    const dashTerrain = this.terrain;
    if (c.dashTimeLeft > 0 && canMove) {
      // Clamp the step to the remaining dash time so the total travel is exact.
      const dashStep = Math.min(delta, c.dashTimeLeft);
      c.dashTimeLeft = Math.max(0, c.dashTimeLeft - delta);
      let dashX = c.position.x + c.dashDirX * c.dashSpeed * dashStep;
      if (dashTerrain) dashX = dashTerrain.blockX(c.position.x, dashX, c.position.y, c.bodySize.x * 0.5, c.onGround);
      c.position.x = dashX;
      if (c.onGround && dashTerrain) {
        const dashFloor = dashTerrain.walkFloor(c.position.x, c.position.y);
        if (Number.isNaN(dashFloor)) {
          c.onGround = false;
          c.jumpVelocity = 0;
          c.dropIgnoreY = TERRAIN_NO_IGNORE;
          const dashBelow = dashTerrain.floorBelow(c.position.x, c.position.y);
          if (!Number.isNaN(dashBelow)) c.groundY = dashBelow;
        } else {
          c.position.y = dashFloor;
          c.groundY = dashFloor;
          c.dropIgnoreY = TERRAIN_NO_IGNORE;
        }
      }
      return;
    }
    if (Math.abs(axis) < 0.01) axis = 0;
    // Crouch (hold S): the hero stands still while crouched.
    if (crouch) axis = 0;
    const terrain = this.terrain;
    const prevXBeforeMove = c.position.x;
    if (canMove) {
      if (axis > 0) c.facing = 1;
      else if (axis < 0) c.facing = -1;
      let speed = c.stats.moveSpeed();
      if (sprint) speed *= this.sprintMultiplier;
      if (axis !== 0) {
        const oldX = c.position.x;
        let newX = oldX + axis * speed * delta;
        if (terrain) newX = terrain.blockX(oldX, newX, c.position.y, c.bodySize.x * 0.5, c.onGround);
        c.position.x = newX;
      }
    }
    if (jump && c.onGround && canMove && c.stats.moveSpeed() > 0) {
      if (!(c.isBlocking() && c.blocksJump())) {
        let dropped = false;
        if (crouch && terrain) {
          const dropY = terrain.dropFloor(c.position.x, c.position.y);
          if (!Number.isNaN(dropY)) {
            // Crouch + Jump: drop through the one-way deck to the floor below.
            c.onGround = false;
            c.jumpVelocity = 0;
            c.dropIgnoreY = c.groundY;
            c.groundY = dropY;
            dropped = true;
          }
        }
        if (!dropped) {
          c.jumpVelocity = -this.jumpSpeed;
          c.onGround = false;
          c.dropIgnoreY = TERRAIN_NO_IGNORE;
        }
      }
    }
    if (!c.onGround || c.jumpVelocity !== 0) {
      const prevY = c.position.y;
      // Velocity Verlet: the jump apex (45.4 px) is the same at 30 Hz (server) and
      // 60 Hz (client). Semi-implicit Euler gave 40.0 px at 30 Hz and 42.7 px at
      // 60 Hz, so a 40 px solid was impassable in the authoritative simulation.
      c.jumpVelocity += this.gravity * delta * 0.5;
      c.position.y += c.jumpVelocity * delta;
      c.jumpVelocity += this.gravity * delta * 0.5;
      if (!terrain) {
        if (c.position.y >= c.groundY) {
          c.position.y = c.groundY;
          c.jumpVelocity = 0;
          c.onGround = true;
        }
      } else if (c.jumpVelocity > 0) {
        let land = terrain.landFloor(c.position.x, prevY, c.position.y, c.dropIgnoreY);
        if (Number.isNaN(land)) {
          // Low sweep over the low end of a stair ramp: land on the ramp
          // instead of passing into the wedge under the stairs.
          land = terrain.rampLand(c.position.x, prevXBeforeMove, prevY, c.position.y, c.dropIgnoreY);
        }
        if (!Number.isNaN(land)) {
          c.position.y = land;
          c.jumpVelocity = 0;
          c.onGround = true;
          c.groundY = land;
          c.dropIgnoreY = TERRAIN_NO_IGNORE;
        } else {
          const below = terrain.floorBelow(c.position.x, prevY);
          if (!Number.isNaN(below)) c.groundY = below;
        }
      } else {
        const belowUp = terrain.floorBelow(c.position.x, prevY);
        if (!Number.isNaN(belowUp)) c.groundY = belowUp;
      }
    } else if (c.onGround && terrain) {
      // Walking: follow stairs and small steps, or start falling off an edge.
      const floorY = terrain.walkFloor(c.position.x, c.position.y);
      if (Number.isNaN(floorY)) {
        c.onGround = false;
        c.jumpVelocity = 0;
        c.dropIgnoreY = TERRAIN_NO_IGNORE;
        const belowEdge = terrain.floorBelow(c.position.x, c.position.y);
        if (!Number.isNaN(belowEdge)) c.groundY = belowEdge;
      } else {
        c.position.y = floorY;
        c.groundY = floorY;
        c.dropIgnoreY = TERRAIN_NO_IGNORE;
      }
    }
  }

  /**
   * Vertical hop physics for AI actors (enemies): the same Velocity Verlet gravity
   * and landing rules as the hero in applyMovement. Called every step while the
   * actor is airborne (see updateAI).
   */
  stepActorVertical(c: Combatant, delta: number): void {
    if (delta <= 0 || (c.onGround && c.jumpVelocity === 0)) return;
    const terrain = this.terrain;
    const prevY = c.position.y;
    c.jumpVelocity += this.gravity * delta * 0.5;
    c.position.y += c.jumpVelocity * delta;
    c.jumpVelocity += this.gravity * delta * 0.5;
    if (!terrain) {
      if (c.position.y >= c.groundY) {
        c.position.y = c.groundY;
        c.jumpVelocity = 0;
        c.onGround = true;
      }
      return;
    }
    if (c.jumpVelocity > 0) {
      let land = terrain.landFloor(c.position.x, prevY, c.position.y, c.dropIgnoreY);
      if (Number.isNaN(land)) land = terrain.rampLand(c.position.x, c.position.x, prevY, c.position.y, c.dropIgnoreY);
      if (!Number.isNaN(land)) {
        c.position.y = land;
        c.jumpVelocity = 0;
        c.onGround = true;
        c.groundY = land;
        c.dropIgnoreY = TERRAIN_NO_IGNORE;
      } else {
        const below = terrain.floorBelow(c.position.x, prevY);
        if (!Number.isNaN(below)) c.groundY = below;
      }
    } else {
      const belowUp = terrain.floorBelow(c.position.x, prevY);
      if (!Number.isNaN(belowUp)) c.groundY = belowUp;
    }
  }

  /**
   * Moves an AI actor horizontally with terrain blocking and settles it on the floor.
   * It does not jump by itself: the AI hops over solid obstacles by setting
   * jumpVelocity before it walks (see move in ai.ts).
   */
  moveActorX(c: Combatant, newX: number): void {
    if (this.terrain) newX = this.terrain.blockX(c.position.x, newX, c.position.y, c.bodySize.x * 0.5, c.onGround);
    c.position.x = newX;
    this.clampToBounds(c);
    if (this.terrain && c.onGround) {
      let floorY = this.terrain.walkFloor(c.position.x, c.position.y);
      if (Number.isNaN(floorY)) floorY = this.terrain.floorBelow(c.position.x, c.position.y);
      if (!Number.isNaN(floorY)) {
        c.position.y = floorY;
        c.groundY = floorY;
      }
    }
  }

  clampToBounds(c: Combatant): void {
    const halfW = c.bodySize.x * 0.5;
    if (c.position.x < this.bounds.x + halfW) {
      c.position.x = this.bounds.x + halfW;
      if (c.knockbackVelocity.x < 0) c.knockbackVelocity.x = 0;
    } else if (c.position.x > this.bounds.x + this.bounds.w - halfW) {
      c.position.x = this.bounds.x + this.bounds.w - halfW;
      if (c.knockbackVelocity.x > 0) c.knockbackVelocity.x = 0;
    }
    if (this.terrain === null && c.onGround && c.position.y > c.groundY) c.position.y = c.groundY;
  }

  update(delta: number): void {
    if (delta <= 0) return;
    for (const c of [...this.combatants]) {
      c.update(delta);
      this.clampToBounds(c);
    }
    this._updateCasts(delta);
    this._updateAreas(delta);
    this._updateProjectiles(delta);
  }
}
