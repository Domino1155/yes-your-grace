/**
 * Realmbreakers protocol v1 contracts (Phase 0 proof of concept).
 *
 * This file is the single source of truth for the Phase 0 WebSocket contract.
 * It has no runtime dependencies so both the Node server build and automated
 * tests can import it directly. Gameplay messages belong to the planned
 * multiplayer protocol and are documented in docs/NETWORK_PROTOCOL.md.
 */

export const PROTOCOL_VERSION = 1 as const;
export const WS_SUBPROTOCOL = "realmbreakers.v1" as const;
export const PROTOCOL_PATH = "/ws" as const;

export const MAX_MESSAGE_BYTES = 16 * 1024;
export const HELLO_TIMEOUT_MS = 5_000;
export const HEARTBEAT_INTERVAL_MS = 15_000;
export const RATE_LIMIT_WINDOW_MS = 1_000;
export const RATE_LIMIT_MAX_MESSAGES = 30;
export const MAX_NAME_LENGTH = 24;
export const MAX_CLIENT_LENGTH = 64;
export const MAX_SEQUENCE = 1_000_000_000;

export const SERVER_NAME = "realmbreakers-poc-server" as const;
export const SERVER_MODE = "phase-0-poc" as const;
export const DEFAULT_TICK_RATE = 30 as const;
export const DEFAULT_MAX_PARTY_SIZE = 4 as const;

export const HANDSHAKE_REQUIRED_CLOSE = 1008;
export const NORMAL_CLOSE = 1000;
export const GOING_AWAY_CLOSE = 1001;
export const UNSUPPORTED_DATA_CLOSE = 1003;
export const POLICY_VIOLATION_CLOSE = 1008;

export const ERROR_CODES = [
  "invalid_json",
  "invalid_message",
  "handshake_required",
  "already_handshaken",
  "rate_limited",
  "unsupported_frame",
] as const;

export type ErrorCode = (typeof ERROR_CODES)[number];

export interface HelloMessage {
  type: "hello";
  protocol: typeof PROTOCOL_VERSION;
  /** Trimmed display name, 1-24 characters, no control characters. */
  name: string;
  /** Trimmed client identifier, 1-64 characters. Defaults to "unknown". */
  client: string;
}

export interface PingMessage {
  type: "ping";
  seq: number;
  clientTime: number;
}

export interface ClientMessageByType {
  hello: HelloMessage;
  ping: PingMessage;
}

export type ClientMessage = HelloMessage | PingMessage;

export interface WelcomeServerInfo {
  name: string;
  mode: typeof SERVER_MODE;
  tickRate: number;
  maxPartySize: number;
}

export interface WelcomeMessage {
  type: "welcome";
  protocol: typeof PROTOCOL_VERSION;
  subprotocol: typeof WS_SUBPROTOCOL;
  connectionId: string;
  displayName: string;
  serverTime: number;
  server: WelcomeServerInfo;
  message: string;
}

export interface PongMessage {
  type: "pong";
  seq: number;
  clientTime: number;
  serverTime: number;
}

export interface ErrorMessage {
  type: "error";
  code: ErrorCode;
  message: string;
}

export interface ServerMessageByType {
  welcome: WelcomeMessage;
  pong: PongMessage;
  error: ErrorMessage;
}

export type ServerMessage = WelcomeMessage | PongMessage | ErrorMessage;

export type ParseResult<T> = { ok: true; value: T } | { ok: false; issues: string[] };

type JsonRecord = Record<string, unknown>;

const HELLO_KEYS = new Set(["type", "protocol", "name", "client"]);
const PING_KEYS = new Set(["type", "seq", "clientTime"]);
const WELCOME_KEYS = new Set([
  "type",
  "protocol",
  "subprotocol",
  "connectionId",
  "displayName",
  "serverTime",
  "server",
  "message",
]);
const WELCOME_SERVER_KEYS = new Set(["name", "mode", "tickRate", "maxPartySize"]);
const PONG_KEYS = new Set(["type", "seq", "clientTime", "serverTime"]);
const ERROR_KEYS = new Set(["type", "code", "message"]);
const CONTROL_CHARACTERS = /[\u0000-\u001f\u007f]/;

function isRecord(value: unknown): value is JsonRecord {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function fail(issues: string[]): { ok: false; issues: string[] } {
  return { ok: false, issues };
}

function checkKeys(record: JsonRecord, allowed: ReadonlySet<string>, issues: string[], prefix = ""): void {
  for (const key of Object.keys(record)) {
    if (!allowed.has(key)) issues.push(`${prefix}${key}: Unrecognized key.`);
  }
}

function isIntegerInRange(value: unknown, min: number, max: number): value is number {
  return typeof value === "number" && Number.isSafeInteger(value) && value >= min && value <= max;
}

function parseHello(record: JsonRecord, issues: string[]): ParseResult<HelloMessage> {
  checkKeys(record, HELLO_KEYS, issues);

  if (record.protocol !== PROTOCOL_VERSION) {
    issues.push(`protocol: Expected protocol version ${PROTOCOL_VERSION}.`);
  }

  let name = "";
  if (typeof record.name !== "string") {
    issues.push("name: Expected a string.");
  } else {
    name = record.name.trim();
    if (name.length < 1) {
      issues.push("name: Name must contain at least 1 character.");
    } else if (name.length > MAX_NAME_LENGTH) {
      issues.push(`name: Name must be at most ${MAX_NAME_LENGTH} characters.`);
    } else if (CONTROL_CHARACTERS.test(name)) {
      issues.push("name: Name contains control characters.");
    }
  }

  let client = "unknown";
  if (record.client !== undefined) {
    if (typeof record.client !== "string") {
      issues.push("client: Expected a string.");
    } else {
      const trimmedClient = record.client.trim();
      if (trimmedClient.length < 1 || trimmedClient.length > MAX_CLIENT_LENGTH) {
        issues.push(`client: Client must be 1-${MAX_CLIENT_LENGTH} characters.`);
      } else {
        client = trimmedClient;
      }
    }
  }

  if (issues.length > 0) return fail(issues);
  return { ok: true, value: { type: "hello", protocol: PROTOCOL_VERSION, name, client } };
}

function parsePing(record: JsonRecord, issues: string[]): ParseResult<PingMessage> {
  checkKeys(record, PING_KEYS, issues);

  if (!isIntegerInRange(record.seq, 0, MAX_SEQUENCE)) {
    issues.push(`seq: Expected an integer from 0 to ${MAX_SEQUENCE}.`);
  }
  if (!isIntegerInRange(record.clientTime, 0, Number.MAX_SAFE_INTEGER)) {
    issues.push("clientTime: Expected a non-negative integer.");
  }

  if (issues.length > 0) return fail(issues);
  return {
    ok: true,
    value: {
      type: "ping",
      seq: record.seq as number,
      clientTime: record.clientTime as number,
    },
  };
}

/** Validate an untrusted client message. Returns trimmed values on success. */
export function parseClientMessage(raw: unknown): ParseResult<ClientMessage> {
  if (!isRecord(raw)) return fail(["message: Expected a JSON object."]);

  const issues: string[] = [];
  if (raw.type === "hello") return parseHello(raw, issues);
  if (raw.type === "ping") return parsePing(raw, issues);
  return fail(['type: Expected "hello" or "ping".']);
}

function parseWelcome(record: JsonRecord, issues: string[]): ParseResult<WelcomeMessage> {
  checkKeys(record, WELCOME_KEYS, issues);

  if (record.protocol !== PROTOCOL_VERSION) {
    issues.push(`protocol: Expected protocol version ${PROTOCOL_VERSION}.`);
  }
  if (record.subprotocol !== WS_SUBPROTOCOL) {
    issues.push(`subprotocol: Expected "${WS_SUBPROTOCOL}".`);
  }
  if (typeof record.connectionId !== "string" || record.connectionId.length < 1 || record.connectionId.length > 100) {
    issues.push("connectionId: Expected a non-empty string of at most 100 characters.");
  }
  if (
    typeof record.displayName !== "string" ||
    record.displayName.trim().length < 1 ||
    record.displayName.trim().length > MAX_NAME_LENGTH ||
    CONTROL_CHARACTERS.test(record.displayName)
  ) {
    issues.push("displayName: Expected a valid display name.");
  }
  if (!isIntegerInRange(record.serverTime, 0, Number.MAX_SAFE_INTEGER)) {
    issues.push("serverTime: Expected a non-negative integer.");
  }

  let server: WelcomeServerInfo | null = null;
  if (!isRecord(record.server)) {
    issues.push("server: Expected an object.");
  } else {
    const serverRecord = record.server;
    checkKeys(serverRecord, WELCOME_SERVER_KEYS, issues, "server.");
    const validName =
      typeof serverRecord.name === "string" && serverRecord.name.length >= 1 && serverRecord.name.length <= 64;
    const validMode = serverRecord.mode === SERVER_MODE;
    const validTickRate = isIntegerInRange(serverRecord.tickRate, 1, 60);
    const validPartySize = isIntegerInRange(serverRecord.maxPartySize, 1, DEFAULT_MAX_PARTY_SIZE);

    if (!validName) issues.push("server.name: Expected a non-empty string of at most 64 characters.");
    if (!validMode) issues.push(`server.mode: Expected "${SERVER_MODE}".`);
    if (!validTickRate) issues.push("server.tickRate: Expected an integer from 1 to 60.");
    if (!validPartySize) issues.push("server.maxPartySize: Expected an integer from 1 to 4.");

    if (validName && validMode && validTickRate && validPartySize) {
      server = {
        name: serverRecord.name as string,
        mode: SERVER_MODE,
        tickRate: serverRecord.tickRate as number,
        maxPartySize: serverRecord.maxPartySize as number,
      };
    }
  }

  if (typeof record.message !== "string" || record.message.length < 1) {
    issues.push("message: Expected a non-empty string.");
  }

  if (issues.length > 0 || server === null) return fail(issues);
  return {
    ok: true,
    value: {
      type: "welcome",
      protocol: PROTOCOL_VERSION,
      subprotocol: WS_SUBPROTOCOL,
      connectionId: record.connectionId as string,
      displayName: record.displayName as string,
      serverTime: record.serverTime as number,
      server,
      message: record.message as string,
    },
  };
}

function parsePong(record: JsonRecord, issues: string[]): ParseResult<PongMessage> {
  checkKeys(record, PONG_KEYS, issues);

  if (!isIntegerInRange(record.seq, 0, MAX_SEQUENCE)) {
    issues.push(`seq: Expected an integer from 0 to ${MAX_SEQUENCE}.`);
  }
  if (!isIntegerInRange(record.clientTime, 0, Number.MAX_SAFE_INTEGER)) {
    issues.push("clientTime: Expected a non-negative integer.");
  }
  if (!isIntegerInRange(record.serverTime, 0, Number.MAX_SAFE_INTEGER)) {
    issues.push("serverTime: Expected a non-negative integer.");
  }

  if (issues.length > 0) return fail(issues);
  return {
    ok: true,
    value: {
      type: "pong",
      seq: record.seq as number,
      clientTime: record.clientTime as number,
      serverTime: record.serverTime as number,
    },
  };
}

function parseError(record: JsonRecord, issues: string[]): ParseResult<ErrorMessage> {
  checkKeys(record, ERROR_KEYS, issues);

  const code = record.code;
  const validCode = typeof code === "string" && (ERROR_CODES as readonly string[]).includes(code);
  if (!validCode) {
    issues.push(`code: Expected one of ${ERROR_CODES.join(", ")}.`);
  }
  if (typeof record.message !== "string" || record.message.length < 1) {
    issues.push("message: Expected a non-empty string.");
  }

  if (issues.length > 0) return fail(issues);
  return {
    ok: true,
    value: {
      type: "error",
      code: code as ErrorCode,
      message: record.message as string,
    },
  };
}

/** Validate a server message. Used by tests and by future client-side reference tooling. */
export function parseServerMessage(raw: unknown): ParseResult<ServerMessage> {
  if (!isRecord(raw)) return fail(["message: Expected a JSON object."]);

  const issues: string[] = [];
  if (raw.type === "welcome") return parseWelcome(raw, issues);
  if (raw.type === "pong") return parsePong(raw, issues);
  if (raw.type === "error") return parseError(raw, issues);
  return fail(['type: Expected "welcome", "pong" or "error".']);
}
