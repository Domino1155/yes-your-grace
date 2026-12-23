# Phase 5 Report — Online Multiplayer and Cooperative Gameplay

| Field | Value |
| --- | --- |
| Date | 2026-12-21 |
| Build | Web export, `0.6.0`, phase label "PHASE 5 PROTOTYPE" (`index.pck` 2,812,868 bytes, 12:15 UTC) |
| Scope | Browser-based online multiplayer for 1–4 players on the approved architecture: Godot WebSocket client → authoritative Node.js 24 + TypeScript server, protocol v2 (`realmbreakers.v2`) |
| Status | **Complete — awaiting approval. Phase 6 has not started.** |
| Evidence | [`docs/evidence/`](evidence) (`phase-5-*`): 7 screenshots, browser results JSON, 5 log files |

## 1. Summary

- The approved architecture is unchanged: the Godot client connects over WebSocket to the authoritative Node.js server. The server negotiates protocol v2 (`realmbreakers.v2`) and still accepts the Phase 0 proof client on v1 (`realmbreakers.v1`).
- Main menu **MULTIPLAYER** opens the party menu: display name, **CREATE PARTY**, **JOIN PARTY** with a 6-character room code entry, and **BACK TO MAIN MENU**.
- Create Party makes the caller host, the server generates a unique room code and a shareable invite URL (`…/index.html?room=CODE`). Joining works by typed code or invite URL. A room holds at most 4 players (the 5th gets `room_full`, shown as `ROOM IS FULL (4 PLAYERS MAXIMUM).`).
- The lobby shows every player, hero, ready state, host marker and connection state. Heroes can be changed (a taken hero is refused, a hero change clears ready). Only the host can start, and only when every player is ready.
- The mission runs on the server at 30 Hz with snapshots at 20 Hz. The server validates and resolves movement, attacks, abilities, mana, cooldowns, damage, enemy AI, potions, ropes and rescues, loot, revives, mission failure and mission success.
- The client predicts its own movement (same speed, jump and bounds as the server) and reconciles to the snapshot (snap on large error, smooth correction otherwise); remote players, enemies, projectiles, civilians, containers and pickups render from a 100 ms interpolation buffer with short extrapolation.
- Downed state, normal revive (10 s hold, reviver frozen, progress bar, interrupt on release or damage, one reviver), potion revive (instant, consumes the reviver's potion), Mission Failed / Retry Mission / Return to Main Menu, Mission Complete, retry, host migration, disconnect grace and reconnect/resume all work in the browser.
- Verified in the browser with 4, 3, 2 and 1-client sessions (separate client instances on the grid page `mp_test.html`, each with its own WebSocket and session): 4-player session on `TK77NQ`, 3-player session on `BSYDWU`, 2-player full mission clear on `6UUUSG` (9 bandits, 4 civilians, 3 containers, Mission Complete) and a 1-player online party on `CB2945` (§7).
- Automated: **48 server tests**, 833 Phase 4 checks, 1082 Phase 3 checks, 885 combat checks, input map check and data validation — all passing (§8).

## 2. Architecture (Approved, Not Changed)

```text
Godot 4.8 Web client (GDScript)                 Node.js 24 + TypeScript server
  Net autoload  ── WebSocket (realmbreakers.v2) ──►  ConnectionHub  (handshake, v1/v2 negotiation, rate limit)
  mp_mission    ◄── snapshot 20 Hz, events ─────────  RoomManager   (rooms, lobby, grace, results, resume)
  prediction / interpolation                          MissionSim    (30 Hz, TS port of the GDScript combat core)
                                                      Combat / EnemyAI / Civilians
```

- **No architecture change.** The solo game (Play Solo, character selection, Mission 1, Combat Arena) is untouched and still runs entirely in the client.
- Protocol v2 is a new subprotocol in [`shared/protocol/v2.ts`](../shared/protocol/v2.ts); v1 is unchanged. The server chooses `realmbreakers.v2` when the client offers it, otherwise the Phase 0 v1 path.
- The server simulation is a TypeScript port of the GDScript combat core (`client/src/combat`), driven by the same `shared/data` files. The client never decides damage, loot, rewards or mission results.
- Client input is 30 Hz; `aimX/aimY` are absolute world coordinates of the cursor. Movement uses a held axis; jump, primary (also held), ability, potion and interact edges are validated on the server.

## 3. Deliverables Checklist

### 3.1 Party menu, create, join, lobby

| Requirement | Implementation | Verified |
| --- | --- | --- |
| Multiplayer menu: Create Party, Join Party, room-code entry, Back | `client/src/ui/multiplayer_menu.gd` (name field, code field uppercased and filtered, status line, **BACK TO MAIN MENU**) | Browser |
| Create Party: creator is host, unique code, invite URL | `RoomManager.createRoom`; code alphabet `ABCDEFGHJKMNPQRSTUVWXYZ23456789` (no 0/1/O/I/L), 6 characters; invite URL `…/index.html?room=CODE` | Browser + Server |
| Join by invite URL or code | `?room=CODE` auto-join flow in the loading screen and party menu; typed code join; errors shown in the party menu (`room_not_found`, `room_full`, `already_in_room`) | Browser + Server |
| Maximum 4 players | `MAX_PLAYERS = 4`, `balance.rules.maxPartySize = 4`; 5th join rejected with `room_full` | Browser + Server |
| Lobby: players, names, heroes, ready, host marker, connection state | `client/src/ui/lobby_screen.gd`; hero list with taken heroes disabled; Copy Code / Copy Link; hint line for host and guests | Browser |
| Hero select / change before start | `lobby.selectHero`; changing hero clears ready; a hero held by another player is refused (`hero_taken`) | Browser + Server |
| Host starts only when the party is ready | `lobby.start`: host only (`not_host`), all ready (`not_ready`) | Browser + Server |

### 3.2 Gameplay synchronisation and authority

| System | Server authority | Client presentation | Verified |
| --- | --- | --- | --- |
| Movement, facing, jump, bounds | Speed, gravity, jump impulse, world bounds, locks (downed, frozen, stunned, revive hold) | Local prediction of the own hero; remote heroes interpolated from snapshots; run/jump/fall/idle animations from snapshot `anim` | Browser (4p, 3p, 2p) + Server |
| Primary attack, projectiles, abilities | `CombatEngine.tryCast`: casting state, cooldown, mana, aim, range, projectiles, areas, damage, buffs | Cast events drive one-shot animations and VFX; HUD cooldown and mana come from the snapshot | Browser (Volley, Heal, Shield, Enrage) + Server |
| HP, mana, buffs, potions, shields | Damage formula, defence, shields, heal percent (40 %), potion cap 3 | HP/mana bars, buff chips, potion count, toasts | Browser + Server |
| Enemies and waves | Spawn triggers (`enter` x ≥ 1620; next wave after the previous is cleared, 0.8 s delay), patrol, alert, pursuit, telegraphed attacks, projectiles, areas, deaths | Enemy sprites, telegraph ring, HP bars, wave toasts ("BANDITS INCOMING - N ENEMIES", "WAVE CLEARED!") | Browser + Server |
| Party size scaling | Enemy and boss HP ×1.0 / 1.6 / 2.2 / 2.8 for 1–4 players (`balance.json partySizeScaling`) | — | Browser (55, 88, 121, 154 HP swordsmen) + Server |
| Loot containers and pickups | Attack-open (any container hit by a damage event) and hold-Interact open for `openMethod: interact` containers; loot table roll; pickup collection by proximity | Container open toasts, pickup toasts, buffs applied | Browser (crate, barrel, supply box open; pickups and buffs) + Server |
| Civilians and rewards | Rope-only damage, rope break, freed → waiting, claim once in `interactRange` 80, reward table roll with potion reroll at cap | Rope state, freed/waiting/rescued animation, indicator, reward toast ("REWARD: …") | Browser (4/4 rescued, 3 reward toasts) + Server |
| Mission progress and result | Waves cleared + all civilians rescued → `success`; every connected player downed → `failed`; stats recorded | Mission Failed / Mission Complete overlay with stats; RETRY MISSION and RETURN TO MAIN MENU | Browser (both results) + Server |

### 3.3 Downed, revive, potion revive

| Requirement | Behaviour | Verified |
| --- | --- | --- |
| Downed state | 0 HP stops movement and attacks, hero shows the downed animation, HUD shows the downed banner and hint, downed players are excluded from being targeted | Browser + Server |
| Normal revive | Hold Revive within `reviveRange` 100 px for 10 uninterrupted seconds; reviver cannot move, attack or use items; progress bar for both players; releasing cancels ("REVIVE CANCELLED"); a second helper is refused ("… IS ALREADY REVIVING THIS PLAYER"); damage to the reviver interrupts | Browser (4p session: fill, cancel, completion 53 HP = 35 % of 150) + Server |
| Potion revive | Using a potion next to a downed teammate revives them instantly at 35 % HP and consumes one potion from the reviver | Browser (4p: BOB 40 HP = 35 % of 115, CARA potions 3 → 2) + Server |
| Downed lockout | A downed player cannot move, attack, use abilities, potions or items | Server |

### 3.4 Mission failure, success, retry, leaving

| Requirement | Behaviour | Verified |
| --- | --- | --- |
| Mission failure | All connected, non-removed players downed → `mission.result` (failed, `all_players_downed`) + stats → results overlay on every client | Browser (4p and 3p) + Server |
| Mission success | All 4 waves cleared and all 4 civilians rescued → `mission.result` (success, `all_waves_cleared_and_civilians_rescued`) + stats | Browser (2p) + Server |
| Retry | Any connected player can retry from the results overlay: fresh sim, new seed, full HP and potions, dropped disconnected players; refused with `mission_running` while a mission is active | Browser (4p non-host, 3p non-host, 2p from Mission Complete) + Server |
| Return to Main Menu | Leaves the room; host leaving migrates the host to the next connected player; remaining players continue | Browser (4p) + Server |
| Leave confirm | `Esc` in a mission opens LEAVE THE MISSION? (KEEP PLAYING / LEAVE MISSION); KEEP PLAYING resumes; LEAVE MISSION returns to the party menu and removes the hero from the mission | Browser (2p, `phase-5-leave-confirm.png`) |

### 3.5 Disconnects, reconnect, host migration, cleanup

| Scenario | Behaviour | Verified |
| --- | --- | --- |
| Lobby disconnect | Player marked disconnected, host migrates if needed, grace 120 s (`lobbyDisconnectGraceSeconds`) then removal and room cleanup | Server |
| Mission disconnect | Hero deactivates (not targetable, not attacked, not counted for the wipe), revive state interrupted, 45 s grace (`reconnectGraceSeconds`); if the remaining connected players are all downed the mission fails | Server |
| Reconnect inside grace | Same player id, fresh `mission.start`, snapshots and events resume, input stream restarts | Browser (netDrop on CARA reconnects in ~4 s, moves again) + Server |
| Page refresh / resume | `sessionStorage` resume token per tab; reload resumes into the lobby, the active mission or the results overlay; cleared on explicit leave | Browser (4p: resume into mission and into results) |
| Host disconnect | Host migrates to the next connected player | Browser (4p: ALICE leaves → DINA host) + Server |
| Grace expiry / leave | Hero removed from the simulation, events `player_left`, room and mission state stay valid; empty rooms are removed | Server |

## 4. Protocol v2 (`realmbreakers.v2`)

Defined in [`shared/protocol/v2.ts`](../shared/protocol/v2.ts) with Zod validation for both directions (16 KB message limit, 80 messages per second per connection).

| Direction | Messages |
| --- | --- |
| C → S | `hello` (protocol 2, name, client, optional resume token), `ping`, `room.create`, `room.join`, `room.leave`, `lobby.selectHero`, `lobby.ready`, `lobby.start`, `input`, `mission.retry`, `mission.leave` |
| S → C | `welcome` (player id, resume token, resumed flag, room code), `pong`, `error`, `room.state`, `room.closed`, `mission.start`, `snapshot`, `mission.result` |

- `input`: `seq`, `move` (−1/0/1), absolute world `aimX/aimY`, booleans `jump, primary, ability, potion, interact, revive`.
- `snapshot` (20 Hz): `tick`, `time`, `snapshotSeq`, `you` (`ackSeq`, `reviveProgress`, `reviveTarget`, `beingRevivedBy`, `interactProgress`, `reviveHoldSeconds`), `mission`, `players`, `enemies`, `projectiles`, `areas`, `civilians`, `containers`, `pickups`, `waves`, `events`.
- `mission.start`: mission, encounter, seed, data version, width, ground, spawn, tick/snapshot rates, interpolation delay and all gameplay rules the client mirrors (potions, heal %, revive hold, revive range, revive %, interact range, roster).
- Error codes: `invalid_json`, `invalid_message`, `handshake_required`, `already_handshaken`, `rate_limited`, `unsupported_frame`, `bad_request`, `room_not_found`, `room_full`, `already_in_room`, `not_in_room`, `not_host`, `not_ready`, `invalid_hero`, `hero_taken`, `mission_running`, `not_in_mission`.
- Ordering rule: `welcome` is always sent before the resumed `room.state` / `mission.start` / `mission.result`, so a reconnecting client knows its player id first.
- Input stream rule: every mission (re)start begins a new client input stream near `seq` 1. Packets that arrive before the first new-stream packet and carry a high seq (stale packets from the previous mission stream) are dropped and never move `ackSeq`; the first low-seq packet re-bases `ackSeq` to 0. This fixed the "controls dead after retry" bug (§9).

## 5. Server Changes

| File | Role |
| --- | --- |
| [`server/src/index.ts`](../server/src/index.ts) | HTTP health (phase `phase-5-multiplayer`, `protocolVersionV2: 2`), static Web export, `/ws` upgrade, 10 ms loop ticking `ConnectionHub` |
| [`server/src/net/ConnectionHub.ts`](../server/src/net/ConnectionHub.ts) | Per-connection v1/v2 negotiation (`Sec-WebSocket-Protocol`), hello, rate limit, 16 KB frames, ping/pong, resume-token lookup, hand-off to `RoomManager` |
| [`server/src/lobby/RoomManager.ts`](../server/src/lobby/RoomManager.ts) | Sessions, rooms (code, host, roster, ready, heroes), start rules, mission launch, retry, results, disconnect grace, host migration, resume state, stats for health |
| [`server/src/sim/mission.ts`](../server/src/sim/mission.ts) | `MissionSim`: players, input intake and ack, movement, casts, potions, interact hold, revives, waves, loot, pickups, civilians, mission outcome, snapshots, events |
| [`server/src/sim/combat.ts`](../server/src/sim/combat.ts), [`ai.ts`](../server/src/sim/ai.ts), [`civilians.ts`](../server/src/sim/civilians.ts) | TypeScript port of the GDScript combat core, bandit AI and civilian rescue, driven by the same data files |

## 6. Client Changes

| File | Role |
| --- | --- |
| [`client/src/net/net.gd`](../client/src/net/net.gd) | `Net` autoload: WebSocket, v2 handshake, hello/ping, room and mission state, snapshot buffer, event dedup, 30 Hz input stream, session resume token, reconnect with backoff, `debug_simulate_drop()`, `get_debug_state()` |
| [`client/src/ui/multiplayer_menu.gd`](../client/src/ui/multiplayer_menu.gd) | Party menu: name, create party, join by code, invite state, errors |
| [`client/src/ui/lobby_screen.gd`](../client/src/ui/lobby_screen.gd) | Party lobby: roster, host marker, hero buttons, ready, start, invite URL, copy buttons, leave |
| [`client/src/mission/mp_mission.gd`](../client/src/mission/mp_mission.gd) | Multiplayer mission screen: prediction and reconciliation, interpolation, HUD, ability/potion/interact/revive input, revive/potion-revive UI, mission results overlay, leave-confirm dialog, debug state |
| [`client/src/mission/mp_world.gd`](../client/src/mission/mp_world.gd), [`mp_fx.gd`](../client/src/mission/mp_fx.gd) | World rendering (heroes, enemies, civilians, containers, pickups, projectiles, areas) and effects |
| [`client/src/app.gd`](../client/src/app.gd), [`loading_screen.gd`](../client/src/ui/loading_screen.gd), `main_menu.gd`, `credits_screen.gd`, `project.godot` | Version 0.6.0, screens `multiplayer`/`lobby`/`mp_mission`, server-driven navigation, resume and `?room=` invite on loading |
| [`client/src/core/web_bridge.gd`](../client/src/core/web_bridge.gd) | Browser test queue ops: `click`, `motion`, `action`, `text`, `key`, `aim`, `netDrop` |
| `client/build/web/mp_test.html` | Test grid page: 4 iframes of the Web build with distinct names (`?name=`), for multi-client browser runs |

## 7. Browser Verification

Method: the cloud VM browser opened `/mp_test.html?n=4&names=ALICE,BOB,CARA,DINA` — four iframes, each a full Godot Web client with its own WebSocket connection, sessionStorage key and resume token. The parent page drove each client through the WebBridge test queue (clicks on UI rectangles, `action` press/release for game inputs, `aim` for the cursor point, `key` for Esc, `netDrop` to cut one client's socket). The browser tab must stay visible: a hidden tab suspends `requestAnimationFrame` and freezes the Godot main loop (browser behaviour, not a game bug; one test run stalled this way and was repeated with the tab visible).

Sessions (details in [`docs/evidence/phase-5-browser-results.json`](evidence/phase-5-browser-results.json)):

| Session | Room | Build | Result |
| --- | --- | --- | --- |
| 4 players: ALICE archer (host), BOB healer, CARA templar, DINA berserker | `TK77NQ` | 11:58 UTC | Menu, create/join (code, invite URL, invalid code, room full), lobby rules, start, movement and prediction, wave 1 and 2, enemy kills, crate + pickup + buff, rope cut, potion heal, all four abilities, normal revive (fill, cancel, 10 s completion), potion revive, Mission Failed overlay, reload resume (mission and results), netDrop reconnect, non-host retry, host migration, 3-player retry after ALICE left. Two Mission Failed results: (bandits 2, downs 7, revives 2, potion revives 1, 151.5 s) and (bandits 2, downs 5, potion revives 1, 136.4 s) |
| 3 players: ALICE archer (host), BOB healer, CARA berserker | `BSYDWU` | 12:04–12:15 UTC | Join by code, lobby, start, movement and abilities on all 3, wave 1 with 121 HP swordsmen, held-primary damage and kill, Mission Failed overlay on all 3, non-host retry (new seed `1028330176`, inputs acknowledged and moving at once after the stale-stream fix), further attempts failed at wave 1 (3-player scaling) |
| 2 players: ALICE archer (host), BOB berserker | `6UUUSG` | 12:15 UTC (final build) | **Mission Complete**: 4 waves, 9 bandits defeated, 4 civilians rescued, 3 containers opened, 3 pickups collected, 0 downs, 69.3 s, overlay on both clients; reward toasts; IRON SKIN raised BOB max HP 150 → 195; retry from Mission Complete → seed `725772554`; Esc leave-confirm dialog, KEEP PLAYING, then LEAVE MISSION → ALICE back in the party menu, BOB continues alone. Earlier run in the same room failed at the last enemy (8 bandits, 4 civilians, 3 containers, 88.7 s) and retried |
| 1 player in an online party: ALICE archer | `CB2945` | 12:15 UTC (final build) | Party of one starts; enemy HP ×1.0 (swordsmen 55 HP); rope cut, freed → waiting, Interact claim with reward; crate, barrel and supply box opened; waves 1–3 cleared; 3 civilians rescued; failed on wave 4 with stats (bandits 7, civilians 3, 64.2 s) |

Screenshots:

| File | Content |
| --- | --- |
| `docs/evidence/phase-5-lobby-4p.png` | 4-player party lobby, room `TK77NQ`, all ready, host hint and guest hint, invite URL, Copy Code / Copy Link |
| `docs/evidence/phase-5-mission-start-4p.png` | 4-player mission running after host Start (earlier build in the same session) |
| `docs/evidence/phase-5-revive-progress-4p.png` | BOB holding Revive on DINA (53 %), DINA "BOB IS REVIVING YOU 53 %", ALICE downed hint, BOB "REVIVING DINA / HOLD REVIVE - RELEASE TO CANCEL" |
| `docs/evidence/phase-5-mission-failed-4p.png` | Mission Failed overlay with stats and both buttons on all 4 clients |
| `docs/evidence/phase-5-mission-failed-3p.png` | Mission Failed overlay on the 3 clients of room `BSYDWU` (DINA on the party menu) |
| `docs/evidence/phase-5-mission-complete-2p.png` | **Mission Complete** overlay with stats on both clients of the 2-player clear |
| `docs/evidence/phase-5-leave-confirm.png` | LEAVE THE MISSION? dialog (KEEP PLAYING / LEAVE MISSION) on ALICE while BOB keeps playing |

### 7.1 Not observed in the browser

- **Supply box opened by hold-Interact.** In every browser run the supply box (x 2310) was opened by a primary attack hitting it during the wave 4 fight. The hold-Interact open path is covered by the server test `loot containers: attack-open and hold-interact open spawn pickups that heroes collect`; the client sends Interact held every tick, but the browser never showed the hold-open itself.
- **Normal and potion revive on the final build.** Both were verified in the 4-player session on the 11:58 UTC build; not repeated on the 13:03 UTC build. The final build changed only primary input, the server input-stream rule, a native Origin header and the published `perf` block.
- **Page reload resume on the final build.** Verified in the 4-player session on the 11:58 UTC build; not repeated on the 13:03 UTC build. Resume after a dropped socket was repeated on the final build (§7.2).
- **Abuse and limit paths** (rate limit, malformed frames, invalid messages, duplicate joins): server tests only.
- **Bandwidth**: not measured. Frame rate and latency were measured in §7.2, with the limits stated there (software renderer on a 2 vCPU cloud VM).

### 7.2 Stress and Reliability Tests (13:03 UTC Final Build)

New automated suites:

| Suite | Command | What it does | Result |
| --- | --- | --- | --- |
| `server/tests/stress-ws.stress.mjs` | `cd server && npm run test:stress` | Starts the built server on a private port; protocol v2 WebSocket clients drive real missions | **2 tests passed** (log `docs/evidence/phase-5-stress-server.txt`) |
| `tools/test_mp_client.gd` | `godot --headless --path client -s ../tools/test_mp_client.gd -- --ws=ws://127.0.0.1:3100/ws` (server running) | Eight instances of the real GDScript client (`client/src/net/net.gd`) in two rooms of four | **30 checks passed, 0 failed** in two consecutive runs (log `docs/evidence/phase-5-stress-gdscript-clients.txt`) |

Server stress results (`npm run test:stress`):

| Scenario | Result |
| --- | --- |
| Load: 6 rooms × 4 players = 24 clients, 30 Hz inputs, 12 s | Snapshot rate 19.9–20.0/s per client (nominal 20), inter-snapshot gap p95 ≤ 72 ms, max ≤ 79 ms, ping RTT p95 ≤ 4 ms, input ack lag ≤ 3, 24/24 heroes moved, all 6 rooms spawned enemies, 0 client errors, 0 server stderr output; after all leave, 0 rooms and 0 players in rooms |
| Desync (load) | World state (mission, players, enemies, projectiles, areas, civilians, containers, pickups, waves, events; everything except `you`) hashed per server tick on every client: **1440 ticks compared, 0 mismatches** |
| Chaos: 3 rooms × 4, drop one player per room, resume 1.2 s later | Same player id kept, welcome message "Reconnected…", mission state re-sent, 19–20 snapshots in the first second after resume, first input of the new stream accepted (ackSeq 1) |
| Chaos: host drops | Host role moves to the next connected player; the old host resumes as a guest with the same player id |
| Chaos: one player drops and does not return | Other clients see `connected: false`; they keep 20/s snapshots; after the others leave, that room stays open with 1 player (slot reserved during the 45 s reconnect grace window) |
| Chaos: consistency | 0 desync across the 3 rooms after reconnects (150 ticks compared), 0 client errors, snapshot rate 20/s, gap p95 ≤ 73 ms |

Headless real-client results (`tools/test_mp_client.gd`, 8 clients, 2 rooms):

| Check group | Result |
| --- | --- |
| Handshake, Create Party, Join by code, distinct heroes, non-host Start refused (`not_host`), ready flags, Start → same seed on all players | passed |
| Snapshots: ≥ 19.9/s per client, gap p95 76–77 ms, max 77–80 ms (loopback), ping avg 11–13 ms, ack lag max 0 | passed |
| Movement: every hero's travel matches `moveSpeed × time` | passed |
| Wave spawn on every client; primary casts recorded (`cast_completed` events: 448–452 per run) | passed |
| Desync: 412 ticks compared in total (walk 88, fight 300, after reconnect 24) | **0 mismatches** |
| `netDrop` on one client: reconnect loop → other clients see `connected: false` → auto reconnect (counter 1, same player id) → others see `connected: true` → 21–22 snapshots in the next second → forced walk accepted (x 1541 → 1296) → ack lag 0 | passed |
| Clean leave of all 8 clients | passed |

Browser run on the 13:03 UTC build (grid page `/mp_test.html?n=4&names=ALICE,BOB,CARA,DINA`, room `6D3KD9`, seed `1092644478`, 289 s; see `docs/evidence/phase-5-stress-browser.json`):

| Measurement | Grid: 4 Web clients in one tab | Single Web client in its own tab (`3W7DQ8`, 1-player online party) |
| --- | --- | --- |
| Render rate (`Engine.get_process_frames` / `Engine.get_frames_per_second`) | 6.3–6.6 FPS per client (the four share one main thread and the VM's software renderer) | 19.5 FPS avg, min field value 17 |
| Snapshot rate | 19.9–20.0/s in every window (fight, idle, under server load, after reconnect) | 20.0/s |
| Input send rate | 25.4–26.5/s (frame-paced) | 30.0/s |
| Client-measured ping (`pong` − send) | avg 292–382 ms (includes frame pacing: one frame ≈ 150 ms at 6.4 FPS) | avg 161 ms |
| Input ack lag (sent − ackSeq) | avg 8.3–11.1, max 20 | avg 5.9 |
| Prediction lead (`predX` − `serverX`) | avg 2.6–3.2 px, max 75–93 px during fights and knockback | not sampled |
| Downed samples / non-connected samples | 0 downed; CARA 8 samples while reconnecting | – |

- **Desync (browser):** every `tick + snapshotSeq` seen by two or more browser clients compared identical: **2061 keys, 0 mismatches** (players, enemies, civilians, containers, pickups and mission state without interpolated `renderX/renderY`).
- **netDrop (browser, CARA):** status `reconnecting` at 39138 ms, `connected` again at 41356 ms (**2.39 s**), reconnect counter 1, same player id `p_c1a980fa`, snapshots resumed, new input stream restarted at seq 0 with ack following (seq 16 → ack 4 at ~300 ms latency), mission stayed active for all four clients.
- **Server load during the browser run:** 8 extra rooms × 4 Node protocol v2 clients (32 players, 30 Hz inputs) on the same server for 20 s while the four browser clients kept playing: snapshot rate 20.0/s min, gap p95 ≤ 75 ms, max 80 ms, RTT avg ≤ 3.8 ms, ack lag ≤ 2, 0 errors, 0 desync over 3200 compared ticks; health showed 9 rooms / 36 players during the run and 1 room / 4 players (the browser room) after it (`docs/evidence/phase-5-stress-browser-under-load.txt`). The browser clients' FPS (6.4 → 6.6), snapshot rate (19.8 → 20.0/s) and ping did not change under the extra load.
- **Gameplay in the browser stress runs:** bots cleared waves 1–4 in room `6D3KD9` (4 players) and in room `3W7DQ8` (one player in an online party, single tab, left via Esc → LEAVE MISSION; the room closed at once). Missions stayed active because the bots do not rescue civilians.
- **Evidence:** `docs/evidence/phase-5-stress-browser.json`, `phase-5-stress-browser-under-load.txt`, `phase-5-stress-grid-4p.png`, `phase-5-stress-single-client-1p.png`.

Limits of the browser stress run:

- The cloud browser renders only one tab at a time (hidden tabs pause `requestAnimationFrame` and freeze the Godot client), so "multiple browsers" is approximated by four separate Godot Web client instances in iframes (each its own WASM instance, WebSocket connection, sessionStorage key and player id) in one visible tab, plus 32 Node protocol clients in other rooms. Four separate visible browser windows were not tested.
- FPS numbers come from a 2 vCPU cloud VM with software WebGL; they do not predict a desktop browser with GPU rendering. The low FPS is CPU-bound rendering, not a server or network stall: snapshot delivery stayed at 20/s and ack lag stayed small.
- Not measured: bandwidth per client, long-duration soak beyond the 289 s grid run, packet loss injection (only socket drop and reconnect were simulated).

## 8. Automated Checks (Run on the Final Code)

| Suite | Result | Log |
| --- | --- | --- |
| Server + shared contract (`cd server && npm test`) | **48 passed, 0 failed** | `docs/evidence/phase-5-server-tests.txt` |
| Data validation (`npm run validate:data`) | Valid: 5 heroes, 10 abilities, 5 enemy archetypes, 6 buffs, 4 loot containers, 4 loot tables, 1 civilian type, 1 mission, 38 enemy spawns, 4 mission civilians, 16.5 min target, 2 training dummies, 4 training spawns, 6 buff pedestals, 1 encounter, 3 encounter loot | `docs/evidence/phase-5-server-tests.txt` |
| Phase 4 suite (`tools/test_phase4.gd`) | 833 passed, 0 failed | `docs/evidence/phase-5-regression-phase4.txt` |
| Phase 3 suite (`tools/test_phase3.gd`) | 1082 passed, 0 failed | `docs/evidence/phase-5-regression-phase3.txt` |
| Combat suite (`tools/test_combat.gd`) | 885 passed, 0 failed | `docs/evidence/phase-5-regression-combat.txt` |
| Input map (`tools/verify_input_map.gd`) | OK: 11 actions, 22 events | `docs/evidence/phase-5-regression-input.txt` |
| Stress suite (`cd server && npm run test:stress`) | **2 passed, 0 failed** (24-player load, disconnect/reconnect/host-loss chaos) | `docs/evidence/phase-5-stress-server.txt` |
| Headless multi-client suite (`tools/test_mp_client.gd`, 8 real GDScript clients, 2 runs) | **30 passed, 0 failed** in both runs | `docs/evidence/phase-5-stress-gdscript-clients.txt` |

Server test files: `tests/protocol-v2.test.mjs` (v2 schema and constants), `tests/rules.test.mjs` (rule data), `tests/sim.test.mjs` (13 simulation tests: movement, casts, abilities, damage, AI, civilians, loot/hold-Interact, revives, potion revive, failure wipe rule, player removal), `tests/multiplayer.test.mjs` (9 room tests: create/join/capacity/heroes/ready, host start + 20 Hz snapshots, lobby disconnect and host migration, mission disconnect/reconnect/grace, host migration mid-mission, failure + retry with stale-stream check, success condition, unique codes and stats), `server/tests/ws-multiplayer.test.mjs` (real WebSockets: healthz and v1 proof negotiation, two players through a full mission with a reconnect, 4-player room and `room_full`), `tests/data.test.mjs` and `tests/protocol.test.mjs` (Phase 0/1 data and v1 contract, unchanged).

## 9. Defects Found in the Browser Runs and Fixed

| Defect | Cause | Fix |
| --- | --- | --- |
| Heroes could not move or use abilities after RETRY MISSION (ackSeq stuck at the previous mission's last seq) | An input packet from the old stream (sent just before the client processed `mission.start`) arrived after the new sim was created, moved `ackSeq` to the old high value, and the new stream starting at seq 1 was rejected as stale for minutes | `MissionSim`: `awaitStreamStart` flag (set on mission creation and on reconnect); the first input of a new stream (seq ≤ 30) re-bases `ackSeq` to 0; stale high-seq packets are dropped. Regression test added in `tests/multiplayer.test.mjs` ("mission failure broadcasts mission.result with stats; any connected player can retry") |
| Holding Primary Attack only swung once and then stopped | The client sent `primary` only as a press edge; the server casts Primary while the input is true | `Net.set_primary_held()` is fed from `Input.is_action_pressed("primary_attack")` every tick; the message carries `primary = edge or held` |
| After a page reload the client could act on a room state before it knew its player id | Resume state was sent before `welcome` | `welcome` is now always sent first, then `room.state`/`mission.start`/`mission.result` |
| Results overlay buttons overlapped the stats; lobby buttons overlapped | Layout values | Panel Rect2(150, 26, 340, 306), RETRY (190, 226, 260, 30), RETURN TO MAIN MENU (190, 262, 260, 30); lobby Ready (14, 318, 166, 31), Start (186, 318, 196, 31), Leave (488, 318, 168, 31) — confirmed in `phase-5-mission-failed-4p.png`, `phase-5-mission-complete-2p.png`, `phase-5-lobby-4p.png` |
| Invite URL overflowed the lobby panel | Long text | Shown truncated (`_short_invite_url`), full URL kept for Copy Link |

## 10. Design Decisions Recorded Here

- **Client input stream restart on every mission (re)start**: the server accepts the first input with seq ≤ 30 as the new stream baseline and ignores higher-seq packets until then, because WebSocket ordering guarantees all packets of the old stream arrive before the first packet of the new stream.
- **Being-revived progress on the downed player**: the server broadcasts `you.beingRevivedBy`, not the reviver's hold progress; the downed client derives its own progress timer from the change of `beingRevivedBy` and `reviveHoldSeconds`.
- **Retry drops disconnected players** and keeps connected players and their hero choices; any connected player may retry.
- **Any primary attack that hits a container opens it** (existing server rule), including containers marked `openMethod: interact`; Interact-hold remains the alternative for interact containers.
- **Browser test harness**: `client/build/web/mp_test.html` is a build-output-only page (not part of the game) that embeds four clients with distinct names; WebBridge test ops were extended for it.
- **Published `perf` block**: `app.gd` adds `perf` (`fps`, `frames`, `physicsFrames`, `nowMs`) to the debug state so browser runs can measure render rate and frame drops.
- **Native Origin header**: browsers send `Origin` automatically; native and headless builds (the GDScript client test) set `Origin` from `RB_WS_ORIGIN` (default `http://localhost:3000`) so the server origin allow-list accepts the upgrade. Web behaviour is unchanged.

## 11. Preserved Systems

- Phase 0 connection proof (v1 negotiation, protocol tests) — unchanged, still passing (`protocol v1 (Phase 0 proof) still negotiates on /ws`).
- Solo Play, character selection, Mission 1 (Phase 4) and the Combat Arena — no code changes in `client/src/mission/mission.gd`, `client/src/combat`, `client/src/arena`, `client/src/gameplay` or `shared/data` for this phase; Phase 3/4/combat suites pass unchanged.
- Data files: `client/data/` is synced from `shared/data` (`node tools/sync_client_data.mjs`), including the Phase 4 `encounters.json` and `loot.json` needed by the server.

## 12. Outstanding by Design (Not Phase 5)

- Mission 1 full length, boss Rusk, narrative content — Phase 6.
- Loot, potions, buffs and progression systems beyond the Phase 4/5 data — Phase 7.
- Art, animation, UI, audio polish — Phases 8–9.
- Balance tuning: with 2–4 players the bandit waves are demanding for automated play; no balance values were changed in this phase.
- Controller aiming in multiplayer (mouse aim only, as in the solo combat arena).

## 13. Approval Gate

Phase 5 is complete and awaits approval. Phase 6 (Mission 1, level design and Rusk) has not started and will not start before approval. See the [Phase 5 browser results](evidence/phase-5-browser-results.json), the screenshots in [`docs/evidence/`](evidence) (`phase-5-*.png`) and the logs listed in §8.

## 14. Addendum (2026-12-21) — Character Scale, Terrain and Crouch Drop

A follow-up request (after Phase 5) asked for Metal Slug-style proportions, larger props and level terrain with jump-over obstacles, stairs and hold-`S` + `Space` jump-downs. No protocol version or architecture change; version label stays `0.6.0` / "PHASE 5 PROTOTYPE".

**Changes**

- `client/src/core/actor_scale.gd` (new): `SCALE = 1.0`, `HERO_VISUAL_HEIGHT = 65`, `CIVILIAN_VISUAL_HEIGHT = 60`, `DUMMY_VISUAL_SCALE = 1.5`; applied in `mission.gd`, `mp_mission.gd`, `arena.gd`, `arena_fx.gd`; hitboxes and body sizes are unchanged.
- Props redrawn larger in `mission_world.gd`, `mp_world.gd`, `arena_world.gd` (tents, watch post at x 1560, banners, gate, torches, signpost, crates, campfire, pines, palisade, pillars, balustrades, pedestals, dummies).
- `shared/data/encounters.json` gains a `terrain` block for `m1_forest_road_slice`: solids `trail_log_a` (kind log, 816–852, top 292), `trail_barricade_b` (kind barricade, 884–916, top 294), `terrace_mid` (kind terrace, 1118–1176, top 244); platforms `trail_deck` (940–1030, y 284), `terrace_plank` (1124–1170, y 208), `watch_deck` (1396–1490, y 284); stairs `terrace_stairs_left` (1062,320 → 1118,244) and `terrace_stairs_right` (1176,244 → 1232,320). `client/data/` is synced; `server/src/data/loader.ts` validates the block.
- `client/src/combat/terrain.gd` and `server/src/sim/terrain.ts` (new, identical rules): `STEP_UP = 16`, `STEP_DOWN = 14`; `surfaces_at`, `walk_floor`, `floor_below`, `land_floor`, `ramp_land`, `drop_floor`, `block_x`. `apply_movement` / `applyMovement` handle blocking, one-way platforms, the crouch + jump drop-through (`drop_ignore_y`), stair ramps and landing on a ramp when an airborne hero sweeps low over the stairs. `move_actor_x` / `moveActorX` (AI) and `clamp_to_bounds` use the same terrain.
- Crouch input in multiplayer: `InputV2.crouch?: boolean` (optional, default false), `RoomManager.handleInput` → `MissionSim` (movement axis zeroed while crouching); `net.gd` sends `"crouch"`; `mp_mission.gd` loads the terrain from `res://data/encounters.json` and predicts with the same rules (`local_ground_y`, `local_drop_ignore_y`, `ramp_land`, `block_x`).
- Drawing: `client/src/mission/terrain_view.gd` (new) draws solids by `kind` (wood log with cut ends, joined-plank barricade, stepped stone stairs, stone terrace), plank decks with posts, diagonal braces and hanging torches; called from `mission_world._draw` and `mp_world`.
- Fixes found by a 30/60 Hz trajectory simulation: an airborne hero sweeping low over the staircase's low end landed on the ground inside the stairs and got blocked by the terrace wall (`ramp_land` / `rampLand` added); a hero jumping onto the barricade's corner could fall inside the solid (solid blocking is now leading-edge and box aware: `old_x < x0` / `old_x > x1` only while airborne, grounded bodies block at the face).

**Checks (final code, 15:25 UTC)** — [log](evidence/phase-6-tests.txt): `npm run validate:data` OK; `npm test` 56/56 (new `tests/terrain.test.mjs` 8 tests incl. MissionSim walk/crouch/jump; `tests/protocol-v2.test.mjs` extended with crouch cases); `npm run test:stress` 2/2; `tools/test_terrain.gd` 94/94 (new); `tools/test_combat.gd` 885; `tools/test_phase3.gd` 1082; `tools/test_phase4.gd` 833; `tools/verify_input_map.gd` OK (11 actions, 22 events); `tools/test_mp_client.gd` 30/30 against a local server; Web export re-exported and the server restarted on port 3000.

**Browser (solo mission, final build, software-rendered cloud browser):** small hero against the larger tents, DREADMAW signpost, banners, dummies, campfire and pines; the fallen log stops the hero and `Space` clears it onto the barricade, then the ground; the hero walks up the left stairs, across the terrace and down the right stairs; crouch + `Space` on the solid stair ramp makes a normal jump in place. Screenshots: `phase-6-scale-solo.png`, `phase-6-log-blocks.png`, `phase-6-jump-log-and-barricade.png`, `phase-6-stairs-terrace.png`, `phase-6-terrace-and-right-stairs.png`, `phase-6-crouch-jump-solid.png`.

**Not observed in the browser on the final build:** jumping up onto a one-way deck from below and the `S` + `Space` drop-through to the floor below. The preview browser ran the game far slower than real time (about 12×), so timed key sequences for the deck and plank were unreliable; these behaviours are covered by the headless tests in both engines and by the multiplayer prediction checks. A fresh online browser session with the new terrain was not repeated either (the 30 real-client headless checks ran against the final server).

## 15. Addendum (2026-12-21) — Ability on R with Aim Cursor, Block, Stamina and Dash

A follow-up request (after Phase 5) moved the ability to `R` with an aiming cursor and left-click casting, made right mouse a Block for all heroes, added a per-hero stamina bar, and added a Shift dash. Animations for block and dash are deliberately left for the next task. No protocol version change; version label stays `0.6.0` / "PHASE 5 PROTOTYPE".

**Changes**

- Data: `shared/data/heroes.json` `stats.maxStamina` (archer 100, templar 140, berserker 115, healer 90, mage 80); `shared/data/balance.json` `rules` adds `staminaRegenPerSecond 20`, `staminaRegenDelaySeconds 0.6`, `blockStaminaPerSecond 15`, `blockMinStamina 10`, `blockDamageReduction 0.7`, `dashStaminaCost 20`, `dashDistance 110`, `dashDurationSeconds 0.14`, `dashCooldownSeconds 0.5`. `server/src/data/schemas.ts` and `loader.ts` validate them; `client/data/` is synced.
- Combat core, mirrored in `client/src/combat/combat_rules.gd`, `combat_stats.gd`, `combatant.gd`, `combat_engine.gd` and `server/src/sim/combat.ts`: stamina pool with delay + regen; `set_block` / `setBlock(hero, held)` starts a held `block` ability (`blocksAttack`, `blocksJump`, `damageReduction`, `staminaPerSecond`; existing status modifiers give 70% damage reduction, root the hero and reject casts with reason `blocking`; stamina 0 ends it with reason `stamina`); `try_dash` / `tryDash(hero, aim)` spends 20 stamina, moves at `dashDistance / dashDurationSeconds` toward the horizontal sign of the cursor for exactly 110 px (step clamped to the remaining dash time, timer counts down inside movement), 0.5 s cooldown, cancelled by freeze/stun/down/death; dash moves before steering/jump/gravity and respects terrain `block_x` / `walk_floor`.
- Input map: `use_ability` is `R` / pad Y; new actions `block` (right mouse button / pad LT axis, held) and `dash` (`Shift` / pad B). Updated `client/project.godot`, `client/src/autoload/settings.gd` (plus migration: a saved mouse binding for Ability resets to `R`, duplicate bindings reset), `tools/apply_input_map.gd`, `tools/verify_input_map.gd` (13 actions, 26 events).
- Solo (`client/src/arena/arena.gd`, `client/src/mission/mission.gd`, `arena_hero.gd`, `arena_fx.gd`, `arena_hud.gd`): `R` arms/disarms `ability_armed` (refused with a toast on cooldown, mana, casting, blocking, frozen, stunned, downed); while armed the cursor is the ability cursor (double ring) and the ability range / AOE circle / ally picker preview is drawn, left click casts the ability and disarms, primary attack hold is ignored; right mouse holds `control_block(held)`; `Shift` calls `control_dash()`. HUD status panel gains a stamina bar (panel 50 -> 60 px, buff panel moved to y 70), the armed ability slot is highlighted, the top line shows `ABILITY AIMING` and the hint row names `R`, `RMB`, `SHIFT` from Settings. Placeholder visuals: guard arc while blocking, dash trail behind the hero.
- Multiplayer: protocol v2 `InputV2` adds optional `block?: boolean` and `dash?: boolean`; `SnapshotPlayer` adds `stamina`, `maxStamina`, `blocking`, `dashing`; `RoomManager` passes both to `MissionSim.queueInput`; `MissionSim.applyPlayerInput` calls `setBlock` before movement, `tryDash` after movement, clears block/dash while downed, releases the block while reviving, and picks `block`/`dash` anim names. `net.gd` sends `block`/`dash` (`set_local_input(..., block_held)` plus `press_dash()`), `mp_mission.gd` arms the local ability on `R` and casts it with left click, sends held block, predicts the dash locally, and draws the stamina bar, block/armed state, an armed overlay (range ring, AOE circle or nearest-ally picker, ability cursor) and updated hints.

**Checks** — [log](evidence/phase-6-actions-tests.txt): `npm run validate:data` OK; `npm test` 63/63 (new `tests/stamina.test.mjs`, 7 tests); `npm run test:stress` 2/2; `tools/test_combat.gd` 885; `tools/test_phase3.gd` 1082; `tools/test_phase4.gd` 833; `tools/test_terrain.gd` 94; new `tools/test_actions.gd` 75; `tools/verify_input_map.gd` OK (13 actions, 26 events); `tools/test_mp_client.gd` 30/30 against a local server; Web export re-exported and the port 3000 server restarted.

**Browser (solo mission, archer, final export):** `R` armed the ability without casting (HUD `ABILITY AIMING`, gold slot, Volley range ellipse, AOE circle and ability cursor — `phase-6-ability-armed.png`); left click cast Volley (cooldown, mana, dummy damage); holding right click blocked (stamina 100 -> 69.5 in about 2 s, `BLOCKING` state, guard arc — `phase-6-block-guard.png`) and the block ended at 0 stamina; `Shift` with the cursor to the right moved the hero from x 96 to x 206 (110 px) for 20 stamina. No script errors in the console.

**Not observed in the browser on the final build:** multiplayer block/dash (covered by the headless server and 30/30 real-client checks); ability arming for the other four heroes (covered by `tools/test_phase3.gd`); block and dash animations (next task).

## 16. Addendum (2026-12-21) — Unique Block and Dash Animations for All Five Heroes

A follow-up request asked for a block animation and a dash animation for each hero, with new sprite frames and unique dash animations. No gameplay, data or protocol change; version label stays `0.6.0` / "PHASE 5 PROTOTYPE".

**Changes**

- Art sources: `art_src/<hero>/<hero>_anims.py` adds `block_poses()` (2 frames, 4 fps, loop) and `dash_poses()` (4 frames, 20 fps, one-shot); `<hero>/export.py` adds `block` and `dash` to `TRES_NAMES`. Every hero's exporter now reports "17 x2 directions = 34 SpriteFrames animations".
  - Archer: block braces low with the bow held upright in front of the chest; dash is a low leaping lunge with the cloak streaming back.
  - Templar: block raises the kite shield high in front with the sword low at the back; dash is a shield-first charge with the sword trailing.
  - Berserker: block is a low crouch with both axes raised and crossed in front of the chest; dash is a bull-rush lunge with both axes swept back.
  - Healer: block raises the staff high with a bright orb halo and lifted flask hand; dash is a floating glide-step with mantle and robes streaming.
  - Mage: block raises the staff overhead with a large flame and open tome; dash is an arcane blink-step with the robe streaming.
- New pose layers: `draw_ward()` and `draw_trail()` in `art_src/mage/mage_draw.py` and `art_src/healer/healer_draw.py`, drawn after the outline through optional pose keys `ward` and `trail` in `build_upright()`. Healer ward uses the `R_ORB` teal ramp, Mage ward uses `R_ICE` (icy blue); both are dithered so the body shows through, with bright rims, tip sparkles and a rune glint that slides between the two loop frames. Healer dash trail uses `R_ORB`, Mage dash trail uses `R_ARCANE`.
- Exported runtime files for all five heroes (`client/assets/sprites/heroes/<hero>/`): `<hero>_block_{right,left}.png` (2 frames, 96 px cells), `<hero>_dash_{right,left}.png` (4 frames), updated `<hero>_frames.tres` (34 animations), `<hero>_meta.json`, master frames in `art_src/<hero>/frames/`, preview pages (also copied to `client/build/web/preview/<hero>/`) and Godot `.png.import` files. The per-hero review sheets `docs/art/<hero>_sprite_sheet.png` were rebuilt with 17 rows; a new combined review sheet is `docs/art/block_dash_sheet.png`.
- Client wiring: `client/src/core/hero_anim_driver.gd` plays `dash` once when `hero.dash_time_left > 0` (and holds its tail for the animation length), and holds the `block` loop while `hero.is_blocking()`; both run after the frozen check, dash before active one-shots and block after them. `client/src/mission/mp_mission.gd` `_apply_hero_visual()` maps snapshot anims `block` and `dash` to the new animations for multiplayer heroes.
- Tests: `tools/test_phase3.gd` `SPRITE_ANIMS` adds `block` and `dash` (all five heroes, both directions); `tools/test_actions.gd` `solo_mission_controls` adds three checks: holding block plays `block`, releasing returns to `idle`, and Shift dash plays `dash`.
- Docs: `docs/ART_DIRECTION.md` §9.2.1–9.2.5 animation tables add `block` and `dash` rows and update the counts to 17 animations / 34 SpriteFrames animations.

**Checks** — [log](evidence/phase-7-anim-tests.txt): `art_src/<hero>/verify_tres.gd` RESULT: OK for all five heroes; `npm run validate:data` OK; `npm test` 63/63; `npm run test:stress` 2/2; `tools/test_combat.gd` 885; `tools/test_phase3.gd` 1102 (+20); `tools/test_phase4.gd` 833; `tools/test_terrain.gd` 94; `tools/test_actions.gd` 78 (+3); `tools/verify_input_map.gd` OK (13 actions, 26 events); `tools/test_mp_client.gd` 30/30 against a local server; Web export re-exported and the port 3000 server restarted.

**Browser (solo mission, archer, final export):** holding right click switched the hero sprite to `block` (frame 1, stamina draining, guard arc — [block](evidence/phase-7-block-anim.png)); releasing returned the sprite to `idle`. `Shift` played `dash` for about 0.1 s while the hero moved x 96 -> 206 for 20 stamina ([dash](evidence/phase-7-dash-anim.png)). No script errors in the console (one 404 resource and WebGL screenshot warnings only).

**Not observed in the browser on the final build:** block and dash animations for Templar, Berserker, Healer and Mage (verified in the exported strips and contact sheets `docs/art/block_dash_sheet.png`, in `verify_tres.gd`, and by `tools/test_phase3.gd`); multiplayer block/dash animations (snapshot mapping added, covered by the 30/30 real-client checks for the earlier state fields but not viewed visually in a second browser).

## 17. Addendum (2026-12-21) — Archer 360° Cursor Aim Frames

The Archer now always aims his bow at the cursor. New sprite frames cover all 360 degrees, and the bow arm, draw arm and bow follow the cursor direction in every aim-capable state.

- Art: `art_src/archer/archer_anims.py` adds `aimed_pose()` (re-aims a pose along an angle: near arm reaches the grip along the aim line, far arm holds the string / releases / rests, head tilt and a small lean follow the angle), `aim_poses()` and `aim_table()`. Nine `aim_<base>` strips were generated for `idle`, `run`, `jump`, `fall`, `land`, `block`, `dash`, `attack_primary` and `ability_volley`. Each loop frame has 13 right-facing aim frames from -90° (straight down) to +90° (straight up) in 15° steps (`AIM_ANGLES`), ordered `frame = loop_frame * 13 + dir`; the mirrored left strip covers 90°..270°, so the two strips cover all 360° in 24 world directions. Reaction poses (`hurt`, `knockdown`, `downed`, `revive`, `heal`, `victory`) and the legacy `aim_up` / `attack_primary_up` strips keep their own frames.
- Export: `art_src/archer/export.py` adds the nine aim animations to `TRES_NAMES`; `build_tres()` can now reference several chunk textures for one animation (`MAX_CHUNK_FRAMES = 52`, at most 4992 px per strip: `_2` chunk for `aim_run`, `aim_attack_primary`, `aim_ability_volley`). Exported 596 right-facing frames (+596 mirrored left), 52 SpriteFrames animations, `archer_meta.json` (aim entries carry `dirs`, `angles`, `frameOrder`), master frames under `art_src/archer/frames/`, preview page copy and Godot `.import` files. `docs/art/archer_sprite_sheet.png` rebuilt; new review sheet `docs/art/archer_aim_sheet.png` (13 angles × 13 pose rows, rebuild with `python art_src/archer/make_aim_sheet.py`).
- Client: `client/src/core/hero_sprite.gd` adds aim mode (`set_aim(offset, active)`, `has_aim_anim()`, `has_any_aim()`, `_apply_aim_animation()`, `_advance_aim()`). It derives the facing from the cursor side (hysteresis within 1 px of straight up/down), rounds the local angle to the nearest of 13 direction frames, pauses the automated animation and steps the loop frame itself (one-shot aim strips hold the last loop frame). `anim_length()` counts one direction's frames only, so attack/ability timing stays the same. The logical `anim` stays the base name; `get_state()` adds `aimActive`, `aimed`, `aimFacing`, `aimDir`, `aimAngle`, `aimLoop`, `aimAnim`, `aimWorldDirs`. `client/src/core/hero_anim_driver.gd` calls `_update_aim()` every step and aims at the stage's `aim_world_point()`; `arena.gd`, `mission.gd` and `mp_mission.gd` expose it (mouse cursor or scripted test point; the multiplayer local hero uses its local aim point, remote heroes keep their normal frames). Other heroes have no aim strips, so their playback is unchanged.
- Tests: `tools/test_actions.gd` adds the `archer_aim_360` section (32 checks: aim strips exist for the nine bases and only for the Archer, one-direction `anim_length`, 24 cursor directions (15° steps) pick 24 distinct frames, compass checks, loop/one-shot stepping, non-aim fallback for `hurt`) and 15 checks in `solo_mission_controls` (mission cursor switches `aim_idle_*` frames, logical `anim` stays `idle`, aimed primary uses `aim_attack_primary_right` with the 45° frame).

**Checks** — [log](evidence/phase-8-aim-tests.txt): `art_src/archer/verify_tres.gd` RESULT: OK (52 animations); `tools/test_actions.gd` 125 passed, 0 failed (+47); `tools/test_phase3.gd` 1102 passed, 0 failed; `tools/test_combat.gd` 885 passed, 0 failed; `tools/test_phase4.gd` 833 passed, 0 failed; Web export re-exported and the port 3000 server restarted.

**Browser (solo mission, Archer, final export):** moving the cursor around the hero switched the displayed sprite between `aim_idle_right` and `aim_idle_left` frames; measured cursor angles 0.5°, 46.0°, 90.8°, 135.3°, 179.5°, -135.9°, -90.9° and -45.3° selected the matching aim frames (aimDir 6, 9, 12, 9, 6, 3, 0, 3) with logical `anim` still `idle` ([capture](evidence/phase-8-aim-browser.png)). The capture shows the bow and both arms pointing at the cursor in 8 directions (right, up-right, up, up-left, left, down-left, down, down-right). One resource 404 (favicon) and WebGL ReadPixels warnings only; no script errors.

**Not observed in the browser on the final build:** aim frames during run, block, dash, primary attack and Volley in motion (checked by `tools/test_actions.gd` and the review sheet `docs/art/archer_aim_sheet.png`); the combat arena on this export (jump aim was seen in the Combat Arena on the previous export, before the neutral jump/fall frames changed; the same `HeroSprite` aim mode and `aim_world_point()` are wired there); multiplayer missions.

### 17.1 Air aim update (follow-up, 2026-12-21)

Follow-up request: the bow must also aim at the cursor when the Archer jumps and is in the air, and the jump/air frames must show it.

- Runtime: no code change was needed. The mission and arena already show `aim_jump_*` while rising and `aim_fall_*` while falling (`hero_anim_driver.gd` + `HeroSprite.set_aim`).
- Base frames: `anim_table()` in `art_src/archer/archer_anims.py` now builds the neutral `jump` and `fall` strips from `aim_poses('jump', 0.0)` / `aim_poses('fall', 0.0)`, so every jump and air frame holds and aims the bow forward (the same frames as `aim_jump` / `aim_fall` dir 6). The 17-animation sheet, the preview page and remote players now show the aimed bow in the air.
- Review sheet: `docs/art/archer_aim_sheet.png` has 17 pose rows: JUMP CROUCH, JUMP LAUNCH - AIR, JUMP APEX TUCK - AIR and FALL FRAMES 1-3 - AIR replace the old single ground-crouch jump row and single fall row. `docs/art/archer_sprite_sheet.png` rebuilt.
- Preview page (`art_src/archer/preview_template.html`): aim animations list `N×13 dirs` and show 13 direction buttons (-90° DOWN .. +90° UP) that pick the cursor angle; the player loops only that direction.
- Tests: `tools/test_actions.gd` adds 26 checks in `solo_mission_controls` (one jump on each side: standing `aim_idle_*`, rising `aim_jump_*` with the bow on the cursor, fall `aim_fall_*` with the bow on the cursor from the airborne height, landing `aim_land_*`, back to `aim_idle_*`). `tools/test_actions.gd` 151 passed, 0 failed; `art_src/archer/verify_tres.gd` RESULT: OK (52 animations). Web export and the static site re-deployed: `/index.pck` (3,172,612 B) and `/index.wasm` (32,012,415 B) are served identical to the local export.

**Browser (live site, solo mission, Archer, final export):** standing with the cursor up-left showed `aim_idle_left` (dir 10, 120°); after Space the airborne hero showed `aim_jump_left` (dir 8, 150°) and `aim_fall_left` (aimed, dir 8, 150°) with the bow and both arms on the cursor reticle ([air capture](evidence/phase-8-aim-air-live.png)); on landing the sprite returned to `aim_idle_left`. The preview page at `/preview/archer/` showed the 13 direction buttons for `aim_jump`: `+45°` picked frame 10/39 (`3×13 dirs`); `jump` / `fall` in the gallery show the forward-aimed bow.

## 18. Addendum (2026-12-22) — Rename to "Yes, Your Grace!" and Animated Main Menu

Follow-up request: rename the game to "Yes, Your Grace!" and rebuild the main menu with more game-accurate graphics and the five real heroes. The attached "Yes, Your Grace" main menu is inspiration only (not literal): storm sky, red-brick castle on a hill, snowy mountains, a small village, a lake with reeds, rain, a large serif white title and a plain left text menu. The menu must be animated, not static.

- Rename (visible names only): `client/project.godot` `config/name` is "Yes, Your Grace!"; the loading screen, credits screen, main menu debug title, Web page `<title>`, `site/worker.mjs` comment and `README.md` heading use the new name. Internal identifiers stay: multiplayer protocol `realmbreakers.v2`, `window.__realmbreakers`, site id and `app.gd` "app":"realmbreakers".
- Art (`art_src/ui/menu_scene.py`, run with the Pillow/numpy environment, about 0.5 s; output in `client/assets/sprites/ui/`): `menu_sky.png` (640×360 storm sky with layered clouds), `menu_backdrop.png` (640×360 RGBA, transparent sky: snowy mountains, village cottages, pines, red-brick castle with five towers, gatehouse, portcullis, banners, raised by 22 px, grass hill, lake, foreground bank, reeds), `menu_clouds.png` (960×236 tileable cloud layer), `menu_logo.png` (252×114, drop-cap "Yes, / Your Grace!" from the OFL font Alice, 1-bit, navy outline and shadow) and `menu_scene.json` (4 flags, 25 windows with lit flags, 5 hero anchors on the bank, logo rect, water line, cloud speeds). The Alice Regular OTF and `OFL.txt` stay in `art_src/ui/fonts/` and are not packed. Review sheet: `docs/art/menu_scene_review.png` (1280×720, 2× like the game).
- Animated backdrop: `client/src/ui/menu_castle_backdrop.gd` draws sky → two cloud layers → scene → flickering lit windows (12 of 25 lit) → waving flags → water ripples, glints and rain splashes → two rain layers → lightning (double flash at the start of each 6.4 s cycle) → left and bottom shade and vignette. `client/export_presets.cfg` packs `assets/sprites/ui/*.json`.
- Main menu: `client/src/ui/main_menu.gd` shows the logo at (20,16), the tagline "A CO-OP RUN-AND-GUN", and five left-aligned plain text buttons (PLAY SOLO, COMBAT ARENA, MULTIPLAYER, SETTINGS, CREDITS) at x=36, y=152+27·i in the new "menu" variant of `UiKit.style_button` (cream text, gold on hover/focus; gold diamond and underline on the focused item). Five real `HeroSprite` nodes (Archer, Templar, Berserker, Healer, Mage) load at 2×, face left, loop `idle`, and run staggered showcase steps (attack, ability, idle) starting at 2.4 s + 1.8 s per hero. `get_debug_state()` adds title, buttons, backdrop and hero fields.
- Tests: new `tools/test_menu.gd` (headless SceneTree): 40 checks — title, five buttons in the left column, backdrop textures, flags and windows, clock/frame/cloud drift, lightning timeline, five heroes loaded, facing left, idle and on the bank, staggered showcase, focus move, five navigation signals.

**Checks** — [log](evidence/phase-9-menu-tests.txt): `tools/test_menu.gd` 40 passed, 0 failed; `tools/test_phase3.gd` 1102 passed, 0 failed. Web export re-exported (`index.pck` 3,222,192 B, title "Yes, Your Grace!") and the preview site re-deployed.

**Browser (live preview site, final export, 1200×640):** the page title is "Yes, Your Grace!"; after Enter the menu shows "YES, YOUR GRACE!" with the five buttons at (36,152,220,31), (36,179), (36,206), (36,233), (36,260), focus on PLAY SOLO ([before](evidence/phase-9-menu-before.png), [after](evidence/phase-9-menu-main.png)). Backdrop state advanced from time 2.13 s, frame 63, cloudOffset 19.13 to 6.01 s, frame 180, cloudOffset 54.06 and to 70.7 s, frame 2121, cloudOffset 636.33; two frame captures differ in 138,506 of 768,000 pixels (rain, clouds, water). All five heroes report loaded, facing -1, and `showcase=true` with `attack_primary` / `ability_*` / `idle` frames cycling (e.g. Archer `ability_volley`, Templar `attack_primary`, Berserker `ability_enrage`, Healer `ability_heal`, Mage `ability_ice_blast`) at (348,348), (409,335), (470,331), (531,329), (592,328) ([close-up](evidence/phase-9-menu-heroes-live.png)). Click at (146,248) opened Settings and Esc returned to the menu; click at (146,275) opened Credits, which shows "YES, YOUR GRACE!" and the Alice font credit; click at (146,167) on PLAY SOLO opened character select.

**Not observed in the browser on this export:** the lightning flash on screen (the `lightning` flag turned true, but a browser screenshot took about 0.8 s of game time, longer than the 0.2 s flash; the flash timeline is checked by `tools/test_menu.gd`); flags and window flicker in motion (drawn by the backdrop shader code; static windows and flags are visible in the captures).
