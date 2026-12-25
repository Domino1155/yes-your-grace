import assert from "node:assert/strict";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { loadGameData } from "../server/dist/server/src/data/loader.js";
import { RoomManager } from "../server/dist/server/src/lobby/RoomManager.js";
import { parseClientMessageV2, parseServerMessageV2 } from "../server/dist/shared/protocol/v2.js";

// Phase 6 / Mission 2 / Mission 3: Next Mission architecture (server side).
// Mission 1 defines nextMissionId = mission_2_blackthorn_fortress, so a finished
// Mission 1 loads Mission 2 (online encounter m2_blackthorn_slice) once every
// connected player confirmed. Mission 2 defines nextMissionId =
// mission_3_forgotten_graveyard, so a finished Mission 2 loads Mission 3 (online
// encounter m3_graveyard_slice) the same way. Mission 3 defines nextMissionId =
// mission_4_temple_of_mirrors, so a finished Mission 3 loads Mission 4 (online
// encounter m4_mirror_slice). Mission 4 is the last mission (nextMissionId null):
// after a finished Mission 4 the server reports comingSoon (MORE MISSIONS COMING
// SOON) and never loads anything. The vote is data-driven.

const repoRoot = fileURLToPath(new URL("..", import.meta.url));
const data = loadGameData(path.join(repoRoot, "shared", "data"));
const MISSION_1 = data.missions.missions[0];

function setup() {
  let now = 1_700_000_000_000;
  const rm = new RoomManager(data, { now: () => now });
  const connect = (name) => {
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
      last(type) {
        const list = inbox.filter((m) => m.type === type);
        return list[list.length - 1];
      },
    };
    const result = rm.handleHello(`conn_${name}_${Math.random()}`, { send: (m) => inbox.push(m) }, { type: "hello", protocol: 2, name, client: "test" });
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

function startParty(env, names) {
  const host = env.connect(names[0]);
  host.send({ type: "room.create" });
  const code = host.last("room.state").room.code;
  const guests = names.slice(1).map((name) => {
    const c = env.connect(name);
    c.send({ type: "room.join", code });
    return c;
  });
  const all = [host, ...guests];
  for (const c of all) c.send({ type: "lobby.ready", ready: true });
  for (const c of all) c.clear();
  host.send({ type: "lobby.start" });
  return { host, guests, all, code };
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
  return room;
}

function assertEveryNextStatusIsValid(client) {
  for (const msg of client.of("mission.next_status")) {
    assert.equal(parseServerMessageV2(msg).ok, true, "mission.next_status passes protocol v2 validation");
  }
}

test("protocol: mission.next_confirm is a valid v2 client message and takes no extra keys", () => {
  const ok = parseClientMessageV2({ type: "mission.next_confirm" });
  assert.equal(ok.ok, true);
  assert.equal(ok.value.type, "mission.next_confirm");
  const extra = parseClientMessageV2({ type: "mission.next_confirm", force: true });
  assert.equal(extra.ok, false);
  const bad = parseClientMessageV2({ type: "mission.next_mission" });
  assert.equal(bad.ok, false);
});

test("a finished last mission (no nextMissionId in data) opens the Next Mission vote; nothing loads before every connected player confirms", () => {
  // Mission 2 is the last mission in shipped data. Pin nextMissionId null on
  // Mission 1 in memory so the party reaches the no-next-mission path from
  // the start mission; the shipped value is restored in finally.
  const savedNext = MISSION_1.nextMissionId;
  MISSION_1.nextMissionId = null;
  try {
  const env = setup();
  const { host, guests, all } = startParty(env, ["Ann", "Bob"]);
  const bob = guests[0];
  const room = winMission(env, all);
  const simAfterWin = room.sim;

  // Opening status: vote active, nobody confirmed yet, no next mission configured.
  for (const c of all) {
    const st = c.last("mission.next_status");
    assert.ok(st, `${c.name} receives the opening mission.next_status`);
    assert.equal(st.active, true);
    assert.equal(st.missionId, "mission_1_bandit_territory");
    assert.equal(st.nextMissionId, null, "Mission 1 has no next mission");
    assert.equal(st.nextMissionName, "");
    assert.deepEqual(st.confirmed, []);
    assert.equal(st.requiredCount, 2);
    assert.equal(st.allConfirmed, false);
    assert.equal(st.comingSoon, false);
    assert.equal(st.loadRequested, false);
    assert.equal(st.loadCount, 0);
    assertEveryNextStatusIsValid(c);
  }

  // First confirm: the confirmed list shows who confirmed; the vote is not done.
  for (const c of all) c.clear();
  host.send({ type: "mission.next_confirm" });
  for (const c of all) {
    const st = c.last("mission.next_status");
    assert.ok(st, `${c.name} receives the status after Ann confirmed`);
    assert.deepEqual(st.confirmed, [{ playerId: host.playerId, name: "Ann" }], "confirmed list shows Ann");
    assert.equal(st.requiredCount, 2);
    assert.equal(st.allConfirmed, false);
    assert.equal(st.comingSoon, false);
    assert.equal(st.requestedBy, host.playerId);
    assert.equal(st.duplicate, false);
    assert.equal(st.loadRequested, false);
    assert.equal(st.loadCount, 0);
    assert.equal(c.of("mission.start").length, 0, "no mission loads after 1 of 2 confirms");
    assertEveryNextStatusIsValid(c);
  }
  assert.equal(room.state, "results");
  assert.equal(room.sim, simAfterWin, "no new simulation starts after 1 of 2 confirms");
  assert.equal(room.missionId, "mission_1_bandit_territory");

  // Duplicate confirm from the same player: ignored, does not count twice.
  for (const c of all) c.clear();
  host.send({ type: "mission.next_confirm" });
  for (const c of all) {
    const st = c.last("mission.next_status");
    assert.equal(st.duplicate, true, "duplicate confirm is flagged");
    assert.deepEqual(st.confirmed, [{ playerId: host.playerId, name: "Ann" }], "duplicate does not add a second entry");
    assert.equal(st.requiredCount, 2);
    assert.equal(st.allConfirmed, false);
    assert.equal(st.loadCount, 0);
    assert.equal(c.of("mission.start").length, 0);
  }
  assert.equal(room.nextConfirm.duplicates, 1);
  assert.equal(room.nextConfirm.loadCount, 0);
  assert.equal(room.sim, simAfterWin);

  // Second player confirms: everyone confirmed, no next mission -> coming soon, no load.
  for (const c of all) c.clear();
  bob.send({ type: "mission.next_confirm" });
  for (const c of all) {
    const st = c.last("mission.next_status");
    assert.deepEqual(st.confirmed, [{ playerId: host.playerId, name: "Ann" }, { playerId: bob.playerId, name: "Bob" }], "confirmed list shows Ann and Bob");
    assert.equal(st.requiredCount, 2);
    assert.equal(st.allConfirmed, true, "all connected players confirmed");
    assert.equal(st.comingSoon, true, "no next mission -> MORE MISSIONS COMING SOON");
    assert.equal(st.nextMissionId, null);
    assert.equal(st.loadRequested, false, "coming soon never requests a load");
    assert.equal(st.loadCount, 0);
    assert.equal(st.requestedBy, bob.playerId);
    assert.equal(c.of("mission.start").length, 0, "no fake mission is loaded");
    assertEveryNextStatusIsValid(c);
  }
  assert.equal(room.state, "results");
  assert.equal(room.sim, simAfterWin, "the finished mission stays on screen");
  assert.equal(room.missionId, "mission_1_bandit_territory");
  assert.equal(room.nextConfirm.loadRequested, false);
  assert.equal(room.nextConfirm.loadCount, 0);

  // Pressing Next Mission again after coming soon: still ignored, still no load.
  for (const c of all) c.clear();
  bob.send({ type: "mission.next_confirm" });
  host.send({ type: "mission.next_confirm" });
  for (const c of all) {
    const st = c.last("mission.next_status");
    assert.equal(st.duplicate, true);
    assert.equal(st.allConfirmed, true);
    assert.equal(st.comingSoon, true);
    assert.equal(st.loadCount, 0);
    assert.equal(c.of("mission.start").length, 0);
  }
  assert.equal(room.sim, simAfterWin);

  // A player who leaves is removed from the vote; the remaining player decides alone.
  for (const c of all) c.clear();
  bob.send({ type: "mission.leave" });
  const afterLeave = host.last("mission.next_status");
  assert.ok(afterLeave, "host receives the recomputed status after Bob left");
  assert.deepEqual(afterLeave.confirmed, [{ playerId: host.playerId, name: "Ann" }], "the leaving player is removed from the confirmed list");
  assert.equal(afterLeave.requiredCount, 1);
  assert.equal(afterLeave.allConfirmed, true, "the remaining connected player has confirmed");
  assert.equal(afterLeave.comingSoon, true);
  assert.equal(afterLeave.loadCount, 0);
  assert.equal(host.of("mission.start").length, 0);
  } finally {
    MISSION_1.nextMissionId = savedNext;
  }
});

test("shipped data: Mission 1 vote loads Mission 2, Mission 2 vote loads Mission 3 (m3_graveyard_slice), Mission 3 vote loads Mission 4 (m4_mirror_slice), and Mission 4 ends in coming soon", () => {
  const env = setup();
  const { host, guests, all } = startParty(env, ["Ann", "Bob"]);
  const bob = guests[0];
  const room = winMission(env, all);
  const simAfterWin = room.sim;
  for (const c of all) {
    const st = c.last("mission.next_status");
    assert.equal(st.active, true);
    assert.equal(st.missionId, "mission_1_bandit_territory");
    assert.equal(st.nextMissionId, "mission_2_blackthorn_fortress", "Mission 1 next mission comes from missions.json");
    assert.equal(st.nextMissionName, "Blackthorn Fortress");
    assert.equal(st.comingSoon, false);
    assert.equal(st.loadCount, 0);
    assertEveryNextStatusIsValid(c);
  }
  for (const c of all) c.clear();
  host.send({ type: "mission.next_confirm" });
  for (const c of all) assert.equal(c.of("mission.start").length, 0, "no load after 1 of 2 confirms");
  bob.send({ type: "mission.next_confirm" });
  for (const c of all) {
    const st = c.last("mission.next_status");
    assert.equal(st.allConfirmed, true);
    assert.equal(st.loadRequested, true);
    assert.equal(st.loadCount, 1);
    assert.equal(st.comingSoon, false);
    const start = c.last("mission.start");
    assert.ok(start, `${c.name} receives mission.start for Mission 2`);
    assert.equal(start.missionId, "mission_2_blackthorn_fortress");
    assert.equal(start.encounterId, "m2_blackthorn_slice", "Mission 2 online encounter from mission.encounterId");
    assert.equal(start.missionName, "Blackthorn Fortress", "mission.start names Mission 2");
    assert.equal(parseServerMessageV2(start).ok, true);
    assertEveryNextStatusIsValid(c);
  }
  assert.equal(room.missionId, "mission_2_blackthorn_fortress");
  assert.equal(room.encounterId, "m2_blackthorn_slice");
  assert.equal(room.state, "active");
  assert.notEqual(room.sim, simAfterWin, "a new simulation starts for Mission 2");
  assert.equal(room.sim.missionId, "mission_2_blackthorn_fortress");
  assert.equal(room.sim.waves.length, 4, "the slice runs 4 mercenary waves");
  assert.equal(room.sim.civilians.civilians.length, 4, "the slice keeps the 4 prisoner rescues");
  // Finish Mission 2: its nextMissionId in missions.json is Mission 3.
  const room2 = winMission(env, all);
  assert.equal(room2.missionId, "mission_2_blackthorn_fortress");
  for (const c of all) {
    const st = c.last("mission.next_status");
    assert.equal(st.missionId, "mission_2_blackthorn_fortress");
    assert.equal(st.nextMissionId, "mission_3_forgotten_graveyard", "Mission 2 next mission comes from missions.json");
    assert.equal(st.nextMissionName, "The Forgotten Graveyard");
    assert.equal(st.comingSoon, false, "coming soon is reported after the party confirms");
  }
  for (const c of all) c.clear();
  host.send({ type: "mission.next_confirm" });
  for (const c of all) assert.equal(c.of("mission.start").length, 0, "no load after 1 of 2 confirms (Mission 2)");
  bob.send({ type: "mission.next_confirm" });
  for (const c of all) {
    const st = c.last("mission.next_status");
    assert.equal(st.allConfirmed, true);
    assert.equal(st.loadRequested, true);
    assert.equal(st.loadCount, 1);
    assert.equal(st.comingSoon, false);
    const start = c.last("mission.start");
    assert.ok(start, `${c.name} receives mission.start for Mission 3`);
    assert.equal(start.missionId, "mission_3_forgotten_graveyard");
    assert.equal(start.encounterId, "m3_graveyard_slice", "Mission 3 online encounter from mission.encounterId");
    assert.equal(start.missionName, "The Forgotten Graveyard", "mission.start names Mission 3");
    assert.equal(parseServerMessageV2(start).ok, true);
    assertEveryNextStatusIsValid(c);
  }
  assert.equal(room2.missionId, "mission_3_forgotten_graveyard");
  assert.equal(room2.encounterId, "m3_graveyard_slice");
  assert.equal(room2.state, "active");
  assert.equal(room2.sim.missionId, "mission_3_forgotten_graveyard");
  assert.equal(room2.sim.waves.length, 4, "the slice runs 4 undead waves");
  assert.equal(room2.sim.civilians.civilians.length, 4, "the slice keeps the 4 scholar rescues");

  // Finish Mission 3: its nextMissionId in missions.json is Mission 4.
  const room3 = winMission(env, all);
  assert.equal(room3.missionId, "mission_3_forgotten_graveyard");
  for (const c of all) {
    const st = c.last("mission.next_status");
    assert.equal(st.missionId, "mission_3_forgotten_graveyard");
    assert.equal(st.nextMissionId, "mission_4_temple_of_mirrors", "Mission 3 next mission comes from missions.json");
    assert.equal(st.nextMissionName, "The Temple of Mirrors");
    assert.equal(st.comingSoon, false, "coming soon is reported after the party confirms");
  }
  for (const c of all) c.clear();
  host.send({ type: "mission.next_confirm" });
  for (const c of all) assert.equal(c.of("mission.start").length, 0, "no load after 1 of 2 confirms (Mission 3)");
  bob.send({ type: "mission.next_confirm" });
  for (const c of all) {
    const st = c.last("mission.next_status");
    assert.equal(st.allConfirmed, true);
    assert.equal(st.loadRequested, true);
    assert.equal(st.loadCount, 1);
    assert.equal(st.comingSoon, false);
    const start = c.last("mission.start");
    assert.ok(start, `${c.name} receives mission.start for Mission 4`);
    assert.equal(start.missionId, "mission_4_temple_of_mirrors");
    assert.equal(start.encounterId, "m4_mirror_slice", "Mission 4 online encounter from mission.encounterId");
    assert.equal(start.missionName, "The Temple of Mirrors", "mission.start names Mission 4");
    assert.equal(parseServerMessageV2(start).ok, true);
    assertEveryNextStatusIsValid(c);
  }
  assert.equal(room3.missionId, "mission_4_temple_of_mirrors");
  assert.equal(room3.encounterId, "m4_mirror_slice");
  assert.equal(room3.state, "active");
  assert.equal(room3.sim.missionId, "mission_4_temple_of_mirrors");
  assert.equal(room3.sim.waves.length, 4, "the slice runs 4 gorgon waves");
  assert.equal(room3.sim.civilians.civilians.length, 4, "the slice keeps the 4 traveller rescues");

  // Finish Mission 4: the server has no further mission and reports coming soon.
  const room4 = winMission(env, all);
  assert.equal(room4.missionId, "mission_4_temple_of_mirrors");
  for (const c of all) {
    const st = c.last("mission.next_status");
    assert.equal(st.missionId, "mission_4_temple_of_mirrors");
    assert.equal(st.nextMissionId, null, "Mission 4 has no next mission");
    assert.equal(st.nextMissionName, "");
    assert.equal(st.comingSoon, false, "coming soon is reported after the party confirms");
  }
  for (const c of all) c.clear();
  host.send({ type: "mission.next_confirm" });
  bob.send({ type: "mission.next_confirm" });
  for (const c of all) {
    const st = c.last("mission.next_status");
    assert.equal(st.allConfirmed, true);
    assert.equal(st.comingSoon, true, "Mission 4 is the last mission -> MORE MISSIONS COMING SOON");
    assert.equal(st.loadRequested, false);
    assert.equal(st.loadCount, 0);
    assert.equal(c.of("mission.start").length, 0, "no mission loads after Mission 4");
    assertEveryNextStatusIsValid(c);
  }
  assert.equal(room4.state, "results");
});

test("confirm is rejected while the mission is running or after a failed result", () => {
  const env = setup();
  const { host, guests, all } = startParty(env, ["Ann", "Bob"]);
  const room = env.rm.rooms.values().next().value;

  // Mission is active: Next Mission is not available.
  host.clear();
  host.send({ type: "mission.next_confirm" });
  assert.equal(host.last("error").code, "mission_running");
  assert.equal(room.nextConfirm, null);

  // Failed result: Next Mission is only for a successful mission.
  for (const p of room.sim.players.values()) p.c.takeDamage(null, { baseDamage: 999, damageType: "true" }, { source_id: "test" });
  env.advance(100);
  for (const c of all) {
    assert.equal(c.last("mission.result").result, "failed");
    c.clear();
  }
  host.send({ type: "mission.next_confirm" });
  assert.equal(host.last("error").code, "not_ready");
  assert.equal(host.of("mission.start").length, 0);
  assert.equal(room.state, "results");
  // Retrying after a failure still works; the vote is not opened for a failed run.
  all[0].send({ type: "mission.retry" });
  for (const c of all) assert.ok(c.last("mission.start"), `${c.name} gets mission.start after retry`);
  const restarted = env.rm.rooms.values().next().value;
  assert.equal(restarted.nextConfirm, null);
});

test("next mission loads once from mission data after every connected player confirms", () => {
  const env = setup();
  const futureMission = { ...MISSION_1, id: "mission_9_test", order: 9, name: "Test Mission 2", nextMissionId: null, encounterId: "m1_forest_road_slice" };
  // In-memory mission data only (the shipped Mission 1 already points to Mission 2;
  // this synthetic target id proves the vote follows nextMissionId from data).
  data.missions.missions.push(futureMission);
  MISSION_1.nextMissionId = "mission_9_test";
  try {
    const { host, guests, all } = startParty(env, ["Ann", "Bob", "Cid"]);
    const bob = guests[0];
    const cid = guests[1];
    const room = winMission(env, all);
    const simAfterWin = room.sim;

    for (const c of all) {
      const st = c.last("mission.next_status");
      assert.equal(st.nextMissionId, "mission_9_test", "next mission comes from mission data");
      assert.equal(st.nextMissionName, "Test Mission 2");
      assert.equal(st.requiredCount, 3);
      assert.equal(st.comingSoon, false, "a configured next mission is never coming soon");
    }

    // 1 of 3.
    for (const c of all) c.clear();
    host.send({ type: "mission.next_confirm" });
    for (const c of all) {
      const st = c.last("mission.next_status");
      assert.deepEqual(st.confirmed, [{ playerId: host.playerId, name: "Ann" }]);
      assert.equal(st.allConfirmed, false);
      assert.equal(st.comingSoon, false);
      assert.equal(st.loadCount, 0);
      assert.equal(c.of("mission.start").length, 0, "no load after 1 of 3 confirms");
    }
    assert.equal(room.sim, simAfterWin);
    assert.equal(room.missionId, "mission_1_bandit_territory");

    // 2 of 3 + duplicate.
    for (const c of all) c.clear();
    bob.send({ type: "mission.next_confirm" });
    bob.send({ type: "mission.next_confirm" });
    for (const c of all) {
      const statuses = c.of("mission.next_status");
      assert.equal(statuses.length, 2);
      assert.equal(statuses[0].allConfirmed, false);
      assert.deepEqual(statuses[0].confirmed.map((x) => x.name), ["Ann", "Bob"]);
      assert.equal(statuses[1].duplicate, true, "the duplicate is flagged");
      assert.equal(statuses[1].allConfirmed, false);
      assert.equal(statuses[1].loadCount, 0);
      assert.equal(c.of("mission.start").length, 0, "no load after 2 of 3 confirms");
    }
    assert.equal(room.sim, simAfterWin);
    assert.equal(room.nextConfirm.loadCount, 0);
    assert.equal(room.nextConfirm.loadRequested, false);

    // Last player confirms: all confirmed -> exactly one load of the next mission.
    for (const c of all) c.clear();
    cid.send({ type: "mission.next_confirm" });
    for (const c of all) {
      const st = c.last("mission.next_status");
      assert.deepEqual(st.confirmed.map((x) => x.name), ["Ann", "Bob", "Cid"], "confirmed list shows all three players");
      assert.equal(st.allConfirmed, true);
      assert.equal(st.comingSoon, false);
      assert.equal(st.loadRequested, true);
      assert.equal(st.loadCount, 1, "one load request for the whole vote");
      assert.equal(st.duplicate, false);
      const start = c.last("mission.start");
      assert.ok(start, `${c.name} receives mission.start for the next mission`);
      assert.equal(start.missionId, "mission_9_test", "the loaded mission is the configured next mission");
      assert.equal(start.encounterId, "m1_forest_road_slice", "the next mission's encounter is used");
      assert.equal(start.players.length, 3);
      assert.equal(parseServerMessageV2(start).ok, true);
      assertEveryNextStatusIsValid(c);
    }
    assert.equal(room.sim !== simAfterWin, true, "a new simulation starts for the next mission");
    assert.equal(room.state, "active");
    assert.equal(room.missionId, "mission_9_test");
    assert.equal(room.encounterId, "m1_forest_road_slice");
    assert.equal(room.nextConfirm, null, "the vote is cleared once the next mission launches");
    assert.equal(room.missionsStarted, 2, "the next mission was started once");

    // Late duplicate confirms: the mission is already running -> rejected, no second load.
    for (const c of all) c.clear();
    bob.send({ type: "mission.next_confirm" });
    cid.send({ type: "mission.next_confirm" });
    assert.equal(bob.last("error").code, "mission_running");
    assert.equal(cid.last("error").code, "mission_running");
    for (const c of all) assert.equal(c.of("mission.start").length, 0, "no duplicate mission.start");
    assert.equal(room.missionsStarted, 2);
  } finally {
    MISSION_1.nextMissionId = "mission_2_blackthorn_fortress";
    data.missions.missions.pop();
  }
});
