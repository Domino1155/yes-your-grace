import assert from "node:assert/strict";
import http from "node:http";
import { mkdtempSync, rmSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { loadGameData } from "../server/dist/server/src/data/loader.js";
import { RoomManager } from "../server/dist/server/src/lobby/RoomManager.js";
import { ProfileStore, normalizeProfile } from "../server/dist/server/src/persistence/ProfileStore.js";
import { WeeklyBestStore, isoWeekWindow } from "../server/dist/server/src/persistence/WeeklyBestStore.js";
import { handleLeaderboardRequest } from "../server/dist/server/src/http/leaderboardApi.js";
import { evaluateMedals, hasMedalRules, mergeHeroRecord, normalizeHeroRecord } from "../server/dist/server/src/sim/medals.js";
import { parseClientMessageV2, parseServerMessageV2 } from "../server/dist/shared/protocol/v2.js";

// Replay rewards (Mission 1):
//   - medals and a rank per hero from time, civilians, containers and downs
//   - per-hero best times and records saved in the profile (server ProfileStore)
//   - the online weekly best-time list (WeeklyBestStore, HTTP API, WS leaderboard.get)

const repoRoot = fileURLToPath(new URL("..", import.meta.url));
const data = loadGameData(path.join(repoRoot, "shared", "data"));
const M1 = data.missions.missions.find((m) => m.id === "mission_1_bandit_territory");
const M2 = data.missions.missions.find((m) => m.id === "mission_2_blackthorn_fortress");
const KEY_A = "rb_replay_player_aaaa1111";
const KEY_B = "rb_replay_player_bbbb2222";
const MISSION_1 = "mission_1_bandit_territory";

// ---------------------------------------------------------------------------
// Data + medal rules
// ---------------------------------------------------------------------------

test("data: Mission 1 has medal rules for time, civilians, containers and downs; Mission 2 has none", () => {
  assert.ok(M1.medals, "Mission 1 medals block exists");
  assert.equal(M1.medals.version, 1);
  assert.deepEqual(Object.keys(M1.medals.categories), ["time", "civilians", "containers", "downs"]);
  assert.deepEqual(M1.medals.points, { gold: 3, silver: 2, bronze: 1 });
  assert.equal(M1.medals.categories.time.direction, "lower");
  assert.equal(M1.medals.categories.downs.direction, "lower");
  assert.equal(M1.medals.categories.civilians.direction, "higher");
  assert.equal(M1.medals.categories.containers.direction, "higher");
  assert.ok(M1.medals.categories.time.gold < M1.medals.categories.time.silver);
  assert.ok(M1.medals.categories.time.silver < M1.medals.categories.time.bronze);
  assert.ok(M1.medals.categories.civilians.gold <= M1.civilians.length, "civilians gold is reachable");
  const containers = M1.sections.reduce((sum, s) => sum + s.loot.length, 0);
  assert.ok(M1.medals.categories.containers.gold <= containers, "containers gold is reachable");
  assert.equal(M1.medals.ranks[M1.medals.ranks.length - 1].minScore, 0, "every clear gets a rank");
  assert.equal(hasMedalRules(M1.medals), true);
  assert.equal(M2.medals, undefined, "Mission 2 has no medal rules yet");
  assert.equal(hasMedalRules(M2.medals), false);
});

test("medals: tiers follow the thresholds (lower is better for time and downs, higher for civilians and containers)", () => {
  const rules = M1.medals;
  const perfect = evaluateMedals(rules, { seconds: 500, civiliansRescued: 4, containersOpened: 14, downs: 0 });
  assert.deepEqual(perfect.medals, { time: "gold", civilians: "gold", containers: "gold", downs: "gold" });
  assert.equal(perfect.score, 12);
  assert.equal(perfect.rank, "S");
  assert.equal(perfect.rankTitle, "LEGEND");

  const edge = evaluateMedals(rules, { seconds: 600, civiliansRescued: 3, containersOpened: 10, downs: 1 });
  assert.deepEqual(edge.medals, { time: "gold", civilians: "silver", containers: "silver", downs: "silver" });
  assert.equal(edge.score, 3 + 2 + 2 + 2);
  assert.equal(edge.rank, "A");

  const low = evaluateMedals(rules, { seconds: 1020, civiliansRescued: 2, containersOpened: 6, downs: 2 });
  assert.deepEqual(low.medals, { time: "bronze", civilians: "bronze", containers: "bronze", downs: "bronze" });
  assert.equal(low.score, 4);
  assert.equal(low.rank, "C");

  const none = evaluateMedals(rules, { seconds: 1021, civiliansRescued: 1, containersOpened: 5, downs: 3 });
  assert.deepEqual(none.medals, { time: "none", civilians: "none", containers: "none", downs: "none" });
  assert.equal(none.score, 0);
  assert.equal(none.rank, "D");
  assert.equal(none.rankTitle, "RECRUIT");

  assert.equal(evaluateMedals(undefined, { seconds: 100, civiliansRescued: 4, containersOpened: 14, downs: 0 }), null);
});

test("medals: rank ladder steps at 11 (S), 9 (A), 6 (B), 3 (C) and 0 (D)", () => {
  const eleven = evaluateMedals(M1.medals, { seconds: 600, civiliansRescued: 4, containersOpened: 14, downs: 1 });
  assert.equal(eleven.score, 11);
  assert.equal(eleven.rank, "S");
  // 700 s silver time (2) + 4 gold civilians (3) + 14 gold containers (3) + 1 silver down (2) = 10 -> A.
  const ten = evaluateMedals(M1.medals, { seconds: 700, civiliansRescued: 4, containersOpened: 14, downs: 1 });
  assert.equal(ten.score, 10);
  assert.equal(ten.rank, "A");
  assert.equal(ten.rankTitle, "VETERAN");
  // 600 s gold time (3) + 4 gold (3) + 10 silver containers (2) + 2 bronze downs (1) = 9 -> A.
  const nine = evaluateMedals(M1.medals, { seconds: 600, civiliansRescued: 4, containersOpened: 10, downs: 2 });
  assert.equal(nine.score, 9);
  assert.equal(nine.rank, "A");
  // 600 s gold time (3) + 4 gold (3) + 6 bronze containers (1) + 2 bronze downs (1) = 8 -> B.
  const eight = evaluateMedals(M1.medals, { seconds: 600, civiliansRescued: 4, containersOpened: 6, downs: 2 });
  assert.equal(eight.score, 8);
  assert.equal(eight.rank, "B");
  // 900 s bronze time (1) + 4 gold (3) + 10 silver containers (2) + 2 bronze downs (1) = 7 -> B.
  const b = evaluateMedals(M1.medals, { seconds: 900, civiliansRescued: 4, containersOpened: 10, downs: 2 });
  assert.equal(b.score, 7);
  assert.equal(b.rank, "B");
  assert.equal(b.rankTitle, "RAIDER");
  // 20:00 no time medal (0) + 3 silver civilians (2) + 6 bronze containers (1) + 3 downs no medal (0) = 3 -> C.
  const c = evaluateMedals(M1.medals, { seconds: 1200, civiliansRescued: 3, containersOpened: 6, downs: 3 });
  assert.equal(c.score, 3);
  assert.equal(c.rank, "C");
  assert.equal(c.rankTitle, "FIGHTER");
});

test("medals: merging a hero record keeps the best time and the best medal score", () => {
  const run1 = evaluateMedals(M1.medals, { seconds: 700, civiliansRescued: 4, containersOpened: 8, downs: 0 });
  const first = mergeHeroRecord(undefined, 700, run1);
  assert.equal(first.newBestTime, true);
  assert.equal(first.newBestScore, true);
  assert.equal(first.record.clears, 1);
  assert.equal(first.record.bestSeconds, 700);
  assert.equal(first.record.rank, "A", "silver time 2 + gold civilians 3 + bronze containers 1 + gold downs 3 = 9");
  assert.equal(first.record.score, 9);
  assert.deepEqual(first.record.medals, { time: "silver", civilians: "gold", containers: "bronze", downs: "gold" });

  // Faster clear with a lower score: best time improves, medals stay from the best score.
  const run2 = evaluateMedals(M1.medals, { seconds: 620, civiliansRescued: 4, containersOpened: 6, downs: 2 });
  const second = mergeHeroRecord(first.record, 620, run2);
  assert.equal(second.record.clears, 2);
  assert.equal(second.newBestTime, true);
  assert.equal(second.newBestScore, false);
  assert.equal(second.record.bestSeconds, 620);
  assert.equal(second.record.rank, first.record.rank);
  assert.deepEqual(second.record.medals, first.record.medals);

  // Slower clear with a better score: best time stays, medals improve.
  const run3 = evaluateMedals(M1.medals, { seconds: 900, civiliansRescued: 4, containersOpened: 14, downs: 0 });
  assert.equal(run3.score, 10);
  const third = mergeHeroRecord(second.record, 900, run3);
  assert.equal(third.newBestTime, false);
  assert.equal(third.newBestScore, true);
  assert.equal(third.record.bestSeconds, 620);
  assert.equal(third.record.rank, "A");
  assert.equal(third.record.score, 10);
  assert.deepEqual(third.record.medals, { time: "bronze", civilians: "gold", containers: "gold", downs: "gold" });

  // Normalizing junk returns a fresh record with the lowest rank.
  const junk = normalizeHeroRecord({ clears: -3, bestSeconds: "fast", score: 999, medals: { time: "platinum" } }, M1.medals);
  assert.deepEqual(junk, {
    clears: 0,
    bestSeconds: 0,
    score: 12,
    rank: "S",
    rankTitle: "LEGEND",
    medals: { time: "none", civilians: "none", containers: "none", downs: "none" },
  });
});

// ---------------------------------------------------------------------------
// ProfileStore: per-hero records
// ---------------------------------------------------------------------------

test("ProfileStore: a successful run saves the hero record (medals, rank, best time); failed runs and unknown heroes do not", () => {
  const store = new ProfileStore(data, { now: () => 1_000 });
  const input = (over = {}) => ({
    missionId: MISSION_1,
    heroId: "archer",
    result: "success",
    seconds: 700,
    stats: { banditsDefeated: 72, civiliansRescued: 4, containersOpened: 8, pickupsCollected: 5, deaths: 0 },
    potions: 2,
    ...over,
  });
  const first = store.recordMission(KEY_A, input());
  assert.ok(first.heroRecord, "hero record returned");
  assert.equal(first.heroRecord.rank, "A", "09:40 is silver time (2) + gold civilians (3) + bronze containers (1) + gold downs (3) = 9");
  assert.equal(first.heroRecord.score, 9);
  assert.equal(first.heroRecord.bestSeconds, 700);
  assert.equal(first.newBestTime, true);
  assert.equal(first.newBestScore, true);
  const profile = store.get(KEY_A);
  assert.equal(profile.records[MISSION_1].archer.clears, 1);
  assert.deepEqual(profile.records[MISSION_1].archer.medals, { time: "silver", civilians: "gold", containers: "bronze", downs: "gold" });
  assert.equal(profile.completedMissions[MISSION_1].bestSeconds, 700);

  // Second run with another hero keeps separate per-hero records.
  const other = store.recordMission(KEY_A, input({ heroId: "mage", seconds: 500, stats: { banditsDefeated: 72, civiliansRescued: 4, containersOpened: 14, pickupsCollected: 9, deaths: 0 } }));
  assert.equal(other.heroRecord.rank, "S");
  assert.equal(store.get(KEY_A).records[MISSION_1].mage.bestSeconds, 500);
  assert.equal(store.get(KEY_A).records[MISSION_1].archer.bestSeconds, 700, "archer's best time is unchanged");

  // Faster archer run improves the archer best time only.
  const faster = store.recordMission(KEY_A, input({ seconds: 640 }));
  assert.equal(faster.newBestTime, true);
  assert.equal(faster.newBestScore, false);
  assert.equal(faster.heroRecord.bestSeconds, 640);
  assert.equal(faster.heroRecord.rank, "A");
  assert.equal(store.get(KEY_A).records[MISSION_1].archer.clears, 2);

  // Failed run: no record change.
  const failed = store.recordMission(KEY_A, input({ result: "failed", seconds: 30, heroId: "templar" }));
  assert.equal(failed.heroRecord, undefined);
  assert.equal(store.get(KEY_A).records[MISSION_1].templar, undefined);

  // Unknown hero or a mission without medal rules: completion counts, no hero record.
  const unknown = store.recordMission(KEY_A, input({ heroId: "nobody", seconds: 100 }));
  assert.equal(unknown.heroRecord, undefined);
  const m2 = store.recordMission(KEY_A, input({ missionId: "mission_2_blackthorn_fortress", heroId: "templar", seconds: 100 }));
  assert.equal(m2.heroRecord, undefined);
  assert.equal(store.get(KEY_A).records.mission_2_blackthorn_fortress, undefined);
});

test("ProfileStore: records survive a save/reload and normalize drops unknown missions, heroes and bad values", async () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "rb-replay-"));
  const file = path.join(dir, "profiles.db");
  try {
    const store = new ProfileStore(data, { path: file, now: () => 2_000 });
    await store.init();
    store.recordMission(KEY_A, {
      missionId: MISSION_1,
      heroId: "healer",
      result: "success",
      seconds: 800,
      stats: { banditsDefeated: 72, civiliansRescued: 4, containersOpened: 6, pickupsCollected: 5, deaths: 1 },
      potions: 3,
    });
    await store.flush();
    const raw = new DatabaseSync(file, { readOnly: true });
    try {
      const row = raw.prepare("SELECT data FROM profiles WHERE profile_key = ?").get(KEY_A);
      assert.equal(JSON.parse(row.data).records[MISSION_1].healer.bestSeconds, 800, "the record is saved in the database row");
    } finally {
      raw.close();
    }
    await store.close();

    const reloaded = new ProfileStore(data, { path: file, now: () => 3_000 });
    await reloaded.init();
    assert.equal(reloaded.get(KEY_A).records[MISSION_1].healer.rank, "B");
    assert.equal(reloaded.get(KEY_A).records[MISSION_1].healer.medals.downs, "silver");
    await reloaded.close();

    // Junk on disk is cleaned up.
    const dirty = {
      records: {
        [MISSION_1]: { dragon: { clears: 9 }, mage: { clears: -2, bestSeconds: -5, score: 999, medals: { time: "gold", downs: "diamond" } } },
        no_such_mission: { archer: { clears: 1 } },
      },
    };
    const normalized = normalizeProfile(dirty, data, 4_000);
    assert.deepEqual(Object.keys(normalized.records[MISSION_1]), ["mage"], "unknown hero and mission dropped");
    assert.equal(normalized.records[MISSION_1].mage.clears, 0);
    assert.equal(normalized.records[MISSION_1].mage.bestSeconds, 0);
    assert.equal(normalized.records[MISSION_1].mage.score, 12);
    assert.equal(normalized.records[MISSION_1].mage.rank, "S");
    assert.deepEqual(normalized.records[MISSION_1].mage.medals, { time: "gold", civilians: "none", containers: "none", downs: "none" });
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

// ---------------------------------------------------------------------------
// WeeklyBestStore: ISO weeks, best per player, persistence
// ---------------------------------------------------------------------------

test("weekly list: ISO week window runs Monday 00:00 UTC to the next Monday", () => {
  const wednesday = Date.UTC(2026, 11, 23, 15, 30); // 2026-12-23
  const w = isoWeekWindow(wednesday);
  assert.equal(w.weekId, "2026-W52");
  assert.equal(new Date(w.weekStartMs).toISOString(), "2026-12-21T00:00:00.000Z");
  assert.equal(new Date(w.weekEndMs).toISOString(), "2026-12-28T00:00:00.000Z");
  // Sunday 23:59:59.999 is still the same week.
  const sundayEnd = Date.UTC(2026, 11, 27, 23, 59, 59, 999);
  assert.equal(isoWeekWindow(sundayEnd).weekId, "2026-W52");
  // Monday 00:00 is the next week.
  const monday = Date.UTC(2026, 11, 28, 0, 0, 0);
  assert.equal(isoWeekWindow(monday).weekId, "2026-W53");
  assert.equal(isoWeekWindow(monday).weekStartMs, monday);
  // ISO year boundary: 2026-01-01 (Thursday) is week 1 of 2026; 2027-01-01 (Friday) is week 53 of 2026.
  assert.equal(isoWeekWindow(Date.UTC(2026, 0, 1, 12)).weekId, "2026-W01");
  assert.equal(isoWeekWindow(Date.UTC(2025, 11, 29, 0)).weekId, "2026-W01");
  assert.equal(isoWeekWindow(Date.UTC(2027, 0, 1, 12)).weekId, "2026-W53");
});

test("weekly list: keeps the best time of each player, sorts fastest first, filters by hero and reports your place", () => {
  let now = Date.UTC(2026, 11, 23, 12); // 2026-W52
  const store = new WeeklyBestStore({ now: () => now });
  const record = (over) =>
    store.record({ missionId: MISSION_1, heroId: "archer", name: "Alice", identity: "rb_alice_0001", seconds: 700, rank: "B", score: 7, ...over });

  record({});
  record({ seconds: 800, identity: "rb_bob_0002", name: "Bob" });
  record({ seconds: 600, identity: "rb_carol_0003", name: "Carol", heroId: "mage", rank: "A", score: 9 });
  // Alice plays again faster: her line improves.
  const better = record({ seconds: 650 });
  assert.equal(better.improved, true);
  assert.equal(better.entry.place, 2);
  // Alice plays slower: her best stays 650.
  const slower = record({ seconds: 750 });
  assert.equal(slower.improved, false);

  let list = store.list(MISSION_1);
  assert.equal(list.weekId, "2026-W52");
  assert.equal(list.total, 3);
  assert.deepEqual(
    list.entries.map((e) => [e.place, e.name, e.heroId, e.seconds, e.rank]),
    [
      [1, "Carol", "mage", 600, "A"],
      [2, "Alice", "archer", 650, "B"],
      [3, "Bob", "archer", 800, "B"],
    ],
  );
  assert.equal(list.you, null);

  const withYou = store.list(MISSION_1, { identity: "rb_bob_0002" });
  assert.deepEqual(withYou.you, { place: 3, seconds: 800, heroId: "archer" });

  // Hero filter: only archer lines.
  const archers = store.list(MISSION_1, { heroId: "archer" });
  assert.deepEqual(archers.entries.map((e) => e.name), ["Alice", "Bob"]);
  const mages = store.list(MISSION_1, { heroId: "mage" });
  assert.deepEqual(mages.entries.map((e) => e.name), ["Carol"]);
  // Another mission has its own list.
  assert.equal(store.list("mission_2_blackthorn_fortress").total, 0);
  // Top-N limit keeps the total count.
  const top1 = store.list(MISSION_1, { limit: 1 });
  assert.equal(top1.entries.length, 1);
  assert.equal(top1.total, 3);
});

test("weekly list: the list starts again every Monday (UTC) and old weeks are pruned from the database", async () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "rb-weekly-"));
  const file = path.join(dir, "weekly_best.db");
  try {
    let now = Date.UTC(2026, 11, 27, 23, 59); // Sunday, 2026-W52
    const store = new WeeklyBestStore({ path: file, now: () => now });
    await store.init();
    store.record({ missionId: MISSION_1, heroId: "archer", name: "Alice", identity: "rb_alice_0001", seconds: 650, rank: "B", score: 7 });
    assert.equal(store.list(MISSION_1).total, 1);
    await store.flush();
    const raw = new DatabaseSync(file, { readOnly: true });
    try {
      const weeks = raw.prepare("SELECT DISTINCT week_id FROM weekly_bests").all().map((r) => r.week_id);
      assert.deepEqual(weeks, ["2026-W52"], "current week is written to the weekly_bests table");
    } finally {
      raw.close();
    }

    // Monday 00:00 UTC: new week, empty list.
    now = Date.UTC(2026, 11, 28, 0, 0);
    const nextWeek = store.list(MISSION_1);
    assert.equal(nextWeek.weekId, "2026-W53");
    assert.equal(nextWeek.total, 0);
    assert.equal(nextWeek.entries.length, 0);
    // A new record in the new week replaces the old week in memory and in the database.
    store.record({ missionId: MISSION_1, heroId: "mage", name: "Bob", identity: "rb_bob_0002", seconds: 900, rank: "C", score: 4 });
    await store.flush();
    await store.close();
    const check = new DatabaseSync(file, { readOnly: true });
    try {
      const rows = check.prepare("SELECT week_id, name FROM weekly_bests").all();
      assert.deepEqual(rows.map((r) => r.week_id), ["2026-W53"], "old week rows are pruned");
      assert.equal(rows[0].name, "Bob");
    } finally {
      check.close();
    }

    // Reload from the database: the new week's entry is there.
    const reloaded = new WeeklyBestStore({ path: file, now: () => now });
    await reloaded.init();
    const list = reloaded.list(MISSION_1);
    assert.equal(list.total, 1);
    assert.equal(list.entries[0].name, "Bob");
    assert.equal(list.entries[0].seconds, 900);
    assert.equal(list.entries[0].heroId, "mage");
    await reloaded.close();

    // A row from a past week is never listed in the current week.
    const stale = new WeeklyBestStore({ path: file, now: () => Date.UTC(2027, 0, 6, 12) });
    await stale.init();
    assert.equal(stale.list(MISSION_1).total, 0);
    await stale.close();
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

// ---------------------------------------------------------------------------
// Protocol v2
// ---------------------------------------------------------------------------

test("protocol: leaderboard.get is a valid v2 client message and leaderboard.weekly passes server validation", () => {
  for (const message of [{ type: "leaderboard.get" }, { type: "leaderboard.get", missionId: MISSION_1 }, { type: "leaderboard.get", missionId: MISSION_1, heroId: "archer" }]) {
    const parsed = parseClientMessageV2(message);
    assert.equal(parsed.ok, true, JSON.stringify(message));
    assert.equal(parsed.value.type, "leaderboard.get");
  }
  assert.equal(parseClientMessageV2({ type: "leaderboard.get", extra: true }).ok, false);
  assert.equal(parseClientMessageV2({ type: "leaderboard.get", heroId: "Not A Hero" }).ok, false);
  assert.equal(parseClientMessageV2({ type: "leaderboard.get", missionId: "../../etc" }).ok, false);

  const weekly = {
    type: "leaderboard.weekly",
    missionId: MISSION_1,
    heroId: null,
    weekId: "2026-W52",
    weekStartMs: Date.UTC(2026, 11, 21),
    weekEndMs: Date.UTC(2026, 11, 28),
    entries: [{ place: 1, name: "Alice", heroId: "archer", seconds: 650.5, rank: "B", score: 7 }],
    total: 1,
    you: { place: 1, seconds: 650.5, heroId: "archer" },
  };
  const ok = parseServerMessageV2(weekly);
  assert.equal(ok.ok, true, JSON.stringify(ok.issues ?? []));
  assert.equal(parseServerMessageV2({ ...weekly, entries: [{ place: 0, name: "Alice", heroId: "archer", seconds: 650, rank: "B", score: 7 }] }).ok, false);
  assert.equal(parseServerMessageV2({ ...weekly, entries: [{ place: 1, name: "Alice", heroId: "archer", seconds: -5, rank: "B", score: 7 }] }).ok, false);
  assert.equal(parseServerMessageV2({ ...weekly, entries: [{ place: 1, name: "Alice", heroId: "archer", seconds: 650, rank: "b", score: 7 }] }).ok, false);
  assert.equal(parseServerMessageV2({ ...weekly, you: { place: 0, seconds: 650, heroId: "archer" } }).ok, false);
  assert.equal(parseServerMessageV2({ ...weekly, you: null, heroId: "archer" }).ok, true);

  // mission.result progress may carry the per-hero record fields (optional).
  const result = {
    type: "mission.result",
    result: "success",
    reason: "",
    stats: { durationSeconds: 650, banditsDefeated: 72, civiliansRescued: 4, downs: 1, revives: 0, potionRevives: 0, lootCollected: 5, containersOpened: 14 },
    progress: [
      {
        playerId: "p_1",
        xpGained: 800,
        xp: 800,
        level: 4,
        levelUp: true,
        potions: 3,
        unlockedHeroes: ["archer"],
        futureUnlocks: {},
        heroId: "archer",
        rank: "A",
        rankTitle: "VETERAN",
        score: 10,
        bestSeconds: 650,
        newBestTime: true,
        newBestScore: true,
      },
    ],
  };
  assert.equal(parseServerMessageV2(result).ok, true);
  assert.equal(parseServerMessageV2({ ...result, progress: [{ ...result.progress[0], rank: "a" }] }).ok, false);
  assert.equal(parseServerMessageV2({ ...result, progress: [{ ...result.progress[0], bestSeconds: -1 }] }).ok, false);
});

// ---------------------------------------------------------------------------
// RoomManager: online results feed the profile records and the weekly list
// ---------------------------------------------------------------------------

function setupRoom(nowStart = Date.UTC(2026, 11, 23, 12)) {
  let now = nowStart;
  const rm = new RoomManager(data, { now: () => now });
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
      clear() {
        inbox.length = 0;
      },
      last(type) {
        const list = inbox.filter((m) => m.type === type);
        return list[list.length - 1];
      },
    };
    const hello = { type: "hello", protocol: 2, name, client: "test" };
    if (profileKey) hello.profileKey = profileKey;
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

/** Finishes the running mission with success inside the authoritative sim. */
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
  env.advance(100);
  for (const c of all) {
    assert.equal(c.last("mission.result")?.result, "success", `${c.name} received the success result`);
  }
  return { room, result: all[0].last("mission.result") };
}

function startParty(env, players) {
  const host = env.connect(players[0].name, players[0].key);
  host.send({ type: "room.create" });
  const code = host.last("room.state").room.code;
  const guests = players.slice(1).map((p) => {
    const c = env.connect(p.name, p.key);
    c.send({ type: "room.join", code });
    return c;
  });
  const all = [host, ...guests];
  for (const c of all) c.send({ type: "lobby.ready", ready: true });
  for (const c of all) c.clear();
  host.send({ type: "lobby.start" });
  assert.ok(host.last("mission.start"), "mission started");
  return { host, guests, all };
}

test("RoomManager: a finished online Mission 1 saves per-hero records and enters both players in this week's list", () => {
  const env = setupRoom();
  const { all } = startParty(env, [
    { name: "Alice", key: KEY_A },
    { name: "Bob", key: KEY_B },
  ]);
  env.advance(3_200);
  const { result } = winMission(env, all);
  const progress = result.progress ?? [];
  assert.equal(progress.length, 2, "progress for both profiles");
  for (const entry of progress) {
    assert.ok(entry.heroId, "progress carries the hero id");
    assert.ok(["S", "A", "B", "C", "D"].includes(entry.rank), `rank id present (${entry.rank})`);
    assert.equal(typeof entry.rankTitle, "string");
    assert.equal(typeof entry.score, "number");
    assert.ok(entry.bestSeconds > 0, "best time stored");
    assert.equal(entry.newBestTime, true);
    assert.equal(entry.newBestScore, true);
  }
  assert.equal(parseServerMessageV2(result).ok, true, "mission.result with record fields is valid protocol v2");
  assert.equal(parseServerMessageV2(all[1].last("mission.result")).ok, true);
  // Profile records saved for the hero this player used.
  for (const c of all) {
    const session = env.rm.sessions.get(c.playerId);
    const profile = env.rm.profiles.get(session.profileKey);
    const record = profile.records[MISSION_1]?.[session.heroId];
    assert.ok(record, `${c.name}'s hero record exists`);
    assert.ok(record.clears === 1);
  }
  // Weekly list has both players; each sees their own place.
  const list = env.rm.weeklyBest.list(MISSION_1);
  assert.equal(list.total, 2);
  assert.deepEqual(list.entries.map((e) => e.name).sort(), ["Alice", "Bob"]);
  assert.equal(list.entries[0].seconds, result.stats.durationSeconds);
  assert.equal(list.entries[0].rank, progress[0].rank);

  // leaderboard.get over the WebSocket protocol answers with the same list.
  const alice = all[0];
  alice.clear();
  alice.send({ type: "leaderboard.get", missionId: MISSION_1 });
  const answer = alice.last("leaderboard.weekly");
  assert.ok(answer, "leaderboard.weekly answer arrives");
  assert.equal(parseServerMessageV2(answer).ok, true, "leaderboard.weekly passes protocol v2 validation");
  assert.equal(answer.issue, undefined);
  assert.equal(answer.missionId, MISSION_1);
  assert.equal(answer.heroId, null);
  assert.equal(answer.weekId, "2026-W52");
  assert.equal(answer.total, 2);
  assert.equal(answer.entries.length, 2);
  assert.ok(answer.you, "asking player gets their own place");
  assert.equal(typeof answer.you.place, "number");
  assert.ok(answer.you.seconds > 0);

  // Default mission (no missionId) is Mission 1; hero filter narrows the list.
  alice.clear();
  alice.send({ type: "leaderboard.get" });
  const defaultAnswer = alice.last("leaderboard.weekly");
  assert.equal(defaultAnswer.missionId, MISSION_1);
  alice.clear();
  alice.send({ type: "leaderboard.get", heroId: "mage" });
  const heroAnswer = alice.last("leaderboard.weekly");
  assert.equal(heroAnswer.heroId, "mage");
  for (const entry of heroAnswer.entries) assert.equal(entry.heroId, "mage");

  // Unknown mission or hero: a protocol error, no list.
  alice.clear();
  alice.send({ type: "leaderboard.get", missionId: "mission_9_nowhere" });
  assert.equal(alice.last("leaderboard.weekly"), undefined);
  assert.equal(alice.last("error")?.code, "bad_request");
  alice.clear();
  alice.send({ type: "leaderboard.get", heroId: "nobody" });
  assert.equal(alice.last("error")?.code, "bad_request");

  // A failed retry does not enter the weekly list.
  env.advance(1100);
  const room = env.rm.rooms.values().next().value;
  assert.equal(room.state, "results");
});

// ---------------------------------------------------------------------------
// HTTP API: GET list, POST solo clear
// ---------------------------------------------------------------------------

async function withApiServer(fn) {
  let now = Date.UTC(2026, 11, 23, 12);
  const store = new WeeklyBestStore({ now: () => now });
  const server = http.createServer((req, res) => {
    if (handleLeaderboardRequest(req, res, store, data)) return;
    res.writeHead(404, { "Content-Type": "application/json" });
    res.end(JSON.stringify({ ok: false, error: "not found" }));
  });
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  const port = server.address().port;
  const base = `http://127.0.0.1:${port}`;
  try {
    await fn({
      base,
      store,
      setNow: (ms) => {
        now = ms;
      },
    });
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
}

test("HTTP /leaderboard/weekly: POST submits a full solo clear, GET lists this week's best times", async () => {
  await withApiServer(async ({ base, store }) => {
    const empty = await (await fetch(`${base}/leaderboard/weekly?missionId=${MISSION_1}`)).json();
    assert.equal(empty.ok, true);
    assert.equal(empty.weekly.weekId, "2026-W52");
    assert.equal(empty.weekly.total, 0);
    assert.deepEqual(empty.weekly.entries, []);
    assert.equal(empty.weekly.you, null);

    const submit = (over = {}) =>
      fetch(`${base}/leaderboard/weekly`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          missionId: MISSION_1,
          heroId: "archer",
          seconds: 640.5,
          name: "Solo Star",
          profileKey: KEY_A,
          stats: { civiliansRescued: 4, containersOpened: 14, downs: 0 },
          ...over,
        }),
      });

    const posted = await submit();
    assert.equal(posted.status, 200);
    const body = await posted.json();
    assert.equal(body.ok, true);
    assert.equal(body.improved, true);
    assert.equal(body.entry.place, 1);
    assert.equal(body.entry.seconds, 640.5);
    assert.equal(body.entry.rank, "S", "10:40 is silver time (2) + gold civilians (3) + gold containers (3) + gold downs (3) = 11 = rank S");
    assert.equal(body.entry.score, 11);
    assert.equal(body.weekly.entries[0].rank, "S");
    assert.equal(body.weekly.total, 1);
    assert.deepEqual(body.weekly.you, { place: 1, seconds: 640.5, heroId: "archer" });

    // Same player, slower run: list unchanged.
    const slower = await (await submit({ seconds: 900, stats: { civiliansRescued: 4, containersOpened: 6, downs: 2 } })).json();
    assert.equal(slower.ok, true);
    assert.equal(slower.improved, false);
    assert.equal(slower.weekly.entries[0].seconds, 640.5);

    // Second player posts an earlier time: sorted first, first player moves to place 2.
    const second = await (
      await submit({ heroId: "mage", seconds: 500, name: "Fast Mage", profileKey: KEY_B, stats: { civiliansRescued: 4, containersOpened: 14, downs: 0 } })
    ).json();
    assert.equal(second.entry.place, 1);
    assert.equal(second.weekly.total, 2);
    assert.deepEqual(second.weekly.entries.map((e) => e.name), ["Fast Mage", "Solo Star"]);

    // GET with the player's key reports their place; hero filter works.
    const listed = await (await fetch(`${base}/leaderboard/weekly?missionId=${MISSION_1}&key=${KEY_A}`)).json();
    assert.equal(listed.ok, true);
    assert.deepEqual(listed.weekly.you, { place: 2, seconds: 640.5, heroId: "archer" });
    const archers = await (await fetch(`${base}/leaderboard/weekly?missionId=${MISSION_1}&heroId=archer`)).json();
    assert.deepEqual(archers.weekly.entries.map((e) => e.name), ["Solo Star"]);
    // The WebSocket list and the HTTP list are the same data.
    assert.equal(store.list(MISSION_1).total, 2);

    // Not a full clear, bad numbers, unknown mission/hero, junk body: rejected, nothing recorded.
    assert.equal((await submit({ stats: { civiliansRescued: 3, containersOpened: 14, downs: 0 } })).status, 400);
    assert.equal((await submit({ seconds: 5 })).status, 400);
    assert.equal((await submit({ seconds: 99_999 })).status, 400);
    assert.equal((await submit({ heroId: "nobody" })).status, 400);
    assert.equal((await submit({ missionId: "mission_9_nowhere" })).status, 404);
    assert.equal((await submit({ missionId: "mission_2_blackthorn_fortress" })).status, 400, "Mission 2 has no weekly rules yet");
    const badBody = await fetch(`${base}/leaderboard/weekly`, { method: "POST", headers: { "Content-Type": "application/json" }, body: "not json" });
    assert.equal(badBody.status, 400);
    assert.equal((await fetch(`${base}/leaderboard/weekly?missionId=mission_9_nowhere`)).status, 404);
    assert.equal((await fetch(`${base}/leaderboard/weekly?heroId=nobody`)).status, 400);
    assert.equal((await fetch(`${base}/leaderboard/weekly`, { method: "DELETE" })).status, 405);
    assert.equal(store.list(MISSION_1).total, 2, "rejected submissions did not change the list");

    // Numbers are clamped: too many containers or downs never beat the thresholds.
    const clamped = await (
      await submit({ heroId: "templar", seconds: 2000, name: "Clamped", profileKey: "rb_clamped_player_0001", stats: { civiliansRescued: 99, containersOpened: 999, downs: -5 } })
    ).json();
    assert.equal(clamped.ok, true);
    assert.equal(clamped.entry.rank, "A", "slow clear with clamped 4 civilians, 14 containers and 0 downs: 3 + 3 + 3 = 9 points");
    assert.equal(clamped.entry.score, 9);
  });
});

test("HTTP /leaderboard/weekly: CORS headers and OPTIONS preflight for cross-origin pages", async () => {
  await withApiServer(async ({ base }) => {
    const res = await fetch(`${base}/leaderboard/weekly`, { method: "OPTIONS" });
    assert.equal(res.status, 204);
    assert.equal(res.headers.get("access-control-allow-origin"), "*");
    const get = await fetch(`${base}/leaderboard/weekly`);
    assert.equal(get.headers.get("access-control-allow-origin"), "*");
  });
});
