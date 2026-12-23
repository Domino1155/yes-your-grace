/**
 * Realmbreakers - CPU companions for empty co-op party slots (Phase 10).
 *
 * A CPU companion is a normal player in the authoritative MissionSim. The
 * server drives it with the same 30 Hz inputs a real client sends, so the
 * simulation rules stay the single source of truth: movement, attacks,
 * abilities, potions, revives, civilian rescues, loot and win checks use the
 * same code paths as human players.
 *
 * The brain is the proven co-op bot logic from tools/coop_bot.mjs (the driver
 * that cleared the full Mission 1 over WebSocket): revive downed teammates
 * (potion revive or hold Revive), focus dangerous enemies, kite and raise the
 * guard against arrows, heal allies as the Healer, explore objectives up to
 * the next wave trigger, and hop over terrain when stuck.
 *
 * Companions stay with the human party: they may stand up to LEASH_LEAD px
 * ahead of the nearest living human, never cross the trigger line of a wave
 * that has not spawned yet, and walk back when they are left ahead. Reviving a
 * downed teammate still takes priority over the leash.
 */

import type { Dict } from "./combat.js";
import type { MissionInput, MissionSim, MissionPlayer } from "./mission.js";

const MELEE = new Set(["templar", "berserker"]);
const WANT: Record<string, { min: number; max: number }> = {
  archer: { min: 170, max: 290 },
  mage: { min: 165, max: 280 },
  healer: { min: 130, max: 220 },
  templar: { min: 36, max: 64 },
  berserker: { min: 36, max: 64 },
};
const DEFAULT_WANT = { min: 170, max: 290 };
/** How far ahead of the nearest human a companion may stand. */
const LEASH_LEAD = 80;
/** How far past the forward limit a companion must be before it walks back. */
const LEASH_BACK = 40;
/** How far a human may get ahead of a companion before it catches up while exploring. */
const FOLLOW_GAP = 130;
/** Gap kept from the trigger line of a wave that has not spawned yet. */
const TRIGGER_MARGIN = 6;

interface CompanionProfile {
  id: string;
  melee: boolean;
  primary: Dict;
  ability: Dict;
  primaryId: string;
  abilityId: string;
  want: { min: number; max: number };
}

interface WaveInfo {
  id: string;
  triggerX: number;
  minSpawnX: number;
  maxSpawnX: number;
}

interface PlayerObs {
  id: string;
  x: number;
  y: number;
  hp: number;
  maxHp: number;
  mana: number;
  maxMana: number;
  potions: number;
  downed: boolean;
  connected: boolean;
  /** True for a CPU companion seat (not a human player). */
  cpu: boolean;
  facing: number;
  cooldowns: Record<string, number>;
  casting: boolean;
  moveSpeed: number;
  stamina: number;
  maxStamina: number;
}

interface EnemyObs {
  id: string;
  enemyId: string;
  x: number;
  y: number;
  aimX: number;
  aimY: number;
  hp: number;
  alive: boolean;
  state: string;
  pendingAttack: boolean;
  pendingKind: string;
}

interface CivObs {
  id: string;
  x: number;
  y: number;
  phase: string;
  ropeHp: number;
  ropeX: number;
  ropeY: number;
}

interface ContainerObs {
  id: string;
  x: number;
  y: number;
  opened: boolean;
  openMethod: string;
  aimX: number;
  aimY: number;
}

interface WaveObs {
  id: string;
  spawned: boolean;
  cleared: boolean;
}

interface ProjectileObs {
  team: string;
  x: number;
  y: number;
  dirX: number;
  dirY: number;
}

interface CompanionObs {
  me: PlayerObs;
  mates: PlayerObs[];
  enemies: EnemyObs[];
  civilians: CivObs[];
  containers: ContainerObs[];
  waves: WaveObs[];
  projectiles: ProjectileObs[];
}

/** True while the enemy is winding up a heavy attack (slam, cleave, whirl, charge). */
function heavyWindup(e: EnemyObs): boolean {
  if (e.state !== "windup" && !e.pendingAttack) return false;
  const k = e.pendingKind.toLowerCase();
  if (e.enemyId === "bandit_brute" || e.enemyId === "rusk") return true;
  return k.includes("charge") || k.includes("slam") || k.includes("whirl") || k.includes("cleave") || k.includes("smash") || k === "aoe_self";
}

function nearestEnemy(enemies: EnemyObs[], x: number): EnemyObs | null {
  let n: EnemyObs | null = null;
  let nd = Number.POSITIVE_INFINITY;
  for (const q of enemies) {
    const d = Math.abs(q.x - x);
    if (d < nd) {
      nd = d;
      n = q;
    }
  }
  return n;
}

export class CompanionController {
  readonly id: string;
  readonly heroId: string;
  private readonly sim: MissionSim;
  private readonly prof: CompanionProfile;
  private readonly dt: number;
  private readonly waves = new Map<string, WaveInfo>();
  private seq = 0;
  private lastX = 0;
  private stillT = 0;
  private stuckTicks = 0;
  private unstickT = 0;
  private unstickPhase = 0;
  private unstickDir = 0;
  private potionLock = 0;

  constructor(sim: MissionSim, id: string, heroId: string) {
    this.sim = sim;
    this.id = id;
    this.heroId = heroId;
    this.dt = 1 / Math.max(1, sim.tickRate);
    const hero = sim.heroDefs.get(heroId);
    if (!hero) throw new Error(`Unknown hero "${heroId}"`);
    const abilities = Array.isArray(hero.abilities) ? (hero.abilities as Dict[]) : [];
    const primary = abilities.find((a) => a.inputSlot === "primary") ?? {};
    const ability = abilities.find((a) => a.inputSlot === "ability1") ?? {};
    this.prof = {
      id: heroId,
      melee: MELEE.has(heroId),
      primary,
      ability,
      primaryId: String(primary.id ?? ""),
      abilityId: String(ability.id ?? ""),
      want: WANT[heroId] ?? DEFAULT_WANT,
    };
    for (const w of sim.encounter.waves) {
      const spawns = Array.isArray(w.spawns) ? (w.spawns as Dict[]) : [];
      const xs = spawns.map((s) => Number(s.x ?? 0));
      const triggerX = Number(w.triggerX ?? 0);
      this.waves.set(w.id, {
        id: w.id,
        triggerX,
        minSpawnX: xs.length > 0 ? Math.min(...xs) : triggerX,
        maxSpawnX: xs.length > 0 ? Math.max(...xs) : triggerX,
      });
    }
    this.lastX = sim.players.get(id)?.c.position.x ?? 0;
  }

  /** Next 30 Hz input for this companion, computed from the authoritative simulation. */
  nextInput(): MissionInput {
    const p = this.sim.players.get(this.id);
    const c = p?.c;
    this.seq += 1;
    const cmd: MissionInput = {
      seq: this.seq,
      move: 0,
      aimX: c ? c.position.x + (c.facing || 1) * 120 : 0,
      aimY: c ? c.position.y - 30 : 300,
      jump: false,
      primary: false,
      ability: false,
      potion: false,
      interact: false,
      revive: false,
      crouch: false,
      block: false,
      dash: false,
    };
    if (!p || !c || !p.connected) return cmd;
    this.potionLock = Math.max(0, this.potionLock - this.dt);
    if (c.downed) {
      this.stillT = 0;
      this.stuckTicks = 0;
      return cmd;
    }

    // Stuck recovery: step back with a hop, then hop forward over the obstacle.
    if (this.unstickT > 0) {
      this.unstickT -= this.dt;
      if (this.unstickT <= 0 && this.unstickPhase === 1) {
        this.unstickPhase = 2;
        this.unstickT = 0.9;
      } else if (this.unstickT <= 0) {
        this.unstickPhase = 0;
      }
      cmd.move = this.unstickPhase === 1 ? -this.unstickDir : this.unstickDir;
      cmd.jump = true;
      return cmd;
    }

    const obs = this.observe(p);
    const me = obs.me;
    const mates = obs.mates;
    const enemies = obs.enemies.filter((e) => e.alive && e.hp > 0);

    // Downed teammate: go and revive (potion revive when close, or hold Revive when it is safe).
    // Shoot the nearest enemy on the way. With no potion and enemies around, fight first.
    const downed = mates.find((m) => m.downed);
    if (downed) {
      const dxm = downed.x - me.x;
      const safeToRevive = !enemies.some((e) => Math.abs(e.x - me.x) < 135 || Math.abs(e.x - downed.x) < 125);
      const canReach = Math.abs(dxm) <= 260 || !enemies.some((e) => Math.abs(e.x - me.x) < 170);
      if ((me.potions > 0 && canReach) || safeToRevive) {
        if (Math.abs(dxm) > 55) {
          cmd.move = Math.sign(dxm);
          const near = nearestEnemy(enemies, me.x);
          if (near) {
            const d = Math.abs(near.x - me.x);
            const range = Number(this.prof.primary.range ?? 100) * 0.9;
            if (d <= (this.prof.melee ? 70 : range) && !me.casting && Number(me.cooldowns[this.prof.primaryId] ?? 0) <= 0) {
              cmd.aimX = near.aimX;
              cmd.aimY = near.aimY;
              cmd.primary = true;
            }
          }
          this.trackStuck(me, cmd);
          return cmd;
        }
        if (me.potions > 0) {
          cmd.potion = true;
          this.potionLock = 1.0;
          return cmd;
        }
        if (safeToRevive) {
          cmd.revive = true;
          return cmd;
        }
      }
    }

    // Stay with the party: the nearest living human (or the nearest human when all are downed) sets the pace.
    const human = this.nearestHuman(me, mates);
    const limit = human ? this.forwardLimit(obs, human) : Number.POSITIVE_INFINITY;
    if (enemies.length > 0) this.combat(cmd, me, mates, enemies, obs, downed ? downed.x : null);
    else this.explore(cmd, me, obs, human);
    if (human) this.stayNear(cmd, me, limit);
    this.trackStuck(me, cmd);
    return cmd;
  }

  // -------------------------------------------------------------------------
  // Party leash
  // -------------------------------------------------------------------------

  /** The nearest human teammate; a living human is preferred over a downed one. */
  private nearestHuman(me: PlayerObs, mates: PlayerObs[]): PlayerObs | null {
    const humans = mates.filter((m) => !m.cpu);
    if (humans.length === 0) return null;
    const living = humans.filter((m) => !m.downed);
    const pool = living.length > 0 ? living : humans;
    let best: PlayerObs | null = null;
    let bd = Number.POSITIVE_INFINITY;
    for (const m of pool) {
      const d = Math.abs(m.x - me.x);
      if (d < bd) {
        bd = d;
        best = m;
      }
    }
    return best;
  }

  /**
   * Rightmost x a companion may walk to: just ahead of the nearest human and
   * never past the trigger line of a wave that has not spawned yet (a wave
   * arms when any hero, companion or human, reaches triggerX).
   */
  private forwardLimit(obs: CompanionObs, human: PlayerObs): number {
    let limit = human.x + LEASH_LEAD;
    for (const w of obs.waves) {
      if (w.spawned) continue;
      const info = this.waves.get(w.id);
      if (info && info.triggerX - TRIGGER_MARGIN < limit) limit = info.triggerX - TRIGGER_MARGIN;
    }
    return limit;
  }

  /** Waits at the forward limit for the human, and walks back when left ahead of the party. */
  private stayNear(cmd: MissionInput, me: PlayerObs, limit: number): void {
    if (me.x > limit + LEASH_BACK) cmd.move = -1;
    else if (me.x >= limit && cmd.move > 0) cmd.move = 0;
  }

  // -------------------------------------------------------------------------
  // Observation: read the authoritative sim state
  // -------------------------------------------------------------------------

  private observe(self: MissionPlayer): CompanionObs {
    const sim = this.sim;
    const players: PlayerObs[] = [];
    for (const id of sim.playerOrder) {
      const p = sim.players.get(id);
      if (!p) continue;
      const c = p.c;
      const cooldowns: Record<string, number> = {};
      if (id === this.id) {
        cooldowns[this.prof.primaryId] = Number(c.cooldownOf(this.prof.primaryId) ?? 0);
        cooldowns[this.prof.abilityId] = Number(c.cooldownOf(this.prof.abilityId) ?? 0);
      }
      players.push({
        id,
        x: c.position.x,
        y: c.position.y,
        hp: c.stats.hp,
        maxHp: c.stats.maxHp(),
        mana: c.stats.mana,
        maxMana: c.stats.maxMana(),
        potions: c.potions,
        downed: Boolean(c.downed),
        connected: Boolean(p.connected),
        cpu: Boolean(p.cpu),
        facing: c.facing,
        cooldowns,
        casting: sim.engine.isCasting(id),
        moveSpeed: c.stats.moveSpeed(),
        stamina: c.stats.stamina,
        maxStamina: c.stats.maxStamina(),
      });
    }
    const enemies: EnemyObs[] = [];
    for (const st of sim.enemies) {
      const ec = st.c;
      const ctr = ec.center();
      const attack = st.attack && typeof st.attack === "object" ? (st.attack as Dict) : {};
      enemies.push({
        id: st.id,
        enemyId: String(st.enemyId),
        x: ec.position.x,
        y: ec.position.y,
        aimX: ctr.x,
        aimY: ctr.y,
        hp: ec.stats.hp,
        alive: ec.alive && st.state !== "dead",
        state: String(st.state ?? ""),
        pendingAttack: st.state === "windup",
        pendingKind: `${String(attack.kind ?? "")} ${String(attack.id ?? "")}`,
      });
    }
    const civilians: CivObs[] = [];
    for (const rec of sim.civilians.civilians) {
      const rope = rec.rope as unknown as { stats?: { hp?: number }; center?: () => { x: number; y: number } } | null;
      const rc = rope && typeof rope.center === "function" ? rope.center() : { x: rec.x, y: rec.y - 26 };
      civilians.push({
        id: rec.id,
        x: rec.x,
        y: rec.y,
        phase: String(rec.phase ?? ""),
        ropeHp: rope && rope.stats ? Number(rope.stats.hp ?? 0) : 0,
        ropeX: rc.x,
        ropeY: rc.y,
      });
    }
    const containers: ContainerObs[] = [];
    for (const cid of sim.containerOrder) {
      const k = sim.containers.get(cid);
      if (!k) continue;
      const kc = k.c as unknown as { center?: () => { x: number; y: number }; alive?: boolean };
      const ctr = kc && typeof kc.center === "function" ? kc.center() : { x: k.x, y: k.y - 16 };
      containers.push({
        id: k.id,
        x: k.x,
        y: k.y,
        opened: Boolean(k.opened) || Boolean(k.c && !k.c.alive),
        openMethod: String(k.def?.openMethod ?? "attack"),
        aimX: ctr.x,
        aimY: ctr.y,
      });
    }
    const waves: WaveObs[] = sim.waves.map((w) => ({ id: w.id, spawned: Boolean(w.spawned), cleared: Boolean(w.cleared) }));
    const projectiles: ProjectileObs[] = [];
    for (const pr of sim.engine.projectiles) {
      if (!pr.alive) continue;
      projectiles.push({
        team: String(pr.team ?? ""),
        x: Number(pr.position?.x ?? 0),
        y: Number(pr.position?.y ?? 0),
        dirX: Number(pr.direction?.x ?? 1),
        dirY: Number(pr.direction?.y ?? 0),
      });
    }
    const mates = players.filter((m) => m.id !== this.id && m.connected);
    const me = players.find((m) => m.id === self.id) ?? players[0];
    if (!me) {
      // Should not happen (self is in playerOrder); a safe idle observation.
      const idle: PlayerObs = {
        id: self.id, x: self.c.position.x, y: self.c.position.y, hp: self.c.stats.hp, maxHp: self.c.stats.maxHp(),
        mana: self.c.stats.mana, maxMana: self.c.stats.maxMana(), potions: self.c.potions, downed: Boolean(self.c.downed),
        connected: Boolean(self.connected), cpu: Boolean(self.cpu), facing: self.c.facing, cooldowns: {}, casting: false, moveSpeed: self.c.stats.moveSpeed(),
        stamina: self.c.stats.stamina, maxStamina: self.c.stats.maxStamina(),
      };
      return { me: idle, mates, enemies, civilians, containers, waves, projectiles };
    }
    return { me, mates, enemies, civilians, containers, waves, projectiles };
  }

  /** Line the party must not cross while enemies are alive: the next section's wave trigger. */
  private advanceLimit(obs: CompanionObs): number {
    let limit = Number.POSITIVE_INFINITY;
    for (const w of obs.waves) {
      if (w.spawned) continue;
      const info = this.waves.get(w.id);
      if (!info) continue;
      const sameSectionSpawned = obs.waves.some((s) => {
        if (!s.spawned) return false;
        const other = this.waves.get(s.id);
        return Boolean(other) && Math.abs((other as WaveInfo).triggerX - info.triggerX) < 1;
      });
      if (!sameSectionSpawned) limit = Math.min(limit, info.triggerX);
    }
    return limit;
  }

  // -------------------------------------------------------------------------
  // Combat
  // -------------------------------------------------------------------------

  private combat(cmd: MissionInput, me: PlayerObs, mates: PlayerObs[], enemies: EnemyObs[], obs: CompanionObs, protectX: number | null): void {
    const prof = this.prof;
    const limitX = this.advanceLimit(obs);

    // Focus fire: prefer the weakest and most dangerous enemy in the local fight.
    // Enemies farther away than 340 px are ignored while closer ones are alive.
    let partyX = me.x;
    if (mates.length > 0) {
      let sx = me.x;
      for (const m of mates) if (!m.downed) sx += m.x;
      partyX = sx / (mates.length + 1);
    }
    const local = enemies.filter((e) => Math.abs(e.x - me.x) <= 340);
    const pool = local.length > 0 ? local : enemies;
    let target: EnemyObs = pool[0] as EnemyObs;
    let best = Number.POSITIVE_INFINITY;
    for (const e of pool) {
      let score = e.hp + Math.abs(e.x - partyX) * 0.05 + Math.abs(e.x - me.x) * 0.25;
      if (protectX !== null) score += Math.abs(e.x - protectX) * 0.25;
      // Dangerous enemies die first: archers (free shots), commanders (rally), brutes.
      if (e.enemyId === "bandit_archer") score -= 110;
      else if (e.enemyId === "bandit_commander") score -= 60;
      else if (e.enemyId === "bandit_brute") score -= 25;
      if (score < best) {
        best = score;
        target = e;
      }
    }

    // Ranged heroes raise the guard (70% less damage) when an enemy shot is about to land.
    if (!prof.melee) {
      const incoming = obs.projectiles.some((pr) => {
        if (pr.team === "hero") return false;
        const gap = me.x - pr.x;
        if (Math.abs(gap) > 110 || Math.abs(gap) < 6) return false;
        const toward = Math.sign(gap) === Math.sign(pr.dirX || 1);
        return toward && Math.abs(pr.dirY || 0) < 0.4 && Math.abs(pr.y - (me.y - 30)) < 70;
      });
      if (incoming) {
        cmd.block = true;
        cmd.move = 0;
        cmd.aimX = target.aimX;
        cmd.aimY = target.aimY;
        return;
      }
    }

    // Attack what is in reach: the focus target when possible, else the nearest enemy in range.
    // (A melee hero must hit the bandit in front of him, not chase an archer far away.)
    const primaryRange = Number(prof.primary.range ?? 100) * 0.92;
    const reach = prof.melee ? Math.max(primaryRange, 40) : prof.id === "healer" ? 265 : 600;
    let engage: EnemyObs | null = null;
    let engageScore = Number.POSITIVE_INFINITY;
    for (const e of enemies) {
      const d = Math.abs(e.x - me.x);
      if (d > reach) continue;
      const score = (e === target ? -1000 : 0) + d;
      if (score < engageScore) {
        engageScore = score;
        engage = e;
      }
    }
    const nav = engage ?? target;
    const dx = nav.x - me.x;
    const adx = Math.abs(dx);
    const dir = dx >= 0 ? 1 : -1;
    const nearest = nearestEnemy(enemies, me.x);
    const nearestD = nearest ? Math.abs(nearest.x - me.x) : Number.POSITIVE_INFINITY;
    // Any nearby enemy winding up a heavy attack: back off and dash.
    let threat: EnemyObs | null = null;
    let threatD = Number.POSITIVE_INFINITY;
    for (const e of enemies) {
      if (!heavyWindup(e)) continue;
      const d = Math.abs(e.x - me.x);
      if (d < threatD && d < 200) {
        threat = e;
        threatD = d;
      }
    }
    // Melee guard: raise the guard while an enemy in reach winds up an attack (the guard
    // cuts the damage; the CPU attacks again during the enemy's recovery).
    if (prof.melee && !threat && nearestD <= 130 && me.stamina >= 22) {
      let guarding = false;
      for (const e of enemies) {
        if (e.state === "windup" && Math.abs(e.x - me.x) <= Math.max(reach + 30, 90)) {
          guarding = true;
          break;
        }
      }
      if (guarding) {
        cmd.block = true;
        cmd.move = 0;
        cmd.aimX = nav.aimX;
        cmd.aimY = nav.aimY;
        if (me.hp < me.maxHp * 0.45 && me.potions > 0 && this.potionLock <= 0) {
          cmd.potion = true;
          this.potionLock = 0.9;
        }
        return;
      }
    }
    let axis = 0;
    if (threat) {
      axis = -(Math.sign(threat.x - me.x) || 1);
      // Aim away from the threat; the dash follows the aim point.
      cmd.aimX = me.x + axis * 150;
      cmd.aimY = me.y - 30;
      // Dash away from a heavy attack that is about to land.
      if (threatD < 170 && me.stamina >= 22) cmd.dash = true;
    } else if (prof.melee) {
      if (adx > prof.want.max) axis = dir;
      else if (adx < prof.want.min) axis = -dir;
    } else {
      if (adx > prof.want.max) axis = dir;
      else if (adx < prof.want.min) axis = -dir;
      // Kite: back away while shooting when any enemy gets too close.
      const kiteDist = prof.id === "healer" ? 135 : 125;
      if (nearest && nearestD < kiteDist) axis = -(Math.sign(nearest.x - me.x) || 1);
    }
    if (axis > 0 && me.x > this.sim.width - 60) axis = -1;
    if (axis < 0 && me.x < 70) axis = 1;
    // Do not cross the next section's trigger line while a fight is still going on here.
    // When only far enemies remain, the party may advance to finish the wave.
    if (axis > 0 && me.x >= limitX - 15 && nearestD < 220) axis = 0;

    if (!threat) {
      cmd.aimX = nav.aimX;
      cmd.aimY = nav.aimY;
    }

    const inReach = adx <= reach;
    if (!threat && inReach && !me.casting && Number(me.cooldowns[prof.primaryId] ?? 0) <= 0) cmd.primary = true;

    const abId = prof.abilityId;
    const ready = Number(me.cooldowns[abId] ?? 0) <= 0;
    const manaOk = me.mana >= Number(prof.ability.manaCost ?? 0);
    if (ready && manaOk && !me.casting && !threat) {
      let use = false;
      // The healer looks for hurt allies in the reach of the heal (480 px, the aim picks
      // the most hurt ally within 440 px); other heroes only help an ally close by.
      const allyReach = prof.id === "healer" ? Math.max(140, Number(prof.ability.range ?? 0) - 50) : 140;
      let nearAllyHurt = false;
      for (const m of mates) {
        if (!m.downed && Math.abs(m.x - me.x) <= allyReach && m.hp < m.maxHp * 0.7) nearAllyHurt = true;
      }
      if (prof.id === "healer") use = me.hp < me.maxHp * 0.72 || nearAllyHurt;
      else if (prof.id === "templar") use = me.hp < me.maxHp * 0.85 || nearAllyHurt;
      else if (prof.id === "berserker") use = adx <= 110;
      else if (prof.id === "mage") use = adx <= 300;
      else use = adx <= 380;
      if (use) {
        if (prof.id === "healer") {
          // Heal area: aim at the most hurt ally in range (or self).
          let worst = me;
          for (const m of mates) {
            if (m.downed || Math.abs(m.x - me.x) > 440) continue;
            if (m.hp / Math.max(1, m.maxHp) < worst.hp / Math.max(1, worst.maxHp)) worst = m;
          }
          cmd.aimX = worst.x;
          cmd.aimY = worst.y - 24;
        } else if (prof.id === "templar") {
          // Shield: aim at the most hurt ally in reach (or the Templar himself).
          let worst = me;
          for (const m of mates) {
            if (m.downed || Math.abs(m.x - me.x) > 480) continue;
            if (m.hp / Math.max(1, m.maxHp) < worst.hp / Math.max(1, worst.maxHp)) worst = m;
          }
          cmd.aimX = worst.x;
          cmd.aimY = worst.y - 24;
        }
        cmd.ability = true;
      }
    }
    if (me.hp < me.maxHp * 0.6 && me.potions > 0 && this.potionLock <= 0) {
      cmd.potion = true;
      this.potionLock = 0.9;
    }
    cmd.move = axis;
  }

  // -------------------------------------------------------------------------
  // Exploration: civilians, containers, then advance to the next wave trigger
  // -------------------------------------------------------------------------

  private explore(cmd: MissionInput, me: PlayerObs, obs: CompanionObs, human: PlayerObs | null): void {
    const prof = this.prof;
    const nextWave = obs.waves.find((w) => !w.spawned) ?? null;
    const nw = nextWave ? this.waves.get(nextWave.id) ?? null : null;
    const stageX = nw ? Math.max(nw.triggerX, nw.minSpawnX - 300) : this.sim.width - 200;

    // Objectives: civilians (rope to break, then claim) and unopened containers.
    type Todo =
      | { kind: "rope"; x: number; c: CivObs }
      | { kind: "civ"; x: number; c: CivObs }
      | { kind: "container"; x: number; k: ContainerObs };
    const todo: Todo[] = [];
    for (const c of obs.civilians) {
      if (c.ropeHp > 0.001) todo.push({ kind: "rope", x: c.x, c });
      else if (c.phase === "waiting") todo.push({ kind: "civ", x: c.x, c });
    }
    for (const k of obs.containers) {
      if (!k.opened) todo.push({ kind: "container", x: k.x, k });
    }
    const reach = nw ? Math.max(stageX, nw.minSpawnX) + 40 : this.sim.width;
    const cand = todo.filter((t) => t.x <= reach);
    cand.sort((a, b) => Math.abs(a.x - me.x) - Math.abs(b.x - me.x) || (a.kind === "container" ? 1 : -1));
    const obj = cand[0] ?? null;
    if (obj) {
      if (obj.kind === "rope") {
        const c = obj.c;
        const stop = c.x - (prof.melee ? 44 : 72);
        const dxs = stop - me.x;
        cmd.aimX = Number.isFinite(c.ropeX) ? c.ropeX : c.x;
        cmd.aimY = Number.isFinite(c.ropeY) ? c.ropeY : c.y - 26;
        if (Math.abs(dxs) > 5) {
          cmd.move = Math.sign(dxs);
          return;
        }
        const rr = Number(prof.primary.range ?? 100) * 0.9;
        if (!me.casting && Math.abs(c.x - me.x) <= rr + 20 && Number(me.cooldowns[prof.primaryId] ?? 0) <= 0) cmd.primary = true;
        return;
      }
      if (obj.kind === "civ") {
        const c = obj.c;
        const dxc = c.x - me.x;
        if (Math.abs(dxc) > 42) {
          cmd.move = Math.sign(dxc);
          return;
        }
        cmd.interact = this.seq % 3 !== 0;
        return;
      }
      const k = obj.k;
      const stop = k.x - (prof.melee ? 42 : 40);
      const dxk = stop - me.x;
      cmd.aimX = Number.isFinite(k.aimX) ? k.aimX : k.x;
      cmd.aimY = Number.isFinite(k.aimY) ? k.aimY : k.y - 16;
      if (Math.abs(dxk) > 6) {
        cmd.move = Math.sign(dxk);
        return;
      }
      if (k.openMethod === "interact") cmd.interact = true;
      else cmd.primary = true;
      return;
    }

    // Advance to the wave trigger / staging point (a wave arms when a hero reaches triggerX).
    // The stayNear leash holds the companion just ahead of the human; when a human walks on
    // with nothing left to do here, the companion catches up.
    if (nw && me.x < stageX) cmd.move = 1;
    else if (human && human.x - me.x > FOLLOW_GAP) cmd.move = 1;
  }

  /** Hop when blocked, probe backwards when really stuck (same as the co-op QA bot). */
  private trackStuck(me: PlayerObs, cmd: MissionInput): void {
    if (cmd.move !== 0) {
      if (Math.abs(me.x - this.lastX) < 0.25) this.stillT += this.dt;
      else {
        this.stillT = 0;
        this.lastX = me.x;
      }
      if (this.stillT > 0.25) {
        this.stuckTicks += 1;
        if (this.stuckTicks % 20 < 4) cmd.jump = true;
      }
      if (this.stillT > 2.2) {
        this.stillT = 0;
        this.stuckTicks = 0;
        this.unstickT = Math.max(0.2, 74 / Math.max(60, me.moveSpeed || 250));
        this.unstickPhase = 1;
        this.unstickDir = Math.sign(cmd.move);
      }
    } else {
      this.stillT = 0;
      this.lastX = me.x;
    }
  }
}
