// Phase 10: final QA checks for balance, party scaling, boss scaling and the
// terrain/physics fixes made in the release phase.
import assert from "node:assert/strict";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { loadGameData } from "../server/dist/server/src/data/loader.js";
import { MissionSim } from "../server/dist/server/src/sim/mission.js";
import { CombatRules, CombatEngine, Combatant } from "../server/dist/server/src/sim/combat.js";

const repoRoot = fileURLToPath(new URL("..", import.meta.url));
const data = loadGameData(path.join(repoRoot, "shared", "data"));
const HEROES = ["archer", "templar", "berserker", "healer"];
const DT = 1 / 30;

function near(actual, expected, tol, msg = "") {
  assert.ok(Math.abs(actual - expected) <= tol, `${msg} expected ${expected} +/- ${tol}, got ${actual}`);
}

function makeSim(players, { encounterId = "m1_forest_road_slice", seed = 4242, simData = data } = {}) {
  return new MissionSim(simData, { encounterId, missionId: "mission_1_bandit_territory", seed, tickRate: 30, players });
}

function party(n) {
  return HEROES.slice(0, n).map((heroId, i) => ({ id: `p${i + 1}`, name: `P${i + 1}`, heroId }));
}

function idle(seq) {
  return { seq, move: 0, aimX: 0, aimY: 0, jump: false, primary: false, ability: false, potion: false, interact: false, revive: false, crouch: false, block: false, dash: false };
}

/** Moves every player to x and steps until a wave has spawned; returns the spawned enemies by enemy id. */
function spawnAt(sim, x, ticks = 20) {
  let seq = 0;
  for (const id of sim.playerOrder) sim.players.get(id).c.position.x = x;
  for (let i = 0; i < ticks; i += 1) {
    seq += 1;
    for (const id of sim.playerOrder) sim.queueInput(id, idle(seq));
    sim.step(DT);
  }
  return sim.enemies;
}

function enemy(sim, id) {
  return sim.enemies.find((st) => String(st.enemyId) === id);
}

test("jump apex is the same at 30 Hz (server) and 60 Hz (client): about 45 px", () => {
  const apexAt = (dt) => {
    const engine = new CombatEngine(new CombatRules(), 1);
    engine.bounds = { x: 0, y: 0, w: 2600, h: 360 };
    const m = Combatant.fromHero("m", { id: "archer", name: "Archer", stats: { maxHp: 90, moveSpeed: 250, critChance: 0 }, abilities: [] }, new CombatRules());
    engine.addCombatant(m, { x: 100, y: 320 }, 1);
    engine.applyMovement(m, dt, 0, true, false);
    let minY = m.position.y;
    for (let i = 0; i < Math.round(1.2 / dt); i += 1) {
      engine.applyMovement(m, dt, 0, false, false);
      minY = Math.min(minY, m.position.y);
    }
    return 320 - minY;
  };
  const at30 = apexAt(1 / 30);
  const at60 = apexAt(1 / 60);
  near(at30, 45.3, 0.4, "30 Hz apex");
  near(at60, 45.4, 0.4, "60 Hz apex");
  assert.ok(Math.abs(at30 - at60) < 0.5, `apex must not depend on tick rate (30 Hz ${at30}, 60 Hz ${at60})`);
});

test("the 40 px camp posts of the full mission are passable at 30 Hz", () => {
  const sim = makeSim(party(1), { encounterId: "m1_bandit_territory" });
  const c = sim.players.get("p1").c;
  c.position.x = 5120;
  c.position.y = 320;
  for (let i = 0; i < 70; i += 1) {
    sim.queueInput("p1", { ...idle(i + 1), move: 1, jump: true, aimX: 6000, aimY: 300 });
    sim.step(DT);
  }
  assert.ok(c.position.x > 5200, `hero must clear camp_post_l at 5180 (x=${c.position.x})`);
});

test("return stairs allow walking back over the camp deck and the cave deck", () => {
  for (const [startX, limit, label] of [[5950, 5300, "camp"], [10400, 10000, "cave"]]) {
    const sim = makeSim(party(1), { encounterId: "m1_bandit_territory" });
    const c = sim.players.get("p1").c;
    c.position.x = startX;
    c.position.y = 320;
    for (let i = 0; i < 150; i += 1) {
      sim.queueInput("p1", { ...idle(i + 1), move: -1 });
      sim.step(DT);
    }
    assert.ok(c.position.x < limit, `${label}: hero must be able to walk back left (x=${c.position.x})`);
  }
});

test("the camp watch deck and the cave deck are solid raised decks: no gap under them", () => {
  const sim = makeSim(party(1), { encounterId: "m1_bandit_territory" });
  const terrain = sim.terrain;
  assert.ok(terrain, "the full mission has terrain");
  assert.equal(terrain.platforms.length, 1, "only path_deck_a stays a one-way deck");
  // No Crouch + Jump drop under the camp or the cave deck.
  assert.ok(Number.isNaN(terrain.dropFloor(5720, 250)), "no drop through the camp watch deck");
  assert.ok(Number.isNaN(terrain.dropFloor(10160, 272)), "no drop through the cave deck");
  // The deck base blocks a body at ground level and a jumping body.
  near(terrain.blockX(5630, 5700, 320, 10, true), 5640, 0.001, "camp deck base blocks a walking body");
  near(terrain.blockX(5630, 5700, 280, 10, false), 5640, 0.001, "camp deck base blocks a jumping body");
  near(terrain.blockX(10090, 10160, 320, 10, true), 10110, 0.001, "cave deck base blocks a walking body");
  // A fall over a deck lands on its top, never inside the base.
  near(terrain.landFloor(5720, 240, 310), 250, 0.001, "a fall over the camp deck lands on its top");
  near(terrain.landFloor(10160, 260, 310), 272, 0.001, "a fall over the cave deck lands on its top");
  // The camp guards and the cave archer spawn on the deck top, not inside the base,
  // and they stay on the deck while they stand idle.
  for (const [waveId, enemyId, x, top] of [
    ["outer_camp_1", "bandit_swordsman", 5720, 250],
    ["outer_camp_1", "bandit_archer", 5790, 250],
    ["cave_1", "bandit_archer", 10200, 272],
  ]) {
    const w = sim.waves.find((wave) => wave.id === waveId);
    assert.ok(w, `wave ${waveId} exists`);
    sim.spawnWave(w);
    const st = sim.enemies.find((e) => String(e.enemyId) === enemyId && Math.abs(e.c.position.x - x) < 20);
    assert.ok(st, `${waveId}: ${enemyId} near x ${x} spawned`);
    near(st.c.position.y, top, 0.5, `${enemyId} near x ${x} spawns on the deck top`);
  }
  const campGuards = sim.enemies.filter((e) => Math.abs(e.c.position.x - 5720) < 20 || Math.abs(e.c.position.x - 5790) < 20);
  const caveArcher = sim.enemies.find((e) => String(e.enemyId) === "bandit_archer" && Math.abs(e.c.position.x - 10200) < 20);
  for (let i = 0; i < 30; i += 1) {
    sim.queueInput("p1", idle(i + 1));
    sim.step(DT);
  }
  // Standing on the watch deck: both camp guards stay on the deck top.
  for (const st of campGuards) {
    near(st.c.position.y, 250, 0.5, `${st.enemyId} stays on the camp watch deck top after 1 s`);
  }
  // The cave archer patrols over the deck top and the right stairs; it is never
  // inside the deck base (over the base x range it must stand on the top, y 272).
  assert.ok(caveArcher, "cave archer exists");
  assert.ok(caveArcher.c.onGround, "the cave archer stands on the deck or the stairs");
  if (caveArcher.c.position.x >= 10120 && caveArcher.c.position.x <= 10200) {
    near(caveArcher.c.position.y, 272, 0.5, "the cave archer over the deck base stands on its top");
  }
  const insideBase = caveArcher.c.position.x > 10120.5 && caveArcher.c.position.x < 10200 - 0.5 && caveArcher.c.position.y > 272.5;
  assert.ok(!insideBase, `the cave archer is never inside the cave deck base (x=${caveArcher.c.position.x}, y=${caveArcher.c.position.y})`);
});

/** Spawns one named wave directly (same code path as the trigger). */
function spawnWave(sim, waveId) {
  const w = sim.waves.find((wave) => wave.id === waveId);
  assert.ok(w, `wave ${waveId} exists`);
  sim.spawnWave(w);
  sim.step(DT);
}

test("party scaling: enemy HP is 1.0x / 1.6x / 2.2x / 2.8x for 1-4 players, damage stays at baseline", () => {
  const expected = { 1: 1.0, 2: 1.6, 3: 2.2, 4: 2.8 };
  const base = { bandit_swordsman: 27.5, bandit_archer: 20, bandit_brute: 80, bandit_commander: 110 };
  const damage = {};
  for (const n of [1, 2, 3, 4]) {
    const sim = makeSim(party(n));
    // The online room layout (slice): four waves with every bandit archetype.
    for (const wid of ["trail_guard", "camp_defenders", "brute_guard", "command_post"]) spawnWave(sim, wid);
    for (const [id, hp] of Object.entries(base)) {
      const st = enemy(sim, id);
      assert.ok(st, `party ${n}: ${id} must have spawned`);
      near(st.c.stats.maxHp(), hp * expected[n], 0.01, `party ${n} ${id} HP`);
      damage[`${n}:${id}`] = st.c.stats.damage();
    }
  }
  for (const id of Object.keys(base)) {
    for (const n of [2, 3, 4]) assert.equal(damage[`${n}:${id}`], damage[`1:${id}`], `${id} damage must not scale with party size`);
  }
  assert.equal(damage["1:bandit_swordsman"], 10);
  assert.equal(damage["1:bandit_brute"], 18);
});

test("full mission: regular enemies use encounter HP x party HP, the boss uses its own bossHp column", () => {
  const enemyHp = { 1: 1.0, 2: 1.6, 3: 2.2, 4: 2.8 };
  const bossHp = { 1: 1.0, 2: 1.6, 3: 2.2, 4: 2.8 };
  for (const n of [1, 2, 3, 4]) {
    const sim = makeSim(party(n), { encounterId: "m1_bandit_territory" });
    spawnAt(sim, 1120);
    const sw = enemy(sim, "bandit_swordsman");
    near(sw.c.stats.maxHp(), 27.5 * enemyHp[n] * 2.0, 0.01, `party ${n} swordsman HP (x2.0 encounter tuning)`);
    spawnAt(sim, 13730, 20);
    const rusk = enemy(sim, "rusk");
    assert.ok(rusk, `party ${n}: Rusk must spawn at the boss trigger`);
    near(rusk.c.stats.maxHp(), 1800 * bossHp[n], 0.01, `party ${n} Rusk HP`);
    assert.equal(rusk.c.stats.damage(), 24, "Rusk base damage is not scaled");
  }
});

test("boss HP column is independent from the enemy HP column", () => {
  const custom = structuredClone(data);
  for (const entry of custom.balance.partySizeScaling) {
    if (entry.partySize === 2) {
      entry.enemyHp = 3.0;
      entry.bossHp = 1.2;
    }
  }
  const sim = makeSim(party(2), { encounterId: "m1_bandit_territory", simData: custom });
  spawnAt(sim, 1120);
  near(enemy(sim, "bandit_swordsman").c.stats.maxHp(), 27.5 * 3.0 * 2.0, 0.01, "swordsman uses enemyHp");
  spawnAt(sim, 13730, 20);
  near(enemy(sim, "rusk").c.stats.maxHp(), 1800 * 1.2, 0.01, "Rusk uses bossHp");
});

test("encounter HP tuning: the slice keeps 1.0x base HP for online rooms", () => {
  const sim = makeSim(party(1));
  spawnWave(sim, "trail_guard");
  near(enemy(sim, "bandit_swordsman").c.stats.maxHp(), 27.5, 0.01, "slice swordsman HP");
});

test("first camp: forest_trail_2 arms only after forest_trail_1 is cleared (no 7-bandit pile-up)", () => {
  const sim = makeSim(party(2), { encounterId: "m1_bandit_territory" });
  const wave = (id) => sim.waves.find((w) => w.id === id);
  for (const p of sim.players.values()) {
    p.c.stats.baseMaxHp = 9000;
    p.c.stats.hp = 9000;
  }
  let seq = 0;
  const step = (ticks) => {
    for (let i = 0; i < ticks; i += 1) {
      seq += 1;
      for (const id of sim.playerOrder) sim.queueInput(id, idle(seq));
      sim.step(DT);
    }
  };
  // Both players stand past both first-camp triggers (x 780 and x 1180).
  for (const id of sim.playerOrder) sim.players.get(id).c.position.x = 1260;
  step(90); // 3 s
  assert.equal(wave("forest_trail_1").spawned, true, "wave 1 spawns in the first camp");
  assert.equal(wave("forest_trail_2").spawned, false, "wave 2 does not spawn while wave 1 is alive");
  assert.equal(wave("forest_trail_2").delayLeft, -1, "wave 2 is not armed while wave 1 is alive");
  assert.equal(sim.enemies.filter((e) => e.wave === "forest_trail_2").length, 0, "no wave 2 bandits on the field");
  assert.equal(sim.enemies.filter((e) => e.wave === "forest_trail_1" && e.c.alive).length, 3, "only the 3 wave 1 bandits are alive");
  // Clear wave 1: wave 2 arms and spawns after its delay.
  for (const e of sim.enemies) {
    if (e.wave === "forest_trail_1") e.c.takeDamage(null, { baseDamage: 99999, damageType: "true" }, { source_id: "test" });
  }
  step(30); // 1 s
  assert.equal(wave("forest_trail_1").cleared, true, "wave 1 is cleared");
  assert.equal(wave("forest_trail_2").spawned, true, "wave 2 spawns after wave 1 is cleared (delay 0.6 s)");
  assert.equal(sim.enemies.filter((e) => e.wave === "forest_trail_2" && e.c.alive).length, 4, "4 wave 2 bandits spawn");
});
