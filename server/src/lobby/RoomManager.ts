/**
 * Realmbreakers - multiplayer rooms, lobby and mission lifecycle (Phase 5).
 *
 * RoomManager owns player sessions, party rooms (code, host, hero choices,
 * ready flags), the reconnect grace windows, host migration and the 30 Hz
 * mission loop. It is transport-agnostic: the ConnectionHub hands it
 * validated protocol v2 messages and a `send` callback per connection, and
 * its `tick(nowMs)` can be driven either by a timer (production) or manually
 * by tests.
 */

import { randomBytes, randomInt as cryptoRandomInt } from "node:crypto";
import type { GameData } from "../data/loader.js";
import type { Logger } from "../logger.js";
import { ProfileStore } from "../persistence/ProfileStore.js";
import { WeeklyBestStore } from "../persistence/WeeklyBestStore.js";
import { evaluateMedals } from "../sim/medals.js";
import {
  MAX_PLAYERS,
  PROTOCOL_VERSION_V2,
  ROOM_CODE_ALPHABET,
  ROOM_CODE_LENGTH,
  WS_SUBPROTOCOL_V2,
  type ClientMessageV2,
  type ErrorV2,
  type HelloV2,
  type InputV2,
  type MissionNextStatusV2,
  type MissionProgressV2,
  type MissionResultV2,
  type MissionStartV2,
  type RoomListEntryV2,
  type RoomStateV2,
  type ServerMessageV2,
  type V2ErrorCode,
} from "../../../shared/protocol/v2.js";
import { MissionSim, checkpointInfoFrom, type MissionCheckpoint } from "../sim/mission.js";
import { CompanionController } from "../sim/companion.js";

export interface GatewayTransport {
  send(message: ServerMessageV2): void;
}

export interface HelloResult {
  playerId: string;
  resumeToken: string;
  name: string;
  resumed: boolean;
  roomCode: string | null;
}

export interface Session {
  playerId: string;
  name: string;
  resumeToken: string;
  client: string;
  connectionId: string;
  transport: GatewayTransport | null;
  connected: boolean;
  roomCode: string | null;
  heroId: string;
  ready: boolean;
  createdAt: number;
  disconnectedAt: number;
  graceDeadline: number;
  /** Phase 7: client profile key for server-validated persistence; "" when none was sent. */
  profileKey: string;
}

export type RoomPhase = "lobby" | "active" | "results";

/** A server-side CPU companion filling an empty party seat (Phase 10). */
export interface CpuCompanion {
  id: string;
  name: string;
  heroId: string;
}

export interface Room {
  code: string;
  state: RoomPhase;
  hostId: string;
  missionId: string;
  encounterId: string;
  allowDuplicateHeroes: boolean;
  maxPlayers: number;
  createdAt: number;
  since: number;
  /** Human sessions in seat order. CPU companions are kept in `cpus` after them. */
  players: string[];
  /** CPU companions for empty seats; they always count as ready and connected. */
  cpus: CpuCompanion[];
  /** Per-mission controllers of the CPU companions (empty when no CPU is seated). */
  companions: Map<string, CompanionController>;
  sim: MissionSim | null;
  seed: number;
  lastTickAt: number | null;
  tickAccumulatorMs: number;
  snapshotAccumulatorMs: number;
  snapshotSeq: number;
  tickIntervalMs: number;
  snapshotIntervalMs: number;
  lastResult: MissionResultV2 | null;
  /** Co-op safety net: checkpoint of the current section, kept across wipe retries. */
  checkpoint: MissionCheckpoint | null;
  missionsStarted: number;
  /** Phase 6: Next Mission confirm vote after a successful mission. */
  nextConfirm: NextConfirmState | null;
}

export interface NextConfirmState {
  active: boolean;
  missionId: string;
  nextMissionId: string | null;
  nextMissionName: string;
  confirmed: Map<string, string>;
  order: string[];
  allConfirmed: boolean;
  comingSoon: boolean;
  loadRequested: boolean;
  loadCount: number;
  duplicates: number;
}

export interface RoomManagerOptions {
  now?: () => number;
  randomInt?: (maxExclusive: number) => number;
  randomBytesHex?: (bytes: number) => string;
  logger?: Logger | null;
  /** Phase 7: profile store. Defaults to an in-memory store when omitted. */
  profiles?: ProfileStore;
  /** Replay rewards: weekly best-time store. Defaults to an in-memory store when omitted. */
  weeklyBest?: WeeklyBestStore;
}

const MAX_ROOM_CREATE_ATTEMPTS = 32;
const MAX_CATCHUP_MS = 250;

function defaultRandomHex(bytes: number): string {
  return randomBytes(bytes).toString("hex");
}

export class RoomManager {
  readonly data: GameData;
  readonly sessions = new Map<string, Session>();
  readonly rooms = new Map<string, Room>();
  private readonly now: () => number;
  private readonly randomInt: (maxExclusive: number) => number;
  private readonly randomHex: (bytes: number) => string;
  private readonly logger: Logger | null;
  readonly profiles: ProfileStore;
  readonly weeklyBest: WeeklyBestStore;
  private timer: NodeJS.Timeout | null = null;
  private totals = { roomsCreated: 0, missionsStarted: 0, missionsCompleted: 0, missionsFailed: 0 };
  private readonly defaultMissionId: string;
  private readonly defaultEncounterId: string;

  constructor(data: GameData, options: RoomManagerOptions = {}) {
    this.data = data;
    this.now = options.now ?? (() => Date.now());
    this.randomInt = options.randomInt ?? ((maxExclusive: number) => cryptoRandomInt(maxExclusive));
    this.randomHex = options.randomBytesHex ?? defaultRandomHex;
    this.logger = options.logger ?? null;
    this.profiles = options.profiles ?? new ProfileStore(data, { now: this.now });
    this.weeklyBest = options.weeklyBest ?? new WeeklyBestStore({ now: this.now });
    this.defaultMissionId = data.missions.missions[0]?.id ?? "mission_1_bandit_territory";
    // Online rooms run the whole default mission (the encounter marked "default": true,
    // the full Mission 1 layout). Older data without that flag keeps the first encounter.
    const missionEncounters = data.encounters.encounters.filter((e) => e.missionId === this.defaultMissionId);
    const preferred = missionEncounters.find((e) => (e as { default?: boolean }).default === true);
    this.defaultEncounterId = preferred?.id ?? missionEncounters[0]?.id ?? data.encounters.encounters[0]?.id ?? "m1_bandit_territory";
  }

  // -------------------------------------------------------------------------
  // Timer loop
  // -------------------------------------------------------------------------

  start(intervalMs = 10): void {
    if (this.timer) return;
    this.timer = setInterval(() => {
      try {
        this.tick();
      } catch (error) {
        this.logger?.error("Room tick failed", { error: error instanceof Error ? error.message : String(error) });
      }
    }, intervalMs);
    this.timer.unref();
  }

  stop(): void {
    if (this.timer) {
      clearInterval(this.timer);
      this.timer = null;
    }
  }

  stats(): Record<string, unknown> {
    let lobby = 0;
    let active = 0;
    let results = 0;
    let playersInRooms = 0;
    let cpuCompanions = 0;
    for (const room of this.rooms.values()) {
      if (room.state === "lobby") lobby += 1;
      else if (room.state === "active") active += 1;
      else results += 1;
      playersInRooms += room.players.length;
      cpuCompanions += room.cpus.length;
    }
    return {
      rooms: this.rooms.size,
      lobbyRooms: lobby,
      activeMissions: active,
      resultsRooms: results,
      playersInRooms,
      cpuCompanions,
      sessions: this.sessions.size,
      ...this.totals,
    };
  }

  // -------------------------------------------------------------------------
  // Session handshake
  // -------------------------------------------------------------------------

  private send(session: Session | undefined, message: ServerMessageV2): void {
    if (!session || !session.transport) return;
    session.transport.send(message);
  }

  private sendError(playerId: string, code: V2ErrorCode, message: string): void {
    const session = this.sessions.get(playerId);
    const payload: ErrorV2 = { type: "error", code, message };
    this.send(session, payload);
  }

  /** Handles `hello` on a v2 connection. Resumes an existing session when the token matches. */
  handleHello(connectionId: string, transport: GatewayTransport, message: HelloV2, deferResumeState = false): HelloResult {
    const now = this.now();
    if (message.resume) {
      for (const existing of this.sessions.values()) {
        if (existing.resumeToken === message.resume) {
          existing.connected = true;
          existing.transport = transport;
          existing.connectionId = connectionId;
          existing.name = message.name || existing.name;
          existing.client = message.client;
          existing.disconnectedAt = 0;
          existing.graceDeadline = 0;
          if (!existing.profileKey && message.profileKey) existing.profileKey = message.profileKey;
          const room = existing.roomCode ? this.rooms.get(existing.roomCode) : undefined;
          if (!room) existing.roomCode = null;
          this.logger?.info("Player resumed session", { playerId: existing.playerId, roomCode: existing.roomCode });
          if (!deferResumeState) this.sendResumeState(existing, room);
          return { playerId: existing.playerId, resumeToken: existing.resumeToken, name: existing.name, resumed: true, roomCode: existing.roomCode };
        }
      }
    }
    const playerId = `p_${this.randomHex(4)}`;
    const resumeToken = this.randomHex(18);
    const session: Session = {
      playerId,
      name: message.name,
      resumeToken,
      client: message.client,
      connectionId,
      transport,
      connected: true,
      roomCode: null,
      heroId: "",
      ready: false,
      createdAt: now,
      disconnectedAt: 0,
      graceDeadline: 0,
      profileKey: message.profileKey ?? "",
    };
    this.sessions.set(playerId, session);
    return { playerId, resumeToken, name: session.name, resumed: false, roomCode: null };
  }

  /** Sends the room / mission state for a resumed session (called after the welcome). */
  sendResumeStateFor(playerId: string): void {
    const session = this.sessions.get(playerId);
    if (!session) return;
    const room = session.roomCode ? this.rooms.get(session.roomCode) : undefined;
    this.sendResumeState(session, room);
  }

  private sendResumeState(session: Session, room: Room | undefined): void {
    if (!room) return;
    this.send(session, this.roomStateMessage(room));
    if (room.state === "active" && room.sim) {
      if (!room.sim.players.has(session.playerId)) {
        // The player was removed from the mission while away; the room moves on without them.
        return;
      }
      room.sim.setPlayerConnected(session.playerId, true);
      this.send(session, this.missionStartMessage(room, true));
    } else if (room.state === "results" && room.lastResult) {
      this.send(session, room.lastResult);
      if (room.nextConfirm) this.send(session, this.nextStatusMessage(room, session.playerId, false));
    }
    this.broadcastRoomState(room);
  }

  handleDisconnect(playerId: string, connectionId?: string): void {
    const session = this.sessions.get(playerId);
    if (!session) return;
    // A resumed session may still have an older socket closing late; only the close of
    // the connection that currently owns the session counts as a disconnect.
    if (connectionId !== undefined && session.connectionId !== connectionId) return;
    if (!session.transport && !session.connected) return;
    const now = this.now();
    session.connected = false;
    session.transport = null;
    session.disconnectedAt = now;
    const room = session.roomCode ? this.rooms.get(session.roomCode) : undefined;
    if (!room) {
      this.sessions.delete(playerId);
      return;
    }
    const rules = this.rules();
    const graceSeconds = room.state === "active" ? rules.reconnectGraceSeconds : rules.lobbyDisconnectGraceSeconds;
    session.graceDeadline = now + Math.max(0, graceSeconds) * 1000;
    if (room.state === "active" && room.sim) {
      this.persistProfileFromSim(room, playerId);
      room.sim.setPlayerConnected(playerId, false);
    }
    this.migrateHostIfNeeded(room);
    this.broadcastRoomState(room);
    this.refreshNextConfirm(room);
    this.logger?.info("Player disconnected", { playerId, roomCode: room.code, graceSeconds });
  }

  // -------------------------------------------------------------------------
  // Helpers
  // -------------------------------------------------------------------------

  private rules(): { reconnectGraceSeconds: number; lobbyDisconnectGraceSeconds: number } {
    const r = this.data.balance.rules;
    return {
      reconnectGraceSeconds: typeof r.reconnectGraceSeconds === "number" ? r.reconnectGraceSeconds : 45,
      lobbyDisconnectGraceSeconds: typeof r.lobbyDisconnectGraceSeconds === "number" ? r.lobbyDisconnectGraceSeconds : 120,
    };
  }

  private heroIds(): string[] {
    return this.data.heroes.heroes.map((h) => h.id);
  }

  private defaultHeroId(taken: Set<string>): string {
    const ids = this.heroIds();
    for (const id of ids) if (!taken.has(id)) return id;
    return ids[0] ?? "archer";
  }

  private generateRoomCode(): string {
    for (let attempt = 0; attempt < MAX_ROOM_CREATE_ATTEMPTS; attempt += 1) {
      let code = "";
      for (let i = 0; i < ROOM_CODE_LENGTH; i += 1) code += ROOM_CODE_ALPHABET[this.randomInt(ROOM_CODE_ALPHABET.length)];
      if (!this.rooms.has(code)) return code;
    }
    throw new Error("Could not allocate a unique room code");
  }

  private connectedPlayers(room: Room): Session[] {
    const out: Session[] = [];
    for (const id of room.players) {
      const s = this.sessions.get(id);
      if (s && s.connected) out.push(s);
    }
    return out;
  }

  roomStateMessage(room: Room): RoomStateV2 {
    return {
      type: "room.state",
      room: {
        code: room.code,
        state: room.state,
        hostId: room.hostId,
        missionId: room.missionId,
        allowDuplicateHeroes: room.allowDuplicateHeroes,
        maxPlayers: room.maxPlayers,
        since: room.since,
        players: [
          ...room.players.map((id, index) => {
            const s = this.sessions.get(id);
            return {
              id,
              name: s?.name ?? "Player",
              heroId: s?.heroId ?? "",
              ready: Boolean(s?.ready),
              connected: Boolean(s?.connected),
              isHost: id === room.hostId,
              slot: index,
            };
          }),
          // CPU companions fill the empty seats after the human players.
          ...room.cpus.map((cpu, index) => ({
            id: cpu.id,
            name: cpu.name,
            heroId: cpu.heroId,
            ready: true,
            connected: true,
            isHost: false,
            slot: room.players.length + index,
            isCpu: true,
          })),
        ],
      },
    };
  }

  private broadcastRoomState(room: Room): void {
    const msg = this.roomStateMessage(room);
    for (const id of room.players) this.send(this.sessions.get(id), msg);
  }

  private missionStartMessage(room: Room, rejoined = false): MissionStartV2 {
    const sim = room.sim as MissionSim;
    const summary = sim.rulesSummary();
    const players: MissionStartV2["players"] = [];
    for (const id of sim.playerOrder) {
      const p = sim.players.get(id);
      if (!p) continue;
      // Current position, not the original spawn: a reconnecting or rejoining
      // hero starts the client view where the hero is now (next to the party).
      players.push({ id: p.id, name: p.name, heroId: p.heroId, x: Math.round(p.c.position.x * 100) / 100 });
    }
    const start: MissionStartV2 = {
      type: "mission.start",
      missionId: sim.missionId,
      missionName: sim.missionName,
      encounterId: sim.encounterId,
      encounterName: sim.encounterName,
      seed: sim.seed,
      dataVersion: String(this.data.balance.dataVersion ?? "0.1.0"),
      width: sim.width,
      groundY: sim.groundY,
      heroSpawnX: sim.heroSpawnX,
      tickRate: sim.tickRate,
      snapshotRate: sim.snapshotRate,
      interpolationDelayMs: summary.interpolationDelayMs,
      maxPotions: summary.maxPotions,
      potionHealPercent: summary.potionHealPercent,
      potionReviveHpPercent: summary.potionReviveHpPercent,
      reviveHoldSeconds: summary.reviveHoldSeconds,
      reviveRange: summary.reviveRange,
      reviveHpPercent: summary.reviveHpPercent,
      interactRange: summary.interactRange,
      players,
      // Present only when the mission restarted from a checkpoint after a wipe.
      checkpoint: sim.restoredFromCheckpoint ? sim.checkpointInfo() ?? undefined : undefined,
    };
    if (rejoined) start.rejoined = true;
    return start;
  }

  private migrateHostIfNeeded(room: Room): void {
    const current = this.sessions.get(room.hostId);
    if (current && current.connected && room.players.includes(room.hostId)) return;
    const next = this.connectedPlayers(room)[0];
    if (next) {
      if (room.hostId !== next.playerId) {
        room.hostId = next.playerId;
        this.logger?.info("Host migrated", { roomCode: room.code, hostId: room.hostId });
      }
    }
  }

  /** Removes a player from their room (leave, kick, or expired grace). */
  private removeFromRoom(room: Room, playerId: string, reason: string, notifyLeaver: boolean): void {
    const session = this.sessions.get(playerId);
    const index = room.players.indexOf(playerId);
    if (index < 0) return;
    room.players.splice(index, 1);
    if (session) {
      session.roomCode = null;
      session.ready = false;
    }
    if (notifyLeaver && session) {
      this.send(session, { type: "room.closed", reason, message: "You left the party." });
    }
    if (room.sim && room.state === "active") this.persistProfileFromSim(room, playerId);
    if (room.sim && (room.state === "active" || room.state === "results")) {
      room.sim.removePlayer(playerId);
    }
    if (room.players.length === 0) {
      this.rooms.delete(room.code);
      this.logger?.info("Room closed", { roomCode: room.code, reason: "empty" });
      return;
    }
    const hostBefore = room.hostId;
    this.migrateHostIfNeeded(room);
    this.broadcastRoomState(room);
    if (hostBefore !== room.hostId) this.logger?.info("Host migrated", { roomCode: room.code, hostId: room.hostId });
    this.refreshNextConfirm(room);
  }

  // -------------------------------------------------------------------------
  // Client message dispatch
  // -------------------------------------------------------------------------

  handleMessage(playerId: string, message: ClientMessageV2): void {
    const session = this.sessions.get(playerId);
    if (!session) return;
    switch (message.type) {
      case "hello":
        this.sendError(playerId, "already_handshaken", "Hello was already received on this connection.");
        return;
      case "ping":
        return; // Answered directly by the ConnectionHub.
      case "room.create":
        this.createRoom(session);
        return;
      case "room.join":
        this.joinRoom(session, message.code, message.heroId);
        return;
      case "room.leave":
      case "mission.leave":
        this.leaveRoom(session);
        return;
      case "lobby.selectHero":
        this.selectHero(session, message.heroId);
        return;
      case "lobby.ready":
        this.setReady(session, message.ready);
        return;
      case "lobby.start":
        this.startMission(session);
        return;
      case "lobby.addCpu":
        this.addCpu(session, message.heroId);
        return;
      case "lobby.removeCpu":
        this.removeCpu(session, message.cpuId);
        return;
      case "room.list":
        this.sendRoomList(session);
        return;
      case "leaderboard.get":
        this.sendWeeklyBest(session, message.missionId, message.heroId);
        return;
      case "input":
        this.handleInput(session, message);
        return;
      case "mission.retry":
        this.retryMission(session);
        return;
      case "mission.next_confirm":
        this.confirmNextMission(session);
        return;
      case "mission.boss_cutscene":
        this.confirmBossCutscene(session);
        return;
      default:
        return;
    }
  }

  private createRoom(session: Session): void {
    if (session.roomCode) {
      this.sendError(session.playerId, "already_in_room", "You are already in a party.");
      return;
    }
    const now = this.now();
    const rules = this.data.balance.rules;
    const code = this.generateRoomCode();
    const taken = new Set<string>();
    const heroId = this.defaultHeroId(taken);
    session.heroId = heroId;
    session.ready = false;
    const tickRate = rules.serverSimulationRate ?? 30;
    const snapshotRate = rules.snapshotRate ?? 20;
    const room: Room = {
      code,
      state: "lobby",
      hostId: session.playerId,
      missionId: this.defaultMissionId,
      encounterId: this.defaultEncounterId,
      allowDuplicateHeroes: Boolean(rules.allowDuplicateHeroes),
      maxPlayers: Math.min(MAX_PLAYERS, rules.maxPartySize ?? MAX_PLAYERS),
      createdAt: now,
      since: now,
      players: [session.playerId],
      cpus: [],
      companions: new Map(),
      sim: null,
      seed: 0,
      lastTickAt: null,
      tickAccumulatorMs: 0,
      snapshotAccumulatorMs: 0,
      snapshotSeq: 0,
      tickIntervalMs: 1000 / tickRate,
      snapshotIntervalMs: 1000 / snapshotRate,
      lastResult: null,
      checkpoint: null,
      missionsStarted: 0,
      nextConfirm: null,
    };
    this.rooms.set(code, room);
    session.roomCode = code;
    this.totals.roomsCreated += 1;
    this.logger?.info("Room created", { roomCode: code, host: session.playerId, name: session.name });
    this.broadcastRoomState(room);
  }

  private joinRoom(session: Session, code: string, heroIdPreference?: string): void {
    if (session.roomCode) {
      if (session.roomCode === code) {
        const same = this.rooms.get(code);
        if (same) this.broadcastRoomState(same);
        return;
      }
      this.sendError(session.playerId, "already_in_room", "You are already in a party. Leave it before joining another.");
      return;
    }
    const room = this.rooms.get(code);
    if (!room) {
      this.sendError(session.playerId, "room_not_found", `No party exists with room code ${code}. Check the code and try again.`);
      return;
    }
    if (room.state === "active") {
      // Mid-mission rejoin: join the running mission as a drop-in hero.
      this.joinActiveRoom(session, room, heroIdPreference);
      return;
    }
    if (room.state !== "lobby") {
      this.sendError(session.playerId, "mission_running", "This party has already finished its mission.");
      return;
    }
    if (room.players.length + room.cpus.length >= room.maxPlayers) {
      this.sendError(session.playerId, "room_full", `Party ${code} is full (${room.maxPlayers} players maximum).`);
      return;
    }
    const taken = this.takenHeroes(room);
    // A rejoining player keeps the hero they had when it is free; anyone else
    // gets the next free hero.
    const preferred = heroIdPreference && this.freeHeroChoice(room, taken, heroIdPreference);
    const heroId = preferred || (room.allowDuplicateHeroes ? this.heroIds()[0] ?? "archer" : this.defaultHeroId(taken));
    session.heroId = heroId;
    session.ready = false;
    room.players.push(session.playerId);
    session.roomCode = room.code;
    this.logger?.info("Player joined room", { roomCode: room.code, playerId: session.playerId, name: session.name });
    this.broadcastRoomState(room);
  }

  /** The requested hero when it exists and is free in this room, else "". */
  private freeHeroChoice(room: Room, taken: Set<string>, heroId: string): string {
    if (!this.heroIds().includes(heroId)) return "";
    if (!room.allowDuplicateHeroes && taken.has(heroId)) return "";
    return heroId;
  }

  /**
   * Mid-mission rejoin (2026-12-24): a player whose session ended (page reload
   * or connection loss longer than the grace window) joins a running mission
   * again with the room code. The hero appears next to the party at its current
   * position. When every seat is held by CPU companions, the last CPU gives up
   * its seat to the human player.
   */
  private joinActiveRoom(session: Session, room: Room, heroIdPreference?: string): void {
    const sim = room.sim;
    if (!sim || sim.state !== "active") {
      this.sendError(session.playerId, "mission_running", "This party has already finished its mission.");
      return;
    }
    if (room.players.length + room.cpus.length >= room.maxPlayers && room.cpus.length > 0) {
      const cpu = room.cpus.pop();
      if (cpu) {
        room.companions.delete(cpu.id);
        sim.removePlayer(cpu.id);
        this.logger?.info("CPU companion removed for a rejoining player", { roomCode: room.code, cpuId: cpu.id });
      }
    }
    if (room.players.length + room.cpus.length >= room.maxPlayers) {
      this.sendError(session.playerId, "room_full", `Party ${room.code} is full (${room.maxPlayers} players maximum).`);
      return;
    }
    const taken = this.takenHeroes(room);
    const preferred = heroIdPreference ? this.freeHeroChoice(room, taken, heroIdPreference) : "";
    const heroId = preferred || (room.allowDuplicateHeroes ? this.heroIds()[0] ?? "archer" : this.defaultHeroId(taken));
    let potions: number | undefined;
    if (session.profileKey) {
      const stored = this.profiles.potionsFor(session.profileKey);
      if (stored !== null) potions = stored;
    }
    const added = sim.addPlayer({ id: session.playerId, name: session.name, heroId, potions });
    if (!added) {
      this.sendError(session.playerId, "mission_running", "This party has already finished its mission.");
      return;
    }
    session.heroId = heroId;
    session.ready = true;
    room.players.push(session.playerId);
    session.roomCode = room.code;
    this.logger?.info("Player joined running mission", {
      roomCode: room.code,
      playerId: session.playerId,
      name: session.name,
      heroId,
      x: Math.round(added.c.position.x),
    });
    this.broadcastRoomState(room);
    this.send(session, this.missionStartMessage(room, true));
  }

  private leaveRoom(session: Session): void {
    const room = session.roomCode ? this.rooms.get(session.roomCode) : undefined;
    if (!room) {
      session.roomCode = null;
      this.send(session, { type: "room.closed", reason: "left", message: "You are not in a party." });
      return;
    }
    this.removeFromRoom(room, session.playerId, "left", true);
  }

  private selectHero(session: Session, heroId: string): void {
    const room = session.roomCode ? this.rooms.get(session.roomCode) : undefined;
    if (!room) {
      this.sendError(session.playerId, "not_in_room", "Join or create a party first.");
      return;
    }
    if (room.state !== "lobby") {
      this.sendError(session.playerId, "mission_running", "Heroes cannot be changed once the mission has started.");
      return;
    }
    if (!this.heroIds().includes(heroId)) {
      this.sendError(session.playerId, "invalid_hero", `Hero "${heroId}" does not exist.`);
      return;
    }
    if (!room.allowDuplicateHeroes) {
      for (const id of room.players) {
        if (id === session.playerId) continue;
        const other = this.sessions.get(id);
        if (other?.heroId === heroId) {
          this.sendError(session.playerId, "hero_taken", `${other.name} already picked that hero. Choose another.`);
          return;
        }
      }
      const cpu = room.cpus.find((c) => c.heroId === heroId);
      if (cpu) {
        this.sendError(session.playerId, "hero_taken", `CPU companion ${cpu.name} already has that hero. Remove it or pick another hero.`);
        return;
      }
    }
    if (session.heroId !== heroId) session.ready = false;
    session.heroId = heroId;
    this.broadcastRoomState(room);
  }

  /** Heroes already picked by players or CPU companions in the room. */
  private takenHeroes(room: Room): Set<string> {
    const taken = new Set<string>();
    for (const id of room.players) {
      const s = this.sessions.get(id);
      if (s?.heroId) taken.add(s.heroId);
    }
    for (const cpu of room.cpus) taken.add(cpu.heroId);
    return taken;
  }

  /** Phase 10: the host adds a CPU companion into the next empty seat. */
  private addCpu(session: Session, heroId?: string): void {
    const room = session.roomCode ? this.rooms.get(session.roomCode) : undefined;
    if (!room) {
      this.sendError(session.playerId, "not_in_room", "Join or create a party first.");
      return;
    }
    if (room.state !== "lobby") {
      this.sendError(session.playerId, "mission_running", "CPU companions can only be added in the lobby.");
      return;
    }
    if (room.hostId !== session.playerId) {
      this.sendError(session.playerId, "not_host", "Only the party host can add CPU companions.");
      return;
    }
    if (room.players.length + room.cpus.length >= room.maxPlayers) {
      this.sendError(session.playerId, "room_full", `The party is full (${room.maxPlayers} seats maximum).`);
      return;
    }
    let chosen = heroId ?? "";
    if (chosen !== "") {
      if (!this.heroIds().includes(chosen)) {
        this.sendError(session.playerId, "invalid_hero", `Hero "${chosen}" does not exist.`);
        return;
      }
      if (!room.allowDuplicateHeroes && this.takenHeroes(room).has(chosen)) {
        this.sendError(session.playerId, "hero_taken", "That hero is already taken. Choose another.");
        return;
      }
    } else {
      chosen = room.allowDuplicateHeroes ? this.heroIds()[0] ?? "archer" : this.defaultCpuHero(this.takenHeroes(room));
    }
    let n = 1;
    while (room.cpus.some((c) => c.id === `cpu_${n}`)) n += 1;
    const cpu: CpuCompanion = { id: `cpu_${n}`, name: `CPU ${n}`, heroId: chosen };
    room.cpus.push(cpu);
    this.logger?.info("CPU companion added", { roomCode: room.code, cpuId: cpu.id, heroId: cpu.heroId });
    this.broadcastRoomState(room);
  }

  /** Phase 10: the host removes a CPU companion from the party. */
  private removeCpu(session: Session, cpuId: string): void {
    const room = session.roomCode ? this.rooms.get(session.roomCode) : undefined;
    if (!room) {
      this.sendError(session.playerId, "not_in_room", "Join or create a party first.");
      return;
    }
    if (room.state !== "lobby") {
      this.sendError(session.playerId, "mission_running", "CPU companions can only be removed in the lobby.");
      return;
    }
    if (room.hostId !== session.playerId) {
      this.sendError(session.playerId, "not_host", "Only the party host can remove CPU companions.");
      return;
    }
    const index = room.cpus.findIndex((c) => c.id === cpuId);
    if (index < 0) {
      this.sendError(session.playerId, "bad_request", "That CPU companion is not in this party.");
      return;
    }
    const [cpu] = room.cpus.splice(index, 1);
    this.logger?.info("CPU companion removed", { roomCode: room.code, cpuId: cpu?.id ?? cpuId });
    this.broadcastRoomState(room);
  }

  /**
   * Default hero for a CPU companion: ranged and support first (archer, healer,
   * mage) so any party has damage from range and a healer, then the front line.
   */
  private defaultCpuHero(taken: Set<string>): string {
    const ids = this.heroIds();
    const preferred = ["archer", "healer", "mage", "templar", "berserker"];
    for (const id of preferred) {
      if (ids.includes(id) && !taken.has(id)) return id;
    }
    return this.defaultHeroId(taken);
  }

  /** Phase 10: open lobby parties with at least one free seat (the "find a party" list). */
  listRooms(): RoomListEntryV2[] {
    const out: RoomListEntryV2[] = [];
    for (const room of this.rooms.values()) {
      if (room.state !== "lobby") continue;
      const humans = room.players.length;
      const cpus = room.cpus.length;
      const players = humans + cpus;
      if (players >= room.maxPlayers) continue;
      const host = this.sessions.get(room.hostId);
      out.push({ code: room.code, hostName: host?.name ?? "Host", players, humans, cpus, maxPlayers: room.maxPlayers });
    }
    return out;
  }

  private sendRoomList(session: Session): void {
    this.send(session, { type: "room.list", rooms: this.listRooms() });
  }

  /** Replay rewards: the identity a player's weekly best times are stored under. */
  weeklyIdentity(session: Session): string {
    return session.profileKey || `player:${session.playerId}`;
  }

  /** Replay rewards: answers `leaderboard.get` with this week's best-time list. */
  private sendWeeklyBest(session: Session, missionIdInput?: string, heroIdInput?: string): void {
    const missionId = missionIdInput ?? this.defaultMissionId;
    const mission = this.data.missions.missions.find((m) => m.id === missionId);
    if (!mission) {
      this.sendError(session.playerId, "bad_request", `Unknown mission "${missionId}".`);
      return;
    }
    let heroId: string | null = heroIdInput ?? null;
    if (heroId !== null && !this.data.heroes.heroes.some((h) => h.id === heroId)) {
      this.sendError(session.playerId, "bad_request", `Unknown hero "${heroId}".`);
      return;
    }
    heroId = heroId ?? null;
    const list = this.weeklyBest.list(missionId, { heroId, identity: this.weeklyIdentity(session) });
    this.send(session, {
      type: "leaderboard.weekly",
      missionId: list.missionId,
      heroId: list.heroId,
      weekId: list.weekId,
      weekStartMs: list.weekStartMs,
      weekEndMs: list.weekEndMs,
      entries: list.entries,
      total: list.total,
      you: list.you,
    });
  }

  private setReady(session: Session, ready: boolean): void {
    const room = session.roomCode ? this.rooms.get(session.roomCode) : undefined;
    if (!room) {
      this.sendError(session.playerId, "not_in_room", "Join or create a party first.");
      return;
    }
    if (room.state !== "lobby") {
      this.sendError(session.playerId, "mission_running", "The mission has already started.");
      return;
    }
    session.ready = ready;
    this.broadcastRoomState(room);
  }

  private startMission(session: Session): void {
    const room = session.roomCode ? this.rooms.get(session.roomCode) : undefined;
    if (!room) {
      this.sendError(session.playerId, "not_in_room", "Join or create a party first.");
      return;
    }
    if (room.state !== "lobby") {
      this.sendError(session.playerId, "mission_running", "The mission has already started.");
      return;
    }
    if (room.hostId !== session.playerId) {
      this.sendError(session.playerId, "not_host", "Only the party host can start the mission.");
      return;
    }
    const notReady = room.players.filter((id) => !this.sessions.get(id)?.ready);
    if (notReady.length > 0) {
      this.sendError(session.playerId, "not_ready", "Every player must be ready before the mission starts.");
      return;
    }
    this.launchMission(room);
  }

  /**
   * Builds a new mission simulation for the room. `checkpoint` is set only for
   * a retry after a wipe: the party restarts at the current section instead of
   * the start, and two wipes at that checkpoint soften the retry.
   */
  private launchMission(room: Room, options: { checkpoint?: MissionCheckpoint | null } = {}): void {
    const now = this.now();
    const checkpoint = options.checkpoint ?? null;
    const seed = this.randomInt(0x7fffffff) + 1;
    const roster: Array<{ id: string; name: string; heroId: string; potions?: number; cpu?: boolean }> = [];
    for (const id of room.players) {
      const s = this.sessions.get(id);
      if (!s || !s.connected) continue;
      const entry: { id: string; name: string; heroId: string; potions?: number } = {
        id: s.playerId,
        name: s.name,
        heroId: s.heroId ?? this.heroIds()[0] ?? "archer",
      };
      // Phase 7: a stored profile sets how many potions the player carries in.
      if (s.profileKey) {
        const potions = this.profiles.potionsFor(s.profileKey);
        if (potions !== null) entry.potions = potions;
      }
      roster.push(entry);
    }
    // Phase 10: CPU companions fill the remaining seats after the human players.
    for (const cpu of room.cpus) {
      roster.push({ id: cpu.id, name: cpu.name, heroId: cpu.heroId, cpu: true });
    }
    if (roster.length === 0) {
      this.sendError(this.connectedPlayers(room)[0]?.playerId ?? "", "not_ready", "No connected players in the party.");
      return;
    }
    // Disconnected players waiting out their lobby grace are dropped at launch; they can
    // rejoin the same room code while the mission is running only through their own session,
    // so detach them cleanly from the party.
    const connectedIds = new Set(roster.map((r) => r.id));
    for (const id of room.players) {
      if (connectedIds.has(id)) continue;
      const waiting = this.sessions.get(id);
      if (waiting) {
        waiting.roomCode = null;
        waiting.ready = false;
      }
    }
    // room.players stays humans-only; the CPU companions live in room.cpus and join the sim roster.
    const cpuIds = new Set(room.cpus.map((c) => c.id));
    room.players = roster.filter((r) => !cpuIds.has(r.id)).map((r) => r.id);
    const sim = new MissionSim(this.data, { encounterId: room.encounterId, missionId: room.missionId, seed, players: roster, tickRate: 30, snapshotRate: 20, checkpoint: checkpoint ?? undefined });
    room.sim = sim;
    // CPU companions are driven with the same inputs a client sends (see driveCompanions).
    room.companions = new Map();
    for (const cpu of room.cpus) {
      if (sim.players.has(cpu.id)) room.companions.set(cpu.id, new CompanionController(sim, cpu.id, cpu.heroId));
    }
    room.seed = seed;
    room.state = "active";
    room.since = now;
    room.lastResult = null;
    room.checkpoint = checkpoint;
    room.nextConfirm = null;
    room.lastTickAt = now;
    room.tickAccumulatorMs = 0;
    room.snapshotAccumulatorMs = 0;
    room.snapshotSeq = 0;
    room.missionsStarted += 1;
    this.totals.missionsStarted += 1;
    this.logger?.info("Mission started", { roomCode: room.code, seed, players: roster.length, missionId: room.missionId });
    this.broadcastRoomState(room);
    const startMsg = this.missionStartMessage(room);
    for (const s of this.connectedPlayers(room)) this.send(s, startMsg);
  }

  private handleInput(session: Session, message: InputV2): void {
    const room = session.roomCode ? this.rooms.get(session.roomCode) : undefined;
    if (!room || room.state !== "active" || !room.sim) return;
    room.sim.queueInput(session.playerId, {
      seq: message.seq,
      move: message.move,
      aimX: message.aimX,
      aimY: message.aimY,
      jump: message.jump,
      primary: message.primary,
      ability: message.ability,
      potion: message.potion,
      interact: message.interact,
      revive: message.revive,
      crouch: message.crouch === true,
      block: message.block === true,
      dash: message.dash === true,
    });
  }

  /** A player finished (or skipped) the boss arrival cutscene; the sim holds the fight until all confirm. */
  private confirmBossCutscene(session: Session): void {
    const room = session.roomCode ? this.rooms.get(session.roomCode) : undefined;
    if (!room || room.state !== "active" || !room.sim) return;
    room.sim.ackBossCutscene(session.playerId);
  }

  private retryMission(session: Session): void {
    const room = session.roomCode ? this.rooms.get(session.roomCode) : undefined;
    if (!room) {
      this.sendError(session.playerId, "not_in_room", "Join or create a party first.");
      return;
    }
    if (room.state !== "results") {
      this.sendError(session.playerId, "mission_running", "The mission is still running.");
      return;
    }
    // Retry keeps the party and hero choices; everyone still connected plays again.
    // After a wipe the retry restarts at the checkpoint of the current section
    // (not the start); after a success the replay starts a fresh mission.
    const fromWipe = room.lastResult?.result === "failed";
    const checkpoint = fromWipe && room.sim ? room.sim.checkpointForRetry() : null;
    if (checkpoint) {
      this.logger?.info("Mission retry from checkpoint", {
        roomCode: room.code,
        sectionId: checkpoint.sectionId,
        wipes: checkpoint.wipes,
        soften: checkpoint.soften,
      });
    }
    for (const id of room.players) {
      const s = this.sessions.get(id);
      if (s) s.ready = true;
    }
    this.launchMission(room, { checkpoint });
  }

  // -------------------------------------------------------------------------
  // Tick: graces, simulation, snapshots, results
  // -------------------------------------------------------------------------

  tick(nowMs: number = this.now()): void {
    // 1. Expire disconnect grace windows.
    for (const session of [...this.sessions.values()]) {
      if (!session.connected && session.graceDeadline > 0 && nowMs >= session.graceDeadline) {
        const room = session.roomCode ? this.rooms.get(session.roomCode) : undefined;
        if (room) {
          this.logger?.info("Grace expired; removing player", { playerId: session.playerId, roomCode: room.code });
          this.removeFromRoom(room, session.playerId, "grace_expired", false);
        }
        this.sessions.delete(session.playerId);
      }
    }
    // 2. Advance active missions.
    for (const room of [...this.rooms.values()]) {
      if (room.state !== "active" || !room.sim) continue;
      const sim = room.sim;
      if (room.lastTickAt === null) room.lastTickAt = nowMs;
      const elapsed = Math.max(0, Math.min(MAX_CATCHUP_MS, nowMs - room.lastTickAt));
      room.lastTickAt = nowMs;
      room.tickAccumulatorMs += elapsed;
      const tickMs = room.tickIntervalMs;
      let steps = 0;
      while (room.tickAccumulatorMs >= tickMs - 0.001 && steps < 12) {
        room.tickAccumulatorMs -= tickMs;
        steps += 1;
        this.driveCompanions(room, sim);
        sim.step(tickMs / 1000);
        room.snapshotAccumulatorMs += tickMs;
        if (room.snapshotAccumulatorMs >= room.snapshotIntervalMs - 0.001) {
          room.snapshotAccumulatorMs -= room.snapshotIntervalMs;
          this.sendSnapshot(room);
        }
        if (sim.state !== "active") break;
      }
      if (sim.state !== "active") {
        this.finishMission(room, nowMs);
      }
    }
  }

  /**
   * Phase 10: feeds every CPU companion its next 30 Hz input. During the boss
   * arrival cutscene the CPU confirms at once (it has no video to watch), so
   * the hold waits only for the human players.
   */
  private driveCompanions(room: Room, sim: MissionSim): void {
    if (room.companions.size === 0) return;
    for (const [cpuId, controller] of room.companions) {
      if (!sim.players.has(cpuId)) continue;
      if (sim.bossIntroHold) sim.ackBossCutscene(cpuId);
      else sim.queueInput(cpuId, controller.nextInput());
    }
  }

  private sendSnapshot(room: Room): void {
    const sim = room.sim;
    if (!sim) return;
    room.snapshotSeq += 1;
    const events = sim.drainEvents();
    for (const session of this.connectedPlayers(room)) {
      const sp = sim.players.get(session.playerId);
      if (!sp || !sp.connected) continue;
      this.send(session, sim.snapshotFor(session.playerId, room.snapshotSeq, events));
    }
  }

  /** Phase 7: stores the potions a player currently carries when they leave mid-mission. */
  private persistProfileFromSim(room: Room, playerId: string): void {
    const s = this.sessions.get(playerId);
    if (!s || !s.profileKey || !room.sim || !room.sim.players.has(playerId)) return;
    const snap = room.sim.profileSnapshot(playerId);
    if (!snap) return;
    this.profiles.applyMissionSnapshot(s.profileKey, { potions: snap.potions });
  }

  private finishMission(room: Room, nowMs: number): void {
    const sim = room.sim;
    if (!sim) return;
    // Flush the last snapshot so clients see the final tick before the result card.
    this.sendSnapshot(room);
    const outcome: "success" | "failed" = sim.state === "success" ? "success" : "failed";
    const stats = sim.finishStats();
    const result: MissionResultV2 = {
      type: "mission.result",
      result: outcome,
      reason: sim.failReason,
      stats,
    };
    // Co-op safety net: a failed mission tells the party where the retry restarts
    // and whether the next retry is softened (after two wipes at this checkpoint).
    if (outcome === "failed") {
      const nextRetry = sim.checkpointForRetry();
      if (nextRetry) result.checkpoint = checkpointInfoFrom(nextRetry);
    }
    // Phase 7: server-validated persistence. The profile records the potions the
    // authoritative simulation says the player kept, XP from the mission stats,
    // the completion and any future items picked up during the mission.
    const progress: MissionProgressV2[] = [];
    const mission = this.data.missions.missions.find((m) => m.id === room.missionId);
    // Replay rewards: medals and rank for the run, from the mission medal rules.
    const weeklyMedals =
      outcome === "success"
        ? evaluateMedals(mission?.medals, {
            seconds: stats.durationSeconds,
            civiliansRescued: stats.civiliansRescued,
            containersOpened: stats.containersOpened,
            downs: stats.downs,
          })
        : null;
    for (const id of sim.playerOrder) {
      const s = this.sessions.get(id);
      const snap = sim.profileSnapshot(id);
      if (!s || !snap) continue;
      // Replay rewards: every successful online run enters this week's best-time list.
      if (outcome === "success" && s.heroId) {
        this.weeklyBest.record({
          missionId: room.missionId,
          heroId: s.heroId,
          name: s.name,
          identity: this.weeklyIdentity(s),
          seconds: stats.durationSeconds,
          rank: weeklyMedals?.rank ?? "D",
          score: weeklyMedals?.score ?? 0,
        });
      }
      if (!s.profileKey) continue;
      const recorded = this.profiles.recordMission(s.profileKey, {
        missionId: room.missionId,
        heroId: s.heroId ?? "",
        result: outcome,
        seconds: stats.durationSeconds,
        stats: {
          banditsDefeated: stats.banditsDefeated,
          civiliansRescued: stats.civiliansRescued,
          containersOpened: stats.containersOpened,
          pickupsCollected: snap.pickupsCollected,
          downs: stats.downs,
        },
        potions: snap.potions,
        futureUnlocks: snap.futureUnlocks,
      });
      progress.push({
        playerId: id,
        xpGained: recorded.xpGained,
        xp: recorded.profile.xp,
        level: recorded.profile.level,
        levelUp: recorded.levelUp,
        potions: recorded.profile.potions,
        unlockedHeroes: [...recorded.profile.unlockedHeroes],
        futureUnlocks: { ...recorded.profile.futureUnlocks },
        ...(recorded.heroRecord
          ? {
              heroId: s.heroId ?? "",
              rank: recorded.heroRecord.rank,
              rankTitle: recorded.heroRecord.rankTitle,
              score: recorded.heroRecord.score,
              bestSeconds: recorded.heroRecord.bestSeconds,
              newBestTime: Boolean(recorded.newBestTime),
              newBestScore: Boolean(recorded.newBestScore),
            }
          : {}),
      });
    }
    if (progress.length > 0) result.progress = progress;
    room.state = "results";
    room.since = nowMs;
    room.lastResult = result;
    room.lastTickAt = null;
    room.tickAccumulatorMs = 0;
    room.snapshotAccumulatorMs = 0;
    if (result.result === "success") this.totals.missionsCompleted += 1;
    else this.totals.missionsFailed += 1;
    this.logger?.info("Mission finished", { roomCode: room.code, result: result.result, reason: result.reason, stats: result.stats });
    this.broadcastRoomState(room);
    for (const s of this.connectedPlayers(room)) this.send(s, result);
    if (result.result === "success") this.beginNextConfirm(room);
    else room.nextConfirm = null;
  }

  // -------------------------------------------------------------------------
  // Phase 6: Next Mission confirm vote (every connected player must confirm)
  // -------------------------------------------------------------------------

  /** Opens the Next Mission vote for the finished mission (data-driven). */
  private beginNextConfirm(room: Room): void {
    const mission = this.data.missions.missions.find((m) => m.id === room.missionId);
    const rawNext: string | null = mission?.nextMissionId ?? null;
    const nextMission = rawNext ? this.data.missions.missions.find((m) => m.id === rawNext) ?? null : null;
    room.nextConfirm = {
      active: true,
      missionId: room.missionId,
      nextMissionId: nextMission ? nextMission.id : null,
      nextMissionName: nextMission ? nextMission.name : "",
      confirmed: new Map(),
      order: [],
      allConfirmed: false,
      comingSoon: false,
      loadRequested: false,
      loadCount: 0,
      duplicates: 0,
    };
    this.broadcastNextStatus(room, "", false);
  }

  private nextStatusMessage(room: Room, requestedBy: string, duplicate: boolean): MissionNextStatusV2 {
    const nc = room.nextConfirm;
    const confirmed = nc ? nc.order.map((id) => ({ playerId: id, name: nc.confirmed.get(id) ?? id })) : [];
    return {
      type: "mission.next_status",
      active: Boolean(nc && nc.active),
      missionId: nc?.missionId ?? room.missionId,
      nextMissionId: nc?.nextMissionId ?? null,
      nextMissionName: nc?.nextMissionName ?? "",
      confirmed,
      requiredCount: this.connectedPlayers(room).length,
      allConfirmed: Boolean(nc?.allConfirmed),
      comingSoon: Boolean(nc?.comingSoon),
      loadRequested: Boolean(nc?.loadRequested),
      loadCount: nc?.loadCount ?? 0,
      duplicate,
      requestedBy,
    };
  }

  private broadcastNextStatus(room: Room, requestedBy: string, duplicate: boolean): void {
    if (!room.nextConfirm) return;
    const msg = this.nextStatusMessage(room, requestedBy, duplicate);
    for (const s of this.connectedPlayers(room)) this.send(s, msg);
  }

  /**
   * A player confirms NEXT MISSION. Duplicate confirms are ignored (they never
   * count twice and never load twice). The next mission loads only when every
   * connected player has confirmed and the mission data has a nextMissionId;
   * otherwise the state becomes comingSoon (MORE MISSIONS COMING SOON).
   */
  private confirmNextMission(session: Session): void {
    const room = session.roomCode ? this.rooms.get(session.roomCode) : undefined;
    if (!room) {
      this.sendError(session.playerId, "not_in_room", "Join or create a party first.");
      return;
    }
    if (room.state !== "results") {
      this.sendError(session.playerId, "mission_running", "The mission is still running.");
      return;
    }
    if (!room.nextConfirm) {
      if (room.lastResult && room.lastResult.result === "success") this.beginNextConfirm(room);
      else {
        this.sendError(session.playerId, "not_ready", "Next Mission is only available after a successful mission.");
        return;
      }
    }
    const nc = room.nextConfirm as NextConfirmState;
    let duplicate = false;
    if (nc.confirmed.has(session.playerId)) {
      duplicate = true;
      nc.duplicates += 1;
    } else {
      nc.confirmed.set(session.playerId, session.name);
      nc.order.push(session.playerId);
    }
    const connected = this.connectedPlayers(room);
    nc.allConfirmed = connected.length > 0 && connected.every((s) => nc.confirmed.has(s.playerId));
    let loadNow = false;
    if (nc.allConfirmed) {
      if (!nc.nextMissionId) {
        nc.comingSoon = true;
      } else if (!nc.loadRequested) {
        nc.loadRequested = true;
        nc.loadCount += 1;
        loadNow = true;
      }
    } else {
      nc.comingSoon = false;
    }
    this.logger?.info("Next Mission confirm", {
      roomCode: room.code, playerId: session.playerId, duplicate,
      confirmed: nc.confirmed.size, connected: connected.length, allConfirmed: nc.allConfirmed,
      comingSoon: nc.comingSoon, nextMissionId: nc.nextMissionId, loadNow,
    });
    this.broadcastNextStatus(room, session.playerId, duplicate);
    if (loadNow) this.launchNextMission(room);
  }

  /** Loads the next mission of the finished one (only when data defines it). */
  private launchNextMission(room: Room): void {
    const nc = room.nextConfirm;
    if (!nc || !nc.nextMissionId) return;
    const nextMission = this.data.missions.missions.find((m) => m.id === nc.nextMissionId);
    if (!nextMission) return;
    room.missionId = nextMission.id;
    const encounterId = (nextMission as { encounterId?: string }).encounterId;
    if (typeof encounterId === "string" && this.data.encounters.encounters.some((e) => e.id === encounterId)) {
      room.encounterId = encounterId;
    }
    for (const id of room.players) {
      const s = this.sessions.get(id);
      if (s) s.ready = true;
    }
    this.launchMission(room);
  }

  /** Recomputes the vote after a player leaves or disconnects during the results. */
  private refreshNextConfirm(room: Room): void {
    const nc = room.nextConfirm;
    if (!nc || !nc.active || room.state !== "results") return;
    const connected = this.connectedPlayers(room);
    const ids = new Set(connected.map((s) => s.playerId));
    for (const id of [...nc.order]) {
      if (!ids.has(id)) {
        nc.confirmed.delete(id);
        nc.order = nc.order.filter((x) => x !== id);
      }
    }
    nc.allConfirmed = connected.length > 0 && connected.every((s) => nc.confirmed.has(s.playerId));
    nc.comingSoon = nc.allConfirmed && !nc.nextMissionId;
    this.broadcastNextStatus(room, "", false);
  }
}

export { PROTOCOL_VERSION_V2, WS_SUBPROTOCOL_V2 };
