/**
 * Realmbreakers protocol v2 - multiplayer (Phase 5).
 *
 * Subprotocol `realmbreakers.v2` on the same `/ws` endpoint. The Phase 0
 * proof (`realmbreakers.v1`, shared/protocol/v1.ts) stays unchanged and is
 * still accepted by the server.
 *
 * Rules of the wire contract:
 * - Every message is a JSON object with a string `type`.
 * - Client -> server messages are validated strictly (unknown keys rejected,
 *   ranges checked) before they reach the room or simulation code.
 * - The server never trusts client-sent HP, mana, position, cooldowns, damage,
 *   loot or mission outcomes. Clients send input intentions only.
 * - Server -> client messages carry authoritative state: room state, mission
 *   start, 20 Hz snapshots with sequenced events, mission result.
 */

export const PROTOCOL_VERSION_V2 = 2 as const;
export const WS_SUBPROTOCOL_V2 = "realmbreakers.v2" as const;

export const ROOM_CODE_LENGTH = 6;
export const ROOM_CODE_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";
export const MAX_PLAYERS = 4;
export const V2_MAX_MESSAGE_BYTES = 16 * 1024;
export const V2_RATE_LIMIT_MAX_MESSAGES = 80;
/** Extra time the server waits for the next input before repeating the last one. */
export const INPUT_REPEAT_GRACE_MS = 250;

export type RoomPhase = "lobby" | "loading" | "active" | "results";

export const V2_ERROR_CODES = [
  "invalid_json",
  "invalid_message",
  "handshake_required",
  "already_handshaken",
  "rate_limited",
  "unsupported_frame",
  "bad_request",
  "room_not_found",
  "room_full",
  "already_in_room",
  "not_in_room",
  "not_host",
  "not_ready",
  "invalid_hero",
  "hero_taken",
  "mission_running",
  "not_in_mission",
] as const;

export type V2ErrorCode = (typeof V2_ERROR_CODES)[number];

// ---------------------------------------------------------------------------
// Client -> server
// ---------------------------------------------------------------------------

export interface HelloV2 {
  type: "hello";
  protocol: typeof PROTOCOL_VERSION_V2;
  name: string;
  client: string;
  /** Optional resume token from an earlier `welcome` (same browser tab). */
  resume?: string;
  /**
   * Phase 7: stable key for the server-validated player profile (potions,
   * progression, unlocked heroes, completed missions, future unlocks). The
   * client generates it locally and keeps it; the server owns the profile.
   */
  profileKey?: string;
}

export interface PingV2 {
  type: "ping";
  seq: number;
  clientTime: number;
}

export interface RoomCreateV2 {
  type: "room.create";
}

export interface RoomJoinV2 {
  type: "room.join";
  code: string;
  /**
   * Mid-mission rejoin (2026-12-24): optional hero the joining player had
   * before. The server keeps it when it is free, else gives the next free hero.
   */
  heroId?: string;
}

export interface RoomLeaveV2 {
  type: "room.leave";
}

export interface LobbySelectHeroV2 {
  type: "lobby.selectHero";
  heroId: string;
}

export interface LobbyReadyV2 {
  type: "lobby.ready";
  ready: boolean;
}

export interface LobbyStartV2 {
  type: "lobby.start";
}

/** Phase 10: ask the server for the open lobby parties (the "find a party" list). */
export interface RoomListRequestV2 {
  type: "room.list";
}

/** Phase 10: the host adds a CPU companion to the next empty seat (hero picked by the server when omitted). */
export interface LobbyAddCpuV2 {
  type: "lobby.addCpu";
  heroId?: string;
}

/** Phase 10: the host removes a CPU companion from the party. */
export interface LobbyRemoveCpuV2 {
  type: "lobby.removeCpu";
  cpuId: string;
}

/**
 * Replay rewards: ask for this week's best-time list. Both fields are
 * optional: no missionId asks for the server's default mission (Mission 1),
 * no heroId lists all heroes.
 */
export interface LeaderboardGetV2 {
  type: "leaderboard.get";
  missionId?: string;
  heroId?: string;
}

/**
 * Player input. Sent at 30 Hz (and on change). `move` is held; `revive` is
 * held; `jump`, `primary`, `ability`, `potion`, `interact` are press edges
 * for the current tick. `aimX`/`aimY` is the cursor world position.
 */
export interface InputV2 {
  type: "input";
  seq: number;
  move: -1 | 0 | 1;
  aimX: number;
  aimY: number;
  jump: boolean;
  primary: boolean;
  ability: boolean;
  potion: boolean;
  interact: boolean;
  revive: boolean;
  /** Held Down/Crouch input. Crouch + Jump drops through a one-way deck (optional, default false). */
  crouch?: boolean;
  /** Held Block input (right mouse button). Drains stamina while held (optional, default false). */
  block?: boolean;
  /** Dash press edge (Shift). Spends stamina and moves toward `aimX` (optional, default false). */
  dash?: boolean;
}

export interface MissionRetryV2 {
  type: "mission.retry";
}

export interface MissionLeaveV2 {
  type: "mission.leave";
}

/** Phase 6: a player confirms NEXT MISSION on the result screen. */
export interface MissionNextConfirmV2 {
  type: "mission.next_confirm";
}

/**
 * A player has finished (or skipped) the boss arrival cutscene. The server
 * holds the boss fight until every connected player has confirmed, or until
 * the encounter's boss.cutscene.holdSeconds runs out.
 */
export interface MissionBossCutsceneV2 {
  type: "mission.boss_cutscene";
}

export type ClientMessageV2 =
  | HelloV2
  | PingV2
  | RoomCreateV2
  | RoomJoinV2
  | RoomLeaveV2
  | LobbySelectHeroV2
  | LobbyReadyV2
  | LobbyStartV2
  | RoomListRequestV2
  | LobbyAddCpuV2
  | LobbyRemoveCpuV2
  | InputV2
  | MissionRetryV2
  | MissionLeaveV2
  | MissionNextConfirmV2
  | MissionBossCutsceneV2
  | LeaderboardGetV2;

// ---------------------------------------------------------------------------
// Server -> client
// ---------------------------------------------------------------------------

export interface ServerInfoV2 {
  name: string;
  mode: "multiplayer";
  tickRate: number;
  snapshotRate: number;
  maxPartySize: number;
}

export interface WelcomeV2 {
  type: "welcome";
  protocol: typeof PROTOCOL_VERSION_V2;
  subprotocol: typeof WS_SUBPROTOCOL_V2;
  connectionId: string;
  displayName: string;
  serverTime: number;
  /** Stable player id for this session (used in snapshots and events). */
  playerId: string;
  /** Secret token the same browser tab sends in `hello.resume` to reconnect. */
  resumeToken: string;
  server: ServerInfoV2;
  message: string;
}

export interface PongV2 {
  type: "pong";
  seq: number;
  clientTime: number;
  serverTime: number;
}

export interface ErrorV2 {
  type: "error";
  code: V2ErrorCode;
  message: string;
}

export interface RoomPlayer {
  id: string;
  name: string;
  heroId: string;
  ready: boolean;
  connected: boolean;
  isHost: boolean;
  slot: number;
  /** True for a server-side CPU companion filling an empty seat (absent for human players). */
  isCpu?: boolean;
}

/** One open lobby party in the "find a party" list (Phase 10). */
export interface RoomListEntryV2 {
  code: string;
  hostName: string;
  /** Seats in use: humans + CPU companions. */
  players: number;
  humans: number;
  cpus: number;
  maxPlayers: number;
}

/** Phase 10: answer to `room.list` with the open lobby parties that have a free seat. */
export interface RoomListV2 {
  type: "room.list";
  rooms: RoomListEntryV2[];
}

export interface RoomStateV2 {
  type: "room.state";
  room: {
    code: string;
    state: RoomPhase;
    hostId: string;
    missionId: string;
    allowDuplicateHeroes: boolean;
    maxPlayers: number;
    players: RoomPlayer[];
    /** Server time (Unix ms) when the current state began. */
    since: number;
  };
}

export interface RoomClosedV2 {
  type: "room.closed";
  reason: string;
  message: string;
}

export interface MissionStartPlayer {
  id: string;
  name: string;
  heroId: string;
  x: number;
}

/**
 * Checkpoint summary for the co-op safety nets.
 * - `mission.start`: present only when the mission restarted from a checkpoint.
 * - snapshot `mission.checkpoint`: the checkpoint of the current section and the
 *   help active in this attempt (`soften` 1 = -20% enemy HP and +1 potion).
 * - failed `mission.result`: the next retry. `wipes` includes the wipe that just
 *   happened; `soften`/`enemyHpPercent`/`bonusPotions` are what the next retry gets.
 */
export interface CheckpointInfoV2 {
  sectionIndex: number;
  sectionId: string;
  sectionName: string;
  wipes: number;
  soften: number;
  enemyHpPercent: number;
  bonusPotions: number;
}

export interface MissionStartV2 {
  type: "mission.start";
  missionId: string;
  missionName: string;
  encounterId: string;
  encounterName: string;
  seed: number;
  dataVersion: string;
  width: number;
  groundY: number;
  heroSpawnX: number;
  tickRate: number;
  snapshotRate: number;
  interpolationDelayMs: number;
  maxPotions: number;
  potionHealPercent: number;
  potionReviveHpPercent: number;
  reviveHoldSeconds: number;
  reviveRange: number;
  reviveHpPercent: number;
  interactRange: number;
  players: MissionStartPlayer[];
  /** Present when this mission restart came from a checkpoint after a wipe. */
  checkpoint?: CheckpointInfoV2;
  /**
   * True when this mission.start is a reconnect or drop-in rejoin into a
   * running mission (the client skips the intro cutscene and shows REJOINED).
   */
  rejoined?: boolean;
}

export interface SnapshotPlayer {
  id: string;
  heroId: string;
  name: string;
  x: number;
  y: number;
  facing: number;
  hp: number;
  maxHp: number;
  mana: number;
  maxMana: number;
  alive: boolean;
  downed: boolean;
  onGround: boolean;
  connected: boolean;
  shield: number;
  potions: number;
  moveSpeed: number;
  anim: string;
  frozen: boolean;
  stunned: boolean;
  slowPercent: number;
  buffs: Array<{ id: string; name: string; remaining: number; color: string }>;
  cooldowns: Record<string, number>;
  /** Current stamina and maximum stamina (heroes only; 0 for actors without a pool). */
  stamina: number;
  maxStamina: number;
  /** True while the hero holds the stamina Block. */
  blocking: boolean;
  /** True while a Dash burst is active. */
  dashing: boolean;
}

export interface SnapshotEnemy {
  id: string;
  enemyId: string;
  name: string;
  tier: string;
  wave: string;
  x: number;
  y: number;
  facing: number;
  hp: number;
  maxHp: number;
  alive: boolean;
  state: string;
  anim: string;
  telegraph: number;
  pendingAttack: string;
  pendingKind: string;
  attackRadius: number;
  lastAttack: string;
  frozen: boolean;
  stunned: boolean;
  buffs: Array<{ id: string; name: string; remaining: number; color: string }>;
}

export interface SnapshotProjectile {
  id: number;
  ownerId: string;
  team: string;
  abilityId: string;
  x: number;
  y: number;
  dirX: number;
  dirY: number;
  speed: number;
  radius: number;
  vfx: string;
  color: string;
}

export interface SnapshotArea {
  id: number;
  ownerId: string;
  abilityId: string;
  x: number;
  y: number;
  radius: number;
  remaining: number;
  duration: number;
  ticksDone: number;
  ticksTotal: number;
  vfx: string;
  color: string;
}

export interface SnapshotCivilian {
  id: string;
  name: string;
  role: string;
  typeId: string;
  x: number;
  y: number;
  state: string;
  phase: string;
  ropeHp: number;
  ropeMax: number;
  indicator: boolean;
  anim: string;
  claims: number;
  claimedBy: string;
  resumeAnim: boolean;
  reward: { kind: string; name: string; color: string; buffId?: string } | null;
}

export interface SnapshotContainer {
  id: string;
  containerId: string;
  name: string;
  x: number;
  y: number;
  width: number;
  height: number;
  alive: boolean;
  openMethod: string;
  interactHoldSeconds: number;
  holdProgress: number;
}

export interface SnapshotPickup {
  id: string;
  kind: string;
  buffId: string;
  name: string;
  color: string;
  x: number;
  y: number;
  ttl: number;
}

export interface SnapshotEvent {
  seq: number;
  type: string;
  [key: string]: unknown;
}

export interface SnapshotV2 {
  type: "snapshot";
  tick: number;
  time: number;
  snapshotSeq: number;
  you: {
    playerId: string;
    ackSeq: number;
    reviveProgress: number;
    reviveTarget: string;
    beingRevivedBy: string;
    interactProgress: number;
    reviveHoldSeconds: number;
  };
  mission: {
    state: "active" | "success" | "failed";
    banditsAlive: number;
    wavesTotal: number;
    wavesCleared: number;
    rescued: number;
    totalCivilians: number;
    /** Boss arrival cutscene hold: while active the boss waits and the fight is frozen. */
    bossIntro: { active: boolean; secondsLeft: number; enemyId: string };
    /** Co-op checkpoint of the current section (null before the first step or when the encounter has no sections). */
    checkpoint?: CheckpointInfoV2 | null;
  };
  players: SnapshotPlayer[];
  enemies: SnapshotEnemy[];
  projectiles: SnapshotProjectile[];
  areas: SnapshotArea[];
  civilians: SnapshotCivilian[];
  containers: SnapshotContainer[];
  pickups: SnapshotPickup[];
  waves: Array<{ id: string; spawned: boolean; cleared: boolean; alive: number }>;
  events: SnapshotEvent[];
}

/** One player who has confirmed NEXT MISSION. */
export interface MissionNextConfirmedV2 {
  playerId: string;
  name: string;
}

/**
 * Phase 6: server-authoritative Next Mission confirm state for the result
 * screen. Every connected player must be in `confirmed` before the next
 * mission loads (`allConfirmed`). When no next mission is configured for the
 * finished mission, `comingSoon` is true and the client shows
 * MORE MISSIONS COMING SOON instead of loading (Mission 1 is the last mission).
 */
export interface MissionNextStatusV2 {
  type: "mission.next_status";
  active: boolean;
  missionId: string;
  nextMissionId: string | null;
  nextMissionName: string;
  confirmed: MissionNextConfirmedV2[];
  requiredCount: number;
  allConfirmed: boolean;
  comingSoon: boolean;
  loadRequested: boolean;
  loadCount: number;
  duplicate: boolean;
  requestedBy: string;
}

/** Phase 7: what a finished mission changed in one player's server profile. */
export interface MissionProgressV2 {
  playerId: string;
  xpGained: number;
  xp: number;
  level: number;
  levelUp: boolean;
  potions: number;
  unlockedHeroes: string[];
  futureUnlocks: Record<string, number>;
  /** Replay rewards: this hero's record after the run (present when the mission has medal rules). */
  heroId?: string;
  rank?: string;
  rankTitle?: string;
  score?: number;
  bestSeconds?: number;
  newBestTime?: boolean;
  newBestScore?: boolean;
}

/** One line of the weekly best-time list. */
export interface WeeklyBestEntryV2 {
  place: number;
  name: string;
  heroId: string;
  seconds: number;
  /** Hero rank id of that run ("S".."D"). */
  rank: string;
  score: number;
}

/** Replay rewards: this week's best-time list for one mission (best time first). */
export interface WeeklyBestListV2 {
  type: "leaderboard.weekly";
  missionId: string;
  /** Hero filter that was applied, or null for all heroes. */
  heroId: string | null;
  /** ISO week id, for example "2026-W52". */
  weekId: string;
  /** Monday 00:00 UTC of the week (epoch ms). */
  weekStartMs: number;
  /** Next Monday 00:00 UTC (epoch ms). */
  weekEndMs: number;
  entries: WeeklyBestEntryV2[];
  total: number;
  /** The asking player's own line this week, when they have one. */
  you: { place: number; seconds: number; heroId: string } | null;
}

export interface MissionResultV2 {
  type: "mission.result";
  result: "success" | "failed";
  reason: string;
  stats: {
    durationSeconds: number;
    banditsDefeated: number;
    civiliansRescued: number;
    downs: number;
    revives: number;
    potionRevives: number;
    lootCollected: number;
    containersOpened: number;
  };
  /** Phase 7: server-recorded profile progress per player (present when the server tracks profiles). */
  progress?: MissionProgressV2[];
  /** Failed missions: the checkpoint and help the next retry gets. */
  checkpoint?: CheckpointInfoV2;
}

export type ServerMessageV2 =
  | WelcomeV2
  | PongV2
  | ErrorV2
  | RoomStateV2
  | RoomClosedV2
  | RoomListV2
  | MissionStartV2
  | SnapshotV2
  | MissionResultV2
  | MissionNextStatusV2
  | WeeklyBestListV2;

export type ParseResult<T> = { ok: true; value: T } | { ok: false; issues: string[] };

type JsonRecord = Record<string, unknown>;

const CONTROL_CHARACTERS = /[\u0000-\u001f\u007f]/;
const MAX_NAME_LENGTH = 24;
const MAX_CLIENT_LENGTH = 64;
const MAX_SEQUENCE = 1_000_000_000;
const MAX_RESUME_LENGTH = 128;
const HERO_ID_PATTERN = /^[a-z][a-z0-9_]{0,39}$/;
const ROOM_CODE_PATTERN = /^[A-HJ-KM-NP-Z2-9]{6}$/;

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

function isFiniteNumber(value: unknown): value is number {
  return typeof value === "number" && Number.isFinite(value);
}

/** Validates the optional checkpoint summary (co-op safety nets) on server messages. */
function checkpointIssues(value: unknown, label: string): string[] {
  if (!isRecord(value)) return [`${label}: Expected an object.`];
  const issues: string[] = [];
  if (!isIntegerInRange(value.sectionIndex, 0, 1000)) issues.push(`${label}.sectionIndex: Expected an integer.`);
  if (typeof value.sectionId !== "string") issues.push(`${label}.sectionId: Expected a string.`);
  if (typeof value.sectionName !== "string") issues.push(`${label}.sectionName: Expected a string.`);
  if (!isIntegerInRange(value.wipes, 0, MAX_SEQUENCE)) issues.push(`${label}.wipes: Expected an integer.`);
  if (!isIntegerInRange(value.soften, 0, 1)) issues.push(`${label}.soften: Expected 0 or 1.`);
  if (!isFiniteNumber(value.enemyHpPercent) || value.enemyHpPercent <= 0) issues.push(`${label}.enemyHpPercent: Expected a number.`);
  if (!isIntegerInRange(value.bonusPotions, 0, MAX_POTIONS)) issues.push(`${label}.bonusPotions: Expected 0-${MAX_POTIONS}.`);
  return issues;
}

const HELLO_KEYS = new Set(["type", "protocol", "name", "client", "resume", "profileKey"]);
const PROFILE_KEY_PATTERN = /^[a-zA-Z0-9_-]{8,64}$/;
/** Phase 7: upper bound for potion counts in protocol messages (balance rules.maxPotions is 3). */
const MAX_POTIONS = 3;
const PING_KEYS = new Set(["type", "seq", "clientTime"]);
const EMPTY_KEYS = new Set(["type"]);
const ROOM_JOIN_KEYS = new Set(["type", "code", "heroId"]);
const SELECT_HERO_KEYS = new Set(["type", "heroId"]);
const READY_KEYS = new Set(["type", "ready"]);
const ADD_CPU_KEYS = new Set(["type", "heroId"]);
const REMOVE_CPU_KEYS = new Set(["type", "cpuId"]);
const LEADERBOARD_GET_KEYS = new Set(["type", "missionId", "heroId"]);
const MISSION_ID_PATTERN = /^[a-z0-9][a-z0-9_]{0,63}$/;
const RANK_ID_PATTERN = /^[A-Z][A-Z0-9_-]{0,7}$/;
const MAX_WEEK_ID_LENGTH = 16;
const CPU_ID_PATTERN = /^cpu_[1-9][0-9]{0,2}$/;
const INPUT_KEYS = new Set([
  "type",
  "seq",
  "move",
  "aimX",
  "aimY",
  "jump",
  "primary",
  "ability",
  "potion",
  "interact",
  "revive",
  "crouch",
  "block",
  "dash",
]);

function parseHello(record: JsonRecord, issues: string[]): ParseResult<HelloV2> {
  checkKeys(record, HELLO_KEYS, issues);
  if (record.protocol !== PROTOCOL_VERSION_V2) {
    issues.push(`protocol: Expected protocol version ${PROTOCOL_VERSION_V2}.`);
  }
  let name = "";
  if (typeof record.name !== "string") {
    issues.push("name: Expected a string.");
  } else {
    name = record.name.trim();
    if (name.length < 1) issues.push("name: Name must contain at least 1 character.");
    else if (name.length > MAX_NAME_LENGTH) issues.push(`name: Name must be at most ${MAX_NAME_LENGTH} characters.`);
    else if (CONTROL_CHARACTERS.test(name)) issues.push("name: Name contains control characters.");
  }
  let client = "unknown";
  if (record.client !== undefined) {
    if (typeof record.client !== "string") {
      issues.push("client: Expected a string.");
    } else {
      const trimmed = record.client.trim();
      if (trimmed.length < 1 || trimmed.length > MAX_CLIENT_LENGTH) issues.push(`client: Client must be 1-${MAX_CLIENT_LENGTH} characters.`);
      else client = trimmed;
    }
  }
  let resume: string | undefined;
  if (record.resume !== undefined) {
    if (typeof record.resume !== "string" || record.resume.length < 8 || record.resume.length > MAX_RESUME_LENGTH) {
      issues.push(`resume: Expected a resume token of 8-${MAX_RESUME_LENGTH} characters.`);
    } else {
      resume = record.resume;
    }
  }
  let profileKey: string | undefined;
  if (record.profileKey !== undefined) {
    if (typeof record.profileKey !== "string" || !PROFILE_KEY_PATTERN.test(record.profileKey)) {
      issues.push("profileKey: Expected 8-64 characters of [a-zA-Z0-9_-].");
    } else {
      profileKey = record.profileKey;
    }
  }
  if (issues.length > 0) return fail(issues);
  const value: HelloV2 = { type: "hello", protocol: PROTOCOL_VERSION_V2, name, client };
  if (resume !== undefined) value.resume = resume;
  if (profileKey !== undefined) value.profileKey = profileKey;
  return { ok: true, value };
}

function parsePing(record: JsonRecord, issues: string[]): ParseResult<PingV2> {
  checkKeys(record, PING_KEYS, issues);
  if (!isIntegerInRange(record.seq, 0, MAX_SEQUENCE)) issues.push(`seq: Expected an integer from 0 to ${MAX_SEQUENCE}.`);
  if (!isIntegerInRange(record.clientTime, 0, Number.MAX_SAFE_INTEGER)) issues.push("clientTime: Expected a non-negative integer.");
  if (issues.length > 0) return fail(issues);
  return { ok: true, value: { type: "ping", seq: record.seq as number, clientTime: record.clientTime as number } };
}

function parseRoomJoin(record: JsonRecord, issues: string[]): ParseResult<RoomJoinV2> {
  checkKeys(record, ROOM_JOIN_KEYS, issues);
  let code = "";
  if (typeof record.code !== "string") {
    issues.push("code: Expected a string.");
  } else {
    code = record.code.trim().toUpperCase();
    if (!ROOM_CODE_PATTERN.test(code)) issues.push("code: Expected a 6-character room code.");
  }
  let heroId: string | undefined;
  if (record.heroId !== undefined) {
    if (typeof record.heroId !== "string" || !HERO_ID_PATTERN.test(record.heroId)) issues.push("heroId: Expected a hero id.");
    else heroId = record.heroId;
  }
  if (issues.length > 0) return fail(issues);
  const value: RoomJoinV2 = { type: "room.join", code };
  if (heroId !== undefined) value.heroId = heroId;
  return { ok: true, value };
}

function parseSelectHero(record: JsonRecord, issues: string[]): ParseResult<LobbySelectHeroV2> {
  checkKeys(record, SELECT_HERO_KEYS, issues);
  if (typeof record.heroId !== "string" || !HERO_ID_PATTERN.test(record.heroId)) issues.push("heroId: Expected a hero id.");
  if (issues.length > 0) return fail(issues);
  return { ok: true, value: { type: "lobby.selectHero", heroId: record.heroId as string } };
}

function parseReady(record: JsonRecord, issues: string[]): ParseResult<LobbyReadyV2> {
  checkKeys(record, READY_KEYS, issues);
  if (typeof record.ready !== "boolean") issues.push("ready: Expected a boolean.");
  if (issues.length > 0) return fail(issues);
  return { ok: true, value: { type: "lobby.ready", ready: record.ready as boolean } };
}

function parseAddCpu(record: JsonRecord, issues: string[]): ParseResult<LobbyAddCpuV2> {
  checkKeys(record, ADD_CPU_KEYS, issues);
  let heroId: string | undefined;
  if (record.heroId !== undefined) {
    if (typeof record.heroId !== "string" || !HERO_ID_PATTERN.test(record.heroId)) issues.push("heroId: Expected a hero id.");
    else heroId = record.heroId;
  }
  if (issues.length > 0) return fail(issues);
  const value: LobbyAddCpuV2 = { type: "lobby.addCpu" };
  if (heroId !== undefined) value.heroId = heroId;
  return { ok: true, value };
}

function parseRemoveCpu(record: JsonRecord, issues: string[]): ParseResult<LobbyRemoveCpuV2> {
  checkKeys(record, REMOVE_CPU_KEYS, issues);
  if (typeof record.cpuId !== "string" || !CPU_ID_PATTERN.test(record.cpuId)) issues.push("cpuId: Expected a CPU companion id (cpu_1, cpu_2, ...).");
  if (issues.length > 0) return fail(issues);
  return { ok: true, value: { type: "lobby.removeCpu", cpuId: record.cpuId as string } };
}

function parseLeaderboardGet(record: JsonRecord, issues: string[]): ParseResult<LeaderboardGetV2> {
  checkKeys(record, LEADERBOARD_GET_KEYS, issues);
  let missionId: string | undefined;
  if (record.missionId !== undefined) {
    if (typeof record.missionId !== "string" || !MISSION_ID_PATTERN.test(record.missionId)) issues.push("missionId: Expected a mission id.");
    else missionId = record.missionId;
  }
  let heroId: string | undefined;
  if (record.heroId !== undefined) {
    if (typeof record.heroId !== "string" || !HERO_ID_PATTERN.test(record.heroId)) issues.push("heroId: Expected a hero id.");
    else heroId = record.heroId;
  }
  if (issues.length > 0) return fail(issues);
  const value: LeaderboardGetV2 = { type: "leaderboard.get" };
  if (missionId !== undefined) value.missionId = missionId;
  if (heroId !== undefined) value.heroId = heroId;
  return { ok: true, value };
}

function parseInput(record: JsonRecord, issues: string[]): ParseResult<InputV2> {
  checkKeys(record, INPUT_KEYS, issues);
  if (!isIntegerInRange(record.seq, 0, MAX_SEQUENCE)) issues.push(`seq: Expected an integer from 0 to ${MAX_SEQUENCE}.`);
  const move = record.move;
  if (move !== -1 && move !== 0 && move !== 1) issues.push("move: Expected -1, 0 or 1.");
  if (!isFiniteNumber(record.aimX) || !isFiniteNumber(record.aimY)) issues.push("aimX/aimY: Expected finite numbers.");
  else if (Math.abs(record.aimX) > 1_000_000 || Math.abs(record.aimY) > 1_000_000) issues.push("aimX/aimY: Out of range.");
  for (const key of ["jump", "primary", "ability", "potion", "interact", "revive"]) {
    if (typeof record[key] !== "boolean") issues.push(`${key}: Expected a boolean.`);
  }
  if (record.crouch !== undefined && typeof record.crouch !== "boolean") issues.push("crouch: Expected a boolean.");
  if (record.block !== undefined && typeof record.block !== "boolean") issues.push("block: Expected a boolean.");
  if (record.dash !== undefined && typeof record.dash !== "boolean") issues.push("dash: Expected a boolean.");
  if (issues.length > 0) return fail(issues);
  return {
    ok: true,
    value: {
      type: "input",
      seq: record.seq as number,
      move: move as -1 | 0 | 1,
      aimX: record.aimX as number,
      aimY: record.aimY as number,
      jump: record.jump as boolean,
      primary: record.primary as boolean,
      ability: record.ability as boolean,
      potion: record.potion as boolean,
      interact: record.interact as boolean,
      revive: record.revive as boolean,
      crouch: record.crouch === true,
      block: record.block === true,
      dash: record.dash === true,
    },
  };
}

/** Validate an untrusted client message on a v2 connection. */
export function parseClientMessageV2(raw: unknown): ParseResult<ClientMessageV2> {
  if (!isRecord(raw)) return fail(["message: Expected a JSON object."]);
  const issues: string[] = [];
  switch (raw.type) {
    case "hello":
      return parseHello(raw, issues);
    case "ping":
      return parsePing(raw, issues);
    case "room.create":
      checkKeys(raw, EMPTY_KEYS, issues);
      return issues.length > 0 ? fail(issues) : { ok: true, value: { type: "room.create" } };
    case "room.join":
      return parseRoomJoin(raw, issues);
    case "room.leave":
      checkKeys(raw, EMPTY_KEYS, issues);
      return issues.length > 0 ? fail(issues) : { ok: true, value: { type: "room.leave" } };
    case "lobby.selectHero":
      return parseSelectHero(raw, issues);
    case "lobby.ready":
      return parseReady(raw, issues);
    case "lobby.start":
      checkKeys(raw, EMPTY_KEYS, issues);
      return issues.length > 0 ? fail(issues) : { ok: true, value: { type: "lobby.start" } };
    case "room.list":
      checkKeys(raw, EMPTY_KEYS, issues);
      return issues.length > 0 ? fail(issues) : { ok: true, value: { type: "room.list" } };
    case "lobby.addCpu":
      return parseAddCpu(raw, issues);
    case "lobby.removeCpu":
      return parseRemoveCpu(raw, issues);
    case "input":
      return parseInput(raw, issues);
    case "mission.retry":
      checkKeys(raw, EMPTY_KEYS, issues);
      return issues.length > 0 ? fail(issues) : { ok: true, value: { type: "mission.retry" } };
    case "mission.leave":
      checkKeys(raw, EMPTY_KEYS, issues);
      return issues.length > 0 ? fail(issues) : { ok: true, value: { type: "mission.leave" } };
    case "mission.next_confirm":
      checkKeys(raw, EMPTY_KEYS, issues);
      return issues.length > 0 ? fail(issues) : { ok: true, value: { type: "mission.next_confirm" } };
    case "mission.boss_cutscene":
      checkKeys(raw, EMPTY_KEYS, issues);
      return issues.length > 0 ? fail(issues) : { ok: true, value: { type: "mission.boss_cutscene" } };
    case "leaderboard.get":
      return parseLeaderboardGet(raw, issues);
    default:
      return fail(["type: Expected a Realmbreakers v2 message type."]);
  }
}

const SERVER_TYPES = new Set([
  "welcome",
  "pong",
  "error",
  "room.state",
  "room.closed",
  "room.list",
  "mission.start",
  "snapshot",
  "mission.result",
  "mission.next_status",
  "leaderboard.weekly",
]);

/**
 * Structural validation of a v2 server message (for tests and tooling). Deep
 * payload arrays are checked for type only; the authoritative numeric checks
 * live in the simulation tests.
 */
export function parseServerMessageV2(raw: unknown): ParseResult<ServerMessageV2> {
  if (!isRecord(raw)) return fail(["message: Expected a JSON object."]);
  const issues: string[] = [];
  const type = raw.type;
  if (typeof type !== "string" || !SERVER_TYPES.has(type)) {
    return fail([`type: Expected one of ${[...SERVER_TYPES].join(", ")}.`]);
  }
  switch (type) {
    case "welcome": {
      if (raw.protocol !== PROTOCOL_VERSION_V2) issues.push("protocol: Expected 2.");
      if (raw.subprotocol !== WS_SUBPROTOCOL_V2) issues.push("subprotocol: Expected realmbreakers.v2.");
      if (typeof raw.connectionId !== "string" || raw.connectionId.length < 1) issues.push("connectionId: Expected a string.");
      if (typeof raw.displayName !== "string" || raw.displayName.length < 1) issues.push("displayName: Expected a string.");
      if (!isIntegerInRange(raw.serverTime, 0, Number.MAX_SAFE_INTEGER)) issues.push("serverTime: Expected an integer.");
      if (typeof raw.playerId !== "string" || raw.playerId.length < 1) issues.push("playerId: Expected a string.");
      if (typeof raw.resumeToken !== "string" || raw.resumeToken.length < 8) issues.push("resumeToken: Expected a token.");
      if (!isRecord(raw.server)) {
        issues.push("server: Expected an object.");
      } else {
        if (raw.server.mode !== "multiplayer") issues.push("server.mode: Expected \"multiplayer\".");
        if (!isIntegerInRange(raw.server.tickRate, 1, 120)) issues.push("server.tickRate: Expected 1-120.");
        if (!isIntegerInRange(raw.server.snapshotRate, 1, 120)) issues.push("server.snapshotRate: Expected 1-120.");
        if (!isIntegerInRange(raw.server.maxPartySize, 1, MAX_PLAYERS)) issues.push(`server.maxPartySize: Expected 1-${MAX_PLAYERS}.`);
      }
      break;
    }
    case "pong":
      if (!isIntegerInRange(raw.seq, 0, MAX_SEQUENCE)) issues.push("seq: Expected an integer.");
      if (!isIntegerInRange(raw.clientTime, 0, Number.MAX_SAFE_INTEGER)) issues.push("clientTime: Expected an integer.");
      if (!isIntegerInRange(raw.serverTime, 0, Number.MAX_SAFE_INTEGER)) issues.push("serverTime: Expected an integer.");
      break;
    case "error":
      if (typeof raw.code !== "string" || !(V2_ERROR_CODES as readonly string[]).includes(raw.code)) issues.push("code: Unknown error code.");
      if (typeof raw.message !== "string" || raw.message.length < 1) issues.push("message: Expected a string.");
      break;
    case "room.state": {
      const room = raw.room;
      if (!isRecord(room)) {
        issues.push("room: Expected an object.");
        break;
      }
      if (typeof room.code !== "string") issues.push("room.code: Expected a string.");
      if (!["lobby", "loading", "active", "results"].includes(String(room.state))) issues.push("room.state: Unknown phase.");
      if (typeof room.hostId !== "string") issues.push("room.hostId: Expected a string.");
      if (!Array.isArray(room.players)) issues.push("room.players: Expected an array.");
      else {
        for (const entry of room.players) {
          if (isRecord(entry) && entry.isCpu !== undefined && typeof entry.isCpu !== "boolean") {
            issues.push("room.players[].isCpu: Expected a boolean.");
            break;
          }
        }
      }
      break;
    }
    case "room.list": {
      if (!Array.isArray(raw.rooms)) {
        issues.push("rooms: Expected an array.");
        break;
      }
      for (const entry of raw.rooms) {
        if (
          !isRecord(entry) ||
          typeof entry.code !== "string" ||
          !ROOM_CODE_PATTERN.test(entry.code) ||
          typeof entry.hostName !== "string" ||
          !isIntegerInRange(entry.players, 0, MAX_PLAYERS) ||
          !isIntegerInRange(entry.humans, 0, MAX_PLAYERS) ||
          !isIntegerInRange(entry.cpus, 0, MAX_PLAYERS) ||
          !isIntegerInRange(entry.maxPlayers, 1, MAX_PLAYERS)
        ) {
          issues.push("rooms[]: Expected { code, hostName, players, humans, cpus, maxPlayers }.");
          break;
        }
      }
      break;
    }
    case "room.closed":
      if (typeof raw.reason !== "string") issues.push("reason: Expected a string.");
      if (typeof raw.message !== "string") issues.push("message: Expected a string.");
      break;
    case "mission.start":
      if (typeof raw.missionId !== "string") issues.push("missionId: Expected a string.");
      if (typeof raw.encounterId !== "string") issues.push("encounterId: Expected a string.");
      if (!isFiniteNumber(raw.width) || !isFiniteNumber(raw.groundY)) issues.push("width/groundY: Expected numbers.");
      if (!Array.isArray(raw.players)) issues.push("players: Expected an array.");
      if (!isFiniteNumber(raw.reviveHoldSeconds)) issues.push("reviveHoldSeconds: Expected a number.");
      if (raw.checkpoint !== undefined) issues.push(...checkpointIssues(raw.checkpoint, "checkpoint"));
      if (raw.rejoined !== undefined && typeof raw.rejoined !== "boolean") issues.push("rejoined: Expected a boolean.");
      break;
    case "snapshot":
      if (!isIntegerInRange(raw.tick, 0, MAX_SEQUENCE)) issues.push("tick: Expected an integer.");
      if (!isFiniteNumber(raw.time)) issues.push("time: Expected a number.");
      if (!isIntegerInRange(raw.snapshotSeq, 0, MAX_SEQUENCE)) issues.push("snapshotSeq: Expected an integer.");
      for (const key of ["players", "enemies", "projectiles", "areas", "civilians", "containers", "pickups", "events"]) {
        if (!Array.isArray(raw[key])) issues.push(`${key}: Expected an array.`);
      }
      if (!isRecord(raw.you) || !isRecord(raw.mission)) issues.push("you/mission: Expected objects.");
      else if (isRecord(raw.mission) && raw.mission.checkpoint !== undefined && raw.mission.checkpoint !== null) {
        issues.push(...checkpointIssues(raw.mission.checkpoint, "mission.checkpoint"));
      }
      break;
    case "mission.result":
      if (raw.result !== "success" && raw.result !== "failed") issues.push("result: Expected success or failed.");
      if (!isRecord(raw.stats)) issues.push("stats: Expected an object.");
      if (raw.checkpoint !== undefined) issues.push(...checkpointIssues(raw.checkpoint, "checkpoint"));
      if (raw.progress !== undefined) {
        if (!Array.isArray(raw.progress)) {
          issues.push("progress: Expected an array.");
        } else {
          for (const entry of raw.progress) {
            if (
              !isRecord(entry) ||
              typeof entry.playerId !== "string" ||
              !isIntegerInRange(entry.xpGained, 0, MAX_SEQUENCE) ||
              !isIntegerInRange(entry.xp, 0, MAX_SEQUENCE) ||
              !isIntegerInRange(entry.level, 1, 1000) ||
              typeof entry.levelUp !== "boolean" ||
              !isIntegerInRange(entry.potions, 0, MAX_POTIONS) ||
              !Array.isArray(entry.unlockedHeroes) ||
              !isRecord(entry.futureUnlocks) ||
              (entry.heroId !== undefined && typeof entry.heroId !== "string") ||
              (entry.rank !== undefined && (typeof entry.rank !== "string" || !RANK_ID_PATTERN.test(entry.rank))) ||
              (entry.rankTitle !== undefined && typeof entry.rankTitle !== "string") ||
              (entry.score !== undefined && !isIntegerInRange(entry.score, 0, 1000)) ||
              (entry.bestSeconds !== undefined && (!isFiniteNumber(entry.bestSeconds) || entry.bestSeconds < 0)) ||
              (entry.newBestTime !== undefined && typeof entry.newBestTime !== "boolean") ||
              (entry.newBestScore !== undefined && typeof entry.newBestScore !== "boolean")
            ) {
              issues.push("progress[]: Expected { playerId, xpGained, xp, level, levelUp, potions, unlockedHeroes, futureUnlocks }.");
              break;
            }
          }
        }
      }
      break;
    case "leaderboard.weekly": {
      if (typeof raw.missionId !== "string") issues.push("missionId: Expected a string.");
      if (raw.heroId !== null && typeof raw.heroId !== "string") issues.push("heroId: Expected a string or null.");
      if (typeof raw.weekId !== "string" || raw.weekId.length < 1 || raw.weekId.length > MAX_WEEK_ID_LENGTH) {
        issues.push("weekId: Expected an ISO week id.");
      }
      if (!isIntegerInRange(raw.weekStartMs, 0, Number.MAX_SAFE_INTEGER)) issues.push("weekStartMs: Expected an integer.");
      if (!isIntegerInRange(raw.weekEndMs, 0, Number.MAX_SAFE_INTEGER)) issues.push("weekEndMs: Expected an integer.");
      if (!isIntegerInRange(raw.total, 0, MAX_SEQUENCE)) issues.push("total: Expected an integer.");
      if (!Array.isArray(raw.entries)) issues.push("entries: Expected an array.");
      else {
        for (const entry of raw.entries) {
          if (
            !isRecord(entry) ||
            !isIntegerInRange(entry.place, 1, MAX_SEQUENCE) ||
            typeof entry.name !== "string" ||
            typeof entry.heroId !== "string" ||
            !isFiniteNumber(entry.seconds) ||
            (entry.seconds as number) < 0 ||
            typeof entry.rank !== "string" ||
            !RANK_ID_PATTERN.test(entry.rank) ||
            !isIntegerInRange(entry.score, 0, 1000)
          ) {
            issues.push("entries[]: Expected { place, name, heroId, seconds, rank, score }.");
            break;
          }
        }
      }
      if (raw.you !== null) {
        if (
          !isRecord(raw.you) ||
          !isIntegerInRange(raw.you.place, 1, MAX_SEQUENCE) ||
          !isFiniteNumber(raw.you.seconds) ||
          (raw.you.seconds as number) < 0 ||
          typeof raw.you.heroId !== "string"
        ) {
          issues.push("you: Expected { place, seconds, heroId } or null.");
        }
      }
      break;
    }
    case "mission.next_status":
      if (typeof raw.active !== "boolean") issues.push("active: Expected a boolean.");
      if (typeof raw.missionId !== "string") issues.push("missionId: Expected a string.");
      if (raw.nextMissionId !== null && typeof raw.nextMissionId !== "string") issues.push("nextMissionId: Expected a string or null.");
      if (typeof raw.nextMissionName !== "string") issues.push("nextMissionName: Expected a string.");
      if (!Array.isArray(raw.confirmed)) issues.push("confirmed: Expected an array.");
      else {
        for (const entry of raw.confirmed) {
          if (!isRecord(entry) || typeof entry.playerId !== "string" || typeof entry.name !== "string") {
            issues.push("confirmed[]: Expected { playerId, name }.");
            break;
          }
        }
      }
      if (!isIntegerInRange(raw.requiredCount, 0, MAX_PLAYERS)) issues.push(`requiredCount: Expected 0-${MAX_PLAYERS}.`);
      if (typeof raw.allConfirmed !== "boolean") issues.push("allConfirmed: Expected a boolean.");
      if (typeof raw.comingSoon !== "boolean") issues.push("comingSoon: Expected a boolean.");
      if (typeof raw.loadRequested !== "boolean") issues.push("loadRequested: Expected a boolean.");
      if (!isIntegerInRange(raw.loadCount, 0, MAX_SEQUENCE)) issues.push("loadCount: Expected an integer.");
      if (typeof raw.duplicate !== "boolean") issues.push("duplicate: Expected a boolean.");
      if (typeof raw.requestedBy !== "string") issues.push("requestedBy: Expected a string.");
      break;
    default:
      break;
  }
  if (issues.length > 0) return fail(issues);
  return { ok: true, value: raw as unknown as ServerMessageV2 };
}
