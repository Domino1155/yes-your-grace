import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { test, before, after } from "node:test";
import { fileURLToPath } from "node:url";
import WebSocket from "ws";

// End-to-end check over the real WebSocket transport: the built server process
// is started on a private port and driven by ws clients speaking protocol v2
// (multiplayer) and v1 (Phase 0 proof) on the same /ws endpoint.

const repoRoot = fileURLToPath(new URL("../..", import.meta.url));
const serverDir = path.join(repoRoot, "server");
// The spawned server keeps its database and legacy files in a temp folder, not in the repository.
const dataDir = fs.mkdtempSync(path.join(os.tmpdir(), "yyg-ws-"));
const PORT = 39000 + Math.floor(Math.random() * 2000);
const ORIGIN = "http://localhost:3000";
const HTTP_URL = `http://127.0.0.1:${PORT}`;
const WS_URL = `ws://127.0.0.1:${PORT}/ws`;

let child = null;

async function waitForHealth(timeoutMs = 8000) {
  const started = Date.now();
  while (Date.now() - started < timeoutMs) {
    try {
      const res = await fetch(`${HTTP_URL}/healthz`);
      if (res.ok) return await res.json();
    } catch {
      // not up yet
    }
    await new Promise((r) => setTimeout(r, 100));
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
  child.stderr.on("data", () => {});
  await waitForHealth();
});

after(() => {
  if (child) child.kill();
  fs.rmSync(dataDir, { recursive: true, force: true });
});

function connectV2(name) {
  return new Promise((resolve, reject) => {
    const ws = new WebSocket(WS_URL, "realmbreakers.v2", { origin: ORIGIN, handshakeTimeout: 4000 });
    const inbox = [];
    const waiters = [];
    const client = {
      ws,
      inbox,
      playerId: "",
      resumeToken: "",
      send(msg) {
        ws.send(JSON.stringify(msg));
      },
      of(type) {
        return inbox.filter((m) => m.type === type);
      },
      events() {
        return inbox.filter((m) => m.type === "snapshot").flatMap((m) => m.events);
      },
      waitFor(predicate, timeoutMs = 4000) {
        const safe = (m) => {
          try {
            return Boolean(predicate(m));
          } catch {
            return false;
          }
        };
        const found = inbox.find(safe);
        if (found) return Promise.resolve(found);
        return new Promise((res, rej) => {
          const timer = setTimeout(() => {
            const i = waiters.indexOf(entry);
            if (i >= 0) waiters.splice(i, 1);
            rej(new Error(`Timed out waiting for message (${name}); inbox: ${inbox.map((m) => m.type).join(",")}`));
          }, timeoutMs);
          const entry = {
            predicate: safe,
            resolve: (m) => {
              clearTimeout(timer);
              res(m);
            },
          };
          waiters.push(entry);
        });
      },
      close() {
        ws.close();
      },
    };
    ws.on("message", (data) => {
      const msg = JSON.parse(data.toString("utf8"));
      const i = waiters.findIndex((w) => w.predicate(msg));
      if (i >= 0) {
        const [w] = waiters.splice(i, 1);
        inbox.push(msg);
        w.resolve(msg);
      } else {
        inbox.push(msg);
      }
    });
    ws.on("error", reject);
    ws.on("open", () => resolve(client));
  });
}

async function helloV2(name, resume) {
  const client = await connectV2(name);
  const msg = { type: "hello", protocol: 2, name, client: "ws-test" };
  if (resume) msg.resume = resume;
  client.send(msg);
  const welcome = await client.waitFor((m) => m.type === "welcome");
  client.playerId = welcome.playerId;
  client.resumeToken = welcome.resumeToken;
  client.welcome = welcome;
  return client;
}

const baseInput = { type: "input", seq: 1, move: 0, aimX: 0, aimY: 300, jump: false, primary: false, ability: false, potion: false, interact: false, revive: false };
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

test("healthz reports the Phase 5 server and both protocol versions", async () => {
  const health = await waitForHealth();
  assert.equal(health.ok, true);
  assert.equal(health.protocolVersion, 1);
  assert.equal(health.protocolVersionV2, 2);
  assert.equal(health.wsSubprotocol, "realmbreakers.v1");
  assert.equal(health.wsSubprotocolV2, "realmbreakers.v2");
  assert.equal(health.wsPath, "/ws");
  assert.equal(health.multiplayer.rooms, 0);
});

test("protocol v1 (Phase 0 proof) still negotiates on /ws", async () => {
  const ws = new WebSocket(WS_URL, "realmbreakers.v1", { origin: ORIGIN });
  const messages = [];
  ws.on("message", (d) => messages.push(JSON.parse(d.toString("utf8"))));
  await new Promise((resolve, reject) => {
    ws.on("open", resolve);
    ws.on("error", reject);
  });
  assert.equal(ws.protocol, "realmbreakers.v1");
  ws.send(JSON.stringify({ type: "hello", protocol: 1, name: "Proof", client: "ws-test" }));
  await sleep(150);
  const welcome = messages.find((m) => m.type === "welcome");
  assert.ok(welcome);
  assert.equal(welcome.protocol, 1);
  assert.equal(welcome.subprotocol, "realmbreakers.v1");
  ws.send(JSON.stringify({ type: "ping", seq: 1, clientTime: 5 }));
  await sleep(150);
  const pong = messages.find((m) => m.type === "pong");
  assert.ok(pong);
  assert.equal(pong.seq, 1);
  ws.close();
});

test("two players create/join a party, play the same mission and reconnect over real WebSockets", async () => {
  const ann = await helloV2("Ann");
  const bob = await helloV2("Bob");
  assert.equal(ann.ws.protocol, "realmbreakers.v2");
  assert.equal(ann.welcome.protocol, 2);
  assert.equal(ann.welcome.server.mode, "multiplayer");
  assert.equal(ann.welcome.server.maxPartySize, 4);
  assert.notEqual(ann.playerId, bob.playerId);

  // Invalid room code is a graceful error, not a disconnect.
  bob.send({ type: "room.join", code: "ZZZZZZ" });
  const notFound = await bob.waitFor((m) => m.type === "error" && m.code === "room_not_found");
  assert.ok(notFound.message.includes("ZZZZZZ"));
  assert.equal(bob.ws.readyState, WebSocket.OPEN);

  // Create + join.
  ann.send({ type: "room.create" });
  const annState = await ann.waitFor((m) => m.type === "room.state");
  const code = annState.room.code;
  bob.send({ type: "room.join", code });
  const joined = await bob.waitFor((m) => m.type === "room.state" && m.room.players.length === 2);
  assert.equal(joined.room.hostId, ann.playerId);
  assert.deepEqual(joined.room.players.map((p) => p.name), ["Ann", "Bob"]);
  assert.equal(joined.room.players[1].heroId, "templar");

  // Bob picks a different hero; both ready up; only the host can start.
  bob.send({ type: "lobby.selectHero", heroId: "mage" });
  await ann.waitFor((m) => m.type === "room.state" && m.room.players[1].heroId === "mage");
  bob.send({ type: "lobby.start" });
  await bob.waitFor((m) => m.type === "error" && m.code === "not_host");
  ann.send({ type: "lobby.ready", ready: true });
  bob.send({ type: "lobby.ready", ready: true });
  await ann.waitFor((m) => m.type === "room.state" && m.room.players.every((p) => p.ready));
  ann.send({ type: "lobby.start" });
  const startAnn = await ann.waitFor((m) => m.type === "mission.start");
  const startBob = await bob.waitFor((m) => m.type === "mission.start");
  assert.equal(startAnn.seed, startBob.seed);
  assert.equal(startAnn.width, 14800);
  assert.equal(startAnn.encounterId, "m1_bandit_territory");
  assert.equal(startAnn.reviveHoldSeconds, 10);
  assert.equal(startAnn.missionId, "mission_1_bandit_territory");
  assert.deepEqual(startAnn.players.map((p) => [p.name, p.heroId]), [["Ann", "archer"], ["Bob", "mage"]]);

  // Ann walks right: the server moves her hero and both clients see it in snapshots.
  ann.send({ ...baseInput, seq: 1, move: 1, aimX: 500, aimY: 300 });
  await sleep(500);
  const annSnap = ann.of("snapshot").pop();
  const bobSnap = bob.of("snapshot").pop();
  assert.ok(annSnap && bobSnap);
  assert.ok(annSnap.tick > 8, `server ticked (tick ${annSnap?.tick})`);
  assert.equal(annSnap.you.playerId, ann.playerId);
  assert.equal(bobSnap.you.playerId, bob.playerId);
  assert.equal(annSnap.you.ackSeq, 1);
  const annOnBob = bobSnap.players.find((p) => p.name === "Ann");
  assert.ok(annOnBob.x > 170 && annOnBob.x < 240, `Ann walked ~125 px in 0.5 s (x=${annOnBob.x})`);
  assert.equal(annOnBob.facing, 1);
  // Fire an arrow: the cast and projectile are broadcast as sequenced events.
  ann.send({ ...baseInput, seq: 2, move: 0, aimX: 700, aimY: 300, primary: true });
  await sleep(250);
  const fired = ann.events().find((e) => e.type === "cast_completed" && e.ability_id === "longbow_shot");
  assert.ok(fired, "longbow_shot cast completed");
  assert.ok(bob.events().some((e) => e.type === "projectile_spawned" && e.owner_id === ann.playerId));
  const seqs = ann.of("snapshot").flatMap((s) => s.events.map((e) => e.seq));
  assert.ok(seqs.every((v, i) => i === 0 || v > seqs[i - 1]), "event sequence numbers increase");

  // Bob's connection drops: Ann's snapshots flag the hero disconnected; Bob reconnects with his token.
  bob.close();
  await sleep(300);
  const flagged = await ann.waitFor((m) => m.type === "snapshot" && m.players.some((p) => p.name === "Bob" && p.connected === false));
  assert.ok(flagged);
  assert.ok(ann.events().some((e) => e.type === "player_disconnected" && e.playerId === bob.playerId));
  const bobAgain = await helloV2("Bob", bob.resumeToken);
  assert.equal(bobAgain.playerId, bob.playerId, "resume keeps the same player id");
  assert.ok(bobAgain.welcome.message.includes("Reconnected"));
  const resumedState = await bobAgain.waitFor((m) => m.type === "room.state");
  assert.equal(resumedState.room.state, "active");
  const resumedStart = await bobAgain.waitFor((m) => m.type === "mission.start");
  assert.equal(resumedStart.seed, startAnn.seed);
  await sleep(300);
  const bobBack = await bobAgain.waitFor((m) => m.type === "snapshot" && m.players.some((p) => p.name === "Bob" && p.connected === true));
  assert.equal(bobBack.you.playerId, bob.playerId);
  // Bob can act again: he moves left.
  bobAgain.send({ ...baseInput, seq: 1, move: -1, aimX: 0, aimY: 300 });
  await sleep(300);
  const bobMoved = bobAgain.of("snapshot").pop().players.find((p) => p.name === "Bob");
  assert.ok(bobMoved.x < 140, `Bob moves after reconnecting (x=${bobMoved.x})`);

  // Leave: room closes cleanly and both sessions stay usable.
  ann.send({ type: "room.leave" });
  await ann.waitFor((m) => m.type === "room.closed" && m.reason === "left");
  await bobAgain.waitFor((m) => m.type === "room.state" && m.room.players.length === 1);
  bobAgain.send({ type: "room.leave" });
  await bobAgain.waitFor((m) => m.type === "room.closed");
  ann.close();
  bobAgain.close();
});

test("a four-player party is formed and the fifth player is rejected as room_full", async () => {
  const names = ["P1", "P2", "P3", "P4"];
  const clients = [];
  for (const name of names) clients.push(await helloV2(name));
  clients[0].send({ type: "room.create" });
  const code = (await clients[0].waitFor((m) => m.type === "room.state")).room.code;
  for (const c of clients.slice(1)) {
    c.send({ type: "room.join", code });
    await c.waitFor((m) => m.type === "room.state" && m.room.code === code);
  }
  const full = await clients[0].waitFor((m) => m.type === "room.state" && m.room.players.length === 4);
  assert.deepEqual(full.room.players.map((p) => p.heroId), ["archer", "templar", "berserker", "healer"]);
  const fifth = await helloV2("P5");
  fifth.send({ type: "room.join", code });
  const err = await fifth.waitFor((m) => m.type === "error");
  assert.equal(err.code, "room_full");
  for (const c of clients) {
    c.send({ type: "room.leave" });
  }
  for (const c of [...clients, fifth]) c.close();
  await sleep(100);
});
