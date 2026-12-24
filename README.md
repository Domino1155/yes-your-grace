# Yes, Your Grace! — Fantasy Co-op Run-and-Gun (formerly working title "Realmbreakers")

A 1–4 player cooperative 2D side-scrolling action game built with **Godot 4.8** for the **browser**, with an authoritative **Node.js 24 + TypeScript** multiplayer server. Inspirational target: modern pixel art with Metal Slug energy.

> **Current status: Phase 10 complete — release 1.0.0 delivered for approval; Mission 2 "Blackthorn Fortress" content drop delivered for review (2026-12-23, see the [Mission 2 Report](docs/PHASE_11_REPORT.md)); Mission 1 replay rewards — medals, rank and weekly best-time list — delivered for review (2026-12-23, see the [Replay Rewards Report](docs/PHASE_12_REPORT.md)); cross-browser smoke test in Chromium, Firefox and Edge and a sound check done (2026-12-23, see the [Cross-Browser and Sound Report](docs/PHASE_14_REPORT.md)); accounts, cloud saves and a real database with backups delivered for review (2026-12-23, see the [Accounts, Cloud Saves and Database Report](docs/PHASE_15_REPORT.md)). The game is not declared finished: see the [Phase 10 Report](docs/PHASE_10_REPORT.md) §12 for what was not verified.**
> The repository contains the exported browser prototype: the Phase 1 shell (loading screen, pixel-art main menu, settings with local persistence, character selection, placeholder hero on a test level, side-scrolling camera, configurable input), the Phase 2 combat framework and combat arena (data-driven statistics, health, mana, cooldowns, melee, projectiles, area effects, crits, knockback, damage over time, downed and revive, ten abilities, temporary buffs, a combat HUD and a playable test arena), the Phase 3 hero roster (five playable heroes, animated character selection, Mission 1 solo slice with practice targets), the Phase 4 bandit faction and civilian rescue system (four bandit archetypes with AI, a 4-wave Mission 1 encounter, captured civilians, rope-only damage, data-driven rewards) Phase 5 online multiplayer for 1–4 players (party menu, room codes and invite URLs, lobby, authoritative server simulation, prediction and interpolation, downed state, normal and potion revive, mission failure/complete, retry, disconnect grace and resume), and Phase 6: the complete playable Mission 1 "Bandit Territory" (12 sections, 18 fixed waves with 71 bandits, 4 civilian rescues, 14 loot containers, parallax forest / camp / cave / bridge / ruin environment, the 5.4 s boss intro cinematic, the two-phase boss fight against Rusk, the Bandit Captain with seven attacks, the Mission Success screen, the reusable MissionProgression manager and the Next Mission flow with MORE MISSIONS COMING SOON), the Phase 8 production art pass (hero showcase loops, a 37-effect VFX sprite set wired into Mission 1, the Combat Arena and the online FX layer, pinned import settings, asset inventory), and the Phase 9 polish pass (51 generated audio files — menu / exploration / combat / boss music, victory and defeat jingles, forest and hall ambience, 43 SFX — driven by the `Audio` autoload that starts only after a player gesture; animated main menu, character select, lobby portraits and HUD OBJECTIVE strip; the solo MISSION FAILED screen with Retry Mission and Return to Main Menu; fade transitions, F11 fullscreen, keyboard, mouse and controller checks in the browser). Audio is synthesised chiptune (not recorded music or voice), and the remaining procedural art items are listed in the [Asset Inventory](docs/ASSET_INVENTORY.md).

## Play Online — One Link (Fly.io)

**Game link:** **https://yes-your-grace-coop.fly.dev/**

The browser game and the co-op server run together in one Fly.io app (`yes-your-grace-coop`: one 512 MB Machine in `iad`, with the 1 GB volume `coop_data` for player profiles). No `?ws=` parameter and no local setup are needed.

1. Open the game link and press ENTER.
2. Choose **MULTIPLAYER**, type your name and press **CREATE PARTY**.
3. Press **COPY LINK** and send the invite link (`https://yes-your-grace-coop.fly.dev/?room=CODE`) or the 6-character room code to your friends (1–4 players).
4. Each friend opens the link, presses ENTER and joins the party automatically. Pick heroes, press **READY UP**; the host presses **START MISSION**.

Online rooms run the full Mission 1 (`m1_bandit_territory`, "Bandit Territory": 12 sections, 18 waves, 4 civilians, 14 containers, boss Rusk). The 4-wave slice (`m1_forest_road_slice`) stays in `encounters.json` only as a short layout for the legacy tests. The online HUD shows a boss bar when a boss is alive (`mp_mission.gd`). Its layout is compact: a top-left hero panel (HP, mana, stamina, potions, ability state), up to three small teammate tabs with name and HP bar only, one buff line under them, the mission panel, a net pill and centred toasts and control hints; there is no second hero tab at the bottom of the screen. The mission HUD (solo mission, arena and online co-op) has MUSIC ON/OFF and SFX ON/OFF buttons: they mute the Music bus or the SFX bus for the session (master volume, music and SFX sliders keep their values). The page connects to `/ws` on its own origin (`net.gd`: `window.location.origin` when `?ws=` is absent).

Redeploy from a full project root (`server/`, `shared/`, `client/build/web`, `Dockerfile`, `.dockerignore`, `fly.toml`):

```bash
fly apps create yes-your-grace-coop                  # first time only
fly volumes create coop_data --region iad --size 1   # first time only
fly deploy --ha=false --remote-only
fly scale count 1
```

Keep one Machine only (rooms live in memory). The Fly.io free plan needs a payment card. The GitHub Pages and Freebuff copies stay live, and can connect to this server with `?ws=wss://yes-your-grace-coop.fly.dev/ws`.

## Story Cutscenes (Mission Intro, Boss Arrival and Boss Defeat Videos)

Each level can start with a short story video that explains the plot. The data lives in `shared/data/missions.json` (and `client/data/missions.json`) under `missions[].cutscene`: `{id, video, durationSeconds, skippable}`. A mission without a `cutscene` entry starts straight away, so a new mission only needs its own `.ogv` file and a `cutscene` entry to get its own intro video.

- **Mission 1 — Bandit Territory** plays `res://assets/video/mission_1_intro.ogv` (Ogg Theora, 640 × 360, 15 fps, 51.5 s, about 4.3 MB, silent; the screen music plays over it). Scenes: Eldoria and its castle → the King in his throne hall → the dragon Drakmor over Dreadmaw → the bandits on the northern road → the five heroes → the black crown with five burning points (the Ashen Crown) → the Mission 1 title card. All captions are in the video.
- **When it plays:** solo: Play Solo → hero select → briefing → **BEGIN MISSION** → the video → the level starts at once (briefing and the section 1 story card are skipped). Online co-op: lobby → **START MISSION** → both players see the video (each player can skip on their own) → the mission opens with the full Mission 1. Retry and Replay do not repeat the video. A page resume into a running online mission skips the video.
- **Skip:** any key, mouse click or gamepad button (also ESC). A small "ANY KEY OR CLICK TO SKIP" hint sits in the bottom-right corner. If the video file is missing or cannot start, the screen moves on after 2.5 s and the level starts normally.
- **Code:** `client/src/ui/cutscene_screen.gd` (the `cutscene` screen in `app.gd`), `MissionProgression.cutscene_of()` in `client/src/core/mission_progression.gd`, `mission.gd` (`_begin_mission` / `_start_mission_now`) for solo and `app.gd` (`_route_mp_mission`) for co-op.
- **Rebuild the Mission 1 video:** `python art_src/cutscenes/make_mission_1_cutscene.py` (needs Pillow, numpy and ffmpeg with libtheora, for example the `imageio-ffmpeg` package; `FFMPEG=/path/to/ffmpeg` overrides). Story panels are in `art_src/cutscenes/panels/`; the contact sheet of key frames is `docs/art/cutscene_mission_1_review.png`.

### Boss Arrival Cutscene (Rusk)

When the Mission 1 boss arrives, a second story video plays on top of the fight: `res://assets/video/mission_1_boss_rusk.ogv` (Ogg Theora, 640 × 360, 15 fps, 30.5 s, about 3.9 MB, silent; the boss music plays over it). It follows `docs/NARRATIVE_BIBLE.md`: the heroes enter the great bandit fortress → Rusk sits on a throne of stolen weapons and treasure → he stands up, laughs and raises his cleaver → *"So the King sends his little heroes to clean up his mess?"* → *"You're a long way from home. Perhaps I'll send your heads back as a gift!"* → title card **RUSK, THE BANDIT CAPTAIN — WARLORD OF THE DREADMAW ROAD**. All captions are in the video.

- **Data:** `shared/data/encounters.json` (and `client/data/encounters.json`) under `encounters[].boss.cutscene`: `{id, video, durationSeconds, skippable, holdSeconds}`. An encounter without `boss.cutscene` keeps the short in-engine boss intro.
- **Solo:** the video plays full screen over the frozen arena when the boss wave triggers. The fight starts (boss bar, boss AI) when the video ends or the player skips it; the 5.4 s in-engine intro is replaced by the video.
- **Online co-op:** when the boss wave spawns, the server freezes the whole fight (snapshot `mission.bossIntro.active`) until every connected player finished or skipped the cutscene (client message `mission.boss_cutscene`) or `holdSeconds` (45 s) runs out. Each player skips on their own; a player who skipped waits in the frozen arena for the others, then both fight.
- **Skip:** any key, mouse click or gamepad button after 0.35 s (same hint as the mission intro). If the video is missing or cannot start, the overlay closes after 2.5 s and the boss fight starts normally.
- **Code:** `client/src/ui/boss_cutscene_overlay.gd`, `mission.gd` (`_start_boss_intro`, `_on_boss_cutscene_finished`), `mp_mission.gd` (`_show_boss_cutscene`, `_on_snapshot`), `net.gd` (`send_boss_cutscene_done`), `server/src/sim/mission.ts` (`bossIntroHold`, `ackBossCutscene`), `server/src/lobby/RoomManager.ts` (`confirmBossCutscene`), `shared/protocol/v2.ts` (`mission.boss_cutscene`, snapshot `mission.bossIntro`).
- **Rebuild the boss video:** `python art_src/cutscenes/make_mission_1_boss_cutscene.py`; the shared renderer is `art_src/cutscenes/cutscene_kit.py`; the contact sheet of key frames is `docs/art/cutscene_mission_1_boss_review.png`.

### Boss Defeat Cutscene (Rusk)

When Rusk dies, a third story video plays before the mission result: `res://assets/video/mission_1_boss_defeat.ogv` (Ogg Theora, 640 × 360, 15 fps, 32.5 s, about 3.2 MB, silent; the victory music plays over it). It follows `docs/NARRATIVE_BIBLE.md`: Rusk falls to his knees and laughs → *"You think this is about gold?"* → *"Fools... We were paid to keep everyone away from the northern road."* → he throws a black metal insignia onto the ground; it bears the symbol of the Ashen Crown → *"The commander... he has the orders... Find him at Blackthorn Fortress..."* → Rusk dies → title card **RUSK HAS FALLEN — THE ROAD TO BLACKTHORN FORTRESS**. All captions are in the video.

- **Data:** `shared/data/encounters.json` (and `client/data/encounters.json`) under `encounters[].boss.defeatCutscene`: `{id, video, durationSeconds, skippable}`. An encounter without `boss.defeatCutscene` shows the mission result as before.
- **Solo:** when the boss dies, the video plays full screen first; the **MISSION SUCCESS** screen (with the reward and clue summary) opens when the video ends or the player skips it.
- **Online co-op:** the server rules do not change. When the `mission.result` message reports success, each player sees the video first; the **MISSION COMPLETE** screen opens after that player's video ends or is skipped. Each player skips on their own.
- **Skip:** any key, mouse click or gamepad button after 0.35 s (same hint and overlay as the arrival cutscene). If the video is missing or cannot start, the overlay closes after 2.5 s and the result screen opens.
- **Code:** `client/src/ui/boss_cutscene_overlay.gd`, `mission.gd` (`_boss_defeat_cutscene`, `_on_boss_death`, `_on_boss_cutscene_finished`, `_finish_boss_defeat_cutscene`), `mp_mission.gd` (`_boss_defeat_cutscene`, `_on_result`, `_on_boss_cutscene_finished`, `_show_result_overlay`).
- **Rebuild the defeat video:** `python art_src/cutscenes/make_mission_1_boss_defeat_cutscene.py`; panels `art_src/cutscenes/panels/rusk_kneel.jpg` and `insignia.jpg`; the contact sheet of key frames is `docs/art/cutscene_mission_1_boss_defeat_review.png`.

## Phase 1 result

The exported Godot 4.8 Web build (WASM + WebGL 2.0, Compatibility renderer, single-threaded) was served by the Phase 0 server, opened in Chromium and checked end to end: loading → main menu → multiplayer menu → settings → credits → Play Solo → character select → test level (movement, jumping, platforms, one-way decks, pit respawn, actions, camera) → pause menu. Settings persist across reloads in `localStorage`. The full results are in the [Phase 1 Report](docs/PHASE_1_REPORT.md).

- Browser results: [docs/evidence/phase-1-browser-results.json](docs/evidence/phase-1-browser-results.json)
- Automated checks: [docs/evidence/phase-1-automated.txt](docs/evidence/phase-1-automated.txt)
- Screenshots: [docs/evidence/](docs/evidence) (`phase-1-*.png`)
- Full report: [docs/PHASE_1_REPORT.md](docs/PHASE_1_REPORT.md)

Phase 0 is preserved: the connection proof scene is unchanged and its tests still pass.

## Phase 2 result

The combat and ability framework is built as a pure-logic core in [`client/src/combat/`](client/src/combat) (no scene nodes, no hero or enemy values inside) and proven by a playable **COMBAT ARENA** in the exported browser build. All numbers come from `shared/data/` (`balance.json`, `heroes.json`, `buffs.json` and the new `training.json`). The approved 2026-12-21 rules are implemented: mouse-cursor aiming, one right-click ability at the cursor area (clamped to range), cooldown plus mana cost on every ability, the Templar's **Shield** and the Healer's **Heal**. All Phase 1 systems still work and were re-checked in the browser.

- **Automated:** 885 headless combat checks (21 sections), 13 server/data tests, data validation and input map check — all passing.
- **Browser:** Templar melee and Shield, shield absorption, cooldown block, dummy kill and respawn, potions, pause/reset/exit, three buff pedestals (activation, refresh block, expiry, stat removal), Archer downed and revive, Archer arrows and Volley, Berserker Enrage, Healer Heal and Radiant Bolt, Mage Ice Blast freeze and Fireball, Phase 1 regression. No console errors.
- Full results: [Phase 2 Report](docs/PHASE_2_REPORT.md), [browser results](docs/evidence/phase-2-browser-results.json), [combat test log](docs/evidence/phase-2-combat-tests.txt), [server data tests](docs/evidence/phase-2-server-data-tests.txt), screenshots in [docs/evidence/](docs/evidence) (`phase-2-*.png`).

![Combat arena](docs/evidence/phase-2-arena-templar.png)

## Phase 3 result

All five heroes (Archer, Templar, Berserker, Healer, Mage) are playable with their own statistics, primary attack, right-click ability, animations and visuals from `shared/data/heroes.json`. The character selection screen has a 3× animated showcase stage, hover info (role, HP, Damage, Mana, primary, ability), clear selection confirmation and Start to Mission 1 solo. Verified: 1082 headless Phase 3 checks, 885 combat regression checks, 13 server tests, and browser runs of all five heroes in the Web build.

- Full results: [Phase 3 Report](docs/PHASE_3_REPORT.md), [tests](docs/evidence/phase-3-tests.txt), [browser results](docs/evidence/phase-3-browser-results.json), screenshots in [docs/evidence/](docs/evidence) (`phase-3-*.png`).

## Phase 4 result

Four bandit archetypes (Swordsman, Archer, Brute, Commander) run on one data-driven AI state machine (`EnemyAI`): patrol, detection, pursuit, telegraphed attacks, reposition, special abilities (Ground Slam, Rallying Cry, Throwing Knife), damage reactions and death. Mission 1 now runs a 4-wave encounter with four captured civilians. Attacks damage only the rope; breaking it plays the rescue animation, shows the interaction indicator, and Interact grants one data-driven reward (potion or temporary buff, with a buff reroll when potions are full). Rescue events, snapshots and remote-state entry points are ready for Phase 5 multiplayer.

- **Automated:** 833 Phase 4 headless checks (12 sections), 1082 Phase 3 regression checks, 885 combat regression checks, 13 server tests, data validation and input map check — all passing.
- **Browser:** real-input run of the Web build: all 4 waves cleared, all 4 ropes broken, 4 civilians rescued (Wind Step buff + potions), second Interact refused (`ALREADY RESCUED`), pause and mission reset. Brute Ground Slam, Commander Rallying Cry and the potion-at-capacity reroll were verified headless only (see the report §6.3).
- Full results: [Phase 4 Report](docs/PHASE_4_REPORT.md), [tests](docs/evidence/phase-4-tests.txt), [browser results](docs/evidence/phase-4-browser-results.json), screenshots in [docs/evidence/](docs/evidence) (`phase-4-*.png`).

![Mission 1 after all rescues](docs/evidence/phase-4-all-rescued.png)

## Phase 5 result

Online multiplayer for 1–4 players runs on the approved architecture: the Godot WebSocket client connects to the authoritative Node.js + TypeScript server with protocol v2 (`realmbreakers.v2`; the Phase 0 proof client on v1 is still accepted). The party menu creates a party (host, unique 6-character room code, shareable invite URL `…/index.html?room=CODE`) or joins by code or invite URL; the lobby shows players, heroes, ready state, host marker and connection state. The server simulates the mission at 30 Hz and sends snapshots at 20 Hz; the client predicts its own movement and interpolates everything else with a 100 ms buffer. Downed state, normal revive (10 s hold), potion revive, Mission Failed / Mission Complete, Retry Mission (any connected player), Return to Main Menu, host migration, disconnect grace and session resume are implemented.

- **Automated:** 48 server tests (protocol v2 contract, rules, simulation, rooms, real WebSocket sessions), 2 server stress tests (`npm run test:stress`: 24 players in 6 rooms, disconnect/reconnect/host-loss chaos), 30 headless real-client checks (`tools/test_mp_client.gd`: 8 GDScript clients in 2 rooms against a running server), 833 Phase 4 checks, 1082 Phase 3 checks, 885 combat checks, input map check and data validation — all passing.
- **Browser:** multi-client sessions on the `mp_test.html` grid page (four full clients, each with its own WebSocket): a 4-player session (create/join, lobby rules, abilities, revive and potion revive, Mission Failed, reload resume, netDrop reconnect, non-host retry, host migration), a 3-player session (movement, abilities, retry), a 2-player session that cleared the whole mission (4 waves, 9 bandits, 4 civilians rescued, 3 containers, Mission Complete) plus the Esc leave-confirm dialog and retry from Mission Complete, and a stress run on the final build (room `6D3KD9`: 4 players cleared waves 1–4, 0 desync across 2061 compared snapshots, netDrop reconnect in 2.39 s) while 32 extra Node players in 8 rooms loaded the same server (snapshot delivery stayed at 20/s, 0 desync). Measured in the cloud VM browser (software rendering): about 19.5 FPS for one client in its own tab and 6.3–6.6 FPS per client for four in one tab.
- **Not observed in the browser:** the supply box opened by hold-Interact (it opened by attack; covered by server tests), revive and page reload resume on the final build (both verified in the 4-player session on the earlier build), four separate visible browser windows (only one tab renders at a time; the grid uses four client instances in one tab) and client bandwidth.
- Full results: [Phase 5 Report](docs/PHASE_5_REPORT.md), [tests and logs](docs/evidence/phase-5-server-tests.txt), [browser results](docs/evidence/phase-5-browser-results.json), [stress results](docs/evidence/phase-5-stress-browser.json), screenshots in [docs/evidence/](docs/evidence) (`phase-5-*.png`).

![Mission Complete with two players](docs/evidence/phase-5-mission-complete-2p.png)

## Phase 6 result

**Mission 1 — Bandit Territory** is complete and playable solo and in online co-op from Play Solo → Mission 1 (full layout `m1_bandit_territory`, 14,800 px; the Phase 4 slice stays in `encounters.json` for the legacy tests). QA tool: `tools/coop_bot.mjs` drives 2+ bots through the full mission (`--inproc` or `--ws=URL`); the archer + healer pair clears it with 2 players (evidence: `docs/evidence/coop-full-mission-2p-ws.json`).

- **Structure (12 tracked sections, 13 requested beats):** intro story card → forest trail (initial bandits) → old forest path (exploration, attack-opened barrel) → first captive (rescue) → outer camp (camp waves, cook rescue, 3 containers) → barricade ambush (mixed Swordsmen / Archers / Brutes / Commanders) → smuggler's cache (4 containers) → hidden cave → broken wooden bridge (2 rescues) → ruined keep approach → bandit captain → Rusk's hall → Mission Success. 18 fixed waves, 71 bandits + Rusk, no continuous spawning; `enemyHpScale: 2.0` tunes regular wave bandit HP for the full layout only.
- **Enemy awareness and spawning:** every wave arms when the hero is 580 px before its nearest bandit, so bandits appear on their posts well outside the 640 px view (half width 320 px), 0.2 s later. Bandits notice a hero only inside their `detectRange` (Swordsman 280, Archer 330, Brute 290, Commander 320 px) or when attacked: an attacked bandit is provoked, chases the attacker even beyond its normal leash (`provokedDisengageRange` 900 px) and calls the unaware living allies within `helpRadius` (360 px; Commander 420 px). Enemy shots stay inside the view: archer arrow 310 px, commander knife 320 px, Rusk's flask 300 px, Shoulder Charge trigger ≤ 320 px.
- **Obstacles, enemy hops and Rusk's flask:** full Mission 1 terrain keeps 13 solids (the stone terrace + 12 obstacles; 9 of the 19 small obstacles removed: `trail_rock_b`, `path_log_b`, `path_rock_c`, `camp_post_r`, `barricade_b`, `cache_ruin_wall`, `cave_stalagmite`, `bridge_barricade_b`, `approach_wall_a`). Enemies now hop over any solid obstacle that blocks their walk (same jump arc as the hero: `EnemyAI._move` + `CombatEngine.step_actor_vertical` on the client, `move` + `stepActorVertical` on the server), including in co-op. Rusk's Blazing Flask (`lockAimPoint`) fixes its landing point at the start of the wind-up: the ground marker stays there, the flask flies to that point and the blast lands on it, so stepping out of the ring dodges the hit. Blocking now negates every hit completely (see Controls).
- **Rusk, the Bandit Captain:** 128 px tall (about 2× a bandit), own 28-animation sprite set (idle, walk, 7 attacks, hurt, stagger, die, intro emerge, intro taunt). Attacks: Cleaver Smash, Ground Slam, Shoulder Charge (wall impact staggers him), Blazing Flask, Reinforcements (2 Swordsmen + 1 Archer, max 2 uses), plus Berserker Rage and Whirlwind Cleave in phase 2 (≤ 50 % HP: faster gap, +15 % move speed, rage +35 % attack speed / +25 % move speed for 7 s). Every attack has a telegraph. Poise / stagger / hurt reaction.
- **Boss intro and death:** 5.4 s skippable cinematic (camera on the fortress hall, Rusk emerges, taunt, name "RUSK, THE BANDIT CAPTAIN", title, boss bar at 3.6 s, `boss_rusk` cue), then combat. Death: 3.8 s `die`, spawns stopped, adds cleared, `mission_1_victory` cue, clue "A CLUE IN THE ASHES".
- **Scaling:** boss HP by party size only (1.0 / 1.6 / 2.2 / 2.8 → 1,800 / 2,880 / 3,960 / 5,040); boss and enemy damage are never multiplied.
- **Mission Success + Next Mission:** MISSION SUCCESS, mission name, BOSS DEFEATED, completion status, NEXT MISSION, REPLAY MISSION, RETURN TO MAIN MENU. NEXT MISSION with no further mission shows MORE MISSIONS COMING SOON with REPLAY MISSION and RETURN TO MAIN MENU. Reusable `MissionProgression` manager (data-driven by `missions.json`); multiplayer vote over protocol v2 (`mission.next_confirm` / `mission.next_status`): all connected players confirm, confirmed names shown, load only when all confirm, duplicates ignored (dormant for Mission 1).
- **Audio:** no audio assets exist; `mission_1_explore`, `mission_1_combat`, `boss_rusk`, `mission_1_victory` are music-cue hooks only.
- **Automated:** 528 Phase 6 headless checks (`tools/test_phase6.gd`), 64 data / next-mission tests, 68 server tests, 834 Phase 4, 1102 Phase 3, 885 combat, 151 action, 94 terrain, 40 menu, 30 real-client multiplayer checks, data validation — all passing. Full Mission 1 bot playthrough (`tools/playthrough_phase6.gd`): COMPLETE in 351.4 s simulated (5.86 min; optimal floor, 11 deaths), 18 waves, 77 bandits, 4 / 4 civilians, 14 / 14 containers, boss intro 5.42 s, phase 2 at 317.7 s, dead at 347.6 s, success overlay at 351.4 s.
- **Browser (preview build `https://realmbreakers-1c4qyq-preview.freebuff.site/`):** briefing, story card, boss intro cinematic, boss bar, live fight with real inputs (Blazing Flask, Reinforcements twice, shots, volley), ENRAGED - PHASE 2, Mission Success screen, MORE MISSIONS COMING SOON, Replay Mission reset. The boss was reached with a Web-only verification hook (`debug` test-queue op: teleport / god / hurtBoss); the first ten sections were not replayed in real time in the browser. Human play time was not measured.
- Full results: [Phase 6 Report](docs/PHASE_6_REPORT.md), [bot playthrough](docs/evidence/phase6_playthrough.json), [browser results](docs/evidence/phase-6-browser-results.json), screenshots in [docs/evidence/](docs/evidence) (`phase-6-start.png`, `phase-6-story-card.png`, `phase-6-boss-intro-a.png`, `phase-6-boss-fight.png`, `phase-6-boss-phase2.png`, `phase-6-mission-success.png`, `phase-6-coming-soon.png`), art sheets [docs/art/rusk_sprite_sheet.png](docs/art/rusk_sprite_sheet.png), [docs/art/mission1_overview.png](docs/art/mission1_overview.png).

![Mission Success](docs/evidence/phase-6-mission-success.png)

## Phase 7 result

**Loot, Inventory and Player Progression** is implemented on top of Phase 6, which stays intact (Mission 1, the slice, monster combat and multiplayer still pass their tests).

- **Health potions:** maximum 3 per player. Collected from pickups and civilian rewards, restore 40 % HP with `Q`, revive a downed teammate instantly in multiplayer, and **persist between missions**: the full Mission 1 starts with the saved potion count and keeps it across respawns (no free refill); the Phase 4/6 slice keeps its fixed 3-potion start and respawn refill. A pickup at 3/3 stays in the world. Multiplayer potions live in the authoritative server simulation and are saved by the server.
- **Six buff pickups** (`shared/data/buffs.json`, data-driven duration and strength): Battle Fury (+25 % damage, 20 s), Quick Hands (+20 % attack speed, 20 s), Wind Step (+20 % move speed, 20 s), Temporary Vigor (+30 % max HP, 20 s), Iron Skin (25 % damage reduction, 15 s), Arcane Flow (+100 % mana regeneration, 20 s). Activation and expiry visual effects, HUD rows with remaining time and a strength label (`+25% DMG`), proper expiry (stats return to base, row disappears).
- **Lootable objects:** barrels, wooden crates, treasure chests and supply boxes roll from four loot tables that can give a health potion, any of the six buffs, a mana draught (40 mana), a future reward (Relic Shard) or nothing. Barrels, crates and supply boxes can be empty; a treasure chest always holds loot.
- **Inventory:** HUD potion slot shows `xN/3` and updates on collect and use (multiplayer `POT n` with three pips); Mission Success shows `LEVEL n - +X XP - POTIONS n/3 SAVED` (`LEVEL UP!` when the level rose).
- **Save system:** one profile shape for potion inventory, XP / level / lifetime stats, unlocked heroes, completed missions (count + best time) and future unlock items. Rules live in `shared/data/progression.json` (XP table, 10 level thresholds, storage key).
- **Solo saving:** Web builds use `window.localStorage` key `realmbreakers.profile.v1` (persistent browser storage; desktop uses `user://profile.json`). Limits: per browser and origin, lost on clearing site data or in private windows that discard storage, falls back to in-memory if writes are blocked.
- **Multiplayer persistence (server-validated):** clients send a stable `profileKey` in `hello`; the server's `ProfileStore` passes stored potions into the mission, and `mission.result.progress` carries the server-computed XP, level, potions kept, unlocked heroes and future unlocks. Players without a key keep the old behaviour. Profiles now live in the game database (`profiles` table; see *Accounts, Cloud Saves and the Database* below). Before 2026-12-23 they were in `server/var/profiles.json`; that file is imported once into the database.
- **Automated:** 428 Phase 7 headless checks (`tools/test_phase7.gd`), 80 root data / protocol / server tests (16 new in `tests/phase7.test.mjs`), 84 server tests, data validation, 528 Phase 6, 834 Phase 4, 1102 Phase 3, 885 combat, 151 action, 94 terrain, 40 menu, 30 real-client multiplayer checks — all passing. Bot Mission 1 playthrough with the new potion rules: COMPLETE, 377.8 s simulated, 27 deaths, 7 potions used.
- **Browser (preview build):** HUD `x3/3` → `x2/3`, three-potion cap, potion use restores HP, buff pickup with HUD row and toast, buff expiry after 20 s, mana pickup, Relic Shard saved to the profile, reload loads the profile from `localStorage`, the next mission starts with 2 saved potions, Mission Success saves XP/level/potions/completion, Replay keeps the saved potions. The boss was reached with the verification-only teleport/damage hook; container opening and live multiplayer sync are covered by headless tests.
- Full results: [Phase 7 Report](docs/PHASE_7_REPORT.md), [bot playthrough](docs/evidence/phase7_playthrough.json), [browser results](docs/evidence/phase-7-browser-results.json), screenshots in [docs/evidence/](docs/evidence) (`phase-7-hud.png`, `phase-7-buff-hud.png`, `phase-7-mission-success.png` and `-zoom` crops).

![Mission Success with saved progression](docs/evidence/phase-7-mission-success-zoom.png)

## Phase 8 result

**Production Art and Animation Pipeline** is delivered on top of Phase 7, which stays intact (no gameplay rule, data value, hitbox, AI or network message changed; `shared/data/*.json` was not touched).

- **Art audit:** the existing production sets for the five heroes (18 animations x left/right each, 27 for the archer with aim strips), four bandits, Rusk (224 x 192 cell, 14 animations, more than 2x the visible height of a regular bandit), four civilian roles (7 animations each) and the Mission 1 environment (4 parallax layers, 12 sections, 20 fires) were checked against the Art Direction and are wired into gameplay. No required animation was missing.
- **Hero showcase (new):** one dedicated `showcase` loop per hero (archer 14 frames @ 8 fps; templar 19, berserker 18, healer 19, mage 18 @ 10 fps) with a signature pose and the stage accent ring. Played on the character-select stage, the hero cards on hover, the keyboard cursor and the main menu lineup.
- **VFX sprite set (new):** 37 effects, 314 frame cells in `client/assets/sprites/vfx/` with manifest `vfx.json` and runtime `client/src/core/vfx_kit.gd`: projectiles (arrows, knife, fireball, radiant bolt, ice shard), melee slashes, impacts, explosions, ice burst, heal ring, shield cast / bubble / pop, rescue burst, boss slam and charge dust, enrage auras, loot glint and pickups, and campfire / brazier / torch / lantern flames. Generator `art_src/vfx/vfx_sheet.py`; review sheet `docs/art/phase8_vfx_overview.png`.
- **Integration:** wired into the solo Mission 1 and Combat Arena (`arena_fx.gd`), pickups, the 20 fires and the boss enraged aura (`mission_world.gd`), and the online FX layer (`mp_fx.gd`). Every call is visual only and falls back to the old procedural drawing when an asset is missing.
- **Import:** Godot nearest texture filter (project default), lossless compression, no mipmaps, no premultiply alpha on every sprite `.import`.
- **Version:** 0.8.0, phase marker 8.
- **Automated:** 1210 Phase 8 headless checks (`tools/test_phase8.gd`), with no regression: 428 Phase 7, 528 Phase 6, 834 Phase 4, 1097 Phase 3, 885 combat, 151 action, 94 terrain, 40 menu; all 56 scripts load.
- **Browser (preview build, `https://realmbreakers-1c4qyq-preview.freebuff.site/`):** boot 0.8.0 phase 8; all five main-menu showcases; hover over all five select cards switches the stage to the hovered hero's showcase; Mission 1 pickups, camp flames, slash + impact, boss enraged aura; Combat Arena mage fireball + explosion splash and Ice Blast burst. Not viewed in the browser: enemy arrow / knife sprites, heal, shield, radiant bolt, block and arcane impacts, big explosion, rescue burst, boss slam and charge dust, berserker ember aura, online FX layer.
- **Remaining placeholders (not production art):** Combat Arena sparring room, loot containers, information overlays and telegraphs, UI frames, Phase 0/1 proof screens; no environmental hazard art (Mission 1 has no hazard mechanic), no castle throne room scene, Rusk `intro_throne` / `enrage_transition` / `attack_wall_stun` clips, no audio. Three VFX (`impact_ice`, `boss_slam`, `boss_charge_dust`) are generated but not wired to a live event.
- Full results: [Phase 8 Report](docs/PHASE_8_REPORT.md), [Asset Inventory](docs/ASSET_INVENTORY.md), [browser results](docs/evidence/phase-8-browser-results.json).

![Character select hover — Berserker showcase](docs/evidence/phase-8-select-hover-berserker-zoom.png)

![Arena fireball and explosion sprites](docs/evidence/phase-8-arena-fireball-zoom.png)

## Phase 9 result

**UI, Audio and Presentation Polish** is delivered on top of Phase 8. No gameplay rule, data value, hitbox, AI or network message changed; `shared/data/*.json` was not touched.

- **Audio (new):** 51 generated WAV files (16-bit mono 22050 Hz, 5.0 MB, `art_src/audio/audio_sheet.py` → `client/assets/audio/`): 4 seamless music loops (menu 19.2 s, explore 17.1 s, combat 13.3 s, boss 12.3 s), 2 jingles (victory, defeat), 2 ambience loops (forest, hall) and 43 SFX (UI, hero and enemy attacks, abilities, heal, shield, buffs, hits, deaths, loot, rope, rescue, reward, downed, revive). The `Audio` autoload (`client/src/audio/audio_director.gd`) crossfades music, loops ambience, plays jingles, pools 12 SFX voices with per-sound throttling, and follows `Settings` Music / SFX buses. **Audio stays locked until the first key press, click, touch or gamepad button**; requests made before it are kept and start on unlock.
- **Audio wiring:** UI buttons play `ui_move` on focus and a click sound on press (`screen_base.gd`); the solo mission maps its music cues (`mission_1_explore`, `mission_1_combat`, `boss_rusk`, `mission_1_victory`) and combat / civilian / rope / reward / container / pickup / potion / boss-roar events to SFX; the Combat Arena plays combat music and event SFX; the online mission plays combat music, forest ambience, server-event SFX and the victory / defeat jingles.
- **Main menu:** left shade and gold accent line, pulsing subtitle, title glint sweep, animated highlight band, sliding diamond, underline shimmer, footer control hint and version; menu music.
- **Character select:** pulsing gold frame and diamonds around START when ready, stage accent line, hover / select / deny / back / keyboard sounds (showcase previews, stats, ability text and cards were already in place).
- **Lobby:** 32 x 32 hero portrait per player card (1:1 crop of the idle frame), gold HOST badge, pulsing READY, blinking RECONNECTING, connection pip and room-code marker.
- **HUD:** new OBJECTIVE strip (goal plus section / bandit / civilian counters); top strip re-laid out so the controls hint and mission title fit between the status panel and the MENU button (the old subtitle overlapped both); toasts moved to the bottom centre above the ability bar; pause labels per stage (solo mission: RESUME / RESTART MISSION / ABANDON MISSION). HP, mana, stamina, ability icons, cooldown numbers, potions, boss bar, buffs and the online party frames (teammate HP, DOWNED, DISCONNECTED) are unchanged.
- **Mission Failed (new, solo):** pause → ABANDON MISSION opens a MISSION FAILED panel with the run summary and two buttons, RETRY MISSION and RETURN TO MAIN MENU; it plays the defeat jingle and logs `mission_abandoned`. Retry rebuilds the mission and restores exploration music and forest ambience. Briefing, story card, Mission Success, MORE MISSIONS COMING SOON, Replay and the online failure / retry / next-mission vote keep their existing flows.
- **Civilian interface:** rescue indicators, prompts (`[F] ROPE`, `[F] RESCUE`, `RESCUED`), reward toast and reward pickup effects are unchanged and now play rope, rescue and reward sounds.
- **Browser shell:** fade transition on every screen change, F11 fullscreen, per-screen music, loading screen audio hint (`SOUND STARTS AFTER YOUR FIRST KEY PRESS OR CLICK` → `AUDIO READY`), published `audio` and `display` state. Stretch mode `canvas_items` / aspect `keep` at 640 x 360 logical. Fixed `UiKit.link_vertical_focus` / `link_horizontal_focus` so the join-code `LineEdit` on the multiplayer menu no longer raises a runtime error.
- **Version:** 0.9.0, phase marker 9.
- **Automated:** 562 Phase 9 headless checks (`tools/test_phase9.gd`), with no regression: 1210 Phase 8, 428 Phase 7, 528 Phase 6, 834 Phase 4, 1097 Phase 3, 40 menu, 885 combat, 151 action, 94 terrain; input map check passes (13 actions, 26 events).
- **Browser (preview build, `https://realmbreakers-1c4qyq-preview.freebuff.site/`):** loading → real click on ENTER THE HALL unlocks audio and starts menu music; main menu hover / keyboard focus and F11 fullscreen (browser enters and leaves fullscreen); 1280 x 720, 1024 x 768, 1600 x 500 and 600 x 800 (letterboxed, not stretched); character select hover showcase and selection pulse; mission story card, exploration music + forest ambience, combat cue and SFX, boss intro (`boss_roar`, boss music) and boss bar, pause → ABANDON MISSION → MISSION FAILED (defeat jingle) → RETRY MISSION (explore + forest restored) → RETURN TO MAIN MENU; Combat Arena combat music, attack / ability SFX and pause labels; controller: A / B menu accept and cancel, left stick movement, X attack, START pause. Not reached in the browser in this pass: lobby with live players, the online mission, Mission Success / MORE MISSIONS COMING SOON. Audio was checked by state and counters only — the evaluator cannot listen to sound.
- **Remaining limits:** audio is synthesised chiptune with no voice; `armor_break` and `step` SFX and the hall ambience have no live caller yet; solo play still has no defeat-by-dying state (the hero revives); procedural UI / arena / container / overlay art from Phase 8 is unchanged.
- Full results: [Phase 9 Report](docs/PHASE_9_REPORT.md), [Asset Inventory](docs/ASSET_INVENTORY.md), [browser results](docs/evidence/phase-9-browser-results.json).

## Phase 10 result

- **Hosted release (static site):** https://yes-your-grace-4k28nh.freebuff.site/ (production, HTTPS, published; preview: https://yes-your-grace-4k28nh-preview.freebuff.site/). The site hosts the Godot Web export (solo Mission 1 + Combat Arena) and `/healthz`. Online co-op is hosted on the Fly.io link in "Play Online" above. The old working-title link `realmbreakers-1c4qyq.freebuff.site` was renamed to this site.
- **Balancing:** Healer damage 11 → 14; Berserker max HP 150 → 140 and damage 23 → 21. Enemy archetypes, boss and mana values unchanged. Boss HP now uses the independent `bossHp` party-size column; regular enemies use enemy HP × encounter scale × `enemyHp`; damage never scales.
- **Fixes:** jump is Velocity Verlet in both engines (apex 45.3 px at 30 and 60 Hz, so the 40-px camp posts can be passed); return stairs added to the camp and cave decks; buff colour fallback removes `Invalid color name: <null>` log errors; inline favicon removes the `/favicon.ico` 404; `/healthz` and Worker error logging added.
- **Version:** 1.0.0, phase marker 10.
- **Automated:** server `npm test` 91/91, stress 2/2, `tests/phase10.test.mjs` 7/7, client↔server `test_mp_client.gd` 30/0, GDScript suites 1097 / 834 / 528 / 428 / 1210 / 562 / 885 / 93 / 40 / 151 passed with 0 failed, input map OK.
- **Mission testing (bots, final data):** solo Archer 8.28 min, Mage 10.02 min, Healer 15.72 min complete (4/4 civilians, 14/14 loot, boss dead). Solo Berserker and Templar bots fail in the outer camp (melee bot, no dodge or block; not confirmed as a game bug). 2–4 player bot sims kill the boss in 42–76 s (boss-only) but wipe at outer camp wave 3 in the full encounter. Human play was not tested.
- **Browser (hosted production build, Chromium on a Cloud browser with a virtual Intel UHD adapter):** load ready in 2.86 s; wasm 9.2 MB compressed / 748 ms; menu 60 fps; mission 13 fps at 1280×720, 19 fps at 960×540, 28 fps at 640×360 (physics 60 Hz, the cost follows pixel fill on this adapter); ENTER, solo archer mission start, movement, shooting, pause and audio state verified; no failed requests. Firefox, Edge and Safari were not tested (not available here).
- **Remaining limits:** online multiplayer not hosted and not played from the site; online room still uses the short slice; audio state checked but not heard; frame rate not measured on real GPU hardware.
- Full results: [Phase 10 Report](docs/PHASE_10_REPORT.md), [browser results](docs/evidence/phase-10-browser-results.json).

![Mission HUD with the objective strip](docs/evidence/phase-9-mission-hud-1280x720.png)

![Mission Failed screen](docs/evidence/phase-9-mission-failed-1280x720.png)

## Frame Rate Pass and Quality Options (2026-12-23)

- **Measured where the time goes** (Cloud Chromium, 1280×720 window, virtual Intel UHD adapter): solo Mission 1 ran at 13 fps at 1280×720 and 22.5–23.5 fps at 640×360; online co-op ran at 28.8–29.5 fps with 124 draw calls. The main costs were the HUD canvas replayed every frame at window × 2 resolution, the 14800-px co-op forest backdrop drawn with ~150 draw calls per frame, input publishing at 60 Hz and the full-resolution render mode.
- **Changed:** low-resolution render (640×360, scaled to the window) is now the default; the HUD in solo and co-op is cached in an off-screen 640×360 texture and redrawn at most 20 times per second, and only when its visible state changes; the co-op backdrop is built once as coloured triangles per 512-px strip and drawn with one call per visible strip; co-op terrain is culled to the camera view; online input is published at 10 Hz.
- **After (default quality, 1280×720 window):** solo Mission 1 at spawn 36 fps, 25 draw calls (was 22.5–23.5 fps, 65 draw calls at 640×360); co-op 2 players at spawn 42–44 fps, 20 draw calls (was 29 fps, 124 draw calls); co-op in the first camp with enemies 33–44 fps.
- **Quality options** (Settings → QUALITY, from the main menu, the pause menu or the HUD SETTINGS button): **LOW-RES RENDER** (ON / OFF), **PARTICLES** (FULL / LOW / OFF — hit sparks and burst effects, LOW = half count), **SCREEN SHAKE** (ON / OFF — camera shake when the hero takes a hit, is downed, or a boss falls), **FPS COUNTER** (OFF / ON — frame rate in the bottom-right corner). Settings save automatically.
- **Verified in Chromium:** quality page toggles and saved values (kept after reload), FPS counter reads 33–34 FPS in Mission 1 and updates, shake counter rises on every hit taken, particle count 12 / 6 / 0 for FULL / LOW / OFF, no console errors in solo or co-op. Not verified: real GPU hardware, Firefox, Edge, Safari.
- Full results: [Phase 10 Report §12.6](docs/PHASE_10_REPORT.md).

## Optional Tutorial (2026-12-23)

- **Where:** the main menu has a new **TUTORIAL** button between PLAY SOLO and COMBAT ARENA. It is optional: solo, arena and online play do not need it, and it can be skipped at any time from the **SKIP TUTORIAL** button under SETTINGS.
- **Flow:** TUTORIAL → hero select ("TUTORIAL - PICK YOUR HERO", **START TUTORIAL**) → the Combat Arena screen in tutorial mode. Seven steps come from `shared/data/training.json` → `tutorial`: **MOVE** (walk 100 px), **JUMP**, **ATTACK** (hit a training dummy), **ABILITY** (arm with the ability key, cast with the attack key), **BLOCK** (hold 0.5 s), **DASH**, **PEDESTAL** (take a pedestal buff). Step texts name the live key bindings (`{jump}` → SPACE, `{primary_attack}` → LMB and so on).
- **On screen:** a guide card at the top shows "TUTORIAL n/7 - TITLE", the step text and a green DONE mark; the next step starts 0.9 s after the goal is met. After the last step the arena freezes and an end panel shows **TUTORIAL COMPLETE** with **PLAY MISSION 1** (hero select, solo), **REPLAY TUTORIAL** and **RETURN TO MENU**; SKIP TUTORIAL shows **TUTORIAL SKIPPED** with the same three buttons. The pause menu reads RESTART TUTORIAL / LEAVE TUTORIAL.
- **Code:** `client/src/arena/arena.gd` (tutorial state machine and goal checks in the `control_*` paths, `hud_tutorial_state()`), `client/src/arena/arena_hud.gd` (card, skip button, end panel), `client/src/ui/main_menu.gd`, `client/src/ui/character_select.gd`, `server/src/data/schemas.ts` (training schema), `tests/data.test.mjs` (tutorial data test), `tools/test_tutorial.gd` (new headless test), `tools/test_menu.gd` (six menu buttons).
- **Checks:** server `npm test` 97/97; `tools/test_menu.gd` 46 passed; `tools/test_tutorial.gd` 133 passed, 0 failed (all seven steps with the real controls, skip, replay, end-panel buttons, plain arena unchanged). Browser (Chromium, local build): completed all seven steps with real keys and clicks, skipped, replayed, opened pause and returned to the menu; screenshots `shots/tutorial_04_start.png`, `shots/tutorial_05_complete.png`, `shots/tutorial_06_skipped.png`, `shots/tutorial_07_pause.png`. Full details: [Phase 10 Report §12.7](docs/PHASE_10_REPORT.md).

## Co-op Safety Nets and One Win Rule (2026-12-23)

- **One win rule (solo and co-op):** a mission is won when every wave is cleared (the boss is defeated) and all 4 civilians are rescued. Solo used to win when the boss died; now solo also needs the 4 civilians. After the boss falls with civilians left, the HUD objective reads `RESCUE THE REMAINING CIVILIANS` and one toast says `RESCUE THE REMAINING CIVILIANS TO WIN`.
- **Co-op checkpoints:** the party checkpoint is saved when the party first enters a new section. A wipe restarts the party at the current section, not at the start of the mission, also after 10 or more minutes of play (section 0 restarts at the hero spawn; later sections restart 48 px inside the section, heroes 46 px apart). Earlier waves stay cleared, rescued civilians stay rescued, opened containers stay open, potions and pickups are kept and the timer carries over; the current section replays.
- **Soft retry after two wipes:** after 2 wipes at the same checkpoint, the next retry gives enemy HP ×0.8 (all enemies, including the boss) and +1 potion per hero (up to 3). The help stays for the whole attempt; a third wipe stays soft. Reaching a new section saves a fresh checkpoint with 0 wipes. Lobby start, retry after a success and Replay start a fresh run with no checkpoint.
- **On screen:** the co-op mission panel has a 4th line, `CHECKPOINT: <SECTION>`, replaced by the green `SOFT HELP: ENEMY HEALTH 80%  +1 POTION` during soft help. Toasts announce `CHECKPOINT - <SECTION>`, `RESTARTED AT CHECKPOINT - <SECTION>` and the soft help. The MISSION FAILED overlay shows `RETRY RESTARTS AT SECTION n: <NAME>` and the wipe count or the soft retry help.
- **Code:** `server/src/sim/mission.ts` (checkpoint and soft-retry rules), `server/src/sim/civilians.ts` (`restoreRescued`), `server/src/lobby/RoomManager.ts` (checkpoint kept across retries, cleared on a fresh start), `shared/protocol/v2.ts` (`CheckpointInfoV2` in `mission.start`, snapshots and failed `mission.result`), `client/src/mission/mp_mission.gd`, `client/src/mission/mission.gd`.
- **Checks:** server `npm test` 100/100 (3 new tests); solo win-rule headless check 20/20; `tools/test_menu.gd` 46/46; Web export exit 0. Browser (Chromium, local build, two players): checkpoint at Forest Trail, wipe → retry at x 808/854 with `RETRY RESTARTS AT SECTION 2: FOREST TRAIL`, second wipe → soft retry with 80% enemy HP (140.8 instead of 176, 102.4 instead of 128), +1 potion (capped at 3), green HUD line and toasts. Screenshots: `shots/coop_wipe1_result.png`, `shots/coop_restart_forest_trail.png`, `shots/coop_wipe2_result.png`, `shots/coop_soft_retry_hud.png`. Not seen in the browser: section 0 restart and the +1 potion below the cap (server tests only). Full details: [Phase 10 Report §12.8](docs/PHASE_10_REPORT.md).

## CPU Companions and Find a Party (2026-12-23)

- **CPU companions (lobby):** the host fills empty seats with up to three server-side companions. **ADD CPU** in the lobby header (shown while the party has a free seat, hidden at 4/4) adds `CPU 1`, `CPU 2`, `CPU 3` in the first free hero of Archer, Healer, Mage, Templar, Berserker. Each CPU row has a **REMOVE** button for the host; guests see a blue `CPU` badge and a green `READY`. CPU heroes count as taken for human players, and only the host can add or remove. Both actions are refused while a mission runs.
- **CPU companions (mission):** a companion is a normal player in the authoritative simulation, fed the same 30 Hz input a client sends (`server/src/sim/companion.ts`): potion revive or a held Revive on downed teammates, attack and focus the weakest enemy, block arrows and melee windups, dash away from heavy windups, kites enemies that get too close, healer heal and templar shield on the most hurt ally, potion below 60% HP, explore ropes, civilians and containers up to the next wave trigger. Since the 2026-12-23 QA fix they **stay with the party**: they follow the nearest human, wait for that human and never arm a wave ahead of the humans (see *CPU Companions Stay With the Party* below). They stay after a wipe retry and have no profile, so progress and Next Mission counts cover humans only.
- **Find a party:** a new **FIND A PARTY** button in the multiplayer menu (between the room-code row and the hints) opens a list of open lobby parties with a free seat: `CODE - HOST - players/max - n CPU`, `LIVE`, `REFRESH` and `BACK`. The list polls every 2.0 s while visible; a click on a row joins that party. ESC or BACK returns to the join menu.
- **Protocol:** `room.list` (client request, server answer with `rooms[]`), `lobby.addCpu` (`heroId` optional) and `lobby.removeCpu` (`cpuId`); `room.state.players` gets the CPU entries after the humans with `isCpu: true`. All are strictly validated in `shared/protocol/v2.ts`.
- **Also fixed:** a late close of the old WebSocket after a page reload no longer disconnects the resumed session (the resumed connection takes over; the old socket is closed and ignored).
- **Checks:** server `npm test` 108/108 (8 new tests: companion sims on the slice encounter including a potion revive and a held Revive, lobby rules, the room list, the mission with companions and wipe/retry, resume takeover, protocol validation); full-mission bot sims with an idle human host (Archer host + Healer/Mage/Templar 592 s; 2-seat Archer + Healer 1254 s); headless Godot UI check; Web export exit 0. Browser (Chromium, local build, two players): host adds CPU 1 (Healer) and CPU 2 (Mage); guest opens FIND A PARTY, sees `6TUU27 - BOB - 3/4 - 2 CPU`, clicks the row and joins the 4/4 lobby; both READY → START → shared cutscene → both in Bandit Territory with the four players; the host runs to the first wave and sees CPU 1 and CPU 2 fighting bandits (`damage: cpu_1 / cpu_2 → swordsman`); REMOVE in a new lobby drops CPU 1, frees the seat and the Healer hero. Screenshots: `shots/cpu_multiplayer_menu.png`, `shots/cpu_lobby_host_2cpus.png`, `shots/cpu_find_a_party_list.png`, `shots/cpu_lobby_guest_view.png`, `shots/cpu_lobby_host_full.png`, `shots/cpu_mission_cpus.png`, `shots/cpu_lobby_after_remove.png`. Not seen in the browser: wipe/retry with companions, the boss cutscene hold with companions, CPU revive/Revive hold (server tests only), three CPU companions in one party, the `hero_taken` message on screen. Full details: [Phase 10 Report §12.9](docs/PHASE_10_REPORT.md).

## Mission 2 — Blackthorn Fortress (2026-12-23)

- **Mission chain:** Mission 1's `nextMissionId` now points to Mission 2 (`mission_2_blackthorn_fortress`). Finishing Mission 1 and pressing **NEXT MISSION** loads Blackthorn Fortress (chapter "Mission 2", 12 sections, about 17 minutes); in the web lobby the party vote loads Mission 2 with the compact co-op slice `m2_blackthorn_slice` (4 waves, 4 prisoners, no hazards). Mission 2 has `nextMissionId: null`, so finishing it now shows **MORE MISSIONS COMING SOON**.
- **New enemies (2):** **Mercenary Halberdier** (heavy melee: Halberd Thrust, Halberd Sweep) and **Mercenary Crossbowman** (ranged kiter: Crossbow Bolt). Both are 1.5× HP in the full mission (165 / 90) and appear in every regular wave (16 waves = 62 spawns).
- **New mechanic — tower arrow-volley lanes:** three lanes (Arrow Run, Siege Yard, Murder Holes) cycle safe → warning → volley. The HUD hint says "ARROW VOLLEY - TIME YOUR RUN"; a hero in the lane during the volley takes 12 / 14 / 15 damage and knockback. Safe windows always fit a slowest-hero crossing. Solo client only; the co-op slice has no hazards.
- **Boss — General Kael Vorn, the Iron Warlord:** 2200 HP, five attacks (Executioner's Strike, Shield Breaker, Whirlwind, Commanding Shout summons 1 halberdier + 1 crossbowman twice, Iron Defence +50 % damage reduction for 6 s), two phases (phase 2 at 50 % HP, toast "KAEL VORN: IRON WARLORD"), a 5.4 s in-engine intro (`kael_intro`, cue `boss_kael`), a 3.8 s defeat and the sealed letter that names Vespera. The courtyard locks camera and gate.
- **Level and look:** 12 sections from the Road to Blackthorn, Outer Gate, Arrow Run, Training Yard, Prison Steps, Undercroft, Siege Yard, Prison Block, Murder Holes and Inner Bailey to the War Council and Kael's Courtyard; 4 prisoners, 10 loot containers, 17 solids (the Undercroft deck has two stairs). A new procedural fortress backdrop is drawn per section in `mission_world.gd`; Mission 2 text (story card, briefing, toasts, clue, completion) comes from data. Three new palette-variant sprite sets: `client/assets/sprites/enemies/{kael_vorn,merc_halberdier,merc_crossbowman}/`.
- **Checks:** server `npm test` 112/112 (4 new tests: Mission 2 mission, new enemies and Kael kit, full encounter and hazard lanes, Mission 1 → Mission 2 → coming soon); `tools/test_mission2.gd` 585 passed / 0 failed (data, progression, boss AI lab, full Mission 2 scene, Mission 1 → Mission 2 flow); `tools/test_phase6.gd` 309 passed / 101 failed (all in the known stale `mission_scene` group); data validation OK.
- **Browser (local Web export, Chromium):** Mission 2 briefing, story card, hazard warning + volley + a live 15-damage hazard hit, halberdiers and crossbowmen, Kael intro / fight / Iron Defence / phase 2 / defeat / clue. Screenshots: [briefing](docs/art/mission2_browser_briefing.png), [story card](docs/art/mission2_browser_story.png), [hazard warning](docs/art/mission2_browser_hazard_warning.png), [volley](docs/art/mission2_browser_hazard_volley.png), [Kael fight](docs/art/mission2_browser_boss_fight.png), [phase 2](docs/art/mission2_browser_boss_phase2.png), [defeat](docs/art/mission2_browser_boss_defeated.png). Not viewed in the browser: the Mission 2 result overlays and the Mission 1 → Mission 2 button click by eye (headless only), the co-op slice, and sections 04–11 in real time.
- **Limits:** hazards are solo only (the server simulation ignores them); the online slice uses the existing online world; sprites are palette variants; no Mission 2 video cutscenes; hosted copies (Fly.io, GitHub Pages) are not updated.
- Full results and limits: [Mission 2 Report](docs/PHASE_11_REPORT.md).

## Replay Rewards — Medals, Rank and Weekly Best Times (2026-12-23)

Mission 1 now has a reason to be replayed. It uses only the numbers the game already records: clear time, civilians rescued, containers opened and downs.

- **Medals (Mission 1, data in `shared/data/missions.json` → `medals`):** four categories, each with gold / silver / bronze from inclusive thresholds:
  - TIME: 10:00 / 13:00 / 17:00 (lower is better)
  - CIVILIANS: 4 / 3 / 2 (higher is better)
  - CONTAINERS: 14 / 10 / 6 (higher is better)
  - DOWNS: 0 / 1 / 2 (lower is better)
  - Points: gold 3, silver 2, bronze 1 (maximum 12). Outside bronze gives no medal (0 points).
- **Rank per run:** **S LEGEND** 11+, **A VETERAN** 9+, **B RAIDER** 6+, **C FIGHTER** 3+, **D RECRUIT** 0+. The server (`server/src/sim/medals.ts`) and the client (`client/src/core/medal_rules.gd`) use the same rules.
- **Profile record per hero:** `records[missionId][heroId]` = `{ clears, bestSeconds, score, rank, rankTitle, medals }` in the solo profile and in the server `ProfileStore`. The record keeps the best time and the best rank/medals of that hero on Mission 1. A slower replay keeps the saved record; the result overlay shows the medals and rank of the run that just ended. Old profiles load with an empty `records` map.
- **Weekly best-time list (online):** `server/src/persistence/WeeklyBestStore.ts` (`WEEKLY_BEST_STORE` env, default `var/weekly_best.json`) keeps one best time per player per week (ISO week in UTC; starts again Monday 00:00 UTC). Top 10 with place, name, hero, time, rank and score; your place and time; old weeks are pruned. Online runs are recorded by the server on a full-clear success (`RoomManager.finishMission`); a solo full clear posts to the same-origin `POST /leaderboard/weekly` (`server/src/http/leaderboardApi.ts`; `GET` reads the list). The server clamps every number and rejects runs that did not rescue all 4 civilians, unknown missions and unknown heroes. A desktop or headless run without `--server=` / `--ws=` stays offline (no request).
- **Transport:** WebSocket protocol v2 `leaderboard.get { missionId?, heroId? }` → `leaderboard.weekly { missionId, heroId, weekId, weekStartMs, weekEndMs, entries[], total, you }`; `mission.result.progress[]` gets optional `heroId`, `rank`, `rankTitle`, `score`, `bestSeconds`, `newBestTime`, `newBestScore`; HTTP `GET`/`POST` `/leaderboard/weekly` with CORS `*` and `OPTIONS`.
- **Where it shows:**
  - Hero select info panel: `BEST: RANK S (LEGEND) - 07:30` or `NO CLEAR WITH THIS HERO YET`.
  - Mission 1 briefing: `YOUR BEST WITH ARCHER: RANK S (LEGEND) - BEST TIME 09:00` (or `NO CLEAR WITH ARCHER YET - SET A TIME AND A RANK`) and `MEDALS G/S/B: TIME 10:00/13:00/17:00 - CIVILIANS 4/3/2 - CONTAINERS 14/10/6 - DOWNS 0/1/2`.
  - Solo Mission Success overlay: `COMPLETE - CLEAR #2 - BEST 07:30 - NEW BEST!` on the completion row; a medal block (TIME, CIVILIANS, CONTAINERS, DOWNS with GOLD / SILVER / BRONZE / `-`) and `RANK A - VETERAN`; `WEEKLY BEST: YOU #1 OF 3 - TOP BOB (ARCHER) 07:30` (or `WEEKLY BEST THIS WEEK: ...`, `WEEKLY BEST: SENDING THIS RUN...`, or the usual replay hint when offline).
  - Online results: `HERO RANK A (VETERAN) - BEST TIME 07:30 - NEW BEST!` and the weekly top 5 with your place (missions with medal rules only).
- **Web-only verification helpers (test queue, no effect on normal play):** `web_debug` actions `winMission` (finish the run as a full clear with given numbers) and `requestWeekly`.
- **Checks:** server `npm test` 125/125 (13 new in `tests/replay-rewards.test.mjs`); `tools/test_replay_rewards.gd` 214 passed / 0 failed; `tools/test_mission2.gd` 585 passed / 0 failed; `tools/test_phase7.gd` 386 passed / 38 failed (same as `main` before this change, stale potion/buff checks); data validation OK; Web export exit 0. Browser (Chromium, local Web export, same-origin server): hero select (no clear, saved record), Mission 1 briefing, success overlay for a faster replay (rank A, NEW BEST, weekly #1 of 3) and a slower replay (rank B, weekly unchanged, saved record kept), saved record after reload. Screenshots: [hero select, no clear](docs/art/replay_hero_select_no_clear.png), [hero select, best](docs/art/replay_hero_select_best.png), [briefing](docs/art/replay_briefing_medals.png), [success, NEW BEST](docs/art/replay_success_new_best.png), [success, lower rank](docs/art/replay_success_lower_rank.png).
- **Limits:** Mission 2 has no medal rules yet (no medals, no record, no weekly list for it); the saved record keeps the best time and the best rank separately; the solo weekly POST trusts the reported numbers (clamped and checked for a full clear by the server); the online results weekly list was not viewed in the browser (covered by server tests and code review); hosted copies (Fly.io, GitHub Pages) are not updated.
- Full results and limits: [Replay Rewards Report](docs/PHASE_12_REPORT.md).

## Cross-Browser and Sound Check (2026-12-23)

A cheap QA check: the same scripted smoke flow in three browsers, and a numeric sound check. No game code changed.

- **Browsers:** Chromium 161 (headless, software WebGL), Firefox 162 (a real window on a virtual X display with software WebGL) and Microsoft Edge for Linux 159 (headless, software WebGL), viewport 1280 × 720, local Web export on the local server.
- **Flow (passed in all three, zero script / console / page errors):** load and click to start → main menu (7 buttons, `PLAY SOLO` focused) → `PLAY SOLO` → character select (5 heroes, `START` disabled until a hero is picked) → Archer → `START` → Mission 1 briefing → `BEGIN` → cutscene `mission_1_intro` playing (about 2.5 s of 51.5 s) → skip → mission play → real input (hold `D`, `Space`, three left clicks, one right click) → `ESC` pause menu (`RESUME` focused, `SEND FEEDBACK` present) → `ESC` resume.
- **Audio state (same in all three):** unlocked after the first click; `menu` music in the menu, hero select and briefing; `explore` music and `forest` ambience in Mission 1; 13 sound events logged (`ui_move`, `ui_confirm`, `ui_back`, `bow_shot` ×4); `missing` empty (every requested file loaded). Music and ambience keep playing while the pause menu is open.
- **Measured output (Chromium and Edge only):** a Web Audio analyser on the output path showed a running AudioContext with a non-silent stream: RMS 0.023–0.031, peak 0.075–0.123 in the menu, briefing and Mission 1. Firefox's AudioContext stays suspended in this VM (no sound device; even a plain test oscillator created in a click stays suspended), so Firefox sound output is **not** verified; only its game-side audio state is.
- **WAV analysis (all 51 files):** 16-bit mono 22.05 kHz; no clipped samples; peaks −6.0 to −1.3 dBFS; music RMS −16.3 to −14.4, ambience −21.4 to −18.3, effects −20.3 to −6.0; DC offset about 0; loop seam 0 for all music and ambience. Music lengths: menu 19.20 s, explore 17.14 s, combat 13.33 s, boss 12.31 s; victory jingle 3.40 s, defeat jingle 3.00 s; both ambiences 12.00 s.
- **Findings (no change made):** eight UI / stinger effects (`ui_deny`, `cast_fail`, `ui_confirm`, `rally`, `summon_horn`, `pickup`, `ui_back`, `ui_move`) are about +6 to +9 dB louder in RMS than the music bed; some effects have long quiet parts (`rescue` 31 %, `knife_throw` 26 %, `reward` 26 %, `fireball_cast` 21 %, `buff` 18 % near-silent); music and ambience are not muted by the pause menu.
- **Limits:** **nobody listened to the sound** — all results are numeric; the VM has no audio device; Firefox output was not measurable; the browsers ran with software rendering (FPS 14–24 and start time about 62–64 s are not hardware numbers); Edge was Edge for Linux (Chromium engine); Safari, phones and other screens were not tested; the flow covers menus, Mission 1 intro and a short play / pause / resume only; only explore music, forest ambience, UI sounds and `bow_shot` were triggered in the browser (the other tracks and effects were checked offline and loaded without error).
- Screenshots: [Firefox menu](docs/art/xb_firefox_menu.png), [Firefox cutscene](docs/art/xb_firefox_cutscene.png), [Firefox Mission 1](docs/art/xb_firefox_mission_play.png), [Edge menu](docs/art/xb_edge_menu.png), [Edge Mission 1](docs/art/xb_edge_mission_play.png), [Chromium Mission 1](docs/art/xb_chromium_mission_play.png).
- Full results and limits: [Cross-Browser and Sound Report](docs/PHASE_14_REPORT.md).

## Player Feedback and Error Reports (2026-12-23)

Players can now tell us what went wrong, and the game reports script errors by itself. This is a small feature: one form, one store, no new gameplay.

- **SEND FEEDBACK button:**
  - Main menu: seventh item in the left column (below CREDITS).
  - Pause menu of a solo mission, the combat arena and the tutorial: between SETTINGS and RESET. The mission stays paused and the form opens on top of it; BACK or ESC returns to the pause menu.
  - Online mission in-game menu (ESC / MENU): between SETTINGS and LEAVE MISSION. Online play has no pause, so the party keeps playing while the form is open.
- **The form (`client/src/ui/feedback_screen.gd`):** pick BUG, IDEA or OTHER (BUG by default), type a message (one line, 400 characters), optionally add a name or email (80 characters), press SEND (or ENTER). BACK or ESC closes it. Clear states: empty message, sending, sent (`THANK YOU! YOUR FEEDBACK WAS SENT.`), offline, too many reports, not accepted, too big, network error.
- **What is sent with a message:** the game version, the current screen and what it is doing (mission id, section, time, paused; arena mode; online players, snapshots, render delay), FPS and frame time, window and viewport size, network status, the latest 5 errors seen this session, and browser / device facts: user agent, language, platform, screen size, pixel ratio, CPU cores, device memory, touch points, connection type / downlink / RTT and the WebGL GPU name. The player sees this on the form: `NO ACCOUNT NEEDED. WE ALSO SEND THE SCREEN, BROWSER, DEVICE AND RECENT ERRORS.`
- **Automatic error reports (web only):** `WebBridge.install()` collects browser errors into `window.__rbErrors`: uncaught script errors (file, line, column, stack), unhandled promise rejections and `console.error` lines with `SCRIPT ERROR`, `Uncaught` or `ERROR:`. App checks twice a second, reports each unique error once (kind + file + first 160 lower-case characters of the message), at most 5 automatic reports per session, one request at a time, no retry. Offline pages and desktop builds send nothing. The published state shows counters in `reports: { sent, failed, skipped, queued, budget, seen, lastErrors }`.
- **Server:** `server/src/persistence/FeedbackStore.ts` keeps reports in a JSON file (`FEEDBACK_STORE` env, default `var/feedback.json`; at most 500 entries, oldest drop first). `server/src/http/feedbackApi.ts` serves:
  - `POST /feedback` body `{ message, category?, contact?, context?, profileKey? }` → `{ ok, id, at, kind: "feedback" }`
  - `POST /error-report` body `{ message, source?, stack?, context?, profileKey? }` → `{ ok, id, at, kind: "error" }` (`source`: `script`, `promise`, `console` or `other`)
  - `GET /reports?key=<FEEDBACK_KEY>&kind=&limit=` → `{ ok, total, entries[] }`, newest first. Set `FEEDBACK_KEY` in the server environment to turn this on; without it the route answers 404. Wrong key 403; `limit` 1..200 (default 50).
  - CORS `*`, `OPTIONS` preflight, body limit 16 KB, message required, every field cleaned and clamped, 30 reports per minute per client address (429 with `Retry-After`).
  - `/healthz` now also shows `reports: { stored, readEnabled }`.
- **Shared base URL:** the server URL for feedback, error reports and the weekly list now comes from `FeedbackClient.server_base_url()` (web: `?ws=` / `?server=` or the page origin; desktop: `--ws=` / `--server=`; otherwise offline).
- **Web-only verification helpers (test queue, no effect on normal play):** App debug commands `openFeedback` and `closeOverlay`.
- **Checks:** server `npm test` 136/136 (11 new in `tests/feedback-reports.test.mjs`); `tools/test_feedback.gd` 201 passed / 0 failed; `tools/test_menu.gd` 46 / 0; `tools/test_tutorial.gd` 133 / 0; `tools/test_replay_rewards.gd` 214 / 0; `tools/test_mp_client.gd` 30 / 0; `tools/test_mission2.gd` 585 / 0; `tools/test_phase9.gd` 487 passed / 20 failed (pre-existing stale checks; `main` before this change: 450 passed / 57 failed); data validation OK. Browser (Chromium, local Web export, same-origin server): main-menu form and IDEA send, automatic reports for a thrown error, a rejected promise and a console error, pause-menu SEND FEEDBACK in Mission 1, overlay send, BACK returns to the paused game with RESUME focused, ESC resumes. Screenshots: [main menu](docs/art/feedback_menu.png), [form](docs/art/feedback_form.png), [sent](docs/art/feedback_sent.png), [pause menu](docs/art/feedback_pause.png), [overlay form](docs/art/feedback_form_overlay.png), [overlay sent](docs/art/feedback_overlay_sent.png).
- **Limits:** automatic reports are browser-only, at most 5 per session, one per unique error, no retry; errors that a script catches silently are invisible; other browsers and real slow machines were not tried (one Chromium instance); reading reports needs `FEEDBACK_KEY` and there is no admin page; hosted copies (Fly.io, GitHub Pages) are not updated yet, so on an old deployment the form shows `COULD NOT SEND...` and automatic reports count as failed.
- Full results and limits: [Feedback and Error Reports Report](docs/PHASE_13_REPORT.md).

## Accounts, Cloud Saves and the Database (2026-12-23)

The solo profile still lives in the browser. Players can now sign in with a player name and a password, and the server keeps their progress in a real database with backups.

- **Sign-in in the game:** new `SIGN IN` / `ACCOUNT: NAME` button in the top-right corner of the main menu (the seven column buttons are unchanged). It opens the **Account** screen (`client/src/ui/account_screen.gd`): PLAYER NAME (3–20 letters, numbers or `_`), PASSWORD (8+ characters, shown as `*`), `SIGN IN`, `CREATE ACCOUNT`, `BACK`. When signed in: the name, the cloud save state, `SAVE NOW`, `SIGN OUT`, `BACK`. No e-mail is asked for. ESC = BACK.
- **What sign-in does:** the device's local profile is sent to `POST /profile/sync`; the server merges it into the account's cloud save (higher XP wins, potions come from the newer profile, better hero records and mission times are kept, unlocks are united, higher stats and counters win) and the merged profile replaces the local one. While signed in, every profile change (mission result, potion use, unlock, reset) is saved after a 2-second pause; a failed save is retried.
- **Another browser or device:** sign in with the same name and password; the cloud save replaces the empty local profile. On the Account screen the name, the cloud state and the save buttons appear. Launching the game from a browser with a guest profile merges that guest progress into the cloud save instead of losing it.
- **Guest progress stays safe:** at sign-in the guest profile is kept in a separate storage slot; `SIGN OUT` (or a session that ends) puts it back and clears the token and both form boxes. A profile key that belongs to another account is never taken over; that account gets its own key.
- **Server database (`server/src/db/`):** one portable schema (six tables: `meta`, `accounts`, `sessions`, `profiles`, `weekly_bests`, `reports`), created at startup. `DATABASE_URL` (PostgreSQL) or `DATABASE_PATH` (SQLite file, default `var/game.db`; Node 24 built-in `node:sqlite`). The profiles, weekly bests and feedback stores keep their in-memory API and read/write rows; `AccountStore` holds accounts and sessions.
- **Security:** passwords are hashed with scrypt and a random salt (`scrypt$N$r$p$salt$hash`); the session token is random (192 bit), only its SHA-256 hash is stored, and it travels in the `Authorization: Bearer` header. Sessions last 30 days. Names are unique without regard to letter case. Rate limit: 20 sign-in/sign-up tries per 10 minutes and 120 cloud syncs per minute per address. The token is never published in the game state.
- **Routes (`server/src/http/accountApi.ts`):** `POST /auth/register`, `POST /auth/login` → `{ok, token, account}`; `POST /auth/logout`; `GET /auth/me` → account + `cloud: {hasSave, updatedAt}`; `POST /profile/sync` → `{ok, key, profile, created, merged, updatedAt}`. Errors: `bad_username`, `bad_password`, `username_taken`, `wrong_login`, `no_session`, `bad_body`, `too_large`, `rate_limited`. CORS `*`.
- **Backups:** the running server writes a backup every 60 minutes (`BACKUP_INTERVAL_MINUTES`) to `BACKUP_DIR` (default `var/backups`) and keeps the newest 12 (`BACKUP_KEEP`): consistent SQLite snapshots (`VACUUM INTO`, `.db`) or logical JSON dumps (`.json`, also for PostgreSQL). `cd server && npm run backup` writes a JSON dump now; `npm run restore -- <file>` restores a `.json` dump (all tables in one transaction) or copies a `.db` snapshot back (server stopped). `/healthz` shows `database` and `backups`.
- **Old JSON files:** `profiles.json`, `weekly_best.json` and `feedback.json` are imported once into empty tables at startup and renamed `*.migrated` (kept).
- **Configuration:** `server/.env.example` documents `DATABASE_URL`, `DATABASE_PATH`, `BACKUP_DIR`, `BACKUP_INTERVAL_MINUTES`, `BACKUP_KEEP`. `fly.toml` now uses `DATABASE_PATH=/data/game.db` and `BACKUP_DIR=/data/backups` on the Fly volume; without `DATABASE_URL` the Fly machine keeps using SQLite on its volume. For PostgreSQL, set `DATABASE_URL` as a secret. `pg` is the only new package.
- **Web-only verification helpers (test queue, no effect on normal play):** App debug command `openAccount`; Account debug commands `signIn`, `register`, `signOut`, `sync`, `me`.
- **Checks:** server `npm test` 148 tests: 147 pass, 1 skipped (SQLite; the PostgreSQL test skips without `TEST_DATABASE_URL`); with `TEST_DATABASE_URL` on a real local PostgreSQL 19.0 database `tests/accounts-cloud.test.mjs` 12 / 12 pass. CLI backup and restore checked on a real SQLite file (JSON dump and snapshot, server stopped for restore, login after restore). `tools/test_accounts.gd` 175 passed / 0 failed offline and 179 / 0 against a local server; `tools/test_menu.gd` 46 / 0; `tools/test_feedback.gd` 201 / 0; `tools/test_replay_rewards.gd` 214 / 0; `tools/test_phase9.gd` 487 / 20 and `tools/test_phase7.gd` 386 / 38 (the same pre-existing stale checks as before); data validation OK; Web export OK. Browser (Chromium, local Web export, same-origin server): guest menu, create account, auto cloud save after a won mission (XP 500), wrong password line, second browser context signs in and gets XP 500, sign out restores the guest profile and clears the boxes, reload keeps the guest, sign in again brings the cloud save back; zero script errors. Screenshots: [menu, guest](docs/art/account_01_menu_guest.png), [sign-in form](docs/art/account_02_signin_form.png), [form filled](docs/art/account_03_form_filled.png), [signed in](docs/art/account_04_signed_in.png), [menu, signed in](docs/art/account_05_menu_signed_in.png), [after the mission](docs/art/account_06_after_mission.png), [wrong password](docs/art/account_07_wrong_password.png), [second device](docs/art/account_08_second_device_signed_in.png), [signed out](docs/art/account_09_signed_out.png), [signed in again](docs/art/account_10_signin_again.png).
- **Limits:** hosted copies (Fly.io, GitHub Pages) were **not** redeployed; PostgreSQL was tested locally, not on a managed provider; the browser check was Chromium only; no password reset or account deletion (no e-mail is collected); backups stay on the same disk unless copied off; rate limits live in memory.
- Full results, limits and review notes: [Accounts, Cloud Saves and Database Report](docs/PHASE_15_REPORT.md).

## Phone and Tablet Play (2026-12-23)

- **Invite links on a phone or tablet:** a shared link (`?room=CODE`) opens on a phone or tablet and works: loading screen, lobby (tap READY UP), cutscene (tap to skip) and the online mission all take taps. In landscape the game shows touch controls; in portrait it shows a full-screen **ROTATE YOUR DEVICE** screen; a touch device that cannot play (no touch events, or a landscape window under 480 × 240) shows a **USE A COMPUTER** screen. Both gates show the invite room code.
- **Touch controls (landscape):** a floating movement stick on the left (drag left/right to walk, push down to crouch, push up to climb) and buttons on the right: ATTACK, JUMP, ABILITY, DASH, BLOCK, REVIVE, USE (interact), POTION. Multi-touch: walk and attack at the same time. The hero aims by itself: attacks hit the nearest enemy in front; with an ability armed the touch aim moves to where the ability hits a real target (allies for heal and shield, the enemy group for volley and ice blast). See **Phone Touch Aim on Real Targets** below. USE and REVIVE work by proximity: USE next to a chest or barrel, REVIVE held next to a downed friend.
- **Layout:** the 640 × 360 game canvas scales to any landscape phone or tablet (letterboxed, aspect kept). While the rotate gate is up the canvas switches to 360 × 640 portrait so the text is full size.
- **Computers are unchanged:** a desktop or laptop (including a touch-screen laptop, which has a fine pointer) is detected as a computer: no gate, no overlay, mouse aim and keyboard as before. Native desktop builds are never gated.
- **Where to look in the code:** `client/src/autoload/touch.gd` (device detection, gates, touch aim), `client/src/core/touch_controls.gd` (stick and buttons), `client/src/app.gd` (gate screens and overlay), `_touch_aim_world()` in `mission.gd`, `arena.gd`, `mp_mission.gd`.
- **Checks:** headless Godot check 129 / 129; Chromium phone emulation 844 × 390 through an invite link: join, ready, cutscene tap, walk, multi-touch attack, ability, jump, block, dash, rotate gate, computer gate; desktop page unaffected. A real phone or tablet was not available.
- **Hosted copies** (Fly.io, GitHub Pages) are not updated by this change.

## Phone Touch Aim on Real Targets (QA fix, 2026-12-23)

Request: *"In the phone emulation, check that touch aim hits real targets for heal, volley, ice blast, USE and REVIVE (not just the buttons and aim point), and fix anything that misses."*

- **What missed:** with an ability armed, the touch aim was always 96 px in front of the hero (`Touch.aim_point(..., short)`). Heal missed allies behind the hero or more than about 100 px away; volley and ice blast landed near the hero and only hit enemies that walked into the area.
- **New touch aim (`Touch.aim_for` in `client/src/autoload/touch.gd`):** no ability → nearest enemy in front within the primary attack reach (else 260 px ahead); **heal** → the spot that covers the most living allies (the hero and the other heroes online), hurt allies count twice, ties keep the hero's spot; **shield** and other ally-targeted abilities → the most hurt ally in range, else the hero; self abilities → the hero; **volley, ice blast** and other aimed-point areas → the enemy point that covers the most enemies in front, clamped to the ability range (else 96 px ahead); other aimed abilities → the nearest enemy in front within the range. `aim_point` and `nearest_in_front` stay for compatibility.
- **Online cast aim:** a tap on ATTACK while an ability is armed sends the armed touch aim with the ability press (`Net.press_ability_at`) and keeps it on the armed spot for 0.3 s (`_touch_cast_aim`). The server merges the input packets of one tick and casts with the aim of the last one, so sending the aim only with the press packet was not enough.
- **USE and REVIVE** are proximity-based (no aim): USE opens a chest or barrel next to the hero; REVIVE fills while held next to a downed teammate (100 px, 10 s). Both hit with real touches; no code change.
- **Checks:** headless `Touch.aim_for` 25 / 25; Chromium phone emulation 844 × 390 (Android user agent, DPR 1) with real CDP touches: **volley** (archer, hero x 900) armed cursor 1320, swordsmen 110 → 46 and 110 → 60 HP, 5 area ticks; **ice blast** (mage) armed cursor 1280, both swordsmen 110 → 94 HP and frozen; **heal** (healer, solo, hero 40 / 115 HP) HP 40 → 70; **USE** at `loot_cache_chest_3` → chest opened, `containersOpened` 1; **online mission** (healer phone + templar WebSocket partner, MULTIPLAYER → CREATE PARTY → lobby → healer → READY → START with taps): hurt templar at 397 behind the healer at 469 → tap ATTACK → heal +16 on the templar (154 → 170, capped), `area_pulse` at 468.7, `healed_count` 1; templar down at 1010 → healer walks to 955 (one JUMP over the trail log) → hold REVIVE 11.2 s → `reviveProgress` 0 → 10, templar revived at 60 / 170 HP.
- **Not seen:** a real phone or tablet; the hosted copies (Fly.io, GitHub Pages) are not updated. Full report: [Phone Touch Aim Report](docs/PHASE_16_REPORT.md).

## CPU Companions Stay With the Party (QA fix, 2026-12-23)

Request: *"CPU companions run far ahead of the human players and can clear waves alone. Make them stay near the party or wait for the nearest human before moving on, without losing their revive and heal behavior, and check it with the server tests."*

- **What was wrong:** in explore mode a companion walked to the staging point of the next wave on its own, crossed the wave trigger line and armed and cleared the wave while the humans were still far behind.
- **Leash (`server/src/sim/companion.ts`):** a companion now follows the nearest human player. It may stand up to 80 px ahead of that human (`LEASH_LEAD`), walks back when it is left more than 120 px ahead, waits there for the human, and never crosses the trigger line of a wave that has not spawned yet (6 px gap, `TRIGGER_MARGIN`). When a human walks on with nothing left to do, the companion catches up once it is 130 px behind (`FOLLOW_GAP`). Combat, kiting, blocks, shields and potions work as before, inside the same forward limit. When all humans are downed the nearest downed human is the anchor; with no human connected the old free behaviour stays.
- **Human seats (`server/src/sim/mission.ts`, `server/src/lobby/RoomManager.ts`):** the simulation roster carries `cpu: true` for CPU companion seats, so the controller can tell humans and companions apart.
- **Revive and heal kept:** a downed teammate still takes priority over the leash: the companion runs to the downed player and potion-revives them, or holds Revive when it has no potion left. The healer still heals the most hurt ally in reach; it now starts the heal for a hurt ally (below 70% HP) anywhere in the heal's reach (430 px, was 140 px), so a hurt human in the party gets healed while the healer stays near them. The healer only heals while enemies are alive, as before.
- **Checks:** `cd server && npm test` — 151 tests: 150 pass, 1 skipped, 0 fail (3 new companion tests; 2 companion tests rewritten; the WebSocket companion test rewritten):
  - idle host + 3 companions, 40 s: no wave armed, no events, companions at most 120 px ahead of the host (test limit) and all below the first trigger line; the downed idle host is still revived by a companion;
  - two humans (Ann idle at the start, Bob walks 2 s and stops): both companions follow Bob, wait near him and no wave is armed;
  - walking host + 3 companions (host downed at 4 s): slice cleared, every wave armed by the human at its trigger line, all civilians rescued, companions at most 100 px ahead of the human (test limit), host revived by a companion;
  - two-seat co-op (walking host + CPU healer): slice cleared, all waves and civilians;
  - CPU healer heals the hurt human host (`heal`, `source_id: cpu_1`, `target_id: p1`);
  - companion with no potion holds Revive on a downed host (`revive_started`, `revive_completed`);
  - WebSocket room (`tests/multiplayer.test.mjs`): with an idle host the companions wait near the host, no wave is armed and no damage happens; after the host walks to the first wave trigger the companions damage a bandit and stay within 120 px of the host.
- **Browser check (Chromium phone emulation 844 × 390, DPR 1, real touches, local build and server, 2026-12-23):**
  - One human + three CPU companions: host (Archer) pressed ADD CPU three times in the lobby (room `MUGRZ8`: host, CPU 1 Healer, CPU 2 Mage, CPU 3 Templar; ADD CPU hidden at 4/4, REMOVE on each CPU row) → READY → START → cutscene skipped → Bandit Territory with 4 players at x 96 / 178 / 188 / 214. 12 s idle: the host stayed at 96, the companions stayed at 178 / 188 / 214 (at most 82 / 92 / 118 px ahead of the host), 0 waves armed, 0 enemies. The host walked right with the move stick to x 890 (past the first trigger at 780): wave 1 armed (2 swordsmen, 1 archer); the companions stayed at 972–976 (host + 82…86) and damaged a swordsman (`damage` events from cpu_1..3, 308 → 248 HP).
  - Wipe then retry: same party in room `GZRGJJ`. The wipe was injected by the local test server, not earned in play: a scratch hook in the compiled `RoomManager.js` (rebuilt afterwards, not in the source) downed all four players at once, because a server sim of the full Mission 1 with a host that never fights still ends in success (archer host + 3 companions 569 s; healer host + Archer/Mage/Templar companions 637 s). 0.3 s after the wipe: `mission.result` `failed` / `all_players_downed`, downs 4, time 0:13, checkpoint "Into the Bandit Territory", wipes 1; the overlay shows MISSION FAILED – ALL PLAYERS DOWNED, RETRY RESTARTS AT SECTION 1: INTO THE BANDIT TERRITORY and the buttons RETRY MISSION / RETURN TO MAIN MENU. A touch on RETRY MISSION started a new mission (new seed) with the same four players (host + CPU 1 Healer, CPU 2 Mage, CPU 3 Templar) at full HP at the start, toast RESTARTED AT CHECKPOINT – INTO THE BANDIT TERRITORY. Then the host walked right to x 890: wave 1 armed, the companions followed (972–976, at most 86 px ahead of the host) and damaged a bandit (308 → 268 HP).
  - Console: 9 Godot WebSocket warnings (`Buffer payload full! Dropping data.`) at 1–19 FPS in the online mission; the session kept running. Screenshots: `shots/cpu3_mission_start.png`, `shots/cpu3_wipe_failed.png`, `shots/cpu3_after_retry.png`, `shots/cpu3_retry_fight.png`.
- **Not checked:** full Mission 1 with a human host who plays through it was not re-run (only the server sims above); a wipe earned through normal play with companions did not happen (the wipe in the browser was injected); the hosted copies (Fly.io, GitHub Pages) were not updated by that change (Fly.io and Freebuff were updated later: see Hosted Copies Updated below). Details: [Phase 10 Report §12.9.1](docs/PHASE_10_REPORT.md).

## Hosted Copies Updated — Fly.io and Freebuff (2026-12-23)

Both hosted game copies now serve the CPU companion, companion leash and find-a-party build (this also includes the earlier QA fixes since the last deploy: phone touch aim, companions stay with the party). The web export is the same as the local build: `index.pck` 18,959,812 bytes, SHA-256 starts `05ee8d1cfa1de951`.

- **Fly.io** (`https://yes-your-grace-coop.fly.dev/`, app `yes-your-grace-coop`): deployed 2026-12-23 20:29 UTC; version 29, Machine `4d891d2dea93e8` (`iad`) started, health check passing; `/healthz` OK; the served `index.pck` matches the local build.
- **Freebuff** (`https://yes-your-grace-4k28nh.freebuff.site/`): production deploy `yyg-site-deploy-20261223-01` at 20:29 UTC, published; the served `index.pck` matches the local build; `index.wasm` is served in two chunks (16,777,216 + 15,235,199 = 32,012,415 bytes). This copy has no game server: use `?ws=wss://yes-your-grace-coop.fly.dev/ws` for multiplayer.
- **Live check — host + guest on the Fly link (two desktop Chromium pages, software rendering 2–6 FPS):**
  - Host: main menu → MULTIPLAYER (`ONLINE - READY TO CREATE OR JOIN A PARTY`) → CREATE PARTY (room `DGUZN4`) → ADD CPU → lobby: host (Archer), CPU 1 (Healer).
  - Guest (second page, same link): MULTIPLAYER → FIND A PARTY → the list showed room `DGUZN4` (2/4: 1 human, 1 CPU; plus a room left by an aborted run) → mouse click on the `DGUZN4` row → lobby: host (Archer), guest (Templar), CPU 1 (Healer); the guest picked Templar; both pressed READY UP; the host pressed START MISSION.
  - Both pages: cutscene skipped → Bandit Territory with the same three heroes (Archer x 96, Templar x 142, Healer x 224).
  - Host walked right with `D` to x 890: wave 1 spawned (2 swordsmen, 1 archer); CPU 1 waited at x 976, 86 px ahead of the host (the nearest hero), never further ahead; the guest page showed the host at x 890 and the same wave. The host stopped at the first trigger, so the companions did not reach the enemies in this run.
  - Companion fight on the live link (host + CPU 1 Healer + CPU 2 Mage, room `Z4T3HV`): the host walked right with `D` (one hop) to x 1446; waves 1 and 2 spawned (7 enemies). The host did not attack: CPU 1 and CPU 2 fought (`damage` events from `cpu_1` 15, `cpu_2` 17; one swordsman died, another went from 242 to 94 HP, the archer from 176 to 10 HP). The host was downed at x 1548; the companions stayed up (115 / 100 HP) and kept fighting; no result overlay (not a wipe).
  - Console: only the Godot `Buffer payload full! Dropping data.` WebSocket warning in the two slow pages (568 lines on the host, 482 on the guest); both sessions kept running.
- **Live check — Freebuff guest joins a Fly host:** `https://yes-your-grace-4k28nh.freebuff.site/?ws=wss://yes-your-grace-coop.fly.dev/ws`: MULTIPLAYER showed `ONLINE - READY TO CREATE OR JOIN A PARTY` (connected) → FIND A PARTY showed room `NGRT23` (2/4: 1 human, 1 CPU) → joined as Templar → lobby: host (Archer), guest (Templar), CPU 1 (Healer) → both READY UP → host START MISSION → both pages in Bandit Territory with the same three heroes (x 96 / 142 / 224); no page errors.
- **Not checked:** a full Mission 1 play-through on the live link (checked to the first two waves); a real phone on the live link; sound; the GitHub Pages copy (its workflow `deploy-pages.yml` copies the build from the Freebuff site on the next push to `main`).

## Frame Rate Pass — Co-op First Camp (2026-12-24)

- **Where the cost was** (first camp / Forest Trail, host Archer + CPU Healer, wave 1 and 2 spawned: 7 bandits, 3 in view; measured on a local Web export through the preview host in Cloud Chromium, 640×360 low-res render, `window.__realmbreakers.perf` plus requestAnimationFrame timings; temporary hide/counter hooks were used for the measurement and are not in the repo):
  - HUD redraw churn was the main cost. The cached HUD redrew at 20 Hz whenever any toast was on screen (the toast timer was in the HUD signature → 21 of 21 ticks in the fight, for 3.4 s per toast), during the hurt flash (every tick of the 0.3 s fade) and from teammate data the HUD does not show (the healer's mana, stamina, cooldowns and buffs: 13–15 ticks). Each redraw frame added ~26 draw calls and ~1,200 primitives (the HUD canvas pass in its 640×360 viewport): 59–65 draw calls on redraw frames against 36–39 without, frame time 29.0 ms mean / 33.3 ms median, 32–37 fps.
  - With HUD redraws off (same scene): 36–39 draw calls, 22.8 ms mean / 16.7 ms median. Of those 36–39: world layer ~17–19 (2 backdrop strips, terrain, containers, bandit HP bars/names/attack telegraphs and player rings/bars/names drawn arc → rect → text per actor), actors 3–5 (one AnimatedSprite2D per bandit and hero), effects 1–4 (arrows, hit numbers, slashes), HUD layer 9 (cached texture quad + 4 small buttons), engine floor 1.
- **Changed:**
  - `client/src/mission/mp_mission.gd`: the HUD signature now holds only what the HUD draws, at the rate it is drawn: the 4 shown toasts with their fade in 10 steps over the last 0.6 s (not the toast timer), the teammate tab only name/state/HP, the own panel only drawn fields (shield as yes/no, only the ability-1 cooldown), the mission line only drawn fields (no boss intro timer), the revive bar in 2% steps (the same steps `_draw_progress_bars` draws) and the interact hold as a flag. The hurt vignette moved out of the cached HUD to its own `CanvasLayer` (layer 5, below the HUD): it redraws every frame while it fades instead of forcing HUD redraws.
  - `client/src/mission/mp_world.gd`: bandit and player overlays are drawn in three passes — arcs (attack telegraphs, buff auras, team rings, shield pools), then rects (health bars, status pips, downed cross, revive bars), then text (names, downed and revive labels). Same shapes, positions and colours.
  - `client/src/mission/mp_fx.gd`: the effects layer redraws only while it has something to show (numbers, rings, slashes, particles, projectiles or ground areas).
- **After (same scenario, fresh room, same rig):** 27–35 draw calls (median 30–32), 1,157–1,297 primitives, frame time 23.3–24.6 ms mean / 16.7 ms median, 41–43 fps (47–48 as the wave thins out); HUD redraws 2–3 per 0.85 s (own panel 1–3, ping 0–1). With every layer hidden the same VM runs at 16.7 ms / 60 fps, so the remaining frame time is the world layer (backdrop strips, overlays), actors and effects. Sub-totals after: world hidden 18–20 dc, effects hidden 21–23 dc, overlays hidden 26–28 dc, actors hidden 23–25 dc.
- **Checks:** web export (Godot 4.8, release) exit 0, `index.pck` 18,964,340 bytes, SHA-256 `eeacaadc53003b004ad40ec6cd99141906937dcf5285d38d50e22bfd48233ac4`; `tools/test_phase8.gd` 1210 passed / 0 failed, `tools/test_feedback.gd` 201 / 0, `tools/test_mp_client.gd` 30 / 0; screenshots of the camp view and of a fight (names, HP bars, rings, telegraph arcs, damage numbers, hurt vignette, HUD panels) showed the overlays and HUD intact.
- **Not checked:** absolute fps on a real GPU or another browser; a full 4-player party; the hurt vignette, toast fade and revive bars were not compared frame by frame against the old build (screenshots only); the hosted copies (Fly.io, Freebuff, GitHub Pages) were not updated by this change (they still serve the tutorial build below).
- Full results: [Phase 10 Report §12.11](docs/PHASE_10_REPORT.md).

## Co-op First Camp: Wave 2 Waits for Wave 1 (2026-12-24)

- **What was wrong:** in the full Mission 1 encounter (`m1_bandit_territory`, `shared/data/encounters.json`) the second wave of the first camp (`forest_trail_2`, 4 bandits: 3 swordsmen + 1 archer) was an `enter` trigger at x 1180, like every other wave in the file. A hero who crossed x 1180 while wave 1 (3 bandits at x 1360–1540) was still alive armed wave 2 0.2 s later, so the first camp was 7 bandits (1,136 HP at 2 players) at once. `missions.json` already says `previous_wave_cleared` for the same wave. Found in the two-player session on the Fly.io build: 7 bandits alive at the camp within 2 s, both heroes downed.
- **Changed:**
  - `shared/data/encounters.json`: `forest_trail_2` trigger `enter` → `previous_wave_cleared` (same `triggerX` 1180, `delaySeconds` 0.2 → 0.6). Wave 2 now arms only when wave 1 is cleared and a hero is past x 1180: the first camp is two fights (3 bandits, then 4 bandits from x 1760–2140).
  - `client/src/ui/lobby_screen.gd`: a party with no Healer and a free seat shows a tip under the hero list: "NO HEALER YET - PICK HEALER OR ADD CPU" (host) or "NO HEALER YET - HOST CAN PICK HEALER OR ADD CPU" (other players). The normal caption stays when a Healer is in the party or all 4 seats are taken. `get_debug_state()` reports it as `heroTip`.
  - `tests/phase10.test.mjs`: new test — a 2-player sim with both players at x 1260 keeps `forest_trail_2` un-armed and un-spawned for 3 s while `forest_trail_1` is alive (3 bandits on the field), then spawns its 4 bandits after wave 1 is cleared.
  - `tools/live_coop_check.mjs` (new): one command for a two-player live check (Playwright + Chromium; two browser contexts = two real players, host Archer + guest Templar): creates a party, joins by invite link, READIES, STARTS Mission 1, skips the cutscene, samples fps / draw calls / primitives on both pages at spawn, walks both heroes to the first camp, samples again, and prints the camp wave counts and hero HP. Options: `--url`, `--seconds`, `--headed`, `--json=<file>`, `--keep`. Run it as `node tools/live_coop_check.mjs` after `npm i playwright && npx playwright install chromium`.
- **Checks:** server `npm test` 152 tests: 151 pass, 1 skipped (PostgreSQL), 0 fail; data validation OK; `tools/test_phase6.gd` 523 / 0; `tools/test_phase9.gd` 572 / 0 (lobby 49 / 0); web export exit 0, `index.pck` 18,964,852 bytes, SHA-256 `e543dcc06e189af4e631d8093fb70ad69d43fd94372b309b088deb356b98a0b8`. 2-player Archer + Templar bot of the full Mission 1 (seed 4242): success, 18/18 waves, 4/4 civilians, 14/14 containers, boss dead at 405.2 s sim — the same run also completed before the change (398.3 s), so the bot does not show the change.
- **Fly.io live check (new build, cloud Chromium, host Archer `p_5b680dd8`, guest Templar `p_e3736038`, room `XK4P82`):** lobby tips as above on both pages; ADD CPU added CPU 1 Healer (the Archer was taken) and both pages returned to the normal caption; REMOVE put the tips back. Both READY → START → cutscene skipped → Bandit Territory. Both heroes at the camp (host x 1405–1426, guest x 1348–1370) for 8 s: 3 bandits alive (`forest_trail_1_*`: 2 swordsmen, 1 archer), wave 2 count 0 for the whole window. The standing host fell at 4.5 s and a 22 s fight attempt ended with both heroes downed (MISSION FAILED, wave 1 still alive), so the live "wave 2 after the clear" step was not reached in the browser; the server test covers it.
- **`tools/live_coop_check.mjs` run (headless Chromium shell in this VM, software rendering; room `HMJ9RQ`, host `p_56351670`, guest `p_b0fd418b`):** RESULT OK, exit 0. Spawn: both 14 fps (12–14), 18 draw calls (18–38), 889 primitives. Camp (walked 7.6 s, host x 1364, guest x 1321): host 16 fps (13–16), 26 draw calls (21–46), 1,101 primitives; guest 16 fps (13–16), 27 draw calls (21–50), 1,101 primitives; wave 1 = 3 alive, wave 2 = 0, 3 in view; host downed, guest 106 HP. Fps here is lower than in the cloud browser (18–29) because the headless shell has no GPU. The script needs Chromium's system libraries on Linux (here they were extracted to `/tmp`; a normal desktop or CI image has them).
- **Hosted copies:** Fly.io now serves `e543dcc0…` (deployed 2026-12-24 02:05 UTC; Machine `4d891d2dea93e8` healthy, `/healthz` OK; served `index.pck`, `index.wasm` and `index.js` match the local export). Freebuff and GitHub Pages still serve the tutorial build (`e2dca13b…`, 18,948,248 bytes).
- **Not checked:** a human play-test of the tuned camp (the scripted players do not dodge, block or use potions); whether the outer camp waves need a similar pass; a real GPU, Firefox and Safari.
- Full notes: [Phase 10 Report §12.13](docs/PHASE_10_REPORT.md).

## Hosted Copies Updated — First-Camp Frame Rate Build (2026-12-24)

The Fly.io link serves the co-op first-camp frame rate build (the code and notes of the section above, GitHub `main` `a37777d`); Fly.io was updated again later on 2026-12-24 to `e543dcc0…` (section above). Freebuff and GitHub Pages still serve the tutorial build (`e2dca13b…`, 18,948,248 bytes) below.

- **Fly.io** (`https://yes-your-grace-coop.fly.dev/`, app `yes-your-grace-coop`): deployed 2026-12-24 01:40 UTC; Machine `4d891d2dea93e8` healthy, `/healthz` OK; the served `index.pck` is 18,964,340 bytes, SHA-256 `eeacaadc53003b004ad40ec6cd99141906937dcf5285d38d50e22bfd48233ac4` (same as the local export).
- **Two-player co-op session on the Fly.io link (new build; two real players: host Archer `p_13ddf37f`, guest Templar; cloud Chromium on a virtual GPU; host page in a tab and the guest in its own browser window; `window.__realmbreakers.perf` sampled every 100 ms on both pages):**
  - CREATE PARTY → invite link → guest joins → both READY → host START MISSION → shared cutscene skipped → Bandit Territory with both heroes (x 96 / 142; Archer 90 HP, Templar 170 HP).
  - **At spawn (no enemies):** host 29 fps median (27–30), 18 draw calls (38 on the one HUD-redraw frame), 889 primitives; guest 29 fps median (27–31), 18 draw calls (38), 889 primitives. Engine process 23.5–23.8 ms, physics 0.5–0.6 ms, server publish 1.3–1.4 ms median.
  - **First camp with enemies** (6 s window; host at x 1405, guest at x 1377; 7 bandits alive, 3–4 in view on each page; both players firing with LMB; the host was downed in the last ~1.9 s, the guest stayed up): host 19 fps median (16–21), 29 draw calls median (21 low, 48 at p90, 55 max), 1,257 primitives median (2,811 max); guest 18 fps median (17–20), 29 draw calls median (21 low, 49 at p90, 51 max), 1,255 primitives median (2,851 max). Process 36–37 ms, physics 0.7–0.9 ms, publish 2.0–2.1 ms median (17.6 ms max once).
  - **Earlier fight window in the same session** (8 s window; host at x 1265, guest at x 1362; 7 bandits alive, 3 in view; both heroes were downed partway through → MISSION FAILED on both pages → RETRY restarted at the Forest Trail checkpoint): host 22 fps median (20–25), 23 draw calls median (18 low, 46 at p90, 67 max), 1,380 primitives median; guest 23 fps median (21–24, 17 min), 22 draw calls median (16 low, 50 at p90, 66 max), 1,350 primitives median.
  - Both pages draw the same scene from two nearby cameras: idle frames use 16–18 draw calls (cached HUD), HUD-redraw frames 45–67.
- **Note on the numbers:** both game pages ran in one cloud browser on one virtual GPU, and a background tab renders no frames (requestAnimationFrame 0 per second; its fps reading is stale), so the guest had to be in its own window. A desktop GPU was not available.
- **Not checked:** a real GPU or desktop browser; Freebuff and GitHub Pages on the new build; a full Mission 1 on the new build.

## Hosted Copies Updated — Tutorial Build (2026-12-24)

All three hosted copies (Fly.io, Freebuff and GitHub Pages) served the same web export, rebuilt from `main` (`ef98a3b`) with Godot 4.8 release (Fly.io was updated again later on 2026-12-24 to the frame rate build `eeacaadc…`, see the section above; Freebuff and GitHub Pages still serve this build): `index.pck` 18,948,248 bytes, SHA-256 `e2dca13b10f7eeadef709822f9de53eeb1e4db01b76a1000b534412500b58546`; the engine files (`index.js` 282,807 bytes, `index.wasm` 32,012,415 bytes, `index.html` 5,456 bytes, worklets, icon) are the same as before.

- **What changed against the previous hosted build (`05ee8d1c…`, 18,959,812 bytes):** the previous build already contained the tutorial code (its `arena.gdc`, `arena_hud.gdc`, `main_menu.gdc`, `character_select.gdc` and `training.json` are byte-identical to the new export). The rebuilt `index.pck` differs in only two compiled scripts, both from the test repair of 2026-12-23: `src/core/ui_kit.gdc` (`draw_fps()` reads the `Settings` autoload from the scene tree) and `src/ui/boss_cutscene_overlay.gdc` (the headless-only early close). Neither changes browser play. The old pck also carried two leftover files that the new export does not include (`.godot/imported/index.png-7e97af7272d6fa0065ffc53e96463470.ctex` and `build/web/index.png.import`).
- **Site payload:** rebuilt with `node site/build_site.mjs` into `site/public` (`index.pck` 18,948,248 bytes; `wasm/index.wasm.0` 16,777,216 bytes + `wasm/index.wasm.1` 15,235,199 bytes).
- **Fly.io** (`https://yes-your-grace-coop.fly.dev/`, app `yes-your-grace-coop`): `fly deploy --ha=false --remote-only`, deployed 2026-12-24 00:33 UTC; version 30, Machine `4d891d2dea93e8` (`iad`) started, health check passing, `/healthz` OK; the served `index.pck` matches the local build.
- **Freebuff** (`https://yes-your-grace-4k28nh.freebuff.site/`): production deploy `yyg-site-deploy-20261224-tut-01` at 00:33 UTC, published; the served `index.pck` matches the local build, `index.wasm` joins to 32,012,415 bytes; `/healthz` OK. Use `?ws=wss://yes-your-grace-coop.fly.dev/ws` for multiplayer on this copy.
- **GitHub Pages** (`https://domino1155.github.io/yes-your-grace/`): workflow `deploy-pages.yml` run 65 (`workflow_dispatch` at 00:33:55 UTC, success at 00:34:29 UTC; the workflow copies the build from the Freebuff site); the served `index.pck` matches the local build.
- **Live check — tutorial on the Fly.io link (cloud Chromium, desktop viewport, 16–25 FPS, real mouse clicks and key presses):**
  - main menu: seven buttons, TUTORIAL at (36, 173, 220 × 31) between PLAY SOLO and COMBAT ARENA;
  - click TUTORIAL → hero select, mode `tutorial`, "SELECT A HERO"; click the Archer card → "START TUTORIAL" enabled; click START TUTORIAL → arena in tutorial mode: guide card 1/7 MOVE ("HOLD A OR D TO WALK ACROSS THE TRAINING GROUND."), SKIP TUTORIAL at (542, 96);
  - all seven steps completed with real input: MOVE (held D, x 96 → 544), JUMP (SPACE), ATTACK (aimed at the training dummy at x 700, LMB; dummy 300 → 272 HP, hits 2), ABILITY (R armed, LMB cast Volley at the dummy; mana 80 → 54.8), BLOCK (held RMB; blocking true, stamina 100 → 91 → 83), DASH (SHIFT toward the cursor; x 703 → 593, stamina 80), PEDESTAL (walked to the Iron Skin pedestal at x 320, F; buff `damage_reduction` taken);
  - end panel: "TUTORIAL COMPLETE" / "YOU KNOW THE BASICS. MISSION 1 IS WAITING.", PLAY MISSION 1 focused, buttons PLAY MISSION 1 / REPLAY TUTORIAL / RETURN TO MENU, SKIP TUTORIAL hidden;
  - click REPLAY TUTORIAL → step 1/7 MOVE again, hero back at x 96, toast TUTORIAL RESTARTED, SKIP TUTORIAL visible again; click SKIP TUTORIAL → "TUTORIAL SKIPPED" panel with PLAY MISSION 1 focused; click RETURN TO MENU → main menu. No page errors (`window.__rbErrors` 0).
- **Live check — Freebuff and GitHub Pages:** both load to the main menu with TUTORIAL (same rect); TUTORIAL → hero select `tutorial` → Archer → START TUTORIAL → 1/7 MOVE with SKIP TUTORIAL visible → held D → 2/7 JUMP; no page errors.
- **Not checked:** the full seven-step run was done on the Fly.io link only (Freebuff and GitHub Pages were checked to step 2/7); multiplayer on the new build; a real phone; sound; a screenshot of the tutorial on the live link.

## Stale Headless Test Suites Repaired (2026-12-23)

- **What was wrong:** Mission 1 now opens with the pre-mission cutscene video (`cutsceneDone`), and the boss arrival and boss defeat are videos too. The older test suites still built the solo mission without `cutsceneDone: true`, so `_begin_mission()` asked for the `cutscene` screen instead of starting the mission and every check after it failed. In a headless run the boss video overlay also kept "playing" (no picture, but the player holds for the full video: 30.5 s arrival, 32.5 s defeat), so the boss fight and the result screen never came in time. `tools/test_phase9.gd` had one more problem: `UiKit` failed to compile (see below).
- **Boss video overlay in headless runs (`client/src/ui/boss_cutscene_overlay.gd`):** when `DisplayServer.get_name() == "headless"` the overlay closes at once with state `"unavailable"` instead of playing the video. The mission then does what it already does when a video is missing or cannot start: the boss fight starts at once (arrival) and the result screen opens when the win rule is met (defeat). Real runs (desktop, web) play the videos as before.
- **`UiKit` in `-s` test scripts (`client/src/core/ui_kit.gd`):** `draw_fps()` now reads the `Settings` autoload from the scene tree (`Engine.get_main_loop().root.get_node_or_null("Settings")`) instead of the autoload name. As a global class compiled before the autoloads exist in a `-s` run, `ui_kit.gd` failed with `Identifier not found: Settings`, so every `UiKit.*` call failed (main menu, hero select, lobby buttons, pause labels).
- **`tools/test_phase6.gd` — 523 passed, 0 failed (was 309 / 101):**
  - the payload carries `cutsceneDone: true`; the intro checks now verify the mission starts at once (no briefing, no section 1 story card, hero active, exploration cue, section 01, banner toast);
  - the boss arrival checks verify the headless video flow: overlay closed (`unavailable`, freed), no in-engine cinematic, boss phase `fight` at once, `intro_started` + `intro_finished` events, boss bar visible, camera focus cleared, hero control back, section `rusk_hall`, phase 1, Rusk sprite view loaded;
  - the death checks verify the defeat video was requested and closed (`defeat_cutscene_started` + `defeat_cutscene_ended` with state `unavailable`, `deathLeft` 0), and then the new win-rule checks run: boss dead with 2/4 civilians → no result screen, objective `RESCUE THE REMAINING CIVILIANS`; the 2 missing civilians rescued → MISSION SUCCESS;
  - the second run verifies the same arrival flow and the win rule with 4/4 civilians (MISSION SUCCESS again, completion count 2), and Next Mission → `mission_2_blackthorn_fortress`;
  - two other stale parts updated: waves are `enter` triggers now (`forest_trail_2` at x 1180, `ambush_2` / `ambush_3` at x 7430 / 7740), so the test walks the hero into each trigger instead of waiting for the previous wave to clear; Next Mission on Mission 1 now loads Mission 2 (missions.json), so the old "MORE MISSIONS COMING SOON" checks became the Mission 2 navigation checks (`navigate("mission", {missionId: "mission_2_blackthorn_fortress", ...})`, duplicate press ignored).
- **`tools/test_actions.gd` — 154 passed, 0 failed (was 105 / 49):** payload carries `cutsceneDone: true`; the solo mission control checks (ability, block, dash) run again.
- **`tools/test_phase9.gd` — 572 passed, 0 failed (was 487 / 20):** the `UiKit` fix repairs the 9 menu / hero select / lobby / pause-label checks; the mission interface checks now verify `BEGIN MISSION` navigates to the `cutscene` screen (`mission_1_intro`, `next: "mission"`, `nextPayload.cutsceneDone: true`), then start the mission with `cutsceneDone: true` (no story card, exploration cue and music, forest ambience, hero active, objective strip `ADVANCE ALONG THE BANDIT ROAD` / `SEC 01/12  -  CIVILIANS 0/4`); ABANDON MISSION → MISSION FAILED, RETRY MISSION and RETURN TO MAIN MENU run as before.
- **`tools/test_phase7.gd` — 428 passed, 0 failed (was 386 / 38):** payload carries `cutsceneDone: true`; the potion, pickup, buff and future-unlock checks run again.
- **`tools/test_mission2.gd` — 585 passed, 0 failed:** its Mission 1 part now waits for the boss fight at the hall threshold (the arrival video closes at once in headless) instead of waiting for the in-engine cinematic.
- **Not touched / not checked:** the video overlays were not viewed in a browser in this pass (real playback is unchanged; only the headless branch was added). Other suites were not re-run except `test_menu.gd` 46 / 0, `test_tutorial.gd` 133 / 0, `test_feedback.gd` 201 / 0 and `test_replay_rewards.gd` 214 / 0.

## Gameplay Update — Character Scale, Terrain and Crouch Drop

- **Actor scale:** heroes, enemies and civilians are drawn at scale `1.0` in the solo mission, online mission and Combat Arena (`client/src/core/actor_scale.gd`; hero 65 px, civilian 60 px, training dummy 1.5×). Hitboxes, body sizes and speeds do not change; menus and showcases keep their old sizes.
- **Props:** tents, watch post, banners, gate, torches, signpost, crates, campfire, pines, palisade, arena pillars, balustrades and pedestals are larger, so the hero looks small next to them. The watch post moved from x 900 to x 1560.
- **Terrain (Mission 1, `shared/data/encounters.json` → `terrain`):** a fallen log (x 816–852, top y 292) and a barricade (x 884–916, top y 294) block walking and must be jumped; a stone terrace (x 1118–1176, top y 244) with stairs on both sides; three one-way wooden decks (trail deck x 940–1030 y 284, terrace plank x 1124–1170 y 208, watch deck x 1396–1490 y 284) that the hero can jump up onto from below.
- **Terrain rules (identical in `client/src/combat/terrain.gd`, `server/src/sim/terrain.ts` and the client prediction in `mp_mission.gd`):** step-up 16 px, step-down 14 px; solids block from the side, one-way decks only catch a falling hero; stairs are walkable ramps; **hold `S` and press `Space` on a deck to drop through to the floor below** (on solid ground or stairs this is a normal jump).
- **Online:** input v2 has an optional `crouch` flag (defaults to false, so old clients stay valid); the server simulates terrain and the client predicts it locally. AI enemies walk the same terrain.
- **Checks:** 56 server tests (8 new terrain tests), 2 stress tests, 94 GDScript terrain checks, 885 combat, 1082 Phase 3, 833 Phase 4, 30 real-client multiplayer checks, input map and data validation — all passing ([log](docs/evidence/phase-6-tests.txt)).
- **Browser (solo mission, final build):** new scale and props, the log blocks the hero and a jump clears it, the hero climbs the stairs and crosses the terrace, crouch + jump on a solid ramp is a normal jump. Screenshots: [scale](docs/evidence/phase-6-scale-solo.png), [log blocks](docs/evidence/phase-6-log-blocks.png), [jump over the log](docs/evidence/phase-6-jump-log-and-barricade.png), [stairs and terrace](docs/evidence/phase-6-stairs-terrace.png), [terrace and right stairs](docs/evidence/phase-6-terrace-and-right-stairs.png), [crouch + jump on solid ground](docs/evidence/phase-6-crouch-jump-solid.png).
  Not seen in the browser on the final build: jumping up onto a deck and the `S` + `Space` drop-through (the slow preview browser made timed key sequences unreliable); these are covered by the headless tests above. Online sessions with the new terrain were not viewed in the browser either (covered by the 30 real-client headless checks).

## Documents

| Document | Purpose |
| --- | --- |
| [Narrative Bible](docs/NARRATIVE_BIBLE.md) | Authoritative story reference: world, characters, all nine missions, bosses, dialogue, narrative rules and Mission 1 development priority. |
| [Game Design Document](docs/GAME_DESIGN.md) | Vision, controls, five heroes, combat model, enemies, Rusk boss, Mission 1, rescue, loot, progression and multiplayer rules. |
| [Network Protocol](docs/NETWORK_PROTOCOL.md) | Implemented protocol v1 (Phase 0 proof) and protocol v2 (`realmbreakers.v2`, Phase 5 multiplayer), WSS lifecycle, error codes, authentication and room design, reconnect strategy. |
| [Technical Architecture](docs/TECHNICAL_ARCHITECTURE.md) | Godot 4.8 browser limits, client/server architecture, authority model, protocol, prediction, persistence, deployment and PoC details, and the implemented Phase 5 multiplayer design. |
| [Art Direction](docs/ART_DIRECTION.md) | Modern pixel-art style guide: resolution, sprite sizes, palettes, animation, environments, VFX, UI, asset pipeline. |
| [Phase 8 Report](docs/PHASE_8_REPORT.md) | Production art and animation pipeline: hero showcases, VFX sprite set, wiring, import settings, asset inventory, not-viewed items. |
| [Phase 10 Report](docs/PHASE_10_REPORT.md) | Final QA, balancing and deployment: hero/enemy balance, party scaling, boss and mission testing, multiplayer tests, browser compatibility, performance, deployment, limits and approval items. |
| [Mission 2 Report](docs/PHASE_11_REPORT.md) | Mission 2 Blackthorn Fortress: mission chain, two new mercenary enemies, General Kael Vorn boss kit, tower arrow-volley hazard lanes, co-op slice, tests, browser checks, limits and review items. |
| [Replay Rewards Report](docs/PHASE_12_REPORT.md) | Mission 1 replay rewards: medals and rank rules, per-hero profile records, weekly online best-time list, protocol and HTTP route, tests, browser checks, limits and review items. |
| [Feedback and Error Reports Report](docs/PHASE_13_REPORT.md) | Player feedback form and automatic browser error reports: form and buttons, error capture, payloads, server store and HTTP routes, tests, browser checks, limits and review items. |
| [Accounts, Cloud Saves and Database Report](docs/PHASE_15_REPORT.md) | Accounts and sessions, cloud save merge, the PostgreSQL/SQLite database layer, backups and restore, legacy JSON import, client account screen, checks, limits and review items. |
| [Cross-Browser and Sound Report](docs/PHASE_14_REPORT.md) | Cross-browser smoke check in Chromium, Firefox and Edge, offline analysis of all 51 audio files, runtime audio state and measured output stream, findings, limits and review items. |
| [Phase 9 Report](docs/PHASE_9_REPORT.md) | UI, audio and presentation polish: audio assets and director, UI polish per screen, HUD layout, Mission Failed, browser checks, not-verified items. |
| [Asset Inventory](docs/ASSET_INVENTORY.md) | Every sprite set, the VFX set, the environment set, the audio files and the remaining procedural placeholders. |
| [Development Roadmap](docs/DEVELOPMENT_ROADMAP.md) | Phases 0–10, deliverables, gates, current status and approval rules. |
| [Project Structure](docs/PROJECT_STRUCTURE.md) | Repository tree, ownership rules and naming conventions. |
| [Phase 0 Report](docs/PHASE_0_REPORT.md) | Foundation: implemented, tested, outstanding, risks and approval decisions. |
| [Phase 1 Report](docs/PHASE_1_REPORT.md) | Browser foundation and basic gameplay: implemented, tested, not tested, outstanding, decisions. |
| [Phase 2 Report](docs/PHASE_2_REPORT.md) | Combat and ability framework: statistics, health, mana, combat, abilities, buffs, HUD, arena, tests, not-covered items. |
| [Phase 3 Report](docs/PHASE_3_REPORT.md) | Hero roster and character selection: five heroes, selection screen, Mission 1 solo slice, tests, not-covered items. |
| [Phase 4 Report](docs/PHASE_4_REPORT.md) | Bandit enemy faction and civilian rescue system: four archetypes, AI, rope-only damage, rewards, encounter layout, tests, not-covered items. |
| [Phase 5 Report](docs/PHASE_5_REPORT.md) | Online multiplayer and co-op: protocol v2, server authority, party menu, lobby, prediction and interpolation, revive, failure and success, disconnects, browser sessions, tests, not-covered items. |

**Story:** the [Narrative Bible](docs/NARRATIVE_BIBLE.md) is the authoritative reference for the whole campaign. Only Mission 1 is in the current scope. Its boss is **Rusk, the Bandit Captain**.

## Repository at a Glance

```text
client/      Godot 4.8 project (solo game: shell, combat arena, five heroes, Mission 1; plus the Phase 5 multiplayer client: Net autoload, party menu, lobby, multiplayer mission; proof scene kept)
server/      Node.js 24 + TypeScript backend (health, static serving, WS protocol v1 + v2, rooms and authoritative mission simulation)
shared/data/ Canonical, validated game data (balance, heroes, enemies, buffs, loot, civilians, missions, training, encounters)
shared/protocol/ Shared TypeScript network contracts (protocol v1 and protocol v2)
tests/       Automated Node tests for the shared contracts, canonical data, rules, simulation and rooms
docs/        Narrative bible, design, protocol, architecture, art guide, roadmap, structure, reports and evidence
art_src/     Generators and editable masters for UI art, sprites and audio (art_src/audio/audio_sheet.py -> client/assets/audio/)
tools/       Local helpers (dev-cert.sh, data sync, input map apply/verify scripts, headless test suites incl. test_phase9.gd, live_coop_check.mjs two-player live check)
```

Key Phase 1 code:

- [`client/src/app.gd`](client/src/app.gd) — screen manager and browser state bridge hook.
- [`client/src/autoload/settings.gd`](client/src/autoload/settings.gd) — settings autoload, runtime InputMap rebuild, `localStorage` / desktop persistence.
- [`client/src/ui/`](client/src/ui) — loading, main menu, character select, multiplayer, settings and credits screens.
- [`client/src/gameplay/placeholder_hero.gd`](client/src/gameplay/placeholder_hero.gd) — placeholder Knight movement and state.
- [`client/src/gameplay/camera_rig.gd`](client/src/gameplay/camera_rig.gd) — side-scrolling camera with bounds, zoom and target list.
- [`client/src/gameplay/test_level.gd`](client/src/gameplay/test_level.gd) — test level geometry, HUD and pause overlay.
- [`client/src/core/web_bridge.gd`](client/src/core/web_bridge.gd) — browser debug/test bridge (`window.__realmbreakers`).
- [`tools/sync_client_data.mjs`](tools/sync_client_data.mjs) — copies `shared/data/*.json` to the gitignored `client/data/`.
- [`client/project.godot`](client/project.godot) — main scene `res://scenes/app.tscn`, `Settings` autoload, 640 × 360 logical viewport and 11 input actions.
- [`client/src/proof/connection_proof.gd`](client/src/proof/connection_proof.gd) — unchanged Phase 0 connection proof.
- [`server/src/net/ConnectionHub.ts`](server/src/net/ConnectionHub.ts), [`shared/protocol/v1.ts`](shared/protocol/v1.ts), [`shared/data/`](shared/data), [`tests/`](tests) — Phase 0 backend and contract, unchanged.

Key Phase 2 code:

- [`client/src/combat/combat_engine.gd`](client/src/combat/combat_engine.gd) — combat world: casts, areas, projectiles, events, ability kinds.
- [`client/src/combat/combatant.gd`](client/src/combat/combatant.gd) — one fighter built from data: stats, health, mana, cooldowns, buffs, shield, downed state.
- [`client/src/combat/status_set.gd`](client/src/combat/status_set.gd) — buffs (never stacked), slows, freeze with immunity, stun, shield, blocking, damage over time.
- [`client/src/combat/combat_rules.gd`](client/src/combat/combat_rules.gd), [`combat_stats.gd`](client/src/combat/combat_stats.gd), [`combat_resolver.gd`](client/src/combat/combat_resolver.gd), [`combat_projectile.gd`](client/src/combat/combat_projectile.gd) — rules, stats, damage formula, projectile data.
- [`client/src/arena/arena.gd`](client/src/arena/arena.gd) — combat arena: dummies, pedestals, potions, pause, reset; presentation in [`arena_world.gd`](client/src/arena/arena_world.gd), [`arena_fx.gd`](client/src/arena/arena_fx.gd), [`arena_hud.gd`](client/src/arena/arena_hud.gd), input in [`arena_hero.gd`](client/src/arena/arena_hero.gd).
- [`shared/data/training.json`](shared/data/training.json) — arena size, dummies, spawns and buff pedestals.
- [`tools/test_combat.gd`](tools/test_combat.gd) — headless combat framework tests (885 checks).

Key Phase 5 code:

- [`client/src/net/net.gd`](client/src/net/net.gd) — `Net` autoload: v2 WebSocket client, input stream, snapshot buffer, reconnect and resume.
- [`client/src/ui/multiplayer_menu.gd`](client/src/ui/multiplayer_menu.gd), [`client/src/ui/lobby_screen.gd`](client/src/ui/lobby_screen.gd) — party menu and lobby.
- [`client/src/mission/mp_mission.gd`](client/src/mission/mp_mission.gd), [`mp_world.gd`](client/src/mission/mp_world.gd), [`mp_fx.gd`](client/src/mission/mp_fx.gd) — multiplayer mission: prediction, interpolation, HUD, revive, results, leave confirm.
- [`shared/protocol/v2.ts`](shared/protocol/v2.ts) — protocol v2 contract and validation.
- [`server/src/lobby/RoomManager.ts`](server/src/lobby/RoomManager.ts) — rooms, lobby rules, grace, results, resume.
- [`server/src/sim/mission.ts`](server/src/sim/mission.ts), [`combat.ts`](server/src/sim/combat.ts), [`ai.ts`](server/src/sim/ai.ts), [`civilians.ts`](server/src/sim/civilians.ts) — authoritative mission simulation (TypeScript port of the combat core).
- `client/build/web/mp_test.html` — build-output test grid page (four clients) used for the multi-client browser runs.

## Run the Browser Build Locally

Requirements:

- Node.js 24+
- Godot 4.8 stable and its matching Web export templates (`web_nothreads_release.zip`)
- `npm ci` dependencies from `server/package-lock.json`

```bash
# 1. Install server dependencies, validate data, run tests (tests also build)
cd server
npm ci
npm run validate:data
npm test
npm run test:stress   # optional: 24-player load + disconnect/reconnect/host-loss chaos on a private port

# 2. Sync shared data into the client and verify the input map (from the repository root)
node tools/sync_client_data.mjs
godot --headless --path client --script ../tools/verify_input_map.gd
godot --headless --path client --script ../tools/test_combat.gd

# 3. Export the Godot Web build
cd client
godot --headless --path . --import
godot --headless --path . --export-release "Web" build/web/index.html

# 4. Start the server (from server/)
cd ../server
ALLOWED_ORIGINS=http://localhost:3000,https://localhost:3000 \
POC_STATIC_DIR=../client/build/web \
node dist/server/src/index.js

# 5. Open http://localhost:3000 in a browser.

# Optional: feedback and error reports are stored in server/var/feedback.json.
# FEEDBACK_STORE=/path/feedback.json sets another file; FEEDBACK_KEY=<secret>
# turns on GET /reports?key=<secret> to read them over HTTP.

# Optional: real GDScript client test with 8 clients in 2 rooms (run from the repository root
# while the server is running; RB_WS_ORIGIN sets the Origin header, default http://localhost:3000)
cd client
godot --headless --path . -s ../tools/test_mp_client.gd -- --ws=ws://127.0.0.1:3000/ws
```

The game loads the exported build at the site root. The Phase 0 connection proof is still available as its own scene when run from the Godot editor (`client/scenes/proof/connection_proof.tscn`).

`ALLOWED_ORIGINS` is required and must list exact page origins. When the page is served over HTTPS (for example behind a preview proxy or reverse proxy), the Phase 0 proof client uses `wss://<same-host>/ws`; add that exact HTTPS origin to `ALLOWED_ORIGINS`. Local Node TLS mode and `tools/dev-cert.sh` are for local protocol tests only.

## Share a Playtest Site (Static Public Link)

The Godot Web export is published as a static Freebuff Site:

- **Playtest link (public, shareable):** https://yes-your-grace-4k28nh-preview.freebuff.site
- Site id, URLs and paths: `site/site.json`; deploy manifest: `deploy.json`; worker: `site/worker.mjs`.

**Solo missions and the Combat Arena work from this link in any browser.** Play Multiplayer needs the authoritative Node game server (WebSocket `/ws`) and does not connect on this static site. For online co-op, use the Fly.io link above (game page and server on one host).

Redeploy after a new Web export (from the repository root):

```bash
node site/build_site.mjs   # copies client/build/web to site/public and splits index.wasm into two parts (25 MiB per-file site limit)
# then deploy deploy.json to the preview environment of the site (Sites deploy tool)
```

`site/worker.mjs` joins the wasm parts back into `/index.wasm` (`Content-Type: application/wasm`, `Cache-Control: no-cache`).

## Controls (Phase 1 Defaults, Remappable in Settings)

| Action | Keyboard / mouse | Controller |
| --- | --- | --- |
| Move Left / Move Right | `A` / `D` | Left stick left / right |
| Jump (hold for height) | `Space` | A / Cross |
| Crouch (crouch + jump drops through wood) | `S` | Left stick down |
| Aim Up (Phase 1 placeholder only) | `W` | Left stick up |
| Primary Attack | Left mouse button | X / Square |
| Ability (arm with cursor; left click casts) | `R` | Y / Triangle |
| Block (hold) | Right mouse button | LT / L2 |
| Dash | `Shift` | B / Circle |
| Use Potion | `Q` | LB / L1 |
| Revive | `E` | RT / R2 |
| Interact | `F` | RB / R1 |
| Pause | `Esc` | Start |

Menus use the arrow keys / left stick / D-pad to move focus, Enter or controller A to confirm, Esc or controller B to go back.

**Aiming and abilities in the combat arena (implemented in Phase 2)** (see [Game Design §3.2](docs/GAME_DESIGN.md#3-controls) and the [Design Change Log](docs/GAME_DESIGN.md#16-design-change-log)):

- Heroes aim with the **mouse cursor**. The cursor sets the attack direction and the hero's facing while the hero can still move, crouch and jump.
- **Left click** attacks toward the cursor. **`R`** arms the hero's single ability: the cursor becomes the ability cursor and the range, AOE circle or buff-target highlight is shown at the cursor (clamped to the ability range). **Left click** then casts the ability; `R` again cancels the aiming mode. Every ability has a cooldown and a mana cost.
- **Right click (hold)** is **Block** for all heroes: it drains stamina, roots the hero, stops attacks and abilities, and **negates all incoming damage** (melee, projectiles, splash, area hits and damage over time: 0 damage, shown as BLOCKED) until released or until stamina reaches 0. `blockDamageReduction` is 1.0 in `shared/data/balance.json`; the guard block is applied in `Combatant.take_damage` (`client/src/combat/combatant.gd`) and `Combatant.takeDamage` (`server/src/sim/combat.ts`). **`Shift`** performs a short **Dash** (110 px, 0.14 s) toward the cursor; it costs 20 stamina and has a 0.5 s cooldown.
- **Block and dash animations:** every hero has its own guard loop and dash burst. Block: Archer braces behind the upright bow; Templar raises the kite shield; Berserker crosses both axes; Healer raises the staff with a teal ward arc; Mage raises the staff with an icy arcane ward arc. Dash: Archer leaping lunge, Templar shield-first charge, Berserker bull rush, Healer floating glide-step, Mage arcane blink-step. Review sheet: `docs/art/block_dash_sheet.png`.
- **Archer aims his bow at the cursor:** the Archer's bow and both arms always point at the cursor in all 360 degrees. The sprite set has aim strips for idle, run, jump, fall, land, block, dash, attack_primary and ability_volley: 13 right-facing aim frames from straight down (-90°) to straight up (+90°) in 15° steps, mirrored for facing left, for 24 world directions. Review sheet: `docs/art/archer_aim_sheet.png`. The neutral `jump` and `fall` strips hold and aim the bow forward too (the 0° aim frames), so no jump or air frame is un-aimed. Other heroes and reaction poses (hurt, heal, revive, victory) keep their own frames.
- **Stamina:** every hero has a stamina bar under mana. Maximum stamina differs per hero: archer 100, templar 140, berserker 115, healer 90, mage 80. Blocking drains 15 stamina per second; stamina regenerates at 20 per second after 0.6 s without blocking or dashing. Values live in `shared/data/heroes.json` (`stats.maxStamina`) and `shared/data/balance.json` (`rules`).
- **Healer:** Radiant Bolt (left click) damages enemies only and never heals allies. The ability is **Heal** (`R`, then left click): an AOE heal for allies at the cursor.
- **Templar:** the ability is **Shield** (`R`, then left click on himself or an ally): a temporary shield that absorbs damage.
- **Arena keys:** `A`/`D` move, `Space` jump, `S` crouch, left click attack, `R` ability aim (`R` again cancels, left click casts), hold right click to block, `Shift` dash, `Q` potion, `F` take a pedestal buff, `Esc` pause. `W` / aim up is not used in the arena; the action is kept only so the Phase 1 test level still works.
- Controller aim with the right stick is not done yet (listed as outstanding in the [Phase 2 Report](docs/PHASE_2_REPORT.md)).

The Phase 1 **test level** (Play Solo) still uses the table above unchanged. `shared/data/heroes.json` now holds the new abilities (Shield, Heal, 10 in total).

## Data Changes

`shared/data/` is the single source of truth for gameplay numbers. `shared/protocol/` is the single source of truth for the WebSocket contract. After either changes:

```bash
cd server
npm run validate:data
npm test
node ../tools/sync_client_data.mjs
```

The validator rejects broken references and rule violations (for example, party-size damage scaling or locked boss attacks in the wrong phase). `npm test` builds the server and shared contract, then runs the automated tests. `client/data/` is generated and ignored; never hand-edit it. Update the matching document when a rule, number or message changes. Any breaking protocol change needs a new protocol version and subprotocol.

## What Happens Next

Phase 10 is complete: release 1.0.0 is hosted at https://yes-your-grace-coop.fly.dev/ (online co-op, game page + server) and https://yes-your-grace-4k28nh.freebuff.site/ (static mirror), and delivered for approval.

The open items are listed in the [Phase 10 Report §12 and §14](docs/PHASE_10_REPORT.md): acceptance of 1.0.0, the Berserker/Templar solo bot failures, the outer camp difficulty for 2–4 players, whether to host the Node/WSS backend separately, and whether a real-GPU and Firefox/Safari check are required before the release is called finished.

Open items for Phase 9 approval are listed in the [Phase 9 Report §5.3 and §7](docs/PHASE_9_REPORT.md): acceptance of the synthesised audio set and its mix defaults, MISSION FAILED as the result of pause → ABANDON MISSION with solo revive rules unchanged, the HUD top-strip changes (the `ESC PAUSE` hint is dropped when labels do not fit; the mission subtitle line shows the mission title and the counters moved to the OBJECTIVE strip), and confirmation that the lobby with live players and the online mission belong to the Phase 10 browser pass (they need a running game server). The preview build is deployed; the production site was not changed. Phase 10 (after approval) is balancing, testing, optimisation and deployment. See the [Development Roadmap](docs/DEVELOPMENT_ROADMAP.md).
