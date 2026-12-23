import assert from "node:assert/strict";
import process from "node:process";
import WebSocket from "ws";

const HTTP_URL = process.env.HTTP_URL ?? "http://127.0.0.1:3000/healthz";
const WS_URL = process.env.WS_URL ?? "ws://127.0.0.1:3000/ws";
const ORIGIN = process.env.ORIGIN ?? "http://localhost:3000";
const SUBPROTOCOL = "realmbreakers.v1";

function log(message) {
  process.stdout.write(`[smoke] ${message}\n`);
}

function createInbox(ws) {
  const queue = [];
  const waiters = [];

  ws.on("message", (data) => {
    let message;
    try {
      message = JSON.parse(data.toString("utf8"));
    } catch {
      return;
    }
    const index = waiters.findIndex((waiter) => waiter.predicate(message));
    if (index >= 0) {
      const [waiter] = waiters.splice(index, 1);
      clearTimeout(waiter.timer);
      waiter.resolve(message);
    } else {
      queue.push(message);
    }
  });

  return {
    waitFor(predicate, timeoutMs = 3000) {
      const index = queue.findIndex(predicate);
      if (index >= 0) {
        const [message] = queue.splice(index, 1);
        return Promise.resolve(message);
      }
      return new Promise((resolve, reject) => {
        const waiter = { predicate, resolve, timer: null };
        waiter.timer = setTimeout(() => {
          const waiterIndex = waiters.indexOf(waiter);
          if (waiterIndex >= 0) waiters.splice(waiterIndex, 1);
          reject(new Error("Timed out waiting for WebSocket message."));
        }, timeoutMs);
        waiters.push(waiter);
      });
    },
  };
}

function openRejectedSocket(url, protocols, headers) {
  return new Promise((resolve, reject) => {
    const ws = new WebSocket(url, protocols, { headers, handshakeTimeout: 5000 });
    const timer = setTimeout(() => reject(new Error("Timed out waiting for HTTP rejection.")), 5000);
    ws.on("open", () => {
      clearTimeout(timer);
      ws.close();
      reject(new Error("Expected the upgrade to be rejected, but the socket opened."));
    });
    ws.on("unexpected-response", (_request, response) => {
      clearTimeout(timer);
      response.resume();
      resolve(response.statusCode);
    });
    ws.on("error", (error) => {
      clearTimeout(timer);
      reject(error);
    });
  });
}

async function main() {
  // 1. Health endpoint.
  const healthResponse = await fetch(HTTP_URL);
  assert.equal(healthResponse.status, 200, "healthz must return HTTP 200");
  const health = await healthResponse.json();
  assert.equal(health.ok, true);
  assert.equal(health.protocolVersion, 1);
  assert.equal(health.wsSubprotocol, SUBPROTOCOL);
  log(`healthz OK: protocol v${health.protocolVersion}, active connections ${health.connections.activeConnections}`);

  // 2. Missing subprotocol is rejected.
  const missingProtocolStatus = await openRejectedSocket(WS_URL, undefined, { Origin: ORIGIN });
  assert.equal(missingProtocolStatus, 400, "missing subprotocol must return 400");
  log("missing subprotocol rejected with HTTP 400");

  // 3. Disallowed origin is rejected.
  const badOriginStatus = await openRejectedSocket(WS_URL, [SUBPROTOCOL], {
    Origin: "https://attacker.invalid",
  });
  assert.equal(badOriginStatus, 403, "disallowed origin must return 403");
  log("disallowed Origin rejected with HTTP 403");

  // 4. Valid browser-style handshake and ping/pong round trips.
  const ws = new WebSocket(WS_URL, [SUBPROTOCOL], {
    headers: { Origin: ORIGIN },
    handshakeTimeout: 5000,
  });
  const inbox = createInbox(ws);

  await new Promise((resolve, reject) => {
    ws.once("open", resolve);
    ws.once("error", reject);
  });
  assert.equal(ws.protocol, SUBPROTOCOL, "server must select the requested subprotocol");
  log(`connected with subprotocol ${ws.protocol}`);

  ws.send(
    JSON.stringify({
      type: "hello",
      protocol: 1,
      name: "smoke-client",
      client: "node-ws-smoke",
    }),
  );
  const welcome = await inbox.waitFor((message) => message.type === "welcome");
  assert.equal(welcome.protocol, 1);
  assert.equal(welcome.subprotocol, SUBPROTOCOL);
  assert.equal(welcome.displayName, "smoke-client");
  assert.equal(welcome.server.maxPartySize, 4);
  assert.match(welcome.connectionId, /^conn_/);
  log(`welcome OK: ${welcome.connectionId} (${welcome.message})`);

  for (let seq = 0; seq < 3; seq += 1) {
    const clientTime = Date.now();
    ws.send(JSON.stringify({ type: "ping", seq, clientTime }));
    const pong = await inbox.waitFor((message) => message.type === "pong" && message.seq === seq);
    assert.equal(pong.clientTime, clientTime, "pong must echo clientTime");
    assert.equal(typeof pong.serverTime, "number");
    log(`pong ${seq}: round trip ${Date.now() - clientTime} ms`);
  }

  const closeCode = await new Promise((resolve) => {
    ws.once("close", (code) => resolve(code));
    ws.close(1000, "smoke_done");
  });
  assert.equal(closeCode, 1000, "clean close must return code 1000");
  log("clean close OK");
  log("ALL CHECKS PASSED");
}

main().catch((error) => {
  console.error(`[smoke] FAILED: ${error.stack ?? error}`);
  process.exit(1);
});
