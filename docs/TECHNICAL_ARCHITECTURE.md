# Realmbreakers — Technical Architecture

| Field | Value |
| --- | --- |
| Document version | 0.4 (Phase 2 completion notes) |
| Date | 2026-12-21 |
| Status | Architecture baseline. Phase 0 proof, Phase 1 shell/test level and Phase 2 combat core + combat arena are implemented. |
| Related documents | [Narrative Bible](NARRATIVE_BIBLE.md), [Game Design](GAME_DESIGN.md), [Network Protocol](NETWORK_PROTOCOL.md), [Art Direction](ART_DIRECTION.md), [Project Structure](PROJECT_STRUCTURE.md), [Phase 0 Report](PHASE_0_REPORT.md), [Phase 1 Report](PHASE_1_REPORT.md), [Phase 2 Report](PHASE_2_REPORT.md) |

---

## 1. Architecture Decisions at a Glance

| Area | Decision |
| --- | --- |
| Engine | Godot **4.8 stable**, GDScript only. No C#. |
| Renderer | Compatibility (WebGL 2.0) for the browser build. |
| Web export | HTML5/WebAssembly, **single-threaded** (`variant/thread_support=false`, default and chosen). No SharedArrayBuffer or cross-origin isolation requirement. |
| Logical game resolution | 640 × 360, 16:9, pixel-perfect scaling. |
| Client networking | `WebSocketPeer` over **WSS**, same origin `/ws`, required subprotocol `realmbreakers.v1`, JSON text frames for protocol version 1. |
| Backend | Node.js 24 (LTS), TypeScript 5.9, `ws`, `zod`. |
| Multiplayer model | Authoritative dedicated server. Clients send inputs only. Server owns rooms, simulation, combat, AI, loot, revives, progression and results. |
| Simulation network rates | 30 Hz server simulation, 30 Hz input send, 20 Hz snapshots, 100 ms interpolation delay. |
| Solo model | Local simulation in Godot with browser persistence (IndexedDB via `user://`). No server connection needed. |
| Multiplayer model | All multiplayer parties (1–4 players) run on the Node server. No peer-to-peer authority. |
| Database | PostgreSQL (16 or newer) for multiplayer accounts, inventory, unlocks and mission completion. |
| Authentication | Guest account with a secure, HTTP-only, same-site session cookie; optional account linking later. |
| Production hosting | Static web build + Node server + WebSocket behind one HTTPS/WSS reverse proxy (for example Caddy), PostgreSQL managed separately. |
| Canonical game data | JSON in [`shared/data/`](../shared/data), validated at startup and in CI with Zod schemas. |

### Two simulation paths, one rule set

The roadmap requires both a browser-save Solo mode (Phases 1–3, 7) and a fully authoritative multiplayer server (Phase 5). The architecture therefore has two runtime paths:

1. **Solo path:** `LocalSession` in GDScript runs the game locally using the shared JSON data and the rule specification in the GDD. It saves to browser storage. It needs no network.
2. **Multiplayer path:** `RemoteSession` in GDScript sends inputs to the Node server. The server runs the TypeScript simulation and returns snapshots and events. Clients predict only their own movement and render everything else from server state.

Both paths must produce the same results for the same inputs. To limit drift:

- Both read the same versioned JSON data. No hero or enemy number is hardcoded in gameplay code.
- A shared conformance suite of rule vectors (damage, crit, defence, buff stacking, freeze immunity, potion caps, revive percentages, party scaling) is run against both implementations in CI once the server simulation exists in Phase 5.
- Any rule change updates the data, the GDD, and both runtimes in the same change.

This keeps Play Solo available even when the multiplayer service is unreachable, and it keeps multiplayer fully server-authoritative. The trade-off is deliberate duplication of simulation code; see Risks in the [Phase 0 Report](PHASE_0_REPORT.md).

---

## 2. Version Baseline and Browser Limits (Godot 4.8)

The version was selected after reviewing the official Godot 4.8 documentation and release information on 2026-12-20:

- Godot **4.8 stable** was released on 2026-12-10.
- Node.js **24.22.1** is the current Node 24 LTS runtime in the development environment.
- Installed and verified locally for Phase 0: Godot 4.8 stable (`4.8.stable.official.6b1d9928d`), Web export templates `4.8.stable`, npm packages `ws 8.23.4`, `zod 4.6.7`, TypeScript `5.9.3`.

### 2.1 Limits that shape the architecture

| Browser / Godot 4.8 limit | Consequence for Realmbreakers |
| --- | --- |
| Web exports support only HTTP client, HTTP requests, WebSocket client and WebRTC. Raw TCP, UDP and ENet are not available. | Multiplayer uses WSS to a Node server. ENet and Godot high-level RPC over ENet are not used. |
| WSS requires TLS. Browsers block `ws://` from an HTTPS page (mixed content). | Production serves the game over HTTPS and connects to `wss://<public-host>/ws`. No insecure fallback. |
| The browser verifies the WSS certificate. Custom TLS trust and `TLSOptions` overrides are not a browser feature. | Use a publicly trusted certificate for a real domain name. Self-signed certificates are for local Node tests only. |
| `WebSocketPeer.handshake_headers` is not supported in Web exports. Browsers do not let scripts set arbitrary WebSocket headers. | Do not send auth or version headers from Godot. Use a browser cookie (sent automatically on upgrade), a required WebSocket subprotocol, and a first application message. |
| `WebSocketPeer.heartbeat_interval` has no effect in Web exports. `get_connected_host`, `set_no_delay` and `accept_stream` are unavailable. | The server sends WebSocket protocol ping frames and runs its own liveness timer. Clients send application-level ping messages and use `poll()` every frame. |
| `permessage-deflate` is not supported by Godot's WebSocket implementation. | The server disables WebSocket compression (`perMessageDeflate: false`). HTTP compression is handled by the reverse proxy for static files. |
| WebSocket runs over TCP: delivery is reliable and ordered, with head-of-line blocking during packet loss. | Inputs are tiny. Snapshots are rate-limited at 20 Hz. Local movement is predicted, remote entities are interpolated, and input rate is capped. For 1–4 player PvE this is acceptable. WebRTC data channels are a later option only if measurements require them. |
| Browsers pause `_process` and `_physics_process` when the tab is hidden. | Keep-tab-visible warnings, server liveness checks and a 45 s reconnect grace in missions. A paused tab must never leave a room in an invalid state. |
| Only WebGL 2.0 with the Compatibility renderer is supported. Forward+/Mobile and C# Web export are not available. | Use Compatibility, pixel-art 2D, no C#. Safari WebGL 2.0 must be tested explicitly in Phase 10. |
| Single-threaded exports cannot use threads. Multi-threaded exports need `SharedArrayBuffer`, HTTPS and COOP/COEP cross-origin isolation. | Use the single-threaded export. Do not require COOP/COEP. This keeps embeds and third-party hosting simple. |
| Default Web audio playback is Sample mode. AudioEffects, reverb, doppler and procedural audio are not supported in that mode. | Author audio to work without bus effects, or deliberately switch to Stream mode and accept higher latency. Audio starts after a player gesture. |
| Fullscreen and pointer capture require a real input event. | Fullscreen is triggered from a button/key handler in `_input` or `_unhandled_input`. |
| Gamepads are only detected after a button press, and browser mappings vary. | Show a "press a button on your controller" hint. Allow remapping. Test on Chrome, Firefox, Edge and Safari in Phase 10. |
| `user://` persistence uses IndexedDB. Private browsing, blocked cookies or browser eviction can remove it. | Solo saves are explicitly best-effort local browser storage. Multiplayer progression lives in PostgreSQL. Show a warning when persistence is unavailable. |
| Custom HTML shell is needed for a non-default loading page and fullscreen boot behavior. | Phase 1 adds a custom shell for the loading screen; do not hand-edit generated `index.html` because exports overwrite it. |

Official sources are listed in Section 14.

### 2.2 Why WebSocket rather than WebRTC for v1

WebRTC data channels can provide unreliable/unreliable-ordered transport, but they require signaling, ICE/STUN/TURN infrastructure and more complex connection recovery. Realmbreakers is cooperative PvE with small inputs and at most four players. A single server-side authoritative simulation over WSS is simpler to secure, test and operate. The design keeps transport behind `NetworkClient` so a future WebRTC transport does not change game rules. It is not part of Phase 5 unless profiling proves WSS insufficient.

---

## 3. System Overview

```text
┌──────────────────────────────── Browser (HTTPS) ────────────────────────────────┐
│  Godot 4.8 Web export (WASM + WebGL 2.0, single-threaded)                       │
│                                                                                 │
│  Input Router ──► Session facade ──► LocalSession (Solo) ──► IndexedDB save     │
│                          │                                                      │
│                          └─────────► RemoteSession (Multiplayer)                │
│                                          │  inputs            ▲ snapshots/events │
│  Renderer / HUD / Audio ◄── world state ─┘                    │                 │
└──────────────────────────────────────────┼────────────────────┼─────────────────┘
                                           │ WSS /ws            │
                                  HTTPS + WSS reverse proxy (TLS termination)
                                           │
┌──────────────────────────────────────────▼──────────────────────────────────────┐
│  Node.js 24 + TypeScript authoritative server                                   │
│  HTTP: static build, /healthz, /api/session, upgrade handling                   │
│  WebSocket gateway: origin check, subprotocol, rate limit, session              │
│  Room manager → Lobby → Simulation (30 Hz) → Snapshots (20 Hz) → Results        │
│  Data loader (Zod) · Persistence service · Structured logs                     │
└──────────────────────────────────────────┬──────────────────────────────────────┘
                                           │ SQL (pooled)
                                  PostgreSQL: accounts, sessions, inventory,
                                  heroes, mission completions, unlocks
```

### 3.1 Security boundaries

- The browser is untrusted. Every message is validated for schema, range, rate and game-state legality.
- The server never accepts client-sent HP, mana, position as truth, cooldown, damage, loot choice, civilian claim, revive completion or mission result. Clients send *intentions* (input) and read *results* (state snapshots and events).
- The database is reachable only by the server. Credentials and session tokens never appear in the game client logs.
- Static game data is public. Secret keys and database credentials are environment variables on the server only.

---

## 4. Client Architecture (Godot 4.8)

The main Godot project is [`client/`](../client). Since Phase 1 it contains the real game shell (main scene `res://scenes/app.tscn`); the Phase 0 connection proof scene (`scenes/proof/connection_proof.tscn`) is kept unchanged.

### 4.1 Modules (Phase 5 state)

| Area | Path under `client/` | Responsibility | State after Phase 2 |
| --- | --- | --- | --- |
| Autoloads | `src/autoload/settings.gd` | Settings, bindings, runtime InputMap, audio buses, web/desktop persistence | Implemented (`Settings` autoload) |
| App shell | `src/app.gd`, `scenes/app.tscn` | Screen routing, screen payloads, debug state publish, test input queue drain | Implemented |
| Core | `src/core/` | Pixel UI kit (`ui_kit.gd`), hero puppets (`hero_puppet.gd`), browser bridge (`web_bridge.gd`) | Implemented (placeholder art and UI kit) |
| Data | `src/data/hero_data.gd` | Read-only loader for the generated `res://data/heroes.json`, `balance.json`, `buffs.json`, `training.json` | Implemented |
| Combat core | `src/combat/` | Pure-logic combat: `combat_rules.gd`, `combat_stats.gd`, `combat_resolver.gd`, `status_set.gd`, `combat_projectile.gd`, `combatant.gd`, `combat_engine.gd` | Implemented in Phase 2 (no scene nodes, no hero/enemy values inside) |
| Arena | `src/arena/`, `scenes/mission/combat_arena.tscn` | Combat testing arena: orchestrator (`arena.gd`), input (`arena_hero.gd`), world, effects and HUD drawing (`arena_world.gd`, `arena_fx.gd`, `arena_hud.gd`) | Implemented in Phase 2 (client-side test harness over the combat core) |
| UI | `src/ui/` | Loading, main menu, character select, party menu (`multiplayer_menu.gd`), lobby (`lobby_screen.gd`), settings, credits, shared screen base | Implemented; the loading screen also resumes a saved session and handles `?room=CODE` invites |
| Gameplay | `src/gameplay/` | Placeholder hero, camera rig, test level, test backdrop, test HUD and pause overlay | Preserved from Phase 1 (legacy test level; the arena reuses the camera rig and backdrop) |
| Scenes | `scenes/` | `app.tscn`, `mission/test_level.tscn`, `mission/combat_arena.tscn`, proof scene | Implemented |
| Assets | `assets/fonts/` | Silkscreen font files | Implemented; sprites, audio and themes are reserved |
| Networking | `src/net/net.gd` (`Net` autoload) | WebSocket v2 client: handshake, hello/ping, room and mission state, snapshot buffer, event dedup, 30 Hz input stream, session resume, reconnect, debug state | Implemented in Phase 5; Phase 0 proof code stays in `src/proof/` |
| Multiplayer mission | `src/mission/mp_mission.gd`, `mp_world.gd`, `mp_fx.gd` | Prediction and reconciliation, interpolation, HUD, input mapping, revive and potion-revive UI, results overlay, leave-confirm dialog | Implemented in Phase 5; the solo mission (`mission.gd`, `mission_world.gd`) is unchanged |
| Audio | `src/audio/` | Music state machine, SFX pools, browser-unlock handling, loop points | Later phase (Phase 9); Music/SFX buses exist now |

### 4.2 Scene flow

```text
Boot / Loading
  └─► MainMenu
        ├─► Settings
        ├─► Credits
        ├─► CharacterSelect (Solo) ─► test_level (Phase 1 placeholder) ─► later MissionRuntime (LocalSession) ─► Results
        ├─► CharacterSelect (Arena) ─► combat_arena (Phase 2 test harness) ─► later MissionRuntime
        └─► MultiplayerMenu ─► later Lobby ─► MissionRuntime (RemoteSession) ─► Results
```

Phase 1 implements `loading`, `main_menu`, `character_select`, `multiplayer` (menu / notice / code entry views), `settings`, `credits` and `test_level` through the `SCREENS` table in `client/src/app.gd`. Phase 2 adds `combat_arena`; `character_select` takes a payload (`{"mode": "arena"}`) to start it with the selected hero. The multiplayer menu is an interface shell: Create Party and Join Party show a Phase 5 notice, and room codes are validated but not sent anywhere.

`MissionRuntime` will be the same gameplay scene for both modes. It talks to a `GameSession` interface:

- `LocalSession`: runs the GDScript simulation, owns enemies, loot and local save changes.
- `RemoteSession`: sends input at 30 Hz, receives snapshots/events, predicts local movement, interpolates other entities, and never decides damage or rewards.

This separation means multiplayer code is not bolted onto a single-player-only scene later. The Phase 2 combat core (`src/combat/`) is pure logic with no scene nodes, so a session can wrap it. The Phase 2 arena currently calls `CombatEngine` directly as a client-side test harness; it does not use the session boundary yet. Phase 1 gameplay (placeholder hero + test level) is presentation/physics scaffolding and does not use the session boundary either.

### 4.3 Input system

- Actions are logical: `move_left`, `move_right`, `crouch`, `aim_up`, `jump`, `primary_attack`, `use_ability`, `use_potion`, `revive`, `interact`, `pause`. No raw key codes appear in gameplay scripts.
- Defaults in `client/project.godot` (also written by `tools/apply_input_map.gd` and checked by `tools/verify_input_map.gd`): `A`/`D` move, `Space` jump, `S` crouch, `W` aim up, left mouse primary attack, right mouse use ability, `Q` potion, `E` revive, `F` interact, `Esc` pause; controller left stick, A jump, X attack, Y ability, LB potion, RT revive, RB interact, Start pause. See [Game Design §3](GAME_DESIGN.md#3-controls).
- **Implemented in Phase 2 (arena):** aiming uses the mouse cursor. The cursor position in the game view gives the attack direction and the hero's facing while movement, crouch and jump stay independent. Right click uses the hero's single ability at the cursor area (clamped to range); every ability has a cooldown plus its mana cost. There is no second ability action and no teammate-selection action. `aim_up` (`W` / left stick up) is a Phase 1 placeholder and is not read by the arena; the action stays in the input map only so the `test_level` scene keeps working. Controller right-stick aiming is outstanding (controller buttons already reach the arena through the actions). See [Game Design §3.2](GAME_DESIGN.md#3-controls).
- The `Settings` autoload rebuilds the runtime InputMap from saved bindings at startup and on every change. Keyboard bindings are stored as physical key codes, mouse bindings as button numbers; a conflicting binding swaps the two actions. Controller buttons/axes are added for every action while controller input is enabled, with one shared deadzone.
- Built-in UI actions (`ui_accept`, `ui_cancel`, `ui_left`/`ui_right`/`ui_up`/`ui_down`, `ui_focus_prev`/`ui_focus_next`, `ui_select`) are captured at startup and re-applied with the same controller switch and deadzone. Controller A (confirm), B (cancel) and LB/RB (focus prev/next) are added explicitly because Godot's default UI actions have no controller confirm/cancel buttons; all joypad UI events use any device.
- Press edges for jump, attack, ability, potion, revive, interact, aim up and crouch are captured in `PlaceholderHero._input` and consumed in `_physics_process`, so a tap shorter than one physics frame is not lost. Held state (movement, crouch, aim up, variable jump cut) is polled with `Input.is_action_pressed`. The `aim_up` edge is a Phase 1 placeholder kept only for `test_level`.
- The arena hero (`src/arena/arena_hero.gd`) captures press edges for primary attack, ability, potion, interact, jump, crouch and pause in `_unhandled_input` and consumes them in `_physics_process`. The arena reads aim from the mouse position converted to world space (`get_global_mouse_position()`); the cursor is clamped to the arena vertical range for aiming. `aim_up` is not read.
- The in-game MENU button has `focus_mode = NONE`, so Space or controller A (Jump) cannot pause the game by activating a focused button.
- The browser requires a focused canvas for keyboard input; the export focuses the canvas on start and on canvas click, and the canvas context menu is suppressed.
- The network layer will send a compact input state and edge presses (`pressed` for jump, attack and abilities) with a monotonically increasing sequence number (Phase 5).

### 4.4 Rendering and presentation

- Logical viewport 640 × 360, `canvas_items` stretch, aspect `keep`, default texture filter Nearest, pixel snap enabled. A window with a non-16:9 shape gets black letterbox bars; the content is never stretched.
- All Phase 1 art is placeholder: procedural pixel drawings (menu hall backdrop, hero puppets, placeholder Knight, test-level props and parallax layers) and the OFL-licensed Silkscreen font at 8/16/24/32 px. Font imports use no antialiasing, no subpixel positioning and no system fallback; visual positions are rounded to whole pixels.
- The camera rig (`src/gameplay/camera_rig.gd`) follows its target(s) with exponential smoothing, a small facing/velocity look-ahead and hard bounds. Zoom is configurable from 1.0 to 2.0 in 0.05 steps; at 1.0 the 360 px view height equals the test-level height, so the camera only scrolls horizontally, and zooming in enables vertical follow. `set_targets(Array)` already frames multiple targets (centroid + horizontal spread) for later multiplayer; Phase 1 registers one target. In multiplayer the camera target will be the local player; the boss arena will lock camera bounds from server state.
- No gameplay decision depends on animation timing. The server simulation will use data timings; animations are presentation that follows authoritative state and events.
- The Phase 2 arena is drawn in the same procedural placeholder style at 640 × 360: a 1280 × 360 floor under a follow camera, parallax backdrop, pillars, buff pedestals (crystal, beam, labels, cooldown state), dummies (telegraph arc, HP bar, ice block, hit flash), hero puppet, reticle, aim and area preview, projectiles, area effects, heal pulses, melee arcs, floating numbers and buff orbs (`arena_world.gd`, `arena_fx.gd`, `arena_hud.gd`). All icons are pixel glyphs drawn per ability kind.

### 4.5 Loading and updates

- The exported page shows Godot's boot splash and engine download, then the game's own loading screen (`src/ui/loading_screen.gd`) with a pixel progress bar. It reflects the real startup steps (audio buses, hero data) and reports when entering the hall is allowed. A custom HTML shell with preload progress is not used in Phase 1.
- Phase 1 settings persist in `localStorage` under `realmbreakers.settings.v1` on web (synchronous, survives reload) and in `user://settings.cfg` on desktop. On web, a saved fullscreen state is re-applied after the first user gesture because browsers require a user gesture for fullscreen.
- Versioned release folders are used so a new deployment does not mix old and new `.pck`/`.wasm` files in one browser session.
- Service worker/PWA caching is not enabled in v1. If enabled later, cache-busting and update prompts are required.

### 4.6 Browser verification bridge

`src/core/web_bridge.gd` exposes `window.__realmbreakers` (JSON snapshot of the current screen and its debug state, pushed every 0.05 s and on navigation) and consumes `window.__realmbreakersTestQueue` (array of items drained each frame: `padButton`, `padAxis`, `click` and `motion` (logical 640 × 360 coordinates mapped to window pixels), `action` (press/release of an InputMap action), `text` (typed characters), `key` (keycode press/release), `aim` (scripted aim point) and `netDrop` (cuts the Net socket to test reconnect)). These exist for browser verification only and have no effect on play.

---

## 5. Server Architecture (Node.js 24 + TypeScript)

### 5.1 Module layout

| Module | Planned path | Responsibility |
| --- | --- | --- |
| Config | `server/src/config.ts` | Validated environment configuration (already present). |
| Logging | `server/src/logger.ts` | Structured JSON logs (already present). |
| HTTP | `server/src/http/` | `GET /healthz`, static build serving for PoC; session endpoints in Phase 5. |
| WebSocket gateway | `server/src/net/` | Upgrade validation, origin allowlist, subprotocol, rate limits, session binding, connection lifecycle. |
| Protocol | `shared/protocol/` | Versioned TypeScript contracts, constants and runtime parsers. Compiled with the server build into `server/dist/shared/protocol/`. Spec: [Network Protocol](NETWORK_PROTOCOL.md). |
| Data | `server/src/data/` | Zod schemas, canonical data loader, cross-reference checks (already present). |
| Lobby/Rooms | `server/src/lobby/` | Room creation, six-character codes, join/leave, host migration, ready state, hero uniqueness, invite URL data. |
| Simulation | `server/src/sim/` | Fixed-tick world: movement, physics, statuses, combat, projectiles, AI, boss phases, civilians, loot, revives, mission director. |
| Persistence | `server/src/persistence/` | PostgreSQL pool, migrations, transactional profile/inventory writes. |
| Migrations | `server/migrations/` | Forward-only SQL migrations. |
| Automated tests | `tests/` | Phase 0 shared-contract, validation and data tests, run by `cd server && npm test`. |

### 5.2 Room lifecycle

```text
create/join ─► LOBBY ──(host starts, all ready, heroes valid)──► LOADING
                 ▲                                                │ all clients loaded / timeout
                 │                                                ▼
               CLOSED ◄──(empty + grace expired)── RESULTS ◄── ACTIVE (simulation)
                                                    │
                                                    ├─ all confirm next + nextMissionId exists ─► LOADING (next)
                                                    ├─ replay confirmed ─► LOADING (same mission)
                                                    └─ return to menu ─► player leaves
```

- A room has a unique six-character code from an unambiguous alphabet (no `0/O`, `1/I/L`). Codes are generated by the server, expire when the room closes and are protected by join rate limits.
- Each room holds up to four player slots. Slots are reserved during the reconnect grace.
- Room state is in memory. Only progress and results are persisted. After a server restart, active rooms are lost and clients show a clear "session ended" state and return to the lobby/menu. A production deployment drains rooms before restart.
- The party creator is the host for lobby actions. Host is a room role, not the simulation authority. If the host disconnects, the host role moves to the earliest joined connected player in the lobby or during results. During an active mission the simulation continues without a host role; host migration only affects post-mission controls.
- Hero selection and ready state are validated on every change. Starting requires all connected players to be ready and have unique valid heroes (when `allowDuplicateHeroes` is false).
- One player may start a private party for testing; normal solo play uses the local path.

### 5.3 Fixed-tick simulation

Rates come from `balance.json`: `serverSimulationRate = 30`, `snapshotRate = 20`, `inputSendRate = 30`, `interpolationDelayMs = 100`.

Each room accumulates elapsed time and runs simulation ticks at fixed `1/30 s` steps, with a cap on catch-up ticks per event-loop turn. It does not rely on wall-clock `setInterval` drift. Per tick:

1. Drain validated input commands per player (deduplicated by sequence; stale commands dropped; queue capped).
2. Apply movement intentions, jump edges, physics and collision against shared level geometry.
3. Tick statuses, buff durations, mana regeneration and cooldowns.
4. Advance casts, attacks, projectiles and ability effects whose active window starts this tick.
5. Tick enemy AI, telegraphs and boss phase logic.
6. Resolve hits, healing, shields, knockback, critical hits, deaths and poise/stagger.
7. Resolve interaction holds, rope damage, civilian claims, container openings, loot pickups, potion use and revive channels.
8. Evaluate wave triggers, arena locks, win/lose conditions and mission results.
9. Every second tick (20 Hz) build a snapshot for each client.

**Input timing rule:** a client input is processed at most once, at the next server tick after receipt. The server caps how far ahead the client may be (for example, at most 2 queued ticks) to prevent speed hacks. The snapshot echoes `ackInputSeq`, the last input sequence included in that simulation state.

**Level collision:** Mission 1 collision, platforms, camera bounds, arena bounds and named spawn points live in versioned level JSON under `shared/levels/`, authored from the Godot level scenes by an editor export tool in Phase 6. The client builds the visual scene and collision from the same file; the server loads only the compact collision/marker subset. This avoids a server physics layout that differs from what players see. Moving platforms, if added later, are driven by the server timeline.

### 5.4 Authority rules

| Gameplay item | Client sends | Server validates / decides |
| --- | --- | --- |
| Movement | Direction, jump press, sequence | Speed cap, gravity, collision, position, facing, state locks. Client predicts only its own motion. |
| Attack / ability | Input edge, aim vector or target point | Hero alive and not downed/stunned/frozen/blocking; cooldown ready; enough mana; valid target and range; consumes mana/cooldown; resolves hit once. |
| Aim and ability target | Aim vector and cursor world position (target point) | Server clamps the target point to the ability's maximum range, checks cooldown and mana, and resolves the area effect (AOE heal for allies, shield on self or ally, area damage). No ally-selection state exists. |
| Damage and crits | Nothing | Server rolls crits with a server PRNG, applies formulas and caps, broadcasts damage events. |
| Enemy state / AI | Nothing | Server spawns, moves, targets, telegraphs, attacks, staggers and kills enemies. |
| Loot | Interact / pickup intent | Server picks table result, checks potion cap, claim lock and range, grants to one player. |
| Civilian | Attack aimed at rope, Interact | Only rope hurtbox takes damage; claim requires freed state, range and unclaimed state; reward resolves once for the interacting player. |
| Potion | Use intent and optional target | Server checks inventory > 0, target is self or nearby downed teammate, applies heal/revive, decrements inventory. |
| Revive hold | Held revive input | Reviver and target proximity, both alive/downed states, no movement/attack, no damage taken, full 10 s elapsed. |
| Mission result | Nothing | Server decides victory/failure and writes progression idempotently. |

### 5.5 Prediction, reconciliation and interpolation (multiplayer, implemented Phase 5)

**Phase 5 implementation (`client/src/mission/mp_mission.gd`):** the local hero mirrors the server movement exactly (hero `moveSpeed`, jump impulse 330, gravity 1200, bounds clamped at the hero half-width 10 px from the world edges, frozen while downed, frozen, blocked or holding Revive with a target). Each snapshot is compared with the predicted position: a horizontal error above 64 px or a vertical error above 48 px snaps the prediction; smaller errors are corrected by interpolation (12/s when idle, 10/s while downed or reviving), so release overshoot settles exactly. Remote players, enemies, civilians, containers and pickups are interpolated 100 ms behind `snapshot.time` with at most 60 ms extrapolation; projectiles extrapolate up to 0.12 s. The downed player's being-revived progress is a local timer restarted when `you.beingRevivedBy` points at a new reviver (the server broadcasts the reviver's id, not its hold progress).

- **Local movement prediction:** the client applies the same horizontal/jump motion code to its own hero immediately. Each input has a sequence number. Snapshots include `ackInputSeq` and authoritative position/velocity. If the server position differs by less than a small tolerance, the client smoothly corrects. If it differs significantly (blocked by a collision, knockback, teleport, lag spike), the client snaps or replays unacknowledged inputs from the authoritative state. Large errors snap immediately.
- **Actions:** the local client may start an attack or ability animation immediately for responsiveness, but damage, mana spend and cooldown begin only from server events. If the server rejects an action, the animation cancels and the HUD remains authoritative. No damage number is shown from a client-only guess.
- **Remote entities:** other players, enemies, projectiles, pickups, civilians and the boss are rendered from a buffer with 100 ms interpolation delay. Buffered timestamps come from server monotonic time, with an offset estimated from ping.
- **Events:** hits, deaths, rope breaks, loot claims, revives and boss phase changes arrive as sequenced events inside snapshots. Clients deduplicate events by sequence and play VFX/SFX from them.
- **Input cadence:** clients send input at 30 Hz while a value or button changes, plus a keepalive at a lower rate when idle. The server caps the total message rate. Duplicate sequence numbers are ignored.
- **No rollback for enemies or other players.** Co-op PvE does not need full rollback. Enemy telegraphs give players time to react.

### 5.6 Reconnection and disconnects (implemented Phase 5: `RoomManager` grace + `Net` resume)

**Phase 5 implementation:** the client stores its player id and resume token in `sessionStorage` under a per-tab key (`rb_resume_v2`, suffixed by `?name=` in the test grid) and sends `resume` in `hello`. The server sends `welcome` first and only then the resumed `room.state`, `mission.start` (active mission) or `mission.result` (results). If the resume is rejected (grace expired, server restarted, room closed) the client clears the token and returns to the party menu with the error shown. A dropped socket during a mission is retried every 0.8 s for up to 20 s; the client shows `RECONNECTING` and other players see the player as disconnected with a toast.

- The server sends WebSocket protocol pings on a 15 s interval and terminates sockets that miss a pong cycle. It also tracks application idle time. Browser tabs that are hidden may pause the Godot loop; if the browser still answers protocol pings, the socket survives, but the character receives no input and idles. This is expected.
- **Lobby:** a dropped player has 120 s to reconnect. Their slot, hero and ready state stay reserved. The host role migrates immediately to the next connected player if needed.
- **Mission:** a dropped player has 45 s to reconnect. Their character is immediately treated as inactive for wipe checks (a disconnected living player does not prevent a mission failure, and a disconnected downed player does not cause one). The character is frozen in a safe "link lost" state; enemies stop targeting it and it cannot be damaged while inactive. If the player reconnects with the same session and room token, the server sends a full current snapshot and control resumes. If grace expires, the character is removed from the party, its persisted inventory working copy is finalized, and remaining players continue. A party of zero connected players is kept for the grace window, then closed and the mission is abandoned without recording a win.
- **Host loss during a mission:** simulation continues. Host migration matters only for lobby actions and for UI labels. Next Mission confirmation always requires every currently connected player, so no disconnected player blocks the results screen forever.
- **Refresh / new tab:** the guest session cookie and a resume token let a refreshed page rejoin its reserved slot. If the room is gone, the client shows "party ended" and returns to the multiplayer menu.
- Disconnect handling is server state, not a client assumption. No disconnected player can leave the mission in an invalid state.

### 5.7 Protocol overview (implemented: protocol v2)

The Phase 0 proof uses protocol version 1 (`realmbreakers.v1`) with `hello`, `welcome`, `ping`, `pong` and `error`; it is still accepted on `/ws`. Phase 5 adds protocol version 2 (`realmbreakers.v2`, [`shared/protocol/v2.ts`](../shared/protocol/v2.ts)); the server picks v2 when the client offers it. All messages are JSON objects with a `type`, validated strictly with Zod on the server, limited to 16 KB, at most 80 messages per second per connection.

| Direction | Message | Purpose |
| --- | --- | --- |
| C → S | `hello` | Protocol 2, display name, client build, optional resume token. Sent first on every connection. |
| S → C | `welcome` | Protocol, player id, resume token, resumed flag, room code. Always sent before resumed state. |
| C → S | `room.create`, `room.join`, `room.leave` | Room lifecycle. Join takes a normalized 6-character room code. |
| C → S | `lobby.selectHero`, `lobby.ready`, `lobby.start` | Lobby intents. Start is accepted only from the host when everyone is ready. |
| S → C | `room.state` | Room code, state, host, players, heroes, ready flags, connection state. |
| S → C | `mission.start` | Mission, encounter, seed, data version, geometry, rates and the gameplay rules the client mirrors, roster. |
| C → S | `input` | Sequence, move axis, absolute world aim point, `jump`, `primary` (held), `ability`, `potion`, `interact`, `revive`. Sent at 30 Hz. |
| S → C | `snapshot` | Tick, server time, snapshot sequence, `you` (ack seq, revive/interact progress), mission summary, players, enemies, projectiles, areas, civilians, containers, pickups, waves, sequenced events. Sent at 20 Hz. |
| C → S | `mission.retry`, `mission.leave` | Result-screen intents. Any connected player may retry. |
| S → C | `mission.result` | Win/fail, reason, stats. |
| S → C | `room.closed`, `error` | Room closure and errors (`room_not_found`, `room_full`, `not_host`, `not_ready`, `hero_taken`, `mission_running`, …). |
| Both | `ping`, `pong` | Application-level liveness and RTT measurement. |

The full field list, error codes and the input-stream rule are in the [Network Protocol §8](NETWORK_PROTOCOL.md#8-protocol-v2--multiplayer-implemented-phase-5).

### 5.8 Rate limits and abuse controls

- Maximum message size 16 KB; oversized WebSocket frames are rejected by `ws` before application code.
- Maximum 30 messages per second per connection in the v1 proof; higher volume closes with policy code 1008. In v2 the limit is 80 messages per second per connection (`V2_RATE_LIMIT_MAX_MESSAGES`), which covers the 30 Hz input stream plus ping and lobby traffic; excess messages get `rate_limited`.
- Origin allowlist is exact-match and mandatory. Missing or wrong `Origin` is rejected at upgrade with HTTP 403.
- Required subprotocol is checked before upgrade; missing it returns HTTP 400 with `Sec-WebSocket-Protocol` advertised.
- Join attempts are rate-limited per IP and per session. Room codes are not enumerable at high rate.
- No user-supplied strings are executed or rendered as HTML. Display names are trimmed, length-limited and stripped of control characters.

---

## 6. Shared Data Framework

[`shared/data/`](../shared/data) is the canonical, versioned game configuration:

| File | Contents | Count today |
| --- | --- | ---: |
| `balance.json` | Party rules, potion cap, revive, scaling, tick rates, caps and limits. | 1 ruleset |
| `heroes.json` | Five heroes, stats and 10 abilities (primary + one right-click ability each; Shield and Heal since Phase 2, data version 0.2.0). | 5 heroes, 10 abilities |
| `enemies.json` | Bandit faction, four regular archetypes and Rusk, the Bandit Captain, with attacks, phases, poise, self-buff and summon config. | 5 enemy types |
| `buffs.json` | Six temporary buffs with modifiers, durations, icons and VFX names. | 6 buffs |
| `loot.json` | Four container types and four loot tables with weights. | 4 containers, 4 tables |
| `civilians.json` | Civilian type, rope/civilian collision rules, rescue flow and reward table. | 1 type, 1 reward table |
| `missions.json` | Mission 1 sections, waves, spawns, civilians, containers, boss link, completion and progression (`nextMissionId: null`). | 1 mission |
| `training.json` | Phase 2 combat arena: size, ground line, spawn, hero respawn time, potion count, pedestal range and cooldown, dummy definitions (passive and sparring), dummy spawns and six buff pedestals. | 2 dummies, 4 spawns, 6 pedestals |

Story, character identities and mission order follow the [Narrative Bible](NARRATIVE_BIBLE.md). Only Mission 1 is configured; later missions stay outside `shared/data` until approved. The Mission 1 boss is Rusk, the Bandit Captain (enemy ID `rusk`).

`server/src/data/schemas.ts` defines Zod schemas. `server/src/data/loader.ts` validates JSON syntax, schema shape and cross-references (missing enemies, wrong boss section, invalid loot references, duplicate IDs, damage scaling by party size, mission time bounds, summon targets, and more). Run:

```bash
cd server
npm run validate:data
```

Current check result: **valid** — 5 heroes, 10 abilities, 5 enemy archetypes, 6 buffs, 4 containers, 4 loot tables, 1 civilian type, 1 mission, 38 initial enemy spawns, 4 civilians, 16.5 target minutes, 2 training dummies, 4 training spawns, 6 buff pedestals. Rusk's Reinforcements can add up to 6 more bandits during the boss fight. The validator also checks kind-specific ability fields (for example `range`, `radius`, `damage`, `healAmount`, `castSeconds`) and training cross-references.

Data rules:

- Server and both client paths read the same files. The Phase 1 build copies them into the PCK as generated files; the canonical copy is never edited by hand in the client.
- Any change to a gameplay number is a data change plus validation. No runtime hardcoded duplicates.
- `unlockedByDefault` and `nextMissionId` allow future unlocks and missions without rewriting screens or the progression loader.
- Do not add unbuilt missions to `missions.json`. The validator currently enforces exactly the configured Mission 1 to prevent accidental placeholder content.

### Multiplayer persistence schema (planned)

> **Implemented differently (2026-12-23):** the game database is in place (`server/src/db/schema.ts`): six small portable tables — `meta`, `accounts`, `sessions`, `profiles` (one profile JSON per `profile_key`, `account_id` for cloud saves), `weekly_bests`, `reports` — created at startup with `CREATE TABLE IF NOT EXISTS` on PostgreSQL (`DATABASE_URL`) or SQLite (`DATABASE_PATH`, default `var/game.db`). Accounts use player name + password (scrypt) and `Authorization: Bearer` session tokens; backups are SQLite `VACUUM INTO` snapshots or JSON dumps (`BACKUP_DIR`). The normalized tables below are the original design target and were not built. See [PHASE_15_REPORT.md](PHASE_15_REPORT.md).

PostgreSQL tables, created by forward-only migrations in Phase 7:

```text
accounts            (id uuid pk, display_name, is_guest, created_at, updated_at)
sessions            (id uuid pk, account_id fk, token_hash, expires_at, created_at, revoked_at)
player_profiles     (account_id pk fk, selected_hero_id, updated_at)
player_heroes       (account_id fk, hero_id, level, xp, unlocked, unlocked_at, pk(account_id, hero_id))
player_inventory    (account_id pk fk, potions int check 0..3, updated_at)
mission_completions (account_id fk, mission_id, completions, first_completed_at,
                     last_completed_at, best_time_ms, pk(account_id, mission_id))
unlocks             (account_id fk, unlock_key, unlocked_at, pk(account_id, unlock_key))
```

- Session tokens are random 256-bit values. Only a hash is stored. Cookies are `Secure`, `HttpOnly`, `SameSite=Strict` in production. In local HTTP development they may omit `Secure`.
- A mission run gets a server-generated run ID. Applying a result twice is idempotent.
- Inventory working copies are committed in one transaction at mission end. A server crash can lose an in-progress mission working copy; it cannot grant extra items or duplicate a completion.
- Solo saves use a separate local schema in `user://` with `saveVersion`; invalid fields are clamped to `balance.json` limits on load.

---

## 7. Browser Deployment Strategy

### 7.1 Production topology

```text
Player browser
   │ HTTPS (game + API) and WSS (/ws)
   ▼
Reverse proxy (Caddy or equivalent) — public CA TLS, HTTP→HTTPS redirect
   ├── /, /index.*, static assets → versioned Godot Web export directory
   ├── /ws                         → Node server (HTTP upstream, WebSocket upgrade)
   ├── /api/*                      → Node server
   └── /healthz                    → Node server
                                   │
                                   ▼
                         PostgreSQL (managed or private service)
```

- **One public origin** for the page and WebSocket (`https://game.example.com/ws`). This avoids cross-origin WebSocket concerns and simplifies cookies and invites.
- TLS terminates at the proxy. The Node server stays on a private network. Node's own TLS support exists for local testing (`tools/dev-cert.sh`) but production normally uses the proxy.
- `ALLOWED_ORIGINS` must contain the exact public origin (`https://game.example.com`). The current Phase 0 proof was tested behind the Freebuff preview HTTPS proxy, which forwarded WSS to the Node HTTP server on port 3000.

### 7.2 Static web export rules

- Export commands (from the repository root, after installing Godot 4.8 + matching Web templates and adding `godot` to `PATH`):

```bash
cd client
godot --headless --path . --export-release "Web" build/web/index.html
```

- Deliver `index.html`, `index.js`, `index.wasm`, `index.pck`, `index.png` and the audio worklet files together. Do not rename individual files in the generated shell.
- A Godot Web export must be served with `index.wasm` as `application/wasm`; otherwise startup optimisations can be lost. `.pck` is `application/octet-stream`.
- Enable Brotli or gzip compression at the proxy/CDN for `.wasm`, `.js` and `.pck`. The Phase 0 WASM is about 31 MB uncompressed before transfer compression.
- Use versioned release directories (for example `/releases/<git-sha>/` or a versioned subdomain). `index.html` must not be cached long; assets inside a versioned directory can be cached as immutable. This avoids mixing two releases in one browser cache.
- The single-threaded export requires HTTPS but does **not** require `Cross-Origin-Opener-Policy` or `Cross-Origin-Embedder-Policy`. Do not add cross-origin isolation unless threads are deliberately enabled later.
- Add security headers at the proxy (HSTS, `X-Content-Type-Options: nosniff`, `Referrer-Policy`, frame policy). Test Content-Security-Policy carefully in Phase 10; WebAssembly needs a policy that permits it (for example `'wasm-unsafe-eval'`), and a wrong CSP will stop the game.
- Health endpoint `/healthz` returns JSON with protocol version, uptime and connection stats. Use it for uptime monitors and load-balancer checks.

### 7.3 Server and database deployment

- Package the Node server as a small container or a versioned process on a long-lived host. Serverless request/response functions are not suitable for a 30 Hz room simulation; use a container service or VM with WebSocket support.
- Run `npm ci`, `npm run validate:data`, `npm test` (this builds the server and shared contracts), then start `node dist/server/src/index.js` with environment variables. Never commit `.env`.
- Required production environment: `PORT`, `HOST`, `ALLOWED_ORIGINS`, plus optional TLS variables if not behind a proxy. Optional `POC_STATIC_DIR` lets the Node process serve a build behind the proxy; production may let the proxy serve static files directly. Database (2026-12-23): `DATABASE_URL` selects PostgreSQL; without it the server uses the SQLite file at `DATABASE_PATH` (default `var/game.db`; `/data/game.db` on Fly.io). `BACKUP_DIR` (default `var/backups`), `BACKUP_INTERVAL_MINUTES` (60) and `BACKUP_KEEP` (12) control the automatic backups.
- Run PostgreSQL with automated backups and point-in-time recovery where available. Apply migrations before starting the new server version. Use a pooled connection. The current server creates its tables at startup (`meta.schema_version` = 1), uses a pool of at most 5 connections, writes its own backups (`BACKUP_DIR`: snapshots on SQLite, JSON dumps on PostgreSQL) and has `npm run backup` / `npm run restore -- <file>`; copy backups off the machine as well.
- Drain rooms before deployment: stop accepting new rooms, let active rooms finish or warn players of a restart, then switch releases. A server restart loses in-memory rooms; the client must handle `room.closed` or disconnect gracefully.
- Logging: JSON lines on stdout with time, level, service, event and connection/room ID. Never log session tokens. Collect logs in the hosting platform. Add uptime checks on `/healthz` and basic error-rate monitoring in Phase 10.

### 7.4 Browser support and loading

- Target current Chrome, Edge, Firefox and Safari (desktop). Test all four in Phase 10; Safari WebGL 2.0 is the highest-risk browser.
- The default Web export loading screen is replaced in Phase 1 with a branded loading screen showing preload progress.
- The canvas resizes to the browser window and keeps the 16:9 logical aspect with letterboxing when needed.
- Audio begins only after a click, tap or key press. A "Click to begin" gesture is part of the loading/main-menu flow.
- Standard production browser permissions need HTTPS for clipboard, gamepad APIs and some fullscreen paths.

---

## 8. Phase 0 Proof of Concept

The proof is intentionally small: it proves the riskiest integration point before gameplay work begins.

### 8.1 What it contains

- **Client:** [`client/`](../client) — Godot 4.8 project, scene [`scenes/proof/connection_proof.tscn`](../client/scenes/proof/connection_proof.tscn), script [`src/proof/connection_proof.gd`](../client/src/proof/connection_proof.gd), Web export preset with `variant/thread_support=false`, `variant/extensions_support=false`, Compatibility renderer, 640 × 360 logical resolution. `project.godot` also defines 13 logical input actions for keyboard, mouse and controller.
- **Server:** [`server/`](../server) — Node.js 24 TypeScript server. It serves the exported build, exposes `GET /healthz`, and accepts WebSocket connections at `/ws` with origin and subprotocol checks, a 5 s hello timeout, 30 messages/s rate limit, 16 KB max payload and server protocol pings.
- **Protocol v1:** defined in [`shared/protocol/v1.ts`](../shared/protocol/v1.ts) and specified in the [Network Protocol](NETWORK_PROTOCOL.md). `hello` → `welcome`; then `ping` ↔ `pong` carrying `seq`, echoed `clientTime` and `serverTime`. Five confirmed round trips verify a live two-way link.
- **Automated tests:** [`tests/protocol.test.mjs`](../tests/protocol.test.mjs) and [`tests/data.test.mjs`](../tests/data.test.mjs) run through `cd server && npm test`.
- **UI:** pixel-art-styled proof panel showing status, endpoint, transport, subprotocol, server, connection ID, protocol/tick/max party, round trips, last RTT, player name, event log and Retry.
- **Failure and recovery:** the page shows a failure state on refused connections; Retry or `R` reconnects. The browser bridge publishes `window.__connectionProof` for automated checks.

### 8.2 What was tested

See the [Phase 0 Report](PHASE_0_REPORT.md) for exact commands and results. Summary:

- Canonical data validation passes.
- TypeScript build passes.
- Node smoke test passes: health, missing subprotocol rejected with 400, disallowed origin rejected with 403, valid handshake, three ping/pong round trips, clean close.
- The same smoke test passes against the Node server's own local TLS mode using a self-signed dev certificate and `NODE_TLS_REJECT_UNAUTHORIZED=0` (local test only).
- Godot 4.8 headless import and Web export succeed with single-threaded settings.
- The exported build was loaded in Chromium over **HTTPS** at the preview URL. The Godot client opened **WSS** to the same origin, completed the v1 handshake, received five pongs, and showed `CONNECTED` / `VERIFIED`.
- Retry button and `R` key both opened new connections with new connection IDs and passed verification again.
- Navigating with an unreachable WSS URL showed `CONNECTION FAILED`, and navigating back recovered to connected.
- Narrow viewport (500 × 659) kept 16:9 aspect and letterboxed correctly.

Evidence: [wide screenshot](evidence/phase-0-connection-proof.png), [narrow screenshot](evidence/phase-0-connection-proof-narrow.png), [browser connection JSON](evidence/phase-0-browser-connection.json), [smoke output](evidence/phase-0-server-smoke.txt), [data validation output](evidence/phase-0-data-validation.txt), [server log excerpt](evidence/phase-0-browser-connection.log).

### 8.3 What the proof does not claim

- It is not gameplay, matchmaking, prediction, reconnection or persistence.
- It was tested in Chromium only. Firefox, Edge and Safari remain Phase 10 browser-matrix work.
- The browser proof used the Freebuff preview proxy for HTTPS/WSS termination. A production domain, public certificate and reverse-proxy configuration are deployment work for Phase 10.
- TLS inside Node was tested with Node's WebSocket client and a self-signed cert, not as a production browser configuration.

---

## 9. Development Tooling and Continuous Checks

Checks available after Phase 2:

| Check | Command / trigger | Status |
| --- | --- | --- |
| Data validation (schemas + cross-references) | `cd server && npm run validate:data` | Implemented, passing (includes training data) |
| Server typecheck/build | `cd server && npm run build` | Implemented, passing |
| Shared contract + data tests | `cd server && npm test` | Implemented, passing (13 tests) |
| Server protocol smoke | `cd server && npm run smoke` (server running) | Implemented, passing (Phase 0 server) |
| Sync shared data into the client | `node tools/sync_client_data.mjs` | Implemented, passing (8 files, `training.json` added in Phase 2) |
| Input map check | `godot --headless --path client --script ../tools/verify_input_map.gd` | Implemented, passing (11 actions, 22 events; `aim_up` kept for the Phase 1 test level) |
| Combat framework tests | `godot --headless --path client --script ../tools/test_combat.gd` | Implemented Phase 2, passing (885 checks in 21 sections) |
| Godot import | In `client/`: `godot --headless --path . --import` | Verified with Godot 4.8 |
| Web export | In `client/`: `godot --headless --path . --export-release "Web" build/web/index.html` | Verified with Godot 4.8 templates (`index.pck` 392 kB) |
| Client boot (script errors) | In `client/`: `godot --headless --path . --quit-after 40` (and `res://scenes/mission/combat_arena.tscn --quit-after 80`), scan for `SCRIPT ERROR` | Verified (0 errors) |
| Browser gameplay | Open the served build; read `window.__realmbreakers` snapshots and capture screenshots | Verified in Chromium through HTTPS in Phase 1 and Phase 2 (arena + regression) |
| Browser console audit | Browser console and network log during a full screen walkthrough | Verified in Phase 1 (no errors or warnings on the final build) |
| Client/server rule conformance vectors | `npm run test:rules` in client + server CI | Planned, Phase 5 |
| Multiplayer integration (multiple browser contexts) | Automated multi-context test | Planned, Phase 5 |
| Hosted release matrix | Manual + automated browser checks | Planned, Phase 10 |

The build copies shared data into the client at export time (Phase 1). CI must fail on data validation errors, TypeScript errors, missing Web export templates or failing smoke tests.

---

## 10. Threats and Failure Modes

| Threat / failure | Mitigation |
| --- | --- |
| Client edits memory or messages to deal more damage, grant loot or complete a mission | Server computes all damage, loot and results from validated inputs and its own RNG. Client-reported numeric outcomes are ignored or rejected. |
| Speed hack or input flood | Fixed-tick processing, one-time sequence IDs, queue cap, max one processed input per tick per player, message rate limit. |
| Origin spoofing / malicious site opens WSS | Exact Origin allowlist at upgrade. Cookies are `SameSite=Strict`; WSS requires the subprotocol. |
| Room code guessing | Six-character random code from an unambiguous alphabet, join rate limits, room expiry. |
| Potion/loot duplication via concurrent claims or reconnect | Server-owned entity claim locks, single transactional mission commit, idempotent run results. |
| Browser tab hidden or network drop | Liveness heartbeats, reconnect grace, active-player wipe checks, slot reservation, full snapshot on resume. |
| Head-of-line blocking on lossy networks | Small inputs, 20 Hz snapshots, local prediction, 100 ms interpolation. Measure RTT/jitter in Phase 5/10. WebRTC transport remains optional later. |
| Server code and Solo code drift | Shared data, shared rule vectors, same-change rule checklist. See Section 1. |
| Hostile static file request (`../`, encoded path) | Static handler normalizes and rejects traversal segments, null bytes, backslashes and paths outside the export root. |
| Resource exhaustion from huge or binary frames | `maxPayload` 16 KB, text-only protocol v1, binary frames closed with 1003, per-connection rate limit. |
| Room memory growth | Rooms close when empty after grace; room count and per-room entity caps; idle lobby timeout in Phase 5. |
| Secrets leaked to client or logs | No secret in client bundle. Server environment only. Session tokens hashed at rest and never logged. |

---

## 11. Risks Carried into Later Phases

Detailed risk ratings and recommendations are in the [Phase 0 Report](PHASE_0_REPORT.md). The architectural risks with design impact are:

1. **Two rule runtimes (Solo GDScript, Multiplayer TypeScript).** Accepted for offline Solo; mitigated by shared data, conformance vectors and strict server ownership of multiplayer outcomes.
2. **Server physics must match level geometry.** Canonical level JSON in `shared/levels/` is the planned single source for collision and markers. This must be built early in Phase 6 and verified against the client.
3. **Large animation and art workload.** Phase 8 is the largest production risk. The pipeline and style guide are defined now; Phase 3 can use clearly marked placeholders, but Phase 8 must replace them.
4. **WebSocket latency and jitter.** Co-op PvE tolerates 50–150 ms RTT with prediction and interpolation. High-latency players may experience delayed hits and revives. Rate/quality telemetry and region placement matter in Phase 10.
5. **Browser variability.** Safari WebGL 2.0, audio unlock, gamepad mapping and IndexedDB eviction need real-device testing.
6. **Godot 4.8 freshness.** 4.8 is a recent stable. Pin the exact version in CI and avoid engine upgrades mid-phase.

---

## 12. Configurations and Commands

### Server environment variables

| Variable | Required | Purpose |
| --- | --- | --- |
| `HOST` | No (default `0.0.0.0`) | Bind address. |
| `PORT` | No (default `3000`) | HTTP/WS port. |
| `ALLOWED_ORIGINS` | **Yes** | Comma-separated exact browser origins allowed to upgrade to `/ws`. No trailing slash, no paths. |
| `POC_STATIC_DIR` | No (default `../client/build/web`) | Exported Godot Web build served by the Node process. |
| `TLS_CERT_FILE`, `TLS_KEY_FILE` | No | Local TLS mode; set both or neither. Production normally terminates TLS at the reverse proxy. |
| `LOG_LEVEL` | No (default `info`) | `debug`, `info`, `warn` or `error`. |

Example `.env` for local proof (copy from `server/.env.example`):

```dotenv
HOST=0.0.0.0
PORT=3000
ALLOWED_ORIGINS=http://localhost:3000,https://localhost:3000
POC_STATIC_DIR=../client/build/web
LOG_LEVEL=info
```

### Local proof commands

```bash
# 1. Server dependencies, data check, tests and build
cd server
npm ci
npm run validate:data
npm test

# 2. Start the server (in a separate terminal or background)
ALLOWED_ORIGINS=http://localhost:3000,https://localhost:3000 \
POC_STATIC_DIR=../client/build/web \
node dist/server/src/index.js

# 3. Protocol smoke test (in another terminal)
cd server
npm run smoke

# 4. Export the Godot Web build (Godot 4.8 + Web templates installed)
cd ../client
godot --headless --path . --import
godot --headless --path . --export-release "Web" build/web/index.html

# 5. Open http://localhost:3000 or the HTTPS preview URL mapped to port 3000
#    For a custom WebSocket URL, append ?ws=wss://host/ws (development override).
```

In the Freebuff environment the page was opened through the HTTPS preview URL on port 3000, so `window.location.origin` supplied `https://…` and the client derived `wss://…/ws` automatically. The exact preview origin was added to `ALLOWED_ORIGINS`.

Local self-signed certificate mode (Node TLS only; not for production browsers without explicit trust):

```bash
./tools/dev-cert.sh server/.certs
cd server
TLS_CERT_FILE=.certs/localhost.crt TLS_KEY_FILE=.certs/localhost.key \
ALLOWED_ORIGINS=https://localhost:8443 PORT=8443 node dist/server/src/index.js
# In another terminal, for a local test only:
NODE_TLS_REJECT_UNAUTHORIZED=0 \
HTTP_URL=https://localhost:8443/healthz WS_URL=wss://localhost:8443/ws \
ORIGIN=https://localhost:8443 npm run smoke
```

### Phase 1 build and browser verification commands

```bash
# From the repository root (Godot 4.8 + Web templates installed)
node tools/sync_client_data.mjs
godot --headless --path client --script ../tools/verify_input_map.gd
godot --headless --path client --script ../tools/test_combat.gd

cd client
godot --headless --path . --import
rm -rf build/web && mkdir -p build/web
godot --headless --path . --export-release "Web" build/web/index.html

# Serve the build with the existing Node server
cd ../server
ALLOWED_ORIGINS=http://localhost:3000,https://localhost:3000 \
POC_STATIC_DIR=../client/build/web \
node dist/server/src/index.js
```

Browser verification in Phase 1 used `window.__realmbreakers` state snapshots and `window.__realmbreakersTestQueue` event injection in the preview browser. Results and screenshots are in `docs/evidence/phase-1-*` and summarized in [PHASE_1_REPORT.md](PHASE_1_REPORT.md). Phase 2 arena verification used real mouse and keyboard input and read the same `window.__realmbreakers` snapshots; results are in `docs/evidence/phase-2-*` and summarized in [PHASE_2_REPORT.md](PHASE_2_REPORT.md).

---

## 13. Open Architecture Questions for Approval

1. **Working title:** confirm "Realmbreakers" or provide the final title.
2. **Solo path:** confirm offline local simulation plus browser save is preferred over routing Solo through the multiplayer server, accepting two rule runtimes.
3. **Hero uniqueness:** confirm `allowDuplicateHeroes = false` as the production default (resolves the Phase 3 vs Phase 10 wording).
4. **Network rates:** confirm 30 Hz server simulation, 30 Hz input send, 20 Hz snapshots, 100 ms interpolation as the Phase 5 starting point.
5. **Hosting/provider:** provider selection can wait until Phase 10, but the container + reverse proxy + PostgreSQL + WSS shape should be accepted now.
6. **Account model:** confirm guest accounts with secure cookies first, optional linking later.

Items 1–4 affect Phase 2–3 scaffolding and should still be confirmed. None of these items blocks Phase 2 work once Phase 1 is approved.

---

## 14. References

Official Godot documentation and sources checked on 2026-12-20:

- Godot 4.8 — Exporting for the Web: <https://docs.godotengine.org/en/4.8/tutorials/export/exporting_for_web.html>
- Godot 4.8 — `WebSocketPeer` class reference: <https://docs.godotengine.org/en/4.8/classes/class_websocketpeer.html>
- Godot 4.8 — Using WebSockets: <https://docs.godotengine.org/en/4.8/tutorials/networking/websocket.html>
- Godot 4.8 — High-level multiplayer: <https://docs.godotengine.org/en/4.8/tutorials/networking/high_level_multiplayer.html>
- Godot 4.8 — `EditorExportPlatformWeb` (export options): <https://docs.godotengine.org/en/4.8/classes/class_editorexportplatformweb.html>
- Godot 4.8 stable release (2026-12-10): <https://godotengine.org/download/archive/4.8-stable>
- Godot issue #97322 — TLS certificates for secure WebSocket on Web use browser verification: <https://github.com/godotengine/godot/issues/97322>
- Godot proposal #13179 — WebSocket compression unsupported: <https://github.com/godotengine/godot-proposals/issues/13179>
