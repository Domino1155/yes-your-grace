# Realmbreakers — Network Protocol

| Field | Value |
| --- | --- |
| Document version | 1.0 (Phase 0) |
| Date | 2026-12-21 |
| Implemented today | **Protocol v1 connection proof** over WSS: WebSocket upgrade checks, `hello` → `welcome`, `ping` ↔ `pong`, `error`. |
| Not implemented today | Lobby, rooms, accounts, input, snapshots, mission results and reconnection grace. These belong to Phase 5+ and are design targets below. |
| Contract source | [`shared/protocol/v1.ts`](../shared/protocol/v1.ts) (TypeScript types, constants and runtime parsers) |
| Related documents | [Technical Architecture](TECHNICAL_ARCHITECTURE.md), [Game Design](GAME_DESIGN.md), [Phase 0 Report](PHASE_0_REPORT.md) |

The implemented v1 contract is small on purpose. It proves the riskiest integration point before gameplay: a Godot 4.8 WebAssembly client in a browser can open a secure WebSocket to the Node.js server and exchange validated messages. The planned multiplayer messages in Section 8 are not part of v1 and must not be sent to a v1 server.

---

## 1. Transport and Browser Limits

| Item | Decision |
| --- | --- |
| Public page | `https://<game-host>/` |
| WebSocket endpoint | `wss://<game-host>/ws` (same origin as the page) |
| Local proof | `http://localhost:3000/` and `ws://localhost:3000/ws`, or HTTPS/WSS through a development proxy |
| Transport | WebSocket over TCP. No raw TCP, UDP or ENet. |
| Subprotocol | `realmbreakers.v1` is required in `Sec-WebSocket-Protocol`. |
| Framing | JSON text frames only. UTF-8. No binary frames in v1. |
| Compression | `permessage-deflate` is disabled. Godot's WebSocket client does not support it. |
| Maximum message size | 16 KB (16,384 bytes) per WebSocket frame. |
| Authentication (planned) | Browser session cookie sent automatically on the upgrade, then a `hello` message with a resume token when reconnecting. |
| Server authority | The server never trusts client-sent health, damage, positions as truth, loot, cooldowns or mission results. |

### 1.1 Godot 4.8 Web limits that shape the protocol

- Web exports support HTTP requests, WebSocket client and WebRTC only. Use `WebSocketPeer` over WSS.
- Browsers block `ws://` from an HTTPS page. Production has no insecure fallback.
- Browsers verify the WSS certificate with the operating system trust store. Use a publicly trusted certificate. Self-signed certificates are for local Node tests only.
- Browser scripts cannot set arbitrary WebSocket headers. Do not send custom auth or version headers from Godot. Use the exact `Origin` header sent by the browser, a required subprotocol and application messages.
- `WebSocketPeer.heartbeat_interval` has no effect in Web exports. The server sends WebSocket protocol pings and runs its own liveness timer; clients call `poll()` every frame.
- `permessage-deflate` is not supported by Godot's WebSocket implementation. The server disables it.
- WebSocket runs over TCP, so delivery is reliable and ordered, with head-of-line blocking during packet loss. Multiplayer inputs are small; snapshots are rate-limited.
- Browser tabs pause `_process` when hidden. The connection can stay open with no input; the server handles this with liveness checks, an inactive player state and reconnect grace.

### 1.2 HTTPS hosting requirements

- Serve the page, static build, API and WebSocket from one HTTPS origin behind a reverse proxy, for example Caddy.
- Use a publicly trusted TLS certificate for the real domain. Terminate TLS at the proxy in production; Node's built-in TLS mode is for local tests.
- Add the exact page origin to `ALLOWED_ORIGINS`. Entries must be exact origins with no path or trailing slash.
- Proxy WebSocket upgrades for `/ws` to the Node server and keep idle timeouts above the heartbeat interval.
- Serve `.wasm` as `application/wasm`; serve `.pck` as `application/octet-stream`. Do not rename generated Godot Web files.
- Use versioned release folders. The single-threaded export does not need COOP/COEP headers.
- The single-threaded build does not require `SharedArrayBuffer`, so no cross-origin isolation is needed.

---

## 2. Versioning and Contract Ownership

- `PROTOCOL_VERSION = 1` and `WS_SUBPROTOCOL = "realmbreakers.v1"` identify the implemented Phase 0 proof.
- `shared/protocol/v1.ts` is the single source of truth for v1 constants, TypeScript message types and runtime validation of untrusted client messages.
- The server build compiles the shared contract into `server/dist/shared/protocol/`. The server imports it directly; it does not keep a second copy.
- Godot GDScript cannot import TypeScript. The wire format is specified in this document, and `client/src/proof/connection_proof.gd` holds the matching v1 constants for the proof scene.
- Any wire change must update the shared contract, the server, the Godot constants, the automated tests and this document in the same change.
- A breaking change adds a new protocol version and a new subprotocol name. Do not change the meaning of v1 fields in place.
- In v1 and v2, unknown fields are rejected. Every object schema is strict.
- **Protocol v2** (`PROTOCOL_VERSION_V2 = 2`, `WS_SUBPROTOCOL_V2 = "realmbreakers.v2"`) is the implemented Phase 5 multiplayer protocol in [`shared/protocol/v2.ts`](../shared/protocol/v2.ts) (§8). Gameplay messages are not added to v1.
- The server selects the highest subprotocol the client offers: `realmbreakers.v2` if present, otherwise `realmbreakers.v1`. The Phase 0 proof client stays on v1.
- The Godot client holds the matching v2 constants and wire format in `client/src/net/net.gd` (no TypeScript import).

---

## 3. HTTP Endpoints (Implemented Phase 0)

| Method | Path | Result |
| --- | --- | --- |
| `GET`, `HEAD` | `/healthz` | `200` JSON status. Other methods return `405`. |
| `GET`, `HEAD` | `/` and static files | Exported Godot Web build from `POC_STATIC_DIR`. |
| `GET` upgrade | `/ws` | WebSocket upgrade handled by `ConnectionHub`. |
| `GET`, `POST`, `OPTIONS` | `/leaderboard/weekly` | Replay rewards (2026-12-23): weekly best-time list for Mission 1 (see §8.0.4). `GET` reads the list, `POST` submits a solo full clear, `OPTIONS` answers the CORS preflight. |
| `POST`, `OPTIONS` | `/feedback` | Player feedback (2026-12-23): a message with category, optional contact and context (see §8.0.5). |
| `POST`, `OPTIONS` | `/error-report` | Automatic error reports (2026-12-23): script / promise / console errors with stack and context (see §8.0.5). |
| `GET`, `OPTIONS` | `/reports` | Read stored feedback and error reports (2026-12-23): needs `FEEDBACK_KEY` on the server (`?key=`), otherwise `404` (see §8.0.5). |

`GET /healthz` response:

```json
{
  "ok": true,
  "service": "realmbreakers-server",
  "phase": "phase-0-poc",
  "protocolVersion": 1,
  "wsSubprotocol": "realmbreakers.v1",
  "wsPath": "/ws",
  "serverTime": 1790000000000,
  "uptimeSeconds": 120,
  "connections": {
    "activeConnections": 1,
    "authenticatedConnections": 1,
    "totalConnections": 3,
    "messagesReceived": 12,
    "pongsSent": 4
  }
}
```

`serverTime` is Unix time in milliseconds. Static file serving rejects path traversal and sends no-cache headers for the proof shell.

---

## 4. WebSocket Upgrade Checks

For an upgrade request to `/ws`:

1. Parse the URL path. A bad URL returns HTTP `400`.
2. Require path `/ws`. Another path returns HTTP `404`.
3. Require an exact allowed `Origin` header from `ALLOWED_ORIGINS`. Missing or wrong origin returns HTTP `403`.
4. Require `realmbreakers.v1` or `realmbreakers.v2` in `Sec-WebSocket-Protocol` (v2 is preferred when both are offered). Missing subprotocol returns HTTP `400` with the accepted subprotocols advertised.
5. Reject if the WebSocket server is not ready (HTTP `500`).
6. Complete the upgrade with:
   - `perMessageDeflate: false`
   - maximum payload 16 KB
   - selected subprotocol `realmbreakers.v2` or `realmbreakers.v1` (echoed in `Sec-WebSocket-Protocol`)
   - no compression extensions

The browser origin is the page origin. Native clients must send a matching `Origin` header for local tests.

---

## 5. Connection Lifecycle (Protocol v1)

```text
Client                             Server
  | ---- TCP + TLS + WS upgrade ----> |  path, Origin, subprotocol checks
  | <--- 101 Switching Protocols ---- |  Sec-WebSocket-Protocol: realmbreakers.v1
  |                                   |  5 s hello timer starts
  | ---- { type: "hello", ... } -----> |  validate schema
  | <--- { type: "welcome", ... } ---- |  authenticated = true
  | ---- { type: "ping", seq, ... } --> |  validate session
  | <--- { type: "pong", seq, ... } --- |
  | ...                               |  server ping frames every 15 s
  | <--- WebSocket ping -------------- |
  | ---- WebSocket pong --------------> |
  | ---- close 1000 -----------------> |  clean close
```

### 5.1 Handshake rules

- The first application message must be `hello`.
- The server sends a `hello` timeout after **5 seconds**. On timeout it sends `error` with code `handshake_required` and closes with `1008` reason `hello_timeout`.
- Invalid JSON before the handshake sends `error` `invalid_json` and closes with `1008` reason `invalid_handshake`.
- A schema failure before the handshake sends `error` `invalid_message` and closes with `1008` reason `invalid_handshake`.
- Any valid non-`hello` message before the handshake sends `error` `handshake_required` and does not authenticate the connection.
- A second `hello` on an authenticated connection sends `error` `already_handshaken` and keeps the connection open.
- After a valid `hello`, the server sends `welcome` once.

### 5.2 Keepalive

- The server sends a WebSocket protocol ping every **15 seconds**. If the previous ping did not receive a pong, it terminates the socket.
- Application `ping` messages are allowed after the handshake. The server replies with `pong`, echoing `seq` and `clientTime` and adding `serverTime`.
- The Phase 0 proof client sends five fast `ping` messages to verify round trips, then keeps a slower live ping loop.
- Keeping the socket open is not the same as sending game input. A hidden tab can stay connected while its character idles. Multiplayer reconnect and inactive-player rules are in Section 9.

### 5.3 Message and frame limits

- Binary frames send `error` `unsupported_frame` and close with `1003` reason `text_frames_only`.
- The server counts messages in a 1-second window per connection. The limit is **30 messages per second** in v1. Exceeding it sends `error` `rate_limited` and closes with `1008` reason `rate_limited`.
- A frame larger than 16 KB is rejected by the WebSocket layer.
- Display names are trimmed, 1–24 characters and must not contain control characters.
- Client labels are trimmed, 1–64 characters, and default to `"unknown"` when omitted.

---

## 6. Protocol v1 Messages

All messages are JSON objects with a string `type`. Unknown fields are rejected. All numbers are JSON numbers and must be finite integers where shown.

### 6.1 Client → Server

#### `hello`

```json
{
  "type": "hello",
  "protocol": 1,
  "name": "Hero",
  "client": "godot-web-proof"
}
```

| Field | Type | Rules |
| --- | --- | --- |
| `type` | string | Must be `"hello"`. |
| `protocol` | integer | Must be `1`. |
| `name` | string | Trimmed. 1–24 characters. No control characters. Returned in `welcome.displayName` after trimming. |
| `client` | string | Optional. Trimmed. 1–64 characters. Defaults to `"unknown"` when omitted. |

#### `ping`

```json
{
  "type": "ping",
  "seq": 12,
  "clientTime": 1790000000000
}
```

| Field | Type | Rules |
| --- | --- | --- |
| `type` | string | Must be `"ping"`. |
| `seq` | integer | `0` to `1,000,000,000`. |
| `clientTime` | integer | Non-negative client timestamp in milliseconds. |

### 6.2 Server → Client

#### `welcome`

```json
{
  "type": "welcome",
  "protocol": 1,
  "subprotocol": "realmbreakers.v1",
  "connectionId": "conn_5a1485a9-0000-0000-0000-000000000000",
  "displayName": "Hero",
  "serverTime": 1790000000123,
  "server": {
    "name": "realmbreakers-poc-server",
    "mode": "phase-0-poc",
    "tickRate": 30,
    "maxPartySize": 4
  },
  "message": "Browser client connected to the authoritative Node.js server."
}
```

| Field | Type | Meaning |
| --- | --- | --- |
| `type` | string | `"welcome"`. |
| `protocol` | integer | `1`. |
| `subprotocol` | string | `"realmbreakers.v1"`. |
| `connectionId` | string | Server-generated connection ID with prefix `conn_`. |
| `displayName` | string | The validated, trimmed name from `hello`. |
| `serverTime` | integer | Server Unix time in milliseconds. |
| `server.name` | string | Server name. |
| `server.mode` | string | `"phase-0-poc"`. |
| `server.tickRate` | integer | Planned server simulation rate. `30` Hz in the proof. |
| `server.maxPartySize` | integer | `4`. |
| `message` | string | Human-readable status text. |

#### `pong`

```json
{
  "type": "pong",
  "seq": 12,
  "clientTime": 1790000000000,
  "serverTime": 1790000000042
}
```

| Field | Type | Meaning |
| --- | --- | --- |
| `type` | string | `"pong"`. |
| `seq` | integer | Echo of the client `seq`. |
| `clientTime` | integer | Echo of the client timestamp. |
| `serverTime` | integer | Server Unix time in milliseconds when the pong was sent. |

Round-trip time can be estimated from the client clock: `now - clientTime`. This is a diagnostic value. It is not used for game authority.

#### `error`

```json
{
  "type": "error",
  "code": "invalid_message",
  "message": "name: Name must contain at least 1 character."
}
```

| Code | Cause | Connection after error |
| --- | --- | --- |
| `invalid_json` | Frame is not valid JSON. | Closed with `1008` if not authenticated; stays open if authenticated. |
| `invalid_message` | Message fails the shared v1 parser. Includes up to three issue details. | Closed with `1008` if not authenticated; stays open if authenticated. |
| `handshake_required` | A non-`hello` message arrived before `hello`, or the 5 s hello timer expired. | Stays open for the first case until the timer. Closes with `1008` `hello_timeout` on timeout. |
| `already_handshaken` | A second `hello` arrived. | Stays open. |
| `rate_limited` | More than 30 messages in a 1-second window. | Closed with `1008` `rate_limited`. |
| `unsupported_frame` | A binary WebSocket frame arrived. | Closed with `1003` `text_frames_only`. |

### 6.3 WebSocket close codes

| Code | Reason examples | Meaning |
| ---: | --- | --- |
| `1000` | `smoke_done` | Normal client close. |
| `1001` | `server_shutdown` | Server is shutting down. |
| `1003` | `text_frames_only` | Unsupported binary frame. |
| `1008` | `hello_timeout`, `invalid_handshake`, `rate_limited` | Policy or handshake violation. |

HTTP upgrade rejection status codes: `400` bad URL or missing subprotocol, `403` origin not allowed, `404` wrong path, `500` WebSocket server not ready.

---

## 7. Shared Contract and Validation

The TypeScript contract exports:

- protocol constants (`PROTOCOL_VERSION`, `WS_SUBPROTOCOL`, limits, timeouts, close codes, default server info);
- `ClientMessage`, `ServerMessage` and per-message interfaces;
- `parseClientMessage(raw)` for untrusted client input;
- `parseServerMessage(raw)` for tests and future client reference tooling.

`parseClientMessage` returns `{ ok: true, value }` with trimmed values, or `{ ok: false, issues }` with readable issue strings. The server calls this parser in `ConnectionHub` before dispatch. Tests live in [`tests/protocol.test.mjs`](../tests/protocol.test.mjs).

Because Godot GDScript cannot import TypeScript, the proof client keeps its small set of v1 constants (`WS_SUBPROTOCOL`, `PROTOCOL_VERSION`). When gameplay messages are added, the contract will be frozen with the Godot codecs and checked by tests or generated metadata.

---

## 8. Protocol v2 — Multiplayer (Implemented, Phase 5)

`shared/protocol/v2.ts` is the source of truth for v2 constants, TypeScript types and strict runtime validation of both directions. Message size limit 16 KB; rate limit 80 messages per second per connection (`V2_RATE_LIMIT_MAX_MESSAGES`); room codes are 6 characters from `ABCDEFGHJKMNPQRSTUVWXYZ23456789`; `MAX_PLAYERS = 4`.

| Direction | Message | Fields / purpose |
| --- | --- | --- |
| C → S | `hello` | `protocol: 2`, `name`, `client`, optional `resume` token, optional `profileKey` (Phase 7: `^[a-zA-Z0-9_-]{8,64}$`, a stable per-browser key for server-validated profile persistence; omitted by older clients). First message on every connection; 5 s handshake timer. |
| S → C | `welcome` | `protocol`, `playerId`, `resumeToken`, `resumed` flag, `roomCode` (or empty). Always sent before the resumed room state. |
| C → S | `room.create`, `room.join` | Create a room (caller becomes host) or join an existing room by normalized 6-character `code`. `room.join` takes an optional `heroId` and is also accepted while a mission is running (mid-mission rejoin and drop-in, see §8.0.6); a room that shows mission results still answers `mission_running`. |
| C → S | `room.leave` | Leave the room or mission. |
| C → S | `lobby.selectHero`, `lobby.ready`, `lobby.start` | Lobby intents. Start is accepted only from the host when every player is ready. |
| C → S | `lobby.addCpu`, `lobby.removeCpu` | Phase 10 (host only, lobby only): add a CPU companion into the next empty seat (optional `heroId`; default is the first free hero of `archer`, `healer`, `mage`, `templar`, `berserker`) or remove one by `cpuId` (`^cpu_[1-9][0-9]{0,2}$`). Refused with `not_in_room`, `mission_running`, `not_host`, `room_full`, `invalid_hero`, `hero_taken` or `bad_request` (unknown CPU: "That CPU companion is not in this party."). |
| C → S | `room.list` | Phase 10: ask for the open lobby parties (empty message). |
| S → C | `room.list` | Phase 10: `rooms` — open lobby rooms with at least one free seat: `code`, `hostName`, `players`, `humans`, `cpus`, `maxPlayers`. |
| S → C | `room.state` | Full room view: `code`, `state` (`lobby` / `loading` / `active` / `results`), `hostId`, `missionId`, `maxPlayers`, players (`id`, `name`, `heroId`, `ready`, `connected`, `isHost`, `slot`; CPU companions come after the humans with `isCpu: true`, `ready: true`, `connected: true`, `isHost: false`; `isCpu` is absent on human entries). |
| S → C | `room.closed` | `reason` (left, host ended the party, removed, …). |
| S → C | `mission.start` | `missionId`, mission and encounter names, `seed`, `dataVersion`, `width`, `groundY`, `heroSpawnX`, `tickRate` 30, `snapshotRate` 20, `interpolationDelayMs` 100, `maxPotions`, `potionHealPercent`, `potionReviveHpPercent`, `reviveHoldSeconds`, `reviveRange`, `reviveHpPercent`, `interactRange`, `players`, optional `checkpoint` (`CheckpointInfoV2`: `sectionIndex`, `sectionId`, `sectionName`, `wipes`, `soften`, `enemyHpPercent`, `bonusPotions`; sent only when the mission restarts from a party checkpoint). |
| C → S | `input` | `seq`, `move` (−1/0/1), absolute world `aimX`/`aimY`, booleans `jump`, `primary`, `ability`, `potion`, `interact`, `revive`. Sent at 30 Hz. `primary` stays true while Primary Attack is held. |
| S → C | `snapshot` | `tick`, `time`, `snapshotSeq`, `you` (`ackSeq`, `reviveProgress`, `reviveTarget`, `beingRevivedBy`, `interactProgress`, `reviveHoldSeconds`), `mission` (includes `checkpoint`: the current party checkpoint or null), `players`, `enemies`, `projectiles`, `areas`, `civilians`, `containers`, `pickups`, `waves`, `events` (sequenced, deduplicated by the client). Sent at 20 Hz. |
| C → S | `mission.retry`, `mission.leave` | Result-screen intents. Any connected player may retry; `mission.leave` leaves the room from a mission. |
| S → C | `mission.result` | `result` (`success` / `failed`), `reason` (`all_players_downed`, `all_waves_cleared_and_civilians_rescued`), `stats` (duration, bandits defeated, civilians rescued, downs, revives, potion revives, loot collected, containers opened), optional `progress` (Phase 7: one entry per player with a `profileKey`: `playerId`, `xpGained`, `xp`, `level`, `levelUp`, `potions`, `unlockedHeroes`, `futureUnlocks`; computed by the server, never sent by the client), optional `checkpoint` on a failed result (`CheckpointInfoV2` for the NEXT retry: `wipes` includes the wipe that just happened; after 2 wipes at the same checkpoint `soften: 1`, `enemyHpPercent: 80`, `bonusPotions: 1`). |
| Both | `ping`, `pong` | Application-level RTT measurement (`seq`, `clientTime`, `serverTime`). |
| S → C | `error` | `code`, `message`, `requestType`. Codes: `invalid_json`, `invalid_message`, `handshake_required`, `already_handshaken`, `rate_limited`, `unsupported_frame`, `bad_request`, `room_not_found`, `room_full`, `already_in_room`, `not_in_room`, `not_host`, `not_ready`, `invalid_hero`, `hero_taken`, `mission_running`, `not_in_mission`. |

### 8.0 Resume, reconnect and input stream rules (implemented)

- A client stores its resume token in `sessionStorage` per tab. On reconnect or page reload it sends `hello` with `resume`. Inside the grace window (lobby 120 s, mission 45 s) the server re-attaches the same player id, re-sends `mission.start` for an active mission and then resumes `room.state` / snapshots / events; outside it the token is rejected and the client returns to the party menu. A resumed session takes over from the old connection: the server closes the old socket, and a close event from a connection that no longer owns the session is ignored (see §8.0.3). A resume into a running mission sends `mission.start` with `rejoined: true` and the hero's current x; the server moves the hero next to the party when it is more than 140 px away (§8.0.6).
- The server sends `welcome` first, then the resumed `room.state`, `mission.start` or `mission.result`.
- Every mission (re)start begins a new input stream near `seq` 1. The simulation holds an `awaitStreamStart` flag (set when a mission is created and when a player reconnects). While it is set, inputs with `seq > 30` are treated as stale packets from the previous stream and dropped without touching `ackSeq`; the first input with `seq ≤ 30` clears the flag and re-bases `ackSeq` to 0. This prevents stale packets (sent just before the client processed `mission.start`) from poisoning the new stream after a retry or reconnect.
- Out-of-order and duplicate inputs are rejected (`seq <= ackSeq` when no input is pending); inputs received within one tick are merged (press edges are OR-merged).
- Touch aim on an armed ability (2026-12-23): the phone / tablet client sends the armed aim (`Touch.aim_for`, see `docs/PHASE_16_REPORT.md`) as `aimX`/`aimY` in the packet that carries the `ability: true` press edge (`Net.press_ability_at`) **and** keeps sending that armed aim for the next 0.3 s (`_touch_cast_aim` in `mp_mission.gd`). The merge uses the aim of the last packet of the tick, so the ability cast takes this aim instead of the normal attack aim. No field changed.

### 8.0.1 Phase 7: profiles, loot and potions (implemented)

- **Profile key:** the client sends a random `profileKey` (generated once and kept in its solo profile) in `hello`. The session stores it; a missing or invalid key means no server profile for that player (old behaviour, no `progress`, full 3-potion start).
- **Potions:** the server's `ProfileStore` passes the stored potion count (0–3) into the mission roster on `mission.start`, `mission.retry` and every relaunch. Potions are changed only inside the authoritative simulation (potion use, potion revive, pickup collection, cap 3).
- **Loot:** container loot now also rolls `mana` (restores 40 mana, stays in the world at full mana) and `future:<id>` (future unlock item). `pickup_collected` events carry `mana` / `restored` / `futureId` / `futureUnlocks` where relevant.
- **Persistence:** on `mission.result` the server records potions kept, XP (kills 5, civilians 25, containers 10, pickups 5, boss 150 + completion 200 on success), level, completion and the future items picked up by that player, then adds `progress` to the result. A player who leaves or disconnects mid-mission has the current potion count saved. `ProfileStore` keeps profiles in memory and writes the `profiles` table of the game database (SQLite file or PostgreSQL; see §12). Before 2026-12-23 this was the JSON file `server/var/profiles.json`, which is now imported once into the database. Client messages cannot set potions, XP or unlocks.

### 8.0.2 Phase 10: co-op checkpoints and soft retry (implemented)

- **Checkpoint:** saved when the party first enters a new section (the furthest connected player reaches `section.x0`). It holds the state from before that section (earlier waves cleared, rescued civilians, opened containers, per-player potions, pickups and future unlocks, cumulative stats and elapsed time) and the restart position (`heroSpawnX` for section 0, else `section.x0 + 48`, heroes spaced 46 px).
- **Retry:** `mission.retry` after a failed result restarts at the checkpoint and sends `mission.start.checkpoint`. After 2 wipes at the same checkpoint the next retry applies soft help for the whole attempt: enemy HP ×0.8 (all enemies, including the boss) and +1 potion per hero at spawn (cap 3). A third wipe stays soft; a new section saves a fresh checkpoint with 0 wipes. Lobby start, retry after a success and replay clear the checkpoint (`room.checkpoint = null`).
- **Win rule:** the mission succeeds only when all waves are cleared (the boss is defeated) and all 4 civilians are rescued, in solo and co-op (`all_waves_cleared_and_civilians_rescued`).

### 8.0.3 Phase 10: CPU companions and find a party (implemented)

- **CPU companions:** the host fills empty lobby seats with `lobby.addCpu` (optional `heroId`). Each companion gets the next id `cpu_1`, `cpu_2`, … and the first free hero of `archer → healer → mage → templar → berserker`. `lobby.removeCpu` frees the seat again. Both are accepted only in the lobby from the host. In `room.state` the CPU entries follow the human players with `isCpu: true`; their heroes count as taken for `lobby.selectHero` and `room.join` (`hero_taken`).
- **Mission roster:** `mission.start.players` lists the connected humans first, then the CPU companions (`cpu_1` …). The server feeds each companion its 30 Hz input (`CompanionController`); clients treat them like any other remote player (snapshots, events, revive rules). `room.players`, sessions, profiles, `mission.result.progress`, Next Mission counts and room-full checks cover humans only; the companions stay in the room and in the roster after a wipe retry.
- **Find a party:** `room.list` returns the lobby rooms (`state === "lobby"`) that have a free seat, with their human and CPU counts. The client polls it every 2.0 s while the FIND A PARTY view is open. Joining a listed party is a normal `room.join` with the listed `code` (`room_not_found` / `room_full` are still possible if the room changed in between).
- **Resume takeover:** when a resumed `hello` attaches a session to a new connection, the server closes and detaches any older connection of the same player (close code 4001, `session_resumed_elsewhere`). A close event from a connection that no longer owns the session does not disconnect the player (`handleDisconnect(playerId, connectionId)`).

### 8.0.4 Replay rewards: medals, rank and weekly best times (implemented 2026-12-23)

- **Client → server:** `leaderboard.get { missionId?, heroId? }` (optional mission, default Mission 1; optional hero filter). Strictly validated; unknown mission or hero answers with a `bad_request` error.
- **Server → client:** `leaderboard.weekly { missionId, heroId, weekId, weekStartMs, weekEndMs, entries[], total, you }`. Each entry is `{ place, name, heroId, seconds, rank, score }`; `you` is `{ place, seconds, heroId }` for the requesting player or `null`. The list is the week's best time per player (top 10), one entry per identity, for the requested mission.
- **Identity:** the session's profile key when `hello` sent one, otherwise `player:<playerId>`.
- **Mission result progress:** each `mission.result.progress[]` entry may now also carry `heroId`, `rank`, `rankTitle`, `score`, `bestSeconds` (best time of this hero on this mission after the run), `newBestTime` and `newBestScore` (booleans). They are present for missions with medal rules (Mission 1) and absent otherwise.
- **When the weekly list is recorded:** on an online mission success in `RoomManager.finishMission` (only missions with `medals` rules, only when all civilians are rescued). The player's slower run does not replace their weekly entry.
- **Solo HTTP route:** the server also serves `/leaderboard/weekly` for solo play on the same origin (`server/src/http/leaderboardApi.ts`):
  - `GET /leaderboard/weekly?missionId=<id>&heroId=<id>&key=<profileKey>` → `{ ok: true, weekly }` with the same shape as `leaderboard.weekly`.
  - `POST /leaderboard/weekly` body `{ missionId, heroId, seconds, name, profileKey, stats: { civiliansRescued, containersOpened, downs } }` → `{ ok: true, entry, improved, weekly }`. `missionId` defaults to Mission 1; `heroId` is required; body limit 4096 bytes; `seconds` must be 30–7200; counts are clamped to the mission totals; `civiliansRescued` must equal the mission total (full clear only); missions without medal rules answer 400; unknown mission 404; unknown hero 400. `profileKey` (8–64 chars `[A-Za-z0-9_-]`) is the identity; without it the identity is `guest:<lowercase name>`.
  - CORS: `Access-Control-Allow-Origin: *`, methods `GET, POST, OPTIONS`, headers `content-type`.
- **Persistence:** `WeeklyBestStore` writes JSON (`WEEKLY_BEST_STORE`, default `var/weekly_best.json`) and keeps the current week and the previous week; older weeks are pruned. Week boundaries are ISO weeks in UTC (Monday 00:00:00 UTC to the next Monday 00:00:00 UTC).


### 8.0.5 Player feedback and automatic error reports (implemented 2026-12-23)

Plain HTTP on the game server, same origin as the game page (CORS `*` so a page on another origin can also send). No WebSocket message is involved. Full details: [PHASE_13_REPORT.md](PHASE_13_REPORT.md).

- **`POST /feedback`** body `{ message, category?, contact?, context?, profileKey? }` → `200 { ok: true, id, at, kind: "feedback" }`. `message` is required (cleaned, cut to 1000 characters); `category` is `bug`, `idea` or `other` (anything else becomes `other`); `contact` is cut to 80 characters; `context` is a JSON object, cleaned by the store (safe keys only, max 4000 characters, strings cut to 200, arrays cut to 20 items, depth 2). Empty message, bad JSON or a non-object body → `400`.
- **`POST /error-report`** body `{ message, source?, stack?, context?, profileKey? }` → `200 { ok: true, id, at, kind: "error" }`. `message` is required (cut to 2000 characters); `source` is `script`, `promise`, `console` or `other`; `stack` is cut to 2000 characters.
- **`GET /reports?key=<FEEDBACK_KEY>&kind=&limit=`** → `200 { ok: true, total, entries[] }`, newest first. `kind` filters `feedback` or `error`; `limit` is clamped to 1..200 (default 50). When `FEEDBACK_KEY` is not set on the server the route answers `404 { ok: false, error: "Reports are not enabled." }`; a wrong key answers `403`.
- **Limits:** body limit 16 KB (`413`); wrong method → `405`; 30 POST reports per minute per client address (`429` with `Retry-After`, the blocked report is not stored). Other paths fall through to static files.
- **Persistence:** `FeedbackStore` writes JSON (`FEEDBACK_STORE`, default `var/feedback.json`), at most 500 entries (oldest drop first), newest first. `/healthz` reports `reports: { stored, readEnabled }`.
- **Client:** the feedback form (`client/src/ui/feedback_screen.gd`) posts to `/feedback`; App drains the browser error queue (`window.__rbErrors` via `WebBridge.drain_errors()`) twice a second and posts each unique error once to `/error-report`, at most 5 per session, no retry. The base URL comes from `FeedbackClient.server_base_url()` (web `?ws=` / `?server=` / page origin; desktop `--ws=` / `--server=`; otherwise offline, nothing is sent).

### 8.0.6 Mid-mission rejoin: reload, reconnect and drop-in (implemented 2026-12-24)

- **Inside the grace window (45 s in a mission):** a reloaded or reconnected client sends `hello` with its `resume` token and gets the same player id and hero back (`welcome.resumed: true`). The server sends `mission.start` of the running mission with `rejoined: true` and the hero's current x (not the spawn x). `MissionSim.moveHeroToParty()` moves the hero when no connected teammate is within 140 px (`REJOIN_SNAP_DISTANCE`, same height band ±96 px): `partyJoinPosition()` places it at the first free offset of −34, +34, −68, +68, −102, +102 px around the first live human teammate (CPU companions only when no human is connected), on the floor near that anchor, skipping slots within 22 px of another hero, clamped to the level bounds. The hero lands on the ground with no velocity, and `player_rejoined` is emitted. A hero that is still beside a teammate stays where it is.
- **Session gone or a page loaded without a live session (`welcome.resumed: false`):** the client sends `room.join` with the room code from `sessionStorage` (`rb_room_v2`: `{code, heroId}`) and its hero id. `room.join` is accepted on `state === "active"`; a room showing mission results still answers `mission_running`. `MissionSim.addPlayer()` adds a new hero (with the player's stored potion count when the profile key is known) at `partyJoinPosition()` and emits `player_joined`; the joining client gets `welcome` (`resumed: false`), then `room.state`, then `mission.start` with `rejoined: true` for its new player id. `room.join.heroId` is used when that hero is free in the room, otherwise the next free hero of `archer → healer → mage → templar → berserker` is used. The old player entry of a lost session stays in the room until its grace expires as before.
- **Seat rules:** when all seats are taken and at least one CPU companion is in the party, `room.join` on an active room removes the last CPU companion (`cpu_<highest>`, also removed from the simulation) and gives that seat to the human player. If all four seats are held by humans, the server answers `room_full`.
- **Client (`client/src/net/net.gd`):** stores `{code, heroId}` in `sessionStorage` key `rb_room_v2` on every `room.state`, clears it on `room.closed` or a failed rejoin. `RECONNECT_WINDOW_SECONDS` is 55 s (was 20 s) and the reconnect timer is not reset by failed retries. On `welcome` with `resumed: false` after a resume attempt or while a room was open, the client sends `room.join` with the stored code and hero id (`_attempt_rejoin`). Errors while that join is pending clear the room and emit `room_closed("rejoin_failed", notice)`; a missing room code emits `session_expired`; a reconnect timeout emits `connection_lost` with the notice "Connection lost. Press JOIN PARTY and enter the room code to rejoin.". The multiplayer menu shows the notice. `app.gd` skips the intro cutscene when the client did not come from the lobby. `mp_mission.gd` rebuilds the local player view when the player id changed, drops hero views that are no longer in the snapshot, and toasts `player_joined` and `player_rejoined` (the local player also sees "REJOINED THE MISSION").
- **Validation (`shared/protocol/v2.ts`):** `room.join` allows the optional key `heroId` (hero id string); `mission.start` carries the optional boolean `rejoined`. Both fields are optional, so older clients keep working.

### 8.1 Rates and message content (implemented as listed in §8)

From [`shared/data/balance.json`](../shared/data/balance.json):

- Server simulation: **30 Hz** fixed tick.
- Client input send: **30 Hz**, plus a keepalive when idle. Inputs carry a monotonically increasing sequence number.
- Snapshots: **20 Hz**, with interpolation delay **100 ms**.
- Snapshot includes tick, server time, `ackInputSeq`, entity state and sequenced events. Clients deduplicate events by sequence.

### 8.2 Authority rules

| Item | Client sends | Server decides |
| --- | --- | --- |
| Movement | Direction, jump press, sequence | Speed cap, gravity, collision, position, facing, state locks. Client predicts only its own motion. |
| Attack / ability | Input edge, aim vector, cursor target point | Hero alive and able; cooldown ready and enough mana; target point clamped to the ability's range; consumes resources; resolves the hit or area effect once. |
| Aim and ability target | Aim vector and cursor target point | Server clamps the target point to the ability's maximum range and resolves the area effect (AOE heal for allies, shield on self or ally, area damage). There is no ally-selection state (changed 2026-12-21; see Game Design §16). |
| Damage and critical hits | Nothing | Server rolls critical hits and applies formulas and caps. |
| Enemies and boss | Nothing | Spawns, movement, targets, telegraphs, attacks, phases, stagger and death. |
| Loot and inventory | Interact or pickup intent | Table result, potion cap, claim lock, range and one owner. |
| Civilians | Attack aimed at rope, interact | Rope-only damage, freed state, range, single claim, reward. |
| Potions and revives | Use or held revive input | Inventory, target, range, states, hold time and no-damage rules. |
| Mission result | Nothing | Victory or failure, result summary and idempotent progression write. |

### 8.3 Input timing and prediction

- Each accepted input is processed at most once, at the next server tick after receipt.
- The server caps queued input ahead of the simulation (for example, two ticks) to limit speed hacks.
- The client predicts its own movement (same speed, jump and bounds) and reconciles to the snapshot: snap when the error exceeds 64 px horizontally or 48 px vertically, otherwise converge smoothly. Remote entities render from the 100 ms buffer with up to 60 ms extrapolation; projectiles extrapolate up to 0.12 s. Damage, mana spend, cooldowns, loot and rewards come from the server.
- Errors under a small tolerance are corrected smoothly. Large position errors snap or replay unacknowledged inputs from the authoritative state.
- Remote players, enemies, projectiles, pickups, civilians and bosses render from a 100 ms interpolation buffer.
- There is no rollback for enemies or other players in v1 co-op.

---

## 9. Authentication (Planned), Rooms and Reconnection (Implemented in Phase 5)

**Phase 5 state:** rooms and reconnect grace are implemented in memory (`server/src/lobby/RoomManager.ts`). A player is identified by a server-generated player id and a random resume token kept in the tab's `sessionStorage`; online rooms use no accounts or cookies. The database added on 2026-12-23 (§12) holds accounts, profiles, weekly bests and feedback reports. Room state, scores and stats are in memory: after a server restart rooms are lost and clients fall back to the party menu (verified in the browser after a server restart).

### 9.1 Authentication and accounts (planned — not in Phase 5)

**Implemented differently (2026-12-23):** optional player-name + password accounts exist now (the planned guest-cookie account and the `player_*` tables below were not built). Sessions are `Authorization: Bearer` tokens kept in `localStorage` (not cookies), and profiles live in one `profiles` row per key. See §12 for the routes and the cloud-save rules. The points below stay as the original design target.

- Guests get a secure, `HttpOnly`, `SameSite=Strict`, `Secure` session cookie from the server in production.
- Session tokens are random 256-bit values. Only a hash is stored in PostgreSQL.
- The browser sends the cookie automatically on HTTPS/WSS upgrades. The server validates the session before accepting room actions.
- Optional account linking comes later. No external login provider is required for v1.
- Session tokens are never logged and never included in client error reports.

### 9.2 Room lifecycle and management

- A room has a unique six-character code from an unambiguous alphabet (no `0/O`, `1/I/L`). Codes come from the server and expire when the room closes.
- Each room has up to four player slots. Slots stay reserved during reconnect grace.
- The creator is the host for lobby actions. Host is a room role, not simulation authority. If the host drops, the role moves to the earliest joined connected player in the lobby or results.
- A mission start requires all connected players to be ready with valid, unique heroes when `allowDuplicateHeroes` is `false`.
- Room state is in memory. Only progression and results are persisted. After a server restart, rooms are lost and clients show a clear "session ended" state.
- Room state flow: `LOBBY` → `LOADING` → `ACTIVE` → `RESULTS` → `LOADING` (next or replay) or `CLOSED`. Empty rooms close after the grace window expires.

### 9.3 Reconnection and disconnects

- **Lobby:** a dropped player has **120 seconds** to reconnect. Their slot, hero and ready state stay reserved. The host role moves immediately if needed.
- **Mission:** a dropped player has **45 seconds** to reconnect. Their character becomes inactive: it is ignored for wipe checks, cannot be damaged and is not targeted by enemies. A reconnect with the same session and room token receives a full current snapshot and resumes control.
- If mission grace expires, the character is removed from the party and its persisted inventory working copy is finalized. Remaining players continue.
- A room with zero connected players is kept for the grace window, then closed. The abandoned mission is not recorded as a win.
- A refreshed page uses the guest session cookie and resume token to rejoin its reserved slot. If the room is gone, the client shows "party ended".
- The server sends `room.closed` or closes the socket on a restart. The client must recover to the menu without assuming local state is truth.

---

## 10. Security and Abuse Controls

- Exact origin allowlist at upgrade. Missing or wrong `Origin` returns HTTP `403`.
- Required subprotocol at upgrade. Missing it returns HTTP `400`.
- Strict schema validation with the shared parser. Unknown keys are rejected.
- 16 KB maximum frame, text-frames-only, 30 messages/s limit per connection.
- Display names are trimmed, length-limited and reject control characters. No user string is executed or rendered as HTML.
- Do not trust client-sent HP, mana, cooldown, damage, loot, revive or mission outcomes in later phases.
- Session cookies are `Secure`, `HttpOnly` and `SameSite=Strict`; WSS requires TLS. The server is the only holder of database credentials.
- Room join attempts will be rate-limited per IP and per session. Room codes are not enumerable at high rate.

---

## 11. Testing and Change Process

Phase 0 checks:

| Check | Command | Scope |
| --- | --- | --- |
| Shared contract and data tests | `cd server && npm test` | Builds server + shared contracts, runs `tests/protocol.test.mjs` and `tests/data.test.mjs`. |
| Protocol smoke test | `cd server && npm run smoke` with the server running | HTTP health, subprotocol rejection (400), origin rejection (403), handshake, three ping/pong round trips, clean close. |
| Browser proof | Open served Web build in Chromium | HTTPS page → WSS, `hello`/`welcome`, five confirmed pongs, Retry and `R` reconnect, failure and recovery. |

When changing the protocol:

1. Update `shared/protocol/v1.ts` or add the next version file.
2. Update server code and tests.
3. Update the Godot codecs or proof constants.
4. Update this document and the Technical Architecture if behavior changes.
5. Bump the protocol version and subprotocol for any breaking change. Never leave server and client constants out of step.

## 12. Accounts and Cloud Saves (HTTP, 2026-12-23)

Separate from the WebSocket protocol (`/ws`): these are plain HTTP routes on the same server and port (`server/src/http/accountApi.ts`). All answers are JSON with `Cache-Control: no-store`, CORS `*` (`authorization`, `content-type` allowed), `OPTIONS` → 204. Bodies: auth routes 4 KB, sync 64 KB.

| Route | Header / body | Answer |
| --- | --- | --- |
| `POST /auth/register` | `{username, password}` | 200 `{ok:true, token, account:{id, username, createdAt}}`; 400 `bad_username` / `bad_password` / `bad_body`; 409 `username_taken`; 413 `too_large`; 429 `rate_limited` (`Retry-After`) |
| `POST /auth/login` | `{username, password}` | 200 same as register; 401 `wrong_login` (unknown name and wrong password look the same); 429 |
| `POST /auth/logout` | `Authorization: Bearer <token>` | 200 `{ok:true}` |
| `GET /auth/me` | `Authorization: Bearer <token>` | 200 `{ok:true, account, cloud:{hasSave, updatedAt}}`; 401 `no_session` |
| `POST /profile/sync` | Bearer token, `{profile:{…}}` | 200 `{ok:true, key, profile:{…, profileKey}, created, merged, updatedAt}`; 401 `no_session`; 400 `bad_body`; 413 `too_large`; 429 |

- **Names and passwords:** name 3–20 characters `[A-Za-z0-9_]`, trimmed, unique without letter case (login accepts any case, returns the stored spelling). Password 8–64 characters. Hash `scrypt$16384$8$1$<salt hex>$<hash hex>` (16-byte salt, 32-byte key, constant-time compare). The raw password is never stored or logged.
- **Sessions:** 24 random bytes, base64url (32 characters); the database stores only the SHA-256 hex of the token (`sessions.token_hash`). 30-day expiry; an expired token answers 401 and its row is removed. Logout removes that one row.
- **Rate limits (in memory, per client address):** 20 requests to `/auth/register` and `/auth/login` per 10 minutes (both share one budget); 120 `/profile/sync` requests per minute. `429` includes `Retry-After` in seconds.
- **Cloud save:** the account's save is the `profiles` row with `account_id` = the account (one row per account, key `rb_…`). A guest row (`account_id` NULL) exists for devices that played online before signing in; a profile row's `data` is the same profile JSON the client stores.
  1. First sync of an account: the device's key is claimed if it is free or a guest row (the guest row is merged in: `created:true, merged:true`). If the key belongs to another account, the account gets a new key and only its own data (`merged:false`); the other row is not touched.
  2. Later syncs: the account keeps its key; the incoming profile is merged into the account's save. A guest row under the incoming key is merged and removed; a key of another account is ignored.
  3. Merge: XP = higher (level follows XP); potions = from the newer `updatedAt`; unlocked heroes = union; completed missions = higher count, lower best time; hero records = better score, then better time (whole record); stats = higher per counter; future unlocks = higher per count; `updatedAt` = server time. If one side is missing, the other side is the whole save.
- **Client storage (web):** `realmbreakers.account.v1` = `{version, token, account}`; `realmbreakers.guest.v1` = the guest profile JSON saved at sign-in and restored at sign-out. Desktop: `user://account.json` and `user://guest_profile.json`. The token is sent only in the `Authorization` header and is not part of the published game state.
- **Automatic save (client):** `Profile.changed` starts a 2-second timer; `Account` then calls `POST /profile/sync`. A profile change while a sync is on its way keeps the local profile and is sent in the next request. A failed save retries after 15 s. A 401 answer ends the session on the device and restores the guest profile.
- **Database:** PostgreSQL when `DATABASE_URL` is set, otherwise SQLite (`DATABASE_PATH`, default `var/game.db`). Tables, backups and the legacy JSON import: [PHASE_15_REPORT.md](PHASE_15_REPORT.md) §2, §5.

---

