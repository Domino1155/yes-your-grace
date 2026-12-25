# Realmbreakers — Development Roadmap

| Field | Value |
| --- | --- |
| Document version | 1.6 (cross-browser and sound check) |
| Date | 2026-12-23 |
| Current phase | **Phase 10 — released for approval (1.0.0)**; Mission 2 content drop delivered for review (2026-12-23, see [PHASE_11_REPORT.md](PHASE_11_REPORT.md)); Mission 1 replay rewards delivered for review (2026-12-23, see [PHASE_12_REPORT.md](PHASE_12_REPORT.md)); player feedback and error reports delivered for review (2026-12-23, see [PHASE_13_REPORT.md](PHASE_13_REPORT.md)); cross-browser and sound check done (2026-12-23, see [PHASE_14_REPORT.md](PHASE_14_REPORT.md)); Mission 3 content drop delivered for review (2026-12-24, see [PHASE_17_REPORT.md](PHASE_17_REPORT.md)); Mission 4 content drop delivered for review (2026-12-25, see [PHASE_18_REPORT.md](PHASE_18_REPORT.md)) |
| Next phase | Not started (waits for review) |
| Related documents | [Narrative Bible](NARRATIVE_BIBLE.md), [Game Design Document](GAME_DESIGN.md), [Network Protocol](NETWORK_PROTOCOL.md), [Technical Architecture](TECHNICAL_ARCHITECTURE.md), [Art Direction](ART_DIRECTION.md), [Phase 0 Report](PHASE_0_REPORT.md), [Phase 1 Report](PHASE_1_REPORT.md), [Phase 2 Report](PHASE_2_REPORT.md), [Phase 3 Report](PHASE_3_REPORT.md), [Phase 4 Report](PHASE_4_REPORT.md), [Phase 5 Report](PHASE_5_REPORT.md), [Phase 6 Report](PHASE_6_REPORT.md), [Phase 7 Report](PHASE_7_REPORT.md) |

This document is the controlled phase plan for the master roadmap. Work does not begin on a phase until the previous phase is approved. Each phase ends with a report of implemented, tested and outstanding items. Phase completion means the named browser/gameplay checks were actually run, not that files exist.

## Status Board

| Phase | Name | Status | Gate |
| --- | --- | --- | --- |
| 0 | Design, architecture and technical foundation | **Complete** | [Phase 0 Report](PHASE_0_REPORT.md) |
| 1 | Browser foundation, main menu, basic gameplay | **Complete — accepted** (Phase 2 was approved to start) | [Phase 1 Report](PHASE_1_REPORT.md) |
| 2 | Combat, statistics and ability framework | **Complete — accepted** (Phase 3 was approved to start) | [Phase 2 Report](PHASE_2_REPORT.md) |
| 3 | Five heroes and character selection | **Complete — accepted** (Phase 4 was approved to start) | [Phase 3 Report](PHASE_3_REPORT.md) |
| 4 | Bandit enemies and civilian rescue | **Complete — pending approval** | [Phase 4 Report](PHASE_4_REPORT.md) |
| 5 | Online multiplayer and co-op | **Complete — pending approval** | [Phase 5 Report](PHASE_5_REPORT.md) |
| 6 | Mission 1, level design and Rusk, the Bandit Captain | **Complete — accepted** (Phase 7 was approved to start) | [Phase 6 Report](PHASE_6_REPORT.md) |
| 7 | Loot, potions, buffs and progression | **Complete — pending approval** | [Phase 7 Report](PHASE_7_REPORT.md) |
| 8 | Pixel art production and animation pipeline | **Complete — pending approval** | [Phase 8 Report](PHASE_8_REPORT.md) |
| 9 | UI, audio and presentation polish | **Complete — pending approval** | [Phase 9 Report](PHASE_9_REPORT.md) |
| 10 | Balancing, testing, optimisation and deployment | **Delivered for approval** (1.0.0) | [Phase 10 Report](PHASE_10_REPORT.md) |
| M2 | Mission 2 — Blackthorn Fortress (content drop) | **Complete — pending approval** | [Mission 2 Report](PHASE_11_REPORT.md) |
| M3 | Mission 3 — The Forgotten Graveyard (content drop) | **Complete — pending approval** | [Mission 3 Report](PHASE_17_REPORT.md) |
| M4 | Mission 4 — The Temple of Mirrors (content drop) | **Complete — pending approval** | [Mission 4 Report](PHASE_18_REPORT.md) |
| R1 | Mission 1 replay rewards — medals, rank, best times, weekly list (content drop) | **Complete — pending approval** | [Replay Rewards Report](PHASE_12_REPORT.md) |
| FB | Player feedback button and automatic error reports (content drop) | **Complete — pending approval** | [Feedback and Error Reports Report](PHASE_13_REPORT.md) |
| XB | Cross-browser smoke check (Chromium, Firefox, Edge) and sound check (QA check) | **Complete — pending approval** | [Cross-Browser and Sound Report](PHASE_14_REPORT.md) |

## Rules for Every Phase

1. Inspect the existing project before changing it. Preserve working code. Do not rewrite systems without a reason.
2. Keep the modular architecture, configurable data and the `LocalSession` / `RemoteSession` boundary.
3. Never compromise the authoritative multiplayer design for convenience.
4. Do not use C#, 3D gameplay, ENet, raw UDP/TCP or any browser-incompatible feature.
5. Test actual gameplay in the browser build where the phase delivers browser gameplay; desktop builds are for speed only.
6. Fix errors before moving on. Do not skip a listed feature. Do not call placeholder functionality complete.
7. Keep the docs and data in sync with the code. Report implemented, tested and outstanding items at every gate.
8. Do not begin the next phase without explicit user approval.

---

## Phase 0 — Design, Architecture and Technical Foundation

**Status: complete (accepted; Phase 1 work was approved and completed afterwards).**

Delivered:

- Narrative Bible, Game Design Document, Network Protocol, Technical Architecture, Art Direction guide, project structure, multiplayer architecture, browser deployment strategy, roadmap and Phase 0 report.
- Canonical data frameworks for balance, five heroes and 11 abilities, five bandit enemies including Rusk the boss, six buffs, four loot containers and tables, one civilian type and reward table, and Mission 1 progression.
- Zod validation plus cross-reference checks for all data.
- Shared TypeScript protocol contracts in `shared/protocol/` with runtime parsers, compiled into the server build and covered by automated tests in `tests/` (11 passing).
- Godot 4.8 project with single-threaded Web export preset, pixel rendering settings, 13 default input actions for keyboard/mouse/controller, and a pixel-styled connection proof screen.
- Node.js 24 TypeScript server with `/healthz`, static build serving, a versioned WebSocket endpoint with origin/subprotocol/rate checks, handshake and ping/pong.
- Tested browser → WSS → Node connection over HTTPS in Chromium, including failure and reconnect behavior.
- Risks, recommendations, external-service decisions and open decisions for approval.

Gate: user approval of Phase 0 and the Phase 1 start. See the [Phase 0 Report](PHASE_0_REPORT.md).

---

## Phase 1 — Browser Foundation, Main Menu and Basic Gameplay

**Status: complete, accepted (Phase 2 work was approved and completed afterwards).**

**Objective:** a browser-playable Godot prototype with a real loading flow, main menu and controllable placeholder character.

Deliverables and acceptance checks:

- Working Godot HTML5 project, Web export preset and a build that can be served from a URL with no install.
- Custom loading screen with progress where available.
- Pixel-art main menu with game title, Play Solo, Multiplayer, Settings and Credits.
  - Play Solo opens character selection. Multiplayer opens a prepared screen structure that will become the lobby in Phase 5.
  - Settings contain master, music and SFX volume, fullscreen toggle, keybind configuration and applicable graphics options.
- Temporary placeholder character with left/right movement, variable-height jump, gravity, ground and platform collision, facing direction and responsive control.
- Side-scrolling camera with smooth follow, limits/bounds and a structure ready for future multiplayer camera targets.
- Test level with ground, platforms, obstacles, layered background and camera scrolling.
- Configurable input for keyboard, mouse and controllers; keyboard and controller work in the browser.
- Export and test the actual browser build, not just the editor run.

Delivered (details and evidence in the [Phase 1 Report](PHASE_1_REPORT.md)):

- Exported single-threaded Web build served by the Phase 0 server and tested in Chromium: loading screen, main menu, multiplayer menu, settings, credits, character selection, test level and pause overlay.
- Settings with local persistence (`localStorage` on web): master/music/SFX volume, fullscreen, camera zoom 1.0–2.0, 11 remappable keyboard/mouse bindings with swap-on-conflict and reset, controller on/off and stick deadzone.
- Placeholder hero with responsive run, variable-height jump, coyote time, jump buffer, crouch, aim up, drop-through one-way decks, ground/platform collision and respawn on pit falls.
- Side-scrolling camera with smoothing, look-ahead, hard bounds, configurable zoom and a multi-target list structure.
- Test level with ground, pit, platforms, terrace, barricades, crate, barrel, one-way decks, braziers and a layered parallax background.
- Browser evidence: screenshots, `phase-1-browser-results.json` and `phase-1-automated.txt`; Phase 0 proof and its 11 tests remain intact.

Gate: browser build loads, menu works, character moves/jumps on ground and platforms, camera works, settings persist, and the report lists tested vs outstanding items. **All gate checks passed in the exported browser build** (see the [Phase 1 Report](PHASE_1_REPORT.md)).

---

## Phase 2 — Combat, Character Statistics and Ability Framework

**Status: complete — accepted as the gate for Phase 3. See the [Phase 2 Report](PHASE_2_REPORT.md).**

**Objective:** the reusable combat and ability foundation used by every later hero and enemy.

Deliverables and acceptance checks:

- Statistics: maximum/current HP, damage, maximum/current mana, move speed, attack speed, defence, crit chance where appropriate.
- Health: damage, healing, HP clamp, downed at zero, visible damage numbers and hit reactions.
- Mana and cooldowns: configurable costs, regeneration over time, per-hero regeneration differences, abilities blocked without enough mana, every ability on a cooldown (blocked while the cooldown is running, cooldown shown on the HUD).
- Combat: melee, ranged, projectiles, area effects, hit detection, knockback, critical hits, damage over time, enemy death and damage reactions.
- Aiming and ability targeting (core gameplay update, 2026-12-21): mouse-cursor aiming sets the attack direction and the hero's facing while the hero can still move left/right, crouch and jump. Left click attacks toward the cursor; right click uses the hero's ability at the cursor area, clamped to the ability's range. `W` Aim Up is removed from new gameplay and `aim_up` is no longer used by the combat arena. (Kept in the input map only so the preserved Phase 1 test level still works; see the Phase 2 Report §4.4.)
- Ability framework supports direct damage, area damage, area (AOE) ally healing, shields on self or an ally, damage reduction, attack-speed buffs, movement-speed buffs, crowd control, freezing and blocking.
- Every ability has mana cost, cooldown, duration, range, damage or healing, animation and VFX hooks.
- Configurable buff system and a HUD with HP, mana, ability icon and cooldown, and potion count.
- A combat arena proving these systems with real gameplay.

Gate: all listed combat/ability features demonstrated in the combat arena; no skipped system is marked complete.

Delivered (details, numbers and evidence in the [Phase 2 Report](PHASE_2_REPORT.md)):

- Pure-logic combat core in `client/src/combat/` (rules, stats, damage resolver, status set, projectile, combatant, engine). No hero or enemy values inside; all numbers come from `shared/data/`.
- Statistics, health (damage, heal, HP clamp, downed/revive, damage numbers, hit reactions, damage reduction, temporary bonus HP) and mana (costs, regeneration, block without mana).
- Combat: melee arcs, projectiles with splash, area barrage with ticks, hitboxes and hurtboxes, knockback, critical hits, damage over time, enemy death and respawn.
- Ability framework covering direct damage, AOE damage, healing, shields, damage reduction, attack speed and move speed buffs, crowd control, freezing and blocking; every ability carries name, description, mana cost, cooldown, duration, range, amount, targeting, animation and VFX names.
- Buff framework: configurable modifiers and durations, activation and expiry events, HUD and world indicators, full stat restoration on expiry, no stacking (refresh only).
- HUD with HP, mana, shield, buff list, status flags, two ability slots with icons and cooldown overlays, and a potion count placeholder.
- Combat arena on the main menu: sparring and training dummies, six buff pedestals, potions, pause, reset, downed and revive.
- Data: `heroes.json` updated (Shield and Heal, 10 abilities), new `training.json`; server schema, loader and tests updated.
- Verified: 885 headless combat checks, 13 server/data tests, data validation, input map check, and browser runs of every hero in the arena plus the Phase 1 regression. Not covered in the browser (mana block, cast interrupts, blocking kind, boss slow rule, three pedestal buffs, splash and DoT) is covered by the headless suite. Controller right-stick aiming is outstanding.

Gate result: **all gate checks passed in the exported browser build** (see the [Phase 2 Report](PHASE_2_REPORT.md)).

---

## Phase 3 — Five Playable Heroes and Character Selection

**Status: complete — accepted (Phase 4 work was approved and completed afterwards). See the [Phase 3 Report](PHASE_3_REPORT.md) for implemented, tested and outstanding items.**

**Objective:** all five heroes with their exact roles, abilities and a polished data-driven selection screen.

Deliverables and acceptance checks:

- **Archer:** long range, low HP, high fast ranged damage; **Volley** (right click) area arrow barrage at the cursor (clamped to range).
- **Templar:** sword melee, high HP; **Shield** (right click on himself or an ally) grants a temporary shield that absorbs damage. Replaces Shield Block (removed 2026-12-21).
- **Berserker:** dual axes, high HP and melee damage; **Enrage** (right click, self-buff) temporarily raises attack speed and damage with distinct VFX.
- **Healer:** moderate HP and lower direct damage; Radiant Bolt (left click) damages enemies only and never heals allies; **Heal** (right click) restores HP to allies in an area (AOE) at the cursor. Replaces single-target Healing and Shield Bubble (removed 2026-12-21).
- **Mage:** fireball primary toward the cursor; **Ice Blast** (right click) freezes enemies in an area at the cursor so they cannot move/attack, with freeze immunity to prevent infinite freezing.
- All heroes fight with left click aimed at the mouse cursor and have one right-click ability on a cooldown. Hero abilities follow the 2026-12-21 rules in [Game Design §3.2 and §4](GAME_DESIGN.md#3-controls); older prompts that name Shield Block, Shield Bubble, Healing or teammate selection are superseded.
- Attractive pixel-art character selection inspired by the approved concept: all five heroes, unique animated preview/showcase, hover highlight, role, stats, primary attack, ability and description, clear selected state, Start.
- Start loads Mission 1 and spawns one player in solo.
- Duplicate heroes are configurable; production default is `false` per the Phase 10 uniqueness rule. Server-side enforcement arrives with multiplayer in Phase 5.
- Hero data is configurable so more heroes can be added without rewriting selection.
- Test all five heroes and every ability, including freeze immunity, cooldown gating, cursor aiming and the Healer's AOE Heal and Templar's Shield.

Gate: all five heroes playable and tested, selection flow works from menu to Mission 1.

Gate result: **passed in the exported browser build** — 1082 Phase 3 headless checks, 885 Phase 2 combat regression checks, 13 server tests, data validation, and browser runs of all five heroes in Mission 1 (see the [Phase 3 Report](PHASE_3_REPORT.md)). Phase 4 was approved to start and is now complete.

---

## Phase 4 — Bandit Enemies and Civilian Rescue System

**Status: complete — pending approval (2026-12-21). See the [Phase 4 Report](PHASE_4_REPORT.md) for implemented, tested and outstanding items.**

**Objective:** the first enemy faction and the complete rope-cut rescue loop.

Deliverables and acceptance checks:

- **Bandit Swordsman:** approaches and fights in melee; moderate HP/damage.
- **Bandit Archer:** keeps distance, fires arrows and repositions when players get close.
- **Bandit Brute:** high HP, slow, heavy melee and a powerful ground slam.
- **Bandit Commander:** stronger than regular bandits, advanced attacks and a temporary combat buff for nearby bandits.
- AI supports patrol, detection, pursuit, attack, reposition, special abilities, damage reactions and death animations. Enemy configurations are reusable data.
- Civilian rescue: captured civilians appear tied up; attacks damage **only the rope**, never the civilian; breaking the rope plays the rescue animation; the freed civilian shows an interaction indicator; walking close and interacting grants one reward.
- Rewards are data-driven: one health potion, temporary damage, movement speed, attack speed or damage reduction buffs (the data also includes bonus health and mana regeneration).
- Each civilian can be freed and claimed once. The reward belongs to the interacting player. State and reward synchronise in multiplayer. The system supports more civilian types and reward tables.
- Test rope-only damage, claim-once, reward ownership and all reward outcomes.

Gate: four archetypes function with the listed AI; rescue loop works at least solo, with multiplayer synchronization verified in Phase 5 as part of integration.

Gate result: **passed in the exported browser build (solo)** — 833 Phase 4 headless checks, 1082 Phase 3 regression checks, 885 combat regression checks, 13 server tests, data validation, and a real-input browser run of Mission 1 through all four waves and all four rescues (see the [Phase 4 Report](PHASE_4_REPORT.md)). Multiplayer synchronisation of rescue state and rewards is prepared (events, snapshot, remote state) and is integrated with the authoritative server in Phase 5. No Phase 5 work has started.

---

## Phase 5 — Online Multiplayer and Cooperative Gameplay

**Status: complete — pending approval (2026-12-21). See the [Phase 5 Report](PHASE_5_REPORT.md) for implemented, tested and outstanding items.**

**Objective:** browser-based 1–4 player co-op through the authoritative server.

Deliverables and acceptance checks:

- Multiplayer menu: Create Party, Join Party, room-code entry and Back.
- Create Party: creator is host; server generates a unique room code; shareable invite URL/code. Maximum four players.
- Join by invitation URL or room code.
- Lobby: all players, names, selected heroes, ready state, host marker and connection state. Each player selects/changes heroes before start. Host starts only when the party is ready.
- Server-authoritative synchronisation of movement, facing, animation cues, attacks, abilities, HP, mana, buffs, enemy state and attacks, damage, deaths, loot, civilian rescues, inventory and mission progress.
- Server validation of movement, damage, mana, cooldowns, healing, shields, enemy deaths, loot, civilian rewards, potions, revives and mission completion.
- Prediction and interpolation as specified in the Technical Architecture. Clients never decide authoritative damage or loot.
- **Downed state:** zero HP stops normal movement and attacks, shows the downed hero and a downed indicator.
- **Normal revive:** teammate holds Revive for 10 uninterrupted seconds; reviver cannot move or attack; progress indicator shown; damage to the reviver interrupts; downed player cannot act; completion restores the configured HP percentage (35% baseline).
- **Potion revive:** using a potion on a nearby downed teammate instantly revives them, consumes one potion from the reviver and restores the configured percentage.
- **Mission failure:** all active connected players downed ends the mission with Mission Failed, Retry Mission and Return to Main Menu.
- **Disconnects:** handle player loss, host loss, interruptions and reconnection without invalid mission state, as specified in the architecture.
- Test separate browser sessions with 1, 2, 3 and 4 players. Multiplayer is not complete until separate browser clients join the same room and play together.

Gate: real multi-client browser sessions pass the party, mission, revive, fail/retry and disconnect checks; server authority is verified.

Gate result: **passed in the exported browser build** — 48 server tests (protocol v2, rules, simulation, rooms, real WebSocket sessions), 833 Phase 4 checks, 1082 Phase 3 checks, 885 combat checks, data validation, and multi-client browser sessions on the final build: a 2-player session cleared the whole mission (Mission Complete), a 3-player session verified movement, abilities and retry after the stale-input-stream fix, and a 4-player session verified the lobby rules, abilities, normal and potion revive, Mission Failed, reload resume, netDrop reconnect, non-host retry and host migration. Not observed in the browser: supply box opened by hold-Interact (opened by attack; server test covers hold-Interact), the 4-player session on the final build and revive on the final build (see the [Phase 5 Report](PHASE_5_REPORT.md) §7.1). No Phase 6 work has started.

---

## Phase 6 — Mission 1, Level Design and Rusk, the Bandit Captain

**Status: complete — accepted; Phase 7 started on this baseline (2026-12-22). See the [Phase 6 Report](PHASE_6_REPORT.md) for implemented, tested and outstanding items.**

**Objective:** the complete 15–20 minute Mission 1 ending with a cinematic, two-phase fight against Rusk, the Bandit Captain. Follow the [Narrative Bible](NARRATIVE_BIBLE.md) for Mission 1 story and dialogue.

Deliverables and acceptance checks:

- **The King's Summons:** short opening scene in the royal castle throne room with King Aldric III. He says Princess Elara has disappeared, blames Drakmor and asks the heroes to travel to Dreadmaw and bring her home. No combat. Do not reveal Malrec or Drakmor's true role.
- **Mission 1 — Bandit Territory.** Medieval fantasy forest road, bandit camps, burning and abandoned settlements, wooden barricades, watchtowers, cave/hidden path, wooden bridge, ruined structures, obstacles and detailed parallax scenery.
- Structure: throne room story intro → mission intro → initial bandits → first civilian rescue → bandit camp → mixed encounters → loot → harder groups → more rescues → boss approach → fortress throne intro → Rusk → story clue → Mission Success.
- Pacing: waves and encounters instead of constant spawning; exploration, loot, rescues, breathing room and rising difficulty.
- **Rusk, the Bandit Captain:** about 2× regular enemy height (128 px); unique throne intro, idle, walk, attack, rage, summon, damage, stagger and death animations.
- Cinematic introduction: Rusk sits on a throne made from stolen weapons and treasure in the bandit fortress. He stands, laughs and raises his cleaver. Camera focus, boss name, boss music, then combat.
- Five distinct abilities: **Cleaver Smash**, **Ground Slam**, **Shoulder Charge**, **Berserker Rage** and **Reinforcements**. Every attack has a readable telegraph. Reinforcements brings 2 Bandit Swordsmen and 1 Bandit Archer, at most 2 uses per fight.
- **Berserker Rage** is unlocked in Phase 2 (at or below 50% HP). It gives Rusk +35% attack speed and +25% move speed for 7 s. Phase 2 also has a faster base attack gap and +10% move speed. These changes do not increase damage numbers above the baseline.
- Boss HP scales by party size; boss damage does not.
- Death and clue: death animation, enemy spawning stops, Rusk's defeat dialogue, the thrown Ashen Crown insignia, the mercenary fortress map and the payment documents point to Blackthorn Fortress. Blackthorn Fortress is not playable in Mission 1.
- Next Mission framework: shows Next Mission when configured; each connected player confirms; status shows who confirmed; loads only when all confirm; when `nextMissionId` is null shows More Missions Coming Soon plus Replay Mission and Return to Main Menu. Only Mission 1 exists; no fabricated missions.
- Test solo and multiplayer traversal, pacing, rescues, waves, boss phases, boss adds, win and next-mission messaging.

Gate: Mission 1 can be played start to finish in the browser, all sections and rescues work, boss is complete, the opening and ending story clues play, and play time is measured near 15–20 minutes.

Gate result: **passed (with the limits below) on the 2026-12-22 build** — 528 Phase 6 headless checks, 64 data/next-mission tests, 68 server tests, 834 Phase 4, 1102 Phase 3, 885 combat, 151 action, 94 terrain, 40 menu and 30 real-client multiplayer checks, data validation, and a full headless bot playthrough of the complete Mission 1 (all 12 sections, 18 waves, 71 bandits + Rusk, 4 / 4 civilians, 14 / 14 containers, boss intro, fight, phase 2, death, Mission Success, Next Mission → MORE MISSIONS COMING SOON, replay reset) in 351.4 s simulated (5.86 min). Browser pass on the preview build: briefing, story card, boss intro cinematic, boss bar, live fight with real inputs, ENRAGED - PHASE 2, Mission Success screen, MORE MISSIONS COMING SOON and Replay Mission reset (screenshots `docs/evidence/phase-6-*.png`, values in `docs/evidence/phase-6-browser-results.json`). Limits: the browser pass reached the boss with a verification-only teleport hook, so the first ten sections were not replayed in real time in the browser; human play time was not measured (the plan target is 17.9 min; the bot's 5.86 min is the optimal floor); no audio files exist, the music cues are hooks; the multiplayer Next Mission vote is verified by server and headless tests only (dormant for Mission 1). No Phase 7 work has started.

---

## Phase 7 — Loot, Potions, Buffs and Player Progression

**Status: complete — pending approval (2026-12-22). See the [Phase 7 Report](PHASE_7_REPORT.md) for implemented, tested and outstanding items.**

**Objective:** complete inventory, pickups and persistent progression.

Deliverables and acceptance checks:

- Potions: max three per player; collected in missions; heal HP; revive downed teammates; persist between missions; synchronise in multiplayer; capacity enforced.
- Buff pickups: damage, attack speed, movement speed, temporary bonus HP, damage reduction and mana regeneration. Each has configurable strength, duration, HUD indicator, activation effect and expiration behaviour.
- Lootable objects: barrels, wooden crates, treasure containers, supply boxes and appropriate objects. Some hold loot, some are empty; loot is not guaranteed.
- Inventory shows potion count and gives clear buff activation feedback.
- Persistence saves inventory, unlocked heroes, hero progression, completed missions and future unlockables.
- Multiplayer progression is server-validated and stored in PostgreSQL with guest sessions and transactional updates.
- Solo uses a validated browser save system. Browser storage limits, IndexedDB eviction and private-mode behaviour are documented and visible to the player.
- Test capacity limits, potion use/revive, buff expiry, container rolls, persistence across reloads/missions and invalid-save recovery.

Gate: inventory and progression persist correctly in Solo and Multiplayer; server rejects forged inventory or reward claims.

Gate result: **passed (with the limits below) on the 2026-12-22 build** — 428 Phase 7 headless checks, 80 data/protocol/server tests in the root suite, 84 server tests, data validation, 528 Phase 6, 834 Phase 4, 1102 Phase 3, 885 combat, 151 action, 94 terrain, 40 menu and 30 real-client multiplayer checks, and a full headless bot playthrough of Mission 1 with the Phase 7 potion rules (COMPLETE, 377.8 s simulated, 27 deaths, 7 potions used, no respawn refill). Browser pass on the preview build: HUD potion count `x3/3` → `x2/3`, three-potion cap (a fourth pickup stays in the world), potion use restores HP, buff pickup with HUD row `BATTLE FURY +25% DMG 20.0s` and activation toast, buff expiry (HUD row gone after 20 s), mana pickup, future reward (Relic Shard) saved to the profile, browser reload loads the profile from `localStorage`, the next mission starts with the saved potions, Mission Success saves XP/level/potions/completion (`LEVEL UP! LEVEL 5 - +350 XP - POTIONS 2/3 SAVED`), Replay keeps the saved potions (screenshots `docs/evidence/phase-7-*.png`, values in `docs/evidence/phase-7-browser-results.json`). Limits and deviations: multiplayer persistence is server-validated but stored in a JSON file store, not PostgreSQL; solo and multiplayer profiles are separate; no hero is locked in normal play (all unlocked by default); potion revive and live multiplayer sync were verified by server/headless tests, not viewed in the browser; container opening in the browser was covered through the verification-only pickup hook; human play time was not measured. No Phase 8 work has started.

---

## Phase 8 — Pixel Art Production and Animation Pipeline

**Objective:** replace every temporary asset with production pixel art following the [Art Direction](ART_DIRECTION.md) and the [Narrative Bible](NARRATIVE_BIBLE.md).

Deliverables and acceptance checks:

- Production sprites for all five heroes: idle, run, jump, fall, primary attack, ability 1, ability 2 where applicable, hurt, downed, revive, victory and showcase loops.
- Unique enemy sprites for every bandit archetype with movement, attacks, damage and death animations.
- Substantially larger, visually distinct Rusk, the Bandit Captain with detailed animations.
- Civilian tied idle, rope-cut reaction, rescue and thank-you animations.
- Forest backgrounds, camps, burning settlements, structures, platforms, props, foreground layers, hazards and parallax.
- Royal castle throne room and Rusk's fortress throne hall for the Mission 1 opening and boss scene.
- VFX for sword impacts, arrows, fireballs, ice, healing, shields, enrage, explosions, boss attacks, loot and rescues.
- Consistent frame alignment, dimensions, pivots and pixel density. No blurry scaled art or mismatched densities.
- Reusable asset library with naming, source files, import settings and animation resources that match data.
- Do not call placeholder art production-ready. Review every asset in the exported browser build.

Gate: style-lock review and full animation checklist pass; no placeholder sprites remain in shipped gameplay.

Phase 8 result: **delivered for approval on the 2026-12-22 build (0.8.0, phase marker 8)** — 1210 new Phase 8 headless checks pass, with no regression: Phase 7 428, Phase 6 528, Phase 4 834, Phase 3 1097, combat 885, action 151, terrain 94, menu 40, all 56 scripts load. Existing production sets for the five heroes, four bandits, Rusk, four civilian roles and the Mission 1 environment were checked against the Art Direction and are wired. Phase 8 added a dedicated `showcase` loop for each hero (character-select stage, hover cards, main menu lineup), a 37-effect VFX sprite set (`client/assets/sprites/vfx/`, `vfx_kit.gd`) wired into the solo Mission 1, Combat Arena, online FX layer, pickups and 20 fires, and pinned Godot lossless / nearest import settings. Browser pass on the preview build (`https://yes-your-grace-4k28nh-preview.freebuff.site/`): all five menu showcases, hover on all five select cards, pickups, camp flames, slash + impact, boss enraged aura, mage fireball + explosion splash and Ice Blast burst. Gate limits: no environmental hazard art (Mission 1 has no hazard mechanic), 3 VFX generated but not wired (`impact_ice`, `boss_slam`, `boss_charge_dust`), and the listed procedural items stay (Combat Arena sparring room, loot containers, overlays and telegraphs, UI frames, proof screens, no castle throne room scene, Rusk `intro_throne` / `enrage_transition` / `attack_wall_stun` clips, no audio). The full gate ("no placeholder sprites remain in shipped gameplay") is **not fully met** and needs the approval decision on the items in [PHASE_8_REPORT.md](PHASE_8_REPORT.md) section 9. Phase 9 has not started.

---

## Phase 9 — User Interface, Audio and Presentation Polish

**Objective:** bring the complete experience to a polished, readable browser game.

Deliverables and acceptance checks:

- Impressive pixel-art main menu; improved character selection previews, hover animations, stats, ability descriptions, selection indicators and Start.
- Polished lobby player cards, hero selection, ready indicators, room code, connection state.
- Full HUD: HP, mana, ability cooldowns, potion inventory, teammate health, downed indicators, boss health bar, boss name, mission name/objectives, interaction and revive prompts.
- Mission results, next-mission confirmations in multiplayer, failure and retry screens.
- Audio: menu, exploration, combat and boss music; hero attacks, enemy attacks, abilities, healing, rescue, loot, death, victory and ambience. Audio starts only after a player gesture.
- Browser fit: fullscreen where supported, scaling to window sizes, correct aspect ratio, readable menus and functional loading screens.
- Test the UI and audio in the exported browser build.

Gate: all screens and audio cues are present and polished; no unreadable layout at target browser sizes.

Phase 9 result: **delivered for approval on the 2026-12-22 build (0.9.0, phase marker 9)** — 562 new Phase 9 headless checks pass, with no regression: Phase 8 1210, Phase 7 428, Phase 6 528, Phase 4 834, Phase 3 1097, menu 40, combat 885, actions 151, terrain 94, input map 13 actions / 26 events. Audio: 51 generated WAV files (4 music loops, 2 jingles, 2 ambience loops, 43 SFX) driven by the `Audio` autoload, locked until a player gesture, wired to the menu screens, the solo mission, the Combat Arena and the online mission events. UI: main-menu effects and UI sounds, character-select START pulse and sounds, lobby hero portraits / HOST badge / pulsing ready + connection states, HUD OBJECTIVE strip with the top strip re-laid out and toasts moved to the bottom centre, and a new solo MISSION FAILED screen (pause → ABANDON MISSION → RETRY MISSION / RETURN TO MAIN MENU). Browser: fade transition, F11 fullscreen, four window sizes, keyboard, mouse and controller checked on the preview build; lobby with live players, the online mission and Mission Success were not reached in the browser in this pass, and sound was checked by state and counts only (not by ear). Preview only; production site not changed. Full results: [Phase 9 Report](PHASE_9_REPORT.md), [browser results](evidence/phase-9-browser-results.json).

---

## Phase 10 — Balancing, Testing, Optimisation and Deployment

**Objective:** a tested, hosted, browser-playable release.

Deliverables and acceptance checks:

- **Scaling:** enemy HP 1.0× / 1.6× / 2.2× / 2.8× for 1–4 players; boss HP scales the same way; enemy and boss damage stay at baseline. Encounter composition adds pressure instead of only health pools.
- **Balance pass:** hero HP, hero damage, enemy HP/damage, attack speeds, mana costs, cooldowns, healing, buffs, potions, boss HP/patterns and revive times. No hero is mandatory or useless. Hero uniqueness enforced in multiplayer.
- **Mission testing:** Mission 1 played with all five heroes, solo and with 2, 3 and 4 players. Verify 15–20 minute length, boss challenge, civilian rescues and mission flow.
- **Multiplayer testing:** party creation, joins, room codes, hero select, ready, start, combat sync, revives, loot, disconnects, mission success, Next Mission confirmation, failure and retry.
- **Browser testing:** hosted builds in Chrome, Firefox, Edge and Safari where practical. Check loading, audio, fullscreen, keyboard, controllers, networking, performance and refresh/reconnect.
- **Optimisation:** sprite rendering, animation, particles, enemy AI, network traffic, memory and loading time, based on measurements.
- **Deployment:** production Web export, HTTPS, secure WSS endpoint, deployed server, PostgreSQL, error logging and basic monitoring.
- **Final release proof:** the actual hosted URL is tested before declaring completion. Publish a release report, remaining issues and deployment instructions.

Gate: final hosted browser release works, all outstanding release issues are disclosed, and the release report is delivered.

Phase 10 result: **delivered for approval on the 2026-12-22 build (1.0.0, phase marker 10)** — hosted production release at https://yes-your-grace-4k28nh.freebuff.site/ (HTTPS, published; then named `realmbreakers-1c4qyq.freebuff.site`). Tested in Chromium on the Cloud browser; Firefox, Edge and Safari were not available. Server tests 91/91, stress 2/2, Phase 10 tests 7/7, client-server client test 30/0, GDScript suites pass with no regression. Balance: Healer damage 11 → 14, Berserker 150 HP / 23 dmg → 140 / 21, boss HP scaled by the independent `bossHp` column, damage never scaled. Fixes: Verlet jump in both engines, return stairs on the camp and cave decks, buff colour fallback, favicon, `/healthz`. Solo bots complete with Archer, Mage and Healer (8.3–15.7 min); the Berserker and Templar bots fail in the outer camp; 2–4 player bots kill the boss but fail the full encounter at outer camp wave 3. The WSS backend, PostgreSQL and hosted online play are **not** deployed. Frame rate on the Cloud browser's virtual Intel UHD adapter: menu 60 fps, mission 13 fps at 1280×720. Full results: [PHASE_10_REPORT.md](PHASE_10_REPORT.md).

---

## Mission 2 — Blackthorn Fortress (content drop, 2026-12-23)

Not a numbered phase: Mission 2 on the existing pipeline (after the Phase 10 release, requested as the next content step). Full report: [PHASE_11_REPORT.md](PHASE_11_REPORT.md).

Delivered:

- **Mission chain:** Mission 1 `nextMissionId` → `mission_2_blackthorn_fortress`; Mission 2 `nextMissionId` null (ends in More Missions Coming Soon). The solo NEXT MISSION button loads Mission 2; the online vote loads Mission 2 with the co-op slice `m2_blackthorn_slice`.
- **Two new enemies:** Mercenary Halberdier (`merc_halberdier`, heavy melee, Halberd Thrust + Halberd Sweep) and Mercenary Crossbowman (`merc_crossbowman`, ranged kiter, Crossbow Bolt).
- **New mechanic:** tower arrow-volley hazard lanes in the Arrow Run, Siege Yard and Murder Holes (safe → warning → volley cycle; damage and knockback on a hero inside the lane during the volley). Solo client only.
- **Boss:** General Kael Vorn, the Iron Warlord (5 attacks, two phases, Commanding Shout summons, Iron Defence +50 % damage reduction for 6 s, arrival cutscene, defeat cutscene with the sealed-letter clue pointing to Vespera).
- **Cutscenes (added 2026-12-24):** intro `mission_2_intro` (53 s), boss arrival `mission_2_boss_kael` (31 s, skippable, online hold 45 s; replaces the 5.4 s in-engine `kael_intro`, which stays as fallback data) and boss defeat `mission_2_boss_defeat` (35 s, skippable, before the result logic); 10 generated panels; data-only change (shared cutscene screen and boss overlay). Checks: `tools/test_mission2.gd` 611 / 0, server `npm test` 158 tests (157 pass, 1 skipped), `tools/test_phase9.gd` 572 / 0, data validation OK; browser check of all three videos OK; hosted copies updated.
- **Level:** 12 sections, 13600 px, 16 regular waves (62 mercenary spawns) + boss, 4 prisoners, 10 loot containers, 17 solids, 3 hazard lanes; procedural fortress backdrop per section; 3 new sprite sets (palette variants).
- **Checks:** server `npm test` 112/112 (4 new); data validation OK; `tools/test_mission2.gd` 585 passed / 0 failed; `tools/test_phase6.gd` 309 passed / 101 failed (all in the known stale `mission_scene` group); browser (Chromium) saw the briefing, story card, hazard warning/volley + live hit, both new enemies, boss intro, Iron Defence, phase 2, defeat and clue.
- **Limits:** hazards are solo only (server simulation ignores them); the online slice uses the existing online world, not the fortress backdrop; sprites are palette variants; Mission 2 has no medal rules yet; `tools/test_phase6.gd` mission_scene group still stale; Mission 2 cutscenes, test results and hosted copies from 2026-12-24 are listed above (the old "no Mission 2 video cutscenes / hosted copies not updated" limits were resolved then).

Gate: Mission 2 playable from Mission 1's NEXT MISSION, new enemies and mechanic working, tests and browser evidence delivered. Status: **delivered for review**.

---

## Mission 1 Replay Rewards (content drop, 2026-12-23)

Not a numbered phase: Mission 1 replay rewards on the existing pipeline (after the Mission 2 drop, requested as a new, cheap–medium feature). Full report: [PHASE_12_REPORT.md](PHASE_12_REPORT.md).

Delivered:

- **Medal rules (Mission 1, `missions[].medals`):** time 10:00 / 13:00 / 17:00 (gold / silver / bronze; lower is better), civilians 4 / 3 / 2, containers 14 / 10 / 6, downs 0 / 1 / 2 (lower is better); gold 3, silver 2, bronze 1 points; rank S LEGEND 11+, A VETERAN 9+, B RAIDER 6+, C FIGHTER 3+, D RECRUIT 0+. Only numbers the game already records are used. Mission 2 has no rules yet.
- **Profile records:** per-hero `records[missionId][heroId]` (clears, best time, score, rank, rank title, medals) in the solo profile and the server `ProfileStore`; best time and best rank are kept across replays.
- **Weekly best-time list:** server store `WeeklyBestStore` (ISO week UTC, Monday 00:00 reset, one best time per player per mission per week, top 10, your place, old weeks pruned); recorded by the server on an online full-clear success and by a solo `POST /leaderboard/weekly` (same origin; GET reads the list; clamps and full-clear checks on the server).
- **Transport:** protocol v2 `leaderboard.get` → `leaderboard.weekly`; `mission.result.progress[]` optional rank/best-time fields; HTTP `GET`/`POST`/`OPTIONS /leaderboard/weekly` with CORS `*`.
- **UI:** hero select record line; Mission 1 briefing record line and medal targets; solo Mission Success overlay medal block, rank, `NEW BEST!` and weekly hint line; online results rank line and weekly top 5 (missions with medal rules only).
- **Checks:** server `npm test` 125/125 (13 new); `tools/test_replay_rewards.gd` 214 passed / 0 failed; `tools/test_mission2.gd` 585 passed / 0 failed; `tools/test_phase7.gd` 386 passed / 38 failed (same as `main` before this change); data validation OK; Web export exit 0; browser (Chromium, local Web export, same-origin server) hero select, briefing, success overlay (faster and slower replay), saved record after reload, weekly GET/POST.
- **Limits:** Mission 2 has no medal rules yet; the saved record keeps the best time and the best rank from possibly different runs; the solo weekly POST trusts the reported numbers within server clamps; the online results weekly list was not viewed in the browser; `tools/test_phase7.gd` stale checks remain; hosted copies not updated.

Gate: Mission 1 replays award medals and a rank, best times are saved per hero, and the weekly list fills online, with tests and browser evidence delivered. Status: **delivered for review**.


---

## Player Feedback and Error Reports (content drop, 2026-12-23)

Not a numbered phase: an in-game feedback button and automatic error reports on the existing pipeline (requested as a new, cheap feature). Full report: [PHASE_13_REPORT.md](PHASE_13_REPORT.md).

Delivered:

- **SEND FEEDBACK button:** main menu (seventh item); pause menu of the solo mission, combat arena and tutorial (keeps the game paused, opens the form as an overlay); online mission in-game menu.
- **Form:** BUG / IDEA / OTHER category, one-line message (400 characters), optional name or email (80), SEND / BACK, clear states (empty message, sending, sent, offline, 429, 400, 413, network error). BACK from an in-game overlay returns to the pause menu with RESUME focused.
- **Context sent with every report:** version, screen and its state, FPS and frame time, window and viewport, network status, latest 5 errors, browser / device facts (user agent, language, screen, pixel ratio, cores, memory, touch, connection type, GPU).
- **Automatic error reports (web):** uncaught script errors, unhandled promise rejections and console errors are collected and sent as `POST /error-report`; each unique error once, max 5 per session, no retry; offline pages and desktop builds send nothing.
- **Server:** `FeedbackStore` (`FEEDBACK_STORE`, default `var/feedback.json`, max 500 entries) and `feedbackApi.ts`: `POST /feedback`, `POST /error-report`, `GET /reports?key=<FEEDBACK_KEY>` (404 without the key), CORS `*`, body limit 16 KB, 30 reports per minute per address; `/healthz` shows `reports: { stored, readEnabled }`.
- **Checks:** server `npm test` 136/136 (11 new); `tools/test_feedback.gd` 201 / 0; `tools/test_menu.gd` 46 / 0; `tools/test_tutorial.gd` 133 / 0; `tools/test_replay_rewards.gd` 214 / 0; `tools/test_mp_client.gd` 30 / 0; `tools/test_mission2.gd` 585 / 0; `tools/test_phase9.gd` 487 / 20 (pre-existing stale checks; `main` before this change: 450 / 57); data validation OK; Web export OK; browser (Chromium, local Web export, same-origin server) main-menu form, IDEA send, three automatic error reports, pause-menu SEND FEEDBACK, overlay send, BACK and ESC.
- **Limits:** browser-only automatic reports; one Chromium instance tested; `GET /reports` and the rate limit were not tried in the browser; online mission menu and arena / tutorial pause buttons were not viewed in the browser; hosted copies are not updated.

---

## Cross-Browser and Sound Check (QA, 2026-12-23)

Not a numbered phase and no game change: a scripted smoke flow in three browsers and a numeric sound check (requested as a cheap QA item). Full report: [PHASE_14_REPORT.md](PHASE_14_REPORT.md).

Done:

- **Browsers:** Chromium 161 (headless), Firefox 162 (window on Xvfb; headless Firefox has no WebGL in this VM) and Microsoft Edge for Linux 159 (headless), all with software WebGL, viewport 1280 × 720, local Web export and local server.
- **Smoke flow passed in all three with zero errors:** main menu → PLAY SOLO → character select (Archer) → Mission 1 briefing → intro cutscene (`mission_1_intro` playing) → skip → mission play with real input (move, jump, attack, ability, pause with ESC, resume).
- **Audio state (same in all three):** unlocked after the first click; `menu` → `explore` music; `forest` ambience; 13 sound events (`ui_move`, `ui_confirm`, `ui_back`, `bow_shot` ×4); `missing` empty; music keeps playing under the pause menu.
- **Measured output (Chromium, Edge):** Web Audio analyser on the output path: AudioContext running, non-silent stream (RMS 0.023–0.031) in menu, briefing and Mission 1. Firefox AudioContext stays suspended in this VM (no sound device); Firefox output not verified.
- **Offline WAV analysis (51 files):** no clipping, healthy peaks, DC ≈ 0, loop seam 0 for all music and ambience, track lengths in range. Findings: eight UI / stinger effects about +6 to +9 dB louder than the music RMS; some effects with long near-silent parts; pause does not mute music.
- **Limits:** nobody listened to the sound; no sound device in the VM; software rendering only (FPS and boot times not hardware numbers); Edge for Linux only; Safari, phones and other screens not tested; only explore music, forest ambience, UI sounds and `bow_shot` triggered in the browser; no code changed, hosted copies not updated.

---

## Accounts, Cloud Saves and the Database (content drop, 2026-12-23)

Not a numbered phase: sign-in, cloud saves and a real database with backups on the existing server pipeline (requested as a new, medium feature). Full report: [PHASE_15_REPORT.md](PHASE_15_REPORT.md).

Delivered:

- **Database:** one schema (meta, accounts, sessions, profiles, weekly_bests, reports) in `server/src/db/`; PostgreSQL via `DATABASE_URL` or SQLite via `DATABASE_PATH` (default `var/game.db`, Node 24 `node:sqlite`); `pg` is the only new package. Stores keep their in-memory API; writes are queued and flushed on shutdown.
- **Accounts:** name (3–20, unique without case) + password (8–64, scrypt hash); 192-bit session token (SHA-256 hash stored), 30-day expiry; `POST /auth/register`, `/auth/login`, `/auth/logout`, `GET /auth/me`, `POST /profile/sync`; CORS, body limits, per-address rate limits, clear error codes.
- **Cloud saves:** `POST /profile/sync` merges the device profile into the account's save (XP max, newer potions, better records, union of unlocks, higher stats) and returns it; a guest row is claimed, a key of another account is never taken.
- **Client:** `Account` autoload + `AccountClient` helpers, Account screen (SIGN IN / CREATE ACCOUNT / SIGN OUT / SAVE NOW), main-menu top-right `SIGN IN` / `ACCOUNT: NAME` button; guest profile backup restored on sign-out; auto-save 2 s after a change; Profile `adopt_profile` / `raw_json` / `replace_from_json`.
- **Backups:** `BackupService` timer (SQLite `VACUUM INTO` snapshots or JSON dumps; `BACKUP_DIR`, `BACKUP_INTERVAL_MINUTES`, `BACKUP_KEEP`); `npm run backup`, `npm run restore -- <file>`; `/healthz` shows `database` and `backups`; one-time import of the old JSON files into empty tables (`*.migrated` kept).
- **Checks:** server `npm test` 148 (147 pass, 1 skipped on SQLite) and `tests/accounts-cloud.test.mjs` 12 / 12 on a real local PostgreSQL 19.0 (`TEST_DATABASE_URL`); CLI backup/restore on a real SQLite file; `tools/test_accounts.gd` 175 / 0 offline, 179 / 0 with a live local server; `tools/test_menu.gd` 46 / 0; `tools/test_feedback.gd` 201 / 0; `tools/test_replay_rewards.gd` 214 / 0; `tools/test_phase9.gd` 487 / 20 and `tools/test_phase7.gd` 386 / 38 (same pre-existing stale checks); data validation OK; Web export OK; browser (Chromium, local Web export, same-origin server): create account, auto cloud save after a won mission, wrong password line, second browser context gets the cloud save, sign out restores the guest profile and clears the form, reload, sign in again.
- **Limits:** hosted copies not redeployed; PostgreSQL tested locally only; Chromium only; no password reset or account deletion; backups on the same disk; rate limits in memory.

---

## Phone Touch Aim on Real Targets (QA fix, 2026-12-23)

Not a numbered phase and no rule or data change: a QA fix for the phone / tablet touch aim (requested: check that touch aim hits real targets for heal, volley, ice blast, USE and REVIVE and fix anything that misses). Full report: [PHASE_16_REPORT.md](PHASE_16_REPORT.md).

Fixed:

- **Touch aim (`Touch.aim_for` in `client/src/autoload/touch.gd`):** with an ability armed the aim was always 96 px ahead of the hero, so heal missed allies and volley / ice blast landed near the hero. Now: heal aims at the spot that covers the most living allies (hurt allies count twice, ties keep the hero), shield at the most hurt ally in range else the hero, self abilities at the hero, volley / ice blast at the enemy point covering the most enemies in front clamped to the ability range; normal attack at the nearest enemy in front within the primary reach (else 260 px ahead). Used by `_touch_aim_world()` in `mission.gd`, `arena.gd` and `mp_mission.gd`.
- **Online cast aim:** the armed touch aim is sent with the ability press edge (`Net.press_ability_at`) and kept on the armed spot for 0.3 s (`_touch_cast_aim`), because the server merges the input packets of one tick and casts with the aim of the last one. Input fields and the server are unchanged.
- **USE and REVIVE** are proximity-based; both hit with real touches, no code change.

Checks:

- Headless `Touch.aim_for` 25 / 25.
- Phone emulation (Chromium 844 × 390, real touches): volley (cursor 1320; swordsmen 110 → 60, archer → 80), ice blast (cursor 1280; both swordsmen 110 → 94, frozen), solo heal (40 → 70 HP), USE at `loot_cache_chest_3` (opened, `containersOpened` 1); online mission (healer phone + templar WebSocket partner through MULTIPLAYER → CREATE PARTY → lobby): heal on the templar 72 px behind the healer (+16, 154 → 170, `area_pulse` at 468.7, `healed_count` 1), REVIVE held 11.2 s on the downed templar at 1010 → revived at 60 / 170 HP.
- `tools/test_phase3.gd` 1041 / 56, identical to the pre-change baseline.

Limits: no real phone or tablet; hosted copies not updated; the online check used Chromium phone emulation only.

---

## CPU Companions Stay With the Party (QA fix, 2026-12-23)

Not a numbered phase and no rule or data change: a QA fix for the CPU companions (requested: CPU companions run far ahead of the human players and can clear waves alone; make them stay near the party or wait for the nearest human before moving on, without losing their revive and heal behavior, and check it with the server tests). Full report: [PHASE_10_REPORT.md §12.9.1](PHASE_10_REPORT.md).

Fixed:

- **Leash (`server/src/sim/companion.ts`):** a companion follows the nearest human. Forward limit = nearest human x + 80 px, and never past the trigger line of a wave that has not spawned yet (6 px gap). At the limit it waits; more than 40 px past it, it walks back to the party; in explore mode it catches up when the human is more than 130 px ahead. Reviving a downed teammate runs before the leash and ignores it. Human seats are marked `cpu: true` in the simulation roster (`server/src/sim/mission.ts`, `server/src/lobby/RoomManager.ts`).
- **Heal:** the healer starts its heal for a hurt ally (below 70% HP) anywhere in the heal reach (430 px, was 140 px); it still aims at the most hurt ally in reach and still only heals while enemies are alive.

Checks:

- `cd server && npm test` — 151 tests, 150 pass, 1 skipped, 0 fail: companions wait near an idle host and never arm a wave; the nearest human sets the pace; a walking human + 3 companions clear the slice with every wave armed by the human at its trigger line and the downed human revived by a companion; two-seat co-op (human + CPU healer) clears the slice; the CPU healer heals the hurt human; a companion without potions holds Revive on the downed host; the WebSocket room test checks that companions wait near an idle host and follow a host who walks to the first wave trigger.
- Browser (Chromium phone emulation 844 × 390, real touches, local build and server): one human + three CPU companions added with ADD CPU in the lobby play Bandit Territory; in 12 s idle the companions stay at most 82 / 92 / 118 px ahead of the host, 0 waves armed; after the host walks to x 890 wave 1 arms and the companions fight from 82–86 px ahead of the host (swordsman 308 → 248 HP). Wipe then retry: the wipe was injected by the local test server (scratch hook in the compiled `RoomManager.js`, rebuilt afterwards) — all four players downed → MISSION FAILED – ALL PLAYERS DOWNED overlay with RETRY MISSION; a touch on RETRY started a new mission (new seed) with the same host + CPU 1 Healer, CPU 2 Mage, CPU 3 Templar at the start, and after walking to x 890 the companions again fought within 86 px ahead of the host (bandit 308 → 268 HP). Screenshots: `shots/cpu3_mission_start.png`, `shots/cpu3_wipe_failed.png`, `shots/cpu3_after_retry.png`, `shots/cpu3_retry_fight.png`.

Limits: full Mission 1 with a human host who plays through it was not re-run; with three companions a wipe did not happen in normal play (server sims of the full mission with a host that never fights end in success), so the browser wipe was injected; phone emulation only; hosted copies were not updated by that change (Fly.io and Freebuff were updated later: see Hosted Copies Updated below).

## Hosted Copies Updated — Fly.io and Freebuff (2026-12-23)

Not a numbered phase and no code change: the hosted copies now serve the CPU companion, companion leash and find-a-party build (`index.pck` 18,959,812 bytes, SHA-256 starts `05ee8d1cfa1de951`, same as the local build).

- **Fly.io** (`https://yes-your-grace-coop.fly.dev/`, app `yes-your-grace-coop`): version 29, deployed 2026-12-23 20:29 UTC, Machine `4d891d2dea93e8` (`iad`) started, health check passing; the served `index.pck` matches the local build.
- **Freebuff** (`https://yes-your-grace-4k28nh.freebuff.site/`): production deploy `yyg-site-deploy-20261223-01` (20:29 UTC, published); the served `index.pck` matches the local build, `index.wasm` 32,012,415 bytes in two chunks. Use `?ws=wss://yes-your-grace-coop.fly.dev/ws` for multiplayer on this copy.
- **Live check (desktop Chromium, software rendering 2–6 FPS):** a host on the Fly link created room `DGUZN4` with ADD CPU (host Archer, CPU 1 Healer); a guest on a second page used FIND A PARTY, saw `DGUZN4` (2/4: 1 human, 1 CPU), clicked the row into the lobby (host Archer, guest Templar, CPU 1 Healer); both READY UP, host START MISSION; both pages reached Bandit Territory with the same three heroes (x 96 / 142 / 224). Host walked right with `D` to x 890: wave 1 spawned; CPU 1 waited 86 px ahead of the host and the guest page showed the same wave. Second run (room `Z4T3HV`, host + CPU 1 Healer + CPU 2 Mage): host walked to x 1446, waves 1–2 spawned; the idle host did not attack and CPU 1 / CPU 2 dealt damage (`damage` events 15 / 17; one swordsman died, another 242 → 94 HP, the archer 176 → 10 HP); the host was downed at x 1548, the companions stayed up (115 / 100 HP) and kept fighting, no wipe overlay. A Freebuff guest (`?ws=wss://yes-your-grace-coop.fly.dev/ws`) found the Fly host's room `NGRT23` with FIND A PARTY, joined, and both pages reached Bandit Territory with the same three heroes; no page errors. Console on the slow pages: only the Godot `Buffer payload full! Dropping data.` WebSocket warning.

Limits: a full Mission 1 play-through on the live link was not run (checked to the first two waves); a real phone on the live link was not tried; sound was not listened to; the GitHub Pages copy is not part of this update (its workflow copies the build from the Freebuff site on the next push to `main`).

---

## Frame Rate Pass — Co-op First Camp (2026-12-24)

Not a numbered phase and no game-rule change: the co-op HUD no longer redraws for timers and fields it does not draw, the hurt vignette is drawn on its own layer, bandit/player overlays are drawn in three batched passes and the effects layer only redraws when it has something to show. Full notes: README, "Frame Rate Pass — Co-op First Camp (2026-12-24)"; [Phase 10 Report §12.11](PHASE_10_REPORT.md).

- **Before (first camp, 3 bandits in view, 2 players, local Web export in Cloud Chromium):** 59–65 draw calls on HUD-redraw frames (21 of 21 HUD ticks redrew during the fight), 36–39 without; 29.0 ms mean / 33.3 ms median frame time; 32–37 fps.
- **After:** 27–35 draw calls (median 30–32), 23.3–24.6 ms mean / 16.7 ms median, 41–43 fps; HUD redraws 2–3 per 0.85 s.
- **Files:** `client/src/mission/mp_mission.gd`, `client/src/mission/mp_world.gd`, `client/src/mission/mp_fx.gd`; refreshed export `client/build/web/index.pck` (18,964,340 bytes, SHA-256 `eeacaadc53003b004ad40ec6cd99141906937dcf5285d38d50e22bfd48233ac4`).
- **Checks:** `tools/test_phase8.gd` 1210 / 0, `tools/test_feedback.gd` 201 / 0, `tools/test_mp_client.gd` 30 / 0; browser screenshots of the camp and a fight looked intact. Not checked: real GPU, other browsers, a 4-player party, hosted copies.

---

## Co-op First Camp: Wave 2 Waits for Wave 1 (2026-12-24)

Not a numbered phase: the first camp of the full co-op Mission 1 no longer sends both waves at once, and the online lobby shows a Healer tip for small parties. Full notes: README, "Co-op First Camp: Wave 2 Waits for Wave 1 (2026-12-24)"; [Phase 10 Report §12.13](PHASE_10_REPORT.md).

- **Finding:** in `encounters.json` (`m1_bandit_territory`) wave `forest_trail_2` (4 bandits) was an `enter` trigger at x 1180, like every other wave, so it armed 0.2 s after a hero passed x 1180 with wave 1 (3 bandits) still alive — 7 bandits at the first camp (1,136 HP at 2 players). `missions.json` says `previous_wave_cleared` for the same wave.
- **Data:** `shared/data/encounters.json` `forest_trail_2` trigger `enter` → `previous_wave_cleared`, `delaySeconds` 0.2 → 0.6 (triggerX stays 1180). First camp now: 3 bandits, then 4 bandits after wave 1 is cleared.
- **Client:** `client/src/ui/lobby_screen.gd` shows "NO HEALER YET - PICK HEALER OR ADD CPU" (host) or "NO HEALER YET - HOST CAN PICK HEALER OR ADD CPU" (other players) under the hero list when the party has no Healer and a free seat; `heroTip` in the debug state.
- **Tests/tooling:** `tests/phase10.test.mjs` new sim test (wave 2 stays un-armed while wave 1 is alive; spawns 4 after the clear); `tools/live_coop_check.mjs` new two-player live check (Playwright; spawn and first-camp fps / draw calls for both players, camp wave counts).
- **Checks:** server `npm test` 151 pass / 0 fail / 1 skipped, data validation OK; `tools/test_phase6.gd` 523 / 0; `tools/test_phase9.gd` 572 / 0; export `index.pck` 18,964,852 bytes, SHA-256 `e543dcc0…`; 2-player bot full Mission 1 success (405.2 s; also success before the change, 398.3 s).
- **Live (Fly.io, new build, room `XK4P82`):** lobby tips on both pages (cleared by ADD CPU → CPU 1 Healer; back after REMOVE); at the camp for 8 s: 3 wave-1 bandits, 0 wave-2 bandits; the scripted 2-player check (`tools/live_coop_check.mjs`, room `HMJ9RQ`) printed RESULT OK (spawn 14 fps / 18 draw calls, camp 16 fps / 26–27 draw calls, wave 1 = 3, wave 2 = 0).
- **Hosted copies:** Fly.io now serves `e543dcc0…`; Freebuff and GitHub Pages still serve the tutorial build (`e2dca13b…`).
- **Limits:** no human play-test (scripted input only; no dodge, block or potions); the live "wave 2 after the clear" step was not reached in the browser (server sim test only); real GPU, Firefox and Safari not checked.

---

## Mid-Mission Rejoin: Reload, Connection Loss and Drop-In (2026-12-24)

Not a numbered phase: a player who reloads the page or loses the connection during an online mission rejoins the running mission beside the party. Full notes: README, "Mid-Mission Rejoin: Reload, Connection Loss and Drop-In (2026-12-24)"; [Phase 10 Report §12.14](PHASE_10_REPORT.md); [Network Protocol §8.0.6](NETWORK_PROTOCOL.md).

- **Inside the grace window:** a resumed session gets the same player id and hero and `mission.start.rejoined: true`; `MissionSim.moveHeroToParty()` moves the hero next to the nearest connected teammate when it is more than 140 px away (`partyJoinPosition()`: 34 / 68 / 102 px to the side, on the floor, no overlap).
- **Session gone:** the client re-joins with `room.join(code, heroId)`; `room.join` is accepted on `state === "active"` and adds a new hero beside the party (`MissionSim.addPlayer()`). `room.join.heroId` keeps the hero when it is free; otherwise the next free hero is used. When all four seats are full, the last CPU companion gives its seat to the human; four humans get `room_full`; result screens still answer `mission_running`.
- **Client:** `rb_room_v2` in `sessionStorage` (`code`, `heroId`), reconnect window 55 s, fallback `room.join` on `resumed: false`, notices for a failed rejoin / expired session / lost connection, cutscene skipped on rejoin, ghost hero views removed, `player_joined` / `player_rejoined` toasts.
- **Tests/tooling:** `tests/multiplayer.test.mjs` (mid-mission reload resume; drop-in after grace with the same hero and working input; CPU eviction and `room_full`), `tests/protocol-v2.test.mjs` (`room.join.heroId`, `mission.start.rejoined`), `tools/live_coop_check.mjs` (reload and connection-loss checks before the camp walk; `--no-rejoin` skips them). Connection-loss check (updated 2026-12-24): the guest browser goes through a local HTTP proxy owned by the script; the proxy closes every open tunnel and refuses new ones past the 45 s server grace, so the guest's WebSocket closes while the tab keeps running and the client retries every 0.8 s. After the grace the proxy lets traffic through again; the next retry is a new session (`resumed: false`), `room.join(code, heroId)` drops the guest in with the same hero and a new player id.
- **Checks:** server `npm test` 155 tests: 154 pass, 1 skipped, 0 fail; `tools/test_phase9.gd` 572 / 0; export `index.pck` 18,967,988 bytes, SHA-256 `91bffe57…`.
- **Live (Fly.io, new build, two players, room `YRWU2W`, check re-run with a real network cut):** `tools/live_coop_check.mjs` RESULT OK. Reload: guest back as `p_91f096a8` (Templar) at gap 34 px from the host who walked 192 px; 12 snapshots/0.6 s; `rejoined: true`. Connection loss: guest offline 48 s, grace ended after 45.4 s, 44 retries while offline (43 before the grace ended; 44 tunnels refused); host saw the guest disconnected and walked 242 px while offline; after the network came back the next retry reached the server in 3.1 s and the guest dropped in 3.6 s later as new player `p_b9f92234` (Templar) at gap 34 px; 14 snapshots/0.6 s; `rejoined: true`; moved 61 px on the first input; same mission seed. Fly server log for `YRWU2W`: reload `Player disconnected` → `Player resumed session`; cut `Player disconnected` (08:40:02, grace 45 s) → `Grace expired; removing player` (08:40:47) → `Player joined running mission` (`templar`, x 679, 08:40:53). Camp after the rejoin: wave 1 = 3, wave 2 = 0.
- **Hosted copies:** Fly.io now serves `91bffe57…`; Freebuff and GitHub Pages still serve the tutorial build (`e2dca13b…`).
- **Limits:** the network cut uses a local HTTP proxy owned by the check script (the guest browser's tunnels are closed and refused), not by disabling the VM network interface; drop-in by a brand-new player is covered by server and protocol tests only; toasts and notices were not viewed by eye; no human play-test, real GPU, Firefox or Safari.

---

## Rejoin Recovery Checks: Timeout, Drop-In, Outage, Restart (2026-12-24)

Not a numbered phase and no game code change: the rejoin follow-ups were run as browser scenarios and server tests. The three findings from this pass were fixed on 2026-12-24 (see "Rejoin Menu Fix" and "Rejoin After Timeout" below). Full notes: README, "Rejoin Recovery Checks: Timeout, Drop-In, Outage, Restart (2026-12-24)"; [Phase 10 Report §12.15](PHASE_10_REPORT.md).

- **New tool `tools/rejoin_scenarios_check.mjs`** (Playwright, one scenario per run): `ingrace` (guest proxy cut 10 s inside the grace), `timeout` (invite-link guest offline past the 55 s client window; network returns while the menu entry connection is pending; no auto-rejoin; JOIN PARTY pressed, code filled from the invite link), `rapidreload` (two reloads in a row), `dropin` (host + 3 CPUs; three invite-link newcomers each evict a CPU; fifth human `room_full`), `outage` (one proxy per player: host cut → guest becomes host → host returns; then both cut), `restart` (local server killed mid-mission and restarted 1.5 s later; `--repo`, `--port`). Options: `--scenario`, `--url`, `--json`, `--shots`, `--offline`, `--repo`, `--port`.
- **Server tests (`tests/multiplayer.test.mjs`):** downed hero resumes inside the grace still downed at 0 HP, same hero, moved beside the host, interrupted revive cleared (`target_lost`), cannot walk; drop-in after the grace starts fresh at full HP and moves; a player who drops during the boss arrival hold resumes inside the same hold beside the party, sees `bossIntro.active`, and both confirmations end the hold (`confirmed`) with enemies acting again and Rusk still in the fight. Server `npm test`: 157 tests, 156 pass, 1 skipped, 0 fail.
- **Local browser runs:** all 6 scenarios RESULT OK, exit 0 — `ingrace` 32.3 s (offline 10.4 s, 12 retries, back 933 ms, same `p_1b794dcc`, gap 34 px, 12 snapshots/0.6 s, A step −55 px); `timeout` 93.7 s (left mission at 58.7 s, notice at 471 ms replaced by the offline line at 1581 ms, manual join back as new `p_d5bb6538` templar, gap 34 px, 12 snapshots, A step −55 px, host moved 300 px); `rapidreload` 26.1 s (second reload 1746 ms, same `p_5363f764`, 2/2 players, gap 34 px); `dropin` 61 s (room `WFWH6N`: templar → berserker → healer join, CPUs 3 → 2 → 1 → 0, gaps 34 px, fifth `room_full`); `outage` 40.3 s (guest became host in 352 ms, host back 643 ms, gap 34 px, host id stayed the guest; both cut 6.6 s, both back 1028 ms, gap 109 px); `restart` 28.4 s (room `VFVE5J` → `BZ3XEA`, both menus 3184/3212 ms, `room_not_found`, new party joined).
- **Fly.io runs (`ingrace`, `timeout`, `rapidreload`, `dropin`, `outage`):** all RESULT OK, exit 0 — `ingrace` 34.8 s (offline 10.3 s, back 1598 ms, same `p_369c5d60`, gap 34 px, host moved 450 px); `timeout` 94.9 s (room `BTHDT8`, left mission 56.1 s, notice 443 ms → offline line 2170 ms, new `p_0aebca1e` templar, gap 34 px, host moved 267 px); `rapidreload` 29.3 s (room `Y93ZN9`, second reload 1836 ms, same `p_7562e4aa`, gap 34 px); `dropin` 61.2 s (room `DSQ4CV`: templar x 295, berserker x 412, healer x 579, gaps 34 px, CPUs 3 → 0, fifth `room_full`); `outage` 42.3 s (room `UUQMBR`: guest host in 312 ms, host back 886 ms, host id stayed `p_17fe16f8`; both cut 6.6 s, back 1573 ms, gap 101 px). Fly logs matched: `Grace expired` → `Player joined running mission` for timeout; `Player disconnected` → `Player resumed session` for rapidreload and outage; three `Player joined running mission` lines for dropin.
- **Findings (recorded; all three were fixed on 2026-12-24, see "Rejoin Menu Fix" and "Rejoin After Timeout" below):** (1) the timeout menu's rejoin notice is replaced after ~1.6–2.2 s by `OFFLINE - PRESS CREATE OR JOIN TO RETRY` when the menu's entry connection attempt fails; (2) long status lines overflow the status bar (timeout notice both sides, host restart notice right side); (3) an invite-link guest whose network returns while the menu attempt is pending auto-rejoined from the saved room code without typing; fixed: after a timeout the guest presses JOIN PARTY (code filled from the invite link) and the scenario now checks this.
- **Screenshots:** 20 PNGs in workspace `var/rejoin-shots/` (not committed), viewed by eye: reconnect pill/bar, offline teammate and toasts, timeout menu before/after settle, rejoin views, drop-in parties, room-full menu, both cut, restart menus/new lobby.
- **Limits:** local HTTP proxy cuts, not a real NIC/Wi-Fi disable; one VM/network (no two-machine test); downed and boss-hold rejoin are server tests only in the browser pass; Fly.io not restarted; no human play-test, real GPU, Firefox or Safari.

---

## Rejoin Menu Fix: Notice Stays and Status Lines Fit (2026-12-24)

Not a numbered phase and no game-rule change: the timeout notice now stays in the multiplayer menu after the entry connection attempt fails, and long status lines wrap inside the status panel. Full notes: README, "Rejoin Menu Fix: Notice Stays and Status Lines Fit (2026-12-24)"; [Phase 10 Report §12.16](PHASE_10_REPORT.md).

- **Changed:** `client/src/ui/multiplayer_menu.gd` pins `Net.last_notice` in `_pinned_notice` and shows it in `_refresh_status()` until the player presses a menu button or a new server/room message arrives; the status bar is `Rect2(160, 296, 320, 28)`. `client/src/core/ui_kit.gd` adds `wrap_text()`, `fit_text()` and `draw_text_fitted_centered()` (wrap at spaces, cut over-long words, font 8 → 6 px if needed, up to 2 lines). `get_debug_state()` reports `statusFits`, `statusLines`, `statusLineWidth`, `statusFontSize`, `pinnedNotice`. `tools/rejoin_scenarios_check.mjs` asserts the kept notice and the fit in `timeout` and `restart`.
- **Checks:** `tools/test_phase9.gd` 572 passed, 0 failed; web export `index.pck` 18,970,980 bytes, SHA-256 `0b2125fb7ab07e7325f6cc1c6144612e48c947fde29ee6af2317f1487107a5ca`.
- **Timeout scenario again (local, 96 s, RESULT OK):** left the mission 55.5 s after the cut; timeline 467 ms notice / `connecting` → 4419 ms the same notice / `offline`; `noticeKeptOffline: true`; 2 lines, widest 284 px, font 8; manual join as new `p_d8147d12` (templar), same mission seed 1847876579, gap 34 px, host moved 325 px, 12 snapshots/0.6 s, A step −55 px, `rejoined: true`.
- **Restart scenario again (local, 30.8 s, RESULT OK, port 3101, room `9NH4SU` → `P9FVTE`):** menus 2402/2511 ms, `room_not_found`; host notice 2 lines (widest 288 px) fits, guest notice 1 line (234 px) fits; new party joined.
- **Screenshots (viewed by eye):** `var/rejoin-shots-fix/` (workspace, not committed): timeout menu at return and after settle, rejoin views, restart menus and new lobby; JSON `local_fix_timeout.json`, `local_fix_restart.json`.
- **Limits:** other rejoin scenarios not re-run; the invite-link auto-rejoin finding was fixed later the same day ("Rejoin After Timeout" below); the hosted copies were updated later the same day ("Hosted Copies Updated — Rejoin Fix Build" below); real GPU, Firefox, Safari not checked.

## Rejoin After Timeout: Invite-Link Guest Presses JOIN PARTY (2026-12-24)

Not a numbered phase and no game-rule change: after the 55 s reconnect window every player, an invite-link guest included, rejoins the running mission only after pressing JOIN PARTY. Full notes: README, "Rejoin After Timeout: Invite-Link Guest Presses JOIN PARTY (2026-12-24)"; [Phase 10 Report §12.17](PHASE_10_REPORT.md).

- **Changed:** `client/src/net/net.gd` `_tick_reconnect()` clears `resume_token`, `_hello_resume_token`, the tab resume token and the saved room on timeout, so the next welcome (`resumed: false`) does not call `_attempt_rejoin()`. `client/src/ui/multiplayer_menu.gd` reads the pinned notice first; with a notice an invite link only fills the ROOM CODE field and `_auto_join_armed` stays false (`get_debug_state()` adds `autoJoinArmed`). A fresh invite-link visit still auto-joins.
- **Tool:** `tools/rejoin_scenarios_check.mjs` `timeout` now uses an invite-link guest, restores the network while the menu entry connection is pending, waits 3 s idle and asserts no auto-rejoin, no pending rejoin, no saved room, the pinned fitting notice and the invite code in the field; JOIN PARTY is pressed without typing.
- **Checks:** `node --check` OK; `tools/test_phase9.gd` 572 passed, 0 failed; web export `index.pck` 18,971,172 bytes, SHA-256 `188ec5a49e6bb53234c42d1a0c4b3380a038ea43f4a517807a7520e157709334`.
- **Timeout scenario (local, 91.4 s, RESULT OK):** left the mission 59.3 s after the cut; timeline 0 ms notice|`connecting` → 3361 ms notice|`connected`; idle 3172 ms with no auto-rejoin; `roomMeta: {}`, `rejoinPending: false`, room code `4UJAMX` filled; notice 2 lines (284 px) fits; host saw 1 player; JOIN PARTY (no typing) rejoined as new `p_b66fe6d9` (templar), same mission seed 2002852494, gap 34 px, host moved 283 px, 14 snapshots/0.6 s, A step −61 px, `rejoined: true`.
- **Restart scenario again (local, 31.7 s, RESULT OK, port 3101):** room `8MRXKY` → `AZB6DJ`, menus 2439/2500 ms, `room_not_found`; `NO PARTY EXISTS WITH ROOM CODE 8MRXKY. CHECK THE CODE AND TRY AGAIN.` on both in 2 lines (fits); guest code field held `8MRXKY` (invite) with no auto-join; new party joined.
- **Screenshots (viewed by eye):** `var/rejoin-shots-invite/` (workspace, not committed): timeout menu at return and after settle, rejoin views, restart host/guest menus, new lobby; JSON `local_timeout_invite.json`, `local_restart_invite.json`.
- **Limits:** `ingrace`, `rapidreload`, `dropin` and `outage` not re-run; page reload after a timeout not run in the browser; real GPU, Firefox, Safari not checked. The hosted copies were updated to this build later the same day ("Hosted Copies Updated — Rejoin Fix Build" below).

## Hosted Copies Updated — Rejoin Fix Build (2026-12-24)

Not a numbered phase and no code change: all hosted copies now serve the rejoin fix build `index.pck` 18,971,172 bytes, SHA-256 `188ec5a49e6bb53234c42d1a0c4b3380a038ea43f4a517807a7520e157709334` (same as the local export; includes the §12.16 and §12.17 rejoin fixes); `index.wasm` 32,012,415 bytes, SHA-256 `ff9a6dd128625680e56144c68144397c3ae8118f7b4af23ade85e5adee4446e0`. Full notes: README, "Hosted Copies Updated — Rejoin Fix Build (2026-12-24)"; [Phase 10 Report §12.18](PHASE_10_REPORT.md).

- **Freebuff:** site payload rebuilt with `node site/build_site.mjs`; production deploy `yyg-site-deploy-20261224-invite-01` (12:13 UTC, published) and preview deploy `yyg-site-deploy-20261224-invite-prev-01` (12:13 UTC, published); served `index.pck` and joined `index.wasm` match; `/healthz` OK.
- **GitHub Pages:** `deploy-pages.yml` run 86 (`workflow_dispatch` on `main` `66aa8bc7`, success); served `index.pck` and `index.wasm` match.
- **Fly.io:** `fly deploy --ha=false --remote-only`; machine `4d891d2dea93e8` version 34 (`iad`) started 12:14 UTC, 1 check passing, `/healthz` OK; served `index.pck` matches.
- **Live timeout scenario on the Fly.io link (92.2 s, RESULT OK):** invite-link guest (room `ZEUT52`), left the mission 59 s after the cut; pending connect → connected at 4271 ms; idle 3115 ms with no auto-rejoin; `roomMeta: {}`, `rejoinPending: false`, room code `ZEUT52` filled; notice 2 lines (284 px) fits; JOIN PARTY (no typing) rejoined as new `p_130178f8` (templar), same mission seed 1587845320, gap 34 px, host moved 283 px, 12 snapshots/0.6 s, A step −68 px, `rejoined: true`.
- **Live load check (headless Chromium):** Freebuff production, preview and GitHub Pages each reached the main menu (`version=1.0.0`, `phase=10`, seven buttons), no page errors.
- **Screenshots (viewed by eye):** `var/hosted-invite-shots/` (workspace, not committed): timeout menu at return and after settle, rejoined guest view, host view; JSON `fly_timeout_invite.json`.
- **Limits:** other rejoin scenarios not re-run on the live links; multiplayer not checked on the Freebuff, preview and GitHub Pages copies; real GPU, Firefox, Safari not checked.

## Hosted Copies Updated — First-Camp Frame Rate Build (2026-12-24)

Not a numbered phase and no code change: the Fly.io link served the co-op first-camp frame rate build (`index.pck` 18,964,340 bytes, SHA-256 `eeacaadc53003b004ad40ec6cd99141906937dcf5285d38d50e22bfd48233ac4`, same as the local export); Freebuff and GitHub Pages served the tutorial build (`e2dca13b…`, 18,948,248 bytes) until all copies were updated to the rejoin fix build `188ec5a4…` ("Hosted Copies Updated — Rejoin Fix Build" above).

- **Fly.io:** deployed 2026-12-24 01:40 UTC, Machine `4d891d2dea93e8` healthy, `/healthz` OK, served `index.pck` matches.
- **Two-player session on the Fly.io link (host Archer `p_13ddf37f`, guest Templar; cloud Chromium, virtual GPU, host tab + guest in its own window; `window.__realmbreakers.perf` sampled every 100 ms on both pages):** CREATE PARTY → invite link → guest joins → both READY → START MISSION → cutscene skipped → Bandit Territory (x 96 / 142).
  - **Spawn (no enemies):** host 29 fps median (27–30), 18 draw calls (max 38), 889 primitives; guest 29 fps median (27–31), 18 draw calls (max 38), 889 primitives.
  - **First camp with enemies** (6 s window; 7 bandits alive, 3–4 in view, both firing; host downed in the last ~1.9 s, guest up): host 19 fps median (16–21), 29 draw calls median (21 low, 55 max), 1,257 primitives median; guest 18 fps median (17–20), 29 draw calls median (21 low, 51 max), 1,255 primitives median.
  - **Earlier 8 s fight window in the session** (3 in view; both heroes downed partway → MISSION FAILED on both pages → RETRY from the checkpoint): host 22 fps median (20–25), 23 draw calls median (18–67); guest 23 fps median (21–24, 17 min), 22 draw calls median (16–66); 1,380 / 1,350 primitives median.
  - Idle frames 16–18 draw calls (cached HUD), HUD-redraw frames 45–67.

Limits: both clients on one VM with one virtual GPU (a single page on this VM measured 41–43 fps in the camp in the local rig check); a background tab renders no frames, so the guest ran in a separate window; a desktop GPU, a full Mission 1 on the new build, and Freebuff / GitHub Pages on the new build were not checked.

---

## Hosted Copies Updated — Tutorial Build (2026-12-24)

Not a numbered phase and no game-rule change: Fly.io, Freebuff and GitHub Pages served the web export rebuilt from `main` (`ef98a3b`); `index.pck` 18,948,248 bytes, SHA-256 `e2dca13b10f7eeadef709822f9de53eeb1e4db01b76a1000b534412500b58546` (Fly.io was updated again later on 2026-12-24 to `eeacaadc…`, see the section above; later all copies were updated to the rejoin fix build `188ec5a4…`, see "Hosted Copies Updated — Rejoin Fix Build" above). Full notes: README, "Hosted Copies Updated — Tutorial Build (2026-12-24)".

- **Previous build:** the hosted `index.pck` of 2026-12-23 (`05ee8d1c…`, 18,959,812 bytes) already contained the tutorial code; the rebuilt pck differs only in `src/core/ui_kit.gdc` and `src/ui/boss_cutscene_overlay.gdc` (the 2026-12-23 test-repair changes, no browser-play change). The site payload was rebuilt with `node site/build_site.mjs`.
- **Fly.io:** version 30, deployed 2026-12-24 00:33 UTC, Machine `4d891d2dea93e8` (`iad`) started, health check passing, `/healthz` OK, served `index.pck` matches the local build.
- **Freebuff:** production deploy `yyg-site-deploy-20261224-tut-01` (00:33 UTC, published); served `index.pck` matches, `index.wasm` 32,012,415 bytes in two chunks.
- **GitHub Pages:** `deploy-pages.yml` run 65 (`workflow_dispatch`, 00:33:55 UTC, success 00:34:29 UTC); served `index.pck` matches (the workflow copies the build from the Freebuff site).
- **Live check — tutorial on the Fly.io link (cloud Chromium, desktop viewport, 16–25 FPS, real clicks and keys):** main menu TUTORIAL → hero select `tutorial` → Archer → START TUTORIAL → completed all seven steps (MOVE, JUMP, ATTACK, ABILITY, BLOCK, DASH, PEDESTAL) → "TUTORIAL COMPLETE" panel (PLAY MISSION 1 focused, SKIP TUTORIAL hidden) → REPLAY TUTORIAL → step 1/7 again → SKIP TUTORIAL → "TUTORIAL SKIPPED" panel → RETURN TO MENU → main menu; no page errors.
- **Live check — Freebuff and GitHub Pages:** main menu TUTORIAL → hero select → START TUTORIAL → step 1/7 MOVE → held D → step 2/7 JUMP; no page errors.

Limits: the full seven-step run was done on the Fly.io link only; Freebuff and GitHub Pages were checked to step 2/7; multiplayer on the new build, a real phone, sound and a screenshot were not checked.

---

## Stale Headless Test Suites Repaired (2026-12-23)

Not a numbered phase and no game-rule change: the older headless test suites were repaired after the cutscene videos changed the Mission 1 start and the boss intro/death flow. Full notes and counts: README, "Stale Headless Test Suites Repaired (2026-12-23)".

- **Boss video overlay in headless runs (`client/src/ui/boss_cutscene_overlay.gd`):** when `DisplayServer.get_name() == "headless"` the overlay closes at once with state `"unavailable"` (it no longer "plays" the 30.5 s arrival / 32.5 s defeat videos with no picture). The mission then starts the boss fight at once and opens the result screen when the win rule is met, as it already does when a video is missing or cannot start.
- **`UiKit` in `-s` test scripts (`client/src/core/ui_kit.gd`):** `draw_fps()` reads the `Settings` autoload from the scene tree instead of by name, so the global class compiles before the autoloads exist in a `-s` run.
- **Test fixes:** `tools/test_phase6.gd` (523 passed, 0 failed; was 309 / 101), `tools/test_actions.gd` (154 / 0; was 105 / 49), `tools/test_phase9.gd` (572 / 0; was 487 / 20) and `tools/test_phase7.gd` (428 / 0; was 386 / 38) now set `cutsceneDone: true` on the solo Mission 1 payload; the mission interface test in `test_phase9.gd` first checks the `cutscene` navigation, then starts the mission after the cutscene. `test_phase6.gd` verifies the headless video flow at the boss (arrival and defeat overlay closed `unavailable`) and then runs its win-rule checks (boss dead with 2/4 civilians → no result screen; 4/4 → MISSION SUCCESS; second run with 4/4 → success again), walks the hero into the `enter`-triggered waves (`forest_trail_2`, `ambush_2`, `ambush_3`) and expects Next Mission → Mission 2. `tools/test_mission2.gd` (585 / 0) waits for the boss fight at the hall threshold instead of the in-engine cinematic.
- **No regression seen:** `tools/test_menu.gd` 46 / 0, `tools/test_tutorial.gd` 133 / 0, `tools/test_feedback.gd` 201 / 0, `tools/test_replay_rewards.gd` 214 / 0.

Limits: the video overlays were not viewed in a browser in this pass (real playback is unchanged; only the headless branch was added); the other headless suites were not re-run.

---

## Mission 4 — The Temple of Mirrors (content drop, 2026-12-25)

Not a numbered phase: Mission 4 on the Mission 3 pipeline (requested as "create mission 4"). Data (faction `gorgons`: Petrified Guardian, Gorgon Stalker, Petrified Sentinel, boss Thyria with six attacks and two phases; 12 sections, 16 waves = 62 spawns + boss at 2.0× HP; 3 mirror-beam lanes with the new kind `mirror_beam`; 4 captured travellers; slice `m4_mirror_slice`), sprite palette variants, procedural temple_of_mirrors theme, tests and browser check. Cutscene videos added 2026-12-25 (`mission_4_intro` 53 s, `mission_4_boss_thyria` 31 s, `mission_4_boss_defeat` 42 s, 11 generated panels; captions aligned with the Narrative Bible and 3 panels replaced in the 2026-12-25 review pass); the in-engine `thyria_intro` 5.4 s and the 3.8 s Eye of Truth clue stay as fallbacks. Mission 3 `nextMissionId` → Mission 4; Mission 4 ends in MORE MISSIONS COMING SOON and hooks the Skyreach Peaks (Mission 5). Hosted copies (Fly.io, Freebuff, GitHub Pages) and GitHub `main` were updated with the Mission 4 cutscene build on 2026-12-25 (served `index.pck` SHA-256 `bab18ac6…` on all four links); see [PHASE_18_REPORT.md](PHASE_18_REPORT.md) §12. Full report: [PHASE_18_REPORT.md](PHASE_18_REPORT.md).

## Mission 3 — The Forgotten Graveyard (content drop, 2026-12-24)

## Enemy health halved (2026-12-24)

Not a numbered phase and no code change: base HP of all 8 non-boss enemies in `shared/data/enemies.json` was halved (Bandit Swordsman 55 → 27.5, Bandit Archer 40 → 20, Bandit Brute 160 → 80, Bandit Commander 220 → 110, Mercenary Halberdier 110 → 55, Mercenary Crossbowman 60 → 30, Skeleton Warrior 90 → 45, Bone Archer 55 → 27.5); `client/data/` was synced. Boss HP is unchanged (Rusk 1800, Kael Vorn 2200, Vespera 2400). Damage, AI, scaling factors and game rules are unchanged. Full notes and checks: README, "Enemy Health Halved (2026-12-24)". All four hosted links serve the new build (`index.pck` SHA-256 `7b856fbd…`); the live check on each link showed Mission 2 wave 1 at 82.5 / 45 HP.

## Mission 1 and Mission 2 play check on halved enemy health (2026-12-24)

Not a numbered phase and no game change: a bot (real input events only, state feed `window.__realmbreakers`) played Mission 1 and Mission 2 on the halved-health production build with the Templar. Hits to kill measured: Bandit Swordsman 4 (3 with a crit), Bandit Archer 3 (2), Bandit Brute 10, Bandit Commander 14–15, Mercenary Halberdier 6 (5), Mercenary Crossbowman 3 (2) — half the hits of the old health. Waves of 3–5 enemies clear in 12–25 s with 15–90 damage; hot spots for a solo Templar: the Mission 1 ambush (12 enemies pulled at once, 6 deaths), `outer_camp_3` (153 damage, 90 → 5 HP) and Mission 2 halberdier groups (190–270 damage per group, respawn at 60 HP with no potion refill → death loop; 8 deaths in 425 s). Neither mission was completed by the bot; bosses were not reached. Bug found and not fixed: after dying on the `cave_deck` in Mission 1 (`mission.gd` line 2562 / 2616 / 2621) the hero respawns at `ground_y` inside the deck column (x 10120–10200) and cannot jump out (48 px against a 45.3 px apex). Full notes: README, "Mission 1 and Mission 2 Play Check on Halved Enemy Health (2026-12-24)".

## Mission 3 cutscene review and fixes (2026-12-24)

Not a numbered phase and no game-rule change: all Mission 3 cutscene panels were checked against `docs/NARRATIVE_BIBLE.md`, the hero data and the canonical hero sheet, and corrected (4 panels replaced, 1 repaired in place, 1 new panel `vespera_crypt_entry` for the first shot of the Vespera arrival video, 3 kept). The three Mission 3 videos were re-rendered with the same 53.0 / 31.0 / 35.0 s durations; captions and title cards are unchanged; no data change. Full notes: README, "Mission 3 Cutscene Review and Fixes (2026-12-24)"; checks and hosted copies: [PHASE_17_REPORT.md](PHASE_17_REPORT.md) §12.

## Mission 2 terrain fix — undercroft pillar (2026-12-24)

Not a numbered phase and no code change: the Mission 2 solid `undercroft_pillar` (x 6440–6476) was 50 px high, more than the 45.3 px jump apex, and blocked the undercroft path. Its top was lowered to y 292 (28 px high); `client/data/` was synced and `tests/data.test.mjs` now checks that every Mission 2 solid is jumpable (<= 42 px) except the stair-connected undercroft deck. Web export rebuilt (`index.pck` 47,014,224 bytes, SHA-256 `b853a5d9…`) and all hosted copies updated. Details: README, "Mission 2 Terrain Fix — Undercroft Pillar (2026-12-24)"; [PHASE_11_REPORT.md](PHASE_11_REPORT.md) §11.

## Mission 2 cutscene review and fixes (2026-12-24)

Not a numbered phase and no game-rule change: all 10 Mission 2 cutscene panels were checked against `docs/NARRATIVE_BIBLE.md`, the hero data and the canonical hero and Ashen Crown sheets, and corrected (7 panels replaced, 3 repaired in place). The three Mission 2 videos were re-rendered with the same 53.0 / 31.0 / 35.0 s durations, the Web export was rebuilt (`index.pck` 47,014,224 bytes, SHA-256 `5eab9164…`) and the hosted copies were updated. Details: README, "Mission 2 Cutscene Review and Fixes (2026-12-24)"; [PHASE_11_REPORT.md](PHASE_11_REPORT.md) §10.

Not a numbered phase: Mission 3 on the existing pipeline (after Mission 2, requested as the next content step). Full report: [PHASE_17_REPORT.md](PHASE_17_REPORT.md).

Delivered:

- **Mission chain:** Mission 2 `nextMissionId` → `mission_3_forgotten_graveyard`; Mission 3 `nextMissionId` null (ends in More Missions Coming Soon). The solo NEXT MISSION button loads Mission 3; the online vote loads Mission 3 with the co-op slice `m3_graveyard_slice`.
- **Enemies (undead faction):** Skeleton Warrior (heavy melee: Rusted Blade, Grave Cleave) and Bone Archer (ranged kiter: Bone Shard). 16 waves = 62 spawns (36 + 26), 1.8× HP in the full mission.
- **Hazard lanes (new kind `grave_fire`):** Grave Mist, Green Flames and Grave Procession; green flame visuals and grave-fire HUD hints/toasts on the existing lane system. Solo only; Mission 2 arrow-volley text unchanged.
- **Boss:** Vespera, the Necromancer Queen (2400 HP, six attacks, phase 2 at 50 % HP with Undead Army and Death Nova, arrival cutscene `mission_3_boss_vespera`, defeat cutscene `mission_3_boss_defeat` with the ancient tablet and the Temple of Mirrors line; the 5.4 s in-engine `vespera_intro` and the 3.8 s clue stay as fallback data).
- **Level:** 12 sections, 4 captured scholars, 10 loot containers, 17 solids (two Catacombs stairs), procedural green-flame graveyard backdrop per section in `mission_world.gd`, data-driven text.
- **Art:** 3 new palette-variant sprite sets (`skeleton_warrior`, `bone_archer`, `vespera`) via `art_src/m3_export.py`; preview `docs/art/mission3_preview.png`.
- **Cutscenes (added 2026-12-24):** intro `mission_3_intro` (53 s, skippable), Vespera arrival `mission_3_boss_vespera` (31 s, skippable, online hold 45 s) and Vespera defeat `mission_3_boss_defeat` (35 s, skippable); 8 generated panels, 3 scripts in `art_src/cutscenes/make_mission_3_*.py`; see [PHASE_17_REPORT.md](PHASE_17_REPORT.md) §10.
- **Checks:** server `npm test` 162 tests: 161 pass, 1 skipped (PostgreSQL), 0 fail; `tools/test_mission3.gd` 622 / 0; `tools/test_mission2.gd` 614 / 0; `tools/test_phase6.gd` 525 / 0; Web export exit 0 (`index.pck` 46,878,928 bytes, SHA-256 `5c06b69d8e0b63aebafa19cf82f3bfcbdb050be6890fcb1ed7ab7aa34f655f36`); browser cutscene-flow check RESULT OK (123.3 s) and full-win cutscene check RESULT OK (84.3 s) on the local export; 31 screenshots in `docs/art/mission3_browser_*.png`.
- **Limits:** cutscene videos are silent; hazards solo only; co-op slice has no boss, hazards or boss cutscene; no medal/weekly rules for Mission 3 yet. Hosted copies (Fly.io, Freebuff, GitHub Pages) were redeployed with the Mission 3 cutscene build on 2026-12-24 (site worker fixed to join 3 pck chunks); see [PHASE_17_REPORT.md](PHASE_17_REPORT.md) §11.

Gate: Mission 3 is playable from Mission 2 Next Mission to MISSION SUCCESS and MORE MISSIONS COMING SOON, with tests and browser evidence delivered. Status: **delivered for review**.


---

## Cross-Phase Dependencies and Approval

```text
Phase 0 (architecture + browser/server link)
   └─► Phase 1 (browser shell, menu, movement)
          └─► Phase 2 (combat and abilities)
                 └─► Phase 3 (heroes + selection)
                        └─► Phase 4 (bandits + civilians)
                               └─► Phase 5 (authoritative multiplayer)
                                      └─► Phase 6 (Mission 1 + boss)
                                             └─► Phase 7 (loot + progression)
                                                    └─► Phase 8 (production art)
                                                           └─► Phase 9 (UI + audio + polish)
                                                                  └─► Phase 10 (balance + deploy)
```

Some supporting work overlaps naturally (for example, shared data updates, UI theme building and VFX hooks), but a phase is not marked complete until its own listed checks pass. Any change to the master scope is documented here and in the phase report before work starts.
