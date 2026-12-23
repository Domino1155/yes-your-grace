# Project Structure

| Field | Value |
| --- | --- |
| Document version | 0.5 (Phase 2 completion) |
| Date | 2026-12-21 |
| Status | Phase 0, Phase 1 and Phase 2 implemented. Empty reserved folders contain `.gitkeep` until their phase starts. |

The repository is a monorepo: the Godot Web client, the Node.js/TypeScript server, shared data and network contracts, automated tests and documentation live together. Paths marked "Implemented" contain Phase 0, Phase 1 or Phase 2 code.

```text
.
├── README.md                         Project entry point and Phase 2 status
├── .gitignore
├── art_src/                          Editable art masters (Aseprite/LibreSprite). Never packed. (empty)
├── docs/
│   ├── NARRATIVE_BIBLE.md            Authoritative story reference for the full campaign
│   ├── GAME_DESIGN.md                Game rules, heroes, combat, enemies, Rusk boss, Mission 1, Mission 2
│   ├── NETWORK_PROTOCOL.md           Implemented protocol v1 (proof) and protocol v2 (multiplayer)
│   ├── TECHNICAL_ARCHITECTURE.md     Client/server architecture, persistence, deployment, risks
│   ├── ART_DIRECTION.md              Pixel-art style guide, boss scale, palette, asset pipeline
│   ├── DEVELOPMENT_ROADMAP.md        Phases 0–10, gates and approval rules
│   ├── PROJECT_STRUCTURE.md          This file
│   ├── PHASE_0_REPORT.md             Phase 0 implemented, tested, outstanding, risks, decisions
│   ├── PHASE_1_REPORT.md             Phase 1 implemented, tested, not tested, outstanding, decisions
│   ├── PHASE_2_REPORT.md             Phase 2 combat framework: implemented, tested, not covered, decisions
│   ├── PHASE_11_REPORT.md            Mission 2 Blackthorn Fortress: mission chain, enemies, hazards, boss, tests, limits
│   ├── PHASE_12_REPORT.md            Mission 1 replay rewards: medals, rank, profile records, weekly list, tests, limits
│   ├── PHASE_13_REPORT.md            Player feedback and automatic error reports: form, buttons, error capture, server routes, tests, limits
│   ├── PHASE_15_REPORT.md            Accounts, cloud saves and the database (2026-12-23): schema, routes, merge rules, backups, checks, limits
│   ├── PHASE_14_REPORT.md            Cross-browser smoke check (Chromium, Firefox, Edge) and sound check: WAV analysis, runtime audio state, limits
│   ├── adr/                          Architecture decision records (reserved)
│   └── evidence/                     Screenshots, browser results and automated check output
│                                     (phase-0-*, phase-1-* and phase-2-*)
├── shared/                           Read by server build, tests and (via copies) client
│   ├── package.json                  ESM marker for shared TypeScript contracts
│   ├── data/                         Implemented: canonical, validated game data
│   │   ├── balance.json              Party, revive, caps, tick rates, interpolation
│   │   ├── heroes.json               Five heroes and 10 abilities (dataVersion 0.2.0: Shield, Heal)
│   │   ├── enemies.json              Bandit and mercenary archetypes, Rusk and Kael Vorn boss configuration
│   │   ├── buffs.json                Six temporary buffs
│   │   ├── loot.json                 Containers and loot tables
│   │   ├── civilians.json            Civilian rescue type and reward table
│   │   ├── missions.json             Mission 1 and Mission 2 configuration (Mission 1 → Mission 2 → null)
│   │   └── training.json             Phase 2 combat arena: dummies, spawns and buff pedestals
│   ├── protocol/                     Implemented: shared TypeScript network contracts
│   │   ├── README.md
│   │   ├── v1.ts                     Protocol v1 constants, types and runtime parsers
│   │   └── index.ts                  Barrel export
│   ├── schema/                       Reserved: cross-language schema documentation
│   └── levels/                       Reserved: collision, markers, camera bounds (Phase 6)
├── tests/                            Implemented: automated Node tests (`npm test` in server/)
│   ├── protocol.test.mjs             Shared v1 contract validation tests
│   ├── data.test.mjs                 Data validation, heroes/abilities, training data, Mission 1 and Rusk alignment tests
│   ├── replay-rewards.test.mjs       Replay rewards (2026-12-23): medals, profile records, weekly list, protocol, HTTP route, online flow
│   ├── feedback-reports.test.mjs     Feedback and error reports (2026-12-23): FeedbackStore, /feedback, /error-report, /reports, CORS, rate limit
│   └── accounts-cloud.test.mjs       Accounts, cloud saves and the database (2026-12-23): accounts, sessions, sync merge, weekly/reports rows, backup/restore, legacy import (SQLite and PostgreSQL)
├── server/                           Node.js 24 + TypeScript authoritative server (Phase 0)
│   ├── package.json, package-lock.json, tsconfig.json
│   ├── .env.example
│   ├── scripts/
│   │   ├── clean-dist.mjs            Implemented: clear build output before tsc
│   │   └── smoke.mjs                 Implemented: protocol/origin/subprotocol smoke test
│   ├── migrations/                   Reserved: forward-only PostgreSQL migrations (Phase 7; not used yet — tables are created in src/db/schema.ts)
│   ├── src/
│   │   ├── index.ts                  Implemented: HTTP + WS bootstrap, /healthz
│   │   ├── config.ts                 Implemented: environment validation
│   │   ├── logger.ts                 Implemented: JSON line logger
│   │   ├── data/
│   │   │   ├── schemas.ts            Implemented: Zod data schemas (incl. training and kind-specific ability fields)
│   │   │   ├── loader.ts             Implemented: loader + cross-reference checks (incl. training data)
│   │   │   └── ...
│   │   ├── scripts/validateData.ts   Implemented: npm run validate:data
│   │   ├── scripts/backup.ts         Implemented 2026-12-23: npm run backup (JSON dump of every table)
│   │   ├── scripts/restore.ts        Implemented 2026-12-23: npm run restore -- <file> (.json dump or .db snapshot)
│   │   ├── db/
│   │   │   ├── schema.ts             Implemented 2026-12-23: six tables in portable SQL, schema version 1
│   │   │   ├── db.ts                 Implemented 2026-12-23: PostgreSQL (DATABASE_URL) or SQLite (DATABASE_PATH) driver, ?→$n placeholders, transactions
│   │   │   ├── backup.ts             Implemented 2026-12-23: JSON dump/restore, SQLite VACUUM INTO snapshots, BackupService timer and retention
│   │   │   └── importLegacy.ts       Implemented 2026-12-23: one-time import of profiles.json / weekly_best.json / feedback.json (renamed *.migrated)
│   │   ├── http/staticServer.ts      Implemented: safe static build server (also serves the Phase 1 game)
│   │   ├── http/leaderboardApi.ts    Implemented 2026-12-23: GET/POST/OPTIONS /leaderboard/weekly (weekly best-time list)
│   │   ├── http/feedbackApi.ts       Implemented 2026-12-23: POST /feedback, POST /error-report, GET /reports?key= (CORS, rate limit)
│   │   ├── http/accountApi.ts        Implemented 2026-12-23: POST /auth/register, /auth/login, /auth/logout, GET /auth/me, POST /profile/sync (Bearer token, rate limit)
│   │   ├── net/ConnectionHub.ts      Implemented: upgrade checks (v1/v2), handshake, rate limit, ping/pong, resume
│   │   ├── lobby/RoomManager.ts      Implemented Phase 5: rooms, codes, host, ready state, mission launch, retry, results, grace, resume
│   │   ├── sim/                      Implemented Phase 5: authoritative mission simulation (mission.ts, combat.ts, ai.ts, civilians.ts)
│   │   │   └── medals.ts             Implemented 2026-12-23: medal and rank rules (mirror of client medal_rules.gd)
│   │   └── persistence/              Implemented Phase 7, database rows since 2026-12-23
│   │       ├── ProfileStore.ts       Implemented: profiles table, queued writes, cloud sync + mergeProfiles
│   │       ├── AccountStore.ts       Implemented 2026-12-23: accounts (scrypt) and sessions (SHA-256 token hash, 30 days)
│   │       ├── WeeklyBestStore.ts    Implemented 2026-12-23: weekly best-time list (ISO week UTC, top 10, prune old weeks; weekly_bests table)
│   │       └── FeedbackStore.ts      Implemented 2026-12-23: player feedback and error reports (reports table, max 500, cleaned and clamped)
│   └── dist/                         Generated: dist/server/src + dist/shared/protocol (ignored)
├── client/                           Godot 4.8 project (Compatibility, single-thread Web)
│   ├── project.godot                 Implemented: main scene app.tscn, Settings autoload, pixel display, 11 input actions
│   ├── export_presets.cfg            Implemented: single-threaded Web export preset, includes data/*.json
│   ├── scenes/
│   │   ├── app.tscn                  Implemented: main scene (App root, src/app.gd)
│   │   ├── mission/test_level.tscn   Implemented: placeholder test level (Phase 1, preserved)
│   │   ├── mission/combat_arena.tscn Implemented Phase 2: combat test arena (Node2D root, src/arena/arena.gd)
│   │   ├── proof/connection_proof.tscn  Phase 0 proof scene (unchanged)
│   │   ├── lobby/                    Reserved: lobby scenes (Phase 5)
│   │   ├── menu/                     Reserved: menu scene files (screens currently build their nodes in script)
│   │   └── selection/                Reserved: selection scene files (Phase 3)
│   ├── src/
│   │   ├── app.gd                    Implemented: screen manager, state publish, browser bridge hook
│   │   ├── autoload/settings.gd      Implemented: settings, bindings, runtime InputMap, audio buses, localStorage/ConfigFile
│   │   ├── autoload/account.gd       Implemented 2026-12-23: Account autoload — session storage, guest backup, register/sign in/out, auto cloud save, debug commands
│   │   ├── autoload/touch.gd         Implemented 2026-12-23: Touch autoload — phone/tablet detection, rotate/computer gates, touch aim (aim_for: heal area on allies, volley/ice blast on the enemy group, shield on the hurt ally, nearest enemy in front for attacks)
│   │   ├── core/touch_controls.gd    Implemented 2026-12-23: touch overlay — movement stick and buttons (ATTACK, JUMP, ABILITY, DASH, BLOCK, REVIVE, USE, POTION)
│   │   ├── core/
│   │   │   ├── ui_kit.gd             Implemented: pixel UI kit and drawing helpers
│   │   │   ├── medal_rules.gd        Implemented 2026-12-23: medal tiers, points, ranks (mirror of server sim/medals.ts)
│   │   │   ├── hero_puppet.gd        Implemented: procedural placeholder hero puppets
│   │   │   ├── web_bridge.gd         Implemented: window.__realmbreakers bridge, event queue, browser error capture (drain_errors)
│   │   │   ├── feedback_client.gd    Implemented 2026-12-23: feedback / error payloads, cleaning, dedupe, server URL, device facts
│   │   │   └── account_client.gd     Implemented 2026-12-23: AccountClient — name/password rules, auth/sync payloads, answer parsing, messages, storage keys
│   │   ├── data/hero_data.gd         Implemented: loader for res://data/heroes.json, balance.json, buffs.json, training.json
│   │   ├── combat/                   Implemented Phase 2: pure-logic combat framework (no scene nodes)
│   │   │   ├── combat_rules.gd       Rules from balance.json (crit, caps, immunity, potion, revive)
│   │   │   ├── combat_stats.gd       Configurable stats and derived values
│   │   │   ├── combat_resolver.gd    Damage formula (crit, defence, damage reduction, minimum)
│   │   │   ├── status_set.gd         Buffs (no stacking), slows, freeze + immunity, stun, shield, blocking, DoT
│   │   │   ├── combat_projectile.gd  Projectile data
│   │   │   ├── combatant.gd          One fighter built from data: health, mana, cooldowns, buffs, knockback, downed/dead
│   │   │   └── combat_engine.gd      Combat world: casts, areas, projectiles, events, all ability kinds
│   │   ├── arena/                    Implemented Phase 2: combat testing arena (presentation and input)
│   │   │   ├── arena.gd              Orchestrator: engine, dummies, pedestals, potions, pause, reset, debug state
│   │   │   ├── arena_hero.gd         CharacterBody2D input controller (mouse-cursor aim, latched press edges)
│   │   │   ├── arena_world.gd        Floor, pillars, pedestals, dummies, ice, shields, HP bars
│   │   │   ├── arena_fx.gd           Reticle, aim/area preview, hero puppet, projectiles, areas, numbers, buff orbs
│   │   │   └── arena_hud.gd          HUD: HP, mana, shield, buff rows, status flags, ability slots, cooldowns, potion count, overlays
│   │   ├── ui/
│   │   │   ├── screen_base.gd        Implemented: shared screen base (backdrop, chrome, focus, button rects)
│   │   │   ├── pixel_hall_backdrop.gd  Implemented: torchlit hall backdrop
│   │   │   ├── loading_screen.gd     Implemented: loading bar screen
│   │   │   ├── main_menu.gd          Implemented: Play Solo, Multiplayer, Settings, Credits
│   │   │   ├── character_select.gd   Implemented: five-hero selection screen
│   │   │   ├── hero_card.gd          Implemented: hero card widget
│   │   │   ├── multiplayer_menu.gd   Implemented Phase 5: display name, Create Party, Join Party (room code), Back
│   │   ├── lobby_screen.gd       Implemented Phase 5: party lobby, heroes, ready, start, invite URL, copy, leave
│   │   │   ├── settings_menu.gd      Implemented: audio, display, keybinds, controller, reset, back
│   │   │   ├── credits_screen.gd     Implemented: credits screen
│   │   │   ├── feedback_screen.gd    Implemented 2026-12-23: SEND FEEDBACK form (main-menu screen and in-game overlay)
│   │   │   └── account_screen.gd     Implemented 2026-12-23: Account screen (sign in, create account, cloud state, save now, sign out)
│   │   ├── gameplay/
│   │   │   ├── placeholder_hero.gd   Implemented: placeholder Knight movement and state
│   │   │   ├── camera_rig.gd         Implemented: side-scrolling camera rig (bounds, zoom, targets)
│   │   │   ├── test_level.gd         Implemented: test level geometry, rules, HUD wiring, pause
│   │   │   ├── test_backdrop.gd      Implemented: parallax sunset backdrop
│   │   │   └── test_hud.gd           Implemented: placeholder HUD and pause overlay
│   │   ├── proof/connection_proof.gd Phase 0 proof script (unchanged)
│   │   ├── audio/                    Reserved: music/SFX managers (Phase 9)
│   │   ├── net/net.gd                Implemented Phase 5: Net autoload (v2 WebSocket, snapshot buffer, input stream, resume, reconnect); 2026-12-23 press_ability_at sends the touch aim with the ability press edge
│   │   └── mission/                  Implemented Phase 5: mp_mission.gd, mp_world.gd, mp_fx.gd (multiplayer mission); mission.gd / mission_world.gd (solo)
│   ├── assets/
│   │   ├── fonts/silkscreen/         Implemented: OFL Silkscreen font + OFL.txt
│   │   ├── sprites/                  Reserved: production pixel art (Phase 8)
│   │   ├── audio/                    Reserved: music/SFX (Phase 9)
│   │   └── themes/                   Reserved: Godot theme resources
│   ├── data/                         Generated copy of shared/data (gitignored; run tools/sync_client_data.mjs)
│   ├── build/web/                    Generated Web export (ignored)
│   └── .godot/                       Generated import cache (ignored)
└── tools/
    ├── dev-cert.sh                   Implemented: local self-signed certificate helper
    ├── apply_input_map.gd            Implemented: writes the 11 Phase 1 input actions to project.godot
    ├── verify_input_map.gd           Implemented: checks the 11 Phase 1 actions and defaults
    ├── test_combat.gd                Implemented Phase 2: headless combat framework tests (885 checks)
    ├── test_replay_rewards.gd        Implemented 2026-12-23: headless replay rewards tests (214 checks: rules, profile, Mission 1 scene)
    ├── test_feedback.gd              Implemented 2026-12-23: headless feedback tests (201 checks: FeedbackClient, form, menu, pause menu, mission)
    ├── test_accounts.gd              Implemented 2026-12-23: headless account tests (175 checks offline; 179 with --server= against a live server)
    └── sync_client_data.mjs          Implemented: copies shared/data/*.json to client/data/
```

## Folder Rules

1. **`shared/data/` is canonical for gameplay numbers, and `docs/NARRATIVE_BIBLE.md` is canonical for story.** Never hand-edit generated copies in `client/data/`. Update data, run `npm run validate:data`, `npm test`, then `node tools/sync_client_data.mjs` before exporting. Story, mission, boss and dialogue work must follow the Narrative Bible. Do not add later-mission content before approval.
2. **`shared/protocol/` is canonical for the network contract.** The server build imports the shared TypeScript contract directly. Any wire change updates the contract, the server, the Godot constants, the automated tests and `docs/NETWORK_PROTOCOL.md` together.
3. **`server/` owns multiplayer truth and persistence.** Lobby, simulation and persistence code must not import client scripts. It reads shared data and its own modules. Database access lives in `server/src/db/` (driver, schema, backups, legacy import); stores in `server/src/persistence/` read and write the tables. `server/migrations/` is reserved and not used: schema changes are forwarded in `server/src/db/schema.ts`.
4. **`client/` owns presentation and Solo.** Gameplay scene scripts call `LocalSession` or `RemoteSession` through one interface. Render, HUD and audio never compute authoritative multiplayer outcomes. Phase 1 gameplay does not use that boundary yet. In Phase 2 the combat core (`client/src/combat/`) is pure logic with no scene nodes, so a session can wrap it; the arena calls `CombatEngine` directly as a client-side test harness and does not use the session boundary yet.
5. **`tests/` holds cross-cutting automated tests.** Phase 0 tests build the server and shared contract first, then validate both through `cd server && npm test`. Protocol integration smoke tests stay in `server/scripts/smoke.mjs` because they need a running server.
6. **`art_src/` stays outside `client/`.** Godot packs everything under `client/`; editable masters and unused frames must not increase the Web download.
7. **Reserved folders are placeholders only.** A folder or `.gitkeep` is not a feature. Each phase adds tested code and updates its docs.
8. **Generated output is ignored.** `server/node_modules`, `server/dist`, `client/.godot`, `client/build`, `client/data` and local certificates are not committed.
9. **All art so far is placeholder.** Procedural drawings live in scripts (`pixel_hall_backdrop.gd`, `hero_puppet.gd`, `placeholder_hero.gd`, `test_backdrop.gd`, `arena_world.gd`, `arena_fx.gd`, `arena_hud.gd`); production sprites arrive in Phase 8.
10. **Combat rules and values live in data.** `client/src/combat/` must not contain hero, enemy or boss numbers. New heroes, enemies, bosses, abilities and buffs are added in `shared/data/`, validated by the server schema and covered by `tools/test_combat.gd`. Training-only values belong in `training.json`.

## Naming Conventions

- Files and folders: lowercase `snake_case` for game data, assets and Godot scripts; `PascalCase` for TypeScript classes; `camelCase` for TypeScript values.
- Godot nodes: `PascalCase`. Scene files: `snake_case.tscn`. Input actions: logical lowercase `snake_case` (`move_left`, `primary_attack`, `use_potion`).
- IDs in data: lowercase `snake_case` (`rusk`, `fireball`, `mission_1_bandit_territory`).
- Protocol messages: lowercase dotted names (`lobby.join`, `mission.confirm_next`); network type names in TypeScript use the same strings.
- Environment variables: `UPPER_SNAKE_CASE`.
