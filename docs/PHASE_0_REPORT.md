# Phase 0 Report — Design, Architecture and Technical Foundation

| Field | Value |
| --- | --- |
| Phase | 0 — Game design, architecture and technical foundation |
| Date | 2026-12-21 (Phase 0 completion; narrative alignment recorded the same day) |
| Status | **Complete — awaiting approval** |
| Phase 1 | **Not started** |
| Evidence | [`docs/evidence/`](evidence) |

---

## 1. Summary

Phase 0 establishes the complete technical and design foundation before game implementation. It delivers the design and architecture documents, the art direction guide, the folder structure, the data frameworks for heroes/enemies/buffs/loot/civilians/missions, a validated Node.js + TypeScript backend foundation, a Godot 4.8 Web project, and a tested browser-to-server connection proof.

The main technical risk was whether the chosen Godot Web export could reliably connect to the proposed Node.js backend over WSS. That risk was tested, not assumed: the exported browser client connected over HTTPS/WSS in Chromium, completed the versioned handshake, confirmed five ping/pong round trips, reconnected through both the Retry button and the `R` key, showed a failure state for an unreachable endpoint, and recovered when the endpoint was restored.

After the Phase 0 proof, the project owner supplied the authoritative narrative bible (*The Legend of Drakmor*). Mission 1 design and data were aligned to it: the boss is now Rusk, the Bandit Captain; Mission 1 opens with the King's summons in the royal castle; and the ending reveals the Ashen Crown clue. The narrative bible records all nine missions, but only Mission 1 is configured. No new gameplay, mission or phase work was started.

The Phase 0 package now includes the required [Network Protocol](NETWORK_PROTOCOL.md) document, shared TypeScript protocol contracts in [`shared/protocol/`](../shared/protocol), automated Node tests in [`tests/`](../tests), and 13 default input actions (keyboard, mouse and controller) in `client/project.godot`. The server imports the shared contract directly and has no second protocol copy.

No gameplay, menu, movement, runtime input handling, combat, enemies, art production, audio, persistence or multiplayer rooms were implemented. Those are later phases and require approval.

---

## 2. Deliverables Checklist

| # | Required deliverable | Status | Where |
| --- | --- | --- | --- |
| 1 | Game Design Document | Complete | [GAME_DESIGN.md](GAME_DESIGN.md) |
| 2 | Technical Architecture Document | Complete | [TECHNICAL_ARCHITECTURE.md](TECHNICAL_ARCHITECTURE.md) |
| 3 | Project folder structure | Complete (folders created; reserved ones contain `.gitkeep`) | [PROJECT_STRUCTURE.md](PROJECT_STRUCTURE.md), repository |
| 4 | Multiplayer architecture | Complete (design; room/simulation code starts Phase 5) | [TECHNICAL_ARCHITECTURE.md](TECHNICAL_ARCHITECTURE.md) Sections 3, 5; [NETWORK_PROTOCOL.md](NETWORK_PROTOCOL.md) |
| 5 | Browser deployment strategy | Complete (design; deployment starts Phase 10) | [TECHNICAL_ARCHITECTURE.md](TECHNICAL_ARCHITECTURE.md) Section 7; [NETWORK_PROTOCOL.md](NETWORK_PROTOCOL.md) Section 1 |
| 6 | Art direction document | Complete (style guide; production art starts Phase 8) | [ART_DIRECTION.md](ART_DIRECTION.md) |
| 7 | Hero statistics framework | Complete and validated | [`shared/data/heroes.json`](../shared/data/heroes.json), `balance.json`, Zod schemas |
| 8 | Enemy data framework | Complete and validated | [`shared/data/enemies.json`](../shared/data/enemies.json) |
| 9 | Mission progression framework | Complete and validated | [`shared/data/missions.json`](../shared/data/missions.json) |
| 10 | Development roadmap | Complete | [DEVELOPMENT_ROADMAP.md](DEVELOPMENT_ROADMAP.md) |
| 11 | Multiplayer backend foundation | Complete for Phase 0 scope | [`server/`](../server) |
| 12 | Godot Web export and browser connection proof | Complete and tested | [`client/`](../client), [evidence](evidence) |
| 13 | Risks, recommendations and approval gate | Complete | Sections 6–9 of this report |
| 14 | Authoritative narrative reference | Complete (recorded 2026-12-21; Missions 2–9 are planning only) | [NARRATIVE_BIBLE.md](NARRATIVE_BIBLE.md) |
| 15 | Network protocol specification | Complete (v1 implemented; multiplayer messages marked planned) | [NETWORK_PROTOCOL.md](NETWORK_PROTOCOL.md) |
| 16 | Shared TypeScript network contracts | Complete and tested | [`shared/protocol/v1.ts`](../shared/protocol/v1.ts), `tests/protocol.test.mjs` |
| 17 | Automated tests | Complete, 11 tests passing | [`tests/`](../tests), `cd server && npm test` |
| 18 | Default keyboard, mouse and controller input actions | Complete (configuration only; runtime input starts Phase 1) | `client/project.godot`, `tools/apply_input_map.gd`, `tools/verify_input_map.gd` |
| 19 | Reusable game system architecture (heroes, enemies, abilities, combat, health/mana, buffs, inventory, civilians/rescue, missions, bosses, save data) | Complete (design; runtime systems start in later phases) | [GAME_DESIGN.md](GAME_DESIGN.md), [TECHNICAL_ARCHITECTURE.md](TECHNICAL_ARCHITECTURE.md) |

---

## 3. Implemented in Phase 0

### 3.1 Documentation

- **Narrative Bible:** authoritative world history, characters (King Aldric III, Princess Elara, Lord Malrec, Drakmor, Nharos), the Order of the Ashen Crown, all nine missions with environments, factions, boss abilities, dialogue and story links, the epilogue, narrative rules and the Mission 1 development priority.
- **Game Design (`GAME_DESIGN.md`):** vision, story frame, pillars, modes, controls, five heroes and abilities, combat formulas, downed/revive rules, enemy roster and AI, Rusk attacks/phases/poise, Mission 1 structure and pacing, civilian rescue, loot, buffs, potions, progression, multiplayer rules, scaling and UI requirements.
- **Network Protocol (`NETWORK_PROTOCOL.md`):** WSS transport and HTTPS requirements, Godot 4.8 Web limits, protocol v1 message schemas and error codes, upgrade checks, connection lifecycle, shared contract ownership, planned multiplayer messages, authentication and room design, reconnect rules, security and testing.
- **Technical Architecture:** version baseline, Godot 4.8 browser limits, client architecture, dual Solo/Multiplayer session boundary, authoritative server design, tick order, protocol overview, prediction/interpolation, reconnection, validation, persistence schema, deployment topology and security.
- **Art Direction:** 640 × 360 logical pixel grid, sprite cell/pivot table, hero and faction visual identities, palette swatches, outline/shading rules, animation list and timing, environment/parallax plan, VFX language, UI style based on the approved class-selection reference, asset pipeline and Phase 8 quality gates.
- **Development Roadmap:** all phases 0–10 with deliverables, acceptance gates and the approval rule.
- **Project Structure:** actual and reserved folders, naming conventions and ownership boundaries.

### 3.2 Data frameworks (`shared/data/`)

| File | Contents | Validated count |
| --- | --- | --- |
| `balance.json` | Party, potion, revive, freeze, caps, tick rates, interpolation and party-size scaling rules | 4 scaling rows (1–4 players) |
| `heroes.json` | Archer, Templar, Berserker, Healer, Mage with stats and abilities | 5 heroes, 11 abilities |
| `enemies.json` | Bandit faction, Swordsman, Archer, Brute, Commander, Rusk the Bandit Captain (with self-buff and bounded summon attacks) | 5 enemy types (4 regular/elite, 1 boss) |
| `buffs.json` | Battle Fury, Quick Hands, Wind Step, Temporary Vigor, Iron Skin, Arcane Flow | 6 buffs |
| `loot.json` | Barrel, Wooden Crate, Treasure Chest, Supply Box and their loot tables | 4 containers, 4 tables |
| `civilians.json` | Captured Villager rope/civilian collision, rescue flow and standard reward table | 1 type, 1 reward table |
| `missions.json` | Mission 1 — Bandit Territory, 10 sections (King's summons, forest intro, 7 play sections, Rusk boss), waves, spawns, 4 civilians, containers, boss link, `nextMissionId: null` | 1 mission, 38 initial enemy spawns, 16.5 target minutes |

Validation is implemented in TypeScript with Zod (`server/src/data/schemas.ts`) plus cross-reference checks (`server/src/data/loader.ts`). It rejects duplicate IDs, unknown references, locked boss attacks used by the wrong phase, missing boss configuration, summons of missing, boss or other-faction enemies, non-damaging attacks with damage, party-size damage scaling, invalid loot/reward references and time totals outside the mission estimate. It intentionally refuses extra unbuilt missions. Rusk's Reinforcements can add up to 6 bandits during the boss fight; these are bounded by `maxUses: 2` on the attack.

### 3.3 Server foundation (`server/`)

- Node.js 24 + TypeScript 5.9 ESM project. Dependencies are pinned in `package-lock.json` (`ws 8.23.4`, `zod 4.6.7`).
- Shared TypeScript contract in `shared/protocol/v1.ts` (types, constants, runtime parsers, no runtime dependencies) is compiled with the server into `server/dist/shared/protocol/` and imported directly by the server. `shared/package.json` marks the contract scope as ESM. The build clears `dist` first; the server entry is `dist/server/src/index.js`.
- `GET /healthz` returns service status, protocol version, subprotocol, uptime and connection stats.
- Static server for the exported Web build with MIME types (`application/wasm` for `.wasm`), path traversal rejection and no-cache headers.
- WebSocket endpoint at `/ws`:
  - exact `Origin` allowlist (HTTP 403 on failure);
  - required `Sec-WebSocket-Protocol: realmbreakers.v1` (HTTP 400 on failure);
  - `perMessageDeflate: false`, maximum payload 16 KB;
  - 5 s hello timeout, 30 messages/s limit, text frames only;
  - `hello` → `welcome` handshake, then `ping` ↔ `pong` with echoed sequence and client time;
  - server protocol-ping heartbeat every 15 s; clean close handling;
  - JSON structured logs with connection IDs, no secrets.
- Optional local TLS mode for HTTPS/WSS testing (`TLS_CERT_FILE`, `TLS_KEY_FILE`, helper `tools/dev-cert.sh`).
- Smoke test script (`server/scripts/smoke.mjs`) covering health, rejected upgrade cases, handshake, three round trips and clean close.
- Automated tests in `tests/` cover the shared protocol contract and canonical data (see Section 3.5).
- `.env.example` and graceful shutdown.

### 3.4 Client foundation (`client/`)

- Godot 4.8 project, Compatibility renderer, 640 × 360 logical resolution, canvas-items stretch with aspect keep, nearest filtering, pixel snap, logical 2D pixel settings, single-threaded Web export.
- Web export preset: single-threaded (`variant/thread_support=false`), no GDExtension support, adaptive canvas, PWA disabled.
- Input map configured in `project.godot`: 13 logical actions (`move_left`, `move_right`, `aim_up`, `aim_down`, `jump`, `primary`, `ability_1`, `ability_2`, `interact`, `revive`, `potion`, `next_ally`, `pause`) with 33 events across keyboard, mouse and controller. This is configuration only; runtime input handling and remapping UI start Phase 1.
- Connection proof scene (`scenes/proof/connection_proof.tscn` + `src/proof/connection_proof.gd`):
  - derives the WSS URL from the page origin (or a development `?ws=` override);
  - creates `WebSocketPeer`, sets `supported_protocols`, calls `poll()` every frame;
  - completes `hello`/`welcome`, requires five echo-verified pongs, keeps a slower live ping loop;
  - shows a pixel-styled English status/telemetry/log screen with Retry and `R`;
  - publishes state to `window.__connectionProof` for automated checks;
  - handles connection failure, close, handshake timeout, protocol mismatch and server errors.
- Bundled Silkscreen font (SIL OFL 1.1) with license file. The font and proof screen are tooling/presentation baseline, not final game key art.

### 3.5 Automated tests (`tests/`)

- `tests/protocol.test.mjs` (8 tests): shared v1 constants, valid and invalid `hello` and `ping` messages, trimming/defaults, unknown-field rejection, all error codes, server message validation, JSON round trips.
- `tests/data.test.mjs` (3 tests): canonical data counts, Mission 1 only with 10 sections and 16.5-minute target, Rusk as the 128 px boss with the five story abilities, phase locks and bounded Reinforcements.
- `cd server && npm test` builds the server and shared contract first, then runs the tests with Node's built-in test runner. Total: 11 tests.

### 3.6 Local tooling

- `tools/dev-cert.sh` creates a short-lived self-signed certificate in ignored `server/.certs/` for local TLS tests.
- `tools/apply_input_map.gd` writes the 13 default input actions to `client/project.godot`; `tools/verify_input_map.gd` confirms they load (13 actions, 33 events).
- `.gitignore` excludes dependencies, build output, env files, certificates and editor state.

---

## 4. Tested

All tests below were run on the final Phase 0 code unless noted.

| Test | Command / method | Result |
| --- | --- | --- |
| Data validation | `cd server && npm run validate:data` | **Pass:** 5 heroes, 11 abilities, 5 enemy archetypes, 6 buffs, 4 containers, 4 loot tables, 1 civilian type, 1 mission, 38 initial enemy spawns, 4 civilians, 16.5 target minutes. Output: [phase-0-data-validation.txt](evidence/phase-0-data-validation.txt). |
| Automated contract + data tests | `cd server && npm test` | **Pass:** build exit 0; 11 tests passed, 0 failed. Output: [phase-0-automated-tests.txt](evidence/phase-0-automated-tests.txt). |
| TypeScript build | `cd server && npm run build` | **Pass:** exit 0, no errors. Clears `dist`, compiles `server/src` to `dist/server/src` and shared contract to `dist/shared/protocol`. |
| Godot input map check | `godot --headless --path client --script ../tools/verify_input_map.gd` | **Pass:** 13 actions, 33 events loaded from `client/project.godot`. |
| Node protocol smoke (HTTP) | `cd server && npm run smoke` against port 3000 | **Pass:** health OK; missing subprotocol → 400; bad origin → 403; valid handshake and subprotocol; welcome with connection ID; 3 ping/pong round trips; clean close 1000. Output: [phase-0-server-smoke.txt](evidence/phase-0-server-smoke.txt). |
| Node TLS smoke (local) | Server on 8443 with `tools/dev-cert.sh`; smoke with `NODE_TLS_REJECT_UNAUTHORIZED=0` | **Pass:** all smoke checks over `https://localhost:8443` and `wss://localhost:8443/ws`. Local test only; not a production browser configuration. Output: [phase-0-tls-smoke.txt](evidence/phase-0-tls-smoke.txt). |
| Godot import | `/tmp/godot/Godot_v4.8-stable_linux.x86_64 --headless --path . --import` in `client/` | **Pass:** exit 0; fonts imported; pixel-font settings detected. |
| Godot Web export | `godot --headless --path . --export-release "Web" build/web/index.html` in `client/` | **Pass:** exit 0. Output ~31 MB, including 32,012,415-byte WASM. Generated HTML reports `GODOT_THREADS_ENABLED = false`. |
| **Browser connection (HTTPS → WSS)** | Chromium 158 in the cloud browser; page served from the Freebuff preview HTTPS URL; WSS same-origin `/ws` forwarded to Node port 3000 | **Pass (re-run after final changes, latest state 2026-12-21T00:58:57Z):** `CONNECTED` / `VERIFIED`, protocol 1, subprotocol `realmbreakers.v1`, tick 30 Hz, max party 4, five round trips confirmed. Screenshot from the first Phase 0 run: [phase-0-connection-proof.png](evidence/phase-0-connection-proof.png). Latest raw states: [phase-0-browser-connection.json](evidence/phase-0-browser-connection.json). Latest server log: [phase-0-browser-connection.log](evidence/phase-0-browser-connection.log). |
| Retry button reconnection | Clicked Retry in the letterboxed canvas (432 × 659 tab) | **Pass:** new connection ID, handshake, five round trips, verified again. |
| `R` key reconnection | Focused canvas, pressed `R` | **Pass:** new connection ID, handshake, five round trips, verified again. |
| Failure state | Loaded with `?ws=wss://127.0.0.1:9/ws` | **Pass:** `CONNECTION FAILED`, `Connection closed (code 1006)`, title updated, no crash. |
| Recovery | Returned to normal page origin | **Pass:** connected and verified again with a new connection ID. |
| Long-lived live link | Browser page left connected to the preview URL in the earlier Phase 0 run | **Pass:** reached 515 confirmed pongs over roughly 17 minutes without disconnect (observed before the final re-run; not repeated after it). |
| Narrow viewport scaling | 432 × 659 tab in the final run; 500 × 659 earlier | **Pass:** aspect kept and the game is letterboxed in the canvas. Earlier screenshot: [phase-0-connection-proof-narrow.png](evidence/phase-0-connection-proof-narrow.png). |
| Console check | Browser console during final run | No unexpected script errors. The console showed a 404 for a missing site icon and the expected WebSocket failure during the unreachable-endpoint test. |

### What was not tested in Phase 0

- Firefox, Edge and Safari, mobile browsers and touch input.
- Real gamepads in the browser and runtime input handling. The default actions are configured, but no gameplay reads them yet.
- Production domain, public certificate, proxy configuration, compression and CDN caching.
- Multiple simultaneous browser clients, rooms, prediction or reconnection grace (Phase 5).
- Production database, session cookies or persistence (Phase 7).

The test browser ran in a cloud environment. Reported RTT values (about 64–143 ms after warm-up in the final run, with one cold start around 700 ms) include the browser, preview proxy and test network. They are proof that round trips complete, not a server latency benchmark.

---

## 5. Outstanding by Design (Not Phase 0 Scope)

- Main menu, loading screen, settings, credits and all UI screens other than the proof panel.
- Character movement, camera, test level, runtime input handling, input remapping and the Settings UI. The default input actions are configured, but no gameplay reads them yet.
- Combat, stats runtime, abilities, buffs, HUD and combat arena.
- Five playable heroes and character selection.
- Bandit AI, Commander buff and civilian rescue runtime.
- Lobby, rooms, invite links, authoritative simulation, prediction/interpolation, revives and disconnect recovery.
- Mission 1 level scenes, waves, boss fight, music triggers and progression confirmations.
- Loot/inventory runtime, PostgreSQL persistence and browser saves.
- Production sprites, animations, environments, VFX, UI art and audio.
- Production hosting, TLS certificate, domain, deployment, monitoring and release report.

Reserved folders with `.gitkeep` are not features. They will be filled phase by phase with tested code.

---

## 6. Risks and Recommendations

| # | Risk | Likelihood / impact | Why it matters | Mitigation / recommendation | Phase |
| --- | --- | --- | --- | --- | --- |
| 1 | Solo/Multiplayer rule drift | Medium / High | Solo runs in GDScript, multiplayer runs in TypeScript. Different numbers or edge cases would make Solo and online play disagree. | Single canonical data source; shared rule-vector tests in both runtimes; every rule change updates both. Revisit routing Solo through the server if drift becomes expensive. | 2, 5, 10 |
| 2 | Server physics vs client level geometry | Medium / High | An authoritative platformer server must collide against exactly what players see. | Canonical level JSON under `shared/levels/`, exported from authored scenes, loaded by both client and server. Build and test this before adding many enemies. | 5, 6 |
| 3 | Production art volume and consistency | High / High | Five fully animated heroes, four enemy archetypes, a large boss, civilians, environment and VFX are the largest production workload. | Lock the style with one complete hero first. Keep sources in `art_src/`. Use placeholders only where clearly labelled. Do not start mass production without style review. | 8 |
| 4 | WebSocket/TCP latency and jitter | Medium / Medium | WebSocket is reliable/ordered TCP. Loss causes head-of-line delay. | 30 Hz sim, 20 Hz snapshots, local movement prediction, 100 ms interpolation, small messages. Measure real RTT/jitter in Phase 5/10. Keep transport abstract; consider WebRTC only if measurements justify it. | 5, 10 |
| 5 | Browser tab suspension | High / Medium | Hiding a tab pauses Godot; input and client timers stop. | Warn players to keep the tab visible. Server heartbeat + reconnect grace + resumable slots. Test tab switching and refresh in Phase 5. | 5, 10 |
| 6 | Safari and browser differences | Medium / High | Safari WebGL 2.0, audio unlock, gamepad mapping and IndexedDB behavior differ from Chromium. | Test early in Phase 1/5 and fully in Phase 10. Keep a single-threaded export and simple 2D effects. | 1, 5, 10 |
| 7 | Mission length and balance | Medium / Medium | A 15–20 minute mission is hard to tune blind; solo and 4-player pacing differ. | Section time targets are in data. Measure real runs in Phase 6 before final balance in Phase 10. Scale HP only, not damage. | 6, 10 |
| 8 | Boss readability and fairness | Medium / High | A 2× boss with AOE, charge, a temporary rage buff and bounded reinforcements can overwhelm the 640 × 360 screen. | Fixed telegraph rules, phase gating, poise/stagger window, charge wall-stagger, dedicated arena, at most 2 reinforcement uses (6 bandits) and a clear rage aura/tell. Test with all hero compositions. | 6, 10 |
| 9 | Server operations and persistence | Medium / High | Accounts, sessions, transactional inventory and database backups are easy to get subtly wrong. | Guest sessions with hashed tokens, server-side result commits, idempotency, migrations and backups. Keep multiplayer scope behind tested server authority. | 5, 7, 10 |
| 10 | Godot 4.8 recency | Low / Medium | 4.8 stable is very recent (released 2026-12-10). | Pin 4.8 stable in CI and docs. Do not upgrade mid-phase. Fall back to 4.7.2 only if a blocking Web export regression appears and is recorded. | All |
| 11 | Scope size (10 phases) | High / Medium | The full roadmap is a complete commercial-style game. | Respect phase gates, keep the vertical slice narrow, report honestly and avoid starting Phase N+1 work inside Phase N. | All |
| 12 | Data and code drift | Medium / Medium | Design numbers can change in docs without updating JSON or runtime logic. | `npm run validate:data` in CI; data files are canonical; docs state that data wins. | All |
| 13 | Shared TypeScript contract vs Godot codec drift | Medium / Medium | Godot cannot import TypeScript, so the wire format exists in TS and GDScript. | One TS contract with runtime parsers and tests, one protocol document, smoke and browser proof. At Phase 5, freeze exact fields and add client-side codec tests or generated metadata. | 5, 10 |

### Recommendations

1. **Approve the architecture and start Phase 1.** The highest-risk integration (browser Web export ↔ WSS ↔ Node server) already works with the selected versions.
2. **Use the existing `client/` project as the Phase 1 base.** Keep the Web export preset and `NetworkClient` foundations. Replace the proof main scene with the real loading/main-menu flow; keep the proof scene available for connection regression checks.
3. **Approve the dual solo/multiplayer rule paths or ask to route Solo through the server.** The default recommendation is local Solo for offline availability, with strict conformance tests.
4. **Confirm hero uniqueness default `false` for duplicates.** This resolves the wording difference between Phase 3 and Phase 10 without removing the configuration option.
5. **Keep production art, audio and deployment for their phases.** Do not delay Phase 1 for final art or hosting.
6. **Select the production hosting provider and domain in Phase 10, not now.** The design is portable across container hosts with WebSocket support and managed PostgreSQL.

---

## 7. Open Decisions for Approval

### 7.1 Game and architecture decisions

| # | Decision | Current proposal | Effect if changed |
| --- | --- | --- | --- |
| 1 | Working title | **Realmbreakers** | Branding only; file names and code avoid the title where practical. |
| 2 | Solo runtime | Local GDScript simulation + browser save | Would remove browser-only Solo and require a server connection if routed through Node instead. |
| 3 | Duplicate heroes in multiplayer | `allowDuplicateHeroes = false` (configurable) | If duplicates should be allowed by default, change the flag in `balance.json`; no screen rewrite needed. |
| 4 | Network rates | 30 Hz simulation, 30 Hz input, 20 Hz snapshots, 100 ms interpolation | Configurable; affects feel and bandwidth. |
| 5 | Deployment shape | Single-origin HTTPS/WSS reverse proxy + long-lived Node container + PostgreSQL | Provider may vary; keep one origin, WSS support and a private database. |
| 6 | Online account model | Guest session cookies first, optional linking later | Could add a required external login provider, but that adds friction and scope. |

### 7.2 External services, hosting and database decisions requiring approval

No external provider, domain or paid service is chosen or purchased in Phase 0. These decisions need approval before the listed phase.

| # | Decision | Current proposal | Approval needed before |
| --- | --- | --- | --- |
| E1 | Server hosting | Long-lived container or VM with WebSocket support. No serverless request/response functions for the 30 Hz simulation. | First shared online test (Phase 5); production choice in Phase 10 |
| E2 | Domain, reverse proxy and TLS | One public HTTPS/WSS origin behind Caddy or equivalent, using a publicly trusted certificate. | Any public playable URL |
| E3 | Static game delivery and CDN | Serve versioned Web export folders through the same reverse proxy with Brotli/gzip. Add a CDN only if testing shows a need. | Phase 10 performance pass |
| E4 | Database service | Managed PostgreSQL 16+ with automated backups and point-in-time recovery where available, in a region near the server. | Before Phase 7 persistence work |
| E5 | Accounts and identity provider | No external identity provider for v1. Guest accounts with secure cookies; optional linking later. | Before Phase 5/7 auth design is frozen |
| E6 | Extra services: email, payments, analytics, external log service | None for v1. Use stdout JSON logs and `/healthz` only. | Before any feature that needs one |

---

## 8. Phase 0 Gate

**Phase 0 is complete and awaiting approval. Phase 1 has not started.**

On approval, Phase 1 will start by replacing the proof main scene with the browser shell, loading screen, main menu, settings and a controllable placeholder character in a test level, using the existing single-threaded Web export and 640 × 360 pixel grid. The proof scene and its smoke checks remain as regression tools.

If any proposal in Section 7 should change, say so with the approval; otherwise the listed proposals become the baseline for Phase 1.
