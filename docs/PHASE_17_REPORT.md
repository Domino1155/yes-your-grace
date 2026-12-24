# Mission 3 — The Forgotten Graveyard — Report (2026-12-24)

Request: *"start working on mission 3"*.

Scope: new content drop on the Mission 2 pipeline (data, art variants, client theme and hazard hook, tests, browser check, docs). Status: delivered for review. No cutscene videos yet. Hosted copies (Fly.io, Freebuff, GitHub Pages) were redeployed with this build on 2026-12-24 (§9).

## 1. Result in one sentence

Mission 3 "The Forgotten Graveyard" is playable from Mission 2's **NEXT MISSION** to **MISSION SUCCESS** and **MORE MISSIONS COMING SOON**: 12 sections, undead enemies, green grave-fire lanes, four captured scholars, the six-attack boss Vespera, the Necromancer Queen, and the ancient-tablet hook to the Temple of Mirrors.

## 2. What was added

### 2.1 Data

- `shared/data/enemies.json` (and `client/data/`, dataVersion `0.5.0`): new faction `undead` with `skeleton_warrior`, `bone_archer` and the boss `vespera`.
  - **Skeleton Warrior** (`skeleton_warrior`, heavy melee, 90 HP, 15 damage, speed 108, defense 0.1): `skeleton_slash` "Rusted Blade" (melee arc, range 96, 90°, 0.42 s telegraph) and `skeleton_cleave` "Grave Cleave" (self area, radius 122, 7 s cooldown). Both use `attack_slash`.
  - **Bone Archer** (`bone_archer`, ranged kiter, 55 HP, 13 damage, speed 104): `bone_shard` "Bone Shard" (projectile, range 350, speed 520, 0.5 s telegraph, `attack_bow`).
  - **Vespera, the Necromancer Queen** (`vespera`, boss, 2400 HP, 25 damage, speed 82, defense 0.15, poise 150): `vespera_skeleton_summoning` (summon_allies: 2 skeleton warriors, max 2 uses, max 4 active allies, 25 s cooldown), `vespera_bone_storm` (projectile, trigger 140–360, splash radius 100, 8 s), `vespera_soul_drain` (melee arc, range 240, 40°, 7.5 s), `vespera_grave_eruption` (self area, radius 200, 9 s), `vespera_undead_army` (summon_allies, minPhase 2: 2 skeleton warriors + 2 bone archers, max 1 use, max 5 active allies, 30 s) and `vespera_death_nova` (self area, radius 240, minPhase 2, 12 s). Phase 1 attack gap 0.95 s; phase 2 at ≤ 50 % HP: gap 0.6 s, +18 % move speed, enter toast "VESPERA: NECROMANCER QUEEN". Boss block: intro `vespera_intro` (in-engine fallback timeline, 5.4 s, name "VESPERA, THE NECROMANCER QUEEN", title "MISTRESS OF THE FORGOTTEN GRAVEYARD", await toast "VESPERA AWAITS", music `boss_vespera`), death clue "AN ANCIENT TABLET" / "\"The five relics... the Seal is failing... Seek the Temple of Mirrors.\" - Vespera", arena half width 520.
- `shared/data/missions.json` (and `client/data/`): progression notes updated; Mission 2 `nextMissionId` → `mission_3_forgotten_graveyard`; new mission `mission_3_forgotten_graveyard` (order 3, chapter "Mission 3", name "The Forgotten Graveyard", encounterId `m3_graveyard_slice`, theme `forgotten_graveyard`, enemyPlural "UNDEAD", advance goal "PUSH DEEPER INTO THE BURIAL CITY", clear goal "CLEAR THE UNDEAD IN THIS AREA", music `mission_3_explore` / `mission_3_combat` / `boss_vespera` / `mission_3_victory`, ambience `hall`, story card "INTO THE FORGOTTEN GRAVEYARD" with 4 road-ahead lines, briefing card 3 lines, 12 sections with targets summing to 1025 s, 4 scholars `civ_scholar_1..4`, boss `{enemyId: vespera, sectionId: vespera_crypt, introCinematicId: vespera_intro, arenaCameraLock: true, stopEnemySpawnsOnDeath: true}`, completion "Vespera, the Necromancer Queen" + summary naming the Temple of Mirrors, `nextMissionId: null`). No `cutscene` entry.
  - Sections: 01 The Graveyard Gate (intro), 02 The Ashen Road (combat), 03 The Grave Mist (traversal), 04 The Broken Statues (combat), 05 The Hallowed Crypt (rescue), 06 The Catacombs (elite_combat), 07 The Green Flames (elite_combat), 08 The Tomb of Scribes (rescue), 09 The Grave Procession (traversal), 10 The Undead Court (elite_combat), 11 The Black Spire (intro), 12 Vespera, the Necromancer Queen (boss).
- `shared/data/encounters.json` (and `client/data/`, dataVersion `0.4.0`):
  - `m3_forgotten_graveyard` (full, default, width 13600, enemyHpScale 1.8): 12 sections, 17 waves (16 regular waves = 62 spawns: 36 skeleton warriors + 26 bone archers; `boss_spawn` at triggerX 12560 with Vespera, spawnX/throneX 13160, arena x 12500–13600, camera (13150, 180)), 17 solids (kinds barricade, cart, rock, post, deck; `catacombs_stairs` 6560,320 → 6620,256 and `catacombs_stairs_down` 6760,256 → 6820,320), 4 scholars at x 5560 / 8600 / 9200 / 9700, 10 loot containers, 3 hazards (kind `grave_fire`, name "Grave Fire": `grave_mist_fire` 2560–3120, period 4.8 s, warning 1.1 s, burn 0.45 s, 12 damage, knockback 70; `green_flames_fire` 7680–8040, 3.8 / 1.0 / 0.4 s, 14 damage, knockback 80; `grave_procession_fire` 10080–10440, 3.6 / 0.9 / 0.4 s, 15 damage, knockback 90). No `boss.cutscene` / `boss.defeatCutscene`.
  - `m3_graveyard_slice` (online co-op, missionId `mission_3_forgotten_graveyard`, width 2600): 4 waves = 10 spawns (6 skeleton warriors + 4 bone archers), 4 civilians, 3 loot containers, 3 solids, no sections, no hazards, no boss.
- Built by `var/build_m3.py` (not committed); synced with `node tools/sync_client_data.mjs`; `cd server && npm run validate:data` → "Game data is valid" (missions 3, enemyArchetypes 11, encounters 6).

### 2.2 Art

- `art_src/m3_export.py` generates palette-variant sprite sets from the existing atlases and writes `art_src/m3_preview.png` (copied to `docs/art/mission3_preview.png`):
  - `client/assets/sprites/enemies/skeleton_warrior/` (from the Bandit Swordsman atlas, 6 animation pairs / 12 strips): idle, walk, alert, attack_slash, hurt, die.
  - `client/assets/sprites/enemies/bone_archer/` (from the Bandit Archer atlas, 7 pairs / 14 strips): idle, walk, retreat, alert, attack_bow, hurt, die.
  - `client/assets/sprites/enemies/vespera/` (from the Kael Vorn atlas, 14 pairs / 28 strips): idle, walk, attack_cleave, attack_slam, attack_charge, attack_throw, attack_rage, attack_whirl, attack_summon, hurt, stagger, die, intro_emerge, intro_taunt.
  - Look: pale bone skin, green glow accents, dark purple cloth; Vespera keeps the boss silhouette with a green blade glow. `.import` files generated with `godot --headless --path client --import`.
- No video cutscenes for Mission 3 yet (no `client/assets/video/mission_3_*.ogv`).

### 2.3 Client code

- `client/src/mission/mission_world.gd`: new procedural graveyard theme (`_is_graveyard()` → `_draw_full_graveyard()`), dispatched from `_draw_full()` like the fortress theme; per-section landmarks for all 12 sections (dead trees, tombstones, crosses, columns, mausoleums, statues, braziers, green vents, catacomb walls, spire and Vespera's crypt); gate cover check covers the graveyard too. `_draw_hazards` generalised for labels, colours and flame streaks: `arrow_volley` visuals/text unchanged; `grave_fire` uses green flames, "GRAVE FIRE LANE", dynamic lane name and "BURN!".
- `client/src/mission/mission.gd`: `hud_hint2()` returns grave-fire hints for `kind == "grave_fire"` ("GRAVE FIRE LANE  -  CROSS RIGHT AFTER THE BURN" / "GRAVE FIRE RISING  -  GET CLEAR!"); hazard SFX uses `magic_hit` for grave_fire; hit toast uses the hazard name ("GRAVE FIRE HIT  -12 HP").
- `client/src/audio/audio_director.gd`: CUE_MAP entries `mission_3_explore`, `mission_3_combat`, `boss_vespera`, `mission_3_victory`.
- No change was needed for the boss AI, summon hook, civilians, loot, story card, briefing, completion or Next Mission: Mission 2 and earlier data hooks carry Mission 3.

## 3. Files changed

- **Data:** `shared/data/enemies.json`, `shared/data/missions.json`, `shared/data/encounters.json`, `client/data/enemies.json`, `client/data/missions.json`, `client/data/encounters.json`.
- **Art:** `art_src/m3_export.py`, `art_src/m3_preview.png`, `client/assets/sprites/enemies/{skeleton_warrior,bone_archer,vespera}/` (+ `.import`), `docs/art/mission3_preview.png`, `docs/art/mission3_browser_*.png` (17 screenshots).
- **Client:** `client/src/mission/mission_world.gd`, `client/src/mission/mission.gd`, `client/src/audio/audio_director.gd`; Web export `client/build/web` (`index.pck` 31,999,144 bytes, SHA-256 `3125c1877035a0c2fb549cd43c4a5d4ee01955395e6229c6402b051b1ed63da8`; `index.wasm` unchanged 32,012,415 bytes, SHA-256 `ff9a6dd128625680e56144c68144397c3ae8118f7b4af23ade85e5adee4446e0`).
- **Tests:** new `tools/test_mission3.gd`; updated `tools/test_mission2.gd` (3 missions, Mission 2 next → Mission 3, coming-soon checks on Mission 3), `tools/test_phase6.gd` (3 missions, chain, coming soon on Mission 3), `tests/data.test.mjs` (baseline counts, Mission 3 mission/enemies/encounter/slice tests), `tests/next-mission.test.mjs` (shipped-data chain: Mission 1 → Mission 2 → Mission 3 → coming soon).
- **Browser check:** `var/m3_full_win_check.mjs`, `var/m3_full_win_browser_check.json` (workspace only, not committed).
- **Docs:** `README.md`, `docs/PHASE_17_REPORT.md` (new), `docs/GAME_DESIGN.md` (§8.5, §8.7, change log), `docs/NARRATIVE_BIBLE.md` (Mission 3 gameplay delivery, Mission 1 scope bullets), `docs/DEVELOPMENT_ROADMAP.md` (status board row M3, section), `docs/ASSET_INVENTORY.md` (§3.2, cutscene note).

## 4. Automated checks

- **Server:** `cd server && npm test` → **161 tests: 160 pass, 1 skipped (PostgreSQL), 0 fail**. New tests in `tests/data.test.mjs`: Mission 3 mission data (12 sections, 1025 s target, boss, completion hook, raw presentation fields), undead faction and Vespera kit (six attacks, phase 2 at 50 %, minPhase 2 gates, summon entries), full Mission 3 encounter (17 waves, 62 regular spawns, kinds, stairs/patrol checks, 3 grave-fire lanes with safe-window check, 4 civilians, 10 loot, slice). `tests/next-mission.test.mjs`: Mission 2 → Mission 3 (`m3_graveyard_slice`, 4 waves, 4 civilians) → coming soon. `npm run validate:data` OK.
- **Headless (Godot 4.8, `--headless --path client -s ../tools/...`):**
  - `tools/test_mission3.gd` → **600 passed, 0 failed**: data + progression chain; Vespera AI lab (picker rules in phase 1 and phase 2, minPhase gates, forced casts of all six attacks, summon requests and `maxUses`, cooldown, range checks, phase 2 at 50 % with gap 0.6 s and +18 % speed, never back to phase 1); full Mission 3 scene (data-driven titles/objectives/music, story card via BEGIN, graveyard theme, 16 waves with exact counts and sprites/animations, grave-fire lane safe → warning → burn → hit / knockback / dodge, scholar rescue by rope + interact, crate loot, all 12 sections, in-engine boss intro 5.4 s with name/title/toast/music, boss fight, summon hook 2 + 2 adds capped at 6, phase 2 toast, in-engine 3.8 s death with clue, win rule needing 4/4, MISSION SUCCESS, Next Mission → MORE MISSIONS COMING SOON, replay reset); Mission 2 → Next Mission → Mission 3 (payload, no cutscene screen, BEGIN shows the story card, hero control).
  - `tools/test_mission2.gd` → **614 passed, 0 failed** (updated for the 3-mission chain and Mission 2 → Mission 3 Next Mission).
  - `tools/test_phase6.gd` → **525 passed, 0 failed** (updated chain and coming-soon checks).
- **Web export:** `godot --headless --path client --export-release "Web" build/web/index.html` → exit 0 (sizes and hashes in §3).

## 5. Browser verification (Chromium, local Web export served on `http://localhost:3103/`, headless, 936 × 659)

`var/m3_full_win_check.mjs` → **RESULT OK, 65.2 s**, `var/m3_full_win_browser_check.json` `ok: true`, no failed checks.

- **Start:** main menu → `startMission` (Mission 3, Archer) → briefing → click **BEGIN MISSION** → no cutscene screen; section 1 story card ("INTO THE FORGOTTEN GRAVEYARD", timer > 5 s) → `Enter` skipped it → `graveyard_gate`, music `mission_3_explore`, overlay `none`. Screenshots: `docs/art/mission3_browser_story_card.png`, `mission3_browser_start.png`.
- **Wave 1 (x 760):** 2 skeleton warriors + 1 bone archer spawned; section `ashen_road`; music `mission_3_combat`; objective "CLEAR THE UNDEAD IN THIS AREA", counters "UNDEAD 3". Screenshot: `mission3_browser_undead_wave.png`.
- **Grave Mist lane (x 2840):** waited outside for a safe window, stepped in: safe → warning (toast "GRAVE FIRE  -  TIME YOUR RUN") → burn (volley phase seen and captured) → 1 hit, `hpDamage 12` (hero 90 → 78), toast "GRAVE FIRE HIT  -12 HP", hazard events `hazard_warning`, `hazard_volley`, `hazard_hit` for `grave_mist_fire`. God mode was turned off for the lane test because hazard damage goes through the normal damage pipeline and invulnerable hits are ignored. Screenshots: `mission3_browser_grave_fire_safe.png`, `mission3_browser_grave_fire_warning.png`, `mission3_browser_grave_fire_burn.png`, `mission3_browser_grave_fire_hit.png`.
- **Rescues:** all 4 captured scholars rescued through normal play (teleport next to each, aim at the rope, hold primary attack until it breaks, wait for `waiting`, press the real interact action). Scholars 1–2 broke from the left side, 3–4 needed the right side (script switched after 2.8 s with no damage). Each break logged `rope_hit` ×2, `rope_broken`, `civilian_freed`; each rescue logged `reward_granted`, `civilian_rescued`; 4/4 rescued. Screenshots: `mission3_browser_rescue_waiting.png`, `mission3_browser_rescued_toast.png`, `mission3_browser_all_rescued.png`.
- **Vespera arrival (x 12576):** in-engine intro, no video overlay (`bossCutscene {}`, `cinematic.cutsceneActive false`, `cinematicId vespera_intro`); `intro_started` → `intro_finished` after 5.416 s; toast "VESPERA AWAITS" seen; name plate "VESPERA, THE NECROMANCER QUEEN" / "MISTRESS OF THE FORGOTTEN GRAVEYARD"; boss bar at full HP; music `boss_vespera`. Screenshots: `mission3_browser_vespera_intro.png`, `mission3_browser_vespera_fight.png`.
- **Phase 2:** `hurtBoss` (1800 of 2400 HP) → `phase_2` at 0.358 HP ratio, toast "VESPERA: NECROMANCER QUEEN"; 4 adds raised by Vespera herself (2 skeleton warriors + 2 bone archers, `REINFORCEMENTS!`). Screenshots: `mission3_browser_vespera_phase2.png`, `mission3_browser_vespera_adds.png`.
- **Defeat:** `hurtBoss` 99999 → `boss.phase dead`, `deathLeft 3.8`, overlay `none`, in-engine clue "AN ANCIENT TABLET" / "The five relics... the Seal is failing... Seek the Temple of Mirrors." - Vespera; no defeat cutscene events. MISSION SUCCESS opened 4.07 s after death: `CIVILIANS RESCUED 4/4`, `BOSS DEFEATED VESPERA, THE NECROMANCER QUEEN`, `COMPLETE - CLEAR #1`, buttons NEXT MISSION / REPLAY MISSION / RETURN TO MAIN MENU, music `mission_3_victory`, progression event `mission_success`, stats `bossDefeated true`, `civiliansRescued 4`, `sectionsEntered 7`, `completionCount 1`, mission time 57 s. Screenshots: `mission3_browser_vespera_clue.png`, `mission3_browser_success.png`.
- **Next Mission:** clicked the real NEXT MISSION button → **MORE MISSIONS COMING SOON** (`soon_replay`, `soon_menu`, events `mission_success`, `next_pressed`, `coming_soon`, progression `loadCount 0`, title "MORE MISSIONS COMING SOON"). Screenshot: `mission3_browser_coming_soon.png`.
- **All screenshots were viewed by eye** (17 files in `docs/art/mission3_browser_*.png`, all listed above).
- **Run notes:** the browser check teleports between story points, so it entered 7/12 sections and defeated 3 undead head-on (the headless test walks all 12 sections and all 16 waves). One failed request: `POST http://localhost:3103/leaderboard/weekly` → 400 "This mission has no weekly list rules." (Mission 3 has no medal/weekly rules yet; logged as one resource error). No page errors, no console errors beyond that, no `window.__rbErrors` entries.

## 6. Not verified in the browser (covered by headless or server tests only)

- The online co-op slice `m3_graveyard_slice` (no browser co-op run; server tests cover the vote, room load, 4 waves, 4 civilians; the headless tests cover the slice data).
- Most of the world in real time: sections 03–11 were only visited at the lane, rescue and boss points; the full walking route and every wave's real-time fight were covered by the headless walkthrough and the teleporting browser check.
- Sound (no audio capture); the Music ON/SFX ON buttons were not checked for Mission 3.

## 7. Known limits and notes

- **No cutscene videos for Mission 3 yet**: no pre-mission video (BEGIN shows the story card), the boss arrival uses the 5.4 s in-engine `vespera_intro` timeline and the defeat the 3.8 s in-engine clue. Adding videos needs `missions[].cutscene`, `encounters[].boss.cutscene` / `boss.defeatCutscene` and `.ogv` files; the code paths are already tested with Mission 1 and Mission 2.
- **Hazards are solo only** (the server simulation ignores them); the co-op slice has no hazards and no boss.
- **No medal or weekly list rules for Mission 3** (`missions[].medals` missing), so the success screen posts a weekly time that the server answers with 400, as on Mission 2.
- **Sprites are palette variants** of existing atlases (new hand-drawn art is a separate art task).
- **Hosted copies (Fly.io, Freebuff, GitHub Pages) were updated** with the Mission 3 build on 2026-12-24 (§9); the docs were synced to GitHub `main` on 2026-12-24.
- `tools/test_replay_rewards.gd` and other unrelated suites were not re-run this pass (no replay/medal code changed; Mission 3 adds no medal block).

## 8. Items for review

1. Mission 3 balance: wave counts (62 spawns, 1.8× HP), Vespera's 2400 HP, summon caps (4 then 5 active allies) and grave-fire timings (4.8 / 3.8 / 3.6 s cycles) are a first pass and wait for a human playthrough.
2. Decide on Mission 3 cutscene videos (intro, Vespera arrival, defeat with the ancient tablet) and the generated-art style for them.
3. Decide whether Mission 3 gets medal/weekly rules.
4. Done 2026-12-24: the hosted copies (Fly.io, Freebuff, GitHub Pages) were redeployed with the Mission 3 build (§9).

## 9. Hosted copies updated — Mission 3 build (2026-12-24)

Redeployed from the 2026-12-24 Web export (`index.pck` 31,999,144 bytes, SHA-256 `3125c1877035a0c2fb549cd43c4a5d4ee01955395e6229c6402b051b1ed63da8`; `index.wasm` 32,012,415 bytes, SHA-256 `ff9a6dd128625680e56144c68144397c3ae8118f7b4af23ade85e5adee4446e0`).

- **Freebuff** (`https://yes-your-grace-4k28nh.freebuff.site/`): `node site/build_site.mjs` rebuilt `site/public` (pck split into `pck/index.pck.0` 16,777,216 bytes + `pck/index.pck.1` 15,221,928 bytes; wasm unchanged). Production deploy `yyg-site-deploy-20261224-m3-prod-01` at 17:37 UTC and preview deploy `yyg-site-deploy-20261224-m3-prev-01` at 17:37 UTC (both succeeded; environments published; `/healthz` 200).
- **GitHub Pages** (`https://domino1155.github.io/yes-your-grace/`): workflow `deploy-pages.yml` run 96 (`workflow_dispatch` on `main` `26949902`, started 17:38 UTC, success at 17:39 UTC; the workflow copies the build from the Freebuff site).
- **Fly.io** (`https://yes-your-grace-coop.fly.dev/`, app `yes-your-grace-coop`): `fly deploy --ha=false --remote-only` at 17:37 UTC (exit 0); image `yes-your-grace-coop:deployment-01MAMJ1BYV2WXX2V9C1QGQG3Q3`, one Machine `4d891d2dea93e8` (`iad`), started, 1/1 checks passing, `/healthz` 200. Multiplayer on this link was not re-tested in the browser this pass.
- **Served files:** all four links (Fly.io, Freebuff production, Freebuff preview, GitHub Pages) return HTTP 200 for `/`, `/index.pck` and `/index.wasm`; the served `index.pck` and `index.wasm` SHA-256 match the local export on every link.
- **Live browser load check** (`var/m3_hosted_check.mjs`, headless Chromium 936 × 659, `var/hosted_m3_check_{fly,prod,prev,pages}.json`, screenshots `var/hosted-m3-shots/*.png` which were viewed): on all four links the page reaches the main menu in 5.1–6.9 s, the debug bridge starts Mission 3, the briefing shows `mission_3_forgotten_graveyard` (The Forgotten Graveyard, 12 sections, `m3_forgotten_graveyard`, width 13600), and a real click on **BEGIN MISSION** opens the section 1 story card (`story.active true`). No page errors, no `window.__rbErrors` entries on Fly.io, Freebuff production and Freebuff preview.
- **Known console noise:** the briefing asks for the Mission 3 weekly list, which has no rules yet. The static hosts answer 404, so Freebuff production and preview log one `Failed to load resource: 404` console error; GitHub Pages logs the same 404 plus one Godot error (`Condition "err != 0 && err != 1" is true` at `core/io/stream_peer_gzip.cpp:117`) from reading the 404 body. The game continues normally. Fly.io logged no console errors.
- **Not checked on the hosted copies:** a full Mission 3 playthrough to MISSION SUCCESS, cooperative multiplayer on the Freebuff or Pages links, audio, a real GPU, Firefox and Safari.
