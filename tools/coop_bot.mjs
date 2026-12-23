// Co-op full Mission 1 test driver: two (or more) bot players play the whole
// default mission ("Bandit Territory", full encounter m1_bandit_territory:
// 18 waves, 4 civilians, 14 containers, boss Rusk) and report the result.
//
// Two modes share the same bot logic (decide/explore/combat):
//   --inproc   drives the server simulation (MissionSim) directly; fast, used
//              to tune the bot (no network).
//   --ws=URL   plays over the real WebSocket protocol v2 against a running
//              server: hello, room.create/join, lobby.selectHero, lobby.ready,
//              lobby.start, 30 Hz input, snapshots, mission.result. This is
//              the real online co-op path (use the Fly.io wss:// link).
//
// Usage (after `npm run build` in server/):
//   node tools/coop_bot.mjs --inproc --players=2 --heroes=archer,templar --seed=4242
//   node tools/coop_bot.mjs --ws=wss://yes-your-grace-coop.fly.dev/ws --origin=https://yes-your-grace-coop.fly.dev \
//        --players=2 --heroes=archer,templar --seconds=1500 --out=docs/evidence/coop-full-2p.json
//
// This is a QA tool. It is not part of the game and is not shipped in the client.
import path from "node:path";
import { mkdirSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { loadGameData } from "../server/dist/server/src/data/loader.js";

const repoRoot = fileURLToPath(new URL("..", import.meta.url));
const data = loadGameData(path.join(repoRoot, "shared", "data"));
const DT = 1 / 30;
const ENCOUNTER = "m1_bandit_territory";
const MISSION = "mission_1_bandit_territory";

const args = Object.fromEntries(
  process.argv.slice(2).map((a) => {
    const m = a.match(/^--([^=]+)=(.*)$/);
    return m ? [m[1], m[2]] : [a.replace(/^--/, ""), "true"];
  }),
);
const INPROC = args.inproc === "true";
const WS_URL = typeof args.ws === "string" ? args.ws : "";
const ORIGIN = String(args.origin ?? "http://localhost:3000");
const PLAYERS = Number(args.players ?? 2);
const HEROES = String(args.heroes ?? "archer,templar").split(",").slice(0, PLAYERS);
const SEED = Number(args.seed ?? 4242);
const MAX_SECONDS = Number(args.seconds ?? 1800);
const OUT = args.out ? String(args.out) : "";
const VERBOSE = args.verbose === "true";
const CLIENT_LABEL = "realmbreakers-godot-0.6.0";

const encounter = data.encounters.encounters.find((e) => e.id === ENCOUNTER);
if (!encounter) throw new Error("encounter not found: " + ENCOUNTER);
const heroDefs = new Map(data.heroes.heroes.map((h) => [h.id, h]));
const enemyDefs = new Map(data.enemies.enemies.map((e) => [e.id, e]));
const MELEE = new Set(["templar", "berserker"]);
const WANT = {
  archer: { min: 170, max: 290 },
  mage: { min: 165, max: 280 },
  healer: { min: 130, max: 220 },
  templar: { min: 36, max: 64 },
  berserker: { min: 36, max: 64 },
};
const ctx = {
  width: Number(encounter.width ?? 14800),
  dt: DT,
  byId: new Map(),
};
for (const w of encounter.waves) {
  const xs = (w.spawns ?? []).map((s) => Number(s.x ?? 0));
  ctx.byId.set(w.id, {
    id: w.id,
    triggerX: Number(w.triggerX ?? 0),
    trigger: String(w.trigger ?? "enter"),
    minSpawnX: xs.length ? Math.min(...xs) : Number(w.triggerX ?? 0),
    maxSpawnX: xs.length ? Math.max(...xs) : Number(w.triggerX ?? 0),
  });
}

function heroProfile(heroId) {
  const h = heroDefs.get(heroId);
  if (!h) throw new Error("unknown hero: " + heroId);
  const primary = h.abilities.find((a) => a.inputSlot === "primary");
  const ability = h.abilities.find((a) => a.inputSlot === "ability1");
  return { id: heroId, melee: MELEE.has(heroId), primary, ability, primaryId: primary.id, abilityId: ability.id, want: WANT[heroId] ?? WANT.archer };
}

function makeBot(index, heroId, name) {
  return {
    index,
    id: `p${index + 1}`,
    name,
    heroId,
    prof: heroProfile(heroId),
    seq: 0,
    lastX: 0,
    lastMove: 0,
    stillT: 0,
    stuckTicks: 0,
    unstickT: 0,
    unstickPhase: 0,
    unstickDir: 0,
    potionLock: 0,
    dmgByAbility: {},
    dmgTotal: 0,
    deaths: 0,
    prevDowned: false,
    potionsUsed: 0,
    prevPotions: 3,
    shots: 0,
    casts: 0,
  };
}

function input(seq, o) {
  return {
    seq,
    move: 0,
    aimX: 0,
    aimY: 300,
    jump: false,
    primary: false,
    ability: false,
    potion: false,
    interact: false,
    revive: false,
    crouch: false,
    block: false,
    dash: false,
    ...o,
  };
}

const aliveEnemies = (obs) => obs.enemies.filter((e) => e.alive && e.hp > 0);
/** True while the enemy is winding up a heavy attack (slam, cleave, whirl, charge). */
const heavyWindup = (e) => {
  if (e.state !== "windup" && !e.pendingAttack) return false;
  const k = String(e.pendingKind || "").toLowerCase();
  if (e.enemyId === "bandit_brute" || e.enemyId === "rusk") return true;
  return k.includes("charge") || k.includes("slam") || k.includes("whirl") || k.includes("cleave") || k.includes("smash") || k === "aoe_self";
};
const nearestEnemy = (enemies, x) => {
  let n = null;
  let nd = Number.POSITIVE_INFINITY;
  for (const q of enemies) {
    const d = Math.abs(q.x - x);
    if (d < nd) {
      nd = d;
      n = q;
    }
  }
  return n;
};

/** Line the party must not cross while enemies are alive: the next section's wave trigger. */
function advanceLimit(obs) {
  let limit = Number.POSITIVE_INFINITY;
  for (const w of obs.waves) {
    if (w.spawned) continue;
    const info = ctx.byId.get(w.id);
    if (!info) continue;
    const sameSectionSpawned = obs.waves.some((s) => s.spawned && ctx.byId.has(s.id) && Math.abs(ctx.byId.get(s.id).triggerX - info.triggerX) < 1);
    if (!sameSectionSpawned) limit = Math.min(limit, info.triggerX);
  }
  return limit;
}

function stepBot(bot, obs) {
  const me = obs.players.find((p) => p.id === bot.id);
  const o = input(0, {
    aimX: me ? me.x + (me.facing || 1) * 120 : 0,
    aimY: me ? me.y - 30 : 300,
  });
  bot.lastMove = 0;
  if (!me || me.connected === false) return o;
  bot.potionLock = Math.max(0, bot.potionLock - ctx.dt);
  if (me.downed) return o;

  // Stuck recovery: step back with a hop, then hop forward over the obstacle.
  if (bot.unstickT > 0) {
    bot.unstickT -= ctx.dt;
    if (bot.unstickT <= 0 && bot.unstickPhase === 1) {
      bot.unstickPhase = 2;
      bot.unstickT = 0.9;
    } else if (bot.unstickT <= 0) {
      bot.unstickPhase = 0;
    }
    o.move = bot.unstickPhase === 1 ? -bot.unstickDir : bot.unstickDir;
    o.jump = true;
    bot.lastMove = o.move;
    return o;
  }

  const prof = bot.prof;
  const mates = obs.players.filter((p) => p.id !== bot.id && p.connected !== false);
  const enemies = aliveEnemies(obs);

  // Downed teammate: go and revive (potion revive when close, or hold Revive when it is safe).
  // Shoot the nearest enemy on the way. With no potion and enemies around, fight first.
  const downed = mates.find((p) => p.downed);
  if (downed) {
    const dxm = downed.x - me.x;
    const safeToRevive = !enemies.some((e) => Math.abs(e.x - me.x) < 135 || Math.abs(e.x - downed.x) < 125);
    const canReach = Math.abs(dxm) <= 260 || !enemies.some((e) => Math.abs(e.x - me.x) < 170);
    if ((me.potions > 0 && canReach) || safeToRevive) {
      if (Math.abs(dxm) > 55) {
        o.move = Math.sign(dxm);
        bot.lastMove = o.move;
        const near = nearestEnemy(enemies, me.x);
        if (near) {
          const d = Math.abs(near.x - me.x);
          const range = Number(prof.primary.range ?? 100) * 0.9;
          if (d <= (prof.melee ? 70 : range) && !me.casting && Number(me.cooldowns[prof.primaryId] ?? 0) <= 0) {
            o.aimX = near.aimX;
            o.aimY = near.aimY;
            o.primary = true;
          }
        }
        return o;
      }
      if (me.potions > 0) {
        o.potion = true;
        bot.potionLock = 1.0;
        return o;
      }
      if (safeToRevive) {
        o.revive = true;
        return o;
      }
    }
  }

  if (enemies.length > 0) return combat(bot, me, mates, enemies, obs, o, downed ? downed.x : null);
  return explore(bot, me, obs, o);
}

function combat(bot, me, mates, enemies, obs, o, protectX) {
  const prof = bot.prof;
  const limitX = advanceLimit(obs);

  // Focus fire: both bots prefer the weakest enemy, pulled toward the party (or the downed mate).
  let partyX = me.x;
  if (mates.length > 0) {
    let sx = me.x;
    for (const m of mates) if (!m.downed) sx += m.x;
    partyX = sx / (mates.length + 1);
  }
  let target = enemies[0];
  let best = Number.POSITIVE_INFINITY;
  for (const e of enemies) {
    let score = e.hp + Math.abs(e.x - partyX) * 0.05;
    if (protectX !== null) score += Math.abs(e.x - protectX) * 0.25;
    // Dangerous enemies die first: commanders (rally), archers (free shots), brutes.
    if (e.enemyId === "bandit_archer") score -= 110;
    else if (e.enemyId === "bandit_commander") score -= 60;
    else if (e.enemyId === "bandit_brute") score -= 25;
    if (score < best) {
      best = score;
      target = e;
    }
  }

  // Ranged heroes raise the guard (right mouse: 70% less damage) when an enemy shot is about to land.
  if (!prof.melee) {
    const incoming = (obs.projectiles ?? []).some((pr) => {
      if (pr.team === "hero") return false;
      const gap = me.x - pr.x;
      if (Math.abs(gap) > 110 || Math.abs(gap) < 6) return false;
      const toward = Math.sign(gap) === Math.sign(pr.dirX || 1);
      return toward && Math.abs(pr.dirY || 0) < 0.4 && Math.abs(pr.y - (me.y - 30)) < 70;
    });
    if (incoming) {
      o.block = true;
      o.move = 0;
      o.aimX = target.aimX;
      o.aimY = target.aimY;
      return o;
    }
  }

  const dx = target.x - me.x;
  const adx = Math.abs(dx);
  const dir = dx >= 0 ? 1 : -1;
  const winding = heavyWindup(target);
  const nearest = nearestEnemy(enemies, me.x);
  const nearestD = nearest ? Math.abs(nearest.x - me.x) : Number.POSITIVE_INFINITY;
  let axis = 0;
  if (winding) {
    axis = -dir;
    // Dash away from a heavy attack that is about to land.
    if (adx < 170 && Number(me.stamina ?? 0) >= 22) o.dash = true;
  } else if (prof.melee) {
    if (adx > prof.want.max) axis = dir;
    else if (adx < prof.want.min) axis = -dir;
    // Step out of a crowd when badly hurt.
    if (me.hp < me.maxHp * 0.35 && nearestD < 110) axis = -(Math.sign(nearest.x - me.x) || 1);
  } else {
    if (adx > prof.want.max) axis = dir;
    else if (adx < prof.want.min) axis = -dir;
    // Kite: back away while shooting when any enemy gets too close.
    const kiteDist = prof.id === "healer" ? 135 : 125;
    if (nearest && nearestD < kiteDist) axis = -(Math.sign(nearest.x - me.x) || 1);
  }
  if (axis > 0 && me.x > ctx.width - 60) axis = -1;
  if (axis < 0 && me.x < 70) axis = 1;
  // Never cross the next section's trigger line while a fight is running.
  if (axis > 0 && me.x >= limitX - 15) axis = 0;

  o.aimX = target.aimX;
  o.aimY = target.aimY;

  const primaryRange = Number(prof.primary.range ?? 100) * 0.92;
  const inReach = prof.melee ? adx <= Math.max(primaryRange, 40) : adx <= (prof.id === "healer" ? 265 : 600);
  if (inReach && !me.casting && Number(me.cooldowns[prof.primaryId] ?? 0) <= 0) {
    o.primary = true;
    bot.shots += 1;
  }
  const abId = prof.abilityId;
  const ready = Number(me.cooldowns[abId] ?? 0) <= 0;
  const manaOk = Number(me.mana ?? 0) >= Number(prof.ability.manaCost ?? 0);
  if (ready && manaOk && !me.casting && !winding) {
    let use = false;
    let nearAllyHurt = false;
    for (const m of mates) {
      if (!m.downed && Math.abs(m.x - me.x) <= 140 && m.hp < m.maxHp * 0.7) nearAllyHurt = true;
    }
    if (prof.id === "healer") use = me.hp < me.maxHp * 0.72 || nearAllyHurt ? true : false;
    else if (prof.id === "templar") use = me.hp < me.maxHp * 0.85 || nearAllyHurt;
    else if (prof.id === "berserker") use = adx <= 110;
    else if (prof.id === "mage") use = adx <= 300;
    else use = adx <= 380;
    if (prof.id === "healer" && nearAllyHurt && !(me.hp < me.maxHp * 0.72)) use = true;
    if (use) {
      if (prof.id === "healer") {
        // Heal area: aim at the most hurt ally in range (or self).
        let worst = me;
        for (const m of mates) {
          if (m.downed || Math.abs(m.x - me.x) > 440) continue;
          if (m.hp / Math.max(1, m.maxHp) < worst.hp / Math.max(1, worst.maxHp)) worst = m;
        }
        o.aimX = worst.x;
        o.aimY = worst.y - 24;
      }
      o.ability = true;
      bot.casts += 1;
    }
  }
  if (me.hp < me.maxHp * 0.6 && me.potions > 0 && bot.potionLock <= 0) {
    o.potion = true;
    bot.potionLock = 0.9;
  }
  o.move = axis;
  bot.lastMove = axis;
  return o;
}

function explore(bot, me, obs, o) {
  const prof = bot.prof;
  const nextWave = obs.waves.find((w) => !w.spawned) || null;
  const nw = nextWave ? ctx.byId.get(nextWave.id) : null;
  const stageX = nw ? Math.max(nw.triggerX, nw.minSpawnX - 300) : ctx.width - 200;

  // Objectives: civilians (rope to break, then claim) and unopened containers.
  const todo = [];
  for (const c of obs.civilians) {
    if (c.ropeHp > 0.001) todo.push({ kind: "rope", x: c.x, c });
    else if (c.phase === "waiting") todo.push({ kind: "civ", x: c.x, c });
  }
  for (const k of obs.containers) {
    if (!k.opened) todo.push({ kind: "container", x: k.x, k });
  }
  const reach = nw ? Math.max(stageX, nw.minSpawnX) + 40 : ctx.width;
  const cand = todo.filter((t) => t.x <= reach);
  cand.sort((a, b) => Math.abs(a.x - me.x) - Math.abs(b.x - me.x) || (a.kind === "container" ? 1 : -1));
  const obj = cand[0] ?? null;
  if (obj) {
    if (obj.kind === "rope") {
      const c = obj.c;
      const stop = c.x - (prof.melee ? 44 : 72);
      const dxs = stop - me.x;
      o.aimX = Number.isFinite(c.ropeX) ? c.ropeX : c.x;
      o.aimY = Number.isFinite(c.ropeY) ? c.ropeY : c.y - 26;
      if (Math.abs(dxs) > 5) {
        o.move = Math.sign(dxs);
        bot.lastMove = o.move;
        return o;
      }
      const rr = Number(prof.primary.range ?? 100) * 0.9;
      if (!me.casting && Math.abs(c.x - me.x) <= rr + 20 && Number(me.cooldowns[prof.primaryId] ?? 0) <= 0) {
        o.primary = true;
        bot.shots += 1;
      }
      return o;
    }
    if (obj.kind === "civ") {
      const c = obj.c;
      const dxc = c.x - me.x;
      if (Math.abs(dxc) > 42) {
        o.move = Math.sign(dxc);
        bot.lastMove = o.move;
        return o;
      }
      o.interact = bot.seq % 3 !== 0;
      return o;
    }
    const k = obj.k;
    const stop = k.x - (prof.melee ? 42 : 40);
    const dxk = stop - me.x;
    o.aimX = Number.isFinite(k.aimX) ? k.aimX : k.x;
    o.aimY = Number.isFinite(k.aimY) ? k.aimY : k.y - 16;
    if (Math.abs(dxk) > 6) {
      o.move = Math.sign(dxk);
      bot.lastMove = o.move;
      return o;
    }
    if (String(k.openMethod) === "interact") o.interact = true;
    else {
      o.primary = true;
      bot.shots += 1;
    }
    return o;
  }

  // Advance to the wave trigger / staging point (must reach triggerX to arm the wave).
  if (nw && me.x < stageX) {
    o.move = 1;
    bot.lastMove = 1;
  }
  return o;
}

/** Progress tracker shared by both drivers: hop when blocked, probe backwards when really stuck. */
function trackStuck(bot, me, cmd) {
  if (me.downed) {
    bot.stillT = 0;
    bot.stuckTicks = 0;
    return;
  }
  if (cmd.move !== 0) {
    if (Math.abs(me.x - bot.lastX) < 0.25) bot.stillT += DT;
    else {
      bot.stillT = 0;
      bot.lastX = me.x;
    }
    if (bot.stillT > 0.25) {
      bot.stuckTicks += 1;
      if (bot.stuckTicks % 20 < 4) cmd.jump = true;
    }
    if (bot.stillT > 2.2) {
      bot.stillT = 0;
      bot.stuckTicks = 0;
      bot.unstickT = Math.max(0.2, 74 / Math.max(60, me.moveSpeed || 250));
      bot.unstickPhase = 1;
      bot.unstickDir = Math.sign(cmd.move);
    }
  } else {
    bot.stillT = 0;
    bot.lastX = me.x;
  }
}

function bookkeeping(bots, obs) {
  for (const b of bots) {
    const me = obs.players.find((p) => p.id === b.id);
    if (!me) continue;
    if (me.downed && !b.prevDowned) b.deaths += 1;
    b.prevDowned = Boolean(me.downed);
    if (me.potions < b.prevPotions) b.potionsUsed += b.prevPotions - me.potions;
    b.prevPotions = me.potions;
  }
}

// ---------------------------------------------------------------------------
// Observation adapters
// ---------------------------------------------------------------------------

function obsFromSim(sim, bots) {
  const players = [];
  for (const id of sim.playerOrder) {
    const p = sim.players.get(id);
    const c = p.c;
    const bot = bots.find((b) => b.id === id);
    const cooldowns = {};
    if (bot) {
      cooldowns[bot.prof.primaryId] = Number(c.cooldownOf?.(bot.prof.primaryId) ?? 0);
      cooldowns[bot.prof.abilityId] = Number(c.cooldownOf?.(bot.prof.abilityId) ?? 0);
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
      facing: c.facing,
      cooldowns,
      casting: sim.engine.isCasting(id),
      moveSpeed: c.stats.moveSpeed(),
      stamina: c.stats.stamina,
      maxStamina: c.stats.maxStamina(),
    });
  }
  const enemies = sim.enemies.map((st) => {
    const c = st.c;
    const ctr = c.center();
    const def = enemyDefs.get(String(st.enemyId));
    return {
      id: st.id,
      enemyId: String(st.enemyId),
      tier: String(def?.tier ?? st.tier ?? ""),
      x: c.position.x,
      y: c.position.y,
      aimX: ctr.x,
      aimY: ctr.y,
      hp: c.stats.hp,
      maxHp: c.stats.maxHp(),
      alive: c.alive && st.state !== "dead",
      state: String(st.state ?? ""),
      pendingAttack: st.state === "windup",
      pendingKind: String(st.attack?.kind ?? "") + " " + String(st.attack?.id ?? ""),
    };
  });
  const civilians = sim.civilians.civilians.map((rec) => {
    const rope = rec.rope;
    const rc = rope && rope.center ? rope.center() : { x: rec.x, y: rec.y - 26 };
    return {
      id: rec.id,
      x: rec.x,
      y: rec.y,
      phase: String(rec.phase ?? ""),
      ropeHp: rope ? Number(rope.stats.hp) : 0,
      ropeX: rc.x,
      ropeY: rc.y,
    };
  });
  const containers = sim.containerOrder.map((cid) => {
    const k = sim.containers.get(cid);
    const ctr = k.c && k.c.center ? k.c.center() : { x: k.x, y: k.y - 16 };
    return {
      id: k.id,
      x: k.x,
      y: k.y,
      opened: Boolean(k.opened) || Boolean(k.c && !k.c.alive),
      openMethod: String(k.def?.openMethod ?? "attack"),
      aimX: ctr.x,
      aimY: ctr.y,
    };
  });
  const waves = sim.waves.map((w) => ({ id: w.id, spawned: Boolean(w.spawned), cleared: Boolean(w.cleared) }));
  const projectiles = (sim.engine.projectiles ?? []).map((pr) => ({
    team: String(pr.team ?? ""),
    x: Number(pr.position?.x ?? 0),
    y: Number(pr.position?.y ?? 0),
    dirX: Number(pr.direction?.x ?? 1),
    dirY: Number(pr.direction?.y ?? 0),
    speed: Number(pr.speed ?? 0),
  }));
  return { time: sim.time, players, enemies, civilians, containers, waves, projectiles };
}

function obsFromSnapshot(snap) {
  return {
    time: Number(snap.time ?? 0),
    players: (snap.players ?? []).map((p) => ({
      id: String(p.id),
      x: Number(p.x ?? 0),
      y: Number(p.y ?? 0),
      hp: Number(p.hp ?? 0),
      maxHp: Number(p.maxHp ?? 1),
      mana: Number(p.mana ?? 0),
      maxMana: Number(p.maxMana ?? 1),
      potions: Number(p.potions ?? 0),
      downed: Boolean(p.downed),
      connected: p.connected !== false,
      facing: Number(p.facing ?? 1),
      cooldowns: p.cooldowns && typeof p.cooldowns === "object" ? p.cooldowns : {},
      casting: false,
      moveSpeed: Number(p.moveSpeed ?? 250),
      stamina: Number(p.stamina ?? 0),
      maxStamina: Number(p.maxStamina ?? 100),
    })),
    enemies: (snap.enemies ?? []).map((e) => ({
      id: String(e.id),
      enemyId: String(e.enemyId ?? ""),
      tier: String(e.tier ?? ""),
      x: Number(e.x ?? 0),
      y: Number(e.y ?? 0),
      aimX: Number(e.x ?? 0),
      aimY: Number(e.y ?? 0) - 40,
      hp: Number(e.hp ?? 0),
      maxHp: Number(e.maxHp ?? 1),
      alive: Boolean(e.alive),
      state: String(e.state ?? ""),
      pendingAttack: Boolean(e.pendingAttack),
      pendingKind: String(e.pendingKind ?? ""),
    })),
    civilians: (snap.civilians ?? []).map((c) => ({
      id: String(c.id),
      x: Number(c.x ?? 0),
      y: Number(c.y ?? 0),
      phase: String(c.phase ?? ""),
      ropeHp: Number(c.ropeHp ?? 0),
      ropeX: Number(c.x ?? 0),
      ropeY: Number(c.y ?? 0) - 26,
    })),
    containers: (snap.containers ?? []).map((k) => ({
      id: String(k.id),
      x: Number(k.x ?? 0),
      y: Number(k.y ?? 0),
      opened: !k.alive,
      openMethod: String(k.openMethod ?? "attack"),
      aimX: Number(k.x ?? 0),
      aimY: Number(k.y ?? 0) - 16,
    })),
    waves: (snap.waves ?? []).map((w) => ({ id: String(w.id), spawned: Boolean(w.spawned), cleared: Boolean(w.cleared) })),
    projectiles: (snap.projectiles ?? []).map((pr) => ({
      team: String(pr.team ?? ""),
      x: Number(pr.x ?? 0),
      y: Number(pr.y ?? 0),
      dirX: Number(pr.dirX ?? 1),
      dirY: Number(pr.dirY ?? 0),
      speed: Number(pr.speed ?? 0),
    })),
  };
}

// ---------------------------------------------------------------------------
// In-process driver (server simulation, no network)
// ---------------------------------------------------------------------------

async function runInproc() {
  const { MissionSim } = await import("../server/dist/server/src/sim/mission.js");
  const players = HEROES.map((heroId, i) => ({ id: `p${i + 1}`, name: `Bot${i + 1}`, heroId }));
  const sim = new MissionSim(data, { encounterId: ENCOUNTER, missionId: MISSION, seed: SEED, tickRate: 30, snapshotRate: 20, players });
  const bots = players.map((p, i) => makeBot(i, p.heroId, p.name));
  const events = [];
  let ticks = 0;
  const maxTicks = Math.floor(MAX_SECONDS * sim.tickRate);
  while (sim.state === "active" && ticks < maxTicks) {
    ticks += 1;
    const obs = obsFromSim(sim, bots);
    bookkeeping(bots, obs);
    for (const bot of bots) {
      bot.seq += 1;
      const me = obs.players.find((p) => p.id === bot.id);
      const cmd = stepBot(bot, obs);
      if (me) trackStuck(bot, me, cmd);
      cmd.seq = bot.seq;
      sim.queueInput(bot.id, cmd);
    }
    sim.step(DT);
    // Boss arrival cutscene: the bot "skips" it at once so the fight is not held.
    if (sim.bossIntroHold) {
      for (const bot of bots) sim.ackBossCutscene(bot.id);
    }
    for (const ev of sim.drainEvents()) {
      if (ev.type === "damage") {
        const bot = bots.find((b) => b.id === ev.target_id);
        if (bot && Number(ev.hp_damage ?? 0) > 0) {
          const key = String(ev.ability_id ?? "?");
          bot.dmgByAbility[key] = (bot.dmgByAbility[key] ?? 0) + Number(ev.hp_damage);
          bot.dmgTotal = (bot.dmgTotal ?? 0) + Number(ev.hp_damage);
          if (VERBOSE && Number(ev.hp_damage) >= 12) console.log(`[${sim.time.toFixed(1)} s] ${bot.id} takes ${Math.round(ev.hp_damage)} from ${key} (hp ${Math.round(ev.hp_after)})`);
        }
        continue;
      }
      if (["wave_spawned", "wave_cleared", "civilian_rescued", "downed", "revived", "potion_revive", "boss_spawn", "boss_intro_started", "boss_intro_finished", "boss_phase", "boss_defeated", "mission_success", "mission_failed"].includes(ev.type)) {
        events.push({ t: Math.round(sim.time * 100) / 100, type: ev.type, waveId: ev.waveId ?? ev.civilianId ?? ev.playerId ?? "", phase: ev.phase ?? ev.reason ?? "" });
        if (VERBOSE) console.log(`[${sim.time.toFixed(1)} s] ${ev.type} ${JSON.stringify(ev.waveId ?? ev.civilianId ?? ev.playerId ?? ev.reason ?? "")}`);
      }
    }
  }
  const waves = sim.waves.map((w) => ({ id: w.id, spawned: Boolean(w.spawned), cleared: Boolean(w.cleared) }));
  const rusk = sim.enemies.find((st) => String(st.enemyId) === "rusk");
  const summary = {
    kind: "coop_bot_inproc",
    encounterId: sim.encounterId,
    missionId: sim.missionId,
    partySize: PLAYERS,
    heroes: HEROES,
    seed: SEED,
    result: sim.state,
    reason: sim.failReason ?? "",
    simMinutes: Math.round((sim.time / 60) * 100) / 100,
    wavesSpawned: waves.filter((w) => w.spawned).length,
    wavesCleared: waves.filter((w) => w.cleared).length,
    wavesTotal: waves.length,
    wavesUnfinished: waves.filter((w) => !w.cleared).map((w) => w.id),
    civiliansRescued: sim.civilians.civilians.filter((r) => r.phase === "rewarded").length,
    civiliansTotal: sim.civilians.civilians.length,
    containersOpened: [...sim.containers.values()].filter((c) => c.opened).length,
    containersTotal: sim.containers.size,
    bossSeen: Boolean(rusk),
    bossDead: Boolean(rusk && rusk.state === "dead"),
    enemiesAlive: sim.enemies.filter((st) => st.c.alive && st.state !== "dead").map((st) => ({ id: st.id, enemyId: String(st.enemyId), x: Math.round(st.c.position.x), hp: Math.round(st.c.stats.hp), state: st.state })),
    stats: sim.finishStats(),
    bots: bots.map((b) => {
      const c = sim.players.get(b.id).c;
      return { id: b.id, hero: b.heroId, deaths: b.deaths, potionsUsed: b.potionsUsed, shots: b.shots, casts: b.casts, hp: Math.round(c.stats.hp), x: Math.round(c.position.x), downed: Boolean(c.downed), dmgTotal: Math.round(b.dmgTotal ?? 0), dmgByAbility: b.dmgByAbility };
    }),
    events,
  };
  return summary;
}

// ---------------------------------------------------------------------------
// WebSocket driver (real server protocol v2)
// ---------------------------------------------------------------------------

async function runWs() {
  const { default: WebSocket } = await import("../server/node_modules/ws/wrapper.mjs");
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

  class Client {
    constructor(name, heroId, index) {
      this.name = name;
      this.heroId = heroId;
      this.index = index;
      this.msgs = [];
      this.waiters = [];
      this.snap = null;
      this.playerId = "";
      this.start = null;
      this.result = null;
      this.errors = [];
      // Lag / desync counters for the QA report (snapshot arrival and world state).
      this.sync = { snaps: 0, lastSeq: null, gaps: 0, dups: 0, lastAt: 0, firstAt: 0, sumGapMs: 0, gapN: 0, maxGapMs: 0, maxGapAt: null, longGaps: 0, startAt: 0, resultAt: 0, lastTime: 0, worlds: new Map() };
    }
    connect() {
      return new Promise((resolve, reject) => {
        this.ws = new WebSocket(WS_URL, "realmbreakers.v2", { headers: { Origin: ORIGIN } });
        const timer = setTimeout(() => reject(new Error(`${this.name}: connect timeout`)), 15000);
        this.ws.on("open", () => {
          this.send({ type: "hello", protocol: 2, name: this.name, client: CLIENT_LABEL });
        });
        this.ws.on("message", (d) => {
          let m;
          try {
            m = JSON.parse(d.toString());
          } catch {
            return;
          }
          this.msgs.push(m);
          if (m.type === "welcome") this.playerId = String(m.playerId ?? "");
          if (m.type === "snapshot") {
            this.snap = m;
            const sy = this.sync;
            const nowMs = Date.now();
            sy.snaps += 1;
            sy.lastTime = Number(m.time ?? 0);
            if (sy.lastAt > 0) {
              const gap = nowMs - sy.lastAt;
              sy.sumGapMs += gap;
              sy.gapN += 1;
              if (gap > sy.maxGapMs) {
                sy.maxGapMs = gap;
                sy.maxGapAt = Math.round(Number(m.time ?? 0) * 10) / 10;
              }
              if (gap > 250) sy.longGaps += 1;
            } else {
              sy.firstAt = nowMs;
            }
            sy.lastAt = nowMs;
            const seq = Number(m.snapshotSeq ?? -1);
            if (sy.lastSeq !== null && seq >= 0) {
              if (seq > sy.lastSeq + 1) sy.gaps += seq - sy.lastSeq - 1;
              else if (seq <= sy.lastSeq) sy.dups += 1;
            }
            if (seq >= 0) sy.lastSeq = seq;
            // World signature: every client must see the same world at the same snapshotSeq.
            const sig = JSON.stringify({
              t: Math.round(Number(m.time ?? 0) * 1000),
              p: (m.players ?? []).map((q) => [q.id, Math.round(q.x * 100), Math.round(q.y * 100), Math.round(q.hp * 100), q.downed]),
              e: (m.enemies ?? []).map((q) => [q.id, q.alive, Math.round(q.hp * 100), Math.round(q.x * 100)]),
              c: (m.civilians ?? []).map((q) => [q.id, q.state, Math.round((q.ropeHp ?? 0) * 100)]),
              k: (m.containers ?? []).map((q) => [q.id, q.alive]),
              w: (m.waves ?? []).map((q) => [q.id, q.spawned, q.cleared]),
              mi: m.mission ? [m.mission.state, m.mission.rescued, m.mission.totalCivilians, m.mission.bossIntro ? m.mission.bossIntro.active : false] : null,
            });
            let hsh = 5381;
            for (let i = 0; i < sig.length; i += 1) hsh = ((hsh * 33) ^ sig.charCodeAt(i)) >>> 0;
            if (seq >= 0) sy.worlds.set(seq, `${hsh}:${sig.length}`);
            // Boss arrival cutscene: confirm as soon as the server holds the fight.
            const holdActive = Boolean(m.mission && m.mission.bossIntro && m.mission.bossIntro.active);
            if (holdActive && !this.bossAcked) {
              this.bossAcked = true;
              this.send({ type: "mission.boss_cutscene" });
            } else if (!holdActive) {
              this.bossAcked = false;
            }
          }
          if (m.type === "mission.start") {
            this.start = m;
            this.snap = null;
            this.result = null;
            this.bossAcked = false;
            this.sync.startAt = Date.now();
            this.sync.lastSeq = null;
            this.sync.worlds.clear();
          }
          if (m.type === "mission.result") {
            this.result = m;
            this.sync.resultAt = Date.now();
          }
          if (m.type === "error") this.errors.push(m);
          this.waiters = this.waiters.filter((w) => !w(m));
          if (m.type === "welcome" && this.playerId) {
            clearTimeout(timer);
            resolve();
          }
        });
        this.ws.on("error", (e) => {
          clearTimeout(timer);
          reject(e);
        });
      });
    }
    send(m) {
      this.ws.send(JSON.stringify(m));
    }
    waitFor(pred, ms = 8000, label = "") {
      const found = this.msgs.find(pred);
      if (found) return Promise.resolve(found);
      return new Promise((resolve, reject) => {
        const w = (m) => {
          if (pred(m)) {
            clearTimeout(t);
            resolve(m);
            return true;
          }
          return false;
        };
        const t = setTimeout(() => {
          this.waiters = this.waiters.filter((x) => x !== w);
          reject(new Error(`${this.name}: timeout waiting for ${label || pred.toString()}`));
        }, ms);
        this.waiters.push(w);
      });
    }
    stateWhere(pred, ms = 8000, label = "") {
      return this.waitFor((m) => m.type === "room.state" && pred(m.room), ms, label);
    }
    close() {
      try {
        this.ws.close();
      } catch {
        /* ignore */
      }
    }
  }

  const clients = HEROES.map((heroId, i) => new Client(`CoopBot${i + 1}`, heroId, i));
  for (const c of clients) await c.connect();
  const host = clients[0];

  // Party: host creates, the rest join with the room code.
  host.send({ type: "room.create" });
  const created = await host.stateWhere((r) => r.code && r.players.length === 1, 8000, "room created");
  const code = created.room.code;
  for (let i = 1; i < clients.length; i += 1) {
    clients[i].send({ type: "room.join", code });
    await host.stateWhere((r) => r.players.length === i + 1, 8000, `player ${i + 1} joined`);
  }
  await Promise.all(clients.map((c) => c.stateWhere((r) => r.players.length === clients.length, 8000, "full roster")));

  // Heroes: each bot asks for its hero; all must end up distinct.
  for (const c of clients) c.send({ type: "lobby.selectHero", heroId: c.heroId });
  const wantHeroes = clients.map((c) => c.heroId).join(",");
  await Promise.all(clients.map((c) => c.stateWhere((r) => r.players.map((p) => p.heroId).join(",") === wantHeroes, 8000, "hero picks")));

  // Ready up, then the host starts the mission.
  for (const c of clients) c.send({ type: "lobby.ready", ready: true });
  await Promise.all(clients.map((c) => c.stateWhere((r) => r.players.every((p) => p.ready), 8000, "all ready")));
  host.send({ type: "lobby.start" });
  await Promise.all(clients.map((c) => c.waitFor((m) => m.type === "mission.start", 10000, "mission.start")));

  const startMsg = host.start;
  const startedAt = Date.now();
  const bots = clients.map((c, i) => {
    const b = makeBot(i, c.heroId, c.name);
    b.id = c.playerId;
    return b;
  });
  const botById = new Map(bots.map((b) => [b.id, b]));
  const events = [];
  const seenEventKeys = new Set();
  let lastSnapSeq = -1;

  // 30 Hz input loop driven by the latest snapshot of each client.
  const timer = setInterval(() => {
    for (const c of clients) {
      const bot = botById.get(c.playerId);
      if (!bot || !c.snap || c.result) continue;
      const snap = c.snap;
      if (snap.snapshotSeq === lastSnapSeq && false) continue;
      const obs = obsFromSnapshot(snap);
      bot.seq += 1;
      const me = obs.players.find((p) => p.id === bot.id);
      if (!me) continue;
      const cmd = stepBot(bot, obs);
      trackStuck(bot, me, cmd);
      cmd.seq = bot.seq;
      c.send({ type: "input", ...cmd });
    }
  }, 33);

  // Event and status logging from the host snapshots.
  const logTimer = setInterval(() => {
    const c = clients[0];
    if (!c.snap) return;
    const snap = c.snap;
    for (const ev of snap.events ?? []) {
      const key = `${ev.type}:${ev.waveId ?? ev.civilianId ?? ev.playerId ?? ev.targetId ?? ""}:${ev.at ?? ev.time ?? snap.tick}`;
      if (seenEventKeys.has(key)) continue;
      seenEventKeys.add(key);
      if (["wave_spawned", "civilian_rescued", "potion_revive", "revive_completed", "potion_used", "boss_spawn", "boss_intro_started", "boss_intro_finished", "boss_phase", "boss_defeated", "mission_success", "mission_failed", "downed"].includes(ev.type)) {
        events.push({ t: snap.time, type: ev.type, ref: ev.waveId ?? ev.civilianId ?? ev.targetId ?? ev.playerId ?? "", phase: ev.phase ?? ev.reason ?? "" });
        if (VERBOSE) console.log(`[${snap.time}s] ${ev.type} ${ev.waveId ?? ev.civilianId ?? ev.targetId ?? ev.playerId ?? ""}`);
      }
    }
    // Per-client downed/potion bookkeeping from that client's own snapshot.
    for (const cl of clients) {
      if (!cl.snap) continue;
      const bot = botById.get(cl.playerId);
      if (bot) bookkeeping([bot], obsFromSnapshot(cl.snap));
    }
  }, 100);

  const deadline = startedAt + (MAX_SECONDS + 30) * 1000;
  let result = null;
  while (Date.now() < deadline) {
    await sleep(250);
    const r = clients.map((c) => c.result).find((x) => x && x.type === "mission.result");
    const st = clients[0].snap?.mission?.state;
    if (r) {
      result = r;
      break;
    }
    if (st === "failed" || st === "success") {
      // Wait briefly for the mission.result message.
      await sleep(600);
      result = clients.map((c) => c.result).find((x) => x && x.type === "mission.result") ?? null;
      if (result) break;
    }
  }
  clearInterval(timer);
  clearInterval(logTimer);
  const lastSnap = clients[0].snap;
  const walls = Math.round((Date.now() - startedAt) / 100) / 10;
  const waves = (lastSnap?.waves ?? []).map((w) => ({ id: w.id, spawned: Boolean(w.spawned), cleared: Boolean(w.cleared) }));
  const bossSnap = (lastSnap?.enemies ?? []).find((e) => String(e.enemyId) === "rusk");
  const summary = {
    kind: "coop_bot_ws",
    url: WS_URL,
    roomCode: code,
    encounterId: startMsg.encounterId,
    missionId: startMsg.missionId,
    width: startMsg.width,
    partySize: clients.length,
    heroes: clients.map((c) => [c.name, c.heroId]),
    wallSeconds: walls,
    result: result ? result.result : (lastSnap?.mission?.state ?? "timeout"),
    reason: result?.reason ?? "",
    stats: result?.stats ?? null,
    missionTimeSeconds: lastSnap?.time ?? 0,
    wavesSpawned: waves.filter((w) => w.spawned).length,
    wavesCleared: waves.filter((w) => w.cleared).length,
    wavesTotal: waves.length,
    wavesUnfinished: waves.filter((w) => !w.cleared).map((w) => w.id),
    civiliansRescued: lastSnap?.mission?.rescued ?? 0,
    civiliansTotal: lastSnap?.mission?.totalCivilians ?? 0,
    containersOpened: (lastSnap?.containers ?? []).filter((k) => !k.alive).length,
    containersTotal: (lastSnap?.containers ?? []).length,
    bossSeen: Boolean(bossSnap) || events.some((e) => e.type === "boss_spawn"),
    bossDead: Boolean(bossSnap && !bossSnap.alive),
    bots: bots.map((b) => {
      const p = (lastSnap?.players ?? []).find((q) => q.id === b.id);
      return { id: b.id, name: b.name, hero: b.heroId, deaths: b.deaths, potionsUsed: b.potionsUsed, shots: b.shots, casts: b.casts, hp: p ? p.hp : null, x: p ? Math.round(p.x) : null, downed: p ? Boolean(p.downed) : null };
    }),
    events,
    sync: (() => {
      const perClient = clients.map((c) => {
        const s = c.sync;
        const wall = s.firstAt > 0 && s.lastAt > s.firstAt ? (s.lastAt - s.firstAt) / 1000 : 0;
        return {
          name: c.name,
          snapshots: s.snaps,
          snapshotSeqGaps: s.gaps,
          duplicateOrOldSnapshots: s.dups,
          meanIntervalMs: s.gapN > 0 ? Math.round((s.sumGapMs / s.gapN) * 10) / 10 : 0,
          maxIntervalMs: s.maxGapMs,
          maxIntervalAtSimTime: s.maxGapAt,
          gapsOver250ms: s.longGaps,
          snapshotsPerSecond: wall > 0 ? Math.round((s.snaps / wall) * 10) / 10 : 0,
          simSeconds: Math.round(s.lastTime * 10) / 10,
          snapshotWallSeconds: Math.round(wall * 10) / 10,
          missionWallSeconds: s.startAt > 0 && s.resultAt > 0 ? Math.round((s.resultAt - s.startAt) / 100) / 10 : 0,
        };
      });
      const base = clients[0].sync.worlds;
      let compared = 0;
      let mismatches = 0;
      let missing = 0;
      for (let i = 1; i < clients.length; i += 1) {
        for (const [seq, sig] of base) {
          const other = clients[i].sync.worlds.get(seq);
          if (other === undefined) {
            missing += 1;
            continue;
          }
          compared += 1;
          if (other !== sig) mismatches += 1;
        }
      }
      return { perClient, worldSeqsCompared: compared, worldMismatches: mismatches, worldSeqsOnlySeenByHost: missing };
    })(),
    errors: clients.flatMap((c) => c.errors.map((e) => `${c.name}: ${e.code}: ${e.message}`)),
  };
  // Each client confirms the result.
  summary.resultSeenByAll = clients.every((c) => Boolean(c.result));
  for (const c of clients) {
    try {
      c.send({ type: "room.leave" });
    } catch {
      /* ignore */
    }
  }
  await sleep(300);
  for (const c of clients) c.close();
  return summary;
}

let summary;
if (WS_URL) summary = await runWs();
else summary = await runInproc();
const text = JSON.stringify(summary, null, 2);
console.log(text);
if (OUT) {
  mkdirSync(path.dirname(path.resolve(repoRoot, OUT)), { recursive: true });
  writeFileSync(path.resolve(repoRoot, OUT), text + "\n");
}
process.exit(0);
