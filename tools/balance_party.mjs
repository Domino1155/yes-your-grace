// Phase 10 party balance bot: drives the authoritative server simulation
// (MissionSim, full encounter m1_bandit_territory) with 2, 3 or 4 bot players
// that use the same input surface as real clients (move, aim, primary attack,
// ability 1, potion, interact, revive, jump). It measures clear time, deaths,
// rescues, loot, boss kill and party-size scaling.
//
// Usage (after `npm run build` in server/):
//   node tools/balance_party.mjs --players=4 --heroes=archer,templar,healer,berserker --seed=4242
//   node tools/balance_party.mjs --players=2 --heroes=archer,berserker --seconds=2400 --out=docs/evidence/x.json
//
// Output: summary JSON printed to stdout and written to --out (optional).
import path from "node:path";
import { mkdirSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { loadGameData } from "../server/dist/server/src/data/loader.js";
import { MissionSim } from "../server/dist/server/src/sim/mission.js";

const repoRoot = fileURLToPath(new URL("..", import.meta.url));
const data = loadGameData(path.join(repoRoot, "shared", "data"));
const DT = 1 / 30;

const args = Object.fromEntries(
  process.argv.slice(2).map((a) => {
    const m = a.match(/^--([^=]+)=(.*)$/);
    return m ? [m[1], m[2]] : [a.replace(/^--/, ""), "true"];
  }),
);
const PLAYERS = Number(args.players ?? 4);
const HEROES = String(args.heroes ?? "archer,templar,berserker,healer").split(",").slice(0, PLAYERS);
const SEED = Number(args.seed ?? 4242);
const MAX_SECONDS = Number(args.seconds ?? 2400);
const ENCOUNTER = String(args.encounter ?? "m1_bandit_territory");
const OUT = args.out ? String(args.out) : "";
const VERBOSE = args.verbose === "true";
const BOSS_ONLY = args.bossOnly === "true";

const heroDefs = new Map(data.heroes.heroes.map((h) => [h.id, h]));
const enemyDefs = new Map(data.enemies.enemies.map((e) => [e.id, e]));
const MELEE = new Set(["templar", "berserker"]);

function heroProfile(heroId) {
  const h = heroDefs.get(heroId);
  const primary = h.abilities.find((a) => a.inputSlot === "primary");
  const ability = h.abilities.find((a) => a.inputSlot === "ability1");
  const band = { min: 150, max: 250 };
  let want = { ...band };
  if (heroId === "berserker" || heroId === "templar") want = { min: 12, max: 50 };
  if (heroId === "healer") want = { min: 110, max: 200 };
  if (heroId === "mage") want = { min: 160, max: 320 };
  const bossWant = MELEE.has(heroId) ? { min: 20, max: 75 } : heroId === "healer" ? { min: 110, max: 260 } : { min: 200, max: 300 };
  return { id: heroId, melee: MELEE.has(heroId), primary, ability, want, bossWant, primaryId: primary.id, abilityId: ability.id };
}

const players = HEROES.map((heroId, i) => ({ id: `p${i + 1}`, name: `Bot${i + 1}`, heroId }));
const sim = new MissionSim(data, { encounterId: ENCOUNTER, missionId: "mission_1_bandit_territory", seed: SEED, tickRate: 30, snapshotRate: 20, players });

if (BOSS_ONLY) {
  // Boss measurement: start every bot inside the Rusk hall (the boss wave spawns
  // when a hero passes triggerX 13680). Waves at earlier trigger points also
  // spawn, but the bots fight the nearest enemy, which is Rusk.
  for (const p of players) {
    const pc = sim.players.get(p.id).c;
    pc.position.x = 13730 + (pc.position.x - 96);
    pc.position.y = sim.groundY;
  }
}

const bots = players.map((p, i) => ({
  id: p.id,
  prof: heroProfile(p.heroId),
  seq: 0,
  prevDowned: false,
  deaths: 0,
  prevPotions: 3,
  potionsUsed: 0,
  casts: 0,
  shots: 0,
  lastX: sim.players.get(p.id).c.position.x,
  stillT: 0,
  stuckTicks: 0,
  unstickT: 0,
  unstickPhase: 0,
  unstickDir: 0,
  potionLock: 0,
  ix: i,
}));

const timeline = [];
let lastLog = -100;
let bossSeen = false;
let bossMaxHp = 0;
let bossSpawnT = -1;
let bossDeadT = -1;
const enemySpawnHp = {};
const scaledLogged = new Set();

function centerOf(c) {
  const ctr = c.center();
  return { x: ctr.x, y: ctr.y };
}

function aliveEnemies() {
  return sim.enemies.filter((st) => st.c.alive && !st.c.downed && st.state !== "dead");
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

function chooseObjective(bot) {
  const c = sim.players.get(bot.id).c;
  const objs = [];
  for (const rec of sim.civilians.civilians) {
    if (rec.phase !== "rewarded") objs.push({ kind: "civ", x: rec.x, rec });
  }
  for (const id of sim.containerOrder) {
    const cs = sim.containers.get(id);
    if (!cs.opened) objs.push({ kind: "loot", x: cs.x, cs });
  }
  // closest ahead, else closest behind
  objs.sort((a, b) => a.x - b.x);
  if (objs.length === 0) return null;
  const ahead = objs.find((o) => o.x >= c.position.x - 10);
  return ahead ?? objs[objs.length - 1];
}

function stepBot(bot) {
  const p = sim.players.get(bot.id);
  const c = p.c;
  bot.seq += 1;
  bot.potionLock = Math.max(0, bot.potionLock - DT);
  const o = { seq: bot.seq, aimX: c.position.x + c.facing * 100, aimY: c.position.y - 30 };
  if (c.downed) {
    return input(bot.seq, o);
  }
  if (bot.unstickT > 0) {
    // Phase 1: step back for a short run-up. Phase 2: hop forward over the obstacle.
    bot.unstickT -= DT;
    if (bot.unstickT <= 0 && bot.unstickPhase === 1) {
      bot.unstickPhase = 2;
      bot.unstickT = 0.9;
    } else if (bot.unstickT <= 0) {
      bot.unstickPhase = 0;
    }
    o.move = bot.unstickPhase === 1 ? -bot.unstickDir : bot.unstickDir;
    o.jump = bot.unstickPhase === 2 || bot.unstickPhase === 1;
    return input(bot.seq, o);
  }

  // 1) Revive duty: a downed teammate.
  let downedMate = null;
  let downedDist = Infinity;
  for (const id of sim.playerOrder) {
    if (id === bot.id) continue;
    const mate = sim.players.get(id);
    if (mate && mate.connected && mate.c.downed) {
      const d = Math.abs(mate.c.position.x - c.position.x);
      if (d < downedDist) {
        downedDist = d;
        downedMate = mate;
      }
    }
  }
  if (downedMate) {
    if (downedDist <= 95) {
      if (c.potions > 0) {
        o.potion = true;
        o.move = 0;
        return input(bot.seq, o);
      }
      // If a different teammate is already reviving, help keep enemies off? Keep it simple: hold revive.
      o.revive = true;
      o.move = 0;
      return input(bot.seq, o);
    }
    o.move = Math.sign(downedMate.c.position.x - c.position.x);
    o.aimX = downedMate.c.position.x;
    o.aimY = downedMate.c.position.y - 30;
    return input(bot.seq, o);
  }

  const enemies = aliveEnemies();
  if (enemies.length > 0) {
    // nearest enemy to this bot
    let target = enemies[0];
    let bestD = Infinity;
    for (const st of enemies) {
      const d = Math.abs(st.c.position.x - c.position.x);
      if (d < bestD) {
        bestD = d;
        target = st;
      }
    }
    const tc = target.c;
    const dx = tc.position.x - c.position.x;
    const adx = Math.abs(dx);
    const dir = dx >= 0 ? 1 : -1;
    const isBoss = String(target.enemyId) === "rusk";
    const want = isBoss ? bot.prof.bossWant : bot.prof.want;
    let axis = 0;
    const pending = String(target.attack?.id ?? "");
    const winding = target.state === "windup" && (pending.includes("charge") || pending.includes("slam") || pending.includes("whirl") || pending.includes("cleave") || pending.includes("smash") || pending.includes("slash"));
    if (winding) {
      // step away from a telegraphed attack, but never into the map edge
      axis = -dir;
      if (c.position.x < 40) axis = 1;
      if (c.position.x > sim.width - 40) axis = -1;
    } else if (adx < want.min) axis = -dir;
    else if (adx > want.max) axis = dir;
    const trend = centerOf(tc);
    o.aimX = trend.x;
    o.aimY = trend.y;

    const primaryRange = Number(bot.prof.primary.range ?? 100) * 0.9;
    const inReach = bot.prof.melee ? adx <= Math.max(primaryRange, 40) : adx <= 640;
    if (inReach && Number(c.cooldownOf?.(bot.prof.primaryId) ?? 0) <= 0 && !sim.engine.isCasting(c.id)) {
      o.primary = true;
      bot.shots += 1;
    }
    // Ability decision
    const abId = bot.prof.abilityId;
    const ready = Number(c.cooldownOf(abId)) <= 0;
    const manaOk = c.stats.mana >= Number(bot.prof.ability.manaCost ?? 0);
    if (ready && manaOk && !sim.engine.isCasting(c.id) && !winding) {
      let use = false;
      let nearAllyHurt = false;
      for (const id of sim.playerOrder) {
        const mate = sim.players.get(id);
        if (mate && mate.connected && !mate.c.downed && Math.abs(mate.c.position.x - c.position.x) <= 100 && mate.c.stats.hp < mate.c.stats.maxHp() * 0.7) nearAllyHurt = true;
      }
      switch (bot.prof.id) {
        case "healer":
          use = c.stats.hp < c.stats.maxHp() * 0.7 || nearAllyHurt;
          break;
        case "templar":
          use = c.stats.hp < c.stats.maxHp() * 0.85 || nearAllyHurt;
          break;
        case "berserker":
          use = adx <= 110;
          break;
        case "mage":
          use = adx <= 300;
          break;
        default:
          use = adx <= 380;
      }
      if (use) {
        o.ability = true;
        bot.casts += 1;
      }
    }
    if (c.stats.hp < c.stats.maxHp() * 0.45 && c.potions > 0 && bot.potionLock <= 0) {
      o.potion = true;
      bot.potionLock = 0.6;
    }
    o.move = axis;
    // jump over solids when blocked (handled by the progress tracker below)
    return input(bot.seq, o);
  }

  // 2) Exploration: objectives or walk right toward the next trigger.
  const obj = chooseObjective(bot);
  if (!obj) {
    o.move = 1;
    return input(bot.seq, o);
  }
  if (obj.kind === "civ") {
    const rec = obj.rec;
    const ropeAlive = rec.rope && rec.rope.alive && rec.rope.stats.hp > 0;
    if (ropeAlive) {
      const rope = rec.rope;
      const stopX = rope.position.x - (bot.prof.melee ? 42 : 34);
      const dxr = stopX - c.position.x;
      const tc = centerOf(rope);
      o.aimX = tc.x;
      o.aimY = tc.y;
      if (Math.abs(dxr) > 5) o.move = Math.sign(dxr);
      else {
        const rr = Number(bot.prof.primary.range ?? 100) * 0.9;
        if (sim.engine.isCasting(c.id)) return input(bot.seq, o);
        if (Math.abs(rope.position.x - c.position.x) <= rr + 14 && Number(c.cooldownOf(bot.prof.primaryId)) <= 0) {
          o.primary = true;
          bot.shots += 1;
        }
      }
    } else if (rec.phase === "waiting") {
      const dxc = rec.x - c.position.x;
      if (Math.abs(dxc) > 30) o.move = Math.sign(dxc);
      else {
        o.interact = bot.seq % 3 !== 0; // press / release edges
      }
    }
    return input(bot.seq, o);
  }
  const cs = obj.cs;
  if (cs.def?.openMethod === "interact") {
    const dxc = cs.x - c.position.x;
    if (Math.abs(dxc) > 6) o.move = Math.sign(dxc);
    else o.interact = true;
    return input(bot.seq, o);
  }
  const target = cs.c;
  if (!target || !target.alive || target.stats.hp <= 0) return input(bot.seq, o);
  const stopX = cs.x - (bot.prof.melee ? 42 : 36);
  const dxc = stopX - c.position.x;
  const tc = centerOf(target);
  o.aimX = tc.x;
  o.aimY = tc.y;
  if (Math.abs(dxc) > 5) o.move = Math.sign(dxc);
  else if (!sim.engine.isCasting(c.id) && Number(c.cooldownOf(bot.prof.primaryId)) <= 0) {
    o.primary = true;
    bot.shots += 1;
  }
  return input(bot.seq, o);
}

function log(event, extra = {}) {
  const item = { t: Math.round(sim.time * 100) / 100, event, ...extra };
  timeline.push(item);
  if (VERBOSE) console.log(`[${item.t.toFixed(1)} s] ${event} ${JSON.stringify(extra)}`);
}

let ticks = 0;
const maxTicks = Math.floor((MAX_SECONDS * sim.tickRate));
while (sim.state === "active" && ticks < maxTicks && !(BOSS_ONLY && bossDeadT >= 0)) {
  ticks += 1;
  for (const bot of bots) {
    const p = sim.players.get(bot.id);
    const c = p.c;
    const cmd = stepBot(bot);
    // progress tracker: jump when blocked, probe backwards when still stuck
    if (c.downed) {
      bot.stillT = 0;
      bot.stuckTicks = 0;
    } else if (cmd.move !== 0) {
      if (Math.abs(c.position.x - bot.lastX) < 0.25) bot.stillT += DT;
      else {
        bot.stillT = 0;
        bot.lastX = c.position.x;
      }
      if (bot.stillT > 0.25) {
        bot.stuckTicks += 1;
        if (bot.stuckTicks % 20 < 4) cmd.jump = true;
      }
      if (bot.stillT > 2.2) {
        bot.stillT = 0;
        bot.stuckTicks = 0;
        bot.unstickT = Math.max(0.2, 74 / Math.max(60, c.stats.moveSpeed()));
        bot.unstickPhase = 1;
        bot.unstickDir = Math.sign(cmd.move);
      }
    } else {
      bot.stillT = 0;
      bot.lastX = c.position.x;
    }
    sim.queueInput(bot.id, cmd);
  }
  sim.step(DT);
  const events = sim.drainEvents();
  for (const ev of events) {
    if (ev.type === "wave_spawned") log("wave_spawned", { wave: ev.waveId, count: ev.count });
    else if (ev.type === "boss_spawn" || ev.type === "boss_phase" || ev.type === "boss_defeated") log(ev.type, { phase: ev.phase ?? "" });
    else if (ev.type === "mission_success" || ev.type === "mission_failed") log(ev.type, { reason: ev.reason ?? "" });
    else if (ev.type === "civilian_rescued") log("civilian_rescued", { civilianId: ev.civilianId });
    else if (ev.type === "enemy_spawned") {
      enemySpawnHp[ev.enemyId] = ev.maxHp;
    }
  }
  for (const bot of bots) {
    const p = sim.players.get(bot.id);
    const c = p.c;
    if (c.downed && !bot.prevDowned) {
      bot.deaths += 1;
      log("downed", { player: bot.id });
    } else if (!c.downed && bot.prevDowned) {
      log("revived", { player: bot.id });
    }
    bot.prevDowned = c.downed;
    if (c.potions < bot.prevPotions) bot.potionsUsed += bot.prevPotions - c.potions;
    bot.prevPotions = c.potions;
  }
  // Boss bookkeeping (rusk is the last wave).
  const rusk = sim.enemies.find((st) => String(st.enemyId) === "rusk");
  if (rusk) {
    if (!bossSeen) {
      bossSeen = true;
      bossSpawnT = sim.time;
      bossMaxHp = rusk.c.stats.maxHp();
      const wave = sim.waves[sim.waves.length - 1];
      log("boss_spawn", { maxHp: bossMaxHp, wave: wave?.id ?? "" });
      const wp = "p1";
      if (scaledLogged.size < 6) {
        scaledLogged.add("boss");
        void wp;
      }
    }
    if (rusk.state === "dead" && bossDeadT < 0) {
      bossDeadT = sim.time;
      log("boss_dead", { at: Math.round(sim.time * 100) / 100 });
    }
    if (rusk.state === "dead" || (sim.waves[sim.waves.length - 1]?.cleared && bossDeadT < 0)) {
      if (bossDeadT < 0) bossDeadT = sim.time;
    }
  }
  if (sim.time - lastLog >= 60) {
    lastLog = sim.time;
    const xs = bots.map((b) => Math.round(sim.players.get(b.id).c.position.x));
    log("progress", { x: xs, enemies: aliveEnemies().length, wavesCleared: sim.waves.filter((w) => w.cleared).length });
  }
}

const waves = sim.waves.map((w) => ({ id: w.id, spawned: w.spawned, cleared: w.cleared }));
const firstWave = sim.enemies.find((st) => String(st.enemyId) === "bandit_swordsman");
const summary = {
  phase: 10,
  kind: "party_bot",
  encounterId: sim.encounterId,
  partySize: PLAYERS,
  heroes: HEROES,
  seed: SEED,
  state: sim.state,
  failReason: sim.failReason,
  simSeconds: Math.round(sim.time * 100) / 100,
  simMinutes: Math.round((sim.time / 60) * 100) / 100,
  wavesSpawned: waves.filter((w) => w.spawned).length,
  wavesCleared: waves.filter((w) => w.cleared).length,
  wavesTotal: waves.length,
  wavesUnfinished: waves.filter((w) => !w.cleared).map((w) => w.id),
  civiliansRescued: sim.civilians.civilians.filter((r) => r.phase === "rewarded").length,
  civiliansTotal: sim.civilians.civilians.length,
  containersOpened: [...sim.containers.values()].filter((c) => c.opened).length,
  containersTotal: sim.containers.size,
  bossSeen,
  bossMaxHp,
  bossSpawnT: Math.round(bossSpawnT * 100) / 100,
  bossDeadT: Math.round(bossDeadT * 100) / 100,
  firstSwordsmanSpawnHp: enemySpawnHp["bandit_swordsman"] ?? firstWave?.c?.stats?.maxHp() ?? null,
  enemySpawnHp,
  bot: Object.fromEntries(bots.map((b) => [b.id, {
    hero: b.prof.id,
    deaths: b.deaths,
    potionsUsed: b.potionsUsed,
    potionsLeft: sim.players.get(b.id).c.potions,
    shots: b.shots,
    casts: b.casts,
    hpLeft: Math.round(sim.players.get(b.id).c.stats.hp),
    x: Math.round(sim.players.get(b.id).c.position.x),
    downed: sim.players.get(b.id).c.downed,
  }])),
  timeline: timeline.filter((e) => e.event !== "progress"),
};
console.log(JSON.stringify({ ...summary, timeline: undefined }, null, 2));
if (OUT) {
  mkdirSync(path.dirname(path.resolve(repoRoot, OUT)), { recursive: true });
  writeFileSync(path.resolve(repoRoot, OUT), JSON.stringify(summary, null, 2));
}
process.exit(0);
