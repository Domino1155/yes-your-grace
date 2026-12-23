import assert from "node:assert/strict";
import { existsSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { loadGameData } from "../server/dist/server/src/data/loader.js";
import { RoomManager } from "../server/dist/server/src/lobby/RoomManager.js";
import { ProfileStore, defaultProfile, levelForXp, normalizeProfile, sanitizeProfileKey } from "../server/dist/server/src/persistence/ProfileStore.js";
import { MissionSim } from "../server/dist/server/src/sim/mission.js";
import { parseClientMessageV2, parseServerMessageV2 } from "../server/dist/shared/protocol/v2.js";

// Phase 7: Loot, Inventory and Player Progression (server side + data).
//   - progression.json save rules and loot.json rewards (potions, buffs, mana, future, nothing)
//   - protocol v2: hello profileKey, mission.result progress
//   - ProfileStore: clamping, XP/levels, completion, future unlocks, file persistence
//   - MissionSim: profile potions carried in, mana and future pickups, caps
//   - RoomManager: server-validated profile persistence across missions and store reloads

const repoRoot = fileURLToPath(new URL("..", import.meta.url));
const data = loadGameData(path.join(repoRoot, "shared", "data"));
const DT = 1 / 30;
const KEY_A = "rb_test_player_aaaa1111";
const KEY_B = "rb_test_player_bbbb2222";

function tempStorePath() {
  const dir = mkdtempSync(path.join(os.tmpdir(), "rb-profiles-"));
  return { dir, file: path.join(dir, "profiles.db") };
}

function simWith(players, seed = 4242) {
  return new MissionSim(data, { seed, players });
}

function stepSim(sim, ticks, events = []) {
  for (let i = 0; i < ticks; i += 1) {
    sim.step(DT);
    events.push(...sim.drainEvents());
  }
  return events;
}

function pushPickup(sim, player, fields) {
  const pickup = {
    id: `pickup_t_${sim.pickups.length + 1}`,
    kind: "potion",
    buffId: "",
    futureId: "",
    name: "Item",
    color: "#e2b85b",
    x: player.c.position.x,
    y: sim.groundY,
    ttl: 30,
    claimLock: 0,
    ...fields,
  };
  sim.pickups.push(pickup);
  return pickup;
}

// ---------------------------------------------------------------------------
// Data
// ---------------------------------------------------------------------------

test("progression.json: save rules match balance and cover the roster, XP, levels and future unlocks", () => {
  const save = data.progression.save;
  assert.equal(save.version, 1);
  assert.equal(save.soloStorageKey, "realmbreakers.profile.v1");
  assert.equal(save.startingPotions, 3);
  assert.equal(save.maxPotions, 3);
  assert.equal(save.maxPotions, data.balance.rules.maxPotions);
  assert.equal(save.heroes.length, data.heroes.heroes.length, "one save entry per hero");
  assert.ok(save.heroes.every((h) => h.unlocked === true), "all heroes unlocked by default (existing hero select unchanged)");
  assert.deepEqual(save.xp, { bandit: 5, boss: 150, civilian: 25, container: 10, pickup: 5, missionComplete: 200 });
  assert.equal(save.levels[0], 0);
  for (let i = 1; i < save.levels.length; i += 1) assert.ok(save.levels[i] > save.levels[i - 1], "levels ascend");
  assert.equal(save.futureUnlocks.length, 1);
  assert.equal(save.futureUnlocks[0].id, "relic_shard");
  assert.ok(save.futureUnlocks[0].name.length > 0 && save.futureUnlocks[0].color.length > 0);
});

test("loot.json: 4 container types with loot tables that can hold potions, buffs, mana, future rewards or nothing", () => {
  const containers = data.loot.containers;
  assert.deepEqual(containers.map((c) => c.id), ["barrel", "wooden_crate", "treasure_chest", "supply_box"]);
  assert.deepEqual(containers.map((c) => c.openMethod), ["attack", "attack", "interact", "interact"]);
  const wp = data.loot.worldPickup;
  assert.equal(wp.potionAtCapacity, "leave_in_world");
  assert.equal(wp.manaAtFull, "leave_in_world");
  assert.equal(wp.manaRestoreAmount, 40);
  assert.equal(wp.manaPickupRadius, 34);
  assert.equal(wp.defaultPickupRadius, 34);
  const buffIds = data.buffs.buffs.map((b) => b.id);
  assert.equal(buffIds.length, 6);
  const tables = data.loot.lootTables;
  assert.equal(tables.length, containers.length, "one loot table per container");
  for (const table of tables) {
    const total = table.entries.reduce((sum, e) => sum + e.weight, 0);
    assert.equal(total, 100, `${table.id} weights total 100`);
    const rewards = new Set(table.entries.map((e) => e.reward));
    assert.ok(rewards.has("potion"), `${table.id} can give a potion`);
    assert.ok(rewards.has("mana"), `${table.id} can give mana recovery`);
    assert.ok(rewards.has("future:relic_shard"), `${table.id} can give a future reward`);
    for (const id of buffIds) assert.ok(rewards.has(`buff:${id}`), `${table.id} can give buff:${id}`);
    if (table.id !== "treasure_chest") assert.ok(rewards.has("nothing"), `${table.id} can be empty (not every object holds loot)`);
  }
});

test("buffs.json: the six Phase 7 buffs each have a duration, strength, visual effect and HUD data", () => {
  const expected = {
    damage_up: ["damagePercent", 25, 20],
    attack_speed_up: ["attackSpeedPercent", 20, 20],
    move_speed_up: ["moveSpeedPercent", 20, 20],
    bonus_health: ["bonusMaxHpPercent", 30, 20],
    damage_reduction: ["damageReduction", 25, 15],
    mana_regen: ["manaRegenPercent", 100, 20],
  };
  for (const [id, [mod, strength, duration]] of Object.entries(expected)) {
    const def = data.buffs.buffs.find((b) => b.id === id);
    assert.ok(def, `${id} exists`);
    assert.equal(def.modifiers[mod], strength, `${id} strength`);
    assert.equal(def.durationSeconds, duration, `${id} duration`);
    assert.ok(def.color && def.applyVfx && def.expireVfx && def.name, `${id} has color, VFX and HUD name`);
  }
});

// ---------------------------------------------------------------------------
// Protocol v2
// ---------------------------------------------------------------------------

test("protocol v2: hello accepts an optional profileKey and rejects malformed keys", () => {
  const base = { type: "hello", protocol: 2, name: "Ann", client: "test" };
  const withKey = parseClientMessageV2({ ...base, profileKey: KEY_A });
  assert.equal(withKey.ok, true);
  assert.equal(withKey.value.profileKey, KEY_A);
  const without = parseClientMessageV2(base);
  assert.equal(without.ok, true);
  assert.equal(without.value.profileKey, undefined);
  for (const bad of ["short", "has space", "bad/slash/key", "x".repeat(65), 12345678]) {
    const res = parseClientMessageV2({ ...base, profileKey: bad });
    assert.equal(res.ok, false, `profileKey ${JSON.stringify(bad)} is rejected`);
  }
});

test("protocol v2: mission.result accepts an optional progress list", () => {
  const base = {
    type: "mission.result",
    result: "success",
    reason: "",
    stats: { durationSeconds: 10, banditsDefeated: 1, civiliansRescued: 0, downs: 0, revives: 0, potionRevives: 0, lootCollected: 0, containersOpened: 0 },
  };
  assert.equal(parseServerMessageV2(base).ok, true, "result without progress still valid");
  const withProgress = {
    ...base,
    progress: [{ playerId: "p1", xpGained: 250, xp: 250, level: 2, levelUp: true, potions: 2, unlockedHeroes: ["archer"], futureUnlocks: { relic_shard: 1 } }],
  };
  assert.equal(parseServerMessageV2(withProgress).ok, true, "result with progress valid");
  const bad = { ...withProgress, progress: [{ playerId: "p1", xpGained: 250 }] };
  assert.equal(parseServerMessageV2(bad).ok, false, "incomplete progress entry rejected");
});

// ---------------------------------------------------------------------------
// ProfileStore
// ---------------------------------------------------------------------------

test("ProfileStore: new profiles start with 3 potions, all heroes unlocked and zero XP", () => {
  const store = new ProfileStore(data);
  const profile = store.get(KEY_A);
  assert.equal(profile.potions, 3);
  assert.equal(profile.xp, 0);
  assert.equal(profile.level, 1);
  assert.deepEqual(profile.unlockedHeroes, data.heroes.heroes.map((h) => h.id));
  assert.deepEqual(profile.completedMissions, {});
  assert.deepEqual(profile.futureUnlocks, {});
  assert.equal(store.potionsFor(""), null, "empty key has no profile");
  assert.equal(store.potionsFor("bad key!"), null, "invalid key has no profile");
  assert.equal(sanitizeProfileKey(KEY_A), KEY_A);
  assert.equal(sanitizeProfileKey("nope"), "");
  assert.equal(store.size, 0, "reading does not create a stored entry");
});

test("ProfileStore: normalize clamps potions, drops unknown ids and recomputes the level", () => {
  const raw = {
    potions: 9,
    xp: 460,
    unlockedHeroes: ["archer", "ghost"],
    completedMissions: { mission_1_bandit_territory: { count: 2, bestSeconds: 100.5 }, fake: { count: 9 } },
    stats: { banditsDefeated: 20, bogus: 5 },
    futureUnlocks: { relic_shard: 2, fake_item: 4 },
  };
  const p = normalizeProfile(raw, data, 0);
  assert.equal(p.potions, 3, "clamped to maxPotions");
  assert.equal(p.xp, 460);
  assert.equal(p.level, 4, "levels 0/100/250/450 reached");
  assert.deepEqual(Object.keys(p.completedMissions), ["mission_1_bandit_territory"]);
  assert.equal(p.stats.banditsDefeated, 20);
  assert.equal("bogus" in p.stats, false);
  assert.deepEqual(p.futureUnlocks, { relic_shard: 2 });
  const neg = normalizeProfile({ potions: -3, xp: -50 }, data, 0);
  assert.equal(neg.potions, 0);
  assert.equal(neg.xp, 0);
  const fallback = normalizeProfile("garbage", data, 0);
  assert.deepEqual(fallback, defaultProfile(data, 0));
  assert.equal(levelForXp(0, data.progression.save.levels), 1);
  assert.equal(levelForXp(100, data.progression.save.levels), 2);
  assert.equal(levelForXp(999999, data.progression.save.levels), data.progression.save.levels.length);
});

test("ProfileStore: recordMission adds XP, level, completion, future unlocks and keeps the potions carried out", () => {
  const store = new ProfileStore(data);
  const result = store.recordMission(KEY_A, {
    missionId: "mission_1_bandit_territory",
    heroId: "archer",
    result: "success",
    seconds: 300,
    stats: { banditsDefeated: 72, civiliansRescued: 4, containersOpened: 14, pickupsCollected: 10 },
    potions: 2,
    futureUnlocks: { relic_shard: 1 },
  });
  const expectedXp = 72 * 5 + 4 * 25 + 14 * 10 + 10 * 5 + 150 + 200;
  assert.equal(result.xpGained, expectedXp);
  assert.equal(result.levelBefore, 1);
  assert.equal(result.levelAfter, result.profile.level);
  assert.equal(result.levelUp, true);
  assert.equal(result.profile.xp, expectedXp);
  assert.equal(result.profile.potions, 2);
  assert.deepEqual(result.profile.completedMissions.mission_1_bandit_territory, { count: 1, bestSeconds: 300 });
  assert.equal(result.profile.stats.missionsCompleted, 1);
  assert.equal(result.profile.stats.bossesDefeated, 1);
  assert.deepEqual(result.profile.futureUnlocks, { relic_shard: 1 });

  const failed = store.recordMission(KEY_A, {
    missionId: "mission_1_bandit_territory",
    heroId: "archer",
    result: "failed",
    seconds: 40,
    stats: { banditsDefeated: 10, civiliansRescued: 1, containersOpened: 2, pickupsCollected: 3 },
    potions: 0,
  });
  assert.equal(failed.xpGained, 10 * 5 + 1 * 25 + 2 * 10 + 3 * 5, "failed run: no boss or completion bonus");
  assert.equal(failed.profile.stats.missionsFailed, 1);
  assert.equal(failed.profile.completedMissions.mission_1_bandit_territory.count, 1, "failed run does not count as completion");
  assert.equal(failed.profile.potions, 0);
  assert.equal(failed.profile.xp, expectedXp + failed.xpGained);
  assert.equal(failed.levelUp, false);

  // Potion snapshot (leave mid-mission) only changes potions.
  const snap = store.applyMissionSnapshot(KEY_A, { potions: 1 });
  assert.equal(snap.potions, 1);
  assert.deepEqual(snap.futureUnlocks, { relic_shard: 1 });
  assert.equal(store.get(KEY_A).potions, 1);
});

test("ProfileStore: profiles persist to the SQLite database and survive a reload", async () => {
  const { dir, file } = tempStorePath();
  try {
    const store = new ProfileStore(data, { path: file });
    await store.init();
    store.recordMission(KEY_A, {
      missionId: "mission_1_bandit_territory",
      heroId: "archer",
      result: "success",
      seconds: 200,
      stats: { banditsDefeated: 5, civiliansRescued: 1, containersOpened: 2, pickupsCollected: 4 },
      potions: 1,
      futureUnlocks: { relic_shard: 1 },
    });
    assert.ok(store.writes >= 1);
    await store.flush();
    await store.close();
    assert.ok(existsSync(file), "the SQLite database file exists");

    // The saved profile is a row in the profiles table.
    const raw = new DatabaseSync(file, { readOnly: true });
    try {
      const row = raw.prepare("SELECT profile_key, account_id, data FROM profiles WHERE profile_key = ?").get(KEY_A);
      assert.equal(row.profile_key, KEY_A);
      assert.equal(row.account_id, null, "a guest profile has no account");
      assert.equal(JSON.parse(row.data).potions, 1, "the row holds the saved profile");
    } finally {
      raw.close();
    }

    const reloaded = new ProfileStore(data, { path: file });
    await reloaded.init();
    const profile = reloaded.get(KEY_A);
    assert.equal(profile.potions, 1, "potions survive a restart");
    assert.equal(profile.xp, 5 * 5 + 25 + 20 + 20 + 150 + 200, "XP survives a restart");
    assert.equal(profile.completedMissions.mission_1_bandit_territory.count, 1, "completed missions survive a restart");
    assert.deepEqual(profile.futureUnlocks, { relic_shard: 1 }, "future unlocks survive a restart");
    await reloaded.close();

    // A file that is not a database is reported and ignored: empty store, no throw.
    writeFileSync(file, "{broken", "utf8");
    const broken = new ProfileStore(data, { path: file });
    await broken.init();
    assert.equal(broken.size, 0, "a corrupt database file is ignored");
    assert.ok(broken.error.length > 0, "the load error is reported");
    assert.equal(broken.get(KEY_A).potions, 3, "falls back to a new profile");
    await broken.close();
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

// ---------------------------------------------------------------------------
// MissionSim
// ---------------------------------------------------------------------------

test("sim: a stored profile sets the potions carried into the mission (0..3, omitted = 3)", () => {
  const sim = simWith([
    { id: "p1", name: "Ann", heroId: "archer", potions: 0 },
    { id: "p2", name: "Bob", heroId: "templar", potions: 2 },
    { id: "p3", name: "Cid", heroId: "healer", potions: 9 },
    { id: "p4", name: "Dee", heroId: "mage" },
  ]);
  assert.equal(sim.players.get("p1").c.potions, 0);
  assert.equal(sim.players.get("p2").c.potions, 2);
  assert.equal(sim.players.get("p3").c.potions, 3, "clamped to maxPotions");
  assert.equal(sim.players.get("p4").c.potions, 3, "no profile value = full belt");
  const snap = sim.snapshotFor("p2", 1, []);
  assert.equal(snap.players.find((p) => p.id === "p2").potions, 2, "snapshot carries the potion count");
});

test("sim: mana pickup restores mana, stays at full mana, and potion pickups still respect the 3 cap", () => {
  const sim = simWith([{ id: "p1", name: "Ann", heroId: "archer" }]);
  const p = sim.players.get("p1");
  p.c.stats.mana = 0;
  pushPickup(sim, p, { kind: "mana", name: "Mana Draught" });
  const events = stepSim(sim, 4);
  const collected = events.find((e) => e.type === "pickup_collected" && e.kind === "mana");
  assert.ok(collected, "mana pickup collected");
  assert.equal(sim.pickups.length, 0);
  assert.ok(p.c.stats.mana >= 40 && p.c.stats.mana <= p.c.stats.maxMana(), `mana restored (${p.c.stats.mana})`);
  assert.equal(sim.profileSnapshot("p1").pickupsCollected, 1);

  p.c.stats.mana = p.c.stats.maxMana();
  pushPickup(sim, p, { kind: "mana", name: "Mana Draught" });
  stepSim(sim, 15);
  assert.equal(sim.pickups.length, 1, "mana draught stays in the world at full mana");

  // Potions: at the cap a potion pickup stays, below it the hero collects up to 3.
  p.c.potions = 3;
  pushPickup(sim, p, { kind: "potion", name: "Health Potion" });
  stepSim(sim, 15);
  assert.equal(p.c.potions, 3, "never above three potions");
  p.c.potions = 2;
  const got = stepSim(sim, 4);
  assert.ok(got.some((e) => e.type === "pickup_collected" && e.kind === "potion"));
  assert.equal(p.c.potions, 3);
  const snap = sim.profileSnapshot("p1");
  assert.equal(snap.potions, 3);
  assert.equal(snap.pickupsCollected, 2, "mana + one potion pickup counted for the profile");
});

test("sim: future reward pickup is tracked per player and reported in the profile snapshot", () => {
  const sim = simWith([
    { id: "p1", name: "Ann", heroId: "archer" },
    { id: "p2", name: "Bob", heroId: "templar" },
  ]);
  const p1 = sim.players.get("p1");
  pushPickup(sim, p1, { kind: "future", futureId: "relic_shard", name: "Relic Shard" });
  const events = stepSim(sim, 4);
  const ev = events.find((e) => e.type === "pickup_collected" && e.kind === "future");
  assert.ok(ev, "future pickup collected");
  assert.equal(ev.futureId, "relic_shard");
  assert.deepEqual(sim.profileSnapshot("p1").futureUnlocks, { relic_shard: 1 });
  assert.deepEqual(sim.profileSnapshot("p2").futureUnlocks, {}, "other players are not credited");
  assert.equal(sim.profileSnapshot("p2").pickupsCollected, 0);
});

// ---------------------------------------------------------------------------
// RoomManager: server-validated persistence in multiplayer
// ---------------------------------------------------------------------------

function setup(options = {}) {
  let now = 1_700_000_000_000;
  const rm = new RoomManager(data, { now: () => now, ...options });
  const connect = (name, profileKey) => {
    const inbox = [];
    const client = {
      name,
      inbox,
      playerId: "",
      resumeToken: "",
      send(message) {
        rm.handleMessage(client.playerId, message);
      },
      leave() {
        client.send({ type: "mission.leave" });
      },
      clear() {
        inbox.length = 0;
      },
      of(type) {
        return inbox.filter((m) => m.type === type);
      },
      last(type) {
        const list = inbox.filter((m) => m.type === type);
        return list[list.length - 1];
      },
    };
    const hello = { type: "hello", protocol: 2, name, client: "test" };
    if (profileKey !== undefined) hello.profileKey = profileKey;
    const result = rm.handleHello(`conn_${name}_${Math.random()}`, { send: (m) => inbox.push(m) }, hello);
    client.playerId = result.playerId;
    client.resumeToken = result.resumeToken;
    return client;
  };
  return {
    rm,
    connect,
    advance(ms) {
      let left = ms;
      while (left > 0) {
        const step = Math.min(left, 100);
        now += step;
        left -= step;
        rm.tick(now);
      }
    },
  };
}

function startParty(env, entries) {
  const host = env.connect(entries[0].name, entries[0].key);
  host.send({ type: "room.create" });
  const code = host.last("room.state").room.code;
  const guests = entries.slice(1).map((entry) => {
    const c = env.connect(entry.name, entry.key);
    c.send({ type: "room.join", code });
    return c;
  });
  const all = [host, ...guests];
  for (const c of all) c.send({ type: "lobby.ready", ready: true });
  for (const c of all) c.clear();
  host.send({ type: "lobby.start" });
  return { host, guests, all, code };
}

function winMission(env, all) {
  const room = env.rm.rooms.values().next().value;
  const sim = room.sim;
  for (const w of sim.waves) {
    w.spawned = true;
    w.cleared = true;
  }
  for (const rec of sim.civilians.civilians) {
    rec.state = "rescued";
    rec.phase = "rewarded";
  }
  env.advance(200);
  for (const c of all) assert.equal(c.last("mission.result")?.result, "success");
  return room;
}

test("multiplayer: hello profileKey loads stored potions into the mission and the result saves progress", async () => {
  const { dir, file } = tempStorePath();
  try {
    // Seed a stored profile with 1 potion and 50 XP for player A.
    const seed = new ProfileStore(data, { path: file });
    await seed.init();
    seed.applyMissionSnapshot(KEY_A, { potions: 1 });
    // XP: add via a failed run so the profile is no longer a fresh one.
    seed.recordMission(KEY_A, {
      missionId: "mission_1_bandit_territory",
      heroId: "archer",
      result: "failed",
      seconds: 10,
      stats: { banditsDefeated: 2, civiliansRescued: 0, containersOpened: 0, pickupsCollected: 0 },
      potions: 1,
    });
    const xpBefore = seed.get(KEY_A).xp;
    assert.equal(seed.get(KEY_A).potions, 1);
    await seed.flush();
    await seed.close();

    const store = new ProfileStore(data, { path: file });
    await store.init();
    const env = setup({ profiles: store });
    const { host, guests, all } = startParty(env, [
      { name: "Ann", key: KEY_A },
      { name: "Bob", key: KEY_B },
      { name: "Cid" }, // no profileKey: old behaviour, no server profile
    ]);
    assert.equal(env.rm.sessions.get(host.playerId).profileKey, KEY_A, "session keeps the profile key");
    assert.equal(env.rm.sessions.get(guests[1].playerId).profileKey, "", "no key = no server profile");
    assert.equal(host.last("mission.start").players.length, 3);

    const room = env.rm.rooms.values().next().value;
    const sim = room.sim;
    const annSim = sim.players.get(host.playerId);
    const bobSim = sim.players.get(guests[0].playerId);
    const cidSim = sim.players.get(guests[1].playerId);
    assert.equal(annSim.c.potions, 1, "Ann starts with her stored 1 potion");
    assert.equal(bobSim.c.potions, 3, "Bob's new profile starts with 3 potions");
    assert.equal(cidSim.c.potions, 3, "Cid (no profile key) starts with the full belt");

    // Ann picks up a potion, a future item and spends one potion during the mission.
    annSim.c.potions = 0;
    pushPickup(sim, annSim, { kind: "potion", name: "Health Potion" });
    pushPickup(sim, annSim, { kind: "future", futureId: "relic_shard", name: "Relic Shard" });
    stepSim(sim, 6);
    assert.equal(annSim.c.potions, 1, "Ann collected a potion during the mission");
    // Bob consumes a potion too.
    bobSim.c.potions = 2;

    winMission(env, all);
    const result = host.last("mission.result");
    assert.equal(parseServerMessageV2(result).ok, true, "mission.result with progress passes protocol validation");
    assert.ok(Array.isArray(result.progress), "result carries progress");
    assert.equal(result.progress.length, 2, "one entry per player with a profile key (Cid has none)");
    const annProgress = result.progress.find((p) => p.playerId === host.playerId);
    const bobProgress = result.progress.find((p) => p.playerId === guests[0].playerId);
    assert.ok(annProgress && bobProgress);
    assert.equal(result.progress.find((p) => p.playerId === guests[1].playerId), undefined, "no progress entry without a key");
    const stats = result.stats;
    const expectedXp = stats.banditsDefeated * 5 + stats.civiliansRescued * 25 + stats.containersOpened * 10 + 2 * 5 + 150 + 200;
    assert.equal(annProgress.xpGained, expectedXp, "XP = party stats + Ann's 2 pickups + boss + completion");
    assert.equal(annProgress.xp, xpBefore + expectedXp);
    assert.equal(annProgress.potions, 1, "server keeps the potions the sim says Ann carried out");
    assert.deepEqual(annProgress.futureUnlocks, { relic_shard: 1 }, "future unlock recorded by the server");
    assert.equal(annProgress.unlockedHeroes.length, data.heroes.heroes.length);
    assert.equal(typeof annProgress.level, "number");
    assert.equal(bobProgress.potions, 2, "Bob's stored potions follow his sim count");
    assert.equal(bobProgress.futureUnlocks.relic_shard, undefined);

    // Saved in the database: a fresh store from the same file sees the same data.
    await store.flush();
    await store.close();
    const afterStore = new ProfileStore(data, { path: file });
    await afterStore.init();
    const after = afterStore.get(KEY_A);
    assert.equal(after.xp, xpBefore + expectedXp);
    assert.equal(after.potions, 1);
    assert.equal(after.completedMissions.mission_1_bandit_territory.count, 1, "completion saved");
    assert.deepEqual(after.futureUnlocks, { relic_shard: 1 });
    await afterStore.close();
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("multiplayer: retry starts from the stored potions (0 potions means an empty belt)", () => {
  const store = new ProfileStore(data);
  const env = setup({ profiles: store });
  const { host, all } = startParty(env, [{ name: "Ann", key: KEY_A }]);
  const room = env.rm.rooms.values().next().value;
  room.sim.players.get(host.playerId).c.potions = 0, "Ann uses all potions";
  // Lose the mission: down the only player.
  const p = room.sim.players.get(host.playerId);
  p.c.stats.hp = 1;
  p.c.takeDamage(null, { baseDamage: 99999, damageType: "true" }, { source_id: "test" });
  env.advance(500);
  const failed = host.last("mission.result");
  assert.equal(failed?.result, "failed", "mission failed with all players downed");
  assert.equal(failed.progress[0].potions, 0, "server saved the empty potion inventory");
  assert.equal(store.get(KEY_A).potions, 0);

  host.send({ type: "mission.retry" });
  const restart = host.last("mission.start");
  assert.equal(restart.players[0].id, host.playerId);
  const newSim = env.rm.rooms.values().next().value.sim;
  assert.equal(newSim.players.get(host.playerId).c.potions, 0, "retry carries the stored 0 potions");
  void all;
});

test("multiplayer: leaving mid-mission saves the potions carried at that moment", () => {
  const store = new ProfileStore(data);
  const env = setup({ profiles: store });
  const { host, guests, code } = startParty(env, [
    { name: "Ann", key: KEY_A },
    { name: "Bob", key: KEY_B },
  ]);
  const room = env.rm.rooms.values().next().value;
  const annSim = room.sim.players.get(host.playerId);
  annSim.c.potions = 2;
  host.leave();
  assert.equal(store.get(KEY_A).potions, 2, "Ann's potions saved when she leaves mid-mission");
  assert.equal(env.rm.sessions.get(host.playerId).profileKey, KEY_A, "session keeps the profile key after leaving");
  // Bob finishes the mission alone and gets his own progress.
  winMission(env, [guests[0]]);
  const result = guests[0].last("mission.result");
  assert.equal(result.progress.length, 1, "only the remaining profiled player is recorded");
  assert.equal(result.progress[0].playerId, guests[0].playerId);
  void code;
});

test("multiplayer: players without a profile key keep the old behaviour (no progress, full belt)", () => {
  const env = setup();
  const { host, all } = startParty(env, [{ name: "Ann" }, { name: "Bob" }]);
  const room = env.rm.rooms.values().next().value;
  for (const id of room.players) assert.equal(room.sim.players.get(id).c.potions, 3);
  winMission(env, all);
  for (const c of all) {
    const result = c.last("mission.result");
    assert.equal(result.result, "success");
    assert.equal(result.progress, undefined, "no progress list without profile keys");
  }
});
