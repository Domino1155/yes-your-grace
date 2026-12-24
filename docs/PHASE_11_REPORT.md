# Mission 2 — Blackthorn Fortress: Report

| Field | Value |
| --- | --- |
| Date | 2026-12-23 |
| Scope | Mission 2 content drop on the existing pipeline (data, client, server schema, art, tests, docs) |
| Build | Same build as 1.0.0 (version 1.0.0, phase marker 10); no hosted copy was updated |
| Mission id | `mission_2_blackthorn_fortress` (order 2, chapter "Mission 2") |
| Evidence | `docs/art/mission2_browser_*.png` (browser screenshots), `docs/art/mission2_preview_*.png` and `art_src/m2_preview*.png` (sprite previews) |
| Status | delivered for review; limits listed in §7. Addendum 2026-12-24: Mission 2 cutscenes added (§9) |

---

## 1. Result in one sentence

Mission 2 "Blackthorn Fortress" is now a playable second mission in the solo game: Mission 1's **NEXT MISSION** button loads it (it no longer shows MORE MISSIONS COMING SOON), it has a new mercenary faction with two new regular enemies, a new hazard mechanic (tower arrow-volley lanes), a full 12-section fortress with 4 prisoners, 10 loot containers and a two-phase boss (General Kael Vorn, the Iron Warlord), and finishing Mission 2 now shows the coming-soon ending because it is the last configured mission.

Headless test `tools/test_mission2.gd`: **585 passed, 0 failed**. Server tests: **112 / 112 pass** (4 new). Data validation passes. Browser (Chromium, preview build): Mission 2 briefing, story card, both hazard states and a live hazard hit, both new enemies, the boss intro, Iron Defence buff, phase 2, defeat and the sealed-letter clue were seen; the Mission 2 result overlay and the Mission 1 → Mission 2 button path were checked headless only (see §7).

---

## 2. What was added

### 2.1 Mission chain

- `shared/data/missions.json`: Mission 1 `nextMissionId` is now `"mission_2_blackthorn_fortress"` (it was `null`). Mission 2 has `nextMissionId: null`.
- Mission 2 mission record: chapter "Mission 2", name "Blackthorn Fortress", theme `blackthorn_fortress`, ambience `hall`, enemy plural `MERCENARIES`, 12 sections, 4 prisoners, 10 loot containers, boss `kael_vorn`, completion summary naming Vespera, estimated 15–20 minutes (target 17).
- Server `server/src/data/loader.ts` no longer caps missions to Mission 1; `server/src/data/schemas.ts` accepts an optional mission `encounterId` (the online encounter per mission; defaults to the Mission 1 slice when missing).
- Client `mission_progression.gd`: coming-soon text is "NO FURTHER MISSIONS ARE AVAILABLE IN THIS BUILD." Mission data alone decides which mission loads next (no Mission 1 hard-coding in the Next Mission path).
- Client `audio_director.gd`: `mission_2_explore`, `mission_2_combat`, `boss_kael`, `mission_2_victory` cue names map onto the existing explore / combat / boss / victory tracks.

### 2.2 New enemies (2) and boss

| Id | Name | Type | HP | Damage | Speed | Notes |
| --- | --- | --- | --- | --- | --- | --- |
| `merc_halberdier` | Mercenary Halberdier | regular, faction `mercenaries`, AI `heavy_melee` | 110 (×1.5 = 165 in the full mission) | 17 | 100 | `halberd_thrust` melee arc (range 112, 0.42 s telegraph), `halberd_sweep` area attack (radius 124, 0.7 s telegraph) |
| `merc_crossbowman` | Mercenary Crossbowman | regular, faction `mercenaries`, AI `ranged_kiter` | 60 (×1.5 = 90 in the full mission) | 12 | 100 | `crossbow_bolt` projectile (range 360, speed 560, 0.55 s telegraph) |
| `kael_vorn` | General Kael Vorn, the Iron Warlord | boss, faction `mercenaries` | 2200 | 26 | 84 | see §2.4 |

### 2.3 New mechanic: tower arrow-volley lanes (hazard)

Three lanes in the full Mission 2 encounter (`encounters.json` → `hazards`). Each lane cycles safe → warning → volley → safe:

| Lane | Section | x range | Period | Warning | Volley | Damage | Knockback |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `arrow_run_volley` | `arrow_run` | 2560–3120 | 4.8 s | 1.1 s | 0.45 s | 12 | 70 |
| `siege_yard_volley` | `siege_yard` | 7680–8040 | 3.8 s | 1.0 s | 0.4 s | 14 | 80 |
| `murder_holes_volley` | `murder_holes` | 10080–10440 | 3.6 s | 0.9 s | 0.4 s | 15 | 90 |

- A hero inside the lane during the volley takes the lane damage and knockback through the normal damage pipeline (`hero.take_damage`), and the HUD shows a bottom hint line.
- The safe window is always longer than a slowest-hero crossing plus 0.4 s, so a player can always cross.
- **Solo client only:** the hazard is simulated in `client/src/mission/mission.gd` (`_update_hazards`, `_fire_arrow_volley`) and drawn in `client/src/mission/mission_world.gd` (`_draw_hazards`). The authoritative server simulation does not simulate hazards (documented limit, §7).

### 2.4 Boss: General Kael Vorn, the Iron Warlord

| Attack id | Name | Kind | Numbers |
| --- | --- | --- | --- |
| `kael_executioners_strike` | Executioner's Strike | `melee_arc` | range 150, 0.8 s telegraph |
| `kael_shield_breaker` | Shield Breaker | `aoe_self` | radius 150, 0.55 s telegraph |
| `kael_whirlwind` | Whirlwind | `aoe_self` | radius 225, 0.7 s telegraph |
| `kael_commanding_shout` | Commanding Shout | `summon_allies` | 1 halberdier + 1 crossbowman, max 2 uses |
| `kael_iron_defence` | Iron Defence | `self_buff` | +50 % damage reduction for 6 s (`kael_iron_defence_buff`) |

- Two phases: phase 1 at 100 % HP, phase 2 at 50 % or less (faster attack gap, 12 % faster movement, higher Iron Defence / Whirlwind weights, toast "KAEL VORN: IRON WARLORD").
- Poise 170, stagger 2.2 s, hurt reaction damage 30, defense 0.2.
- Intro: in-engine 5.4 s cinematic `kael_intro` (name "GENERAL KAEL VORN", title "THE IRON WARLORD", wait toast "GENERAL KAEL VORN AWAITS", music cue `boss_kael`); no video file, so it works headless.
- Death: 3.8 s, invulnerable, enemy spawns stop, clue "A SEALED LETTER" — "The old man promised us a new world... Find the woman in the crypts. She commands the dead." (the Mission 3 hook to Vespera).
- Arena lock: camera and gate lock the courtyard (`arenaX0` 12500 – `arenaX1` 13600, spawn x 13160).

### 2.5 Full Mission 2 layout (`m2_blackthorn_fortress`, 13600 px wide)

| # | Section | Kind | Target s | Waves | Prisoners / loot |
| --- | --- | --- | --- | --- | --- |
| 01 | The Road to Blackthorn | intro | 20 | — | — |
| 02 | The Outer Gate | combat | 90 | 2 (7 spawns) | — |
| 03 | The Arrow Run | traversal | 60 | 1 (3) | arrow-volley lane 1, crate |
| 04 | The Training Yard | combat | 110 | 2 (9) | barrel, supply box |
| 05 | The Prison Steps | rescue | 80 | 2 (7) | prisoner 1 (Captured Royal Scout), crate |
| 06 | The Undercroft | elite combat | 100 | 2 (9) | treasure chest, raised deck with crossbowmen |
| 07 | The Siege Yard | elite combat | 110 | 2 (7) | arrow-volley lane 2, barrel, supply box |
| 08 | The Prison Block | rescue | 80 | 2 (8) | prisoners 2–4 (Siege Engineer, Courier, Archivist), crate |
| 09 | The Murder Holes | traversal | 45 | 1 (2) | arrow-volley lane 3 |
| 10 | The Inner Bailey | elite combat | 100 | 2 (10) | treasure chest, barrel |
| 11 | The Iron Warlord | intro | 20 | — | war council room |
| 12 | General Kael Vorn, the Iron Warlord | boss | 210 | boss spawn | 1 boss (Kael Vorn) |

Totals: 12 sections (targets sum to 1025 s ≈ 17.1 min), 16 regular waves = 62 mercenary spawns + 1 boss wave, 17 terrain solids (barricades, carts, rocks, posts, the undercroft deck with two stairs), 4 prisoners, 10 loot containers, 3 hazard lanes. Encounter HP scale 1.5× (regulars: halberdier 165, crossbowman 90). Ground patrols never cross a solid block (same rule as Mission 1).

### 2.6 Online co-op slice (`m2_blackthorn_slice`)

- Compact 2600 px gatehouse encounter on the existing authoritative pipeline: 4 waves = 10 mercenary spawns (halberdiers + crossbowmen), 4 prisoners, 3 loot containers, 3 solids, no hazards, no boss.
- Mission 1's online room still uses `m1_forest_road_slice`; after a Mission 1 win the party vote loads Mission 2 with `m2_blackthorn_slice` (`mission.encounterId`).

### 2.7 Presentation

- **Fortress backdrop** (`mission_world.gd`): `_draw_full_fortress()` draws a procedural night fortress per section (outer gate and gatehouse, arrow-run wall and watchtower, training yard with dummies and racks, prison cells and stair steps, undercroft pillars, deck and altar, siege yard with trebuchet, murder-hole wall, inner bailey well and keep skyline, war council hall, Kael's courtyard with dais, banners and braziers). Gate x now comes from `arenaX0` for the fortress.
- **Data-driven text:** mission chapter, name, story card (headline, road ahead, footer), briefing card lines, enemy plural, boss wait/phase/death labels, rescue hint and completion text come from `missions.json` / `enemies.json` with Mission 1 fallbacks.
- **Sprites:** three new sprite sets under `client/assets/sprites/enemies/` generated as palette recolours of existing atlases (`art_src/m2_export.py`): `kael_vorn` (224×192 cells, 14 animation pairs incl. `intro_emerge`, `intro_taunt`, `attack_cleave`, `attack_slam`, `attack_whirl`, `attack_summon`, `attack_rage`, `stagger`), `merc_halberdier` (96×96, 8 pairs: `attack_slash`, `behavior_rally`, …), `merc_crossbowman` (96×96, 7 pairs: `attack_bow`, `retreat`, …). Previews: `docs/art/mission2_preview_halberdier.png`, `mission2_preview_crossbowman.png`, `mission2_preview_kael.png` (sources in `art_src/m2_preview*.png`).
- **Boss telegraphs:** `self_buff` attacks draw a steel-blue closing ring; summon attacks draw a red ring; `boss_enrage` aura plus the existing melee/area telegraphs cover the other attacks.
- **Browser verification hook:** `App.debug_command("startMission", {missionId, heroId})` (reached only through the WebBridge test queue `debug` op, Web build only) enters a solo mission directly so Mission 2 can be inspected without replaying Mission 1. Normal play does not use it.

---

## 3. Files changed

- **Data (canonical + generated copies):** `shared/data/missions.json`, `shared/data/enemies.json`, `shared/data/encounters.json` → `client/data/*` via `node tools/sync_client_data.mjs`.
- **Server:** `server/src/data/loader.ts`, `server/src/data/schemas.ts`.
- **Client:** `client/src/mission/mission.gd` (data-driven text, hazards, boss debug fields, self-buff ring hooks), `client/src/mission/mission_world.gd` (fortress backdrop, hazard drawing, mercenary tints, boss overlay), `client/src/core/mission_progression.gd`, `client/src/audio/audio_director.gd`, `client/src/app.gd` (`startMission` debug hook).
- **Art:** `art_src/m2_export.py`, `client/assets/sprites/enemies/{kael_vorn,merc_halberdier,merc_crossbowman}/` (PNG strips + `*_frames.tres` + `_meta.json` + `.import` files).
- **Tests:** `tools/test_mission2.gd` (new), `tools/test_phase6.gd` (pinning updated for two missions), `tests/data.test.mjs` (counts + Mission 2 mission/enemy/encounter tests), `tests/next-mission.test.mjs` (last-mission vote pinned in memory; new shipped-data test for Mission 1 → Mission 2 → coming soon).
- **Docs:** `docs/PHASE_11_REPORT.md` (new), `docs/NARRATIVE_BIBLE.md`, `docs/GAME_DESIGN.md`, `docs/DEVELOPMENT_ROADMAP.md`, `docs/PHASE_6_REPORT.md`, `docs/ASSET_INVENTORY.md`, `docs/PROJECT_STRUCTURE.md`, `README.md`.

---

## 4. Automated checks

| Check | Command | Result |
| --- | --- | --- |
| TypeScript build | `cd server && npm run build` | OK |
| Data validation | `cd server && npx tsx src/scripts/validateData.ts` | OK |
| Server tests | `cd server && npm test` | **112 / 112 pass** (108 before + 4 new) |
| Mission 2 headless suite | `cd client && godot --headless --path . -s ../tools/test_mission2.gd` | **585 passed, 0 failed** |
| Phase 6 headless suite | `cd client && godot --headless --path . -s ../tools/test_phase6.gd` | 309 passed, 101 failed — **all 101 in the known stale `mission_scene` group** (calls `_begin_mission()` without `cutsceneDone: true`, so the Mission 1 intro video path never enters the mission); every data / progression / Next Mission / multiplayer vote check passes |
| Web export | `godot --headless --path . --export-release "Web" build/web/index.html` | exit 0 (only the benign fontconfig loader line) |

Screenshots for the browser table are in `docs/art/mission2_browser_*.png`; the raw copies taken during the browser pass were in `shots/` on the build machine and are not part of the repository.

New server tests: Mission 2 mission record and section order; the three new enemy records and Kael's full kit; the full Mission 2 encounter (waves, spawns, patrol/solid rules, hazard lanes and safe windows, co-op slice). `tests/next-mission.test.mjs` now proves: Mission 1 next mission comes from `missions.json`, both players confirm, the server starts `mission_2_blackthorn_fortress` with `m2_blackthorn_slice`, and a finished Mission 2 ends in coming soon with no further load.

`tools/test_mission2.gd` covers: data (mission, enemies, boss kit, encounter, slice, hazard parameters), progression (M1 → M2, M2 → none), a boss AI lab (all five Kael attacks, buff, summons, phase 2, poise/stagger, arena lock, clue), the full Mission 2 scene (briefing, story card, all 12 sections in order, all 16 waves + boss spawn, hazard warning/volley/hit damage and safe windows, prisoners and loot, Kael intro → fight → phase 2 → defeat → Mission Success overlay → NEXT MISSION → coming soon overlay), and Mission 1 win → NEXT MISSION → Mission 2 loads and starts.

---

## 5. Browser verification (Chromium, local Web export served on the chat preview URL)

Verification-only hooks were used: `startMission` (enter Mission 2 directly with the Archer), `god`, `teleport`, `heroHp`, `hurtBoss` (through the normal damage pipeline). No other input was faked; `teleport` was used to reach the hazard lane and the boss courtyard.

| Check | Result | Screenshot |
| --- | --- | --- |
| Mission 2 loads from data: chapter "Mission 2", name "BLACKTHORN FORTRESS", briefing text, roadmap 12 sections, hazard/civilian/encounter counts | OK | `art/mission2_browser_briefing.png` |
| BEGIN MISSION → story card "INTO BLACKTHORN FORTRESS" with road ahead, footer "12 SECTIONS - ABOUT 17 MINUTES - UP TO 3 PLAYERS ON THE WEB LOBBY - WATCH THE ARROW VOLLEYS"; cue `mission_2_explore` | OK | `art/mission2_browser_story.png` |
| Section 01 `fortress_road` start, HUD "MISSION 2 - BLACKTHORN FORTRESS", "SEC 01/12 CIVILIANS 0/4", fortress night backdrop | OK | `art/mission2_browser_start.png` |
| Teleport into `arrow_run`: backdrop (brick wall, watchtower, banner), 3 tracked lanes, combat cue `mission_2_combat`, 10 mercenaries alive (165 HP halberdiers, 90 HP crossbowmen) | OK | `art/mission2_browser_hazard_warning.png` |
| Hazard warning state: lane label "ARROW VOLLEY 0.6/0.7", orange floor band, boundary posts, falling streaks, hint "ARROW VOLLEY - TIME YOUR RUN" | OK | `art/mission2_browser_hazard_warning.png` |
| Hazard volley state: label "VOLLEY!", bright lane band, dense arrow streaks; a halberdier mid "HALBERD SWEEP" telegraph | OK | `art/mission2_browser_hazard_volley.png` |
| Live hazard damage: `hazard_hit` event for `murder_holes_volley`, `amount 15`, `hpDamage 15`; hero HP fell; hit counter incremented | OK (values read; no separate screenshot) | — |
| Teleport into `kael_courtyard`: in-engine intro `kael_intro` 5.4 s, cue `boss_kael`, boss HP 2200, name "GENERAL KAEL VORN" / "THE IRON WARLORD", boss bar with 50 % tick, objective "DEFEAT GENERAL KAEL VORN", adds from Commanding Shout | OK | `art/mission2_browser_boss_intro.png` |
| Fight: Kael sprite (violet cloak, horned helm, fur shoulders, axe), live adds (crossbowman + halberdier), `reinforcements` event (count 2), Iron Defence active: `kael_iron_defence_buff`, +50 damage reduction, 6 s, "IRON DEFENCE" label and violet ring | OK | `art/mission2_browser_boss_fight.png` |
| Phase 2 at ≤ 50 % HP: `phase_changed` event, toast "KAEL VORN: IRON WARLORD", bar shows STAGGERED, Kael staggered in the arena | OK | `art/mission2_browser_boss_phase2.png` |
| Boss defeat: `boss_defeated` event (3.8 s), HP 0, DEFEATED label, objective switches to "RESCUE THE REMAINING CIVILIANS", victory cue `mission_2_victory`, spawns stopped, clue "A SEALED LETTER" with the "find the woman in the crypts" line | OK | `art/mission2_browser_boss_defeated.png` |
| Arena lock: after the boss dies a debug teleport out of the courtyard is refused (hero stays at `arenaX0` 12510) | OK (value read) | — |

---

## 6. Not verified in the browser (covered by headless or server tests only)

- **Mission Success / coming-soon overlays on Mission 2 by eye:** the solo win rule needs all 16 waves cleared and all 4 prisoners rescued, which the browser pass did not play through; the overlay chain (Mission Success → NEXT MISSION → coming soon) is covered by `tools/test_mission2.gd`.
- **Mission 1 → NEXT MISSION → Mission 2 from the real results screen by eye:** Mission 2 was entered through the `startMission` verification hook so Mission 1 did not have to be replayed; the M1 results → NEXT MISSION → Mission 2 path is covered by `tools/test_mission2.gd` (headless) and `tests/next-mission.test.mjs` (server).
- **Online co-op Mission 2 slice in two browsers:** not run; covered by server tests (`m2_blackthorn_slice` starts after the Mission 1 vote with 4 waves / 4 civilians).
- **Sections 02, 04–11 in real time:** not walked through in the browser (debug teleports only reached `arrow_run`, `murder_holes` and `kael_courtyard`); zone backdrops and section detection are covered by the headless full-scene test (all 12 sections entered in order).
- **Human play time:** not measured; the section targets sum to 17.1 minutes.
- **Audio:** cue names are wired to the existing tracks; no new audio files were composed and sound was not heard.
- **Hazard in multiplayer:** see §7.

---

## 7. Known limits and notes

1. **Arrow-volley hazards are solo only.** They live in the client mission controller; the server simulation ignores `hazards` (the co-op slice has no hazard lanes). A future phase can port `_fire_arrow_volley` into `server/src/sim/mission.ts` if hazards should also run online.
2. **Online Mission 2 uses the compact slice and the existing forest/trail online world** (`mp_mission`), not the procedural fortress backdrop; the full fortress backdrop and the hazard lanes are solo-only.
3. **Sprites are palette variants** of the Rusk, bandit commander and bandit archer atlases (recoloured copies under the new enemy ids), not new hand-drawn art.
4. **Mission 2 cutscenes (added 2026-12-24, see §9):** Mission 2 now has its own pre-mission intro, Kael arrival and Kael defeat videos. The in-engine `kael_intro` cinematic stays in data as the fallback; the arrival video replaces it in play.
5. **Mission 1 data is unchanged** apart from `nextMissionId`; the Mission 1 briefing text and story card still render through the same shared code paths.
6. **`tools/test_phase6.gd` mission_scene group stays stale** (pre-existing; documented in `docs/PHASE_10_REPORT.md` §12). Its 101 failures are all in that group; the other 309 checks pass.
7. **Hosted copies (Fly.io, Freebuff, GitHub Pages)** were updated to the Mission 2 cutscene build on 2026-12-24 (see §9).

---

## 8. Items for review

1. Accept Mission 2 as playable content and decide whether hazards should also be simulated on the server for online co-op.
2. Decide whether the mercenary sprite sets need unique hand-drawn art before the next phase.
3. Mission 2 now has its own intro, arrival and defeat videos like Mission 1 (2026-12-24; see §9). Decide whether the generated panel art is accepted.
4. Next story hook is in place (Kael's sealed letter names Vespera in the burial city); Mission 3 is not configured yet, so Mission 2 ends with MORE MISSIONS COMING SOON.

---

## 9. Addendum (2026-12-24): Mission 2 cutscenes

Mission 2 now has the same three video cutscenes as Mission 1: a pre-mission intro, a boss arrival and a boss defeat video. No game rules changed.

- **Videos (Ogg Theora, 640 x 360, 15 fps, silent; built by `art_src/cutscenes/make_mission_2_*.py` with the shared `cutscene_kit.py` from 10 new panels in `art_src/cutscenes/panels/`):**
  - Intro `mission_2_intro` — `res://assets/video/mission_2_intro.ogv`, 53.0 s, 6,122,142 bytes, skippable; plays after BEGIN MISSION (solo) or START MISSION (online lobby) before the level starts. Scenes: the mountain road and Blackthorn Fortress → the mercenary road and captured travellers → the training yard and gatehouse → the prison cells → the Ashen Crown cargo → Kael above his army → title card MISSION 2 — BLACKTHORN FORTRESS. Data: `shared/data/missions.json` → `mission_2_blackthorn_fortress.cutscene`.
  - Boss arrival `mission_2_boss_kael` — `res://assets/video/mission_2_boss_kael.ogv`, 31.0 s, 2,700,545 bytes, skippable, `holdSeconds` 45; plays over the frozen arena at the courtyard threshold (x 12560) and replaces the 5.4 s in-engine `kael_intro` timeline (the `kael_intro` data stays as fallback). Scenes: the heroes enter the courtyard → Kael's three lines from the Narrative Bible → he draws his executioner's sword → title card GENERAL KAEL VORN — MASTER OF BLACKTHORN FORTRESS. Data: `shared/data/encounters.json` → `m2_blackthorn_fortress.boss.cutscene`.
  - Boss defeat `mission_2_boss_defeat` — `res://assets/video/mission_2_boss_defeat.ogv`, 35.0 s, 3,692,298 bytes, skippable; plays after Kael dies and before the Mission Success / coming-soon logic. Scenes: Kael drops to one knee and speaks → he removes the sealed letter → the letter names Vespera and shows the burial city map → Kael dies → title card KAEL VORN HAS FALLEN — THE ROAD TO THE BURIAL CITY. Data: `shared/data/encounters.json` → `m2_blackthorn_fortress.boss.defeatCutscene`.
- **Code:** unchanged. The shared pre-mission screen (`cutscene_screen.gd`), boss overlay (`boss_cutscene_overlay.gd`), `mission.gd` and `app.gd` read the data entries. The online Mission 2 room still uses `m2_blackthorn_slice` (no boss), so its `boss.cutscene` is configured but not reached in the current slice.
- **Art:** 10 new panels (1392 x 752) in `art_src/cutscenes/panels/`: `blackthorn_gate.jpg`, `mercenary_road.jpg`, `blackthorn_yard.jpg`, `blackthorn_prison.jpg`, `blackthorn_cargo.jpg`, `kael_courtyard.jpg`, `kael_army.jpg`, `kael_sword.jpg`, `kael_kneel.jpg`, `sealed_letter.jpg`. Contact sheets: `docs/art/cutscene_mission_2_review.png`, `cutscene_mission_2_boss_review.png`, `cutscene_mission_2_boss_defeat_review.png`. Panels are generated illustrations; Kael follows the Narrative Bible look (dark steel plate, red cape, horned helmet, executioner's sword, black crown marks).
- **Checks:** `tools/test_mission2.gd` **611 passed, 0 failed** (26 new checks: cutscene data, Ogg files, the arrival and defeat overlay flow in headless runs, the Mission 2 intro cutscene navigation from BEGIN and the return with `cutsceneDone`); server `npm test` **158 tests: 157 pass, 1 skipped (PostgreSQL), 0 fail** (new data test in `tests/data.test.mjs`); data validation OK; `tools/test_phase9.gd` 572 / 0 (Mission 1 cutscene path unchanged); Web export exit 0: `index.pck` 31,487,256 bytes, SHA-256 `2783491edd3c587d6d3b095833da02c612f7dbbbd59e841e554de00766459d40`; `index.wasm` unchanged `ff9a6dd128625680e56144c68144397c3ae8118f7b4af23ade85e5adee4446e0`.
- **Browser (local Web export, headless Chromium, 936 x 659, `var/m2_cutscene_browser_check.json`, RESULT OK 123.2 s):**
  - BEGIN MISSION → cutscene screen `mission_2_intro` (`duration 53`, `skippable true`, `next mission`, `context solo`); the video played to the end (position 37.49 s at the cargo scene), the title card showed, then the mission opened at once (`briefing false`, `story.active false`, section `fortress_road`, music `mission_2_explore`, overlay `none`). Screenshots: `docs/art/mission2_browser_cutscene_intro.png`, `mission2_browser_cutscene_mercenaries.png`, `mission2_browser_cutscene_cargo.png`, `mission2_browser_cutscene_title.png`.
  - Teleport to x 12576: boss overlay `mission_2_boss_kael` (`duration 31`, `state playing`); courtyard, army, sword and title-card shots seen; a real `Enter` press skipped it (`bossCutscene {}`, boss phase `fight`, `bossEvents [intro_started, intro_skipped, intro_finished]`, `cutsceneState skipped`). Screenshots: `docs/art/mission2_browser_boss_arrival.png`, `mission2_browser_boss_arrival_army.png`, `mission2_browser_boss_arrival_sword.png`, `mission2_browser_boss_arrival_title.png`.
  - `hurtBoss` → Kael dies → defeat overlay plays (`boss.defeatCutscene {id: mission_2_boss_defeat, active true}`, boss phase `dead`); kneeling Kael, sealed-letter and title-card shots seen; it ended on its own (`defeatCutscene.state ended`, `bossEvents [..., phase_changed, boss_defeated, defeat_cutscene_started, defeat_cutscene_ended]`), overlay `none`, objective `RESCUE THE REMAINING CIVILIANS` (0/4 prisoners rescued in this run). Screenshots: `docs/art/mission2_browser_boss_defeat.png`, `mission2_browser_boss_defeat_letter.png`, `mission2_browser_boss_defeat_title.png`.
  - All screenshots were viewed by eye. No page errors or `window.__rbErrors` entries, and no console errors in this run.
- **MISSION SUCCESS after the defeat video with 4/4 prisoners (2026-12-24, same local Web export, headless Chromium, 936 x 659, `var/m2_full_win_check.mjs`, RESULT OK 82.6 s):**
  - Mission 2 solo (Archer) → BEGIN → intro skipped with `Enter`. Hooks moved the hero and kept it alive (`teleport`, `god`) and killed Kael (`hurtBoss`); the four prisoners were rescued through normal play: aim at the rope, hold primary attack until it breaks (2 hits each), wait for the freed prisoner to stand, stand within reach and press the real interact action. Each rope break logged `rope_hit` x2, `rope_broken`, `civilian_freed`; each rescue showed the `F: RESCUE` prompt and logged `reward_granted`, `civilian_rescued`. Prisoners 1–2 broke from the left side; 3–4 needed the right side (left-side shots did not reach the rope within 2.8 s, so the script switched sides). Rescued 1/4 → 2/4 → 3/4 → 4/4; all four states `rescued`. Screenshots: `docs/art/mission2_browser_rescue_waiting.png`, `mission2_browser_rescued_toast.png`, `mission2_browser_all_rescued.png` (HUD `CIVILIANS 4/4`).
  - Courtyard: `mission_2_boss_kael` played, `Enter` skipped it into the fight; `hurtBoss` 1200 then 99999 killed Kael. Defeat cutscene `mission_2_boss_defeat` started (`bossPhase dead`, rescue 4/4, `overlay none`) and ran its full 35 s with no key press: `docs/art/mission2_browser_success_defeat_kneel.png`, `mission2_browser_success_defeat_letter.png`, `mission2_browser_success_defeat_title.png`.
  - After the defeat video closed (`bossCutscene.active false`, `defeatCutscene.state ended`; events `boss_defeated`, `defeat_cutscene_started`, `defeat_cutscene_ended`), the **MISSION SUCCESS** overlay opened 2.76 s after the title-card screenshot: title **MISSION SUCCESS**, **MISSION 2 — BLACKTHORN FORTRESS**, `BOSS DEFEATED GENERAL KAEL VORN, THE IRON WARLORD`, `COMPLETE - CLEAR #1`, `CIVILIANS RESCUED 4/4`, buttons `NEXT MISSION` (focused), `REPLAY MISSION`, `RETURN TO MAIN MENU`; `musicCue mission_2_victory`, progression event `mission_success`, stats `civiliansRescued 4`, `bossDefeated true`, `completionCount 1`, mission time 73.8 s. Screenshot: `docs/art/mission2_browser_success.png` (all screenshots viewed by eye).
  - Run-specific stats: 3 mercenaries defeated, 1/10 containers opened, 5/12 sections entered (teleports skipped the rest). One failed request: `POST http://localhost:3102/leaderboard/weekly` → 400 "This mission has no weekly list rules." (Mission 2 has no medal/weekly rules yet); the browser logs it as one resource error. No page errors, no `window.__rbErrors` entries. The `NEXT MISSION` button was not clicked in this run.
- **Not viewed in the browser:** the Mission 2 intro in the online lobby (shared path; not run in two browsers); the Mission 2 boss arrival in online co-op (the co-op slice has no boss); the `NEXT MISSION` button click after Mission 2 (headless test only); sound (videos are silent).
- **Hosted copies (updated 2026-12-24):** `site/build_site.mjs` now also splits `index.pck` into 16 MiB chunks (`site/public/pck/index.pck.0` 16,777,216 bytes, `index.pck.1` 14,710,040 bytes) and `site/worker.mjs` joins them into `/index.pck`, because the 31.5 MB pck is over the 25 MiB per-file limit of the site host (the wasm already used this path). Results: Freebuff production deploy `yyg-site-deploy-20261224-m2cut-prod-01` at 15:48 UTC and preview deploy `yyg-site-deploy-20261224-m2cut-prev-02` at 15:47 UTC (both succeeded, published; served `index.pck` and `index.wasm` match the local files, `/healthz` OK); GitHub Pages workflow `deploy-pages.yml` run 89 (`workflow_dispatch` on `main` `0290c000`, success at 15:51 UTC; served `index.pck` and `index.wasm` match); Fly.io deploy (machine `4d891d2dea93e8` version 35, `iad`, started at 15:50 UTC, 1 check passing, `/healthz` OK; served `index.pck` and `index.wasm` match). Headless browser check on all four live links (Freebuff production, preview, Fly.io, GitHub Pages; about 20 s each): main menu, Mission 2 intro cutscene playing (`Enter` skipped → `fortress_road`), Kael arrival cutscene playing (`Enter` skipped → boss fight `intro_started`, `intro_skipped`, `intro_finished`); RESULT OK, no page errors or console errors.
- **Not checked on the hosted copies:** the full intro and defeat videos to the end (watched locally), a full Mission 2 to MISSION SUCCESS on a live link, multiplayer on the Freebuff/preview/Pages copies, a real GPU, Firefox, Safari; no human play-test.
- **Documentation:** README (Story Cutscenes → Mission 2 cutscenes; Mission 2 Cutscenes; Hosted Copies Updated — Mission 2 Cutscene Build), `docs/GAME_DESIGN.md` §8.6, `docs/NARRATIVE_BIBLE.md` (Gameplay delivery for Mission 2), `docs/DEVELOPMENT_ROADMAP.md` Mission 2, `docs/ASSET_INVENTORY.md` §10. The 4/4 → MISSION SUCCESS browser check above and its screenshots were added to README and this addendum on 2026-12-24 and synced to GitHub `main`.

## 10. Addendum (2026-12-24): Mission 2 cutscene review and fixes

All 10 Mission 2 cutscene panels were checked by eye against `docs/NARRATIVE_BIBLE.md`, `shared/data/heroes.json`, the canonical hero sheet (`art_src/cutscenes/panels/heroes.jpg`) and the Ashen Crown mark (`art_src/cutscenes/panels/insignia.jpg`). Captions, labels and title cards were read against the scripts and the Narrative Bible: no text changed. No game rules changed. Every panel had defects; all were fixed: 7 panels replaced with new illustrations, 3 repaired in place with local pixel edits.

- **Findings and fixes per panel (`art_src/cutscenes/panels/`):**
  - `blackthorn_gate.jpg` — old: green healer orb; gold crystal on the mage's staff, no flame; Templar sword not visible; odd small emblems on the gate banners. Fixed (replaced): the five heroes from behind, all weapons canonical (Templar sword and shield, Berserker axe in each hand, Healer turquoise orb staff, Mage one wooden staff with an orange flame); open gate with a supply column and mercenary spearmen; two red banners, each with the plain black crown.
  - `mercenary_road.jpg` — old: Templar holding a bow; Berserker in a cream skirt and blue sash, no axes; Healer and Mage without staffs; mercenaries with two-pronged bidents. Fixed (replaced): mercenaries with single-bladed spears, halberds and a crossbow block the road, stop a royal patrol (wagon, two officers in blue tunics) and tie three travellers with rope; Blackthorn fortress above; no bidents. No heroes in this panel.
  - `blackthorn_yard.jpg` — old: Templar with the Berserker's bare tattooed arms and only a dagger; no Berserker; no staffs; wooden dummies that looked like naked wooden people. Fixed (replaced): mercenaries drilling with single-bladed spears and halberds, a horn blower and a sergeant, two crossbowmen on the wall, straw-stuffed burlap dummies on wooden frames, weapon racks, the open gatehouse with the portcullis raised, plain dark red banners (two teal banners recoloured). No heroes in this panel.
  - `blackthorn_prison.jpg` — old: foreground green-hooded archer in silver plate armour; Templar inside the cell handing over keys; prisoners in modern clothes (flat cap, braces, trousers); archer lookalikes. Fixed (replaced): three medieval captives (man in a brown tunic and soft cap, old man in a patched robe, woman in a brown dress); Templar in silver plate and red cape unlocking the cell door with a key ring; archer in green hood and cloak with longbow, no armour; halberd guard at the corridor end.
  - `blackthorn_cargo.jpg` — old: gibberish writing on the white document; black crown on the red cloth without flames; torn-cloth emblem with an unclear crown and six flames. Fixed (in place): document text removed (blank paper); five orange flames added to the crown; the cloth emblem redrawn as a black crown with five burning points.
  - `kael_courtyard.jpg` — old: Templar with only a dagger and no shield; Berserker without axes; no staffs; a different random symbol on each banner. Fixed (replaced): the five heroes from behind with canonical weapons; Kael on the steps with the long-horned closed helm and the huge sword on his shoulder; spearmen and torches; four red banners with the plain black crown.
  - `kael_army.jpg` — old: Kael with an open face and short horns; six figures with shuffled weapons (archer with shield and club, Templar/Berserker hybrid, extra warrior, healer with fire tattoos, mage with a green orb staff). Fixed (replaced): Kael with the long-horned closed helm and a small centre spike, glowing visor slit, one huge executioner's sword planted upright; five heroes spaced out with canonical weapons; plain dark red banners; single-bladed spears.
  - `kael_sword.jpg` — old: left banner with a round spoked wheel emblem; right banner with a fork-like symbol. Fixed (in place): both emblem areas rebuilt in cloth colour; both banners now show the plain black five-pointed crown. Kael is unchanged.
  - `kael_kneel.jpg` — old: Kael with two crossed swords; Templar with a longbow, shield and quiver; Berserker with a short sword and a floating axe head; Healer's staff with an axe head and green flame; no Mage staff; slingshot-like bow; letter with a crown on the wax seal. Fixed (replaced): Kael kneeling with blood-stained dark plate, red cape, horned helm, glowing visor slit, sealed letter (plain dark red wax seal) and one huge executioner's sword planted down; Archer (bow and quiver, no armour), Templar (sword and round shield), Berserker (one axe in his left hand; right fist empty), Healer (turquoise orb staff), Mage (wooden staff with an orange flame); spearmen and plain dark red banners behind.
  - `sealed_letter.jpg` — old: extra golden hooded-figure badge on the envelope; modern bowie knife on the map; small black crown token at the top right. Fixed (in place): badge and token removed (the plain dark red wax seal stays); the knife replaced with a medieval rondel dagger (straight tapered steel blade, straight guard, leather grip, brass pommel).
- **Remaining minor points:** in `kael_kneel.jpg` the Berserker has one axe; `mercenary_road.jpg` and `blackthorn_yard.jpg` show no heroes (their captions name only the mercenaries, the road and the open gatehouse).
- **Videos (re-rendered with the same scripts; durations unchanged at 53.0 / 31.0 / 35.0 s, so `durationSeconds` in `shared/data/missions.json` and `encounters.json` is unchanged):** `mission_2_intro.ogv` 5,549,892 bytes (was 6,122,142), `mission_2_boss_kael.ogv` 3,163,848 bytes (was 2,700,545), `mission_2_boss_defeat.ogv` 3,936,544 bytes (was 3,692,298); review sheets `docs/art/cutscene_mission_2_review.png`, `cutscene_mission_2_boss_review.png`, `cutscene_mission_2_boss_defeat_review.png` regenerated and viewed. Local repair scripts: `var/fix_m2_panels_local.py`, `var/fix_m2_panels_draw.py` (workspace only, not committed).
- **Checks:** `tools/test_mission2.gd` **614 passed, 0 failed**; `tests/data.test.mjs` 17 / 17 pass; Web export exit 0: `index.pck` 47,014,224 bytes, SHA-256 `5eab91645d7825e7843b95f69e2052a868152b6e992fc63e4a7e3f815468a208`; `index.wasm` unchanged `ff9a6dd128625680e56144c68144397c3ae8118f7b4af23ade85e5adee4446e0`. All 10 final panels and the three new review sheets were viewed by eye.
- **Hosted copies (all four links redeployed 2026-12-24, 20:27–20:30 UTC):** Freebuff production `yyg-site-deploy-20261224-m2fix-prod-01` and preview `yyg-site-deploy-20261224-m2fix-prev-01` (succeeded, published); GitHub Pages workflow `deploy-pages.yml` run 103 (success at 20:30 UTC, on `main` `71576b9c`); Fly.io deploy (exit 0, image `yes-your-grace-coop:deployment-01MAMVXCWR16023GWGZM7DNSVP`, machine `4d891d2dea93e8`, `/healthz` 200). All four links return the new `index.pck` SHA-256 `5eab9164…` (47,014,224 bytes) and `index.wasm` SHA-256 `ff9a6dd1…`. Live headless browser check on each link (`var/m2_hosted_check.mjs`): RESULT OK on all four (12.6 s / 12.5 s / 12.2 s / 10.5 s): main menu, Mission 2 briefing, **BEGIN MISSION** → cutscene screen `mission_2_intro` playing at about 2 s, `Enter` skipped it → mission at `fortress_road`. Prod and preview screenshots were viewed: the new mountain-road panel renders in the hosted video. Known static-host noise unchanged (weekly-list 404; on Pages also the Godot gzip message and the 405). JSON: `var/hosted_m2fix_check_{prod,preview,fly,pages}.json` (workspace).
- **Not checked:** the re-rendered videos were not watched in a browser beyond the hosted intro screenshot; the boss arrival and defeat videos were not played on a live link; a full Mission 2 playthrough on a live link; multiplayer on the hosted copies; a real GPU, Firefox, Safari; no human play-test.
- **Documentation:** README (Mission 2 cutscenes byte sizes and review bullet; Mission 2 Cutscene Review and Fixes; Hosted Copies Updated — Mission 2 Cutscene Fix Build), `docs/ASSET_INVENTORY.md` (video byte sizes, panel review note), `docs/GAME_DESIGN.md` change log, `docs/DEVELOPMENT_ROADMAP.md` Mission 2 cutscene review note.

## 11. Addendum (2026-12-24): Mission 2 undercroft pillar too high to jump

The undercroft pillar in Mission 2 could not be jumped. Its solid block `undercroft_pillar` (x 6440–6476, on the main path before the watch-deck stairs at x 6560) had its top at y 270: 50 px above the floor. The jump apex is 45.3 px, so every hero stopped at its face and the undercroft could not be crossed on foot. It was the only blocked solid in Mission 2.

- **Fix (data only, no code change):** `shared/data/encounters.json` → `m2_blackthorn_fortress.terrain.solids` → `undercroft_pillar.top` 270 → 292 (28 px high, the same as the gate barricade). `client/data/` was synced with `node tools/sync_client_data.mjs`. The server and the co-op slice read the same data. All other Mission 2 solids are 24–38 px high, except the undercroft deck (64 px), which has stair ramps on both ends; the co-op slice solids (`m2_blackthorn_slice`) are 26–32 px high.
- **Guard test:** `tests/data.test.mjs` now checks that every Mission 2 solid is at most 42 px above the floor (the jump apex is 45.3 px), except the undercroft deck, which must have a stair ramp up at its left end and down at its right end. 17 / 17 pass.
- **Simulation (`var/sim_m2_jumps.gd`, real combat engine movement):** before the fix the Templar (205 px/s, slowest hero) and the Archer (250 px/s) both stopped at x 6430 at 60 Hz and 30 Hz; the jump apex was y 274.7. After the fix all 17 solids are crossed by a running jump for both heroes at both tick rates (slowest: `undercroft_pillar` and `siege_trebuchet` included).
- **Checks:** `tools/test_mission2.gd` **614 passed, 0 failed**; `tests/data.test.mjs` 17 / 17 pass; Web export exit 0: `index.pck` 47,014,224 bytes, SHA-256 `b853a5d9a67877f49f2c8303006f18fc1b80eb09127df0dc3d4b25b3f3572e16`; `index.wasm` unchanged `ff9a6dd128625680e56144c68144397c3ae8118f7b4af23ade85e5adee4446e0`.
- **Hosted copies (all four links redeployed 2026-12-24, 20:51–20:54 UTC):** Freebuff production `yyg-site-deploy-20261224-m2pillar-prod-01` and preview `yyg-site-deploy-20261224-m2pillar-prev-01` (succeeded, published); GitHub Pages workflow `deploy-pages.yml` run 106 (success at 20:54 UTC); Fly.io deploy (exit 0, image `yes-your-grace-coop:deployment-01MAMX893B05QBB2VD1S7NFR3B`, machine `4d891d2dea93e8` in a good state, `/healthz` 200). All four links return the new `index.pck` SHA-256 `b853a5d9…` (47,014,224 bytes) and `index.wasm` SHA-256 `ff9a6dd1…`. Live browser check on each link (`var/m2_pillar_check.mjs`): RESULT OK on all four (14.4 s / 16.4 s / 14.8 s / 13.5 s): Mission 2 solo with the Templar, intro skipped, hero placed at x 6380, MOVE RIGHT held + JUMP pressed: the hero rose to y 274.7, cleared the pillar and landed on the ground at x 6526.9–6537.2, then ran on to x 6950+ and up the stairs. Production screenshot viewed: `var/hosted-m2pillar-shots/prod_pillar_landed.png`. Known static-host noise unchanged. JSON: `var/hosted_m2pillar_check_{prod,preview,fly,pages}.json` (workspace).
- **Not checked:** no human play-test; a full Mission 2 run on a live link; co-op on the hosted copies; a real GPU, Firefox, Safari.
- **Documentation:** README (Mission 2 Terrain Fix — Undercroft Pillar; Hosted Copies Updated — Undercroft Pillar Fix Build), `docs/GAME_DESIGN.md` change log, `docs/DEVELOPMENT_ROADMAP.md` Mission 2 note.
