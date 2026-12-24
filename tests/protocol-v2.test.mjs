import assert from "node:assert/strict";
import { test } from "node:test";
import {
  INPUT_REPEAT_GRACE_MS,
  MAX_PLAYERS,
  PROTOCOL_VERSION_V2,
  ROOM_CODE_ALPHABET,
  ROOM_CODE_LENGTH,
  V2_ERROR_CODES,
  V2_MAX_MESSAGE_BYTES,
  V2_RATE_LIMIT_MAX_MESSAGES,
  WS_SUBPROTOCOL_V2,
  parseClientMessageV2,
  parseServerMessageV2,
} from "../server/dist/shared/protocol/v2.js";

const hello = (o = {}) => ({ type: "hello", protocol: 2, name: "Hero", client: "test-client", ...o });
const input = (o = {}) => ({
  type: "input",
  seq: 1,
  move: 0,
  aimX: 100,
  aimY: 300,
  jump: false,
  primary: false,
  ability: false,
  potion: false,
  interact: false,
  revive: false,
  ...o,
});

test("protocol v2 constants stay inside the shared message budget", () => {
  assert.equal(PROTOCOL_VERSION_V2, 2);
  assert.equal(WS_SUBPROTOCOL_V2, "realmbreakers.v2");
  assert.equal(MAX_PLAYERS, 4);
  assert.equal(ROOM_CODE_LENGTH, 6);
  assert.equal(ROOM_CODE_ALPHABET.length, 31);
  assert.ok(!/[01OIL]/.test(ROOM_CODE_ALPHABET), "room codes never contain 0, 1, O, I or L");
  assert.equal(V2_MAX_MESSAGE_BYTES, 16384);
  assert.ok(V2_RATE_LIMIT_MAX_MESSAGES >= 30 * 2, "rate limit leaves room for 30 Hz input");
  assert.ok(INPUT_REPEAT_GRACE_MS > 0);
  assert.ok(V2_ERROR_CODES.includes("room_not_found"));
  assert.ok(V2_ERROR_CODES.includes("room_full"));
  assert.ok(V2_ERROR_CODES.includes("hero_taken"));
});

test("hello v2 accepts a resume token and rejects bad names, versions and extra keys", () => {
  const parsed = parseClientMessageV2(hello({ name: "  Ann  ", resume: "abcdef1234567890" }));
  assert.equal(parsed.ok, true);
  if (parsed.ok) assert.deepEqual(parsed.value, { type: "hello", protocol: 2, name: "Ann", client: "test-client", resume: "abcdef1234567890" });
  assert.equal(parseClientMessageV2(hello()).ok, true);
  for (const bad of [
    hello({ protocol: 1 }),
    hello({ protocol: 3 }),
    hello({ name: "" }),
    hello({ name: "x".repeat(25) }),
    hello({ name: "Bad\nName" }),
    hello({ resume: "short" }),
    hello({ resume: 42 }),
    hello({ client: "" }),
    hello({ admin: true }),
    null,
    [],
    "hello",
  ]) {
    assert.equal(parseClientMessageV2(bad).ok, false, `expected failure for ${JSON.stringify(bad)}`);
  }
});

test("room messages normalize the room code and validate hero ids and ready flags", () => {
  const join = parseClientMessageV2({ type: "room.join", code: " ab2cde " });
  assert.equal(join.ok, true);
  if (join.ok) assert.deepEqual(join.value, { type: "room.join", code: "AB2CDE" });
  // Mid-mission rejoin: an optional hero id travels with room.join and is validated.
  const rejoin = parseClientMessageV2({ type: "room.join", code: "AB2CDE", heroId: "templar" });
  assert.equal(rejoin.ok, true);
  if (rejoin.ok) assert.deepEqual(rejoin.value, { type: "room.join", code: "AB2CDE", heroId: "templar" });
  for (const heroId of ["", "Templar", "hero space", 5, null]) {
    assert.equal(parseClientMessageV2({ type: "room.join", code: "AB2CDE", heroId }).ok, false, `room.join hero ${JSON.stringify(heroId)} must be rejected`);
  }
  for (const badCode of ["", "ABC", "ABCDEFG", "ABC0DE", "ABCODE", "ABILDE", "ABC1DE", 123, null]) {
    assert.equal(parseClientMessageV2({ type: "room.join", code: badCode }).ok, false, `code ${JSON.stringify(badCode)} must be rejected`);
  }
  for (const type of ["room.create", "room.leave", "lobby.start", "mission.retry", "mission.leave", "mission.boss_cutscene"]) {
    assert.equal(parseClientMessageV2({ type }).ok, true);
    assert.equal(parseClientMessageV2({ type, extra: 1 }).ok, false);
  }
  assert.equal(parseClientMessageV2({ type: "lobby.selectHero", heroId: "templar" }).ok, true);
  for (const heroId of ["", "Templar", "hero space", "hero';drop", 5, "a".repeat(41)]) {
    assert.equal(parseClientMessageV2({ type: "lobby.selectHero", heroId }).ok, false, `hero ${JSON.stringify(heroId)} must be rejected`);
  }
  assert.equal(parseClientMessageV2({ type: "lobby.ready", ready: true }).ok, true);
  assert.equal(parseClientMessageV2({ type: "lobby.ready", ready: false }).ok, true);
  for (const ready of [1, "true", null]) assert.equal(parseClientMessageV2({ type: "lobby.ready", ready }).ok, false);
});

test("input messages are strictly validated (seq, move, aim, booleans)", () => {
  assert.equal(parseClientMessageV2(input()).ok, true);
  for (const move of [-1, 0, 1]) assert.equal(parseClientMessageV2(input({ move })).ok, true);
  for (const bad of [
    input({ seq: -1 }),
    input({ seq: 1.5 }),
    input({ seq: 1_000_000_001 }),
    input({ move: 2 }),
    input({ move: -0.5 }),
    input({ move: "1" }),
    input({ aimX: Number.NaN }),
    input({ aimY: Number.POSITIVE_INFINITY }),
    input({ aimX: 2_000_000 }),
    input({ jump: 1 }),
    input({ revive: "yes" }),
    input({ hp: 999 }),
    input({ tick: 10 }),
    { ...input(), type: "inputs" },
  ]) {
    assert.equal(parseClientMessageV2(bad).ok, false, `expected failure for ${JSON.stringify(bad)}`);
  }
  // Crouch (hold S) is optional in input v2: old clients omit it and the
  // parser defaults it to false; a non-boolean value is rejected.
  const noCrouch = parseClientMessageV2(input());
  assert.equal(noCrouch.ok, true);
  assert.equal(noCrouch.value.crouch, false);
  const crouched = parseClientMessageV2(input({ move: 1, crouch: true }));
  assert.equal(crouched.ok, true);
  assert.equal(crouched.value.crouch, true);
  assert.equal(crouched.value.move, 1);
  assert.equal(parseClientMessageV2(input({ crouch: 1 })).ok, false);
  assert.equal(parseClientMessageV2(input({ crouch: "true" })).ok, false);
});

test("server message parser accepts every v2 message type and rejects malformed ones", () => {
  const welcome = {
    type: "welcome",
    protocol: 2,
    subprotocol: "realmbreakers.v2",
    connectionId: "conn_1",
    displayName: "Ann",
    serverTime: 1_700_000_000_000,
    playerId: "p_1234abcd",
    resumeToken: "0123456789abcdef0123456789abcdef01234567",
    server: { name: "realmbreakers-server", mode: "multiplayer", tickRate: 30, snapshotRate: 20, maxPartySize: 4 },
    message: "Connected.",
  };
  assert.equal(parseServerMessageV2(welcome).ok, true);
  assert.equal(parseServerMessageV2({ ...welcome, server: { ...welcome.server, mode: "solo" } }).ok, false);
  assert.equal(parseServerMessageV2({ ...welcome, protocol: 1 }).ok, false);
  assert.equal(parseServerMessageV2({ ...welcome, subprotocol: "realmbreakers.v1" }).ok, false);
  assert.equal(parseServerMessageV2({ type: "pong", seq: 1, clientTime: 10, serverTime: 20 }).ok, true);
  for (const code of V2_ERROR_CODES) {
    assert.equal(parseServerMessageV2({ type: "error", code, message: "Test." }).ok, true, `code ${code}`);
  }
  assert.equal(parseServerMessageV2({ type: "error", code: "not_a_code", message: "x" }).ok, false);
  const room = {
    type: "room.state",
    room: {
      code: "AB2CDE",
      state: "lobby",
      hostId: "p_1",
      missionId: "mission_1_bandit_territory",
      allowDuplicateHeroes: false,
      maxPlayers: 4,
      since: 0,
      players: [{ id: "p_1", name: "Ann", heroId: "archer", ready: false, connected: true, isHost: true, slot: 0 }],
    },
  };
  assert.equal(parseServerMessageV2(room).ok, true);
  assert.equal(parseServerMessageV2({ ...room, room: { ...room.room, state: "paused" } }).ok, false);
  assert.equal(parseServerMessageV2({ type: "room.closed", reason: "left", message: "bye" }).ok, true);
  assert.equal(parseServerMessageV2({ type: "mission.start", missionId: "m", encounterId: "e", width: 2600, groundY: 320, reviveHoldSeconds: 10, players: [] }).ok, true);
  assert.equal(parseServerMessageV2({ type: "mission.start", missionId: "m", encounterId: "e", width: 2600, groundY: 320, reviveHoldSeconds: 10, players: [], rejoined: true }).ok, true);
  assert.equal(parseServerMessageV2({ type: "mission.start", missionId: "m", encounterId: "e", width: 2600, groundY: 320, reviveHoldSeconds: 10, players: [], rejoined: "yes" }).ok, false);
  const snapshot = {
    type: "snapshot",
    tick: 1,
    time: 0.033,
    snapshotSeq: 1,
    you: {},
    mission: {},
    players: [],
    enemies: [],
    projectiles: [],
    areas: [],
    civilians: [],
    containers: [],
    pickups: [],
    waves: [],
    events: [],
  };
  assert.equal(parseServerMessageV2(snapshot).ok, true);
  assert.equal(parseServerMessageV2({ ...snapshot, players: {} }).ok, false);
  assert.equal(parseServerMessageV2({ type: "mission.result", result: "success", reason: "done", stats: {} }).ok, true);
  assert.equal(parseServerMessageV2({ type: "mission.result", result: "draw", reason: "x", stats: {} }).ok, false);
  // Co-op safety nets: optional checkpoint summary on start, snapshot and failed result.
  const checkpoint = { sectionIndex: 4, sectionId: "outer_camp", sectionName: "The Outer Camp", wipes: 2, soften: 1, enemyHpPercent: 80, bonusPotions: 1 };
  assert.equal(parseServerMessageV2({ type: "mission.result", result: "failed", reason: "all_players_downed", stats: {}, checkpoint }).ok, true);
  assert.equal(parseServerMessageV2({ type: "mission.result", result: "failed", reason: "all_players_downed", stats: {}, checkpoint: { ...checkpoint, soften: 2 } }).ok, false);
  assert.equal(parseServerMessageV2({ type: "mission.result", result: "failed", reason: "all_players_downed", stats: {}, checkpoint: { ...checkpoint, sectionName: 7 } }).ok, false);
  assert.equal(parseServerMessageV2({ type: "mission.start", missionId: "m", encounterId: "e", width: 2600, groundY: 320, reviveHoldSeconds: 10, players: [], checkpoint }).ok, true);
  assert.equal(parseServerMessageV2({ type: "mission.start", missionId: "m", encounterId: "e", width: 2600, groundY: 320, reviveHoldSeconds: 10, players: [], checkpoint: { ...checkpoint, bonusPotions: 9 } }).ok, false);
  assert.equal(parseServerMessageV2({ ...snapshot, mission: { checkpoint } }).ok, true);
  assert.equal(parseServerMessageV2({ ...snapshot, mission: { checkpoint: null } }).ok, true);
  assert.equal(parseServerMessageV2({ ...snapshot, mission: { checkpoint: "outer_camp" } }).ok, false);
  assert.equal(parseServerMessageV2({ type: "unknown" }).ok, false);
});

test("Phase 10: CPU companion messages and the room.list answer are strictly validated", () => {
  // Client -> server: room.list takes no keys.
  let parsed = parseClientMessageV2({ type: "room.list" });
  assert.equal(parsed.ok, true);
  if (parsed.ok) assert.deepEqual(parsed.value, { type: "room.list" });
  assert.equal(parseClientMessageV2({ type: "room.list", extra: 1 }).ok, false);

  // Client -> server: lobby.addCpu with an optional hero id.
  parsed = parseClientMessageV2({ type: "lobby.addCpu" });
  assert.equal(parsed.ok, true);
  if (parsed.ok) assert.deepEqual(parsed.value, { type: "lobby.addCpu" });
  parsed = parseClientMessageV2({ type: "lobby.addCpu", heroId: "healer" });
  assert.equal(parsed.ok, true);
  if (parsed.ok) assert.deepEqual(parsed.value, { type: "lobby.addCpu", heroId: "healer" });
  for (const heroId of ["", "Healer", "hero space", "hero!", 5, null, "a".repeat(41)]) {
    assert.equal(parseClientMessageV2({ type: "lobby.addCpu", heroId }).ok, false, `addCpu hero ${JSON.stringify(heroId)}`);
  }
  assert.equal(parseClientMessageV2({ type: "lobby.addCpu", extra: true }).ok, false);

  // Client -> server: lobby.removeCpu takes a cpu_N id.
  parsed = parseClientMessageV2({ type: "lobby.removeCpu", cpuId: "cpu_1" });
  assert.equal(parsed.ok, true);
  if (parsed.ok) assert.deepEqual(parsed.value, { type: "lobby.removeCpu", cpuId: "cpu_1" });
  assert.equal(parseClientMessageV2({ type: "lobby.removeCpu", cpuId: "cpu_123" }).ok, true);
  for (const cpuId of ["", "cpu_", "cpu_0", "cpu_01", "cpu_1x", "cpu_1234", "CPU_1", "p_1234", 1, null]) {
    assert.equal(parseClientMessageV2({ type: "lobby.removeCpu", cpuId }).ok, false, `removeCpu id ${JSON.stringify(cpuId)}`);
  }
  assert.equal(parseClientMessageV2({ type: "lobby.removeCpu" }).ok, false);
  assert.equal(parseClientMessageV2({ type: "lobby.removeCpu", cpuId: "cpu_1", extra: 1 }).ok, false);

  // Server -> client: room.list entries.
  const entry = { code: "AB2CDE", hostName: "Ann", players: 2, humans: 1, cpus: 1, maxPlayers: 4 };
  assert.equal(parseServerMessageV2({ type: "room.list", rooms: [] }).ok, true);
  assert.equal(parseServerMessageV2({ type: "room.list", rooms: [entry] }).ok, true);
  assert.equal(parseServerMessageV2({ type: "room.list", rooms: [{ ...entry, code: "abc" }] }).ok, false);
  assert.equal(parseServerMessageV2({ type: "room.list", rooms: [{ ...entry, players: 5 }] }).ok, false);
  assert.equal(parseServerMessageV2({ type: "room.list", rooms: [{ ...entry, cpus: 1.5 }] }).ok, false);
  assert.equal(parseServerMessageV2({ type: "room.list", rooms: [{ ...entry, hostName: 7 }] }).ok, false);
  assert.equal(parseServerMessageV2({ type: "room.list", rooms: [{ ...entry, maxPlayers: 0 }] }).ok, false);
  assert.equal(parseServerMessageV2({ type: "room.list", rooms: "none" }).ok, false);
  assert.equal(parseServerMessageV2({ type: "room.list" }).ok, false);

  // room.state: CPU entries carry isCpu: true; human entries omit it; other types are refused.
  const roomState = (players) => ({
    type: "room.state",
    room: { code: "AB2CDE", state: "lobby", hostId: "p_1", missionId: "mission_1_bandit_territory", allowDuplicateHeroes: false, maxPlayers: 4, since: 0, players },
  });
  const human = { id: "p_1", name: "Ann", heroId: "archer", ready: false, connected: true, isHost: true, slot: 0 };
  const cpu = { id: "cpu_1", name: "CPU 1", heroId: "healer", ready: true, connected: true, isHost: false, slot: 1, isCpu: true };
  assert.equal(parseServerMessageV2(roomState([human])).ok, true);
  assert.equal(parseServerMessageV2(roomState([human, cpu])).ok, true);
  assert.equal(parseServerMessageV2(roomState([human, { ...cpu, isCpu: "yes" }])).ok, false);
  assert.equal(parseServerMessageV2(roomState([human, { ...cpu, isCpu: 1 }])).ok, false);
});
