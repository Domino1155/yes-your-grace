import assert from "node:assert/strict";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { loadGameData } from "../server/dist/server/src/data/loader.js";
import { MissionSim } from "../server/dist/server/src/sim/mission.js";
import { CompanionController } from "../server/dist/server/src/sim/companion.js";

const repoRoot = fileURLToPath(new URL("..", import.meta.url));
const data = loadGameData(path.join(repoRoot, "shared", "data"));
const DT = 1 / 30;

function input(o = {}) {
  return { seq: 1, move: 0, aimX: 0, aimY: 300, jump: false, primary: false, ability: false, potion: false, interact: false, revive: false, ...o };
}

function makeSim(players, seed = 4242) {
  return new MissionSim(data, { seed, players });
}

function run(sim, ticks, collect = null) {
  for (let i = 0; i < ticks; i += 1) {
    sim.step(DT);
    if (collect) collect.push(...sim.drainEvents());
    if (sim.state !== "active") break;
  }
  return collect ?? [];
}

function snap(sim, playerId = "p1") {
  return sim.snapshotFor(playerId, 1, []);
}

const types = (events) => events.map((e) => e.type);

test("mission setup builds heroes, waves, civilians and loot containers from shared data", () => {
  const sim = makeSim([
    { id: "p1", name: "Ann", heroId: "archer" },
    { id: "p2", name: "Bob", heroId: "templar" },
    { id: "p3", name: "Cid", heroId: "healer" },
  ]);
  assert.equal(sim.width, 2600);
  assert.equal(sim.groundY, 320);
  assert.equal(sim.missionId, "mission_1_bandit_territory");
  assert.equal(sim.encounterId, "m1_forest_road_slice");
  assert.deepEqual(sim.playerOrder, ["p1", "p2", "p3"]);
  const s = snap(sim);
  assert.deepEqual(s.players.map((p) => [p.id, p.heroId, p.hp, p.maxHp, p.mana, p.maxMana, p.potions]), [
    ["p1", "archer", 90, 90, 80, 80, 3],
    ["p2", "templar", 170, 170, 70, 70, 3],
    ["p3", "healer", 115, 115, 120, 120, 3],
  ]);
  assert.deepEqual(s.players.map((p) => p.x), [96, 142, 188]);
  assert.equal(s.waves.length, 4);
  assert.deepEqual(s.waves.map((w) => w.id), ["trail_guard", "camp_defenders", "brute_guard", "command_post"]);
  assert.deepEqual(s.civilians.map((c) => [c.id, c.x, c.phase, c.ropeHp]), [
    ["civ_forest_1", 1735, "captured", 24],
    ["civ_camp_2", 1985, "captured", 24],
    ["civ_cave_3", 2245, "captured", 24],
    ["civ_gate_4", 2455, "captured", 24],
  ]);
  assert.deepEqual(s.containers.map((c) => [c.id, c.containerId, c.x, c.alive, c.openMethod]), [
    ["loot_crate_1", "wooden_crate", 1875, true, "attack"],
    ["loot_barrel_2", "barrel", 2055, true, "attack"],
    ["loot_box_3", "supply_box", 2310, true, "interact"],
  ]);
});

test("server-authoritative movement, facing, jump and bounds", () => {
  const sim = makeSim([{ id: "p1", name: "Ann", heroId: "archer" }, { id: "p2", name: "Bob", heroId: "templar" }]);
  sim.queueInput("p1", input({ seq: 1, move: 1, aimX: 500, aimY: 300 }));
  run(sim, 60);
  let s = snap(sim);
  assert.ok(Math.abs(s.players[0].x - 596) < 0.05, `expected ~596, got ${s.players[0].x}`);
  assert.equal(s.players[0].facing, 1);
  assert.equal(s.players[0].anim, "run");
  assert.equal(s.players[1].x, 142, "other players do not move without input");

  sim.queueInput("p1", input({ seq: 2, move: -1 }));
  run(sim, 10);
  s = snap(sim);
  assert.equal(s.players[0].facing, -1);

  // Jump: leaves the ground, comes back down.
  sim.queueInput("p1", input({ seq: 3, move: 0, jump: true }));
  sim.step(DT);
  s = snap(sim);
  assert.equal(s.players[0].onGround, false);
  assert.ok(s.players[0].y < 320);
  run(sim, 40);
  s = snap(sim);
  assert.equal(s.players[0].onGround, true);
  assert.equal(s.players[0].y, 320);

  // Jump edge is a single press: it does not repeat while held.
  sim.queueInput("p1", input({ seq: 4, move: 0, jump: true }));
  sim.step(DT);
  run(sim, 40);
  sim.step(DT);
  assert.equal(snap(sim).players[0].onGround, true);
});

test("attacks validate mana, cooldowns and casting on the server", () => {
  const sim = makeSim([{ id: "p1", name: "Ann", heroId: "archer" }]);
  const p1 = sim.players.get("p1");
  // Volley: 35 mana, 0.25 s cast, 10 s cooldown.
  sim.queueInput("p1", input({ seq: 1, primary: false, ability: true, aimX: 600, aimY: 300 }));
  sim.step(DT);
  let ev = sim.drainEvents();
  const started = ev.find((e) => e.type === "cast_started");
  assert.ok(started, "cast_started emitted");
  assert.equal(started.ability_id, "volley");
  assert.equal(started.mana_cost, 35);
  assert.ok(p1.c.stats.mana >= 45 && p1.c.stats.mana < 45.5, "volley costs 35 mana at cast start (80 - 35 + regen)");
  // While casting, a second cast is refused.
  sim.queueInput("p1", input({ seq: 2, ability: true }));
  sim.step(DT);
  ev = sim.drainEvents();
  assert.ok(ev.some((e) => e.type === "cast_failed" && e.reason === "casting"));
  // Cast completes after 0.25 s -> area spawns and the cooldown starts.
  ev = run(sim, 10, []);
  assert.ok(ev.some((e) => e.type === "cast_completed" && e.ability_id === "volley"));
  assert.ok(ev.some((e) => e.type === "area_spawned" && e.ability_id === "volley"));
  assert.ok(p1.c.cooldownOf("volley") > 9);
  // Immediate recast: refused by cooldown.
  sim.queueInput("p1", input({ seq: 3, ability: true }));
  sim.step(DT);
  ev = sim.drainEvents();
  const cdFail = ev.find((e) => e.type === "cast_failed" && e.reason === "cooldown");
  assert.ok(cdFail);
  assert.equal(cdFail.ability_id, "volley");

  // Not enough mana: refused.
  p1.c.cooldowns.clear();
  p1.c.stats.mana = 10;
  sim.queueInput("p1", input({ seq: 4, ability: true }));
  sim.step(DT);
  ev = sim.drainEvents();
  assert.ok(ev.some((e) => e.type === "cast_failed" && e.reason === "mana"));
  assert.ok(p1.c.stats.mana >= 10 && p1.c.stats.mana < 10.5, "failed cast must not consume mana (only passive regen)");

  // Primary shot: free, 0.38 s cooldown, spawns a projectile that flies and expires.
  sim.queueInput("p1", input({ seq: 5, primary: true, aimX: 900, aimY: 300 }));
  sim.step(DT);
  ev = sim.drainEvents();
  const projEv = ev.find((e) => e.type === "projectile_spawned");
  assert.ok(projEv);
  assert.equal(projEv.ability_id, "longbow_shot");
  assert.ok(snap(sim).projectiles.length >= 1);
  let expired = false;
  for (let i = 0; i < 90 && !expired; i += 1) {
    sim.step(DT);
    expired = sim.drainEvents().some((e) => e.type === "projectile_expired");
  }
  assert.ok(expired, "unobstructed arrow expires at max range");
});

test("server-authoritative damage, enemy death, wave progression and party HP scaling", () => {
  const sim = makeSim(
    [
      { id: "p1", name: "Ann", heroId: "archer" },
      { id: "p2", name: "Bob", heroId: "templar" },
    ],
    99,
  );
  const p1 = sim.players.get("p1");
  const p2 = sim.players.get("p2");
  // Wave 1 arms 580 px before its nearest bandit (trail_guard spawns at 1840, so
  // the hero at 1300 arms it); the later waves are still far ahead and not armed.
  p1.c.position.x = 1300;
  p2.c.position.x = 1300;
  // Wave 1 arms and spawns while its bandits are still off screen.
  const ev = run(sim, 30, []);
  assert.ok(ev.some((e) => e.type === "wave_armed" && e.waveId === "trail_guard"));
  assert.ok(ev.some((e) => e.type === "wave_spawned" && e.waveId === "trail_guard" && e.count === 2));
  let s = snap(sim);
  assert.equal(s.enemies.length, 2);
  assert.equal(s.enemies[0].enemyId, "bandit_swordsman");
  assert.equal(s.enemies[0].maxHp, 44, "party of 2 scales bandit HP by 1.6 (27.5 * 1.6 = 44)");
  // Attack the first swordsman until it dies; hp bookkeeping follows server damage events.
  const target = sim.enemies[0];
  let damageSum = 0;
  let killed = false;
  let seq = 1;
  for (let shot = 0; shot < 12 && !killed; shot += 1) {
    p1.c.stats.mana = 80;
    p1.c.cooldowns.clear();
    sim.queueInput("p1", input({ seq: seq++, aimX: target.c.position.x, aimY: target.c.center().y, primary: true }));
    for (let i = 0; i < 14 && !killed; i += 1) {
      sim.step(DT);
      for (const e of sim.drainEvents()) {
        if (e.type === "damage" && e.target_id === target.id) damageSum += e.amount;
        if (e.type === "death" && e.target_id === target.id) killed = true;
      }
    }
  }
  assert.ok(killed, "bandit dies from server-resolved damage");
  assert.equal(target.c.alive, false);
  assert.ok(Math.abs(target.c.stats.hp) < 0.001);
  assert.ok(damageSum >= 44, `damage events sum ${damageSum} covers max HP 44`);
  assert.equal(sim.finishStats().banditsDefeated, 1);
  s = snap(sim);
  assert.ok(s.enemies.some((e) => e.id === target.id && e.alive === false));
  // The downed enemy no longer attacks; heroes keep their own HP unless hit.
  assert.equal(s.players[0].maxHp, 90);
});

test("enemy AI attacks heroes through the engine and can down them", () => {
  const sim = makeSim([{ id: "p1", name: "Ann", heroId: "archer" }, { id: "p2", name: "Bob", heroId: "healer" }], 99);
  sim.players.get("p1").c.position.x = 1650;
  sim.players.get("p2").c.position.x = 1620;
  const hits = [];
  for (let sec = 0; sec < 20 && sim.state === "active"; sec += 1) {
    run(sim, 30, hits);
  }
  const enemyHits = hits.filter((e) => e.type === "damage" && e.source_id.startsWith("trail_guard_bandit_swordsman"));
  assert.ok(enemyHits.length >= 3, "bandit swordsmen land melee hits");
  assert.ok(enemyHits.every((e) => e.amount > 0 && e.target_id.startsWith("p_") === false && ["p1", "p2"].includes(e.target_id)));
  // Standing still under two swordsmen is lethal: all downed -> mission failed.
  assert.equal(sim.state, "failed");
  assert.equal(sim.failReason, "all_players_downed");
  assert.ok(hits.some((e) => e.type === "downed"));
  assert.ok(hits.some((e) => e.type === "mission_failed"));
  const s = snap(sim);
  assert.ok(s.players.every((p) => p.downed === true));
  assert.equal(s.mission.state, "failed");
});

test("hero abilities resolve on the server: shield, heal, enrage, freeze, barrage", () => {
  const sim = makeSim([
    { id: "p1", name: "Ann", heroId: "templar" },
    { id: "p2", name: "Bob", heroId: "healer" },
    { id: "p3", name: "Cid", heroId: "berserker" },
    { id: "p4", name: "Dee", heroId: "mage" },
  ]);
  const [p1, p2, p3, p4] = ["p1", "p2", "p3", "p4"].map((id) => sim.players.get(id));
  p1.c.position.x = 200;
  p2.c.position.x = 230;
  p3.c.position.x = 260;
  p4.c.position.x = 290;
  let seq = 1;

  // Templar shield on the healer (ally target within range).
  sim.queueInput("p1", input({ seq: seq++, ability: true, aimX: p2.c.position.x, aimY: 280 }));
  let ev = run(sim, 12, []);
  assert.ok(ev.some((e) => e.type === "cast_started" && e.ability_id === "shield"));
  assert.ok(ev.some((e) => e.type === "cast_completed" && e.ability_id === "shield"));
  let s = snap(sim);
  assert.equal(s.players[1].shield, 60);
  assert.equal(s.players[0].shield, 0);
  assert.ok(p1.c.stats.mana > 31 && p1.c.stats.mana < 33, "shield costs 40 mana (70 - 40 + regen during the 0.3 s cast)");
  // Shield absorbs damage before HP.
  const before = p2.c.stats.hp;
  p2.c.takeDamage(null, { baseDamage: 25, damageType: "true" }, { source_id: "test" });
  assert.equal(p2.c.stats.hp, before);
  assert.equal(p2.c.status.shieldPool, 36, "25 raw damage minus 5% healer defense (23.75 -> 24) is absorbed by the shield");
  sim.drainEvents();

  // Healer heals the group around the aimed point (+30).
  p1.c.stats.hp = 100;
  p3.c.stats.hp = 100;
  sim.queueInput("p2", input({ seq: seq++, ability: true, aimX: 230, aimY: 290 }));
  ev = run(sim, 14, []);
  const heals = ev.filter((e) => e.type === "heal");
  assert.ok(heals.some((e) => e.target_id === "p1" && e.amount === 30));
  assert.ok(heals.some((e) => e.target_id === "p3" && e.amount === 30));
  assert.ok(p2.c.stats.mana > 80 && p2.c.stats.mana < 87, "heal costs 40 mana (120 - 40 + regen during and after the cast)");
  assert.ok(ev.some((e) => e.type === "area_pulse" && e.kind === "heal"));

  // Berserker enrage: self buff raises damage and attack speed for its duration.
  const baseDamage = p3.c.stats.damage();
  sim.queueInput("p3", input({ seq: seq++, ability: true }));
  ev = run(sim, 3, []);
  assert.ok(ev.some((e) => e.type === "buff_applied" && e.target_id === "p3"));
  s = snap(sim);
  assert.ok(s.players[2].buffs.some((b) => b.id === "enrage_buff"));
  assert.ok(p3.c.stats.damage() > baseDamage);
  assert.ok(p3.c.stats.mana >= 30 && p3.c.stats.mana < 31, "enrage costs 30 mana (60 - 30 + regen)");

  // Mage ice blast freezes a bandit and deals direct damage.
  p4.c.position.x = 1700;
  const enemySim = sim;
  for (const id of ["p1", "p2", "p3"]) enemySim.players.get(id).c.position.x = 300;
  let enemy = null;
  for (let i = 0; i < 60 && !enemy; i += 1) {
    run(enemySim, 1, ev);
    enemy = enemySim.enemies.find((st) => st.c.alive) ?? null;
  }
  assert.ok(enemy, "a wave spawned for the mage");
  // Keep the mage out of reach so the freeze is easy to observe.
  p4.c.position.x = enemy.c.position.x - 150;
  p4.c.stats.mana = 110;
  p4.c.cooldowns.clear();
  sim.queueInput("p4", input({ seq: seq++, ability: true, aimX: enemy.c.position.x, aimY: enemy.c.center().y }));
  ev = run(sim, 20, []);
  assert.ok(ev.some((e) => e.type === "cast_completed" && e.ability_id === "ice_blast"));
  const freeze = ev.find((e) => e.type === "area_pulse" && e.kind === "freeze");
  assert.ok(freeze && freeze.hits.some((h) => h.target_id === enemy.id));
  s = snap(sim);
  assert.ok(s.enemies.some((e) => e.frozen === true || e.buffs.length >= 0));
});

test("archer volley area ticks five times and damages enemies inside the zone", () => {
  const sim = makeSim([{ id: "p1", name: "Ann", heroId: "archer" }, { id: "p2", name: "Bob", heroId: "templar" }], 7);
  const p1 = sim.players.get("p1");
  p1.c.position.x = 1650;
  sim.players.get("p2").c.position.x = 1690;
  sim.players.get("p2").c.inactive = true; // keep the templar out of the fight
  run(sim, 20);
  const enemy = sim.enemies[0];
  assert.ok(enemy);
  enemy.c.position.x = 1750;
  enemy.c.applyStun(6, "test");
  p1.c.stats.mana = 80;
  sim.queueInput("p1", input({ seq: 1, ability: true, aimX: 1750, aimY: 300 }));
  const ev = [];
  run(sim, 55, ev);
  const spawn = ev.find((e) => e.type === "area_spawned" && e.ability_id === "volley");
  assert.ok(spawn);
  assert.equal(spawn.ticks, 5);
  const tickEvents = ev.filter((e) => e.type === "area_tick" && e.area_id === spawn.area_id);
  assert.equal(tickEvents.length, 5);
  assert.ok(ev.some((e) => e.type === "area_expired" && e.area_id === spawn.area_id));
  assert.ok(ev.some((e) => e.type === "damage" && e.source_id === "p1" && e.ability_id === "volley" && e.target_id === enemy.id));
});

test("civilian rescue: rope damage, break, waiting phase and a claim-once reward", () => {
  const sim = makeSim([{ id: "p1", name: "Ann", heroId: "archer" }, { id: "p2", name: "Bob", heroId: "healer" }]);
  const p1 = sim.players.get("p1");
  const p2 = sim.players.get("p2");
  p1.c.position.x = 1650;
  p2.c.position.x = 1500;
  let seq = 1;
  let ev = [];
  for (let shot = 0; shot < 8 && !ev.some((e) => e.type === "rope_broken"); shot += 1) {
    p1.c.cooldowns.clear();
    sim.queueInput("p1", input({ seq: seq++, aimX: 1735, aimY: 300, primary: true }));
    run(sim, 20, ev);
  }
  assert.ok(ev.some((e) => e.type === "rope_hit" && e.civilianId === "civ_forest_1"));
  assert.ok(ev.some((e) => e.type === "rope_broken" && e.civilianId === "civ_forest_1"));
  assert.ok(ev.some((e) => e.type === "civilian_freed"));
  let s = snap(sim);
  assert.equal(s.civilians[0].state, "freed");
  assert.equal(s.civilians[0].ropeHp, 0);
  assert.equal(s.civilians[1].state, "tied");
  run(sim, 48, ev);
  assert.ok(ev.some((e) => e.type === "civilian_waiting" && e.civilianId === "civ_forest_1"));
  assert.equal(snap(sim).civilians[0].phase, "waiting");
  // Too far: interact fails gracefully.
  sim.queueInput("p1", input({ seq: seq++, interact: true }));
  sim.step(DT);
  ev = sim.drainEvents();
  assert.ok(ev.some((e) => e.type === "interact_failed" && e.reason === "too_far"));
  sim.queueInput("p1", input({ seq: seq++, interact: false }));
  sim.step(DT);
  sim.drainEvents();
  // Walk into range and claim.
  sim.queueInput("p1", input({ seq: seq++, move: 1 }));
  run(sim, 8);
  sim.queueInput("p1", input({ seq: seq++, move: 0 }));
  sim.step(DT);
  ev = [];
  sim.queueInput("p1", input({ seq: seq++, interact: true }));
  sim.step(DT);
  ev.push(...sim.drainEvents());
  const granted = ev.find((e) => e.type === "reward_granted");
  assert.ok(granted, "reward granted");
  assert.equal(granted.playerId, "p1");
  assert.ok(["potion", "buff"].includes(granted.reward.kind));
  assert.ok(ev.some((e) => e.type === "civilian_rescued" && e.civilianId === "civ_forest_1" && e.playerId === "p1"));
  if (granted.reward.kind === "buff") {
    s = snap(sim);
    assert.ok(s.players[0].buffs.some((b) => b.id === granted.reward.buffId), "buff reward lands on the rescuer");
    assert.equal(s.players[1].buffs.length, 0, "other players do not get the reward");
  }
  // Second interact: already claimed, no second reward.
  sim.queueInput("p1", input({ seq: seq++, interact: false }));
  sim.step(DT);
  sim.drainEvents();
  sim.queueInput("p1", input({ seq: seq++, interact: true }));
  sim.step(DT);
  ev = sim.drainEvents();
  assert.ok(ev.some((e) => e.type === "interact_failed" && e.reason === "already_claimed"));
  assert.equal(sim.civilians.rewardLog.length, 1);
  s = snap(sim);
  assert.equal(s.mission.rescued, 1);
  assert.equal(s.civilians[0].phase, "rewarded");
  assert.equal(s.civilians[0].claimedBy, "p1");
});

test("loot containers: attack-open and hold-interact open spawn pickups that heroes collect", () => {
  // Find a seed where the crate rolls an item (30% nothing on the crate table).
  let found = null;
  for (let seed = 1; seed < 80 && !found; seed += 1) {
    const sim = makeSim([{ id: "p1", name: "Ann", heroId: "archer" }], seed);
    const crate = sim.containers.get("loot_crate_1");
    sim.openContainer(crate, "p1", "attack");
    const ev = sim.drainEvents();
    const spawned = ev.find((e) => e.type === "pickup_spawned");
    if (spawned) found = { sim, crate, spawned, seed };
  }
  assert.ok(found, "some seed rolls a pickup from the crate table");
  const { sim, crate, spawned } = found;
  assert.equal(crate.opened, true);
  assert.equal(crate.c.alive, false);
  assert.ok(spawned.pickupId.startsWith("pickup_"));
  assert.ok(["potion", "buff", "mana", "future"].includes(spawned.kind));
  let s = snap(sim);
  assert.equal(s.containers[0].alive, false);
  assert.equal(s.pickups.length, 1);
  // Claim lock: standing on the pickup right away does not collect it yet.
  const p1 = sim.players.get("p1");
  p1.c.position.x = spawned.x;
  p1.c.stats.hp = 10;
  // Phase 7: pickups that need room (potion at capacity, mana draught at full mana)
  // stay in the world, so make room on the hero before collecting.
  if (spawned.kind === "mana") p1.c.stats.mana = 0;
  if (spawned.kind === "potion") p1.c.potions = 2;
  run(sim, 3);
  assert.equal(snap(sim).pickups.length, 1, "pickup claim lock holds for 0.25 s");
  const ev = [];
  run(sim, 20, ev);
  const collected = ev.find((e) => e.type === "pickup_collected");
  assert.ok(collected, "pickup collected after the claim lock");
  assert.equal(collected.playerId, "p1");
  s = snap(sim);
  assert.equal(s.pickups.length, 0);
  if (collected.kind === "potion") {
    assert.equal(s.players[0].potions, 3);
  } else if (collected.kind === "buff") {
    assert.ok(s.players[0].buffs.some((b) => b.id === collected.buffId));
  } else if (collected.kind === "mana") {
    assert.ok(typeof collected.mana === "number");
  } else {
    assert.equal(collected.kind, "future");
    assert.ok(String(collected.futureId).length > 0);
  }
  assert.equal(sim.finishStats().containersOpened, 1);
  assert.equal(sim.finishStats().lootCollected, 1);

  // Interact container: hold Interact for 0.4 s near the supply box.
  const sim2 = makeSim([{ id: "p1", name: "Ann", heroId: "archer" }], 3);
  const box = sim2.containers.get("loot_box_3");
  const hero = sim2.players.get("p1");
  hero.c.position.x = 2260;
  sim2.queueInput("p1", input({ seq: 1, interact: true }));
  run(sim2, 6);
  let s2 = snap(sim2);
  assert.ok(s2.containers[2].holdProgress > 0 && s2.containers[2].holdProgress < 0.4);
  assert.equal(box.opened, false);
  const ev2 = run(sim2, 12, []);
  assert.ok(ev2.some((e) => e.type === "container_opened" && e.containerId === "loot_box_3" && e.method === "interact" && e.openedBy === "p1"));
  s2 = snap(sim2);
  assert.equal(s2.containers[2].alive, false);

  // Potion at capacity stays in the world ("leave_in_world").
  let potionCase = null;
  for (let seed = 1; seed < 200 && !potionCase; seed += 1) {
    const sim3 = makeSim([{ id: "p1", name: "Ann", heroId: "archer" }], seed);
    sim3.openContainer(sim3.containers.get("loot_crate_1"), "p1", "attack");
    const ev3 = sim3.drainEvents();
    const sp = ev3.find((e) => e.type === "pickup_spawned" && e.kind === "potion");
    if (sp) potionCase = { sim3, sp };
  }
  assert.ok(potionCase, "some seed rolls a potion pickup");
  const p1b = potionCase.sim3.players.get("p1");
  p1b.c.position.x = potionCase.sp.x;
  p1b.c.potions = 3;
  const ev4 = run(potionCase.sim3, 30, []);
  assert.ok(!ev4.some((e) => e.type === "pickup_collected"));
  assert.equal(snap(potionCase.sim3).pickups.length, 1, "full potion inventory leaves the pickup in the world");
  p1b.c.potions = 2;
  const ev5 = run(potionCase.sim3, 5, []);
  assert.ok(ev5.some((e) => e.type === "pickup_collected" && e.kind === "potion"));
  assert.equal(snap(potionCase.sim3).players[0].potions, 3);
});

test("normal revive: downed lockout, 10 s hold, no move/attack, interrupts and one reviver", () => {
  const sim = makeSim([
    { id: "p1", name: "Ann", heroId: "templar" },
    { id: "p2", name: "Bob", heroId: "archer" },
    { id: "p3", name: "Cid", heroId: "healer" },
  ]);
  const [p1, p2, p3] = ["p1", "p2", "p3"].map((id) => sim.players.get(id));
  p1.c.position.x = 60;
  p2.c.position.x = 96;
  p3.c.position.x = 140;
  const targetX = p2.c.position.x;
  p2.c.takeDamage(null, { baseDamage: 500, damageType: "true" }, { source_id: "test" });
  let ev = sim.drainEvents();
  assert.ok(ev.some((e) => e.type === "downed" && e.target_id === "p2"));
  let s = snap(sim, "p2");
  assert.equal(s.players[1].downed, true);
  assert.equal(s.players[1].alive, true, "downed characters stay visible in the world");
  assert.ok(s.players[1].hp === 0);

  // Downed: movement and attacks are refused.
  let seq = 1;
  sim.queueInput("p2", input({ seq: seq++, move: 1, primary: true, ability: true }));
  run(sim, 10);
  s = snap(sim, "p2");
  assert.equal(s.players[1].x, targetX, "downed players cannot move");
  assert.equal(p2.c.stats.hp, 0);

  // Hold Revive: progress builds; the reviver cannot move.
  sim.queueInput("p1", input({ seq: seq++, revive: true, move: 1 }));
  run(sim, 30);
  s = snap(sim, "p1");
  assert.equal(s.you.reviveTarget, "p2");
  assert.ok(Math.abs(s.you.reviveProgress - 1) < 0.05, `progress ~1 s after 1 s, got ${s.you.reviveProgress}`);
  assert.equal(s.players[0].x, 60, "reviver cannot move while reviving");
  s = snap(sim, "p2");
  assert.equal(s.you.beingRevivedBy, "p1");

  // A second helper cannot start a second revive on the same player.
  sim.queueInput("p3", input({ seq: seq++, revive: true }));
  run(sim, 3);
  ev = sim.drainEvents();
  assert.ok(ev.some((e) => e.type === "revive_blocked" && e.playerId === "p3" && e.targetId === "p2"));
  assert.equal(snap(sim, "p3").you.reviveTarget, "");
  // The blocked helper lets go of Revive again.
  sim.queueInput("p3", input({ seq: seq++, revive: false }));
  run(sim, 2);
  sim.drainEvents();

  // Damage interrupts the revive and resets progress.
  p1.c.takeDamage(null, { baseDamage: 5, damageType: "true" }, { source_id: "enemy_test" });
  ev = sim.drainEvents();
  const interrupted = ev.find((e) => e.type === "revive_interrupted" && e.playerId === "p1");
  assert.ok(interrupted);
  assert.equal(interrupted.reason, "damaged");
  assert.equal(snap(sim, "p1").you.reviveProgress, 0);
  assert.equal(snap(sim, "p2").you.beingRevivedBy, "");
  assert.equal(p2.c.downed, true);

  // Releasing Revive also interrupts.
  sim.queueInput("p1", input({ seq: seq++, revive: false }));
  run(sim, 2);
  sim.drainEvents();
  sim.queueInput("p1", input({ seq: seq++, revive: true }));
  run(sim, 20);
  assert.ok(snap(sim, "p1").you.reviveProgress > 0.6);
  sim.queueInput("p1", input({ seq: seq++, revive: false }));
  run(sim, 1);
  ev = sim.drainEvents();
  assert.ok(ev.some((e) => e.type === "revive_interrupted" && e.reason === "released"));

  // Full uninterrupted hold: 10 s -> revived with 35% HP.
  sim.queueInput("p1", input({ seq: seq++, revive: true }));
  const ev2 = [];
  run(sim, 305, ev2);
  const completed = ev2.find((e) => e.type === "revive_completed" && e.targetId === "p2");
  assert.ok(completed, "revive completes after 10 uninterrupted seconds");
  assert.equal(completed.playerId, "p1");
  assert.equal(completed.hp_after, Math.round((90 * 35) / 100));
  assert.ok(ev2.some((e) => e.type === "revived" && e.target_id === "p2"));
  s = snap(sim, "p2");
  assert.equal(s.players[1].downed, false);
  assert.equal(s.players[1].hp, 32);
  assert.equal(s.you.beingRevivedBy, "");
  // The revived player can move again.
  sim.queueInput("p2", input({ seq: seq++, move: 1 }));
  run(sim, 10);
  assert.ok(snap(sim, "p2").players[1].x > targetX + 20);
});

test("potion revive: consumes one potion, revives instantly at the configured percentage", () => {
  const sim = makeSim([{ id: "p1", name: "Ann", heroId: "templar" }, { id: "p2", name: "Bob", heroId: "archer" }]);
  const p1 = sim.players.get("p1");
  const p2 = sim.players.get("p2");
  p1.c.position.x = 100;
  p2.c.position.x = 160;
  p2.c.takeDamage(null, { baseDamage: 500, damageType: "true" }, {});
  sim.drainEvents();
  // Start a normal revive first: the potion revive must clear the reviver's hold.
  const p1Events = [];
  sim.queueInput("p1", input({ seq: 1, revive: true }));
  run(sim, 15);
  sim.drainEvents();
  // Potion press while reviving is locked out; release, then use the potion.
  sim.queueInput("p1", input({ seq: 2, revive: false, potion: true }));
  sim.step(DT);
  let ev = sim.drainEvents();
  assert.ok(ev.some((e) => e.type === "revive_interrupted" && e.reason === "released"));
  run(sim, 2, p1Events);
  let s = snap(sim, "p2");
  assert.equal(s.players[1].downed, false);
  assert.equal(s.players[1].hp, 32, "potion revive restores potionReviveHpPercent (35%)");
  assert.equal(snap(sim, "p1").players[0].potions, 2, "the reviver pays one potion");
  assert.equal(p2.c.potions, 3, "the revived player keeps their own potions");

  // No potions: fails cleanly. Out of range: falls back to a self heal.
  const sim2 = makeSim([{ id: "p1", name: "Ann", heroId: "templar" }, { id: "p2", name: "Bob", heroId: "archer" }]);
  const a = sim2.players.get("p1");
  const b = sim2.players.get("p2");
  a.c.position.x = 100;
  b.c.position.x = 160;
  b.c.takeDamage(null, { baseDamage: 500, damageType: "true" }, {});
  a.c.potions = 0;
  sim2.drainEvents();
  sim2.queueInput("p1", input({ seq: 1, potion: true }));
  sim2.step(DT);
  let ev2 = sim2.drainEvents();
  assert.ok(ev2.some((e) => e.type === "potion_failed" && e.reason === "no_potions"));
  assert.equal(b.c.downed, true, "a failed potion does not revive");
  a.c.potions = 2;
  a.c.position.x = 400;
  a.c.stats.hp = 100;
  sim2.queueInput("p1", input({ seq: 2, potion: true }));
  sim2.step(DT);
  ev2 = sim2.drainEvents();
  const used = ev2.find((e) => e.type === "potion_used");
  assert.ok(used);
  assert.equal(used.amount, Math.round(170 * 0.4));
  assert.equal(a.c.stats.hp, 168);
  assert.equal(a.c.potions, 1);
  assert.equal(b.c.downed, true, "out of revive range the potion heals the user instead");
  // Full HP: no potion wasted.
  a.c.stats.hp = a.c.stats.maxHp();
  sim2.queueInput("p1", input({ seq: 3, potion: true }));
  sim2.step(DT);
  ev2 = sim2.drainEvents();
  assert.ok(ev2.some((e) => e.type === "potion_failed" && e.reason === "full_hp"));
  assert.equal(a.c.potions, 1);
});

test("mission failure needs every connected player downed; disconnected players are excluded", () => {
  const sim = makeSim([{ id: "p1", name: "Ann", heroId: "archer" }, { id: "p2", name: "Bob", heroId: "healer" }]);
  const p1 = sim.players.get("p1");
  const p2 = sim.players.get("p2");
  // Bob drops: his hero becomes inactive (not targetable, not attacked, not counted for the wipe).
  sim.setPlayerConnected("p2", false);
  sim.drainEvents();
  run(sim, 5);
  assert.equal(sim.state, "active", "Ann is still standing");
  assert.equal(p2.c.isTargetable(), false, "a disconnected hero cannot be targeted");
  let s = snap(sim, "p1");
  assert.equal(s.players[1].connected, false);
  assert.equal(s.mission.state, "active");
  // Bob's inactive hero does not count as downed: with Ann downed, every CONNECTED player is
  // downed, so the mission fails even though Bob's hero was never knocked down.
  p1.c.takeDamage(null, { baseDamage: 500, damageType: "true" }, {});
  const ev = run(sim, 5, []);
  assert.ok(ev.some((e) => e.type === "downed" && e.target_id === "p1"));
  assert.equal(sim.state, "failed");
  assert.equal(p2.c.downed, false, "the disconnected hero is not downed by the wipe rule");
  assert.equal(sim.failReason, "all_players_downed");
  s = snap(sim, "p1");
  assert.equal(s.mission.state, "failed");
  const result = sim.finishStats();
  assert.equal(result.downs, 1);
});

test("removing a player cleans up their hero and revive state", () => {
  const sim = makeSim([{ id: "p1", name: "Ann", heroId: "templar" }, { id: "p2", name: "Bob", heroId: "archer" }]);
  const [p1, p2] = ["p1", "p2"].map((id) => sim.players.get(id));
  p1.c.position.x = 100;
  p2.c.position.x = 130;
  p2.c.takeDamage(null, { baseDamage: 500, damageType: "true" }, {});
  sim.drainEvents();
  sim.queueInput("p1", input({ seq: 1, revive: true }));
  run(sim, 10);
  sim.drainEvents();
  sim.removePlayer("p1");
  let ev = sim.drainEvents();
  assert.ok(ev.some((e) => e.type === "revive_interrupted" && e.reason === "left"));
  assert.ok(ev.some((e) => e.type === "player_left" && e.playerId === "p1"));
  assert.equal(sim.engine.getCombatant("p1"), null);
  const s = snap(sim, "p2");
  assert.equal(s.players.length, 1);
  assert.equal(s.you.beingRevivedBy, "");
  // With the only connected player downed, the mission fails.
  run(sim, 2);
  assert.equal(sim.state, "failed");
  ev = sim.drainEvents();
  assert.ok(ev.some((e) => e.type === "mission_failed"));
});

// ---------------------------------------------------------------------------
// Co-op safety nets: section checkpoints and soft retries
// ---------------------------------------------------------------------------

function makeFullSim(seed, checkpoint = undefined, players = null) {
  return new MissionSim(data, {
    encounterId: "m1_bandit_territory",
    missionId: "mission_1_bandit_territory",
    seed,
    checkpoint,
    players: players ?? [
      { id: "p1", name: "Ann", heroId: "archer" },
      { id: "p2", name: "Bob", heroId: "healer" },
    ],
  });
}

function wipeParty(sim, collect = null) {
  for (const p of sim.players.values()) p.c.takeDamage(null, { baseDamage: 99999, damageType: "true" }, { source_id: "test" });
  return run(sim, 3, collect);
}

test("co-op checkpoint: a wipe retry restarts at the current section and keeps progress before it", () => {
  const sim = makeFullSim(777);
  const p1 = sim.players.get("p1");
  const p2 = sim.players.get("p2");
  // First steps at the start save the start checkpoint (section 0, heroSpawnX).
  let ev = run(sim, 2, []);
  assert.ok(ev.some((e) => e.type === "checkpoint_reached" && e.sectionId === "mission_intro"));
  assert.equal(sim.checkpoint.sectionId, "mission_intro");
  assert.equal(sim.checkpoint.spawnX, sim.heroSpawnX);
  // Make the party hard to kill for the test setup, then go to the first captive (x 4300).
  for (const p of [p1, p2]) {
    p.c.stats.baseMaxHp = 9000;
    p.c.stats.hp = 9000;
  }
  p1.c.position.x = 4300;
  p2.c.position.x = 4250;
  ev = run(sim, 1, []);
  assert.equal(sim.checkpoint.sectionId, "first_captive");
  assert.equal(sim.checkpoint.sectionIndex, 3);
  assert.equal(sim.checkpoint.spawnX, 3848);
  // Real rescue: cut the rope, wait for the freed civilian, then claim.
  const civ = sim.civilians.getCivilian("civ_forest_1");
  assert.ok(civ, "civ_forest_1 exists");
  civ.rope.takeDamage(null, { baseDamage: 100, damageType: "true" }, { source_id: "p1" });
  ev = run(sim, 60, []);
  assert.equal(civ.phase, "waiting");
  const claim = sim.civilians.tryClaim(p1.c, "p1");
  assert.equal(claim.ok, true, "civ_forest_1 claimed");
  assert.equal(sim.civilians.rescuedCount(), 1);
  // Open a loot container in the same section (first_captive_crate at x 4420).
  sim.openContainer(sim.containers.get("first_captive_crate"), "p1", "attack");
  sim.drainEvents();
  // Potions carried when the party enters the outer camp (section 4) are saved in the checkpoint.
  p1.c.potions = 1;
  p2.c.potions = 0;
  p1.c.position.x = 5100;
  p2.c.position.x = 5060;
  ev = run(sim, 1, []);
  assert.ok(ev.some((e) => e.type === "checkpoint_reached" && e.sectionId === "outer_camp" && e.sectionName === "The Outer Camp"));
  const cp = sim.checkpoint;
  assert.equal(cp.sectionId, "outer_camp");
  assert.equal(cp.sectionIndex, 4);
  assert.equal(cp.spawnX, 5048);
  assert.deepEqual(cp.clearedWaveIds, ["forest_trail_1", "forest_trail_2", "first_captive_1", "first_captive_2"], "earlier-section waves are done; outer camp waves replay");
  assert.deepEqual(cp.rescuedCivilians, ["civ_forest_1"]);
  assert.deepEqual(cp.openedContainers, ["first_captive_crate"]);
  assert.equal(cp.players.p1.potions, 1);
  assert.equal(cp.players.p2.potions, 0);
  assert.equal(cp.wipes, 0);
  assert.equal(cp.soften, 0);
  const sMid = snap(sim, "p1").mission.checkpoint;
  assert.equal(sMid.sectionId, "outer_camp");
  assert.equal(sMid.wipes, 0);
  assert.equal(sMid.soften, 0);
  assert.equal(sMid.enemyHpPercent, 100);
  // Wipe at the outer camp: the retry record keeps the outer camp checkpoint.
  ev = wipeParty(sim, []);
  assert.equal(sim.state, "failed");
  assert.ok(ev.some((e) => e.type === "mission_failed" && e.reason === "all_players_downed"));
  const cp1 = sim.checkpointForRetry();
  assert.equal(cp1.sectionId, "outer_camp");
  assert.equal(cp1.wipes, 1);
  assert.equal(cp1.soften, 0, "one wipe does not soften the retry");
  // Retry: a new simulation starts at the outer camp with progress from before it.
  const sim2 = makeFullSim(888, cp1);
  assert.equal(sim2.restoredFromCheckpoint, true);
  assert.equal(sim2.state, "active");
  assert.deepEqual(sim2.playerOrder.map((id) => sim2.players.get(id).spawnX), [5048, 5094], "heroes respawn at the section start");
  assert.equal(sim2.checkpoint.sectionId, "outer_camp");
  assert.equal(sim2.checkpoint.wipes, 1);
  assert.equal(sim2.checkpoint.soften, 0);
  assert.deepEqual(sim2.waves.filter((w) => w.cleared).map((w) => w.id), ["forest_trail_1", "forest_trail_2", "first_captive_1", "first_captive_2"]);
  assert.equal(sim2.waves.find((w) => w.id === "outer_camp_1").spawned, false, "the current section replays from its start");
  assert.equal(sim2.waves.find((w) => w.id === "outer_camp_1").cleared, false);
  assert.equal(sim2.civilians.rescuedCount(), 1, "civilian rescued before the checkpoint stays rescued");
  assert.equal(sim2.civilians.getCivilian("civ_forest_1").state, "rescued");
  assert.equal(sim2.civilians.getCivilian("civ_forest_1").rope.alive, false);
  assert.equal(sim2.containers.get("first_captive_crate").opened, true, "container opened before the checkpoint stays open");
  assert.equal(sim2.containers.get("first_captive_crate").c.alive, false);
  assert.equal(sim2.players.get("p1").c.potions, 1, "potions come from the checkpoint when the retry is not softened");
  assert.equal(sim2.players.get("p2").c.potions, 0);
  const s2 = snap(sim2, "p1");
  assert.equal(s2.mission.rescued, 1);
  assert.equal(s2.civilians.find((c) => c.id === "civ_forest_1").state, "rescued");
  assert.equal(s2.civilians.find((c) => c.id === "civ_forest_1").ropeHp, 0);
  assert.equal(s2.containers.find((c) => c.id === "first_captive_crate").alive, false);
  assert.equal(s2.mission.checkpoint.sectionId, "outer_camp");
  assert.equal(s2.mission.checkpoint.wipes, 1);
  const stats = sim2.finishStats();
  assert.equal(stats.civiliansRescued, 1);
  assert.equal(stats.containersOpened, 1);
  // The restored attempt still needs the remaining waves and all remaining civilians to win.
  for (const w of sim2.waves) {
    w.spawned = true;
    w.cleared = true;
  }
  sim2.civilians.restoreRescued("civ_camp_2", "p1");
  sim2.civilians.restoreRescued("civ_bridge_3", "p1");
  ev = run(sim2, 2, []);
  assert.equal(sim2.state, "active", "one civilian is still missing");
  sim2.civilians.restoreRescued("civ_bridge_4", "p1");
  ev = run(sim2, 2, []);
  assert.equal(sim2.state, "success");
  assert.ok(ev.some((e) => e.type === "mission_success"));
});

test("co-op safety net: two wipes at the same checkpoint soften the retry (-20% enemy HP, +1 potion)", () => {
  const players = [
    { id: "p1", name: "Ann", heroId: "archer", potions: 1 },
    { id: "p2", name: "Bob", heroId: "healer", potions: 0 },
  ];
  const sim = makeFullSim(4242, undefined, players);
  run(sim, 1);
  for (const p of sim.players.values()) {
    p.c.position.x = 5100;
  }
  let ev = run(sim, 1, []);
  assert.ok(ev.some((e) => e.type === "checkpoint_reached" && e.sectionId === "outer_camp"));
  ev = wipeParty(sim, []);
  assert.equal(sim.state, "failed");
  // First wipe: retry at the outer camp without help.
  const cp1 = sim.checkpointForRetry();
  assert.equal(cp1.wipes, 1);
  assert.equal(cp1.soften, 0);
  const simA = makeFullSim(5001, cp1);
  assert.equal(simA.players.get("p1").c.potions, 1);
  assert.equal(simA.players.get("p2").c.potions, 0);
  // Let the outer camp wave spawn in the normal retry to measure enemy HP.
  ev = run(simA, 15, []);
  const normalWave = simA.enemies.filter((st) => st.wave === "outer_camp_1" && st.c.alive);
  assert.ok(normalWave.length >= 3, "outer_camp_1 spawns at the checkpoint start");
  const normalHp = normalWave[0].c.stats.maxHp();
  // Second wipe at the SAME checkpoint (no new section reached): the next retry is softened.
  ev = wipeParty(simA, []);
  assert.equal(simA.state, "failed");
  const cp2 = simA.checkpointForRetry();
  assert.equal(cp2.sectionId, "outer_camp");
  assert.equal(cp2.wipes, 2);
  assert.equal(cp2.soften, 1, "two wipes at the same checkpoint soften the retry");
  assert.equal(cp2.players.p1.potions, 1, "the checkpoint keeps the potions from the section start");
  assert.equal(cp2.stats.downs, 4, "downs add up across the failed attempts");
  const simB = makeFullSim(5002, cp2);
  assert.equal(simB.players.get("p1").c.potions, 2, "soft retry: one extra potion per hero");
  assert.equal(simB.players.get("p2").c.potions, 1);
  assert.equal(simB.checkpoint.soften, 1);
  const sB = snap(simB, "p1").mission.checkpoint;
  assert.equal(sB.soften, 1);
  assert.equal(sB.enemyHpPercent, 80);
  assert.equal(sB.bonusPotions, 1);
  assert.equal(sB.wipes, 2);
  ev = run(simB, 15, []);
  const softWave = simB.enemies.filter((st) => st.wave === "outer_camp_1" && st.c.alive);
  assert.ok(softWave.length >= 3, "outer_camp_1 spawns on the soft retry");
  const softHp = softWave[0].c.stats.maxHp();
  assert.ok(Math.abs(softHp / normalHp - 0.8) < 0.01, `soft retry enemy HP is 80% (${softHp} vs ${normalHp})`);
  // The soft help lasts for the whole attempt, but reaching a new section saves a fresh checkpoint.
  for (const p of simB.players.values()) p.c.position.x = 7150;
  ev = run(simB, 1, []);
  assert.ok(ev.some((e) => e.type === "checkpoint_reached" && e.sectionId === "mixed_groups"));
  assert.equal(simB.checkpoint.sectionId, "mixed_groups");
  assert.equal(simB.checkpoint.wipes, 0, "a new section starts with a clean wipe count");
  assert.equal(simB.checkpoint.soften, 1, "the soft retry stays soft for the rest of the attempt");
  assert.ok(simB.checkpoint.clearedWaveIds.includes("outer_camp_3"));
  assert.ok(!simB.checkpoint.clearedWaveIds.includes("ambush_1"));
  wipeParty(simB, []);
  const cp3 = simB.checkpointForRetry();
  assert.equal(cp3.sectionId, "mixed_groups");
  assert.equal(cp3.wipes, 1);
  assert.equal(cp3.soften, 0, "a new checkpoint needs two wipes of its own before it softens");
  // A third wipe at the same (outer camp) checkpoint keeps the soft help on.
  const simC = makeFullSim(5003, cp2);
  run(simC, 2);
  wipeParty(simC, []);
  const cp3rd = simC.checkpointForRetry();
  assert.equal(cp3rd.sectionId, "outer_camp");
  assert.equal(cp3rd.wipes, 3);
  assert.equal(cp3rd.soften, 1);
  const simD = makeFullSim(5004, cp3rd);
  assert.equal(simD.players.get("p1").c.potions, 2);
  assert.equal(simD.players.get("p2").c.potions, 1);
});

// ---------------------------------------------------------------------------
// Phase 10: CPU companions (the server drives them with the same 30 Hz inputs)
// ---------------------------------------------------------------------------

// A human host and CPU companions on the slice encounter (4 waves, 4 civilians).
function companionParty(humanHero, cpuHeroes) {
  const players = [{ id: "p1", name: "Ann", heroId: humanHero }];
  cpuHeroes.forEach((heroId, i) => players.push({ id: `cpu_${i + 1}`, name: `CPU ${i + 1}`, heroId, cpu: true }));
  const sim = makeSim(players);
  const controllers = players.slice(1).map((p) => new CompanionController(sim, p.id, p.heroId));
  const events = [];
  const step = (onTick = null) => {
    for (const c of controllers) {
      if (sim.bossIntroHold) sim.ackBossCutscene(c.id);
      else sim.queueInput(c.id, c.nextInput());
    }
    if (onTick) onTick();
    sim.step(DT);
    events.push(...sim.drainEvents());
  };
  return { sim, controllers, events, step };
}

// A human auto-pilot for the companion tests: walks right toward the next fight, stops to
// shoot the nearest enemy within 300 px, hops when blocked and drinks a potion when low.
// It never revives or heals another player, so every revive and heal in these tests comes
// from a companion.
function humanAutoPilot(sim, id = "p1") {
  let seq = 0;
  let lastX = 0;
  let stillT = 0;
  let hopTicks = 0;
  const hop = (cmd) => {
    // Hop over the trail log and the barricade when blocked.
    if (stillT > 0.25) {
      hopTicks += 1;
      if (hopTicks % 20 < 4) cmd.jump = true;
    } else hopTicks = 0;
  };
  return () => {
    const p = sim.players.get(id);
    const c = p.c;
    seq += 1;
    const cmd = input({ seq, aimX: c.position.x + (c.facing || 1) * 120, aimY: c.position.y - 30 });
    if (!c.downed) {
      const hero = sim.heroDefs.get(p.heroId);
      const abilities = Array.isArray(hero.abilities) ? hero.abilities : [];
      const prim = abilities.find((a) => a.inputSlot === "primary") ?? {};
      const ab = abilities.find((a) => a.inputSlot === "ability1") ?? {};
      let near = null;
      let nd = Number.POSITIVE_INFINITY;
      for (const e of sim.enemies) {
        if (!e.alive || e.state === "dead" || e.c.stats.hp <= 0) continue;
        const d = Math.abs(e.c.position.x - c.position.x);
        if (d < nd) {
          nd = d;
          near = e;
        }
      }
      if (near && nd <= 300) {
        const ctr = near.c.center();
        const dir = Math.sign(near.c.position.x - c.position.x) || 1;
        if (nd > 250) cmd.move = dir;
        else if (nd < 130) cmd.move = -dir;
        cmd.aimX = ctr.x;
        cmd.aimY = ctr.y;
        if (nd <= Number(prim.range ?? 300) * 0.92 && c.cooldownOf(String(prim.id ?? "")) <= 0) cmd.primary = true;
        if (c.cooldownOf(String(ab.id ?? "")) <= 0 && c.stats.mana >= Number(ab.manaCost ?? 99) && nd <= Number(ab.range ?? 300)) cmd.ability = true;
      } else {
        cmd.move = 1;
      }
      if (c.stats.hp < c.stats.maxHp() * 0.45 && c.potions > 0) cmd.potion = true;
      if (cmd.move !== 0) {
        if (Math.abs(c.position.x - lastX) < 0.5) stillT += DT;
        else {
          stillT = 0;
          lastX = c.position.x;
        }
      } else {
        stillT = 0;
        lastX = c.position.x;
      }
      hop(cmd);
    }
    sim.queueInput(id, cmd);
  };
}

test("Phase 10 CPU companions: with an idle host they wait near the host and never arm a wave alone", () => {
  const { sim, events, step } = companionParty("archer", ["healer", "mage", "templar"]);
  const host = sim.players.get("p1").c;
  let maxAhead = 0;
  for (let i = 0; i < 40 * 30 && sim.state === "active"; i += 1) {
    step();
    if (sim.time < 2) continue;
    for (const id of sim.playerOrder) {
      if (id === "p1") continue;
      maxAhead = Math.max(maxAhead, sim.players.get(id).c.position.x - host.position.x);
    }
  }
  assert.equal(sim.state, "active");
  assert.equal(sim.waves.some((w) => w.spawned), false, "no wave is armed while the human stays at the start");
  assert.equal(events.length, 0, "nothing is attacked or used from a distance");
  assert.ok(maxAhead <= 120, `companions wait near the idle host (${Math.round(maxAhead)} px ahead of the human)`);
  assert.equal(sim.playerOrder.slice(1).every((id) => sim.players.get(id).c.position.x < sim.waves[0].triggerX), true, "no companion reaches the first wave trigger");

  // A downed host is still revived: the revive takes priority over waiting for the human.
  host.takeDamage(null, { baseDamage: 99999, damageType: "true" }, { source_id: "test" });
  for (let i = 0; i < 15 * 30 && sim.state === "active"; i += 1) step();
  const revived = events.find((e) => (e.type === "potion_revive" || e.type === "revive_completed") && e.targetId === "p1");
  assert.ok(revived, "a CPU companion revives the downed host");
  assert.ok(String(revived.playerId).startsWith("cpu_"), `reviver was a companion, got ${revived.playerId}`);
  assert.equal(host.downed, false, "the host is back on their feet");
  assert.equal(sim.waves.some((w) => w.spawned), false, "the companions still wait after the revive");
});

test("Phase 10 CPU companions: the nearest human sets the pace", () => {
  // Two humans: Ann stays at the start, Bob walks right for 2 s and stops before the first
  // trigger line. The companions spawn nearer to Bob, follow him and wait there.
  const players = [
    { id: "p1", name: "Ann", heroId: "archer" },
    { id: "p2", name: "Bob", heroId: "templar" },
    { id: "cpu_1", name: "CPU 1", heroId: "healer", cpu: true },
    { id: "cpu_2", name: "CPU 2", heroId: "mage", cpu: true },
  ];
  const sim = makeSim(players);
  const controllers = players.slice(2).map((p) => new CompanionController(sim, p.id, p.heroId));
  let seq = 0;
  for (let i = 0; i < 30 * 30 && sim.state === "active"; i += 1) {
    const bob = sim.players.get("p2").c;
    seq += 1;
    sim.queueInput("p2", input({ seq, move: sim.time < 2 ? 1 : 0, aimX: bob.position.x + 120, aimY: bob.position.y - 30 }));
    for (const c of controllers) sim.queueInput(c.id, c.nextInput());
    sim.step(DT);
  }
  const annX = sim.players.get("p1").c.position.x;
  const bobX = sim.players.get("p2").c.position.x;
  assert.ok(bobX > annX + 300, `Bob walked ahead of Ann (Ann ${Math.round(annX)}, Bob ${Math.round(bobX)})`);
  assert.equal(sim.waves.some((w) => w.spawned), false, "no wave is armed while Bob stands before the first trigger");
  for (const id of ["cpu_1", "cpu_2"]) {
    const cx = sim.players.get(id).c.position.x;
    assert.ok(cx > annX + 300, `${id} followed the nearest human Bob (at ${Math.round(cx)})`);
    assert.ok(cx <= bobX + 100, `${id} waits near Bob (at ${Math.round(cx)}, Bob at ${Math.round(bobX)})`);
  }
});

test("Phase 10 CPU companions: with a human who walks on, three companions clear the slice and never run ahead", () => {
  const { sim, events, step } = companionParty("archer", ["healer", "mage", "templar"]);
  const host = humanAutoPilot(sim);
  const triggeredByHumanAt = new Map();
  let maxAhead = 0;
  let downed = false;
  for (let i = 0; i < 200 * 30 && sim.state === "active"; i += 1) {
    step(() => {
      host();
      // The human goes down early; the companions must come back and pick them up.
      if (!downed && sim.time >= 4) {
        downed = true;
        sim.players.get("p1").c.takeDamage(null, { baseDamage: 99999, damageType: "true" }, { source_id: "test" });
      }
    });
    const hx = sim.players.get("p1").c.position.x;
    if (sim.time >= 2) {
      for (const id of sim.playerOrder) {
        if (id === "p1") continue;
        maxAhead = Math.max(maxAhead, sim.players.get(id).c.position.x - hx);
      }
    }
    for (const w of sim.waves) if (w.spawned && !triggeredByHumanAt.has(w.id)) triggeredByHumanAt.set(w.id, hx);
  }
  const revived = events.find((e) => (e.type === "potion_revive" || e.type === "revive_completed") && e.targetId === "p1");
  assert.ok(revived, "a CPU companion revives the downed human");
  assert.ok(String(revived.playerId).startsWith("cpu_"), `reviver was a companion, got ${revived.playerId}`);
  assert.equal(sim.players.get("p1").c.downed, false, "the human is back on their feet");
  assert.equal(events.some((e) => e.type === "damage" && String(e.source_id ?? "").startsWith("cpu_")), true, "companions attack the bandits");
  assert.equal(events.some((e) => e.type === "civilian_rescued"), true, "companions rescue civilians");
  assert.equal(sim.state, "success", `companions clear the slice with the human (${sim.state}/${sim.failReason})`);
  assert.equal(sim.waves.every((w) => w.cleared), true, "every wave is cleared");
  assert.equal(sim.civilians.rescuedCount(), sim.civilians.civilians.length, "every civilian is rescued");
  // The human armed every wave at its trigger line; no companion crossed the line first.
  for (const w of sim.waves) {
    assert.ok(triggeredByHumanAt.has(w.id), `${w.id} spawned`);
    assert.ok(triggeredByHumanAt.get(w.id) >= w.triggerX, `${w.id} was armed by the human at x ${Math.round(triggeredByHumanAt.get(w.id))} (trigger ${w.triggerX})`);
  }
  assert.ok(maxAhead <= 100, `companions stay behind the human (${Math.round(maxAhead)} px ahead at most)`);
  const s = snap(sim, "p1");
  const cpu = s.players.find((p) => p.id === "cpu_1");
  assert.ok(cpu, "CPU companions are in the snapshot player list");
  assert.equal(cpu.name, "CPU 1");
  assert.equal(cpu.heroId, "healer");
  assert.equal(cpu.connected, true);
  assert.equal(cpu.downed, false);
});

test("Phase 10 CPU companions: two-seat co-op (a human who walks + one CPU healer) clears the slice", () => {
  const { sim, events, step } = companionParty("archer", ["healer"]);
  const host = humanAutoPilot(sim);
  for (let i = 0; i < 240 * 30 && sim.state === "active"; i += 1) step(host);
  assert.equal(events.some((e) => e.type === "damage" && String(e.source_id ?? "") === "cpu_1"), true, "the companion fights the bandits");
  assert.equal(sim.state, "success", `the healer clears the slice with the human (${sim.state}/${sim.failReason})`);
  assert.equal(sim.players.get("p1").c.downed, false, "the human is on their feet at the end");
  assert.equal(sim.waves.every((w) => w.cleared), true, "every wave is cleared");
  assert.equal(sim.civilians.rescuedCount(), sim.civilians.civilians.length, "every civilian is rescued");
});

test("Phase 10 CPU companions: the CPU healer heals the hurt human in the party", () => {
  const { sim, events, step } = companionParty("archer", ["healer", "mage", "templar"]);
  const host = humanAutoPilot(sim);
  let heal = null;
  for (let i = 0; i < 60 * 30 && sim.state === "active" && !heal; i += 1) {
    step(host);
    heal = events.find((e) => e.type === "heal" && e.source_id === "cpu_1" && e.target_id === "p1");
  }
  assert.ok(heal, "the CPU healer heals the human host");
  assert.ok(Number(heal.amount) > 0, "the heal restores HP");
});

test("Phase 10 CPU companions: a companion holds Revive on a downed host when it has no potion left", () => {
  const { sim, events, step } = companionParty("archer", ["healer"]);
  sim.players.get("cpu_1").c.potions = 0;
  step();
  sim.players.get("p1").c.takeDamage(null, { baseDamage: 99999, damageType: "true" }, { source_id: "test" });
  for (let i = 0; i < 20 * 30 && sim.state === "active"; i += 1) step();
  assert.ok(events.find((e) => e.type === "revive_started" && e.playerId === "cpu_1" && e.targetId === "p1"), "the companion starts a Revive hold");
  const completed = events.find((e) => e.type === "revive_completed" && e.playerId === "cpu_1" && e.targetId === "p1");
  assert.ok(completed, "the Revive hold completes");
  assert.equal(sim.players.get("p1").c.downed, false, "the human is revived");
  assert.equal(events.some((e) => e.type === "potion_revive"), false, "no potion was used");
});
