import assert from "node:assert/strict";
import http from "node:http";
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { loadGameData } from "../server/dist/server/src/data/loader.js";
import { openDatabase } from "../server/dist/server/src/db/db.js";
import { TABLES } from "../server/dist/server/src/db/schema.js";
import {
  BackupService,
  createJsonBackup,
  createSqliteSnapshot,
  exportDatabase,
  importDatabase,
  listBackups,
  readJsonBackup,
  restoreJsonBackup,
  validateDump,
} from "../server/dist/server/src/db/backup.js";
import { importLegacyJson } from "../server/dist/server/src/db/importLegacy.js";
import { createAccountHandler } from "../server/dist/server/src/http/accountApi.js";
import { AccountStore, SESSION_TTL_MS, hashPassword, verifyPassword } from "../server/dist/server/src/persistence/AccountStore.js";
import { ProfileStore, mergeProfiles } from "../server/dist/server/src/persistence/ProfileStore.js";
import { WeeklyBestStore, isoWeekWindow } from "../server/dist/server/src/persistence/WeeklyBestStore.js";
import { FeedbackStore } from "../server/dist/server/src/persistence/FeedbackStore.js";

// Accounts, cloud saves and the database (2026-12-23):
//   - AccountStore: username/password rules, scrypt hashes, sessions, logout, expiry
//   - HTTP API: register, login, me, logout, profile sync, CORS, errors, rate limit
//   - Cloud saves: create, merge (xp max, newer potions, better records), guest claim, key safety
//   - Legacy JSON import: profiles/weekly/feedback into empty tables, files renamed
//   - Backups: JSON dump (validate, restore), SQLite snapshot, BackupService timer status
//   - PostgreSQL: the same account/cloud/backup paths when TEST_DATABASE_URL is set

const repoRoot = fileURLToPath(new URL("..", import.meta.url));
const data = loadGameData(path.join(repoRoot, "shared", "data"));

const MISSION_1 = "mission_1_bandit_territory";
const KEY_A = "rb_test_player_aaaa1111";
const KEY_B = "rb_test_player_bbbb2222";

function tempDir(prefix) {
  return mkdtempSync(path.join(os.tmpdir(), prefix));
}

async function startApi(handler) {
  const server = http.createServer((req, res) => {
    if (handler(req, res)) return;
    res.writeHead(404, { "Content-Type": "application/json" });
    res.end(JSON.stringify({ ok: false, error: "not_found" }));
  });
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  const { port } = server.address();
  return {
    base: `http://127.0.0.1:${port}`,
    close: () => new Promise((resolve) => server.close(resolve)),
  };
}

async function call(base, pathname, { method = "GET", token, body } = {}) {
  const headers = {};
  if (token) headers.Authorization = `Bearer ${token}`;
  const payload = body === undefined ? undefined : typeof body === "string" ? body : JSON.stringify(body);
  if (body !== undefined) headers["Content-Type"] = "application/json";
  const res = await fetch(`${base}${pathname}`, { method, headers, body: payload });
  const text = await res.text();
  let json = null;
  try {
    json = text ? JSON.parse(text) : null;
  } catch {
    json = null;
  }
  return { status: res.status, headers: res.headers, json };
}

/** A minimal local profile as the browser sends it. */
function localProfile(extra = {}) {
  return {
    version: 1,
    potions: 3,
    xp: 0,
    unlockedHeroes: ["archer"],
    completedMissions: {},
    records: {},
    stats: { missionsCompleted: 0, missionsFailed: 0, banditsDefeated: 0, bossesDefeated: 0, civiliansRescued: 0, containersOpened: 0, pickupsCollected: 0, deaths: 0, playSeconds: 0 },
    futureUnlocks: {},
    updatedAt: 1_000,
    ...extra,
  };
}

// ---------------------------------------------------------------------------
// AccountStore
// ---------------------------------------------------------------------------

test("accounts: usernames and passwords are checked, names are unique without case, secrets are stored hashed", async () => {
  const dir = tempDir("yyg-acct-");
  try {
    const db = await openDatabase({ path: path.join(dir, "game.db") });
    const accounts = new AccountStore(db);
    const now = 1_800_000_000_000;

    assert.deepEqual(await accounts.register("ab", "longenough1", now), { ok: false, error: "bad_username" }, "too short");
    assert.deepEqual(await accounts.register("a".repeat(21), "longenough1", now), { ok: false, error: "bad_username" }, "too long");
    assert.deepEqual(await accounts.register("bad name!", "longenough1", now), { ok: false, error: "bad_username" }, "bad characters");
    assert.deepEqual(await accounts.register(12345, "longenough1", now), { ok: false, error: "bad_username" });
    assert.deepEqual(await accounts.register("nina_01", "short", now), { ok: false, error: "bad_password" }, "too short password");
    assert.deepEqual(await accounts.register("nina_01", "x".repeat(65), now), { ok: false, error: "bad_password" }, "too long password");
    assert.deepEqual(await accounts.register("nina_01", 12345678, now), { ok: false, error: "bad_password" });
    assert.equal(await accounts.count(), 0, "nothing was stored");

    const created = await accounts.register("  Nina_01  ", "longenough1", now);
    assert.equal(created.ok, true);
    assert.equal(created.session.account.username, "Nina_01", "surrounding spaces are trimmed");
    assert.ok(created.session.token.length >= 32, "session token is long");
    assert.equal(created.session.expiresAt, now + SESSION_TTL_MS);

    assert.deepEqual(await accounts.register("nina_01", "longenough2", now), { ok: false, error: "username_taken" }, "same name in other case");
    assert.equal(await accounts.count(), 1);

    const row = await db.get("SELECT id, username, password_hash, created_at FROM accounts");
    assert.equal(row.username, "Nina_01");
    assert.match(row.password_hash, /^scrypt\$16384\$8\$1\$[0-9a-f]{32}\$[0-9a-f]{64}$/);
    assert.equal(row.password_hash.includes("longenough1"), false, "the password is not stored as text");
    assert.equal(verifyPassword("longenough1", row.password_hash), true);
    assert.equal(verifyPassword("longenough2", row.password_hash), false);
    assert.notEqual(hashPassword("longenough1"), hashPassword("longenough1"), "each hash uses a new salt");

    const sessionRow = await db.get("SELECT token_hash, account_id, expires_at FROM sessions");
    assert.notEqual(sessionRow.token_hash, created.session.token, "the session token is not stored as text");
    assert.equal(sessionRow.token_hash.length, 64, "SHA-256 hex of the token");
    assert.equal(sessionRow.account_id, row.id);
    assert.equal(sessionRow.expires_at, now + SESSION_TTL_MS);

    const byId = await accounts.byId(row.id);
    assert.equal(byId.username, "Nina_01");
    assert.equal(await accounts.byId("no_such_account"), null);
    await db.close();
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("accounts: login checks the password; logout and expiry end the session", async () => {
  const dir = tempDir("yyg-acct-");
  try {
    const db = await openDatabase({ path: path.join(dir, "game.db") });
    const accounts = new AccountStore(db);
    const t0 = 1_800_000_000_000;
    const created = await accounts.register("Ravi_99", "correct horse", t0);

    assert.deepEqual(await accounts.login("Ravi_99", "wrong password", t0 + 1), { ok: false, error: "wrong_login" });
    assert.deepEqual(await accounts.login("nobody", "correct horse", t0 + 1), { ok: false, error: "wrong_login" });
    const anyCase = await accounts.login("ravi_99", "correct horse", t0 + 2);
    assert.equal(anyCase.ok, true, "login accepts the name in any letter case");
    assert.equal(anyCase.session.account.username, "Ravi_99", "the stored spelling is kept");
    await accounts.logout(anyCase.session.token);

    const login = await accounts.login("Ravi_99", "correct horse", t0 + 10);
    assert.equal(login.ok, true);
    assert.equal(login.session.account.id, created.session.account.id);
    assert.notEqual(login.session.token, created.session.token, "each login gets a new token");

    const found = await accounts.sessionFor(login.session.token, t0 + 20);
    assert.equal(found.account.username, "Ravi_99");
    assert.equal(await accounts.sessionFor("not-a-real-token", t0 + 20), null);
    assert.equal(await accounts.sessionFor("", t0 + 20), null);

    // Logout ends only that session.
    assert.equal(await accounts.logout(login.session.token), true);
    assert.equal(await accounts.sessionFor(login.session.token, t0 + 30), null);
    assert.ok(await accounts.sessionFor(created.session.token, t0 + 30), "the other session stays");

    // A token stops working after 30 days and expired rows are cleaned up.
    const lastMoment = created.session.expiresAt - 1;
    assert.ok(await accounts.sessionFor(created.session.token, lastMoment));
    assert.equal(await accounts.sessionFor(created.session.token, created.session.expiresAt), null);
    const extra = await accounts.login("Ravi_99", "correct horse", t0 + 50);
    assert.equal(await accounts.removeExpiredSessions(t0 + 50 + SESSION_TTL_MS), 1);
    assert.equal(await accounts.sessionFor(extra.session.token, t0 + 50 + SESSION_TTL_MS), null);
    const left = await db.get("SELECT COUNT(*) AS n FROM sessions");
    assert.equal(Number(left.n), 0);
    await db.close();
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

// ---------------------------------------------------------------------------
// Cloud saves
// ---------------------------------------------------------------------------

test("cloud saves: merge keeps the best of two profiles (xp max, newer potions, better records, stats, unlocks)", () => {
  const older = localProfile({
    potions: 1,
    xp: 300,
    updatedAt: 1_000,
    completedMissions: { [MISSION_1]: { count: 2, bestSeconds: 700 } },
    records: { [MISSION_1]: { healer: { clears: 2, bestSeconds: 800, score: 12, rank: "B", medals: { time: "silver", civilians: "gold", containers: "none", downs: "silver" } } } },
    stats: { missionsCompleted: 2, banditsDefeated: 40, playSeconds: 900 },
    futureUnlocks: { relic_shard: 1 },
  });
  const newer = localProfile({
    potions: 3,
    xp: 120,
    updatedAt: 2_000,
    completedMissions: { [MISSION_1]: { count: 1, bestSeconds: 650 } },
    records: { [MISSION_1]: { healer: { clears: 1, bestSeconds: 650, score: 9, rank: "A", medals: { time: "gold", civilians: "none", containers: "none", downs: "none" } } } },
    stats: { missionsCompleted: 1, banditsDefeated: 60, playSeconds: 500 },
    futureUnlocks: { relic_shard: 2 },
  });
  const merged = mergeProfiles(data, older, newer, 9_999);
  assert.equal(merged.xp, 300, "xp keeps the higher value");
  assert.equal(merged.potions, 3, "potions come from the newer profile");
  assert.equal(merged.updatedAt, 9_999);
  assert.deepEqual(merged.completedMissions[MISSION_1], { count: 2, bestSeconds: 650 }, "higher count, lower best time");
  assert.equal(merged.records[MISSION_1].healer.score, 12, "the record with the better score is kept whole");
  assert.equal(merged.records[MISSION_1].healer.bestSeconds, 800);
  assert.equal(merged.records[MISSION_1].healer.clears, 2);
  const tieScore = mergeProfiles(
    data,
    localProfile({ updatedAt: 1, records: { [MISSION_1]: { healer: { clears: 1, bestSeconds: 800, score: 12, rank: "S", medals: { time: "silver", civilians: "none", containers: "none", downs: "none" } } } } }),
    localProfile({ updatedAt: 2, records: { [MISSION_1]: { healer: { clears: 1, bestSeconds: 650, score: 12, rank: "S", medals: { time: "gold", civilians: "none", containers: "none", downs: "none" } } } } }),
    9_999,
  );
  assert.equal(tieScore.records[MISSION_1].healer.bestSeconds, 650, "with equal score the faster time wins");
  assert.deepEqual(tieScore.records[MISSION_1].healer.medals.time, "gold");
  assert.equal(merged.stats.banditsDefeated, 60);
  assert.equal(merged.stats.missionsCompleted, 2);
  assert.equal(merged.stats.playSeconds, 900);
  assert.deepEqual(merged.futureUnlocks, { relic_shard: 2 });

  const swapped = mergeProfiles(data, newer, older, 9_999);
  assert.equal(swapped.potions, 3, "older potions never replace newer ones");
  assert.equal(swapped.xp, 300);

  const junk = mergeProfiles(data, { xp: -50, potions: 999, records: { [MISSION_1]: { dragon: { clears: 5 } } } }, null, 1);
  assert.equal(junk.xp, 0, "bad values are normalized");
  assert.equal(junk.records[MISSION_1], undefined, "unknown heroes are dropped");

  // With no stored profile on one side, the other side is the whole save:
  // a fresh default profile must not overwrite the potions with 3.
  const fresh = mergeProfiles(data, null, localProfile({ potions: 1, xp: 80, updatedAt: 1_000 }), 9_999);
  assert.equal(fresh.potions, 1, "a new cloud save keeps the device's potions");
  assert.equal(fresh.xp, 80);
  assert.equal(mergeProfiles(data, localProfile({ potions: 0, xp: 50 }), undefined, 9_999).potions, 0, "empty second side keeps the first");
});

test("accounts API: register, login, me and logout work over HTTP with CORS headers", async () => {
  const dir = tempDir("yyg-acct-");
  let api;
  try {
    const db = await openDatabase({ path: path.join(dir, "game.db") });
    const profiles = new ProfileStore(data, { db });
    await profiles.init();
    const accounts = new AccountStore(db);
    api = await startApi(createAccountHandler(accounts, profiles));

    const preflight = await call(api.base, "/auth/login", { method: "OPTIONS" });
    assert.equal(preflight.status, 204);
    assert.equal(preflight.headers.get("access-control-allow-origin"), "*");
    assert.match(preflight.headers.get("access-control-allow-headers"), /authorization/);
    assert.match(preflight.headers.get("access-control-allow-methods"), /POST/);

    const register = await call(api.base, "/auth/register", { method: "POST", body: { username: "Mila_7", password: "sword-and-shield" } });
    assert.equal(register.status, 200);
    assert.equal(register.headers.get("access-control-allow-origin"), "*");
    assert.equal(register.headers.get("cache-control"), "no-store");
    assert.equal(register.json.ok, true);
    assert.equal(register.json.account.username, "Mila_7");
    assert.equal(typeof register.json.token, "string");

    const taken = await call(api.base, "/auth/register", { method: "POST", body: { username: "mila_7", password: "another-pass" } });
    assert.equal(taken.status, 409);
    assert.equal(taken.json.error, "username_taken");
    const badName = await call(api.base, "/auth/register", { method: "POST", body: { username: "x", password: "sword-and-shield" } });
    assert.equal(badName.status, 400);
    assert.equal(badName.json.error, "bad_username");
    const badPass = await call(api.base, "/auth/register", { method: "POST", body: { username: "okname", password: "1234567" } });
    assert.equal(badPass.status, 400);
    assert.equal(badPass.json.error, "bad_password");

    const wrong = await call(api.base, "/auth/login", { method: "POST", body: { username: "Mila_7", password: "not her password" } });
    assert.equal(wrong.status, 401);
    assert.equal(wrong.json.error, "wrong_login");
    const ok = await call(api.base, "/auth/login", { method: "POST", body: { username: "mila_7", password: "sword-and-shield" } });
    assert.equal(ok.status, 200, "login works with the name in another letter case");
    assert.equal(ok.json.account.id, register.json.account.id);
    assert.equal(ok.json.account.username, "Mila_7", "the stored spelling comes back");

    const me = await call(api.base, "/auth/me", { token: ok.json.token });
    assert.equal(me.status, 200);
    assert.equal(me.json.account.username, "Mila_7");
    assert.deepEqual(me.json.cloud, { hasSave: false, updatedAt: null });

    const anonymous = await call(api.base, "/auth/me");
    assert.equal(anonymous.status, 401);
    assert.equal(anonymous.json.error, "no_session");
    const forged = await call(api.base, "/auth/me", { token: "forged-token" });
    assert.equal(forged.status, 401);

    const logout = await call(api.base, "/auth/logout", { method: "POST", token: ok.json.token });
    assert.equal(logout.status, 200);
    assert.equal(logout.json.ok, true);
    const afterLogout = await call(api.base, "/auth/me", { token: ok.json.token });
    assert.equal(afterLogout.status, 401);
    assert.equal(afterLogout.json.error, "no_session");
    assert.equal((await call(api.base, "/auth/me", { token: register.json.token })).status, 200, "the first session still works");

    await db.close();
  } finally {
    if (api) await api.close();
    rmSync(dir, { recursive: true, force: true });
  }
});

test("accounts API: bad bodies, wrong methods and too large bodies get clear errors", async () => {
  const dir = tempDir("yyg-acct-");
  let api;
  try {
    const db = await openDatabase({ path: path.join(dir, "game.db") });
    const profiles = new ProfileStore(data, { db });
    await profiles.init();
    const accounts = new AccountStore(db);
    api = await startApi(createAccountHandler(accounts, profiles));
    const register = await call(api.base, "/auth/register", { method: "POST", body: { username: "Body_Test", password: "long-enough-pw" } });
    const token = register.json.token;

    const notJson = await call(api.base, "/auth/login", { method: "POST", body: "{not json" });
    assert.equal(notJson.status, 400);
    assert.equal(notJson.json.error, "bad_body");
    const arrayBody = await call(api.base, "/auth/login", { method: "POST", body: [] });
    assert.equal(arrayBody.status, 400);
    assert.equal(arrayBody.json.error, "bad_body");
    const huge = await call(api.base, "/auth/login", { method: "POST", body: JSON.stringify({ username: "a", password: "b".repeat(5000) }) });
    assert.equal(huge.status, 413);
    assert.equal(huge.json.error, "too_large");

    const wrongMethod = await call(api.base, "/auth/login");
    assert.equal(wrongMethod.status, 405);
    assert.equal(wrongMethod.json.error, "method_not_allowed");
    assert.match(wrongMethod.headers.get("allow"), /POST/);
    const wrongMe = await call(api.base, "/auth/me", { method: "POST" });
    assert.equal(wrongMe.status, 405);
    assert.equal((await call(api.base, "/other/path", { method: "POST", body: {} })).status, 404, "other routes are not handled here");

    const noToken = await call(api.base, "/profile/sync", { method: "POST", body: { profile: localProfile() } });
    assert.equal(noToken.status, 401);
    assert.equal(noToken.json.error, "no_session");
    const badProfile = await call(api.base, "/profile/sync", { method: "POST", token, body: { profile: "not an object" } });
    assert.equal(badProfile.status, 400);
    assert.equal(badProfile.json.error, "bad_body");
    const noProfile = await call(api.base, "/profile/sync", { method: "POST", token, body: { hello: 1 } });
    assert.equal(noProfile.status, 400);
    const hugeSync = await call(api.base, "/profile/sync", { method: "POST", token, body: JSON.stringify({ profile: { xp: "9".repeat(70_000) } }) });
    assert.equal(hugeSync.status, 413);
    assert.equal(hugeSync.json.error, "too_large");

    await db.close();
  } finally {
    if (api) await api.close();
    rmSync(dir, { recursive: true, force: true });
  }
});

test("accounts API: too many sign-in attempts from one address are slowed down", async () => {
  const dir = tempDir("yyg-acct-");
  let api;
  try {
    const db = await openDatabase({ path: path.join(dir, "game.db") });
    const profiles = new ProfileStore(data, { db });
    await profiles.init();
    const accounts = new AccountStore(db);
    let now = 1_800_000_000_000;
    api = await startApi(createAccountHandler(accounts, profiles, { now: () => now }));
    for (let i = 0; i < 20; i += 1) {
      const attempt = await call(api.base, "/auth/login", { method: "POST", body: { username: "ghost_user", password: "some-password" } });
      assert.equal(attempt.status, 401, `attempt ${i + 1}`);
    }
    const blocked = await call(api.base, "/auth/login", { method: "POST", body: { username: "ghost_user", password: "some-password" } });
    assert.equal(blocked.status, 429);
    assert.equal(blocked.json.error, "rate_limited");
    assert.ok(Number(blocked.headers.get("retry-after")) > 0, "Retry-After tells when to try again");
    assert.equal(blocked.headers.get("access-control-allow-origin"), "*", "the error still carries CORS headers");

    now += 10 * 60_000;
    const later = await call(api.base, "/auth/login", { method: "POST", body: { username: "ghost_user", password: "some-password" } });
    assert.equal(later.status, 401, "the window has passed and attempts are counted again");
    await db.close();
  } finally {
    if (api) await api.close();
    rmSync(dir, { recursive: true, force: true });
  }
});

test("cloud saves: first sync claims the device profile, a second device merges, other accounts cannot take the key", async () => {
  const dir = tempDir("yyg-cloud-");
  let api;
  try {
    const db = await openDatabase({ path: path.join(dir, "game.db") });
    let now = 5_000;
    const profiles = new ProfileStore(data, { db, now: () => now });
    await profiles.init();
    const accounts = new AccountStore(db);
    api = await startApi(createAccountHandler(accounts, profiles, { now: () => now }));

    const regA = await call(api.base, "/auth/register", { method: "POST", body: { username: "Ana_Cloud", password: "ana-password" } });
    const tokenA = regA.json.token;

    // Before sign-in the player played as a guest under the key the server already knows (online profile).
    profiles.recordMission(KEY_A, {
      missionId: MISSION_1,
      heroId: "healer",
      result: "success",
      seconds: 800,
      stats: { banditsDefeated: 10, civiliansRescued: 1, containersOpened: 2, pickupsCollected: 1 },
      potions: 2,
      futureUnlocks: { relic_shard: 1 },
    });
    await profiles.flush();
    const guestOnServer = profiles.get(KEY_A);
    assert.equal(guestOnServer.xp, 450, "guest run gave 450 XP (50 + 25 + 20 + 5 + 150 + 200)");

    // Device 1 signs in: its local profile knows 500 XP (more than the guest row) and 1 potion.
    const device1 = localProfile({ xp: 500, potions: 1, updatedAt: 6_000, stats: { missionsCompleted: 4, banditsDefeated: 60 } });
    const first = await call(api.base, "/profile/sync", { method: "POST", token: tokenA, body: { profile: { ...device1, profileKey: KEY_A } } });
    assert.equal(first.status, 200);
    assert.equal(first.json.ok, true);
    assert.equal(first.json.key, KEY_A, "the account takes over the guest row's key");
    assert.equal(first.json.created, true);
    assert.equal(first.json.merged, true, "the guest row on the server was merged in");
    assert.equal(first.json.profile.xp, 500, "the higher XP wins");
    assert.equal(first.json.profile.potions, 1, "the newer profile sets the potions");
    assert.equal(first.json.profile.stats.missionsCompleted, 4);
    assert.equal(first.json.profile.completedMissions[MISSION_1].count, 1, "guest progress is kept");
    assert.equal(first.json.profile.completedMissions[MISSION_1].bestSeconds, 800);
    assert.equal(first.json.profile.records[MISSION_1].healer.bestSeconds, 800);
    assert.deepEqual(first.json.profile.futureUnlocks, { relic_shard: 1 });
    assert.equal(first.json.profile.profileKey, KEY_A);

    const me = await call(api.base, "/auth/me", { token: tokenA });
    assert.equal(me.json.cloud.hasSave, true);
    const rowA = await db.get("SELECT profile_key, account_id, updated_at FROM profiles WHERE profile_key = ?", [KEY_A]);
    assert.equal(rowA.account_id, regA.json.account.id, "the guest row now belongs to the account");

    // Device 2 (another browser) signs in and syncs its own local progress.
    now = 7_000;
    const device2 = localProfile({
      xp: 650,
      potions: 3,
      updatedAt: 7_500,
      completedMissions: { [MISSION_1]: { count: 3, bestSeconds: 640 } },
      stats: { missionsCompleted: 3, banditsDefeated: 90, playSeconds: 1_200 },
      futureUnlocks: { relic_shard: 3 },
    });
    const second = await call(api.base, "/profile/sync", { method: "POST", token: tokenA, body: { profile: { ...device2, profileKey: KEY_B } } });
    assert.equal(second.status, 200);
    assert.equal(second.json.key, KEY_A, "the account keeps its own key");
    assert.equal(second.json.created, false);
    assert.equal(second.json.merged, true);
    assert.equal(second.json.profile.xp, 650);
    assert.equal(second.json.profile.potions, 3, "device 2 is newer");
    assert.equal(second.json.profile.completedMissions[MISSION_1].count, 3);
    assert.equal(second.json.profile.completedMissions[MISSION_1].bestSeconds, 640);
    assert.equal(second.json.profile.records[MISSION_1].healer.bestSeconds, 800, "device 1's hero record is kept");
    assert.equal(second.json.profile.stats.banditsDefeated, 90);
    assert.equal(second.json.profile.stats.missionsCompleted, 4, "higher count from device 1");
    assert.deepEqual(second.json.profile.futureUnlocks, { relic_shard: 3 });
    const guestRow = await db.get("SELECT profile_key FROM profiles WHERE profile_key = ?", [KEY_B]);
    assert.equal(guestRow, undefined, "device 2's profile key was not stored as a guest row");

    // A second account cannot take over KEY_A.
    const regB = await call(api.base, "/auth/register", { method: "POST", body: { username: "Ben_Cloud", password: "ben-password" } });
    const tokenB = regB.json.token;
    const steal = await call(api.base, "/profile/sync", { method: "POST", token: tokenB, body: { profile: { ...localProfile({ xp: 999, potions: 0 }), profileKey: KEY_A } } });
    assert.equal(steal.status, 200);
    assert.notEqual(steal.json.key, KEY_A, "the key of another account is never taken");
    assert.equal(steal.json.created, true);
    assert.equal(steal.json.merged, false, "the other account's data is not merged");
    assert.equal(steal.json.profile.xp, 999);
    const rowAfter = await db.get("SELECT account_id, data FROM profiles WHERE profile_key = ?", [KEY_A]);
    assert.equal(rowAfter.account_id, regA.json.account.id, "account A still owns its row");
    assert.equal(JSON.parse(rowAfter.data).xp, 650, "account A's data is unchanged");

    // Account B already has a save: a sync with KEY_A again is ignored too.
    const stealAgain = await call(api.base, "/profile/sync", { method: "POST", token: tokenB, body: { profile: { ...localProfile({ xp: 1000 }), profileKey: KEY_A } } });
    assert.equal(stealAgain.status, 200);
    assert.equal(stealAgain.json.key, steal.json.key, "account B keeps its own key");
    assert.equal(stealAgain.json.profile.xp, 1000, "only account B's own data grows");
    assert.equal(JSON.parse((await db.get("SELECT data FROM profiles WHERE profile_key = ?", [KEY_A])).data).xp, 650, "account A's save is untouched");

    // Account A syncs a profile without a key: it still lands on the account's row.
    const noKey = await call(api.base, "/profile/sync", { method: "POST", token: tokenA, body: { profile: localProfile({ xp: 100, updatedAt: 1 }) } });
    assert.equal(noKey.json.key, KEY_A);
    assert.equal(noKey.json.profile.xp, 650, "the better save is kept");

    await db.close();
  } finally {
    if (api) await api.close();
    rmSync(dir, { recursive: true, force: true });
  }
});

test("cloud saves: a new account on a device with an existing guest key gets its own key and its local data", async () => {
  const dir = tempDir("yyg-cloud-");
  try {
    const db = await openDatabase({ path: path.join(dir, "game.db") });
    const profiles = new ProfileStore(data, { db });
    await profiles.init();
    const other = await new AccountStore(db).register("Key_Owner", "owner-password", 1);
    assert.equal(other.ok, true);
    // KEY_A belongs to Key_Owner; a visitor on a device that still holds KEY_A signs up as New_Person.
    await profiles.syncCloudProfile(other.session.account.id, localProfile({ xp: 700 }), KEY_A);

    const visitor = localProfile({ xp: 150, potions: 2 });
    const result = await profiles.syncCloudProfile("account_new_person", visitor, KEY_A);
    assert.notEqual(result.key, KEY_A);
    assert.match(result.key, /^rb_[0-9a-f]{20}$/, "a fresh key is made");
    assert.equal(result.created, true);
    assert.equal(result.profile.xp, 150, "the visitor does not see the owner's save");
    assert.equal(result.profile.profileKey, result.key);
    const owner = await profiles.accountRow(other.session.account.id);
    assert.equal(owner.profile.xp, 700, "the owner's save is unchanged");
    await db.close();
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

// ---------------------------------------------------------------------------
// Legacy JSON import
// ---------------------------------------------------------------------------

test("legacy JSON: old profiles, weekly bests and feedback are imported once into empty tables and renamed .migrated", async () => {
  const dir = tempDir("yyg-legacy-");
  try {
    const nowMs = Date.UTC(2026, 11, 23, 12, 0);
    const weekId = isoWeekWindow(nowMs).weekId;
    const profilesFile = path.join(dir, "profiles.json");
    const weeklyFile = path.join(dir, "weekly_best.json");
    const feedbackFile = path.join(dir, "feedback.json");
    writeFileSync(
      profilesFile,
      JSON.stringify({
        version: 1,
        profiles: {
          [KEY_A]: localProfile({ xp: 420, potions: 2, updatedAt: 1_234 }),
          "bad key!": localProfile({ xp: 1 }),
        },
      }),
    );
    writeFileSync(
      weeklyFile,
      JSON.stringify({
        version: 1,
        weeks: {
          [weekId]: [
            { missionId: MISSION_1, heroId: "archer", identity: "rb_alice_0001", name: "Alice", seconds: 650.5, at: 1_000, rank: "B", score: 7 },
            { missionId: MISSION_1, heroId: "mage", identity: "guest", name: "<b>Bob</b>", seconds: -5, at: 1_000, rank: "bogus!", score: -1 },
            { missionId: "", heroId: "archer", name: "Dropped" },
          ],
          "2020-W01": [{ missionId: MISSION_1, heroId: "archer", identity: "old", name: "Old", seconds: 1, at: 1, rank: "S", score: 12 }],
        },
      }),
    );
    writeFileSync(
      feedbackFile,
      JSON.stringify({
        version: 1,
        entries: [
          { id: "r_legacy_1", kind: "feedback", at: 5_000, message: "  old bug report  ", category: "BUG", contact: "ana", context: { screen: "mission" } },
          { id: "r_legacy_2", kind: "weird", at: 6_000, message: "", context: {} },
          { id: "r_legacy_3", kind: "error", at: 7_000, message: "stale handler threw", category: "promise", stack: "at a.js:1", context: {} },
        ],
      }),
    );

    const db = await openDatabase({ path: path.join(dir, "game.db") });
    const summary = await importLegacyJson(db, data, { profilesPath: profilesFile, weeklyBestPath: weeklyFile, feedbackPath: feedbackFile }, nowMs);
    assert.equal(summary.profiles, 1);
    assert.equal(summary.weekly, 2, "only current week rows with a mission and hero are imported");
    assert.equal(summary.reports, 2);
    assert.deepEqual(summary.errors, []);
    assert.equal(summary.files.length, 3);
    for (const file of [profilesFile, weeklyFile, feedbackFile]) {
      assert.equal(existsSync(file), false, `${path.basename(file)} was renamed`);
      assert.equal(existsSync(`${file}.migrated`), true, `${path.basename(file)}.migrated is kept`);
    }

    // The stores see the imported data.
    const profiles = new ProfileStore(data, { db });
    await profiles.init();
    assert.equal(profiles.size, 1);
    assert.equal(profiles.get(KEY_A).xp, 420);
    assert.equal(profiles.get(KEY_A).potions, 2);
    const rawProfile = await db.get("SELECT account_id, updated_at FROM profiles WHERE profile_key = ?", [KEY_A]);
    assert.equal(rawProfile.account_id, null, "imported profiles are guest rows");
    assert.equal(Number(rawProfile.updated_at), 1_234);

    const weekly = new WeeklyBestStore({ db, now: () => nowMs });
    await weekly.init();
    const list = weekly.list(MISSION_1);
    assert.equal(list.total, 2);
    const alice = list.entries.find((e) => e.name === "Alice");
    assert.equal(alice.name, "Alice");
    assert.equal(alice.seconds, 650.5);
    assert.equal(alice.rank, "B");
    assert.equal(list.entries[0].identity, undefined, "rows hide the identity");
    assert.equal(list.entries[0].name, "<b>Bob</b>", "entries are ranked by time");
    const bob = list.entries[0];
    assert.equal(bob.seconds, 0);
    assert.equal(bob.rank, "D", "a bad rank falls back to D");
    assert.equal(bob.score, 0);

    const feedback = new FeedbackStore({ db });
    await feedback.init();
    assert.equal(feedback.count, 2);
    const firstReport = feedback.list().find((e) => e.id === "r_legacy_1");
    assert.equal(firstReport.message, "old bug report");
    assert.equal(firstReport.category, "bug");
    assert.deepEqual(firstReport.context, { screen: "mission" });
    const secondReport = feedback.list().find((e) => e.id === "r_legacy_3");
    assert.equal(secondReport.kind, "error");
    assert.equal(secondReport.message, "stale handler threw", "a report with no category gets kind as category");
    await weekly.close();
    await feedback.close();

    // A second run does nothing: the files are gone and the tables are not empty.
    const again = await importLegacyJson(db, data, { profilesPath: profilesFile, weeklyBestPath: weeklyFile, feedbackPath: feedbackFile }, nowMs);
    assert.deepEqual([again.profiles, again.weekly, again.reports, again.files.length], [0, 0, 0, 0]);
    await profiles.close();

    // A broken file with an empty table: reported, left in place, no rows.
    const brokenFile = path.join(dir, "broken-profiles.json");
    writeFileSync(brokenFile, "{oops");
    const db2 = await openDatabase({ path: path.join(dir, "second.db") });
    const broken = await importLegacyJson(db2, data, { profilesPath: brokenFile }, nowMs);
    assert.equal(broken.profiles, 0);
    assert.equal(broken.errors.length, 1);
    assert.equal(existsSync(brokenFile), true, "a broken file is not renamed");
    await db2.close();

    // An existing row means the table is not replaced.
    const db3 = await openDatabase({ path: path.join(dir, "third.db") });
    const store3 = new ProfileStore(data, { db: db3 });
    await store3.init();
    store3.applyMissionSnapshot(KEY_B, { potions: 0 });
    await store3.flush();
    const freshFile = path.join(dir, "more-profiles.json");
    writeFileSync(freshFile, JSON.stringify({ version: 1, profiles: { [KEY_A]: localProfile({ xp: 999 }) } }));
    const skipped = await importLegacyJson(db3, data, { profilesPath: freshFile }, nowMs);
    assert.equal(skipped.profiles, 0, "a non-empty table is not imported into");
    assert.equal(existsSync(freshFile), true);
    assert.equal(store3.get(KEY_A).xp, 0);
    await store3.close();
    await db.close();
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

// ---------------------------------------------------------------------------
// Backups
// ---------------------------------------------------------------------------

test("backups: a JSON dump validates, lists, and restores every table after data loss", async () => {
  const dir = tempDir("yyg-backup-");
  try {
    const dbFile = path.join(dir, "game.db");
    const backupDir = path.join(dir, "backups");
    const db = await openDatabase({ path: dbFile });
    const accounts = new AccountStore(db);
    const created = await accounts.register("Backup_User", "backup-password", 10_000);
    const profiles = new ProfileStore(data, { db });
    await profiles.init();
    profiles.recordMission(KEY_A, {
      missionId: MISSION_1,
      heroId: "archer",
      result: "success",
      seconds: 700,
      stats: { banditsDefeated: 5, civiliansRescued: 1, containersOpened: 1, pickupsCollected: 1 },
      potions: 1,
    });
    await profiles.flush();
    const weekly = new WeeklyBestStore({ db, now: () => Date.UTC(2026, 11, 23, 12) });
    await weekly.init();
    weekly.record({ missionId: MISSION_1, heroId: "archer", name: "Ana", identity: KEY_A, seconds: 700, rank: "A", score: 9 });
    await weekly.flush();
    const feedback = new FeedbackStore({ db });
    await feedback.init();
    feedback.add({ kind: "feedback", message: "the backup test message", category: "other", context: { screen: "menu" } });
    await feedback.flush();
    const before = await profiles.accountRow(created.session.account.id);
    assert.equal(before, null, "no cloud save yet");

    const info = await createJsonBackup(db, { dir: backupDir, now: () => Date.UTC(2026, 11, 23, 18, 0, 0), keep: 12 });
    assert.equal(info.kind, "json");
    assert.match(path.basename(info.file), /^backup-20261223-180000\.json$/);
    assert.ok(info.bytes > 100);
    assert.equal(listBackups(backupDir).length, 1);
    assert.equal(listBackups(backupDir)[0].name, "backup-20261223-180000.json");
    assert.equal(listBackups(path.join(dir, "missing")).length, 0, "a missing folder lists nothing");

    const dump = readJsonBackup(info.file);
    assert.equal(dump.format, "yyg-db-backup");
    assert.equal(dump.tables.accounts.length, 1);
    assert.equal(dump.tables.profiles.length, 1);
    assert.equal(dump.tables.weekly_bests.length, 1);
    assert.equal(dump.tables.reports.length, 1);
    assert.equal(dump.tables.sessions.length, 1);
    assert.equal(validateDump({ format: "yyg-db-backup", version: 99, tables: {} }), null, "unknown version rejected");
    assert.equal(validateDump({ format: "other", version: 1, tables: {} }), null);
    assert.equal(validateDump({ format: "yyg-db-backup", version: 1, tables: { accounts: "x" } }), null);
    assert.equal(validateDump({ format: "yyg-db-backup", version: 1, tables: { accounts: [[[]]] } }), null, "wrong cell type rejected");
    assert.equal(validateDump(null), null);
    const badFile = path.join(dir, "bad.json");
    writeFileSync(badFile, "{not a backup");
    assert.throws(() => readJsonBackup(badFile), /not readable JSON/);
    writeFileSync(badFile, JSON.stringify({ hello: "world" }));
    assert.throws(() => readJsonBackup(badFile), /not a valid game database backup/);

    // Lose everything (a bad deploy, a dropped table): clear every table...
    for (const spec of [...TABLES].reverse()) await db.run(`DELETE FROM ${spec.name}`);
    assert.equal(await accounts.count(), 0);
    assert.equal((await db.get("SELECT COUNT(*) AS n FROM profiles")).n, 0);
    assert.equal(await accounts.sessionFor(created.session.token, 10_500), null);

    // ...and restore the backup.
    const counts = await restoreJsonBackup(db, info.file);
    assert.equal(counts.accounts, 1);
    assert.equal(counts.profiles, 1);
    assert.equal(counts.weekly_bests, 1);
    assert.equal(counts.reports, 1);
    const reloadedProfiles = new ProfileStore(data, { db });
    await reloadedProfiles.init();
    assert.equal(reloadedProfiles.get(KEY_A).xp, 415, "5*5 + 25 + 10 + 5 + 150 + 200");
    assert.equal(reloadedProfiles.get(KEY_A).completedMissions[MISSION_1].count, 1);
    const session = await accounts.sessionFor(created.session.token, 10_500);
    assert.equal(session.account.username, "Backup_User", "the account and its session work again");
    assert.equal((await accounts.login("Backup_User", "backup-password", 10_600)).ok, true);
    const weeklyAfter = new WeeklyBestStore({ db, now: () => Date.UTC(2026, 11, 23, 12) });
    await weeklyAfter.init();
    assert.equal(weeklyAfter.list(MISSION_1).total, 1);
    await weeklyAfter.close();
    const feedbackAfter = new FeedbackStore({ db });
    await feedbackAfter.init();
    assert.equal(feedbackAfter.list()[0].message, "the backup test message");
    assert.deepEqual(feedbackAfter.list()[0].context, { screen: "menu" });
    await feedbackAfter.close();
    await reloadedProfiles.close();

    // Importing an empty dump clears the tables again (the restore is a full replace).
    const emptyDump = await exportDatabase(db, 1);
    await db.run("DELETE FROM accounts");
    await importDatabase(db, { ...emptyDump, tables: { ...Object.fromEntries(TABLES.map((t) => [t.name, []])), accounts: emptyDump.tables.accounts } });
    assert.equal(await accounts.count(), 1);
    assert.equal(Number((await db.get("SELECT COUNT(*) AS n FROM profiles")).n), 0, "tables not in the dump rows are emptied");
    await db.close();
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("backups: SQLite snapshots are consistent copies; the backup service runs, keeps the newest files and can be turned off", async () => {
  const dir = tempDir("yyg-backup-");
  try {
    const dbFile = path.join(dir, "game.db");
    const backupDir = path.join(dir, "snapshots");
    const db = await openDatabase({ path: dbFile });
    const accounts = new AccountStore(db);
    await accounts.register("Snap_User", "snapshot-pass", 20_000);
    const profiles = new ProfileStore(data, { db });
    await profiles.init();
    profiles.applyMissionSnapshot(KEY_A, { potions: 1 });
    await profiles.flush();

    let now = Date.UTC(2026, 11, 23, 18, 0, 0);
    const snaps = [];
    for (let i = 0; i < 3; i += 1) {
      now += 60_000;
      snaps.push(await createSqliteSnapshot(db, dbFile, { dir: backupDir, now: () => now, keep: 2 }));
    }
    assert.equal(snaps[0].kind, "snapshot");
    assert.match(path.basename(snaps[2].file), /^backup-20261223-180300\.db$/);
    const listed = listBackups(backupDir);
    assert.equal(listed.length, 2, "only the newest 2 snapshots are kept");
    assert.equal(listed.some((b) => b.name === "backup-20261223-1800.db"), false, "the oldest snapshot is pruned");
    assert.equal(listed[0].kind, "snapshot");

    // Each snapshot is a complete SQLite database: open the newest one directly.
    const copy = path.join(dir, "copy.db");
    writeFileSync(copy, readFileSync(snaps[2].file));
    const raw = new DatabaseSync(copy, { readOnly: true });
    try {
      assert.equal(Number(raw.prepare("SELECT COUNT(*) AS n FROM accounts").get().n), 1);
      const row = raw.prepare("SELECT data FROM profiles WHERE profile_key = ?").get(KEY_A);
      assert.equal(JSON.parse(row.data).potions, 1);
      assert.equal(Number(raw.prepare("SELECT COUNT(*) AS n FROM weekly_bests").get().n), 0);
    } finally {
      raw.close();
    }

    // The running service writes one snapshot per run and reports its state.
    const serviceDir = path.join(dir, "service");
    const service = new BackupService({ db, dir: serviceDir, sqlitePath: dbFile, intervalMinutes: 60, keep: 3, now: () => now });
    assert.equal(service.enabled, true);
    assert.equal(service.kind, "snapshot");
    assert.equal(service.status().count, 0);
    const info = await service.runNow("test");
    assert.ok(info && info.kind === "snapshot");
    const status = service.status();
    assert.equal(status.count, 1);
    assert.equal(status.lastAt, now);
    assert.equal(status.lastFile, path.basename(info.file));
    assert.equal(status.lastError, "");
    assert.equal(listBackups(serviceDir).length, 1);
    service.start();
    service.stop();
    assert.equal(service.status().lastError, "", "starting and stopping is clean");

    // A JSON-style service (PostgreSQL or no file path) still reports its status; dir "" turns it off.
    const jsonService = new BackupService({ db, dir: path.join(dir, "json-service"), intervalMinutes: 15, keep: 4, now: () => now });
    assert.equal(jsonService.kind, "json");
    assert.equal(jsonService.status().intervalMinutes, 15);
    const jsonInfo = await jsonService.runNow("test");
    assert.equal(jsonInfo.kind, "json");
    assert.equal(jsonService.status().lastFile, path.basename(jsonInfo.file));

    const off = new BackupService({ db, dir: "", intervalMinutes: 60, keep: 2, now: () => now });
    assert.equal(off.enabled, false);
    assert.equal(off.kind, "off");
    assert.equal(await off.runNow("test"), null, "no backup is written when the folder is empty");
    assert.equal(off.status().count, 0);
    await db.close();
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

// ---------------------------------------------------------------------------
// PostgreSQL (optional, when TEST_DATABASE_URL points at a test database)
// ---------------------------------------------------------------------------

const PG_URL = (process.env.TEST_DATABASE_URL || "").trim();

test("postgres: accounts, cloud saves, weekly bests, reports and JSON backup/restore work on PostgreSQL", { skip: PG_URL === "" ? "set TEST_DATABASE_URL to run the PostgreSQL test" : false }, async () => {
  const dir = tempDir("yyg-pg-");
  const db = await openDatabase({ url: PG_URL });
  try {
    // Start from empty tables so the test can run again and again.
    const empty = await exportDatabase(db, 1);
    await importDatabase(db, { ...empty, tables: Object.fromEntries(TABLES.map((t) => [t.name, []])) });
    assert.equal(db.dialect, "postgres");

    const accounts = new AccountStore(db);
    const reg = await accounts.register("Pg_User", "postgres-pass", 30_000);
    assert.equal(reg.ok, true);
    assert.deepEqual(await accounts.register("pg_user", "postgres-pass", 30_000), { ok: false, error: "username_taken" });
    assert.equal((await accounts.login("Pg_User", "wrong-pass", 30_000)).ok, false);
    const login = await accounts.login("Pg_User", "postgres-pass", 30_100);
    assert.equal(login.ok, true);
    const session = await accounts.sessionFor(login.session.token, 30_200);
    assert.equal(session.account.username, "Pg_User");
    assert.equal(await accounts.count(), 1);

    const profiles = new ProfileStore(data, { db, now: () => 40_000 });
    await profiles.init();
    profiles.recordMission(KEY_A, {
      missionId: MISSION_1,
      heroId: "archer",
      result: "success",
      seconds: 700,
      stats: { banditsDefeated: 5, civiliansRescued: 1, containersOpened: 1, pickupsCollected: 1 },
      potions: 2,
    });
    await profiles.flush();
    const claimed = await profiles.syncCloudProfile(reg.session.account.id, localProfile({ xp: 500, potions: 1, updatedAt: 50_000 }), KEY_A);
    assert.equal(claimed.key, KEY_A, "the guest row is claimed");
    assert.equal(claimed.created, true);
    assert.equal(claimed.merged, true);
    assert.equal(claimed.profile.xp, 500);
    assert.equal(claimed.profile.completedMissions[MISSION_1].count, 1);
    assert.equal(claimed.profile.potions, 1, "the newer profile sets potions");
    const merged = await profiles.syncCloudProfile(reg.session.account.id, localProfile({ xp: 450, potions: 3, updatedAt: 60_000 }), "");
    assert.equal(merged.key, KEY_A);
    assert.equal(merged.created, false);
    assert.equal(merged.profile.xp, 500, "higher XP is kept");
    assert.equal(merged.profile.potions, 3, "newer potions win");
    assert.equal(merged.profile.stats.missionsCompleted, 1);
    const row = await db.get("SELECT account_id, updated_at FROM profiles WHERE profile_key = ?", [KEY_A]);
    assert.equal(row.account_id, reg.session.account.id);
    assert.equal(Number(row.updated_at), 40_000);
    assert.equal((await profiles.accountRow(reg.session.account.id)).profile.xp, 500);
    await profiles.close();

    const nowMs = Date.UTC(2026, 11, 23, 12, 0);
    const weekly = new WeeklyBestStore({ db, now: () => nowMs });
    await weekly.init();
    weekly.record({ missionId: MISSION_1, heroId: "archer", name: "Ana", identity: KEY_A, seconds: 650.5, rank: "A", score: 9 });
    weekly.record({ missionId: MISSION_1, heroId: "archer", name: "Ana", identity: KEY_A, seconds: 700, rank: "B", score: 5 });
    await weekly.flush();
    assert.equal(weekly.list(MISSION_1).total, 1);
    assert.equal(weekly.list(MISSION_1).entries[0].seconds, 650.5, "the best time is kept");
    await weekly.close();
    const weeklyReloaded = new WeeklyBestStore({ db, now: () => nowMs });
    await weeklyReloaded.init();
    assert.equal(weeklyReloaded.list(MISSION_1).total, 1);
    assert.equal(weeklyReloaded.list(MISSION_1).entries[0].seconds, 650.5);
    await weeklyReloaded.close();

    const feedback = new FeedbackStore({ db });
    await feedback.init();
    const report = feedback.add({ kind: "feedback", message: "pg report", category: "bug", context: { screen: "menu", n: 3 } });
    assert.ok(report);
    await feedback.flush();
    await feedback.close();
    const feedbackReloaded = new FeedbackStore({ db });
    await feedbackReloaded.init();
    assert.equal(feedbackReloaded.count, 1);
    assert.equal(feedbackReloaded.list()[0].message, "pg report");
    assert.deepEqual(feedbackReloaded.list()[0].context, { screen: "menu", n: 3 });
    await feedbackReloaded.close();

    // JSON backup, wipe, restore.
    const info = await createJsonBackup(db, { dir: path.join(dir, "pg-backups"), now: () => Date.UTC(2026, 11, 23, 19, 0, 0), keep: 5 });
    const dump = readJsonBackup(info.file);
    assert.equal(dump.driver, "postgres");
    assert.equal(dump.tables.accounts.length, 1);
    await importDatabase(db, { ...empty, tables: Object.fromEntries(TABLES.map((t) => [t.name, []])) });
    assert.equal(await accounts.count(), 0);
    const counts = await restoreJsonBackup(db, info.file);
    assert.equal(counts.accounts, 1);
    assert.equal(counts.profiles, 1);
    assert.equal(counts.weekly_bests, 1);
    assert.equal(counts.reports, 1);
    const restored = new ProfileStore(data, { db });
    await restored.init();
    assert.equal(restored.get(KEY_A).xp, 500);
    assert.equal(restored.get(KEY_A).potions, 3);
    assert.equal(restored.get(KEY_A).completedMissions[MISSION_1].count, 1);
    assert.equal((await accounts.sessionFor(login.session.token, 30_300)).account.username, "Pg_User", "sessions come back from the backup");
    assert.equal(await accounts.sessionFor(login.session.token, login.session.expiresAt), null, "an expired session stops working");
    assert.equal(Number((await db.get("SELECT COUNT(*) AS n FROM sessions")).n), 1, "reading an expired session removes its row; the other session stays");
    assert.equal((await accounts.sessionFor(reg.session.token, 30_400)).account.username, "Pg_User");
    await restored.close();

    // Legacy import on PostgreSQL: a table that already holds rows is left alone.
    const legacyFile = path.join(dir, "profiles.json");
    writeFileSync(legacyFile, JSON.stringify({ version: 1, profiles: { [KEY_B]: localProfile({ xp: 111 }) } }));
    const legacy = await importLegacyJson(db, data, { profilesPath: legacyFile }, 70_000);
    assert.equal(legacy.profiles, 0, "the profiles table is not empty, so nothing is imported");
    assert.equal(existsSync(`${legacyFile}.migrated`), false);
    // Empty the table and import again: now the file goes in.
    await db.run("DELETE FROM profiles");
    const legacy2 = await importLegacyJson(db, data, { profilesPath: legacyFile }, 70_000);
    assert.equal(legacy2.profiles, 1);
    assert.equal(existsSync(`${legacyFile}.migrated`), true);
    const legacyProfiles = new ProfileStore(data, { db });
    await legacyProfiles.init();
    assert.equal(legacyProfiles.get(KEY_B).xp, 111);
    await legacyProfiles.close();
  } finally {
    await db.close();
    rmSync(dir, { recursive: true, force: true });
  }
});
