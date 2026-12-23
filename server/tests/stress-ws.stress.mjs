import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import crypto from "node:crypto";
import path from "node:path";
import { test, before, after } from "node:test";
import { fileURLToPath } from "node:url";
import WebSocket from "ws";

// Phase 5 multiplayer stress test over the real WebSocket transport.
// The built server is started on a private port and driven by many protocol v2
// clients at once. It measures snapshot rate, inter-snapshot gaps, input
// acknowledgement lag and ping round-trip time, and checks that every player in
// a room receives the same world state for the same server tick (desync check).
// Run with: cd server && npm run test:stress

const repoRoot = fileURLToPath(new URL("../..", import.meta.url));
const serverDir = path.join(repoRoot, "server");
// The spawned server keeps its database and legacy files in a temp folder, not in the repository.
const dataDir = fs.mkdtempSync(path.join(os.tmpdir(), "yyg-ws-"));
const PORT = 41000 + Math.floor(Math.random() * 2000);
const ORIGIN = "http://localhost:3000";
const HTTP_URL = `http://127.0.0.1:${PORT}`;
const WS_URL = `ws://127.0.0.1:${PORT}/ws`;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

let child = null;
let serverStderr = "";

async function waitForHealth(timeoutMs = 8000) {
  const started = Date.now();
  while (Date.now() - started < timeoutMs) {
    try {
      const res = await fetch(`${HTTP_URL}/healthz`);
      if (res.ok) return await res.json();
    } catch {
      // not up yet
    }
    await sleep(80);
  }
  throw new Error("Server did not become healthy in time");
}

before(async () => {
  child = spawn(process.execPath, ["dist/server/src/index.js"], {
    cwd: serverDir,
    env: {
      ...process.env,
      HOST: "127.0.0.1",
      PORT: String(PORT),
      ALLOWED_ORIGINS: ORIGIN,
      POC_STATIC_DIR: "../client/build/web",
      LOG_LEVEL: "error",
      DATABASE_PATH: path.join(dataDir, "game.db"),
      BACKUP_DIR: "",
      PROFILE_STORE: path.join(dataDir, "profiles.json"),
      WEEKLY_BEST_STORE: path.join(dataDir, "weekly_best.json"),
      FEEDBACK_STORE: path.join(dataDir, "feedback.json"),
    },
    stdio: ["ignore", "pipe", "pipe"],
  });
  child.stdout.on("data", () => {});
  child.stderr.on("data", (d) => {
    serverStderr += d.toString("utf8");
  });
  await waitForHealth();
});

after(() => {
  if (child) child.kill();
  fs.rmSync(dataDir, { recursive: true, force: true });
});

// ---------------------------------------------------------------------------
// Client helpers
// ---------------------------------------------------------------------------

/** World state of a snapshot without the per-player `you` block. */
function worldHash(snap) {
  const world = {
    tick: snap.tick,
    time: snap.time,
    snapshotSeq: snap.snapshotSeq,
    mission: snap.mission,
    players: snap.players,
    enemies: snap.enemies,
    projectiles: snap.projectiles,
    areas: snap.areas,
    civilians: snap.civilians,
    containers: snap.containers,
    pickups: snap.pickups,
    waves: snap.waves,
    events: snap.events,
  };
  return crypto.createHash("sha1").update(JSON.stringify(world)).digest("hex");
}

function makeInput(seq, o) {
  return {
    type: "input",
    seq,
    move: 0,
    aimX: 300,
    aimY: 280,
    jump: false,
    primary: false,
    ability: false,
    potion: false,
    interact: false,
    revive: false,
    ...o,
  };
}

/**
 * Opens a v2 connection and completes hello. `opts.resume` resumes a session.
 * The client records snapshot timing, world hashes, ack progress, ping RTT and errors.
 */
function connectClient(name, opts = {}) {
  return new Promise((resolve, reject) => {
    const ws = new WebSocket(WS_URL, "realmbreakers.v2", { origin: ORIGIN, handshakeTimeout: 5000 });
    const state = {
      name,
      ws,
      playerId: "",
      resumeToken: "",
      welcome: null,
      lastSnap: null,
      snaps: 0,
      snapTicks: [], // { tick, rxAt, hash, ackSeq, worldHash }
      hashes: new Map(),
      gaps: [],
      lastRxAt: 0,
      pongs: [],
      errors: [],
      roomStates: [],
      missionStarts: 0,
      result: null,
      closed: false,
      worldByTick: new Map(),
    };
    let pendingPing = null;
    let seq = 0;

    ws.on("message", (data) => {
      let msg;
      try {
        msg = JSON.parse(data.toString("utf8"));
      } catch {
        state.errors.push("bad_json");
        return;
      }
      const now = Date.now();
      switch (msg.type) {
        case "welcome":
          state.welcome = msg;
          state.playerId = msg.playerId;
          state.resumeToken = msg.resumeToken;
          break;
        case "snapshot": {
          state.snaps += 1;
          if (state.lastRxAt > 0) state.gaps.push(now - state.lastRxAt);
          state.lastRxAt = now;
          state.lastSnap = msg;
          const hash = worldHash(msg);
          const tick = msg.tick;
          // Keep one hash per tick per client and flag a mismatch if the server
          // ever sends a different world for the same tick to the same client.
          const prev = state.worldByTick.get(tick);
          if (prev && prev !== hash) state.hashMismatchSameClient = (state.hashMismatchSameClient ?? 0) + 1;
          state.worldByTick.set(tick, hash);
          state.snapTicks.push({ tick, rxAt: now, ackSeq: msg.you.ackSeq });
          if (state.snapTicks.length > 4000) state.snapTicks.splice(0, 1000);
          break;
        }
        case "room.state":
          state.roomStates.push(msg.room);
          break;
        case "mission.start":
          state.missionStarts += 1;
          break;
        case "mission.result":
          state.result = msg;
          break;
        case "pong": {
          const rtt = now - (pendingPing?.sentAt ?? now);
          if (pendingPing && msg.seq === pendingPing.seq) {
            state.pongs.push(rtt);
            pendingPing = null;
          }
          break;
        }
        case "error":
          state.errors.push(`${msg.code}:${msg.requestType ?? ""}`);
          if (state.onError) state.onError(msg);
          break;
        default:
          break;
      }
    });
    ws.on("close", () => {
      state.closed = true;
    });
    ws.on("error", (err) => {
      state.errors.push(`ws:${err.message}`);
    });
    ws.on("open", () => {
      const hello = { type: "hello", protocol: 2, name, client: "stress-test" };
      if (opts.resume) hello.resume = opts.resume;
      ws.send(JSON.stringify(hello));
      const client = {
        state,
        get isOpen() {
          return ws.readyState === WebSocket.OPEN;
        },
        send(obj) {
          if (ws.readyState === WebSocket.OPEN) ws.send(JSON.stringify(obj));
        },
        input(o) {
          seq += 1;
          ws.send(JSON.stringify(makeInput(seq, o)));
        },
        get seq() {
          return seq;
        },
        resetSeq() {
          seq = 0;
        },
        ping() {
          if (ws.readyState !== WebSocket.OPEN) return;
          pendingPing = { sentAt: Date.now(), seq: (pendingPing?.seq ?? 0) + 1 };
          ws.send(JSON.stringify({ type: "ping", seq: pendingPing.seq, clientTime: pendingPing.sentAt }));
        },
        terminate() {
          ws.terminate();
        },
        close() {
          try {
            ws.close();
          } catch {
            // already closed
          }
        },
      };
      resolve(client);
    });
    ws.on("unexpected-response", (_req, res) => reject(new Error(`Upgrade failed: HTTP ${res.statusCode}`)));
  });
}

async function joinedParty(names, roomId) {
  const tag = `${roomId}`;
  const clients = [];
  for (let i = 0; i < names.length; i += 1) {
    const c = await connectClient(`${names[i]}_${tag}`);
    clients.push(c);
  }
  // Wait for welcome on all.
  const waitW = Date.now();
  while (clients.some((c) => !c.state.playerId)) {
    if (Date.now() - waitW > 4000) throw new Error("welcome timeout");
    await sleep(10);
  }
  const host = clients[0];
  host.send({ type: "room.create" });
  const waitCode = Date.now();
  while (!(host.state.roomStates.at(-1)?.code)) {
    if (Date.now() - waitCode > 4000) throw new Error("room code timeout");
    await sleep(10);
  }
  const code = host.state.roomStates.at(-1).code;
  for (const c of clients.slice(1)) {
    c.send({ type: "room.join", code });
  }
  const waitJoin = Date.now();
  while (!clients.every((c) => c.state.roomStates.at(-1)?.players?.length === names.length)) {
    if (Date.now() - waitJoin > 5000) throw new Error("join timeout");
    await sleep(10);
  }
  for (const c of clients) c.send({ type: "lobby.ready", ready: true });
  const waitReady = Date.now();
  while (!host.state.roomStates.at(-1)?.players?.every((p) => p.ready)) {
    if (Date.now() - waitReady > 5000) throw new Error("ready timeout");
    await sleep(10);
  }
  host.send({ type: "lobby.start" });
  const waitStart = Date.now();
  while (clients.some((c) => c.state.missionStarts === 0)) {
    if (Date.now() - waitStart > 5000) throw new Error("mission.start timeout");
    await sleep(10);
  }
  return { clients, code, host };
}

function percentile(values, p) {
  if (values.length === 0) return 0;
  const sorted = [...values].sort((a, b) => a - b);
  const idx = Math.min(sorted.length - 1, Math.max(0, Math.ceil((p / 100) * sorted.length) - 1));
  return sorted[idx];
}

function round(v, digits = 2) {
  const f = 10 ** digits;
  return Math.round(v * f) / f;
}

/**
 * Drives one client with a deterministic input pattern: walk right until near
 * the wave trigger, then hold and fight: Primary held in alternate windows,
 * a jump every ~2 s and an ability press every ~4 s.
 */
function driveClient(client, t, opts = {}) {
  const me = client.state.lastSnap?.players?.find((p) => p.id === client.state.playerId);
  const x = me ? me.x : 96;
  let move = 0;
  let jump = false;
  let ability = false;
  let primary = false;
  if (!opts.standStill) {
    if (x < 1500) move = 1;
    else if (x > 1650) move = -1;
    else move = (Math.floor(t / 500) % 2 === 0) ? 1 : -1;
    jump = t % 2000 < 40;
    ability = t % 4000 < 40;
    primary = (Math.floor(t / 1500) % 2) === 0;
  }
  client.input({
    move,
    jump,
    primary,
    ability,
    aimX: Math.round(x + 160),
    aimY: 282,
  });
}

/** Collects per-client timing metrics from a measurement window. */
function summarizeWindow(clients, windowStartMs) {
  const out = {
    clients: clients.length,
    snapshotRate: {},
    gapP95Ms: {},
    gapMaxMs: {},
    ackLag: {},
    rttAvgMs: {},
    rttP95Ms: {},
    missingAck: 0,
    snapsTotal: 0,
  };
  for (const c of clients) {
    const s = c.state;
    const elapsed = Math.max(1, (Date.now() - windowStartMs) / 1000);
    // Use snapshots received since `windowStartMs` when timestamps are available.
    const snaps = s.snaps;
    const rate = snaps / elapsed;
    out.snapshotRate[s.name] = round(rate, 1);
    const gaps = s.gaps.filter((g) => g < 3000);
    out.gapP95Ms[s.name] = percentile(gaps, 95);
    out.gapMaxMs[s.name] = gaps.length ? Math.max(...gaps) : 0;
    out.ackLag[s.name] = c.seq - (s.lastSnap?.you?.ackSeq ?? 0);
    if (out.ackLag[s.name] > 15) out.missingAck += 1;
    out.rttAvgMs[s.name] = s.pongs.length ? round(s.pongs.reduce((a, b) => a + b, 0) / s.pongs.length, 2) : null;
    out.rttP95Ms[s.name] = percentile(s.pongs, 95);
    out.snapsTotal += snaps;
  }
  return out;
}

function resetMetrics(clients) {
  for (const c of clients) {
    c.state.snaps = 0;
    c.state.gaps = [];
    c.state.pongs = [];
    c.state.lastRxAt = 0;
    c.state.worldByTick.clear();
    c.state.snapTicks = [];
    c.state.hashMismatchSameClient = 0;
  }
}

/** Compares the world hash of every tick shared by two or more clients of a room. */
function crossClientDesync(clients) {
  const byTick = new Map(); // tick -> [{ name, hash }]
  for (const c of clients) {
    for (const [tick, hash] of c.state.worldByTick) {
      if (!byTick.has(tick)) byTick.set(tick, []);
      byTick.get(tick).push({ name: c.state.name, hash });
    }
  }
  let comparedTicks = 0;
  let mismatchedTicks = 0;
  const examples = [];
  for (const [tick, entries] of byTick) {
    if (entries.length < 2) continue;
    comparedTicks += 1;
    const first = entries[0].hash;
    if (entries.some((e) => e.hash !== first)) {
      mismatchedTicks += 1;
      if (examples.length < 3) examples.push({ tick, entries: entries.map((e) => e.name) });
    }
  }
  return { comparedTicks, mismatchedTicks, examples };
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

test("stress: 24 players in 6 rooms play together without desync, stalls or errors", async () => {
  const ROOMS = 6;
  const PLAYERS = 4;
  const PLAY_MS = 12000;
  const rooms = [];
  for (let r = 0; r < ROOMS; r += 1) {
    rooms.push(await joinedParty(["Ann", "Bob", "Cara", "Dan"], `R${r}`));
  }
  const all = rooms.flatMap((r) => r.clients);
  const healthAtStart = await waitForHealth();
  assert.equal(healthAtStart.multiplayer.activeMissions, ROOMS, "all rooms are running missions");

  // Drive every client at ~30 Hz and measure for PLAY_MS.
  let running = true;
  const startWall = Date.now();
  const timers = [];
  for (const room of rooms) {
    const timer = setInterval(() => {
      const t = Date.now() - startWall;
      for (const c of room.clients) {
        if (c.isOpen) driveClient(c, t);
      }
    }, 33);
    timers.push(timer);
  }
  const pingTimer = setInterval(() => {
    for (const c of all) c.ping();
  }, 1000);
  for (const c of all) c.ping();

  // Let the measurement begin after a short warm-up so timers are steady.
  await sleep(800);
  resetMetrics(all);
  const windowStart = Date.now();
  await sleep(PLAY_MS);
  running = false;
  clearInterval(pingTimer);
  for (const t of timers) clearInterval(t);
  void running;

  const summary = summarizeWindow(all, windowStart);
  const health = await waitForHealth();

  // Desync check inside each room.
  let comparedTicks = 0;
  let mismatchedTicks = 0;
  const examples = [];
  let sameClientMismatch = 0;
  let errorCount = 0;
  for (const room of rooms) {
    const d = crossClientDesync(room.clients);
    comparedTicks += d.comparedTicks;
    mismatchedTicks += d.mismatchedTicks;
    examples.push(...d.examples);
    for (const c of room.clients) {
      sameClientMismatch += c.state.hashMismatchSameClient ?? 0;
      errorCount += c.state.errors.length;
    }
  }

  // Movement was applied by the server: most heroes left the spawn area.
  const movedHeroes = all.filter((c) => {
    const me = c.state.lastSnap?.players?.find((p) => p.id === c.state.playerId);
    return me && me.x > 300;
  }).length;

  // Enemies were spawned by at least one room (wave trigger at x >= 1620
  // needs ~6.5 s of walking, so allow rooms that did not reach it).
  const roomsWithEnemies = rooms.filter((r) => (r.clients[0].state.lastSnap?.mission?.wavesCleared ?? 0) > 0 || (r.clients[0].state.lastSnap?.enemies?.length ?? 0) > 0).length;

  const rates = Object.values(summary.snapshotRate);
  const p95 = Object.values(summary.gapP95Ms);
  const maxGap = Math.max(...Object.values(summary.gapMaxMs));
  const rttP95 = Math.max(...Object.values(summary.rttP95Ms).filter((v) => v !== null), 0);
  const metrics = {
    scenario: "load",
    rooms: ROOMS,
    players: all.length,
    playSeconds: PLAY_MS / 1000,
    snapshotRateMin: Math.min(...rates),
    snapshotRateAvg: round(rates.reduce((a, b) => a + b, 0) / rates.length, 2),
    snapshotRateMax: Math.max(...rates),
    gapP95MsMax: Math.max(...p95),
    gapMaxMs: maxGap,
    rttP95MsMax: rttP95,
    ackLagMax: Math.max(...Object.values(summary.ackLag)),
    missingAckClients: summary.missingAck,
    desyncComparedTicks: comparedTicks,
    desyncMismatchedTicks: mismatchedTicks,
    desyncSameClientMismatch: sameClientMismatch,
    clientErrors: errorCount,
    movedHeroes,
    roomsWithEnemies,
    serverActiveMissions: health.multiplayer.activeMissions,
    serverPlayersInRooms: health.multiplayer.playersInRooms,
    serverRooms: health.multiplayer.rooms,
    serverStderrBytes: serverStderr.length,
  };
  console.log("METRICS " + JSON.stringify(metrics));
  assert.equal(mismatchedTicks, 0, `world state differs between clients for the same tick: ${JSON.stringify(examples)}`);
  assert.equal(sameClientMismatch, 0, "same tick delivered with different world state");
  assert.equal(errorCount, 0, "clients received protocol errors");
  assert.ok(Math.min(...rates) >= 12, `snapshot rate below 12/s on a client: ${JSON.stringify(summary.snapshotRate)}`);
  assert.ok(Math.max(...p95) <= 250, `p95 snapshot gap above 250 ms: ${JSON.stringify(summary.gapP95Ms)}`);
  assert.ok(maxGap <= 1500, `max snapshot gap above 1500 ms: ${JSON.stringify(summary.gapMaxMs)}`);
  assert.equal(summary.missingAck, 0, `ack lag above 15 on some client: ${JSON.stringify(summary.ackLag)}`);
  assert.ok(rttP95 <= 200, `p95 ping RTT above 200 ms under load: ${rttP95}`);
  assert.ok(movedHeroes >= all.length - 1, `heroes moved: ${movedHeroes}/${all.length}`);
  assert.equal(health.multiplayer.activeMissions, ROOMS);
  assert.equal(serverStderr.length, 0, `server wrote to stderr: ${serverStderr.slice(0, 300)}`);

  // Everyone leaves; rooms are cleaned up.
  for (const room of rooms) {
    for (const c of room.clients) {
      c.send({ type: "room.leave" });
      await sleep(5);
    }
    for (const c of room.clients) c.close();
  }
  await sleep(400);
  const healthAfter = await waitForHealth();
  assert.equal(healthAfter.multiplayer.rooms, 0, "all rooms closed after leave");
  assert.equal(healthAfter.multiplayer.playersInRooms, 0, "no players left in rooms");
});

test("stress: abrupt disconnects, reconnects and host loss keep every mission consistent", async () => {
  const ROOMS = 3;
  const rooms = [];
  for (let r = 0; r < ROOMS; r += 1) rooms.push(await joinedParty(["Ann", "Bob", "Cara", "Dan"], `C${r}`));
  const all = rooms.flatMap((r) => r.clients);

  // Drive inputs for all rooms in the background.
  const startWall = Date.now();
  const timers = [];
  for (const room of rooms) {
    timers.push(
      setInterval(() => {
        const t = Date.now() - startWall;
        for (const c of room.clients) if (c.isOpen) driveClient(c, t);
      }, 33),
    );
  }
  const stopDriving = () => {
    for (const t of timers) clearInterval(t);
  };
  const metrics = { scenario: "chaos", reconnects: [], hostMigrations: 0, disconnectedWithoutReconnect: 0 };

  try {
    await sleep(1200);
    resetMetrics(all);

    // 1. Abrupt drop of one player in every room, then resume 1.2 s later.
    for (const room of rooms) {
      const victim = room.clients[2];
      const oldId = victim.state.playerId;
      victim.terminate();
      const others = room.clients.filter((c) => c !== victim);
      const sawDisc = await waitAny(
        others.map((c) => () => c.state.lastSnap?.players?.some((p) => p.id === oldId && p.connected === false)),
        2000,
      );
      assert.ok(sawDisc, "other clients see the player as disconnected");
      await sleep(1200);
      const again = await connectClient(victim.state.name, { resume: victim.state.resumeToken });
      await waitFor(() => again.state.playerId !== "", 3000);
      assert.equal(again.state.playerId, oldId, "resume keeps the same player id");
      assert.match(again.state.welcome.message, /Reconnected/, "welcome reports the reconnected session");
      assert.ok(again.state.missionStarts >= 1, "resumed client receives mission.start again");
      const back = await waitAny(
        [() => again.state.lastSnap?.players?.some((p) => p.id === oldId && p.connected === true)],
        3000,
      );
      assert.ok(back, "reconnected player is flagged connected again");
      const snapsBefore = again.state.snaps;
      await sleep(1000);
      const resumedSnaps = again.state.snaps - snapsBefore;
      // The resumed stream restarts at seq 1 and must be accepted at once.
      again.input({ move: 1, aimX: 400, aimY: 282 });
      await sleep(500);
      const meAfter = again.state.lastSnap?.players?.find((p) => p.id === oldId);
      const meBefore = others[0].state.lastSnap?.players?.find((p) => p.id === oldId);
      assert.ok(meAfter && meBefore, "hero present after reconnect");
      assert.ok(again.state.lastSnap.you.ackSeq >= 1, "server accepted inputs from the new stream");
      // Replace the victim reference so later drives keep working.
      room.clients[2] = again;
      metrics.reconnects.push({ name: victim.state.name, snapsInFirstSecond: resumedSnaps, ackSeq: again.state.lastSnap.you.ackSeq });
    }

    // 2. Host loss in room 1: host migrates to a connected player, then the old host resumes.
    {
      const room = rooms[1];
      const host = room.clients[0];
      const oldHostId = host.state.playerId;
      host.terminate();
      const migrated = await waitAny(
        room.clients.slice(1).map((c) => () => {
          const st = c.state.roomStates.at(-1);
          return st && st.hostId !== oldHostId && st.players?.some((p) => p.id === oldHostId && p.connected === false);
        }),
        3000,
      );
      assert.ok(migrated, "host role migrated after the host dropped");
      metrics.hostMigrations += 1;
      const newHostId = room.clients[1].state.roomStates.at(-1).hostId;
      assert.equal(newHostId, room.clients[1].state.playerId, "host moved to the next connected player");
      await sleep(600);
      const hostAgain = await connectClient(host.state.name, { resume: host.state.resumeToken });
      await waitFor(() => hostAgain.state.playerId !== "", 3000);
      assert.equal(hostAgain.state.playerId, oldHostId, "old host resumes with the same player id");
      await waitFor(() => hostAgain.state.lastSnap !== null, 3000);
      room.clients[0] = hostAgain;
      metrics.oldHostReturnedAsGuest = hostAgain.state.lastSnap.you.playerId !== room.clients[1].state.playerId;
    }

    // 3. Room 2: a player drops and never comes back; the others keep playing.
    {
      const room = rooms[2];
      const gone = room.clients[3];
      gone.terminate();
      const flagged = await waitAny(
        room.clients.slice(0, 3).map((c) => () => c.state.lastSnap?.players?.some((p) => p.id === gone.state.playerId && p.connected === false)),
        2000,
      );
      assert.ok(flagged, "dropped player is flagged disconnected in snapshots");
      metrics.disconnectedWithoutReconnect += 1;
      room.clients = room.clients.slice(0, 3);
    }

    // Remaining players keep receiving consistent snapshots.
    resetMetrics(rooms.flatMap((r) => r.clients));
    await sleep(2500);
    const survivors = rooms.flatMap((r) => r.clients);
    const summary = summarizeWindow(survivors, Date.now() - 2500);
    let comparedTicks = 0;
    let mismatchedTicks = 0;
    for (const room of rooms) {
      const d = crossClientDesync(room.clients);
      comparedTicks += d.comparedTicks;
      mismatchedTicks += d.mismatchedTicks;
    }
    const errorCount = survivors.reduce((n, c) => n + c.state.errors.length, 0);
    const rates = Object.values(summary.snapshotRate);
    metrics.snapshotRateMinAfterChaos = Math.min(...rates);
    metrics.gapP95MsMaxAfterChaos = Math.max(...Object.values(summary.gapP95Ms));
    metrics.desyncComparedTicks = comparedTicks;
    metrics.desyncMismatchedTicks = mismatchedTicks;
    metrics.clientErrors = errorCount;
    console.log("METRICS " + JSON.stringify(metrics));
    assert.equal(mismatchedTicks, 0, "world state stays identical across clients after the chaos");
    assert.equal(errorCount, 0, `clients received errors: ${JSON.stringify(survivors.map((c) => c.state.errors).flat().slice(0, 5))}`);
    assert.ok(Math.min(...rates) >= 12, `snapshot rate after chaos too low: ${JSON.stringify(summary.snapshotRate)}`);
    assert.ok(metrics.gapP95MsMaxAfterChaos <= 250, `p95 snapshot gap after chaos too high: ${metrics.gapP95MsMaxAfterChaos}`);
    assert.ok(metrics.reconnects.every((r) => r.snapsInFirstSecond >= 8 && r.ackSeq >= 1), "resumed clients receive snapshots and their inputs are accepted");
  } finally {
    stopDriving();
  }

  // Clean up: everyone still connected leaves; health returns to zero rooms.
  for (const room of rooms) {
    for (const c of room.clients) {
      if (c.isOpen) c.send({ type: "room.leave" });
    }
  }
  await sleep(300);
  for (const room of rooms) {
    for (const c of room.clients) c.close();
  }
  await sleep(400);
  const healthAfter = await waitForHealth();
  console.log("METRICS " + JSON.stringify({ scenario: "chaos-cleanup", rooms: healthAfter.multiplayer.rooms, playersInRooms: healthAfter.multiplayer.playersInRooms }));
  // Room 2 still holds the one player who dropped and never reconnected: by design the slot
  // stays reserved during the reconnect grace window, so only that room remains.
  assert.equal(healthAfter.multiplayer.rooms, 1, "only the room with a disconnected player inside the grace window remains");
  assert.equal(healthAfter.multiplayer.playersInRooms, 1, "the disconnected player keeps its slot during the grace window");
  assert.equal(serverStderr.length, 0, `server wrote to stderr: ${serverStderr.slice(0, 300)}`);
});

// ---------------------------------------------------------------------------
// Small polling helpers
// ---------------------------------------------------------------------------

async function waitFor(predicate, timeoutMs) {
  const started = Date.now();
  while (Date.now() - started < timeoutMs) {
    if (predicate()) return true;
    await sleep(15);
  }
  return false;
}

async function waitAny(predicates, timeoutMs) {
  const started = Date.now();
  while (Date.now() - started < timeoutMs) {
    if (predicates.some((p) => p())) return true;
    await sleep(15);
  }
  return false;
}
