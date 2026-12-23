import assert from "node:assert/strict";
import { test } from "node:test";
import {
  DEFAULT_MAX_PARTY_SIZE,
  DEFAULT_TICK_RATE,
  ERROR_CODES,
  HELLO_TIMEOUT_MS,
  MAX_CLIENT_LENGTH,
  MAX_MESSAGE_BYTES,
  MAX_NAME_LENGTH,
  PROTOCOL_VERSION,
  SERVER_MODE,
  SERVER_NAME,
  WS_SUBPROTOCOL,
  parseClientMessage,
  parseServerMessage,
} from "../server/dist/shared/protocol/v1.js";

function validHello(overrides = {}) {
  return { type: "hello", protocol: 1, name: "Hero", client: "test-client", ...overrides };
}

function validWelcome(overrides = {}) {
  return {
    type: "welcome",
    protocol: PROTOCOL_VERSION,
    subprotocol: WS_SUBPROTOCOL,
    connectionId: "conn_test",
    displayName: "Hero",
    serverTime: 1_700_000_000_000,
    server: {
      name: SERVER_NAME,
      mode: SERVER_MODE,
      tickRate: DEFAULT_TICK_RATE,
      maxPartySize: DEFAULT_MAX_PARTY_SIZE,
    },
    message: "Connected.",
    ...overrides,
  };
}

test("protocol v1 constants match the documented connection proof", () => {
  assert.equal(PROTOCOL_VERSION, 1);
  assert.equal(WS_SUBPROTOCOL, "realmbreakers.v1");
  assert.equal(MAX_MESSAGE_BYTES, 16 * 1024);
  assert.equal(HELLO_TIMEOUT_MS, 5_000);
  assert.equal(MAX_NAME_LENGTH, 24);
  assert.equal(MAX_CLIENT_LENGTH, 64);
  assert.deepEqual([...ERROR_CODES].sort(), [
    "already_handshaken",
    "handshake_required",
    "invalid_json",
    "invalid_message",
    "rate_limited",
    "unsupported_frame",
  ]);
});

test("hello accepts trimmed values and applies the default client label", () => {
  const parsed = parseClientMessage(validHello({ name: "  Hero  ", client: "  browser-proof  " }));
  assert.equal(parsed.ok, true);
  if (parsed.ok) {
    assert.deepEqual(parsed.value, {
      type: "hello",
      protocol: 1,
      name: "Hero",
      client: "browser-proof",
    });
  }

  const withoutClient = parseClientMessage({ type: "hello", protocol: 1, name: "Hero" });
  assert.equal(withoutClient.ok, true);
  if (withoutClient.ok) assert.equal(withoutClient.value.client, "unknown");
});

test("hello rejects wrong protocol, invalid names and unknown fields", () => {
  const invalid = [
    validHello({ protocol: 2 }),
    validHello({ name: "" }),
    validHello({ name: "   " }),
    validHello({ name: "x".repeat(MAX_NAME_LENGTH + 1) }),
    validHello({ name: "Bad\u0000Name" }),
    validHello({ name: "Bad\nName" }),
    validHello({ client: "" }),
    validHello({ client: "c".repeat(MAX_CLIENT_LENGTH + 1) }),
    validHello({ admin: true }),
    { type: "hello", protocol: 1 },
  ];
  for (const message of invalid) {
    const parsed = parseClientMessage(message);
    assert.equal(parsed.ok, false, `expected failure for ${JSON.stringify(message)}`);
    if (!parsed.ok) assert.ok(parsed.issues.length > 0);
  }
});

test("ping validates sequence and client time", () => {
  const parsed = parseClientMessage({ type: "ping", seq: 7, clientTime: 1_700_000_000_000 });
  assert.equal(parsed.ok, true);
  if (parsed.ok) {
    assert.deepEqual(parsed.value, { type: "ping", seq: 7, clientTime: 1_700_000_000_000 });
  }

  for (const message of [
    { type: "ping", seq: -1, clientTime: 1 },
    { type: "ping", seq: 1.5, clientTime: 1 },
    { type: "ping", seq: 1_000_000_001, clientTime: 1 },
    { type: "ping", seq: 1, clientTime: -1 },
    { type: "ping", seq: 1, clientTime: 1.5 },
    { type: "ping", seq: 1, clientTime: 1, extra: true },
  ]) {
    assert.equal(parseClientMessage(message).ok, false);
  }
});

test("client parser rejects non-objects and unknown message types", () => {
  for (const value of [null, [], "hello", 42, { type: "join" }, {}]) {
    const parsed = parseClientMessage(value);
    assert.equal(parsed.ok, false);
  }
});

test("server message parser accepts welcome, pong and every error code", () => {
  const welcome = parseServerMessage(validWelcome());
  assert.equal(welcome.ok, true);
  if (welcome.ok) {
    assert.equal(welcome.value.type, "welcome");
    assert.equal(welcome.value.server.maxPartySize, 4);
  }

  const pong = parseServerMessage({
    type: "pong",
    seq: 3,
    clientTime: 1_700_000_000_000,
    serverTime: 1_700_000_000_050,
  });
  assert.equal(pong.ok, true);

  for (const code of ERROR_CODES) {
    const parsed = parseServerMessage({ type: "error", code, message: "Test error." });
    assert.equal(parsed.ok, true, `error code ${code} must be accepted`);
  }
});

test("server message parser rejects malformed payloads", () => {
  const invalid = [
    validWelcome({ protocol: 2 }),
    validWelcome({ subprotocol: "realmbreakers.v2" }),
    validWelcome({ connectionId: "" }),
    validWelcome({ displayName: "" }),
    validWelcome({ serverTime: -1 }),
    validWelcome({ server: { ...validWelcome().server, mode: "production" } }),
    validWelcome({ server: { ...validWelcome().server, tickRate: 0 } }),
    validWelcome({ server: { ...validWelcome().server, maxPartySize: 5 } }),
    validWelcome({ extra: true }),
    { type: "pong", seq: 1, clientTime: 1 },
    { type: "error", code: "not_a_code", message: "Nope." },
    { type: "unknown" },
    null,
  ];
  for (const message of invalid) {
    assert.equal(parseServerMessage(message).ok, false, `expected failure for ${JSON.stringify(message)}`);
  }
});

test("protocol messages survive a JSON round trip", () => {
  const welcome = validWelcome();
  assert.deepEqual(parseServerMessage(JSON.parse(JSON.stringify(welcome))), { ok: true, value: welcome });

  const hello = validHello();
  assert.deepEqual(parseClientMessage(JSON.parse(JSON.stringify(hello))), { ok: true, value: hello });
});
