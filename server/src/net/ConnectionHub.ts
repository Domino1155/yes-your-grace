import { randomUUID } from "node:crypto";
import type { IncomingMessage, Server as HttpServer } from "node:http";
import type { Duplex } from "node:stream";
import { WebSocket, WebSocketServer, type RawData } from "ws";
import type { ServerConfig } from "../config.js";
import type { Logger } from "../logger.js";
import type { RoomManager } from "../lobby/RoomManager.js";
import {
  PROTOCOL_VERSION_V2,
  V2_MAX_MESSAGE_BYTES,
  V2_RATE_LIMIT_MAX_MESSAGES,
  WS_SUBPROTOCOL_V2,
  parseClientMessageV2,
  type ServerMessageV2,
  type V2ErrorCode,
} from "../../../shared/protocol/v2.js";
import {
  DEFAULT_MAX_PARTY_SIZE,
  DEFAULT_TICK_RATE,
  GOING_AWAY_CLOSE,
  HEARTBEAT_INTERVAL_MS,
  HELLO_TIMEOUT_MS,
  MAX_MESSAGE_BYTES,
  POLICY_VIOLATION_CLOSE,
  PROTOCOL_VERSION,
  RATE_LIMIT_MAX_MESSAGES,
  RATE_LIMIT_WINDOW_MS,
  SERVER_MODE,
  SERVER_NAME,
  UNSUPPORTED_DATA_CLOSE,
  WS_SUBPROTOCOL,
  parseClientMessage,
  type ErrorCode,
  type ErrorMessage,
  type PongMessage,
  type ServerMessage,
  type WelcomeMessage,
} from "../../../shared/protocol/v1.js";

interface ClientState {
  id: string;
  protocol: 1 | 2;
  playerId: string | null;
  socket: WebSocket;
  remoteAddress: string;
  origin: string;
  authenticated: boolean;
  displayName: string | null;
  connectedAt: number;
  rateWindowStart: number;
  rateCount: number;
  helloTimer: NodeJS.Timeout | null;
  isAlive: boolean;
}

export interface ConnectionHubStats {
  activeConnections: number;
  authenticatedConnections: number;
  totalConnections: number;
  messagesReceived: number;
  pongsSent: number;
}

/** App-level close code: another connection resumed this player's session. */
const SESSION_REPLACED_CLOSE = 4001;

const STATUS_TEXT: Record<number, string> = {
  400: "Bad Request",
  403: "Forbidden",
  404: "Not Found",
  405: "Method Not Allowed",
  500: "Internal Server Error",
};

function rawDataToString(data: RawData): string {
  if (Buffer.isBuffer(data)) return data.toString("utf8");
  if (Array.isArray(data)) return Buffer.concat(data).toString("utf8");
  return Buffer.from(data).toString("utf8");
}

const V2_RATE_LIMIT_WINDOW_MS = 1000;

export class ConnectionHub {
  private readonly config: ServerConfig;
  private readonly logger: Logger;
  private readonly rooms: RoomManager | null;
  private readonly clients = new Map<WebSocket, ClientState>();
  private wss: WebSocketServer | null = null;
  private heartbeatTimer: NodeJS.Timeout | null = null;
  private totalConnections = 0;
  private messagesReceived = 0;
  private pongsSent = 0;
  private readonly startedAt = Date.now();

  constructor(config: ServerConfig, logger: Logger, rooms: RoomManager | null = null) {
    this.config = config;
    this.logger = logger;
    this.rooms = rooms;
  }

  attach(server: HttpServer): void {
    const wss = new WebSocketServer({
      noServer: true,
      clientTracking: false,
      perMessageDeflate: false,
      maxPayload: Math.max(MAX_MESSAGE_BYTES, V2_MAX_MESSAGE_BYTES),
      handleProtocols: (protocols) => {
        // Protocol v2 (multiplayer) is preferred when a client offers both; v1 (Phase 0 proof) stays available.
        if (protocols.has(WS_SUBPROTOCOL_V2)) return WS_SUBPROTOCOL_V2;
        if (protocols.has(WS_SUBPROTOCOL)) return WS_SUBPROTOCOL;
        return false;
      },
    });
    this.wss = wss;

    server.on("upgrade", (request, socket, head) => {
      this.handleUpgrade(request, socket, head);
    });

    this.heartbeatTimer = setInterval(() => this.runHeartbeat(), HEARTBEAT_INTERVAL_MS);
    this.heartbeatTimer.unref();
  }

  stats(): ConnectionHubStats {
    let authenticatedConnections = 0;
    for (const client of this.clients.values()) {
      if (client.authenticated) authenticatedConnections += 1;
    }
    return {
      activeConnections: this.clients.size,
      authenticatedConnections,
      totalConnections: this.totalConnections,
      messagesReceived: this.messagesReceived,
      pongsSent: this.pongsSent,
    };
  }

  uptimeSeconds(): number {
    return Math.floor((Date.now() - this.startedAt) / 1000);
  }

  close(): void {
    if (this.heartbeatTimer) {
      clearInterval(this.heartbeatTimer);
      this.heartbeatTimer = null;
    }
    for (const client of this.clients.values()) {
      if (client.helloTimer) clearTimeout(client.helloTimer);
      try {
        client.socket.close(GOING_AWAY_CLOSE, "server_shutdown");
      } catch {
        client.socket.terminate();
      }
    }
    const forceTimer = setTimeout(() => {
      for (const client of this.clients.values()) client.socket.terminate();
    }, 500);
    forceTimer.unref();
  }

  private rejectUpgrade(socket: Duplex, status: number, message: string, extraHeaders: string[] = []): void {
    const body = `${message}\n`;
    const headers = [
      `HTTP/1.1 ${status} ${STATUS_TEXT[status] ?? "Error"}`,
      "Connection: close",
      "Content-Type: text/plain; charset=utf-8",
      `Content-Length: ${Buffer.byteLength(body)}`,
      "Cache-Control: no-store",
      ...extraHeaders,
    ];
    socket.end(`${headers.join("\r\n")}\r\n\r\n${body}`);
  }

  private handleUpgrade(request: IncomingMessage, socket: Duplex, head: Buffer): void {
    socket.on("error", (error) => {
      this.logger.debug("Upgrade socket error", { error: error.message });
    });

    let pathname: string;
    try {
      pathname = new URL(request.url ?? "/", "http://localhost").pathname;
    } catch {
      this.rejectUpgrade(socket, 400, "Bad request URL.");
      return;
    }

    if (pathname !== "/ws") {
      this.rejectUpgrade(socket, 404, "WebSocket endpoint is /ws.");
      return;
    }

    const origin = request.headers.origin;
    if (typeof origin !== "string" || !this.config.allowedOrigins.has(origin)) {
      this.logger.warn("Rejected WebSocket upgrade: origin not allowed", {
        origin: typeof origin === "string" ? origin : "(missing)",
        remoteAddress: request.socket.remoteAddress ?? "unknown",
      });
      this.rejectUpgrade(socket, 403, "Origin not allowed.");
      return;
    }

    const protocolHeader = request.headers["sec-websocket-protocol"];
    const requestedProtocols = (Array.isArray(protocolHeader) ? protocolHeader.join(",") : (protocolHeader ?? ""))
      .split(",")
      .map((value) => value.trim())
      .filter(Boolean);

    const wantsV2 = requestedProtocols.includes(WS_SUBPROTOCOL_V2);
    if (!wantsV2 && !requestedProtocols.includes(WS_SUBPROTOCOL)) {
      this.logger.warn("Rejected WebSocket upgrade: subprotocol missing", {
        origin,
        requestedProtocols,
      });
      this.rejectUpgrade(socket, 400, `Missing WebSocket subprotocol ${WS_SUBPROTOCOL} or ${WS_SUBPROTOCOL_V2}.`, [
        `Sec-WebSocket-Protocol: ${WS_SUBPROTOCOL_V2}`,
      ]);
      return;
    }
    const protocol: 1 | 2 = wantsV2 ? 2 : 1;

    const wss = this.wss;
    if (!wss) {
      this.rejectUpgrade(socket, 500, "WebSocket server is not ready.");
      return;
    }

    try {
      wss.handleUpgrade(request, socket, head, (ws) => this.onConnection(ws, request, protocol));
    } catch (error) {
      this.logger.error("WebSocket upgrade failed", { error: (error as Error).message });
      socket.destroy();
    }
  }

  private onConnection(socket: WebSocket, request: IncomingMessage, protocol: 1 | 2): void {
    const state: ClientState = {
      id: `conn_${randomUUID()}`,
      protocol,
      playerId: null,
      socket,
      remoteAddress: request.socket.remoteAddress ?? "unknown",
      origin: typeof request.headers.origin === "string" ? request.headers.origin : "",
      authenticated: false,
      displayName: null,
      connectedAt: Date.now(),
      rateWindowStart: Date.now(),
      rateCount: 0,
      helloTimer: null,
      isAlive: true,
    };

    this.clients.set(socket, state);
    this.totalConnections += 1;

    state.helloTimer = setTimeout(() => {
      if (!state.authenticated && socket.readyState === WebSocket.OPEN) {
        this.sendError(state, "handshake_required", "No hello message received in time.");
        socket.close(POLICY_VIOLATION_CLOSE, "hello_timeout");
      }
    }, HELLO_TIMEOUT_MS);
    state.helloTimer.unref();

    socket.on("message", (data, isBinary) => this.onMessage(state, data, isBinary));
    socket.on("pong", () => {
      state.isAlive = true;
    });
    socket.on("close", (code, reason) => this.onClose(state, code, reason.toString()));
    socket.on("error", (error) => {
      this.logger.warn("WebSocket client error", { connectionId: state.id, error: error.message });
    });

    this.logger.info("WebSocket connected", {
      connectionId: state.id,
      protocol: state.protocol === 2 ? WS_SUBPROTOCOL_V2 : WS_SUBPROTOCOL,
      origin: state.origin,
      remoteAddress: state.remoteAddress,
    });
  }

  private onClose(state: ClientState, code: number, reason: string): void {
    if (state.helloTimer) clearTimeout(state.helloTimer);
    const existed = this.clients.delete(state.socket);
    if (existed) {
      this.logger.info("WebSocket closed", {
        connectionId: state.id,
        displayName: state.displayName,
        code,
        reason: reason || "(none)",
        connectedMs: Date.now() - state.connectedAt,
      });
    }
    if (state.protocol === 2 && state.playerId) {
      this.rooms?.handleDisconnect(state.playerId, state.id);
    }
  }

  private onMessage(state: ClientState, data: RawData, isBinary: boolean): void {
    this.messagesReceived += 1;

    if (state.protocol === 2) {
      this.onMessageV2(state, data, isBinary);
      return;
    }

    if (isBinary) {
      this.sendError(state, "unsupported_frame", "Protocol v1 accepts JSON text frames only.");
      state.socket.close(UNSUPPORTED_DATA_CLOSE, "text_frames_only");
      return;
    }

    const now = Date.now();
    if (now - state.rateWindowStart >= RATE_LIMIT_WINDOW_MS) {
      state.rateWindowStart = now;
      state.rateCount = 0;
    }
    state.rateCount += 1;
    if (state.rateCount > RATE_LIMIT_MAX_MESSAGES) {
      this.sendError(state, "rate_limited", "Too many messages. Slow down.");
      state.socket.close(POLICY_VIOLATION_CLOSE, "rate_limited");
      return;
    }

    let decoded: unknown;
    try {
      decoded = JSON.parse(rawDataToString(data));
    } catch {
      this.sendError(state, "invalid_json", "Message is not valid JSON.");
      if (!state.authenticated) state.socket.close(POLICY_VIOLATION_CLOSE, "invalid_handshake");
      return;
    }

    const parsed = parseClientMessage(decoded);
    if (!parsed.ok) {
      this.sendError(state, "invalid_message", parsed.issues.slice(0, 3).join("; "));
      if (!state.authenticated) state.socket.close(POLICY_VIOLATION_CLOSE, "invalid_handshake");
      return;
    }

    const message = parsed.value;
    if (message.type === "hello") {
      if (state.authenticated) {
        this.sendError(state, "already_handshaken", "Hello was already received on this connection.");
        return;
      }
      if (state.helloTimer) {
        clearTimeout(state.helloTimer);
        state.helloTimer = null;
      }
      state.authenticated = true;
      state.displayName = message.name;

      const welcome: WelcomeMessage = {
        type: "welcome",
        protocol: PROTOCOL_VERSION,
        subprotocol: WS_SUBPROTOCOL,
        connectionId: state.id,
        displayName: message.name,
        serverTime: Date.now(),
        server: {
          name: SERVER_NAME,
          mode: SERVER_MODE,
          tickRate: DEFAULT_TICK_RATE,
          maxPartySize: DEFAULT_MAX_PARTY_SIZE,
        },
        message: "Browser client connected to the authoritative Node.js server.",
      };
      this.send(state, welcome);
      this.logger.info("Client completed handshake", {
        connectionId: state.id,
        displayName: state.displayName,
        client: message.client,
        origin: state.origin,
      });
      return;
    }

    if (!state.authenticated) {
      this.sendError(state, "handshake_required", "Send a hello message before any other message.");
      return;
    }

    if (message.type === "ping") {
      const pong: PongMessage = {
        type: "pong",
        seq: message.seq,
        clientTime: message.clientTime,
        serverTime: Date.now(),
      };
      this.pongsSent += 1;
      this.send(state, pong);
    }
  }

  private onMessageV2(state: ClientState, data: RawData, isBinary: boolean): void {
    if (isBinary) {
      this.sendErrorV2(state, "unsupported_frame", "Protocol v2 accepts JSON text frames only.");
      state.socket.close(UNSUPPORTED_DATA_CLOSE, "text_frames_only");
      return;
    }

    const now = Date.now();
    if (now - state.rateWindowStart >= V2_RATE_LIMIT_WINDOW_MS) {
      state.rateWindowStart = now;
      state.rateCount = 0;
    }
    state.rateCount += 1;
    if (state.rateCount > V2_RATE_LIMIT_MAX_MESSAGES) {
      this.sendErrorV2(state, "rate_limited", "Too many messages. Slow down.");
      state.socket.close(POLICY_VIOLATION_CLOSE, "rate_limited");
      return;
    }

    let decoded: unknown;
    try {
      decoded = JSON.parse(rawDataToString(data));
    } catch {
      this.sendErrorV2(state, "invalid_json", "Message is not valid JSON.");
      if (!state.authenticated) state.socket.close(POLICY_VIOLATION_CLOSE, "invalid_handshake");
      return;
    }

    const parsed = parseClientMessageV2(decoded);
    if (!parsed.ok) {
      this.sendErrorV2(state, "invalid_message", parsed.issues.slice(0, 3).join("; "));
      if (!state.authenticated) state.socket.close(POLICY_VIOLATION_CLOSE, "invalid_handshake");
      return;
    }
    const message = parsed.value;

    if (message.type === "hello") {
      if (state.authenticated) {
        this.sendErrorV2(state, "already_handshaken", "Hello was already received on this connection.");
        return;
      }
      if (!this.rooms) {
        this.sendErrorV2(state, "bad_request", "Multiplayer rooms are not available on this server.");
        state.socket.close(GOING_AWAY_CLOSE, "no_rooms");
        return;
      }
      if (state.helloTimer) {
        clearTimeout(state.helloTimer);
        state.helloTimer = null;
      }
      // Resume state (room.state / mission.start) must come after the welcome, because the
      // client needs the welcome's playerId to know which hero is its own.
      const result = this.rooms.handleHello(state.id, { send: (out) => this.send(state, out) }, message, true);
      state.authenticated = true;
      state.playerId = result.playerId;
      state.displayName = result.name;
      // A resumed session takes over from any older connection of the same player (a
      // reloaded page whose previous socket is still open). Close the old socket and
      // detach it, so its late close event cannot disconnect the session that now owns it.
      if (result.resumed) {
        for (const other of this.clients.values()) {
          if (other !== state && other.playerId === result.playerId) {
            other.playerId = null;
            try {
              other.socket.close(SESSION_REPLACED_CLOSE, "session_resumed_elsewhere");
            } catch {
              other.socket.terminate();
            }
          }
        }
      }
      const welcome: ServerMessageV2 = {
        type: "welcome",
        protocol: PROTOCOL_VERSION_V2,
        subprotocol: WS_SUBPROTOCOL_V2,
        connectionId: state.id,
        displayName: result.name,
        serverTime: Date.now(),
        playerId: result.playerId,
        resumeToken: result.resumeToken,
        server: {
          name: SERVER_NAME,
          mode: "multiplayer",
          tickRate: DEFAULT_TICK_RATE,
          snapshotRate: 20,
          maxPartySize: DEFAULT_MAX_PARTY_SIZE,
        },
        message: result.resumed ? "Reconnected to the authoritative multiplayer server." : "Connected to the authoritative multiplayer server.",
      };
      this.send(state, welcome);
      if (result.resumed && result.roomCode) this.rooms.sendResumeStateFor(result.playerId);
      this.logger.info("Client completed v2 handshake", {
        connectionId: state.id,
        playerId: result.playerId,
        displayName: result.name,
        resumed: result.resumed,
        client: message.client,
        origin: state.origin,
      });
      return;
    }

    if (!state.authenticated || !state.playerId) {
      this.sendErrorV2(state, "handshake_required", "Send a hello message before any other message.");
      return;
    }

    if (message.type === "ping") {
      const pong: ServerMessageV2 = {
        type: "pong",
        seq: message.seq,
        clientTime: message.clientTime,
        serverTime: Date.now(),
      };
      this.pongsSent += 1;
      this.send(state, pong);
      return;
    }

    if (!this.rooms) {
      this.sendErrorV2(state, "bad_request", "Multiplayer rooms are not available on this server.");
      return;
    }
    this.rooms.handleMessage(state.playerId, message);
  }

  private sendErrorV2(state: ClientState, code: V2ErrorCode, message: string): void {
    const payload: ServerMessageV2 = { type: "error", code, message };
    this.send(state, payload);
  }

  private send(state: ClientState, message: ServerMessage | ServerMessageV2): void {
    if (state.socket.readyState !== WebSocket.OPEN) return;
    try {
      state.socket.send(JSON.stringify(message), (error) => {
        if (error) {
          this.logger.warn("WebSocket send failed", { connectionId: state.id, error: error.message });
        }
      });
    } catch (error) {
      this.logger.warn("WebSocket send threw", { connectionId: state.id, error: (error as Error).message });
    }
  }

  private sendError(state: ClientState, code: ErrorCode, message: string): void {
    const payload: ErrorMessage = { type: "error", code, message };
    this.send(state, payload);
  }

  private runHeartbeat(): void {
    for (const state of this.clients.values()) {
      if (state.socket.readyState !== WebSocket.OPEN) continue;
      if (!state.isAlive) {
        this.logger.warn("Terminating unresponsive WebSocket", { connectionId: state.id });
        state.socket.terminate();
        continue;
      }
      state.isAlive = false;
      try {
        state.socket.ping();
      } catch {
        state.socket.terminate();
      }
    }
  }
}
