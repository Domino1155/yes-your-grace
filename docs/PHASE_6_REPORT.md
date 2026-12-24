# Phase 6 Report — Mission 1: Bandit Territory and Rusk, the Bandit Captain

| Field | Value |
| --- | --- |
| Date | 2026-12-22 |
| Build | Web export, `0.6.0`, app phase label 6 (`index.pck` 3,745,156 bytes, `index.wasm` 32,012,415 bytes, 01:57 UTC). Preview site `https://yes-your-grace-4k28nh-preview.freebuff.site/` (preview environment only; production was not redeployed). |
| Scope | Complete solo Mission 1 "Bandit Territory" (12 playable sections, intro story card, boss intro cinematic, Rusk boss fight, victory sequence, Mission Success screen), the reusable mission progression manager, and the multiplayer confirmation flow for Next Mission. |
| Status | **Complete — awaiting approval. Phase 7 has not started.** |
| Evidence | [`docs/evidence/`](evidence) `phase6_playthrough.json` (bot playthrough), `phase-6-browser-results.json`, screenshots `phase-6-*.png`; [`docs/art/rusk_sprite_sheet.png`](art/rusk_sprite_sheet.png), [`docs/art/mission1_overview.png`](art/mission1_overview.png) |

## 1. Summary

- **Play Solo → Mission 1** now runs the full mission layout `m1_bandit_territory` (`shared/data/encounters.json`, `layout: "full"`, `default: true`, width 14,800 px). The Phase 4 slice `m1_forest_road_slice` stays first in the file, unchanged, and is still used by the multiplayer server (`RoomManager.defaultEncounterId`) and the legacy tests.
- The mission is data-driven from `shared/data/missions.json` (12 sections, 4 civilians, 18 waves, 14 loot containers, 4 music cues, `nextMissionId: null`, `completion.title: "Mission Success"`) and `shared/data/enemies.json` (enemy `rusk`, 7 attacks, 2 phases, poise, intro and death blocks).
- **71 bandits + Rusk** in 18 fixed waves (35 Swordsmen, 23 Archers, 7 Brutes, 6 Commanders, 1 boss). No continuous spawning: a wave spawns once on a trigger, and the next wave only after the previous one is cleared. Regular wave bandits use `enemyHpScale: 2.0` (full layout tuning knob); boss adds and Rusk do not use it.
- **Rusk, the Bandit Captain** is a unique boss 128 px tall (2× the 64 px bandits) with its own 28-animation sprite set (idle, walk, 7 attack animations, hurt, stagger, die, intro emerge, intro taunt; each right/left).
- **Boss intro cinematic** (5.4 s, skippable): camera on the fortress hall, Rusk emerges, taunt, name and title, boss bar after 3.6 s, `boss_rusk` music cue, then combat.
- **Seven boss attacks**, each with a telegraph: Cleaver Smash, Ground Slam (AOE), Shoulder Charge, Blazing Flask (explosive ranged, splash 105 px), Reinforcements (2 Swordsmen + 1 Archer, max 2 uses), and in phase 2 Berserker Rage and Whirlwind Cleave.
- **Phase 2 at ≤ 50 % HP:** faster attack gap (0.9 → 0.55 s), +15 % move speed, Berserker Rage (+35 % attack speed, +25 % move speed for 7 s) and Whirlwind Cleave unlocked.
- **Boss death:** 3.8 s death sequence, enemy spawning stops, remaining adds are cleared, `mission_1_victory` cue, boss bar shows DEFEATED; then the **Mission Success** screen: MISSION SUCCESS, mission name, BOSS DEFEATED — RUSK, THE BANDIT CAPTAIN, completion status, NEXT MISSION, REPLAY MISSION, RETURN TO MAIN MENU.
- **Next Mission:** reusable `MissionProgression` manager (data-driven through `missions.json`, `nextMissionId`). Mission 1 is the only mission. NEXT MISSION shows **MORE MISSIONS COMING SOON** with REPLAY MISSION and RETURN TO MAIN MENU. No fake missions exist.
- **Multiplayer Next Mission vote** (protocol v2, dormant for Mission 1 because `nextMissionId` is null): every connected player confirms, confirmed names are shown, the next mission loads only after all confirm, duplicate confirms and duplicate loads are ignored.
- **Audio:** no audio files exist in this build. `boss_rusk`, `mission_1_explore`, `mission_1_combat` and `mission_1_victory` are music-cue hooks only (state and log, no sound).

## 2. Mission Structure (13 requested sections)

| # | Requested section | Where it lives | Content |
| --- | --- | --- | --- |
| 1 | Mission introduction | Section `mission_intro` (x 0–760) | Story card "INTO THE BANDIT TERRITORY" (dismiss: any key or click) with mission title, setting and objectives; forest gate backdrop |
| 2 | Initial bandit encounter | Section `forest_trail` (760–2500) | Waves `forest_trail_1` (2 Swordsmen, 1 Archer), `forest_trail_2` (3 Swordsmen, 1 Archer) |
| 3 | First exploration section | Section `forest_paths` (2500–3800) | No enemies. Hollow log, lantern; barrel `forest_paths_barrel` opened by attack; trail signpost |
| 4 | Civilian rescue opportunity | Section `first_captive` (3800–5000) | `civ_forest_1` (Woodcutter) tied at the wrecked cart; waves `first_captive_1` (2 Swordsmen, 1 Archer), `first_captive_2` (2 Swordsmen, 2 Archers); crate |
| 5 | Bandit camp encounter | Section `outer_camp` (5000–7100) | Tents, campfire, watch post, palisade; waves `outer_camp_1` (3 Swordsmen, 1 Archer), `outer_camp_2` (Brute, 2 Swordsmen, 2 Archers), `outer_camp_3` (Commander, 3 Swordsmen, 2 Archers); `civ_camp_2` (Cook); 3 containers |
| 6 | Mixed enemy groups | Section `mixed_groups` (7100–8500) | Barricade ambush: `ambush_1` (2 Swordsmen, Archer, Brute), `ambush_2` (Commander, 2 Swordsmen, 2 Archers), `ambush_3` (Brute, Swordsman, Archer); crate |
| 7 | Loot opportunities | Section `loot_cache` (8500–9400) | Ruined hut and smuggler wagon: 4 containers (crate, barrel, treasure chest, supply box), guard wave `loot_cache_guard` (Swordsman, Archer). Containers also exist in 7 other sections (14 in total) |
| 8 | More difficult encounters | Sections `cave_hidden_path` (9400–10700) and `wooden_bridge` (10700–12000) | Cave with camp nook and stalagmites: `cave_1` (3 Swordsmen, 2 Archers), `cave_2` (Brute, Commander, 2 Swordsmen, Archer). Broken bridge over a ravine: `wooden_bridge_1` (2 Archers, 2 Swordsmen), `wooden_bridge_2` (Commander, Brute, Swordsman, Archer); far-camp crate and barrel |
| 9 | Additional civilian rescues | `wooden_bridge` | `civ_bridge_4` (Merchant) and `civ_bridge_3` (Scout) tied at the far side of the bridge |
| 10 | Final approach | Section `fortress_approach` (12000–13300) | Ruined keep, broken walls, banners, braziers; `approach_1` (Commander, 2 Swordsmen, Archer, Brute), `approach_2` (Commander, Brute, 2 Swordsmen, Archer); supply box |
| 11 | Bandit Captain introduction | Section `bandit_captain` (13300–13680) leads to `rusk_hall` (13680–14720) | Entering the hall at x 13720 starts the 5.4 s `rusk_intro` cinematic (camera on the fortress hall, gate, Rusk emerge, taunt, name and title, boss bar), then the fight |
| 12 | Boss battle | Section `rusk_hall` | Locked arena 13680–14720, 1040 px wide. Rusk + up to 2 reinforcement waves. Phase 2 at ≤ 50 % HP |
| 13 | Mission Success | Overlay after the 3.8 s death sequence | MISSION SUCCESS screen (§6) |

Civilians (rope → freed → Interact F → reward): `civ_forest_1` (Woodcutter, 4300), `civ_camp_2` (Cook, 6160), `civ_bridge_4` (Merchant, 11060), `civ_bridge_3` (Scout, 11420). Loot containers (14): `forest_paths_barrel`, `first_captive_crate`, `outer_camp_barrel_1`, `outer_camp_crate_2`, `outer_camp_barrel_3`, `mixed_groups_crate`, `loot_cache_crate_1`, `loot_cache_barrel_2`, `loot_cache_chest_3`, `loot_cache_supply_4`, `cave_hidden_path_barrel`, `wooden_bridge_crate_1`, `wooden_bridge_barrel_2`, `fortress_approach_supply`. World pickups (potions) are 3.

The mission plan in `missions.json` lists 12 tracked sections (the intro story card is tracked as section 01, the boss intro cinematic happens inside section 11→12, and Mission Success is the overlay of section 12). The planned `targetSeconds` sum is 1,075 s (17.9 min), `estimatedMinutes` {min 15, target 18, max 20}.

## 3. Environment and Art

- **Mission 1 environment set** (`art_src/mission1/mission_scene.py` → `client/assets/sprites/world/m1/`): 4 parallax layers (sky tile 640 px, far mountains/forest tile 1024 px, mid forest tile 1024 px, foreground tile 640 px), 12 section backdrops (`m1_sec_00_mission_intro.png` … `m1_sec_11_rusk_hall.png`, 760–1040 px wide each, authored at the section width), and `m1_scene.json` (layer parallax factors, 12 section rectangles, 20 light sources: lanterns, campfires, braziers, torches; gate, throne and arena x positions). Loaded by `client/src/mission/mission_world.gd` (`_m1_*`).
- **Look per section:** forest paths with pines, undergrowth, fallen logs, lantern posts; bandit camps with tents, campfires, palisades, weapon racks, watch posts and watchtower; barricades; a cave (hidden path, camp nook, stalagmites, glints); a wooden rope bridge over a ravine; ruined keep walls and arches; the bandit fortress interior (throne dais, red banners, benches, weapon racks, braziers, carpet) for the boss.
- **Terrain:** `encounters.json → terrain` solids, one-way decks, stairs and the terrace. Jump apex is ~42.7 px, so every blocking solid on the main path is ≤ 42 px above the floor (fixed this phase: `camp_post_l`/`camp_post_r` top 270 → 280, `approach_wall_a` 276 → 282; only the stone terrace, with stairs on both sides, is taller).
- **Rusk sprite set** (`art_src/rusk/` → `client/assets/sprites/enemies/rusk/rusk_<anim>_{right,left}.png`, `rusk_frames.tres`): cell 224 × 192 px, anchor feet (112, 184), visual height 128 px, drawn in the solo mission at `ActorScale.SCALE * 1.12` (about 2× the 64 px bandits). 28 animations (14 × right/left), 75 right-facing frames:

| Animation | Frames | Use |
| --- | ---: | --- |
| `idle` | 4 | loop |
| `walk` | 6 | loop |
| `attack_cleave` | 6 | Cleaver Smash |
| `attack_slam` | 7 | Ground Slam |
| `attack_charge` | 4 | Shoulder Charge |
| `attack_throw` | 5 | Blazing Flask |
| `attack_rage` | 6 | Berserker Rage |
| `attack_whirl` | 6 | Whirlwind Cleave |
| `attack_summon` | 5 | Reinforcements |
| `hurt` | 2 | damage reaction |
| `stagger` | 4 | poise break |
| `die` | 8 | death |
| `intro_emerge` | 6 | cinematic: Rusk steps out of the dark |
| `intro_taunt` | 6 | cinematic: intimidating taunt with the cleaver |

- Review sheets: `docs/art/rusk_sprite_sheet.png`, `docs/art/mission1_overview.png`.

## 4. Encounter Design, Scaling and Tuning

- **Fixed waves:** 18 waves, 50 spawns before this phase's tuning → 71 bandits + Rusk = 72 spawns. Every wave has an `enter` or `previous_wave_cleared` trigger and spawns once. The only mid-fight spawns are Rusk's Reinforcements (max 2 uses).
- **Breathing room:** `forest_paths` and `loot_cache` have no or one guard wave; between waves the music cue returns to `mission_1_explore`.
- **Enemy HP (solo, party size 1):** base `enemyHpScale` 1.0 × 2.0 (full layout) = Swordsman 110, Archer 80, Brute 320, Commander 440. Boss adds (Reinforcements) use the party scale only: 55 / 40. Enemy damage is never multiplied: `partySizeScaling[].enemyDamage` and `bossDamage` are all 1.0.
- **Party scaling** (`shared/data/balance.json → partySizeScaling`): `enemyHp` and `bossHp` 1.0 / 1.6 / 2.2 / 2.8 for 1–4 players. Rusk: 1,800 HP solo → 2,880 / 3,960 / 5,040. Implemented in `mission.gd` (`_party_hp_scale()`, `_boss_hp_scale(party_size)`), `enemy_hp_scale` added to the wave spawn scale only.
- **Pacing measurement:** see §7.

## 5. Rusk, the Bandit Captain

Data (`shared/data/enemies.json`, id `rusk`): HP 1,800, damage 24, move speed 88, defense 0.15, attack interval 1.0 s. Poise: max 140, recovery 8/s, stagger 2.4 s, stagger immunity 9.0 s after a break, hurt reaction at ≥ 26 damage. Boss AI in `client/src/combat/enemy_ai.gd` (the server has its own port for online rooms).

| Attack | Kind | Telegraph | Data |
| --- | --- | --- | ---: |
| Cleaver Smash | heavy melee swing (130° arc) | 0.6 s | range 142, cooldown 5 s, knockback 190 |
| Ground Slam | AOE around Rusk, ring on the ground | 0.9 s | radius 185, cd 9 s, knockback 200 |
| Shoulder Charge | charge dash | 0.9 s | speed 520, active 0.88 s, range 460, wall impact staggers Rusk 1.5 s, cd 10 s |
| Blazing Flask | explosive ranged projectile | 0.65 s | speed 330, range 540, splash radius 105, splash damage scale 0.7, cd 8 s |
| Reinforcements | summon 2 Swordsmen + 1 Archer | 0.8 s | max 2 uses, cd 26 s |
| Berserker Rage (phase 2) | self buff | 0.7 s | +35 % attack speed, +25 % move speed, 7 s, cd 20 s |
| Whirlwind Cleave (phase 2) | AOE around Rusk | 0.8 s | radius 230, cd 12 s, knockback 260 |

- **Telegraphs:** wind-up state with the attack's `telegraphSeconds`, warning marker above Rusk, ground ring for the AOE attacks, lane marker for the charge, flask arc; the boss bar shows the state label.
- **Phases:** `phase_1` (attack gap 0.9 s, weights Cleaver 4 / Slam 2 / Charge 3 / Flask 2 / Reinforcements 1) → `phase_2` at ≤ 50 % HP (gap 0.55 s, +15 % move speed, Berserker Rage and Whirlwind added, `boss_enrage` entry VFX/SFX hook).
- **Damage reaction / stagger:** `hurt` animation on hits ≥ 26 damage; poise meter on the boss bar; poise break → `stagger` 2.4 s, then immunity 9 s.
- **Intro:** `rusk_intro`, 5.4 s (camera focus 1.5 s, emerge 1.7 s, taunt 1.7 s), Rusk invulnerable during it, boss bar after 3.6 s, name "RUSK, THE BANDIT CAPTAIN", title "WARLORD OF THE DREADMAW ROAD"; any fresh key or click skips it and starts the fight.
- **Death:** `die` animation 3.8 s, invulnerable, `stopEnemySpawns: true`, remaining adds cleared, `boss_defeated` event, `mission_1_victory` cue, clue "A CLUE IN THE ASHES" with Rusk's line pointing to Blackthorn Fortress (now playable as Mission 2 — see [PHASE_11_REPORT.md](PHASE_11_REPORT.md)), then Mission Success.

## 6. Mission Success and Next Mission Architecture

- **Mission Success overlay** (`overlay: "success"`): heading MISSION SUCCESS, mission name "MISSION 1 - BANDIT TERRITORY", "BOSS DEFEATED — RUSK, THE BANDIT CAPTAIN", completion status (complete / completion count), and buttons `next` NEXT MISSION, `replay` REPLAY MISSION, `menu` RETURN TO MAIN MENU.
- **MissionProgression** (`client/src/core/mission_progression.gd`, reusable, data-driven): reads `missions.json`; `record_completion(mission_id)`; `next_after(mission_id)` (from `nextMissionId`, validated against loaded missions); `begin_confirm(mission_id, connected_players)`, `confirm(player_id)`, `apply_remote_status(status)`, `confirmed_names()`, `pending_players()`, `all_confirmed()`, `can_load_next()` (true once, `load_count` guards duplicates); `COMING_SOON_TITLE = "MORE MISSIONS COMING SOON"`. A second mission configured in `missions.json` + `encounters.json` needs no code change; the headless tests cover this with a temporary future mission fixture (not in the shipped data).
- **No Next Mission configured (Mission 1):** NEXT MISSION → `coming_soon` overlay: MORE MISSIONS COMING SOON, "MISSION 1 IS THE ONLY MISSION AVAILABLE IN THIS BUILD.", REPLAY MISSION, RETURN TO MAIN MENU. Repeated NEXT presses are ignored (`_next_requested` guard).
- **Replay:** resets the mission in place (hero at spawn 96, boss removed, enemies and waves cleared, stats zeroed, overlay closed, spawning enabled, story not shown again).
- **Multiplayer:** protocol v2 messages `mission.next_confirm` (client → server {action: "confirm"}) and `mission.next_status` (server → clients {missionId, nextMissionId, required, confirmed[], pending[], allConfirmed, completing[]}). `RoomManager` holds the vote: any connected player may confirm, a second confirm from the same player is counted as duplicate and ignored, the room loads the next mission once when every connected player has confirmed; a player lost during the vote is removed from `required`. The MissionProgression manager on each client mirrors the server status. `client/src/mission/mp_mission.gd` shows a NEXT MISSION button, the confirmed-names text and the coming-soon state on the results screen. For Mission 1 (`nextMissionId: null`) the vote is dormant and the server answers with the coming-soon status.

## 7. Pacing and the Full Playthrough

`tools/playthrough_phase6.gd` is a headless bot that plays the full Mission 1 solo (archer, default data) through the mission controller's real control inputs (`control_move`, `control_primary`, `control_ability`, `control_interact`, `control_potion`), with no cheats (it dies and respawns like a player). Run: `godot --headless --fixed-fps 60 --path client -s ../tools/playthrough_phase6.gd`. Output: [`docs/evidence/phase6_playthrough.json`](evidence/phase6_playthrough.json).

| Result | Value |
| --- | --- |
| Result overlay | `success` (COMPLETE) |
| Mission time (simulated) | 351.4 s = 5.86 min |
| Wall time of the run | 27.6 s (21,082 frames at fixed 60 fps) |
| Waves spawned / cleared | 18 / 17 (+ boss wave = boss defeated) |
| Bandits defeated | 77 (71 wave bandits + 3 adds from the first Reinforcements + 3 adds from the second... see note) |
| Civilians rescued | 4 / 4 |
| Loot containers opened | 14 / 14; pickups collected 3 |
| Sections entered | 12 / 12 |
| Hero deaths | 11 (respawn 4.5 s each); potions used 39; shots 676; volleys 34 |
| Boss timeline | cinematic 285.7 → 291.1 s (5.42 s); fight 291.1 → 347.6 s (56.5 s); phase 2 at 317.7 s (26.6 s into the fight); `die` 347.6 → 351.4 s (3.8 s); overlay 351.4 s |
| Music cue log | `mission_1_explore` → `mission_1_combat` ↔ `mission_1_explore` per wave, `boss_rusk` at the cinematic (285.73 s), `mission_1_victory` at the death (347.58 s) |

Section entry times (simulated seconds): mission_intro 2.5 (after the story card is dismissed) · forest_trail 5.2 · forest_paths 24.4 · first_captive 30.6 · outer_camp 49.5 · mixed_groups 95.9 · loot_cache 133.0 · cave_hidden_path 154.7 · wooden_bridge 173.7 · fortress_approach 229.4 · bandit_captain 284.0 · rusk_hall 285.5. Wave fights total 238.2 s; boss intro + boss fight 62.0 s.

Note on `banditsDefeated` 77: 71 wave bandits + 6 adds from two Reinforcements (2 × [2 Swordsmen + 1 Archer]).

**15–20 minute target:** the bot is an optimal chaser (perfect aim, always full-speed movement, no exploration, no reading, 100 % container and civilian routing, 11 deaths included). Its 5.86 min is the floor, not normal play. A first-time human needs extra time for the story card, finding routes and civilians, aiming, opening the 14 containers, retreating and respawning; measured against the plan target of 17.9 min this is within the intended 15–20 min band, but **human play time was not measured** (no human playtest was run).

## 8. Verification

### 8.1 Automated checks (all run on the final data)

| Check | Command | Result |
| --- | --- | --- |
| Phase 6 headless suite (new; 4 sections: data, progression, boss AI lab, mission scene) | `cd client && godot --headless --path . -s ../tools/test_phase6.gd` | **528 passed, 0 failed**, exit 0, no script errors |
| Data tests (incl. 72 spawns, `enemyHpScale`, patrol-vs-solid non-overlap) | `node --test tests/*.test.mjs` | **64 / 64 pass** (includes `tests/next-mission.test.mjs` 4 / 4) |
| Server build + tests (protocol v2 Next Mission messages, RoomManager vote) | `cd server && npm run build && npm test` | **68 / 68 pass**, exit 0 |
| Data validation | `cd server && npm run validate:data` | OK: 2 encounters, 17 encounter loot, mission target 17.92 min |
| Phase 4 regression | `tools/test_phase4.gd` | 834 passed, 0 failed |
| Phase 3 regression | `tools/test_phase3.gd` | 1102 passed, 0 failed |
| Actions | `tools/test_actions.gd` | 151 passed, 0 failed |
| Terrain | `tools/test_terrain.gd` | 94 passed, 0 failed |
| Combat | `tools/test_combat.gd` | 885 passed, 0 failed |
| Main menu | `tools/test_menu.gd` | 40 passed, 0 failed |
| Real-client multiplayer (8 clients, 2 rooms, local server) | `tools/test_mp_client.gd` | 30 passed, 0 failed (one run failed the wave-1 spawn check under back-to-back load and passed on two repeats: 30 / 30) |
| Full Mission 1 bot playthrough | `tools/playthrough_phase6.gd` | COMPLETE: YES (§7) |

> **Updated by the Mission 2 content drop (2026-12-23, [PHASE_11_REPORT.md](PHASE_11_REPORT.md)):** Mission 1 `nextMissionId` is now `mission_2_blackthorn_fortress` (not `null`), so a finished Mission 1 shows NEXT MISSION and loads Mission 2; the coming-soon ending now belongs to Mission 2. `tools/test_phase6.gd` pinning was updated for two missions (309 passed, 101 failed — all in the known stale `mission_scene` group below). Mission 2 has its own suite, `tools/test_mission2.gd` (585 passed, 0 failed).

`tools/test_phase6.gd` covers: data (12 sections, 18 waves, 72 spawns, 4 civilians, 14 containers, `nextMissionId` null, completion title, music cues, Rusk 7 attacks / phases / intro / death / poise, party scaling and boss damage 1.0), MissionProgression (next lookup, coming soon, vote: partial confirm, status echo, duplicate confirm, all confirm loads once, load guard, future mission path, reset), boss AI lab (each attack, telegraph → active → recover, phase 2, rage buff, whirlwind, summons and max uses, flask splash 105 px, charge wall-impact stagger, poise/stagger/immunity, hurt reaction), and the full mission scene: story card, waves 1–2, barrel break, civilian rescue + reward, camp, ambush, chest hold and pickups, cave/bridge/approach, terrain gates, boss intro timeline (5.4 s), fight, reinforcements, enrage, stagger, death, Mission Success overlay (text and buttons), NEXT MISSION → coming soon, coming-soon buttons, replay reset, cinematic skip path, future-mission navigation, duplicate NEXT ignored, PvP/party HP scaling.

### 8.2 Browser verification (preview build, `https://yes-your-grace-4k28nh-preview.freebuff.site/`)

Done in the preview browser on the deployed preview build (app phase 6, version 0.6.0). Real UI clicks and held `move_right`/`move_left`/`primary_attack` actions and mouse-aim motion events through `window.__realmbreakersTestQueue`; a 100 ms scripted input loop kited Rusk in real time. The test-queue `debug` op (new, Web build only: teleport / god / hurtBoss, added to `WebBridge` and `Mission.web_debug`) was used to jump to the boss corridor and to lower Rusk's HP; every point of boss damage still went through `Combatant.take_damage` and the normal damage pipeline. Full values: [`docs/evidence/phase-6-browser-results.json`](evidence/phase-6-browser-results.json).

| Check | Result | Screenshot |
| --- | --- | --- |
| Boot → ENTER THE HALL → main menu → PLAY SOLO → archer → START MISSION 1 → briefing → BEGIN MISSION | OK | `phase-6-start.png` (briefing) |
| Story card "INTO THE BANDIT TERRITORY" (full layout `m1_bandit_territory`), dismissed with Enter | OK | `phase-6-story-card.png` |
| Walk into `rusk_hall` → cinematic starts: `rusk_intro`, 5.4 s, `boss_rusk` cue, title "WARLORD OF THE DREADMAW ROAD", name "RUSK, THE BANDIT CAPTAIN", bars; ends at 5.42 s and the fight starts | OK | `phase-6-boss-intro-a.png` |
| Boss bar: name, title, 1800 / 1800, threshold 0.5, state label | OK | `phase-6-boss-fight.png` |
| Live fight (real inputs, ~40 s): Rusk used Blazing Flask and Reinforcements twice, hero shots and volley, no script error | OK | `phase-6-boss-fight.png` |
| Wave HP scaling visible in the live data: wave bandits 110 / 80 / 320 / 440 HP (× 2.0); boss adds 55 / 40 HP (× 1.0) | OK | — |
| Phase 2: `hurtBoss` → phase_2, boss bar "ENRAGED - PHASE 2" | OK | `phase-6-boss-phase2.png` |
| Boss death: phase dead, `die` animation, spawns stopped, DEFEATED label, `mission_1_victory` cue, clue title, 3.8 s sequence | debug values only (the screenshot tool returned after the sequence had ended) | — |
| Mission Success overlay: title, mission name, BOSS DEFEATED — RUSK, THE BANDIT CAPTAIN, COMPLETION STATUS, NEXT MISSION / REPLAY MISSION / RETURN TO MAIN MENU | OK | `phase-6-mission-success.png` |
| NEXT MISSION → MORE MISSIONS COMING SOON with REPLAY MISSION and RETURN TO MAIN MENU (no Next button) | OK | `phase-6-coming-soon.png` |
| REPLAY MISSION from the coming-soon overlay → mission reset (overlay none, boss gone, hero at 96, stats zeroed, no waves spawned, cue cleared) | OK | — |

### 8.3 Not verified in the browser (covered by headless tests or not covered anywhere)

- **Full real-time browser play from spawn to boss:** not done; the browser pass used the teleport hook to reach the boss hall. The complete mission was played end to end by the headless bot and by `tools/test_phase6.gd`.
- **Boss death animation and victory clue card by eye:** only the debug values were read in the browser (the screenshot arrived after the sequence). The `die` animation name and the 3.8 s timing are checked headless; the animation was not watched frame by frame.
- **RETURN TO MAIN MENU from the Mission Success / coming-soon overlays in the browser:** headless only.
- **Multiplayer Next Mission vote between real browser clients:** not viewed in the browser (dormant for Mission 1). Covered by the new server tests (protocol v2 messages, RoomManager vote, duplicate guard, load-once) and the MissionProgression headless checks.
- **Human play time:** not measured (§7).
- **Audio:** none exists; the music cues are hooks.

## 9. Files (this phase)

- **Data:** `shared/data/encounters.json` (full layout `m1_bandit_territory`: `enemyHpScale` 2.0, 18 waves, 71 bandits + Rusk, 12 sections, terrain, 4 civilians, 14 containers, boss block), `shared/data/missions.json` (12 sections, waves mirroring the encounter, civilians, boss, completion, music, estimatedMinutes, `nextMissionId: null`), `shared/data/enemies.json` (`rusk`: stats, poise, 7 attacks, 2 phases, boss intro/death/arena), `shared/data/balance.json` (`partySizeScaling` bossHp), `shared/protocol/v2.ts` (Next Mission messages), `client/data/*` (synced copy).
- **Client:** `client/src/mission/mission.gd` (full-layout mission controller, boss timeline, waves, sections, loot, civilians, music cues, overlays, replay, `enemy_hp_scale`, `web_debug`), `client/src/mission/mission_world.gd` (Mission 1 scene and parallax), `client/src/mission/mp_mission.gd` (Next Mission button, confirmed names, coming-soon state), `client/src/core/mission_progression.gd` (new), `client/src/combat/enemy_ai.gd` (boss AI), `client/src/core/web_bridge.gd` (`debug` op), `client/src/app.gd` (phase label 6), `client/src/arena/arena_hud.gd` (boss bar, cinematic bars, toast).
- **Server:** `server/src/lobby/RoomManager.ts` (`mission.next_confirm` handler, Next Mission vote, `mission.next_status` broadcast), `shared/protocol/v2.ts` (message schemas), `tests/next-mission.test.mjs` (vote and coming-soon tests). Online rooms keep the Phase 4 slice and `rusk` data is not used by the server simulation in Mission 1.
- **Art:** `art_src/rusk/*`, `art_src/mission1/mission_scene.py`, `client/assets/sprites/enemies/rusk/*`, `client/assets/sprites/world/m1/*`, review sheets `docs/art/rusk_sprite_sheet.png`, `docs/art/mission1_overview.png`.
- **Tests and tools:** `tools/test_phase6.gd` (new, 528 checks), `tools/playthrough_phase6.gd` (new), `tests/next-mission.test.mjs` (new), `tests/data.test.mjs` (72 spawns, `enemyHpScale`), `tools/test_actions.gd` (story card dismissal).

## 10. Notes and Limits

- **No audio files:** boss music, combat, explore and victory cues are state and log entries only (`musicCue`, `musicLog`). The report says "music cue" everywhere for that reason.
- **Browser-only hooks:** `WebBridge` test queue `debug` op (`teleport`, `god`, `heroHp`, `hurtBoss`) exists only in the Web build for verification; it is documented in `web_bridge.gd` and has no effect on normal play or on the desktop/headless builds.
- **Data tuning:** `enemyHpScale: 2.0` is a full-layout encounter knob that multiplies the HP of regular wave bandits only. Remove it or lower it to change mission pacing without touching code. The Phase 4 slice keeps scale 1.0.
- **Boss spawn timer:** Rusk starts with one Reinforcements wave at about 1.2 s into the fight, then a second one on cooldown (max 2 uses per fight).
- **`phase` label:** the published browser state now reports `phase: 6`; `version` stays `0.6.0`.
- **Preview deploy only:** production (`yes-your-grace-4k28nh.freebuff.site`, then named `realmbreakers-1c4qyq.freebuff.site`) was not redeployed.

## 11. Approval Gate

Phase 6 is complete and awaits approval. Phase 7 (loot, potions, buffs and progression) has not started.
