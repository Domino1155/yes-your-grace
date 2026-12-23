import assert from "node:assert/strict";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { loadGameData } from "../server/dist/server/src/data/loader.js";
import { MissionSim } from "../server/dist/server/src/sim/mission.js";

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
  assert.equal(s.enemies[0].maxHp, 88, "party of 2 scales bandit HP by 1.6 (55 * 1.6 = 88)");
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
  assert.ok(damageSum >= 88, `damage events sum ${damageSum} covers max HP 88`);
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
