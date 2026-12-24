import assert from "node:assert/strict";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { loadGameData } from "../server/dist/server/src/data/loader.js";
import { RoomManager } from "../server/dist/server/src/lobby/RoomManager.js";
import { ROOM_CODE_ALPHABET, ROOM_CODE_LENGTH, parseServerMessageV2 } from "../server/dist/shared/protocol/v2.js";

const repoRoot = fileURLToPath(new URL("..", import.meta.url));
const data = loadGameData(path.join(repoRoot, "shared", "data"));

function input(o = {}) {
  return { type: "input", seq: 1, move: 0, aimX: 0, aimY: 300, jump: false, primary: false, ability: false, potion: false, interact: false, revive: false, ...o };
}

function setup() {
  let now = 1_700_000_000_000;
  const rm = new RoomManager(data, { now: () => now });
  const connect = (name, resume) => {
    const inbox = [];
    const client = {
      name,
      inbox,
      playerId: "",
      resumeToken: "",
      send(message) {
        rm.handleMessage(client.playerId, message);
      },
      close() {
        rm.handleDisconnect(client.playerId);
      },
      clear() {
        inbox.length = 0;
      },
      of(type) {
        return inbox.filter((m) => m.type === type);
      },
      events() {
        return inbox.filter((m) => m.type === "snapshot").flatMap((m) => m.events);
      },
      last(type) {
        const list = inbox.filter((m) => m.type === type);
        return list[list.length - 1];
      },
    };
    const helloMessage = { type: "hello", protocol: 2, name, client: "test" };
    if (resume) helloMessage.resume = resume;
    const result = rm.handleHello(`conn_${name}_${Math.random()}`, { send: (m) => inbox.push(m) }, helloMessage);
    client.playerId = result.playerId;
    client.resumeToken = result.resumeToken;
    client.helloResult = result;
    return client;
  };
  return {
    rm,
    connect,
    advance(ms) {
      // Like the real 10 ms server loop: the clock moves in small slices.
      let left = ms;
      while (left > 0) {
        const step = Math.min(left, 100);
        now += step;
        left -= step;
        rm.tick(now);
      }
    },
    now: () => now,
  };
}

function startParty(env, names = ["Ann", "Bob"]) {
  const host = env.connect(names[0]);
  host.send({ type: "room.create" });
  const code = host.last("room.state").room.code;
  const guests = names.slice(1).map((name) => {
    const c = env.connect(name);
    c.send({ type: "room.join", code });
    return c;
  });
  return { host, guests, code, all: [host, ...guests] };
}

function readyAll(all) {
  for (const c of all) c.send({ type: "lobby.ready", ready: true });
}

test("room creation issues a unique code, makes the creator host and sends room.state", () => {
  const env = setup();
  const a = env.connect("Ann");
  a.clear();
  a.send({ type: "room.create" });
  const state = a.last("room.state");
  assert.ok(state, "creator receives room.state");
  assert.equal(parseServerMessageV2(state).ok, true);
  assert.equal(state.room.state, "lobby");
  assert.equal(state.room.code.length, ROOM_CODE_LENGTH);
  for (const ch of state.room.code) assert.ok(ROOM_CODE_ALPHABET.includes(ch), `code char ${ch}`);
  assert.equal(state.room.hostId, a.playerId);
  assert.equal(state.room.maxPlayers, 4);
  assert.equal(state.room.missionId, "mission_1_bandit_territory");
  assert.deepEqual(state.room.players, [{ id: a.playerId, name: "Ann", heroId: "archer", ready: false, connected: true, isHost: true, slot: 0 }]);
  // Creating a second room gives a different code; being in a room blocks creating another.
  const b = env.connect("Bob");
  b.send({ type: "room.create" });
  assert.notEqual(b.last("room.state").room.code, state.room.code);
  a.clear();
  a.send({ type: "room.create" });
  assert.equal(a.last("error").code, "already_in_room");
});

test("joining validates codes and capacity; heroes are unique; ready flags and hero changes work", () => {
  const env = setup();
  const host = env.connect("Ann");
  host.send({ type: "room.create" });
  const code = host.last("room.state").room.code;

  const bad = env.connect("Bad");
  bad.clear();
  bad.send({ type: "room.join", code: "ZZZZZZ" });
  assert.equal(bad.last("error").code, "room_not_found");

  const guests = ["Bob", "Cid", "Dee"].map((name) => env.connect(name));
  guests.forEach((g, i) => g.send({ type: "room.join", code }));
  const full = host.last("room.state");
  assert.equal(full.room.players.length, 4, "host sees three room.state updates after each join");
  assert.deepEqual(full.room.players.map((p) => p.heroId), ["archer", "templar", "berserker", "healer"]);
  assert.deepEqual(full.room.players.map((p) => p.slot), [0, 1, 2, 3]);
  assert.deepEqual(full.room.players.map((p) => p.isHost), [true, false, false, false]);

  // Fifth player: room full, graceful error.
  const fifth = env.connect("Eve");
  fifth.clear();
  fifth.send({ type: "room.join", code });
  assert.equal(fifth.last("error").code, "room_full");
  assert.ok(fifth.last("error").message.includes("full"));

  // Hero selection: taken hero is refused, invalid hero is refused, free hero works and resets ready.
  const bob = guests[0];
  bob.send({ type: "lobby.ready", ready: true });
  bob.clear();
  bob.send({ type: "lobby.selectHero", heroId: "archer" });
  assert.equal(bob.last("error").code, "hero_taken");
  bob.send({ type: "lobby.selectHero", heroId: "wizard" });
  assert.equal(bob.last("error").code, "invalid_hero");
  bob.clear();
  bob.send({ type: "lobby.selectHero", heroId: "mage" });
  assert.equal(bob.last("error"), undefined);
  const afterPick = bob.last("room.state");
  assert.equal(afterPick.room.players[1].heroId, "mage");
  assert.equal(afterPick.room.players[1].ready, false, "changing hero clears the ready flag");
  // Host can change hero too (templar was freed when Bob switched to mage).
  host.clear();
  host.send({ type: "lobby.selectHero", heroId: "healer" });
  assert.equal(host.last("error").code, "hero_taken", "the host cannot take a hero another player holds");
  host.clear();
  host.send({ type: "lobby.selectHero", heroId: "templar" });
  assert.equal(host.last("room.state").room.players[0].heroId, "templar");

  // Ready flags broadcast to everyone.
  const guest = guests[1];
  guest.send({ type: "lobby.ready", ready: true });
  host.clear();
  guest.clear();
  host.send({ type: "lobby.ready", ready: true });
  assert.deepEqual(host.last("room.state").room.players.map((p) => p.ready), [true, false, true, false]);
  assert.equal(guest.last("room.state").room.players[0].ready, true);

  // Lobby actions from a player without a room fail cleanly.
  fifth.clear();
  fifth.send({ type: "lobby.ready", ready: true });
  assert.equal(fifth.last("error").code, "not_in_room");
  fifth.send({ type: "lobby.start" });
  assert.equal(fifth.last("error").code, "not_in_room");
  // Inputs outside a mission are ignored.
  fifth.clear();
  fifth.send(input());
  assert.ok(!fifth.inbox.some((m) => m.type === "snapshot" || m.type === "error"));
});

test("only the host can start, only when everyone is ready; mission.start and 20 Hz snapshots reach all players", () => {
  const env = setup();
  const { host, guests, all } = startParty(env, ["Ann", "Bob", "Cid"]);
  const [bob, cid] = guests;
  bob.send({ type: "lobby.start" });
  assert.equal(bob.last("error").code, "not_host");
  host.send({ type: "lobby.start" });
  assert.equal(host.last("error").code, "not_ready");
  readyAll(all.slice(0, 2));
  host.send({ type: "lobby.start" });
  assert.equal(host.last("error").code, "not_ready", "all players must be ready, including the third");
  readyAll(all);
  for (const c of all) c.clear();
  host.send({ type: "lobby.start" });
  for (const c of all) {
    const start = c.last("mission.start");
    assert.ok(start, `${c.name} receives mission.start`);
    assert.equal(parseServerMessageV2(start).ok, true);
    assert.equal(start.encounterId, "m1_bandit_territory", "online rooms run the full default Mission 1 encounter");
    assert.equal(start.missionId, "mission_1_bandit_territory");
    assert.equal(start.width, 14800);
    assert.equal(start.groundY, 320);
    assert.equal(start.heroSpawnX, 96);
    assert.equal(start.tickRate, 30);
    assert.equal(start.snapshotRate, 20);
    assert.equal(start.interpolationDelayMs, 100);
    assert.equal(start.reviveHoldSeconds, 10);
    assert.equal(start.reviveHpPercent, 35);
    assert.equal(start.potionReviveHpPercent, 35);
    assert.equal(start.potionHealPercent, 40);
    assert.equal(start.maxPotions, 3);
    assert.equal(start.reviveRange, 100);
    assert.deepEqual(start.players.map((p) => [p.name, p.heroId]), [["Ann", "archer"], ["Bob", "templar"], ["Cid", "berserker"]]);
    assert.deepEqual(start.players.map((p) => p.x), [96, 142, 188]);
    assert.equal(start.seed, host.last("mission.start").seed);
    assert.equal(c.of("room.state").pop().room.state, "active");
  }
  cid.send({ type: "lobby.ready", ready: true });
  assert.equal(cid.last("error").code, "mission_running");
  bob.send({ type: "lobby.selectHero", heroId: "mage" });
  assert.equal(bob.last("error").code, "mission_running");

  // Inputs from Ann move her hero; every player sees the same authoritative position.
  for (const c of all) c.clear();
  host.send(input({ seq: 1, move: 1, aimX: 400, aimY: 300 }));
  env.advance(500);
  for (const c of all) {
    const snaps = c.of("snapshot");
    assert.ok(snaps.length >= 8 && snaps.length <= 12, `${c.name} got ~10 snapshots in 0.5 s, got ${snaps.length}`);
    const last = snaps[snaps.length - 1];
    assert.equal(parseServerMessageV2(last).ok, true);
    assert.equal(last.you.playerId, c.playerId);
    assert.equal(last.you.ackSeq, c === host ? 1 : 0, "the server acknowledges the input sequence of each player");
    const ann = last.players.find((p) => p.name === "Ann");
    assert.ok(Math.abs(ann.x - (96 + 250 * 0.5)) < 3, `Ann moved ~125 px in 0.5 s, x=${ann.x}`);
    assert.equal(ann.facing, 1);
    assert.equal(ann.anim, "run");
    assert.equal(last.players.length, 3);
    assert.equal(last.snapshots === undefined, true);
  }
  // Bob moves too, in the opposite direction; both heroes are visible to everyone.
  for (const c of all) c.clear();
  bob.send(input({ seq: 1, move: -1, aimX: 0, aimY: 300 }));
  env.advance(200);
  const seenByCid = cid.of("snapshot").pop();
  const bobSeen = seenByCid.players.find((p) => p.name === "Bob");
  const annSeen = seenByCid.players.find((p) => p.name === "Ann");
  assert.ok(bobSeen.x < 142);
  assert.equal(bobSeen.facing, -1);
  assert.ok(Math.abs(annSeen.x - (96 + 125 + 250 * 0.2)) < 4, "Ann kept walking with her held input");
  // Snapshot sequence numbers are monotonic.
  const seqs = cid.of("snapshot").map((s) => s.snapshotSeq);
  assert.ok(seqs.every((v, i) => i === 0 || v > seqs[i - 1]));
});

test("disconnect in lobby: connection flag, host migration, grace expiry and session cleanup", () => {
  const env = setup();
  const { host, guests, code } = startParty(env, ["Ann", "Bob"]);
  const bob = guests[0];
  host.clear();
  bob.clear();
  host.close();
  const state = bob.last("room.state");
  assert.equal(state.room.players[0].connected, false);
  assert.equal(state.room.players[1].isHost, true, "host migrated to the remaining connected player");
  assert.equal(state.room.hostId, bob.playerId);
  // Before grace expiry the room is kept and the session can resume with the same id.
  env.advance(60_000);
  assert.ok(env.rm.rooms.has(code));
  host.clear();
  const resumed = env.connect("Ann", host.resumeToken);
  assert.equal(resumed.helloResult.resumed, true);
  assert.equal(resumed.playerId, host.playerId);
  const resumedState = resumed.last("room.state");
  assert.equal(resumedState.room.players.find((p) => p.id === host.playerId).connected, true);
  assert.equal(resumedState.room.hostId, bob.playerId, "host does not jump back after a reconnect");
  // Resume with an unknown token creates a fresh session instead of failing.
  const stranger = env.connect("Stray", "deadbeefdeadbeefdeadbeef");
  assert.equal(stranger.helloResult.resumed, false);
  assert.notEqual(stranger.playerId, host.playerId);

  // Disconnect again and let the lobby grace (120 s) expire: player removed, session deleted.
  resumed.close();
  env.advance(119_000);
  assert.equal(env.rm.rooms.get(code).players.length, 2);
  env.advance(2_000);
  assert.equal(env.rm.rooms.get(code).players.length, 1);
  assert.equal(env.rm.sessions.has(host.playerId), false);
  // A late resume after expiry starts a fresh session that is not in the room.
  const late = env.connect("Ann", host.resumeToken);
  assert.equal(late.helloResult.resumed, false);
  assert.equal(late.helloResult.roomCode, null);
  // Bob leaves: empty room is deleted.
  bob.send({ type: "room.leave" });
  assert.equal(bob.last("room.closed").reason, "left");
  assert.equal(env.rm.rooms.has(code), false);
  bob.close();
  assert.equal(env.rm.sessions.has(bob.playerId), false);
});

test("disconnect during a mission: hero deactivates, reconnect resumes, grace expiry removes the player", () => {
  const env = setup();
  const { host, guests, code, all } = startParty(env, ["Ann", "Bob"]);
  const bob = guests[0];
  readyAll(all);
  host.send({ type: "lobby.start" });
  env.advance(200);
  for (const c of all) c.clear();
  bob.close();
  env.advance(150);
  const state = host.last("room.state");
  assert.equal(state.room.players[1].connected, false);
  const snap = host.of("snapshot").pop();
  const bobSnap = snap.players.find((p) => p.name === "Bob");
  assert.equal(bobSnap.connected, false, "snapshot flags the disconnected hero");
  assert.ok(host.events().some((e) => e.type === "player_disconnected" && e.playerId === bob.playerId));
  assert.equal(host.last("mission.result"), undefined, "the mission keeps running with the remaining player");

  // Bob reconnects inside the 45 s mission grace: same player id, fresh mission.start and snapshots.
  env.advance(5_000);
  bob.clear();
  const resumed = env.connect("Bob", bob.resumeToken);
  assert.equal(resumed.helloResult.resumed, true);
  assert.equal(resumed.playerId, bob.playerId);
  const resumeInbox = env.rm.sessions.get(bob.playerId).transport;
  void resumeInbox;
  bob.inbox = resumed.inbox;
  assert.equal(resumed.last("room.state").room.state, "active");
  const restarted = resumed.last("mission.start");
  assert.ok(restarted, "reconnecting player gets mission.start again");
  assert.equal(restarted.players.length, 2);
  env.advance(200);
  const snapAfter = resumed.of("snapshot").pop();
  assert.ok(snapAfter, "snapshots resume for the reconnected player");
  assert.equal(snapAfter.you.playerId, bob.playerId);
  assert.equal(snapAfter.players.find((p) => p.name === "Bob").connected, true);
  assert.ok(snapAfter.events.length >= 0);

  // Leave during the mission: hero removed, the other player keeps playing.
  resumed.send(input({ seq: 1, move: 1, aimX: 300, aimY: 300 }));
  env.advance(300);
  resumed.send({ type: "room.leave" });
  assert.equal(resumed.last("room.closed").reason, "left");
  host.clear();
  env.advance(150);
  const after = host.of("snapshot").pop();
  assert.deepEqual(after.players.map((p) => p.name), ["Ann"]);
  assert.ok(host.events().some((e) => e.type === "player_left" && e.playerId === bob.playerId));
  assert.equal(env.rm.rooms.get(code).players.length, 1);
  resumed.close();
  assert.equal(env.rm.sessions.has(bob.playerId), false, "a session is cleaned up when the player disconnects outside a room");
});

test("host disconnect during a mission migrates the host; grace expiry removes the hero", () => {
  const env = setup();
  const { host, guests, code, all } = startParty(env, ["Ann", "Bob", "Cid"]);
  const [bob, cid] = guests;
  readyAll(all);
  host.send({ type: "lobby.start" });
  env.advance(200);
  bob.clear();
  cid.clear();
  host.close();
  const state = cid.last("room.state");
  assert.equal(state.room.hostId, bob.playerId, "earliest joined connected player becomes host");
  env.advance(44_000);
  assert.equal(env.rm.rooms.get(code).players.length, 3, "host hero is held for the reconnect grace");
  env.advance(2_000);
  assert.equal(env.rm.rooms.get(code).players.length, 2, "host removed after the 45 s mission grace");
  env.advance(100);
  const snap = bob.of("snapshot").pop();
  assert.deepEqual(snap.players.map((p) => p.name), ["Bob", "Cid"]);
  assert.ok(bob.events().some((e) => e.type === "player_left" && e.playerId === host.playerId));
  assert.equal(env.rm.sessions.has(host.playerId), false);
});

test("mission failure broadcasts mission.result with stats; any connected player can retry", () => {
  const env = setup();
  const { host, guests, all } = startParty(env, ["Ann", "Bob"]);
  const bob = guests[0];
  readyAll(all);
  for (const c of all) c.clear();
  host.send({ type: "lobby.start" });
  const room = env.rm.rooms.values().next().value;
  // Knock both heroes down inside the authoritative simulation (an enemy wipe in real play).
  for (const p of room.sim.players.values()) p.c.takeDamage(null, { baseDamage: 999, damageType: "true" }, { source_id: "test" });
  env.advance(100);
  for (const c of all) {
    const result = c.last("mission.result");
    assert.ok(result, `${c.name} receives mission.result`);
    assert.equal(parseServerMessageV2(result).ok, true);
    assert.equal(result.result, "failed");
    assert.equal(result.reason, "all_players_downed");
    assert.equal(result.stats.downs, 2);
    assert.equal(typeof result.stats.durationSeconds, "number");
    assert.equal(c.last("room.state").room.state, "results");
  }
  // Retry from a non-host player starts a fresh mission for everyone.
  const oldSim = room.sim;
  for (const c of all) c.clear();
  bob.send({ type: "mission.retry" });
  for (const c of all) {
    const restart = c.last("mission.start");
    assert.ok(restart, `${c.name} gets a new mission.start after retry`);
    assert.equal(restart.players.length, 2);
    assert.equal(c.last("room.state").room.state, "active");
  }
  const restartedRoom = env.rm.rooms.values().next().value;
  assert.notEqual(restartedRoom.sim, oldSim, "retry builds a new simulation");
  assert.equal(restartedRoom.sim.state, "active");
  assert.equal(restartedRoom.sim.tick, 0);
  // A stale input packet from the previous mission stream (high seq, sent just before the
  // client processed mission.start) must not poison the new stream: the first input of the
  // new stream (seq 1) is always accepted and restarts ackSeq.
  const beforeX = restartedRoom.sim.players.get(host.playerId).c.position.x;
  const bobX = restartedRoom.sim.players.get(bob.playerId).c.position.x;
  host.send(input({ seq: 4541, move: 1, aimX: 500, aimY: 300 }));
  bob.send(input({ seq: 4542, move: 1, aimX: 500, aimY: 300 }));
  env.advance(100);
  assert.equal(restartedRoom.sim.players.get(host.playerId).c.position.x, beforeX, "stale seq is ignored");
  assert.equal(restartedRoom.sim.players.get(bob.playerId).c.position.x, bobX, "stale seq is ignored for Bob too");
  host.send(input({ seq: 1, move: 1, aimX: 500, aimY: 300 }));
  bob.send(input({ seq: 2, move: 1, aimX: 500, aimY: 300 }));
  env.advance(300);
  assert.ok(restartedRoom.sim.players.get(host.playerId).c.position.x > beforeX + 20, "the new input stream (seq 1) moves the hero");
  assert.ok(restartedRoom.sim.players.get(bob.playerId).c.position.x > bobX + 20, "a new stream whose first packet is seq 2 is accepted too");
  const hostSnap = host.of("snapshot").pop();
  assert.ok(hostSnap.you.ackSeq >= 1 && hostSnap.you.ackSeq < 100, "ackSeq restarts with the new stream");
  bob.clear();
  bob.send({ type: "mission.retry" });
  assert.equal(bob.last("error").code, "mission_running");
});

test("mission success needs all waves cleared and all civilians rescued", () => {
  const env = setup();
  const { host, guests, all } = startParty(env, ["Ann", "Bob"]);
  readyAll(all);
  for (const c of all) c.clear();
  host.send({ type: "lobby.start" });
  const room = env.rm.rooms.values().next().value;
  const sim = room.sim;
  // Clear the waves and rescue every civilian inside the authoritative state, then let the sim tick.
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
    const result = c.last("mission.result");
    assert.ok(result, `${c.name} receives mission.result`);
    assert.equal(result.result, "success");
    assert.equal(result.reason, "all_waves_cleared_and_civilians_rescued");
    assert.equal(result.stats.civiliansRescued, 4);
    assert.equal(c.last("room.state").room.state, "results");
  }
  assert.equal(guests[0].last("mission.result").result, "success");
  // Leaving the results screen returns to nothing; the room closes when the last player leaves.
  host.send({ type: "mission.leave" });
  guests[0].send({ type: "mission.leave" });
  assert.equal(env.rm.rooms.size, 0);
  assert.equal(guests[0].last("room.closed").reason, "left");
});

test("co-op safety nets: a wipe retry restarts at the current section and two wipes soften the retry", () => {
  const env = setup();
  const { host, guests, all } = startParty(env, ["Ann", "Bob"]);
  const bob = guests[0];
  readyAll(all);
  for (const c of all) c.clear();
  host.send({ type: "lobby.start" });
  const room = env.rm.rooms.values().next().value;
  const sim = room.sim;
  // Start checkpoint, then the party reaches the outer camp (section 4, x 5000).
  env.advance(100);
  assert.equal(sim.checkpoint.sectionId, "mission_intro");
  assert.equal(host.last("mission.start").checkpoint, undefined, "a fresh mission has no checkpoint restart info");
  // Two potions carried into the outer camp are saved in the checkpoint (so +1 is visible).
  for (const p of sim.players.values()) {
    p.c.potions = 1;
    p.c.position.x = 5100;
  }
  for (const c of all) c.clear();
  env.advance(100);
  assert.ok(host.events().some((e) => e.type === "checkpoint_reached" && e.sectionId === "outer_camp"), "clients get checkpoint_reached");
  const midSnap = host.last("snapshot");
  assert.equal(parseServerMessageV2(midSnap).ok, true);
  assert.equal(midSnap.mission.checkpoint.sectionId, "outer_camp");
  assert.equal(midSnap.mission.checkpoint.soften, 0);
  // Wipe 1 at the outer camp.
  for (const p of sim.players.values()) p.c.takeDamage(null, { baseDamage: 99999, damageType: "true" }, { source_id: "test" });
  env.advance(100);
  for (const c of all) {
    const result = c.last("mission.result");
    assert.ok(result, `${c.name} receives mission.result`);
    assert.equal(parseServerMessageV2(result).ok, true);
    assert.equal(result.result, "failed");
    assert.equal(result.reason, "all_players_downed");
    assert.equal(result.checkpoint.sectionId, "outer_camp");
    assert.equal(result.checkpoint.sectionName, "The Outer Camp");
    assert.equal(result.checkpoint.sectionIndex, 4);
    assert.equal(result.checkpoint.wipes, 1);
    assert.equal(result.checkpoint.soften, 0);
    assert.equal(result.checkpoint.enemyHpPercent, 100);
    assert.equal(result.checkpoint.bonusPotions, 0);
  }
  // Retry 1: restarts at the outer camp (not the start), no soft help yet.
  const oldSim = room.sim;
  for (const c of all) c.clear();
  bob.send({ type: "mission.retry" });
  for (const c of all) {
    const restart = c.last("mission.start");
    assert.ok(restart, `${c.name} gets mission.start after retry`);
    assert.equal(parseServerMessageV2(restart).ok, true);
    assert.ok(restart.checkpoint, "mission.start carries the checkpoint restart info");
    assert.equal(restart.checkpoint.sectionId, "outer_camp");
    assert.equal(restart.checkpoint.sectionName, "The Outer Camp");
    assert.equal(restart.checkpoint.wipes, 1);
    assert.equal(restart.checkpoint.soften, 0);
    assert.equal(restart.checkpoint.enemyHpPercent, 100);
    assert.equal(restart.checkpoint.bonusPotions, 0);
    assert.deepEqual(restart.players.map((p) => p.x), [5048, 5094], "heroes respawn at the section start");
  }
  const simA = room.sim;
  assert.notEqual(simA, oldSim, "retry builds a new simulation");
  assert.equal(simA.restoredFromCheckpoint, true);
  assert.equal(simA.tick, 0);
  assert.equal(simA.checkpoint.sectionId, "outer_camp");
  assert.equal(simA.waves.find((w) => w.id === "outer_camp_1").spawned, false, "the current section replays");
  assert.equal(simA.waves.find((w) => w.id === "first_captive_2").cleared, true, "earlier sections stay cleared");
  assert.equal(simA.players.get(host.playerId).c.potions, 1);
  // Let the outer camp wave spawn, measure normal enemy HP, then wipe 2 at the same checkpoint.
  env.advance(700);
  const normalWave = simA.enemies.filter((st) => st.wave === "outer_camp_1" && st.c.alive);
  assert.ok(normalWave.length >= 3, "outer_camp_1 spawns at the checkpoint start");
  const normalHp = normalWave[0].c.stats.maxHp();
  for (const c of all) c.clear();
  for (const p of simA.players.values()) p.c.takeDamage(null, { baseDamage: 99999, damageType: "true" }, { source_id: "test" });
  env.advance(100);
  for (const c of all) {
    const result = c.last("mission.result");
    assert.ok(result, `${c.name} receives the second mission.result`);
    assert.equal(parseServerMessageV2(result).ok, true);
    assert.equal(result.result, "failed");
    assert.equal(result.checkpoint.sectionId, "outer_camp");
    assert.equal(result.checkpoint.wipes, 2);
    assert.equal(result.checkpoint.soften, 1, "two wipes at the same checkpoint soften the next retry");
    assert.equal(result.checkpoint.enemyHpPercent, 80);
    assert.equal(result.checkpoint.bonusPotions, 1);
  }
  // Retry 2: soft retry at the outer camp (-20% enemy HP, +1 potion per hero).
  for (const c of all) c.clear();
  host.send({ type: "mission.retry" });
  const softStart = host.last("mission.start");
  assert.ok(softStart.checkpoint);
  assert.equal(parseServerMessageV2(softStart).ok, true);
  assert.equal(softStart.checkpoint.wipes, 2);
  assert.equal(softStart.checkpoint.soften, 1);
  assert.equal(softStart.checkpoint.enemyHpPercent, 80);
  assert.equal(softStart.checkpoint.bonusPotions, 1);
  assert.deepEqual(softStart.players.map((p) => p.x), [5048, 5094]);
  const simB = room.sim;
  assert.equal(simB.players.get(host.playerId).c.potions, 2, "soft retry: one extra potion for Ann");
  assert.equal(simB.players.get(bob.playerId).c.potions, 2, "soft retry: one extra potion for Bob");
  env.advance(700);
  const softWave = simB.enemies.filter((st) => st.wave === "outer_camp_1" && st.c.alive);
  assert.ok(softWave.length >= 3, "outer_camp_1 spawns on the soft retry");
  assert.ok(Math.abs(softWave[0].c.stats.maxHp() / normalHp - 0.8) < 0.01, `soft retry enemy HP is 80% (${softWave[0].c.stats.maxHp()} vs ${normalHp})`);
  const softSnap = host.last("snapshot");
  assert.equal(softSnap.mission.checkpoint.soften, 1);
  assert.equal(softSnap.mission.checkpoint.enemyHpPercent, 80);
  assert.equal(softSnap.mission.checkpoint.sectionId, "outer_camp");
  // A successful mission, then REPLAY, starts a fresh mission from the start without a checkpoint.
  for (const w of simB.waves) {
    w.spawned = true;
    w.cleared = true;
  }
  for (const rec of simB.civilians.civilians) {
    rec.state = "rescued";
    rec.phase = "rewarded";
  }
  for (const c of all) c.clear();
  env.advance(100);
  for (const c of all) {
    const result = c.last("mission.result");
    assert.ok(result, `${c.name} receives the success result`);
    assert.equal(result.result, "success");
    assert.equal(result.checkpoint, undefined, "a successful result has no retry checkpoint");
  }
  for (const c of all) c.clear();
  host.send({ type: "mission.retry" });
  const fresh = host.last("mission.start");
  assert.ok(fresh, "replay after success starts a mission");
  assert.equal(fresh.checkpoint, undefined, "replay after success has no checkpoint restart info");
  assert.deepEqual(fresh.players.map((p) => p.x), [96, 142], "replay after success starts at the mission start");
  assert.equal(room.sim.restoredFromCheckpoint, false);
  assert.equal(room.checkpoint, null);
});

test("boss arrival cutscene: the fight waits for every connected player, then resumes", () => {
  const env = setup();
  const { host, guests, all } = startParty(env, ["Ann", "Bob"]);
  readyAll(all);
  for (const c of all) c.clear();
  host.send({ type: "lobby.start" });
  env.advance(120);
  const room = env.rm.rooms.values().next().value;
  const sim = room.sim;
  assert.equal(sim.bossIntroHold, null, "no hold before the boss arrives");
  // Walk both heroes to the boss trigger and let the boss wave spawn.
  for (const id of sim.playerOrder) sim.players.get(id).c.position.x = 13700;
  env.advance(200);
  const rusk = sim.enemies.find((st) => st.enemyId === "rusk");
  assert.ok(rusk, "Rusk spawns at the boss trigger");
  assert.ok(sim.bossIntroHold, "the arrival cutscene holds the fight");
  const held = host.last("snapshot");
  assert.equal(parseServerMessageV2(held).ok, true, "snapshot with bossIntro still validates");
  assert.equal(held.mission.bossIntro.active, true);
  assert.equal(held.mission.bossIntro.enemyId, rusk.id);
  assert.ok(held.mission.bossIntro.secondsLeft > 0, "the hold counts down");
  assert.equal(host.events().some((ev) => ev.type === "boss_intro_started" && ev.enemyId === rusk.id), true, "clients see boss_intro_started");
  // During the hold the whole fight is frozen: the boss and the other bandits stay put
  // and the hold clock counts down while mission time keeps moving.
  const before = sim.enemies.map((st) => ({ id: st.id, x: st.c.position.x, state: st.state, casts: st.casts }));
  const t0 = sim.time;
  env.advance(1000);
  assert.equal(sim.bossIntroHold !== null, true, "still held while nobody confirmed");
  assert.ok(sim.time > t0, "mission time advances during the hold");
  const after = sim.enemies.map((st) => ({ id: st.id, x: st.c.position.x, state: st.state, casts: st.casts }));
  assert.deepEqual(after, before, "no enemy moves or attacks during the hold");
  assert.ok(host.last("snapshot").mission.bossIntro.secondsLeft < held.mission.bossIntro.secondsLeft);
  // One confirm is not enough: the fight waits for the second player.
  host.send({ type: "mission.boss_cutscene" });
  env.advance(150);
  assert.ok(sim.bossIntroHold, "one confirm keeps the hold for the other player");
  assert.equal(guests[0].last("snapshot").mission.bossIntro.active, true);
  guests[0].send({ type: "mission.boss_cutscene" });
  env.advance(150);
  assert.equal(sim.bossIntroHold, null, "every player confirmed: the hold ends");
  for (const c of all) {
    assert.equal(c.last("snapshot").mission.bossIntro.active, false);
    assert.equal(c.events().some((ev) => ev.type === "boss_intro_finished" && ev.reason === "confirmed"), true, `${c.name} sees the hold end`);
  }
  // The fight is live again: the bandits start to move.
  env.advance(800);
  const moved = sim.enemies.some((st) => Math.abs(st.c.position.x - before.find((b) => b.id === st.id).x) > 0.5);
  assert.equal(moved, true, "enemies act again after the hold");
  // A repeated confirm without a hold is harmless.
  host.send({ type: "mission.boss_cutscene" });
  env.advance(50);
  assert.equal(sim.bossIntroHold, null);
});

test("boss arrival cutscene: the hold ends on its own after boss.cutscene.holdSeconds", () => {
  const env = setup();
  const { host, guests, all } = startParty(env, ["Ann", "Bob"]);
  readyAll(all);
  for (const c of all) c.clear();
  host.send({ type: "lobby.start" });
  env.advance(120);
  const room = env.rm.rooms.values().next().value;
  const sim = room.sim;
  for (const id of sim.playerOrder) sim.players.get(id).c.position.x = 13700;
  env.advance(200);
  assert.ok(sim.bossIntroHold, "the boss arrival holds the fight");
  assert.equal(sim.bossIntroHold.total, 45, "hold time comes from encounters.json boss.cutscene.holdSeconds");
  // Only one player confirms; the other never answers (for example a stalled client).
  host.send({ type: "mission.boss_cutscene" });
  env.advance(43000);
  assert.ok(sim.bossIntroHold, "still held before holdSeconds runs out");
  env.advance(3000);
  assert.equal(sim.bossIntroHold, null, "the hold ends by itself at holdSeconds");
  assert.equal(guests[0].events().some((ev) => ev.type === "boss_intro_finished" && ev.reason === "timeout"), true);
});

test("room codes are unique and the server stats reflect rooms and missions", () => {
  const env = setup();
  const codes = new Set();
  for (let i = 0; i < 12; i += 1) {
    const c = env.connect(`P${i}`);
    c.send({ type: "room.create" });
    codes.add(c.last("room.state").room.code);
  }
  assert.equal(codes.size, 12);
  const stats = env.rm.stats();
  assert.equal(stats.rooms, 12);
  assert.equal(stats.lobbyRooms, 12);
  assert.equal(stats.playersInRooms, 12);
  assert.equal(stats.sessions, 12);
});

// ---------------------------------------------------------------------------
// Phase 10: CPU companions and the "find a party" list
// ---------------------------------------------------------------------------

test("Phase 10 CPU companions: the host adds and removes them; seats, heroes and permissions are enforced", () => {
  const env = setup();
  const host = env.connect("Ann");
  host.send({ type: "room.create" });
  const code = host.last("room.state").room.code;
  const cpuOf = (state, id) => state.room.players.find((p) => p.id === id);

  // The server picks the next free hero: archer host -> healer, then mage, then templar.
  host.send({ type: "lobby.addCpu" });
  let state = host.last("room.state");
  assert.equal(parseServerMessageV2(state).ok, true);
  assert.equal(state.room.players.length, 2);
  assert.deepEqual(state.room.players[0], { id: host.playerId, name: "Ann", heroId: "archer", ready: false, connected: true, isHost: true, slot: 0 }, "human entries do not carry isCpu");
  assert.deepEqual(cpuOf(state, "cpu_1"), { id: "cpu_1", name: "CPU 1", heroId: "healer", ready: true, connected: true, isHost: false, slot: 1, isCpu: true });
  host.send({ type: "lobby.addCpu" });
  host.send({ type: "lobby.addCpu" });
  state = host.last("room.state");
  assert.deepEqual(state.room.players.map((p) => [p.id, p.name, p.heroId, p.slot, p.isCpu === true]), [
    [host.playerId, "Ann", "archer", 0, false],
    ["cpu_1", "CPU 1", "healer", 1, true],
    ["cpu_2", "CPU 2", "mage", 2, true],
    ["cpu_3", "CPU 3", "templar", 3, true],
  ]);
  assert.equal(parseServerMessageV2(state).ok, true);

  // Full house: no more CPU companions; the whole party counts as ready.
  host.clear();
  host.send({ type: "lobby.addCpu" });
  assert.equal(host.last("error").code, "room_full");
  assert.equal(host.of("room.state").length, 0, "a refused add sends no room.state");

  // Remove one, add another: the lowest free CPU number is reused and slots are compact.
  host.send({ type: "lobby.removeCpu", cpuId: "cpu_2" });
  state = host.last("room.state");
  assert.deepEqual(state.room.players.map((p) => [p.id, p.slot]), [[host.playerId, 0], ["cpu_1", 1], ["cpu_3", 2]]);
  host.send({ type: "lobby.addCpu", heroId: "berserker" });
  state = host.last("room.state");
  assert.deepEqual(state.room.players.map((p) => [p.id, p.heroId, p.slot]), [[host.playerId, "archer", 0], ["cpu_1", "healer", 1], ["cpu_3", "templar", 2], ["cpu_2", "berserker", 3]]);

  // Hero rules: a taken hero (host or CPU) and an unknown hero are refused; removing an unknown id fails.
  host.send({ type: "lobby.removeCpu", cpuId: "cpu_3" });
  host.clear();
  host.send({ type: "lobby.addCpu", heroId: "healer" });
  assert.equal(host.last("error").code, "hero_taken");
  host.send({ type: "lobby.addCpu", heroId: "archer" });
  assert.equal(host.last("error").code, "hero_taken");
  host.send({ type: "lobby.addCpu", heroId: "wizard" });
  assert.equal(host.last("error").code, "invalid_hero");
  host.send({ type: "lobby.removeCpu", cpuId: "cpu_9" });
  assert.equal(host.last("error").code, "bad_request");
  assert.equal(host.last("error").message, "That CPU companion is not in this party.");

  // A human guest takes the last free seat; companions then leave no room for anyone else.
  const guest = env.connect("Bob");
  guest.send({ type: "room.join", code });
  state = guest.last("room.state");
  assert.deepEqual(state.room.players.map((p) => [p.id, p.heroId, p.slot, p.isCpu === true]), [
    [host.playerId, "archer", 0, false],
    [guest.playerId, "templar", 1, false],
    ["cpu_1", "healer", 2, true],
    ["cpu_2", "berserker", 3, true],
  ]);
  const late = env.connect("Cid");
  late.clear();
  late.send({ type: "room.join", code });
  assert.equal(late.last("error").code, "room_full");

  // Only the host manages CPU companions; a guest cannot pick a hero a CPU holds.
  guest.clear();
  guest.send({ type: "lobby.addCpu" });
  assert.equal(guest.last("error").code, "not_host");
  guest.send({ type: "lobby.removeCpu", cpuId: "cpu_1" });
  assert.equal(guest.last("error").code, "not_host");
  guest.send({ type: "lobby.selectHero", heroId: "healer" });
  assert.equal(guest.last("error").code, "hero_taken");
  assert.match(guest.last("error").message, /CPU 1/);
  guest.clear();
  guest.send({ type: "lobby.selectHero", heroId: "mage" });
  assert.equal(guest.last("error"), undefined, "free heroes can still be picked");
  assert.equal(guest.last("room.state").room.players.find((p) => p.id === guest.playerId).heroId, "mage");
  const outsider = env.connect("Dee");
  outsider.clear();
  outsider.send({ type: "lobby.addCpu" });
  assert.equal(outsider.last("error").code, "not_in_room");
  outsider.send({ type: "lobby.removeCpu", cpuId: "cpu_1" });
  assert.equal(outsider.last("error").code, "not_in_room");
});

test("Phase 10 find a party: room.list shows open lobby parties with a free seat only", () => {
  const env = setup();
  const ann = env.connect("Ann");
  ann.send({ type: "room.create" });
  const code1 = ann.last("room.state").room.code;
  // Full party: host + three CPU companions (4/4).
  const ben = env.connect("Ben");
  ben.send({ type: "room.create" });
  ben.send({ type: "lobby.addCpu" });
  ben.send({ type: "lobby.addCpu" });
  ben.send({ type: "lobby.addCpu" });
  assert.equal(ben.last("room.state").room.players.length, 4);
  // Open party: two humans + one CPU companion (3/4).
  const cid = env.connect("Cid");
  cid.send({ type: "room.create" });
  const code3 = cid.last("room.state").room.code;
  const dee = env.connect("Dee");
  dee.send({ type: "room.join", code: code3 });
  cid.send({ type: "lobby.addCpu" });
  // Party in a running mission: not listed.
  const eve = env.connect("Eve");
  eve.send({ type: "room.create" });
  eve.send({ type: "lobby.ready", ready: true });
  eve.send({ type: "lobby.start" });
  // Open party of two humans (2/4).
  const fay = env.connect("Fay");
  fay.send({ type: "room.create" });
  const code5 = fay.last("room.state").room.code;
  const gus = env.connect("Gus");
  gus.send({ type: "room.join", code: code5 });
  env.advance(120);

  const lister = env.connect("Lister");
  lister.clear();
  lister.send({ type: "room.list" });
  const list = lister.last("room.list");
  assert.ok(list, "room.list answer arrives");
  assert.equal(parseServerMessageV2(list).ok, true);
  assert.deepEqual(list.rooms, [
    { code: code1, hostName: "Ann", players: 1, humans: 1, cpus: 0, maxPlayers: 4 },
    { code: code3, hostName: "Cid", players: 3, humans: 2, cpus: 1, maxPlayers: 4 },
    { code: code5, hostName: "Fay", players: 2, humans: 2, cpus: 0, maxPlayers: 4 },
  ]);

  // The list follows lobby changes: a CPU companion joins Ann's party, Dee leaves Cid's party.
  ann.send({ type: "lobby.addCpu" });
  dee.send({ type: "room.leave" });
  lister.send({ type: "room.list" });
  assert.deepEqual(lister.last("room.list").rooms, [
    { code: code1, hostName: "Ann", players: 2, humans: 1, cpus: 1, maxPlayers: 4 },
    { code: code3, hostName: "Cid", players: 2, humans: 1, cpus: 1, maxPlayers: 4 },
    { code: code5, hostName: "Fay", players: 2, humans: 2, cpus: 0, maxPlayers: 4 },
  ]);

  // Joining from the list uses the normal room.join path and gives the guest a free hero.
  const zed = env.connect("Zed");
  zed.send({ type: "room.join", code: code1 });
  const joined = zed.last("room.state");
  assert.equal(joined.room.code, code1);
  assert.deepEqual(joined.room.players.map((p) => [p.name, p.heroId, p.slot, p.isCpu === true]), [
    ["Ann", "archer", 0, false],
    ["Zed", "templar", 1, false],
    ["CPU 1", "healer", 2, true],
  ]);
  assert.equal(env.rm.stats().cpuCompanions, 5, "stats count the CPU companions in rooms");
});

test("Phase 10 CPU companions play in the mission: roster, movement, combat, wipe, and retry keeps them", () => {
  const env = setup();
  const host = env.connect("Ann");
  host.send({ type: "room.create" });
  const code = host.last("room.state").room.code;
  host.send({ type: "lobby.addCpu" });
  host.send({ type: "lobby.addCpu" });
  // The host is ready and the CPUs count as ready: the mission can start alone.
  host.send({ type: "lobby.ready", ready: true });
  host.clear();
  host.send({ type: "lobby.start" });
  const start = host.last("mission.start");
  assert.ok(start, "the mission starts with one human and two CPU companions");
  assert.equal(parseServerMessageV2(start).ok, true);
  assert.deepEqual(start.players.map((p) => [p.id, p.name, p.heroId]), [[host.playerId, "Ann", "archer"], ["cpu_1", "CPU 1", "healer"], ["cpu_2", "CPU 2", "mage"]]);
  const room = env.rm.rooms.values().next().value;
  assert.equal(room.code, code);
  assert.deepEqual(room.players, [host.playerId], "room.players stays humans-only");
  assert.equal(room.companions.size, 2, "one companion controller per CPU");
  const activeState = host.last("room.state");
  assert.equal(activeState.room.state, "active");
  assert.deepEqual(activeState.room.players.map((p) => [p.id, p.slot, p.isCpu === true]), [[host.playerId, 0, false], ["cpu_1", 1, true], ["cpu_2", 2, true]]);

  // The host sends no input: the companions wait near the host and do not arm a wave alone.
  env.advance(3000);
  let snap = host.last("snapshot");
  assert.equal(parseServerMessageV2(snap).ok, true);
  const cpu1 = snap.players.find((p) => p.id === "cpu_1");
  assert.ok(cpu1, "CPU companions are in the snapshots");
  assert.ok(cpu1.x <= 96 + 120, `CPU 1 waits near the idle host (x=${Math.round(cpu1.x)})`);
  assert.equal(snap.players.find((p) => p.id === host.playerId).x, 96, "the idle host stays at the spawn");
  assert.equal(room.sim.waves.some((w) => w.spawned), false, "no wave is armed while the host stays at the spawn");
  assert.equal(host.events().some((e) => e.type === "damage"), false, "nobody fights while the host stays at the spawn");

  // The host walks right to the first wave trigger, hopping over the trail log and the
  // barricade: the companions follow the host and fight the bandits with them.
  let seq = 0;
  for (let i = 0; i < 120 && !room.sim.waves[0].spawned; i += 1) {
    seq += 1;
    host.send(input({ seq, move: 1, jump: i % 4 === 0, aimX: 600, aimY: 300 }));
    env.advance(100);
  }
  assert.equal(room.sim.waves[0].spawned, true, "the host reached the first wave trigger");
  const hostX = room.sim.players.get(host.playerId).c.position.x;
  assert.ok(hostX >= room.sim.waves[0].triggerX, `the host crossed the trigger line (x=${Math.round(hostX)})`);
  seq += 1;
  host.send(input({ seq, move: 0, aimX: hostX, aimY: 300 }));
  env.advance(15000);
  const events = host.events();
  assert.equal(events.some((e) => e.type === "damage" && String(e.source_id ?? "").startsWith("cpu_")), true, "a CPU companion damages a bandit");
  assert.ok(room.sim.enemies.some((st) => st.c.stats.hp < st.c.stats.maxHp() || !st.c.alive), "the bandits are hurt");
  snap = host.last("snapshot");
  const hostNow = snap.players.find((p) => p.id === host.playerId).x;
  for (const cp of snap.players.filter((p) => p.id !== host.playerId)) {
    assert.ok(cp.x <= hostNow + 120, `${cp.name} stays near the host (${Math.round(cp.x)} vs host ${Math.round(hostNow)})`);
  }

  // The lobby-only CPU controls are refused while the mission runs.
  host.clear();
  host.send({ type: "lobby.addCpu" });
  assert.equal(host.last("error").code, "mission_running");
  host.send({ type: "lobby.removeCpu", cpuId: "cpu_1" });
  assert.equal(host.last("error").code, "mission_running");

  // A wipe downs every hero, companions included; the retry keeps the same party.
  for (const p of room.sim.players.values()) p.c.takeDamage(null, { baseDamage: 99999, damageType: "true" }, { source_id: "test" });
  env.advance(150);
  const result = host.last("mission.result");
  assert.ok(result, "mission.result arrives after the wipe");
  assert.equal(result.result, "failed");
  assert.equal(result.reason, "all_players_downed");
  assert.equal(result.stats.downs, 3, "the two CPU companions count as party members");
  host.clear();
  host.send({ type: "mission.retry" });
  const again = host.last("mission.start");
  assert.ok(again, "retry starts the mission again");
  assert.deepEqual(again.players.map((p) => p.id), [host.playerId, "cpu_1", "cpu_2"], "the CPU companions stay after a retry");
  assert.equal(room.companions.size, 2, "fresh companion controllers for the retry");
});

test("resume takeover: a late close of the old connection does not disconnect the resumed session", () => {
  const env = setup();
  const host = env.connect("Ann");
  host.send({ type: "room.create" });
  const code = host.last("room.state").room.code;
  const room = env.rm.rooms.get(code);

  // A reloaded page resumes the session on a new connection with the same token.
  const inbox = [];
  const resumed = env.rm.handleHello("conn_new", { send: (m) => inbox.push(m) }, { type: "hello", protocol: 2, name: "Ann", client: "test", resume: host.resumeToken });
  assert.equal(resumed.resumed, true);
  assert.equal(resumed.playerId, host.playerId);

  // The previous socket closes late: the session moved on, so this is not a disconnect.
  env.rm.handleDisconnect(host.playerId, "conn_old");
  env.advance(200);
  const session = env.rm.sessions.get(host.playerId);
  assert.equal(session.connected, true, "the resumed session stays connected");
  assert.equal(session.connectionId, "conn_new");
  assert.equal(room.players.includes(host.playerId), true, "the player stays in the room");
  assert.equal(room.hostId, host.playerId, "the host stays host");
  assert.equal(room.players.some((id) => !env.rm.sessions.get(id)?.connected), false, "nobody else was dropped");

  // Closing the connection that owns the session does count as a disconnect.
  env.rm.handleDisconnect(host.playerId, "conn_new");
  env.advance(200);
  assert.equal(session.connected, false, "the owner connection close disconnects the player");
});

test("mid-mission reload resume: the returning hero rejoins at the party's position", () => {
  const env = setup();
  const { host, guests, all, code } = startParty(env, ["Ann", "Bob"]);
  const bob = guests[0];
  const room = env.rm.rooms.get(code);
  readyAll(all);
  host.send({ type: "lobby.start" });
  env.advance(200);
  // Ann walks right for 2 s, then stops; Bob stays at the spawn.
  host.send(input({ seq: 1, move: 1, aimX: 900, aimY: 300 }));
  env.advance(2000);
  host.send(input({ seq: 2, move: 0, aimX: 900, aimY: 300 }));
  env.advance(100);
  host.clear();

  // Bob reloads the page: his socket closes, then resumes inside the 45 s grace.
  bob.close();
  env.advance(3000);
  const awaySnap = host.last("snapshot");
  assert.equal(awaySnap.players.find((p) => p.id === bob.playerId).connected, false);
  bob.clear();
  const resumed = env.connect("Bob", bob.resumeToken);
  assert.equal(resumed.helloResult.resumed, true);
  assert.equal(resumed.playerId, bob.playerId, "inside the grace window the same hero comes back");
  bob.inbox = resumed.inbox;
  const start = resumed.last("mission.start");
  assert.ok(start, "the resumed player gets mission.start for the running mission");
  assert.equal(parseServerMessageV2(start).ok, true);
  assert.equal(start.rejoined, true, "mission.start is marked as a rejoin");
  assert.equal(room.missionsStarted, 1, "the mission is not restarted");
  env.advance(200);
  const snap = resumed.of("snapshot").pop();
  assert.ok(snap, "snapshots resume for the resumed player");
  assert.equal(snap.you.playerId, bob.playerId);
  const ann = snap.players.find((p) => p.id === host.playerId);
  const bobSnap = snap.players.find((p) => p.id === bob.playerId);
  assert.ok(ann.x > 500, `Ann walked away (x=${ann.x})`);
  assert.equal(bobSnap.connected, true);
  assert.ok(Math.abs(bobSnap.x - ann.x) <= 120, `Bob rejoins next to Ann (Bob x=${bobSnap.x}, Ann x=${ann.x})`);
  assert.ok(Math.abs(bobSnap.x - ann.x) >= 15, "the returning hero stands beside the teammate, not on the same spot");
  const startBob = start.players.find((p) => p.id === bob.playerId);
  assert.ok(Math.abs(startBob.x - ann.x) <= 120, `mission.start carries the rejoin position (x=${startBob.x}, Ann x=${ann.x})`);
  const resumedEvents = resumed.of("snapshot").flatMap((s) => s.events);
  assert.ok(resumedEvents.some((e) => e.type === "player_rejoined" && e.playerId === bob.playerId), "the party is told about the rejoin");
  const hostEvents = host.of("snapshot").flatMap((s) => s.events);
  assert.ok(hostEvents.some((e) => e.type === "player_rejoined" && e.playerId === bob.playerId), "Ann sees the rejoin event too");
  assert.ok(host.of("snapshot").pop().players.find((p) => p.id === bob.playerId).connected, "Ann sees Bob connected again");
});

test("mid-mission drop-in: a player whose grace ended rejoins the running mission at the party", () => {
  const env = setup();
  const { host, guests, all, code } = startParty(env, ["Ann", "Bob"]);
  const bob = guests[0];
  const room = env.rm.rooms.get(code);
  readyAll(all);
  host.send({ type: "lobby.start" });
  env.advance(200);
  host.send(input({ seq: 1, move: 1, aimX: 900, aimY: 300 }));
  env.advance(1600);
  host.send(input({ seq: 2, move: 0, aimX: 900, aimY: 300 }));
  env.advance(100);

  // Bob stays away longer than the 45 s mission grace: the server removes his hero and session.
  bob.close();
  env.advance(46_000);
  assert.equal(room.players.length, 1, "the old hero was removed after the grace");
  assert.equal(env.rm.sessions.has(bob.playerId), false);
  assert.equal(room.missionsStarted, 1);

  // Bob comes back with a new connection and joins the running room by code (drop-in),
  // asking for the hero he had before.
  const seed = room.seed;
  host.clear();
  const back = env.connect("Bob");
  back.clear();
  back.send({ type: "room.join", code, heroId: "templar" });
  const state = back.last("room.state");
  assert.ok(state, "the rejoining player gets room.state");
  assert.equal(state.room.state, "active");
  assert.equal(state.room.players.length, 2);
  assert.equal(state.room.players.find((p) => p.id === back.playerId).heroId, "templar", "the rejoining player keeps the hero they had");
  const start = back.last("mission.start");
  assert.ok(start, "the rejoining player gets mission.start for the running mission");
  assert.equal(parseServerMessageV2(start).ok, true);
  assert.equal(start.rejoined, true);
  assert.equal(start.seed, seed, "the same running mission");
  assert.equal(room.missionsStarted, 1, "drop-in does not restart the mission");
  env.advance(250);
  const snap = back.of("snapshot").pop();
  assert.ok(snap, "snapshots reach the rejoined player");
  const ann = snap.players.find((p) => p.id === host.playerId);
  const backSnap = snap.players.find((p) => p.id === back.playerId);
  assert.equal(backSnap.heroId, "templar");
  assert.equal(backSnap.connected, true);
  assert.ok(ann.x > 400, `Ann walked away (x=${ann.x})`);
  assert.ok(Math.abs(backSnap.x - ann.x) <= 120, `Bob drops in next to Ann (Bob x=${backSnap.x}, Ann x=${ann.x})`);
  const startBack = start.players.find((p) => p.id === back.playerId);
  assert.ok(Math.abs(startBack.x - ann.x) <= 120, `mission.start carries the drop-in position (x=${startBack.x})`);
  const hostSnap = host.of("snapshot").pop();
  assert.deepEqual(hostSnap.players.map((p) => p.id).sort(), [host.playerId, back.playerId].sort(), "Ann sees the rejoined hero");
  assert.ok(host.of("snapshot").flatMap((s) => s.events).some((e) => e.type === "player_joined" && e.playerId === back.playerId), "the party is told about the drop-in");
  // The rejoined hero is playable at once.
  back.send(input({ seq: 1, move: -1, aimX: 0, aimY: 300 }));
  env.advance(250);
  const moved = back.of("snapshot").pop().players.find((p) => p.id === back.playerId);
  assert.ok(moved.x < backSnap.x - 20, `the rejoined hero moves with input (${backSnap.x} -> ${moved.x})`);
});

test("mid-mission drop-in: a CPU companion gives its seat to a returning human; a full party is refused", () => {
  const env = setup();
  const host = env.connect("Ann");
  host.send({ type: "room.create" });
  const code = host.last("room.state").room.code;
  for (let i = 0; i < 3; i += 1) host.send({ type: "lobby.addCpu" });
  host.send({ type: "lobby.ready", ready: true });
  host.send({ type: "lobby.start" });
  env.advance(200);
  const room = env.rm.rooms.get(code);
  assert.equal(room.cpus.length, 3);
  assert.equal(room.state, "active");

  // First human joins the full (1 human + 3 CPU) running mission: the last CPU gives up its seat.
  const a = env.connect("Abe");
  a.clear();
  a.send({ type: "room.join", code, heroId: "archer" });
  const aStart = a.last("mission.start");
  assert.ok(aStart, "drop-in works when CPU companions fill the seats");
  assert.equal(aStart.rejoined, true);
  assert.equal(room.cpus.length, 2, "one CPU companion gave up its seat");
  assert.equal(room.cpus.some((c) => c.id === "cpu_3"), false);
  assert.equal(room.players.includes(a.playerId), true);
  assert.equal(room.sim.players.has("cpu_3"), false, "the removed CPU left the mission");
  assert.equal(room.sim.players.has(a.playerId), true);
  assert.equal(aStart.players.find((p) => p.id === a.playerId).heroId, "templar", "a taken hero request falls back to the next free hero");

  // Two more humans join (each evicts one CPU); the last human fills the party.
  const b = env.connect("Bea");
  b.send({ type: "room.join", code });
  const c = env.connect("Cam");
  c.send({ type: "room.join", code });
  assert.equal(room.cpus.length, 0);
  assert.equal(room.players.length, 4);

  // A fifth human cannot drop into a full party of humans.
  const d = env.connect("Dee");
  d.clear();
  d.send({ type: "room.join", code });
  assert.equal(d.last("error").code, "room_full");
  assert.equal(room.players.includes(d.playerId), false);
});

test("mid-mission rejoin: a downed hero comes back downed beside the party and revive state clears; a drop-in after grace starts at full HP", () => {
  const env = setup();
  const { host, guests, all, code } = startParty(env, ["Ann", "Bob"]);
  const bob = guests[0];
  const room = env.rm.rooms.get(code);
  readyAll(all);
  host.send({ type: "lobby.start" });
  env.advance(200);
  const hostP = room.sim.players.get(host.playerId);
  const bobP = room.sim.players.get(bob.playerId);
  // Ann walks right for 2 s, away from the spawn where Bob stays.
  host.send(input({ seq: 1, move: 1, aimX: 900, aimY: 300 }));
  env.advance(2000);
  host.send(input({ seq: 2, move: 0, aimX: 900, aimY: 300 }));
  env.advance(100);
  assert.ok(hostP.c.position.x > 400, `Ann walked away (x=${hostP.c.position.x})`);
  // Bob is downed by a lethal hit.
  bobP.c.takeDamage(null, { baseDamage: 999, damageType: "true" }, { source_id: "test" });
  env.advance(100);
  assert.equal(bobP.c.downed, true, "Bob is downed");
  assert.equal(bobP.c.stats.hp, 0);
  // Ann stands beside Bob and holds Revive; Bob's connection drops mid-revive.
  hostP.c.position.x = bobP.c.position.x - 30;
  host.clear();
  bob.clear();
  host.send(input({ seq: 3, move: 0, aimX: 900, aimY: 300, revive: true }));
  env.advance(300);
  assert.equal(hostP.reviveTarget, bob.playerId, "Ann starts reviving Bob");
  assert.equal(bobP.beingRevivedBy, host.playerId);
  assert.ok(host.events().some((e) => e.type === "revive_started" && e.targetId === bob.playerId));
  bob.close();
  env.advance(150);
  assert.equal(hostP.reviveTarget, "", "the revive stops when Bob disconnects");
  assert.equal(bobP.beingRevivedBy, "");
  assert.ok(host.events().some((e) => e.type === "revive_interrupted" && e.reason === "target_lost"), "Ann is told the revive target was lost");
  assert.equal(bobP.c.downed, true, "Bob stays downed while offline");
  // Ann walks on while Bob is offline.
  host.send(input({ seq: 4, move: 1, aimX: 900, aimY: 300 }));
  env.advance(2000);
  host.send(input({ seq: 5, move: 0, aimX: 900, aimY: 300 }));
  env.advance(100);
  assert.ok(hostP.c.position.x > bobP.c.position.x + 250, `Ann moved on while Bob was offline (${bobP.c.position.x} -> ${hostP.c.position.x})`);

  // Bob resumes inside the 45 s grace: same player and hero, still downed, moved beside Ann.
  env.advance(2000);
  host.clear();
  bob.clear();
  const resumed = env.connect("Bob", bob.resumeToken);
  assert.equal(resumed.helloResult.resumed, true, "Bob resumes his old session inside the grace");
  assert.equal(resumed.playerId, bob.playerId);
  bob.inbox = resumed.inbox;
  const start = resumed.last("mission.start");
  assert.ok(start, "the resumed downed player gets mission.start for the running mission");
  assert.equal(start.rejoined, true);
  assert.equal(room.missionsStarted, 1, "the mission is not restarted");
  env.advance(200);
  const snap = resumed.of("snapshot").pop();
  assert.ok(snap, "snapshots resume for the downed player");
  const ann = snap.players.find((p) => p.id === host.playerId);
  const back = snap.players.find((p) => p.id === bob.playerId);
  assert.equal(back.connected, true);
  assert.equal(back.heroId, "templar", "the same hero comes back");
  assert.equal(back.downed, true, "the returning hero is still downed");
  assert.equal(back.hp, 0, "a downed hero comes back with 0 HP");
  assert.ok(ann.x > 500, `Ann is far from the spawn (x=${ann.x})`);
  assert.ok(Math.abs(back.x - ann.x) <= 120, `the downed hero is moved beside Ann (Bob x=${back.x}, Ann x=${ann.x})`);
  assert.equal(hostP.reviveTarget, "", "no stale revive carry-over on the reviver");
  assert.equal(bobP.beingRevivedBy, "", "no stale revive carry-over on the downed hero");
  const hostSnap = host.of("snapshot").pop();
  assert.equal(hostSnap.players.find((p) => p.id === bob.playerId).downed, true, "Ann sees Bob back and downed");
  assert.ok(host.events().some((e) => e.type === "player_rejoined" && e.playerId === bob.playerId));
  // A downed hero cannot walk away.
  const downX = bobP.c.position.x;
  resumed.send(input({ seq: 1, move: -1, aimX: 0, aimY: 300 }));
  env.advance(300);
  assert.ok(Math.abs(bobP.c.position.x - downX) < 5, "a downed hero does not move with input");

  // Bob stays offline past the 45 s grace: the downed hero is removed while the mission runs on.
  resumed.close();
  env.advance(46_000);
  assert.equal(room.players.length, 1, "the downed hero was removed after the grace");
  assert.equal(room.sim.players.has(bob.playerId), false);
  assert.equal(env.rm.sessions.has(bob.playerId), false);
  assert.equal(room.missionsStarted, 1);

  // Bob comes back as a drop-in player: a fresh hero at full HP beside Ann.
  host.clear();
  const fresh = env.connect("Bob");
  fresh.clear();
  fresh.send({ type: "room.join", code, heroId: "templar" });
  const freshStart = fresh.last("mission.start");
  assert.ok(freshStart, "drop-in joins the running mission");
  assert.equal(freshStart.rejoined, true);
  assert.equal(room.missionsStarted, 1);
  env.advance(250);
  const freshSnap = fresh.of("snapshot").pop();
  const freshBob = freshSnap.players.find((p) => p.id === fresh.playerId);
  const freshAnn = freshSnap.players.find((p) => p.id === host.playerId);
  assert.equal(freshBob.heroId, "templar");
  assert.equal(freshBob.connected, true);
  assert.equal(freshBob.downed, false, "a drop-in after the grace is not downed");
  assert.equal(freshBob.alive, true);
  assert.equal(freshBob.hp, freshBob.maxHp, "a drop-in after the grace starts at full HP");
  assert.ok(Math.abs(freshBob.x - freshAnn.x) <= 120, `the fresh hero starts beside Ann (Bob x=${freshBob.x}, Ann x=${freshAnn.x})`);
  // The fresh hero is playable at once.
  fresh.send(input({ seq: 1, move: -1, aimX: 0, aimY: 300 }));
  env.advance(250);
  const moved = fresh.of("snapshot").pop().players.find((p) => p.id === fresh.playerId);
  assert.ok(moved.x < freshBob.x - 20, `the fresh hero moves with input (${freshBob.x} -> ${moved.x})`);
});

test("boss arrival hold: a player who drops during the hold rejoins beside the party and confirms; the boss fight then starts", () => {
  const env = setup();
  const { host, guests, all, code } = startParty(env, ["Ann", "Bob"]);
  const bob = guests[0];
  const room = env.rm.rooms.get(code);
  readyAll(all);
  for (const c of all) c.clear();
  host.send({ type: "lobby.start" });
  env.advance(120);
  const sim = room.sim;
  const hostP = sim.players.get(host.playerId);
  const bobP = sim.players.get(bob.playerId);
  // Both heroes reach the boss trigger; the arrival cutscene starts and holds the fight.
  for (const id of sim.playerOrder) sim.players.get(id).c.position.x = 13700;
  env.advance(200);
  const rusk = sim.enemies.find((st) => st.enemyId === "rusk");
  assert.ok(rusk, "Rusk spawns at the boss trigger");
  assert.ok(sim.bossIntroHold, "the arrival cutscene holds the fight");
  // Ann is 450 px behind Bob when Bob's connection drops during the hold.
  hostP.c.position.x = 13250;
  bobP.c.position.x = 13700;
  env.advance(100);
  bob.close();
  env.advance(200);
  assert.equal(bobP.connected, false, "Bob is marked offline during the hold");
  assert.ok(sim.bossIntroHold, "the hold keeps waiting after Bob drops");
  assert.equal(room.missionsStarted, 1);

  // Bob resumes inside the grace, still inside the same hold.
  host.clear();
  bob.clear();
  const resumed = env.connect("Bob", bob.resumeToken);
  assert.equal(resumed.helloResult.resumed, true);
  assert.equal(resumed.playerId, bob.playerId);
  bob.inbox = resumed.inbox;
  const start = resumed.last("mission.start");
  assert.ok(start, "the resumed player gets mission.start for the running mission");
  assert.equal(start.rejoined, true);
  assert.equal(room.missionsStarted, 1, "the hold is not restarted as a new mission");
  assert.ok(sim.bossIntroHold, "the hold is still running after the resume");
  env.advance(200);
  const snap = resumed.of("snapshot").pop();
  assert.ok(snap, "snapshots resume for the player who rejoined during the hold");
  assert.equal(parseServerMessageV2(snap).ok, true, "snapshot with bossIntro still validates");
  assert.equal(snap.mission.bossIntro.active, true, "the rejoined client sees the boss arrival cutscene");
  assert.ok(snap.mission.bossIntro.secondsLeft > 0, "the hold still has time left");
  const ann = snap.players.find((p) => p.id === host.playerId);
  const bobSnap = snap.players.find((p) => p.id === bob.playerId);
  assert.equal(bobSnap.connected, true);
  assert.ok(ann.x < 13400, `Ann is 450 px behind the boss trigger (x=${ann.x})`);
  assert.ok(Math.abs(bobSnap.x - ann.x) <= 120, `Bob rejoins beside Ann during the hold (Bob x=${bobSnap.x}, Ann x=${ann.x})`);
  assert.ok(Math.abs(bobSnap.x - ann.x) >= 15, "Bob stands beside Ann, not on the same spot");
  assert.ok(host.events().some((e) => e.type === "player_rejoined" && e.playerId === bob.playerId));

  // Ann confirms; the hold still waits for Bob.
  host.send({ type: "mission.boss_cutscene" });
  env.advance(150);
  assert.ok(sim.bossIntroHold, "one confirm keeps the hold for the rejoined player");
  assert.equal(resumed.last("snapshot").mission.bossIntro.active, true);
  // Bob confirms: the hold ends for both and the boss fight is live.
  resumed.send({ type: "mission.boss_cutscene" });
  env.advance(150);
  assert.equal(sim.bossIntroHold, null, "both players confirmed: the hold ends");
  for (const c of [host, resumed]) {
    assert.equal(c.last("snapshot").mission.bossIntro.active, false);
    assert.ok(c.events().some((e) => e.type === "boss_intro_finished" && e.reason === "confirmed"), `${c.name} sees the hold end`);
  }
  const before = sim.enemies.map((st) => ({ id: st.id, x: st.c.position.x, state: st.state }));
  env.advance(800);
  const acted = sim.enemies.some((st) => {
    const b = before.find((entry) => entry.id === st.id);
    return b && (Math.abs(st.c.position.x - b.x) > 0.5 || st.state !== b.state);
  });
  assert.equal(acted, true, "enemies act again after the hold");
  assert.ok(sim.enemies.some((st) => st.enemyId === "rusk"), "the boss is still in the fight");
});
