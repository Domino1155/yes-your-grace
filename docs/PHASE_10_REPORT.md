# Phase 10 — Final QA, Balancing and Deployment: Report

| Field | Value |
| --- | --- |
| Date | 2026-12-22 |
| Build | 1.0.0 (phase marker 10, `dataVersion` 0.3.0-phase10) |
| Hosted release (production) | https://realmbreakers-1c4qyq.freebuff.site/ |
| GitHub Pages | https://domino1155.github.io/yes-your-grace/ |
| Hosted preview | https://realmbreakers-1c4qyq-preview.freebuff.site/ |
| Online co-op (one link, game page + server) | https://yes-your-grace-coop.fly.dev/ |
| Evidence folder | `docs/evidence/` (in the v1.0.0 release archive; browser results JSON, bot JSON, screenshots, party JSON) |
| Status | delivered for approval; **not** declared finished; online co-op is hosted on Fly.io and was checked with two players in Chromium (§10); see §12 for what is not verified |

---

## 1. Result in one sentence

The browser build 1.0.0 is exported, hosted over HTTPS and published, and the hosted page was tested in Chromium (loading, menu, solo Mission 1 start, input, movement, pause, ambience/music state). Online co-op is hosted as one Fly.io app (`https://yes-your-grace-coop.fly.dev/`) and was checked there with two browser clients (create party, invite-link join, lobby, START MISSION, movement sync). The remaining browsers, 3–4 player sessions, a full hosted 4-wave clear and human play-tests are not verified here and are listed in §12.

---

## 2. What changed in Phase 10

Only verified problems were fixed. No system was rewritten.

| File | Change | Reason |
| --- | --- | --- |
| `server/src/sim/combat.ts`, `client/src/combat/combat_engine.gd` | Jump uses Velocity Verlet integration | Server apex was 40.0 px at 60 Hz and 42.7 px in the client; at 30 Hz the 40-px camp posts could not be jumped over. Now 45.3 px at 30 Hz and 60 Hz in both engines. |
| `server/src/sim/mission.ts` | `partyBossHpScale()` and `encounterEnemyHpScale()` in `spawnWave` | Boss HP now uses the independent `balance.partySizeScaling[].bossHp` column. Regular enemies use `enemy hp × encounter.enemyHpScale × party enemyHp`. Damage is never scaled. |
| `shared/data/encounters.json` (+ `client/data/` via `tools/sync_client_data.mjs`) | Return stairs `camp_stairs_down` (x 5800→5870) and `cave_stairs_down` (x 10200→10260) | Players could not go back over the camp and cave decks for missed civilians or loot. |
| `shared/data/heroes.json` (+ synced) | Healer damage 11 → 14; Berserker max HP 150 → 140, damage 23 → 21; matching descriptions | Healer had the lowest damage and took 20.98 min (bot); Berserker had the highest combined damage and durability. |
| `client/src/combat/combat_engine.gd`, `client/src/arena/arena_fx.gd` | Buff colour fallback (`#e2b85b`) when a buff definition has no valid colour | `ERROR: Invalid color name: <null>` was logged 173 times per Berserker run (Enrage self-buff). |
| `client/src/app.gd`, `client/project.godot` | VERSION 1.0.0, PHASE 10 | Release marker. |
| `client/export_presets.cfg` | `html/head_include`: inline favicon + meta description | Removed the only 404 (`/favicon.ico`) from the browser console. |
| `site/worker.mjs` | `/healthz` JSON (`ok`, `service`, `release`, `serverTime`), try/catch error logging, JSON 500 | Basic monitoring and error logging for the static host. |
| `Dockerfile`, `.dockerignore`, `fly.toml` (new, added with the Fly.io deployment) | One Fly.io app serves the game page (`client/build/web`) and the co-op server (`/ws`: WebSocket protocol v2, `/healthz`), with the `coop_data` volume for profiles | One-link online co-op with no local Node setup and no `?ws=` parameter. |
| `tests/phase10.test.mjs` (new, 7 tests), `tests/rules.test.mjs`, `tools/test_phase3.gd`, `tools/test_combat.gd`, `tools/test_phase9.gd` | New Phase 10 tests; expected values updated for jump and hero stats | Test coverage of the fixes. |
| `tools/playthrough_phase10.gd` (new), `tools/balance_party.mjs` (new) | Solo Mission 1 bot (any hero, JSON evidence) and 2–4 player bot driver for the server simulation | QA tooling. Not shipped in the game. |

---

## 3. Deliverable checklist (user request)

| # | Request | State |
| --- | --- | --- |
| 1 | Hero balancing, all five heroes | Done: measured, two values tuned (§4). Solo bot completes with 3 of 5 heroes; the two melee heroes fail in the bot (see §8.2). |
| 2 | Enemy balancing, four bandit archetypes | Inspected, no change needed by measurement (§5). |
| 3 | Party scaling 1/2/3/4 (1.0/1.6/2.2/2.8), no damage scaling, boss HP independent | Implemented and covered by tests (§6). Encounter composition and quantity unchanged. |
| 4 | Boss testing | Attacks, telegraphs, enraged phase, death, Mission Success covered by automated tests and bot fights (§7). Boss cannot get stuck: arena walls + 45-min bot runs never lost the boss. |
| 5 | Mission testing with every hero, solo, 2, 3, 4 players; 15–20 min; civilians and loot | Solo bots: 3/5 complete in 8.3–15.7 min; 2/5 fail (melee). 2–4 player bots fail the full encounter in the server simulation; boss-only fights pass (§8). |
| 6 | Multiplayer testing (party, codes, joins, select, ready, launch, movement, combat, revives, potions, loot, disconnects, completion, Next Mission, failure) | Server tests 91/91, stress 2/2, client↔server integration 30/30 against a local server; plus a two-player browser check on the hosted Fly.io link (create party, invite-link join, ready, START MISSION, movement; §10). Not verified: 3–4 players, a full mission on the hosted link (§9). |
| 7 | Browser compatibility | Hosted production build tested in Chromium only. Firefox, Edge and Safari are not available here (§10). |
| 8 | Performance | Measured on the hosted build. Menu 60 fps; mission 13 fps at 1280×720 on the Cloud browser's virtual Intel UHD graphics adapter. No optimisation was applied because no single code hot spot was identified and the frame cost follows pixel count (§11). |
| 9 | Deployment | Production Web export (1.0.0) exported, hosted on HTTPS, published. The game page and the Node/WSS backend are deployed together on Fly.io (`https://yes-your-grace-coop.fly.dev/`, §12.1); no database (JSON profile file on a Fly volume). |
| 10 | Final report | This document. |

---

## 4. Hero balancing

Final values (`shared/data/heroes.json`, `dataVersion` 0.3.0-phase10):

| Hero | HP | Damage | Attack interval | Mana / regen | Move | Defense | Crit | Primary | Ability |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Archer | 90 | 14 | 0.38 s | 80 / 6.0 | 250 | 0% | 20% | Longbow Shot, range 620, speed 720 | Volley: 35 mana, 10 s CD, 5 ticks × (6 + 0.3×14), radius 170, range 420 |
| Templar | 170 | 18 | 0.55 s | 70 / 5.0 | 205 | 25% | 5% | Sword Slash, melee range 84 | Shield: 40 mana, 11 s CD, 6 s, radius 70, range 480 |
| Berserker | **140** (was 150) | **21** (was 23) | 0.42 s | 60 / 6.0 | 230 | 10% | 10% | Dual Axe Swing, melee range 80 | Enrage: 30 mana, 18 s CD, 6 s self buff |
| Healer | 115 | **14** (was 11) | 0.60 s | 120 / 8.0 | 215 | 5% | 5% | Radiant Bolt, range 280, speed 520 | Heal: 40 mana, 10 s CD, radius 100, range 480, cast 0.35 s |
| Mage | 100 | 20 | 0.62 s | 110 / 8.0 | 210 | 0% | 10% | Fireball, range 520, speed 430 | Ice Blast: 45 mana, 12 s CD, 12 + 0.2×20, radius 150, range 380, cast 0.45 s |

Notes:
- **Healing** and **shield effectiveness** were inspected: Heal (Healer) and Shield (Templar) amounts are set in `shared/data/buffs.json` / ability effects and are covered by `tests/rules.test.mjs` and `tools/test_combat.gd`; no change was needed (Templar Shield has a 480-px ally range and 70-px splash).
- **Mana regeneration** and **ability cooldowns** were not changed: Healer and Mage have 8.0 regen (they use 40–45 mana abilities at 10–12 s); Templar and Berserker 5–6 regen. The bot runs show no mana starvation (ability casts: Archer 38, Healer 46, Mage 39 per mission).
- **Sustain check (bot, 45 min cap, final data):**

| Hero | Result | Mission time | Hero deaths | Potions | Shots | Abilities |
| --- | --- | --- | --- | --- | --- | --- |
| Archer | success | 8.28 min | 52 | 4 | 691 | 38 |
| Mage | success | 10.02 min | 46 | 3 | 562 | 39 |
| Healer (new: 14 dmg) | success | 15.72 min | 83 | 4 | 1012 | 46 |
| Berserker (new: 140 HP / 21 dmg) | fail — death loop at outer camp wave 2 | 45.00 min (cap) | 371 | 2 | 126 | 270 |
| Templar | fail — stuck at outer camp wave 3 (17/18 waves in other runs) | 45.00 min (cap) | 78 | 2 | 302 | 247 |

Before the Healer change the Healer bot needed 20.98 min and 130 deaths. With 14 damage it needs 15.72 min and 83 deaths. The Berserker bot succeeded before the tuning (11.47 min, 45 deaths) with an older bot script; with the final bot script it fails deterministically (two identical runs). The cause (stat reduction vs. bot melee logic) was not isolated. **Both failures belong to melee heroes and to a bot that never dodges or blocks.** Human play was not tested, so the Berserker and Templar are **not confirmed** as solo-clearable in the final build.

---

## 5. Enemy balancing (four bandit archetypes + boss)

| Enemy | HP | Damage | Move speed | Attack interval | Defense | Flinch resist | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Bandit Swordsman | 55 | 10 | 130 | 1.4 s | 0 | 0 | Melee pressure, most common |
| Bandit Archer | 40 | 9 | 115 | 2.0 s | 0 | 0 | Ranged attack with telegraph |
| Bandit Brute | 160 | 18 | 75 | 2.2 s | 10% | 0.5 | Slow, heavy, resistant to flinch |
| Bandit Commander | 220 | 16 | 105 | 1.2 s | 15% | 0.35 | Fastest attacker, leads waves |
| Rusk, the Bandit Captain | 1800 (solo) | 24 | 88 | 1.0 s | 15% | 1.0 (poise 140) | Boss, see §7 |

- Inspected: HP, damage, movement, attack speed, ranged attacks (Archer projectile, Commander signal), special behaviour (Brute slam, Commander rally, Archer kiting). No value was changed: the bot runs show the four archetypes are beatable by ranged heroes in 8–16 min, and the boss fights last 76–410 s solo.
- Single-enemy melee duel check: Berserker (140 HP, 21 dmg, 0.42 s) kills a Swordsman (55 HP) in 3 hits (1.26 s) and survives 14 hits (19.6 s). Templar (170 HP, 18 dmg, 0.55 s + 25% defense) kills in 4 hits (2.2 s) and survives ~23 s. Bandit damage is not scaled by party size.

---

## 6. Party scaling

- `balance.json` `partySizeScaling`: 1p enemyHp 1.0 / bossHp 1.0; 2p 1.6 / 1.6; 3p 2.2 / 2.2; 4p 2.8 / 2.8; `enemyDamage` and `bossDamage` are 1.0 for all party sizes.
- Server: `spawnWave` picks `bossHp` for tier `boss` and `enemyHp × encounter.enemyHpScale` for regular enemies. Measured spawn HP (seed 4242):
  - Swordsman base 55 → 2p 176 (1.6×), 3p 242 (2.2×), 4p 308 (2.8×).
  - Rusk base 1800 → 2p 2880, 3p 3960, 4p 5040.
  - Full Mission 1 (`enemyHpScale` 2.0 in the encounter): Swordsman 110 solo → 176 / 242 / 308; Rusk scales only by `bossHp`.
- Encounter composition and enemy quantity were not changed: the encounter adds waves and enemies instead of only bigger health pools; damage stays flat, so larger parties have an easier time per player.
- Tests: `tests/phase10.test.mjs` (slice scaling 1.0/1.6/2.2/2.8 with unchanged damage; full mission enemy ×2.0×enemyHp and boss ×bossHp; boss column independent; base 1.0×) — 7/7 pass.

---


## 7. Boss testing (Rusk)

Automated (existing Phase 6/7 suites, `tests/rules.test.mjs`, `tools/balance_party.mjs --bossOnly=true`, solo bot logs):
- **All attacks**: cleaver smash, shoulder charge, ground slam, whirlwind, blazing flask — all defined in `enemies.json`, phase-locked by the validator and exercised in combat tests.
- **AOE telegraphs**: wind-up states (`windup`) with telegraph durations per attack; bot logs show the boss cycling wind-up → attack → recovery; the bot reacts to `m.boss_state["attack"]["id"]`.
- **Enraged phase**: phase 2 (`phase_2`) triggers at 50% HP; bot logs record `boss_phase` changes and phase-2 attacks. HP 1800 → phase 2 in every successful solo run.
- **Damage is fair**: single hits 24 base (Rusk); solo boss fights: Archer 76 s, Mage 96 s, Healer 277 s, Berserker 410 s (no damage scaling with party size).
- **Boss cannot get stuck**: arena is camera-locked, half-width 520; charge is bounded by the arena walls; no bot run lost the boss or stalled in the boss arena (45-min runs included).
- **Death animation**: 3.8 s death sequence, invulnerable, enemy spawns stopped, clue shown; then Mission Success overlay (solo bot runs record `overlay: success`).
- **Mission Success**: triggered correctly in Archer, Mage and Healer solo runs.
- **Party boss-only fights (server simulation, bots):**

| Party | Heroes | Rusk HP | Kill time | Result |
| --- | --- | --- | --- | --- |
| 2 | archer, berserker | 2880 | 75.8 s | boss dead |
| 3 | archer, berserker, healer | 3960 | 71.9 s | boss dead |
| 4 | archer, templar, berserker, healer | 5040 | 42.2 s | boss dead |

Evidence: `docs/evidence/phase-10-party-2p-boss.json`, `-3p-boss.json`, `-4p-boss.json`.

---

## 8. Mission testing (Mission 1, Bandit Territory)

### 8.1 Solo (headless bot, final data, 45-min cap, JSON in `docs/evidence/phase10_playthrough_<hero>.json`)
- Success: **Archer 8.28 min**, **Mage 10.02 min**, **Healer 15.72 min** — with all 4 civilians, 14/14 loot containers, 18/18 waves and Rusk dead.
- Not complete: **Berserker** (stuck at outer camp, 1/4 civilians, 4/14 loot), **Templar** (1/4 civilians, 4/14 loot, 78 deaths; earlier runs reached Rusk but did not kill him in 45 min).
- Mission time against the 15–20 minute target: the bots do not use dodge, block, potions optimally or backtracking, so their times (8–16 min) are a lower bound. Healer (15.72 min) lands inside the target; the two fastest ranged heroes are faster than the target.
- The bot is a test tool, not a player: it never blocks or dashes.

### 8.2 2–4 players (server simulation, bots)
- Full encounter `m1_bandit_territory`: **2p, 3p, 4p all fail** with `all_players_downed` at 75–93 s, wave 7 of 18 (`outer_camp_3`, 6 enemies). Progress before the wipe: 6 waves cleared, 1–2 civilians rescued, 4–14 containers opened. The party bots stay in a tight group in the outer camp and take the 6-enemy wave without kiting, and revives are instant and unlimited while any teammate stands.
- Boss-only: all pass (see §7).
- This is a **risk item for human play**: if the outer camp wave 3 wipes a 2–4 player party with the 1.6/2.2/2.8 HP scaling, human testers will find it. It is not confirmed as a game bug (solo ranged bots clear the same waves).
- Evidence: `docs/evidence/phase-10-party-{2,3,4}p.json`.

### 8.3 Civilians, loot, flow
- Civilians: 4 per mission (Captured Woodcutter, Cook, Scout, +1), rope HP 24, `[F]` rescue; confirmed in bot logs (`civiliansRescued` 4/4 on success).
- Loot: 14 containers; confirmed 14/14 opened on success runs.
- Return stairs added to the camp (x 5800) and cave (x 10200) so missed objectives can be reached after the decks.
- 12 sections, 18 waves, boss checkpoint after the cave. 6 stairs total (`stairs: 6` in the browser state).

---

## 9. Multiplayer testing

### 9.1 Automated
- Server: `npm test` → **91/91** tests pass (build + protocol, validation, simulation, rooms, lobby, profile).
- Stress: `npm run test:stress` → **2/2** pass (24 players / 6 rooms; disconnect, reconnect, host loss and migration).
- Client ↔ server integration: `tools/test_mp_client.gd` against the local server (port 3100, `ws://127.0.0.1:3100/ws`) → **30 passed, 0 failed**. Covers party creation, room code join, character selection, ready states, mission launch, movement, combat events, revives, potions, loot, disconnect/reconnect, mission completion, Next Mission and mission failure.

### 9.2 Not verified
- Hosted online play was checked with two players in the browser on the Fly.io link (§10). Not checked: 3–4 players, a full 4-wave clear to Mission Complete, a normal home-network test, and the static sites connected with `?ws=` (§9.3).
- Human 2–4 player sessions were not run; party results are bot simulations only.
- The online room still runs the short slice `m1_forest_road_slice` (2600 px, 4 waves, 9 spawns, no boss), not the full Mission 1. `client/src/mission/mp_mission.gd` has no boss bar or cinematic. Not changed in Phase 10 (would be a rewrite).

### 9.3 Why the static sites have no online mode
The production site and GitHub Pages are static hosting (HTML + wasm + pck). Online play needs the Node.js 24 server with WebSocket (`wss://`). The static sites stay files-only. Online play is hosted on a separate Fly.io app (`yes-your-grace-coop`) that serves both the game page at `/` and `/ws` over WSS (§12.1); the game page connects to `/ws` on its own origin, so players need only the one link. PostgreSQL is still **not** set up: profiles are a JSON file on the Fly volume.

---

## 10. Browser compatibility results

| Browser | Result |
| --- | --- |
| Chromium (Chrome/15x, Windows 10 x64, Cloud browser via Playwright, 8 cores, WebGL 2 on ANGLE / Intel UHD virtual adapter) | **Tested** on the hosted production build, see below |
| Firefox (desktop) | **Not tested** — not installed here |
| Microsoft Edge | **Not tested** — not installed here; same Chromium engine as tested |
| Safari (macOS / iOS) | **Not tested** — not installed here; same Chromium engine as tested |

Hosted production build checks (`https://realmbreakers-1c4qyq.freebuff.site/`, final deploy `p10prod-20261222-0832`, `published: true`):
- **Loading**: reload → ready in 2.86 s; `index.js` 103 ms (zstd), `index.wasm` 748 ms / 9.2 MB transfer (zstd 3.3:1 from 32.0 MB), `index.pck` 5.56 MB (from a 5,557,708-byte payload); secure context `true`; service worker registered. `GET /healthz` → `{"ok":true,"service":"realmbreakers-site","release":"1.0.0"}`.
- **Version**: 1.0.0, phase 10.
- **Menu**: real click on ENTER THE HALL → main menu, menu music playing, audio unlocked (1 gesture).
- **Input / movement**: PLAY SOLO → Archer card → START (enabled) → briefing → BEGIN → story card dismissed → gameplay. Hold `D` 1.8 s → camera moved 265 px; hold `D` 2.0 s → camera moved 406 px (≈ 203 px/s run speed), section changed `mission_intro` → `forest_trail`; two mouse clicks → `lastSfx: bow_shot`.
- **Pause**: Escape → paused `true`; Escape again → paused `false`.
- **Audio (state only)**: menu → `menu` playing; mission → `explore` playing + `forest` ambience playing; `missing: []`; SFX log: `ui_move`, `ui_confirm`, `bow_shot`. **Sound was not heard** (no audio output in this environment).
- **Fullscreen**: F11 → `display.fullscreen: true`, `document.fullscreenElement` set; F11 again → left fullscreen; `fullscreenToggles: 2`. (Checked on the preview build of the same export.)
- **Rendering**: screenshots at 1280×720 of loading, menu, mission, arena, pause (`docs/evidence/phase-10-*.png`). HUD objective, potions `x3/3`, toast, 6 stairs.
- **Combat Arena** (preview build): opens, `combat` music playing, hints shown, 14 fps.
- **Networking**: hosted site serves static files only; the cloudflare RUM beacon and `/healthz` respond. Online multiplayer not tested here.
- **Reconnection**: multiplayer reconnect is covered by the local client↔server test (`tools/test_mp_client.gd`), not by the hosted build.
- **Console**: after the favicon fix, all requests return 200/204. Remaining console lines are GPU "ReadPixels" warnings caused by the screenshot tool.
- **Window sizes**: 1280×720, 960×540, 640×360 in Phase 10; 1024×768, 1600×500, 600×800 were verified in Phase 9.

GitHub Pages copy (`https://domino1155.github.io/yes-your-grace/`): the same build (index 5,455 bytes, pck 5,557,708 bytes, wasm 32,012,415 bytes as `application/wasm`) was loaded in Chromium after deploy: version 1.0.0, phase 10, secure context, ENTER → menu with music, solo Archer mission starts, hold `D` 1.8 s → camera moved 282 px, shots fired (`bow_shot`), 12 fps on the same virtual adapter.

Fly.io single-app deployment (`https://yes-your-grace-coop.fly.dev/`, app `yes-your-grace-coop`, one `shared-cpu-1x` 512 MB Machine `4d891d2dea93e8` in `iad`, volume `coop_data` 1 GB, deployed 2026-12-22 with `fly deploy --ha=false --remote-only`):
- **curl**: `/healthz` 200; `/` 200 (5,455 bytes, `text/html`); `index.js` 200 (282,807 bytes); `index.wasm` 200 (32,012,415 bytes, `application/wasm`); `index.pck` 200; `/?room=ABC123` 200. SHA-256 of `index.html`, `index.js`, `index.wasm`, `index.pck` matches the local `client/build/web` build (`2d64623c…`, `c430d0e8…`, `ff9a6dd1…`, `1f7fc6f4…`).
- **Browser (Chromium, two separate browser contexts = two players, both on the hosted link)**: page loads (version 1.0.0, phase 10) → ENTER → MULTIPLAYER → CREATE PARTY → lobby shows room code `HDT7UA`, invite link `https://yes-your-grace-coop.fly.dev/?room=HDT7UA`, "ONLINE - PING 123 MS - SERVER AUTHORITATIVE", host `HERO5399` (Archer). The second context opens the invite link → ENTER → joins the same lobby automatically as `HERO4926` (Templar); the host lobby then shows 2 / 4 players. Both press READY UP; the host presses START MISSION → both clients switch to `mp_mission` within 1.4 s. Both show "BANDIT TERRITORY — WAVES 0/4" with both players (Archer 90/90 HP, Templar 170/170 HP) at the same positions. The guest holds `D` for 1.2 s → its x changes 142 → 402 and the host shows the same new position. No console errors.
- **Server log**: `Room created` (`HDT7UA`), `Player joined room`, `Mission started`, then `Player disconnected` on close.
- **Not tested on the hosted link**: 3–4 players, a full 4-wave clear to Mission Complete, play from a normal home network (both clients ran in the Cloud browser), Firefox / Edge / Safari, and the static copies connected with `?ws=`.

Full data: [phase-10-browser-results.json](evidence/phase-10-browser-results.json).

---

## 11. Performance results (measured, hosted build, Chromium, virtual Intel UHD)

> Follow-up 2026-12-23: the frame-rate pass and the new numbers (low-resolution render as default, HUD cache, co-op backdrop strips) are in §12.6. The table below is the original Phase 10 baseline.

| Scene | 1280×720 | 960×540 | 640×360 | Physics |
| --- | --- | --- | --- | --- |
| Main menu | 60 fps | — | — | 60 Hz |
| Mission 1 (solo, archer) | **13 fps** | 19 fps | 28 fps | 61 Hz |
| Combat Arena | 14 fps | — | — | 62 Hz |

- Loading: ready in 2.86 s after reload; wasm 9.2 MB compressed / 748 ms.
- Memory (JS heap, `performance.memory`): menu 21–24 MB; mission 47–51 MB; arena 77 MB; up to 91–145 MB after a reload in the same tab.
- Network (solo): no network traffic during play. Online protocol: authoritative server simulation at 30 Hz, snapshots sent at 20 Hz (`server/src/net/ConnectionHub.ts`); the stress test with 24 players and 6 rooms passes. Per-client bandwidth was **not** measured.
- **Diagnosis**: the frame rate follows pixel count (13 → 19 → 28 fps as the window shrinks 4×), while the simulation stays at 60 Hz. The cost is pixel fill in WebGL 2D (5 full-screen layers: sky, far, mid, section strip, foreground) on the Cloud browser's virtualised Intel UHD adapter. The menu (one static layer) holds 60 fps at 1280×720.
- **What was done about it**: nothing was changed. The drawing code already culls world objects and strips to the camera range and uses baked textures; no single code hot spot was found, and the likely cause (weak virtual GPU) cannot be fixed in game code without a visible change (for example a low-resolution render mode). Not measured on real consumer GPU hardware.
- **Recommendation for release**: check the frame rate on a real GPU first. If low-end machines are a target, the cheapest next step is an optional "low resolution render" setting.

---

## 12. Deployment, hosting and known limits

### 12.1 What is deployed
- **Fly.io single app (game page + co-op server, online play):** `https://yes-your-grace-coop.fly.dev/` — app `yes-your-grace-coop`, region `iad`, one Machine `4d891d2dea93e8` (`shared-cpu-1x`, 512 MB), volume `coop_data` (1 GB) mounted at `/data` for `PROFILE_STORE=/data/profiles.json`, `min_machines_running = 1`, `auto_stop_machines = "off"`, `force_https = true`, health check `GET /healthz` every 30 s. Image built remotely from the project root (`Dockerfile` multi-stage `node:24-slim`, `.dockerignore`, `fly.toml`). `[env]`: `POC_STATIC_DIR=/app/client/build/web` (server serves the game page at `/`), `DATA_DIR=/app/shared/data`, `ALLOWED_ORIGINS` = `https://yes-your-grace-coop.fly.dev,https://domino1155.github.io,https://realmbreakers-1c4qyq.freebuff.site,https://realmbreakers-1c4qyq-preview.freebuff.site`. Same-origin WebSocket `/ws` (protocol `realmbreakers.v2`). Deployed 2026-12-22; `fly deploy --ha=false --remote-only`, `fly scale count 1`. The Fly.io free plan needs a payment card.
- **GitHub Pages (primary page):** `https://domino1155.github.io/yes-your-grace/` — built by `.github/workflows/deploy-pages.yml` from the hosted build; HTTPS enforced. Repository: `https://github.com/Domino1155/yes-your-grace`. Last deploy: workflow run `51011213055` (`workflow_dispatch`), completed `2026-12-22T08:30:51Z`, same 1.0.0 build. Release `v1.0.0` has the complete project archive (`yes-your-grace-1.0.0-complete.zip`, 63,356,211 bytes).
- **Static site** (Worker hosting, HTTPS): `https://realmbreakers-1c4qyq.freebuff.site/` — environment `production`, `published: true`, deployed `2026-12-22T08:29:57Z` (request `p10prod-20261222-0832`; same 1.0.0 build as `p10prod-20261222-0521`); publish request `p10pub-20261222-0516`. Preview environment `https://realmbreakers-1c4qyq-preview.freebuff.site/`: `published: true`, deployed `2026-12-22T08:29:45Z` (request `p10prev-20261222-0832`).
- Files: `index.html` (5.4 KB), `index.js` (283 KB), `index.wasm` split into 2 chunks (32.0 MB), `index.pck` (5.56 MB), load image, audio worklets. `deploy.json` + `site/public/` built by `node site/build_site.mjs`.
- **Health/monitoring**: `GET /healthz` returns JSON with `ok`, `service`, `release`, `serverTime` (Worker hosting) and the Node server's health JSON on Fly.io; Worker errors are caught, logged with `console.error` and returned as JSON 500; Cloudflare Web Analytics beacon is active on the static site. Fly.io HTTP check polls `/healthz` every 30 s.
- **HTTPS**: automatic on all three hosts. **WSS**: `wss://yes-your-grace-coop.fly.dev/ws` (the Fly.io page uses it automatically; the static copies can use it with `?ws=wss://yes-your-grace-coop.fly.dev/ws`).

### 12.2 Hosting requirements for online play (now deployed on Fly.io)
| Item | Requirement |
| --- | --- |
| Multiplayer backend | Node.js 24 host (long-running process or container) with outbound WebSocket. **Implemented:** Fly.io app `yes-your-grace-coop` (see §12.1), built from `Dockerfile`. Manual: `cd server && npm ci && npm run build`, start: `node dist/server/src/index.js`. |
| Environment | Set in `fly.toml` `[env]`: `HOST`, `PORT` (8080), `ALLOWED_ORIGINS`, `POC_STATIC_DIR`, `DATA_DIR`, `PROFILE_STORE=/data/profiles.json`, `LOG_LEVEL=info`. TLS is terminated by Fly.io; the client uses `wss://<host>/ws`. |
| Database | Not set up. The server stores profiles in a JSON file on the Fly.io volume (`PROFILE_STORE`); the roadmap target PostgreSQL is not implemented or deployed. |
| Client switch | Not needed on the Fly.io page: the web client connects to `/ws` on its own origin when `?ws=` is absent, and the invite link is `origin + pathname + '?room=CODE'`. Other copies connect with `?ws=wss://yes-your-grace-coop.fly.dev/ws`. |
| Error logging / monitoring | Node server: `LOG_LEVEL=info` logs (`fly logs`) + `/healthz` health check; host log drain optional. |

The backend section is also in `README.md` (server commands and Fly.io steps) and `docs/PHASE_5_REPORT.md` (protocol).

### 12.3 Known bugs
1. **Berserker and Templar solo bot runs fail** in the outer camp (bot only; cause not isolated; human play not tested). Closes with a human play-test.
2. **Party bots (2–4p) wipe at outer camp wave 3** in the full-encounter simulation; could be a real difficulty spike for human groups at 1.6/2.2/2.8 HP scaling. Needs a human group test.
3. **Low frame rate on weak/virtual GPUs** (13 fps at 1280×720 in the Cloud browser). See §11.
4. **Online mode uses the short slice, not Mission 1** (§9.2); no boss bar or cinematic in `mp_mission.gd`. This also applies to the hosted Fly.io rooms.
5. **`/favicon.ico` 404** in builds exported before this phase (fixed by the inline favicon in `export_presets.cfg`).
6. Solo play has no defeat state: the hero revives (by design since Phase 1; unchanged).
7. Bots report `ERROR: Invalid color name: <null>` on Enrage — fixed in the final build (buff colour fallback), covered by `tools/test_combat.gd` (885/0).

### 12.4 Remaining limitations
- Audio: synthesised chiptune; not heard during QA (state checks only).
- Browser matrix: only Chromium tested; Firefox, Edge, Safari unknown.
- Online play is hosted on one Fly.io Machine (`https://yes-your-grace-coop.fly.dev/`) and runs the short 4-wave slice only; 3–4 players, a full 4-wave clear to Mission Complete and a home-network test on the hosted page were not run. No PostgreSQL (JSON profile file on the Fly.io volume).
- No human play-test with 2, 3 or 4 players; all multiplayer play evidence is automated (server simulation + local client↔server test) plus the two-player browser check on the Fly.io link.
- Mission duration for humans is not measured; bot times are 8–16 min.
- Frame rate measured only on a virtualised Intel UHD adapter.

### 12.5 Addendum — 2026-12-23 (post-Phase-10 builds)

- **Online co-op now runs the full Mission 1** (`m1_bandit_territory`: 12 sections, 18 waves, 4 civilians, 14 containers, boss Rusk, arrival and defeat videos, MISSION COMPLETE / MISSION FAILED). This replaces §12.3 item 4 and the "short 4-wave slice" sentence in §12.4. Evidence: `docs/evidence/coop-full-mission-2p-ws-fly-quiet-dec22.json` (2-player Archer + Healer bot over WebSocket on the Fly.io server: 18/18 waves, 4/4 civilians, 14/14 containers, boss dead, 494 s, zero sync mismatches).
- **Solo Mission 1 on the hosted build (Chromium, cloud browser, Intel UHD adapter):** full Archer run from BEGIN to MISSION SUCCESS in 6:04 — 12 sections, 18/18 waves, 4/4 civilians, 14/14 containers, boss arrival video (skipped), boss fight, phase 2, boss defeat video (skipped), Mission Success. 10 downs, all auto-revived (solo revives by design). Frame rate 10–16 fps; no script errors in the console (only WebGL "GPU stall due to ReadPixels" warnings).
- **Co-op on the hosted Fly.io build (two Chromium windows, Archer + Healer):** party create, invite-link join, lobby hero pick, READY, START, shared intro cutscene, synced waves, enemies and HP on both clients, and MISSION FAILED (`all_players_downed`) on both clients. Not reached in the browser: the co-op boss arrival video, boss defeat video and MISSION COMPLETE screen (server bot runs only).
- **Fixed: co-op page reload on the result screen left the player stuck** (found in the 2026-12-23 browser check). A reload in the results state landed on MULTIPLAYER with the old session still in the room; CREATE PARTY and JOIN PARTY then stayed at "CREATING PARTY..." / "JOINING ROOM..." because the server answered `already_in_room` and the client ignored it. Fix: `app.gd` routes a resumed results room to the result screen (`mp_mission` reads `Net.last_result`), and `multiplayer_menu.gd` leaves a stale party and repeats the action once when the server answers `already_in_room`. Verified in Chromium on the Fly.io build: a reload on MISSION FAILED returns to the result screen (RETRY MISSION / MENU); MENU, then MULTIPLAYER, then CREATE PARTY opens a new party.
- **Art:** the kneeling Rusk panel (`art_src/cutscenes/panels/rusk_kneel.jpg`) was redrawn — the throne behind him has only weapons (swords, a double axe, spears, a round shield with a crown emblem) and there is one kneeling Rusk; the boss defeat video was rebuilt (32.5 s, 488 frames). The main menu footer shows the build version ("V1.0.0").
- **Still open from §12.3:** item 1 (Berserker and Templar solo bots fail in the outer camp), item 2 (party bot sims wipe at outer camp wave 3; a 2-player Archer + Healer bot run clears the mission), item 3 (frame rate 10–19 fps solo and about 4 fps per page with two pages open in the cloud Chromium on the Intel UHD adapter), item 6 (solo has no defeat state except ABANDON MISSION).
- **Rule difference (replaced by §12.8):** solo used to win when the boss died (civilians optional), while co-op needed all waves cleared and all 4 civilians rescued. Since §12.8 both modes use one rule: every wave cleared (boss defeated) and all 4 civilians rescued.

### 12.6 Addendum — 2026-12-23 (frame rate pass and quality options)

**Where the time went** (Cloud Chromium, 1280×720 window, virtual Intel UHD adapter; measured with the browser `perf` state — fps, draw calls, primitives, process and physics ms, publish ms — and by hiding parts of the scene one at a time):
- Solo Mission 1 at 640×360: 22.5–23.5 fps, 65 draw calls, 1800 primitives. Hiding the HUD canvas: 30.4–32.4 fps, 16 draw calls, 172 primitives. The HUD canvas was redrawn only once in 2 s, so the cost was the GPU replaying the HUD draw list every frame at window × 2 resolution (canvas_items mode = 2560×1440). Hiding the world: 27.8–30.5 fps. Hiding both: 50–52.5 fps.
- Online co-op (2 players, full Mission 1) at 640×360: 28.8–29.5 fps, 124 draw calls, 1348–1444 primitives. After the HUD cache: 34 fps, 112 draw calls. Hiding the world node: 12 draw calls, 43 fps — about 100 draw calls came from the static 14800-px forest backdrop (~150 `draw_rect` / `draw_polygon` / `draw_line` calls per frame); the rest was HUD, actors and overlays. Input was published every frame (60 Hz, about 12 KB each).

**What changed:**

| File | Change |
| --- | --- |
| `client/src/autoload/settings.gd` | `low_res_render` now defaults to ON (640×360 viewport stretched to the window; OFF returns to canvas_items at window × 2); new saved quality values `particles` (FULL / LOW / OFF), `screen_shake` (ON / OFF), `fps_counter` (OFF / ON); `particle_count(count)` returns full, half (at least 1) or 0. |
| `client/src/ui/settings_menu.gd` | New QUALITY page (LOW-RES RENDER, PARTICLES, SCREEN SHAKE, FPS COUNTER) opened from QUALITY on the settings main page (main menu, pause menu and HUD overlay); BACK / ESC returns to the main page. |
| `client/src/core/ui_kit.gd` | `draw_fps()`: "NN FPS" bottom-right in the solo and online HUD, only when FPS COUNTER is ON. |
| `client/src/arena/arena_hud.gd`, `client/src/mission/mp_mission.gd` | HUD drawn into an off-screen 640×360 SubViewport shown as one texture quad; redrawn at most 20 times per second and only when the visible HUD state (text, bars, cooldowns, prompts) changes. Buttons stay in the main layer; input is unchanged. |
| `client/src/mission/mp_world.gd`, `client/src/mission/mp_backdrop.gd` (new) | Co-op backdrop (sky, moon, ridge, pines, mist, road, ruts, fence, tents, campfires, end gate) built once as coloured triangles per 512-px strip; each visible strip is one `canvas_item_add_triangle_array` draw call. Shapes, colours and paint order match the old drawing code. |
| `client/src/mission/terrain_view.gd` | Terrain pieces culled to the camera view in co-op. |
| `client/src/app.gd` | Online input publish interval 60 Hz → 10 Hz (`PUBLISH_INTERVAL`). |
| `client/src/gameplay/camera_rig.gd`, `mission.gd`, `arena.gd`, `mp_mission.gd` | Screen shake on hero damage (0.25, 0.4 on a crit), hero downed (0.75) and boss death (0.8); capped at (5, 4) px; off when SCREEN SHAKE is OFF. |
| `client/src/arena/arena_fx.gd`, `client/src/mission/mp_fx.gd` | Hit sparks and burst effects use `Settings.particle_count()` (LOW = half, OFF = none). |

**Measured after (same cloud browser, 1280×720 window, default quality):**

| Scene | Before (1280×720 canvas_items, Phase 10) | Before (640×360, start of this pass) | After |
| --- | --- | --- | --- |
| Solo Mission 1 at spawn (Archer) | 13 fps, 65 draw calls | 22.5–23.5 fps, 65 draw calls | **36 fps**, 25 draw calls, 314 primitives, process 3.5–6.7 ms |
| Co-op 2 players at spawn (Archer + Templar bot) | — | 28.8–29.5 fps, 124 draw calls | **42–44 fps**, 20 draw calls, 881 primitives, process 3.3–4.2 ms, publish 1.2 ms / 12 KB |
| Co-op walking to the first camp (log, enemies spawning) | — | — | 33–44 fps, 17–38 draw calls |

- Online input publish: 60 Hz → 10 Hz (1.2 ms per publish).
- Not measured: real GPU hardware, Firefox / Edge / Safari, 3–4 player co-op in the browser.

**Checked in the browser on the final build** (Chromium, local server, 1280×720):
- Settings → QUALITY: page opens; LOW-RES RENDER ON/OFF switches `renderSize` 640×360 ↔ 2560×1440 and content scale mode 2 ↔ 1; PARTICLES cycles FULL → LOW → OFF → FULL; SCREEN SHAKE ON/OFF; FPS COUNTER OFF/ON. Values saved and still set after a page reload.
- FPS counter: shows "33 FPS" then "34 FPS" in the bottom-right corner of Mission 1 with FPS COUNTER ON; hidden when OFF.
- Screen shake: teleported the Archer to x 1265 next to the first bandits → 10 hits taken including the down; camera `shakeHits` went 0 → 11 (one per hit plus the down).
- Particles: `Settings.particle_count(12)` → 12 (FULL), 6 (LOW), 0 (OFF); `particle_count(1)` → 1 (LOW).
- Console: no error or warning lines during reload, main menu, solo mission start, quality toggles and a two-player co-op mission start.
- Visual checks: solo HUD through the cache is identical to the old HUD; the pause overlay draws above it; the Volley cooldown display updates; the co-op HUD with two players, tabs, mission panel and buttons draws correctly; the new triangle-strip co-op backdrop matches the old drawing at spawn and after walking over the first strip boundary (screenshots in `shots/`: `final_build_solo.png`, `final_solo_fps_on.png`, `final_quality_particles_low.png`, `coop_backdrop_new.png`, `coop_backdrop_walk.png`, `final_build_coop.png`).
- Checks: Web export exit 0 with no script errors; `node --test tests/data.test.mjs` 8/8 pass.

### 12.7 Addendum — 2026-12-23 (optional tutorial)

- **What it is:** an optional guided tutorial, separate from Mission 1 and from the Combat Arena. The main menu has a new **TUTORIAL** entry between PLAY SOLO and COMBAT ARENA (six buttons now). It opens the hero select in `tutorial` mode ("TUTORIAL - PICK YOUR HERO", button "START TUTORIAL") and starts the Combat Arena screen with payload `mode: "tutorial"`. Nothing in solo, arena or online play depends on it, and it can be skipped at any time.
- **Steps (7, data-driven from `shared/data/training.json` → `tutorial`):** MOVE (walk 100 px), JUMP, ATTACK (hit a training dummy), ABILITY (arm with the ability key, cast with the attack key), BLOCK (hold the block input for 0.5 s), DASH, PEDESTAL (take a pedestal buff). Each step has `id`, `goal`, `title`, `text`, optional `amount` / `seconds`; `{action}` placeholders in `text` are filled with the live key bindings (for example `{jump}` → SPACE).
- **In play:** a guide card top-centre shows "TUTORIAL n/7 - TITLE", the step text and a green DONE mark when the goal is met; the next step starts after `stepDoneSeconds` (0.9 s). The HUD top title is "TUTORIAL - TRAINING GROUNDS". A **SKIP TUTORIAL** button under SETTINGS (real button, no keyboard focus, x 542–634) ends the run at once. The pause menu reads RESTART TUTORIAL / LEAVE TUTORIAL. On the last step or after SKIP the arena freezes (hero input off, pause closed) and an end panel shows "TUTORIAL COMPLETE" or "TUTORIAL SKIPPED" with **PLAY MISSION 1** (hero select, solo mode, focused first), **REPLAY TUTORIAL** (fresh arena, step 1) and **RETURN TO MENU** (main menu).
- **Files:** `shared/data/training.json` (`tutorial` block; synced to `client/data/training.json`), `server/src/data/schemas.ts` (training schema), `client/src/ui/main_menu.gd`, `client/src/ui/character_select.gd`, `client/src/arena/arena.gd` (tutorial state, goal checks in the `control_*` paths, HUD helpers, `hud_tutorial_state()`), `client/src/arena/arena_hud.gd` (guide card, skip button, end panel, signature/debug state, empty `hud_title()` fallback), `tests/data.test.mjs`, `tools/test_menu.gd` (now six buttons), `tools/test_tutorial.gd` (new).
- **Not changed for other modes:** a plain arena (`heroId` only) and the solo / online missions have no tutorial state, no card and no buttons; `hud_title()` returning empty falls back to the old HUD labels (checked in `test_tutorial.gd` and `test_actions.gd`).
- **Checks:**
  - `cd server && npm test` — 97 / 97 passed (1 new tutorial data test: 7 unique steps, goal order, every `{action}` placeholder is a real input action, move distance and block hold time usable, arena has dummies and pedestals).
  - `tools/test_menu.gd` — 46 passed, 0 failed (TUTORIAL button, six navigations, TUTORIAL → `character_select` with `mode: "tutorial"`).
  - `tools/test_tutorial.gd` (new, headless) — 133 passed, 0 failed: training.json tutorial block; menu → hero select → `combat_arena` payload in tutorial mode; all seven steps completed with the real `control_move` / `control_jump` / `control_primary` / `control_toggle_ability` / `control_block` / `control_dash` / `control_interact` paths against the Archer; complete end panel, focus on PLAY MISSION 1, frozen simulation, pause refused, PLAY MISSION 1 → solo hero select, REPLAY TUTORIAL → step 1, SKIP TUTORIAL → skipped panel, RETURN TO MENU → main menu; plain arena has no tutorial UI and keeps ARENA FLOOR 1 / COMBAT ARENA / RESET ARENA / RETURN TO MENU.
  - Web export (Godot 4.8, release) — exit 0; local server (`port 3000`) served the new build.
  - **Browser (Chromium, local build, final layout, real clicks and keys through the test input queue):** main menu shows TUTORIAL between PLAY SOLO and COMBAT ARENA; TUTORIAL → hero select "TUTORIAL - PICK YOUR HERO" → ARCHER → "START TUTORIAL" → tutorial step 1/7 with the guide card and SKIP TUTORIAL. Completed all seven steps with real input in two full runs: held D to walk (x 96 → 505 / 515), SPACE to jump, aimed at the sparring dummy and left-clicked to hit it (13 damage, hits 1), R + click cast Volley, held block, SHIFT dashed 110 px left (to x 271 next to the pedestal at 270; second run to x 405 next to the pedestal at 370), F took the buff → "TUTORIAL COMPLETE" panel with PLAY MISSION 1 focused and the skip button hidden. Real clicks on SKIP TUTORIAL → "TUTORIAL SKIPPED" end panel; REPLAY TUTORIAL → step 1 with the skip button visible again; PLAY MISSION 1 → hero select in solo mode; ESC opens the pause menu with RESUME focused and labels RESTART TUTORIAL / LEAVE TUTORIAL, ESC resumes; RETURN TO MENU on the skipped panel → main menu. No script errors were seen; screenshots: `shots/tutorial_01_menu.png`, `tutorial_02_select.png`, `tutorial_03_selected.png`, `tutorial_04_start.png`, `tutorial_05_complete.png`, `tutorial_06_skipped.png`, `tutorial_07_pause.png`.
  - Layout fixes made after the first browser pass and re-checked in the browser and the headless test: SKIP TUTORIAL is 92 px wide at x 542 (right edge 634, same as MENU) so its label is not clipped; the guide card is 300 px wide (x 238–538); the end panel is 360 px wide (x 140–500) so "TUTORIAL COMPLETE" has side margins. The earlier 1.0.0 line "test_menu.gd 40 passed" is now 46 and "npm test 91/91" is now 97/97 on today's tree.
  - **Known stale tests (not touched):** `tools/test_actions.gd` and `tools/test_phase9.gd` call `mission._begin_mission()` without `cutsceneDone: true`; Mission 1 now starts with the story cutscene, so `_begin_mission()` navigates to the `cutscene` screen instead of starting. This is the same on the previous `main` and is unrelated to the tutorial. With `cutsceneDone: true` added to the payload, `tools/test_actions.gd` passes 154 / 154 with this tutorial build, so the mission controls and the shared `arena_hud.gd` are intact. Not re-run: the other older GDScript suites. **Fixed later on 2026-12-23:** all four stale suites now pass — `test_phase6.gd` 523 / 0, `test_actions.gd` 154 / 0, `test_phase9.gd` 572 / 0, `test_phase7.gd` 428 / 0 (see README, "Stale Headless Test Suites Repaired (2026-12-23)").

### 12.8 Addendum — 2026-12-23 (co-op safety nets and one win rule)

- **One win rule (solo and co-op):** a mission is won when every wave is cleared (the boss is defeated) and all 4 civilians are rescued. Solo used to win as soon as the boss died; now solo also waits for the 4 civilians (after the boss falls with civilians left, the HUD objective reads `RESCUE THE REMAINING CIVILIANS` and one toast says `RESCUE THE REMAINING CIVILIANS TO WIN`). Co-op already used this rule (`all_waves_cleared_and_civilians_rescued`). This replaces the "Rule difference" bullet in §12.5.
- **Checkpoints (co-op):** the party checkpoint is saved when the party first enters a new section (the furthest connected player reaches the section start). It stores progress from before that section: earlier waves stay cleared, rescued civilians stay rescued, opened containers stay open, per-player potions, pickups and future unlocks are kept, and elapsed time and stats carry over. The current section replays. A wipe restarts the party at the current section, not at the mission start, also after 10 or more minutes of play.

  | Section | Restart x (heroes spaced 46 px) | Wipes at this checkpoint | Next retry |
  | --- | --- | --- | --- |
  | mission_intro (section 0, the start) | hero spawn (96, 142, ...) | 0 → 1 | normal |
  | any later section (for example Forest Trail, section 1, x0 760) | section.x0 + 48 (808, 854, ...) | 1 → 2 | normal |
  | same section after 2 wipes | section.x0 + 48 | 2 | soft: enemy HP ×0.8 (140.8 instead of 176 for a swordsman, 102.4 instead of 128 for an archer; all enemies, including the boss) and +1 potion per hero at spawn (cap 3) |

- **Soft retry:** per checkpoint. After 2 wipes at the same checkpoint, the next retry starts with enemy HP at 80% and +1 potion per hero (up to 3). The help stays for the whole attempt; reaching a new section saves a fresh checkpoint with 0 wipes and normal enemies. A failed `mission.result` describes the next retry in `checkpoint` (`wipes` includes the wipe that just happened; `soften: 1`, `enemyHpPercent: 80`, `bonusPotions: 1` once 2 wipes are reached). A third wipe stays soft.
- **Fresh runs:** lobby start, retry after a success and Replay start a fresh run with no checkpoint.
- **On screen (co-op):** the mission panel has 4 lines: mission name, waves and civilians, the win rule or the green `SOFT HELP: ENEMY HEALTH 80%  +1 POTION` during soft help, and `CHECKPOINT: <SECTION>`. Toasts: `CHECKPOINT - <SECTION>` on arrival, `RESTARTED AT CHECKPOINT - <SECTION>` and `SOFT RETRY HELP: ENEMY HEALTH 80%  +1 POTION` on retry. The MISSION FAILED overlay reads `RETRY RESTARTS AT SECTION n: <NAME>` and either `SOFT RETRY: ENEMY HEALTH 80% AND +1 POTION` or `WIPES AT THIS CHECKPOINT: n  -  TWO WIPES GIVE SOFT RETRY HELP`. The solo mission briefing, story card and HUD objective strip state the one win rule.
- **Protocol:** `CheckpointInfoV2` (`sectionIndex`, `sectionId`, `sectionName`, `wipes`, `soften`, `enemyHpPercent`, `bonusPotions`) in `shared/protocol/v2.ts`; optional `checkpoint` on `mission.start` (only when restarting from a checkpoint), `mission.checkpoint` in every snapshot (null before a mission starts) and `checkpoint` on a failed `mission.result` (the next retry). Validated by `checkpointIssues()`.
- **Files:** `server/src/sim/mission.ts` (checkpoint state, `SOFTEN_AFTER_WIPES` 2, `SOFTEN_ENEMY_HP_SCALE` 0.8, `SOFTEN_BONUS_POTIONS` 1, `CHECKPOINT_SPAWN_OFFSET` 48, `updateSectionCheckpoint`, `applyCheckpoint`, `checkpointForRetry`, `checkpointInfo`, enemy HP scale in `spawnWave`), `server/src/sim/civilians.ts` (`restoreRescued`), `server/src/lobby/RoomManager.ts` (`Room.checkpoint`, retry builds the checkpoint after a failed result, fresh runs clear it), `shared/protocol/v2.ts`, `client/src/mission/mp_mission.gd`, `client/src/mission/mission.gd` (`_win_condition_met()`), `tests/sim.test.mjs`, `tests/multiplayer.test.mjs`, `tests/protocol-v2.test.mjs`, `tools/test_phase6.gd`.
- **Checks:**
  - `cd server && npm test` — 100 / 100 passed (3 new tests: checkpoint restore, progress and the win rule; two-wipe softening, +1 potion, 80% enemy HP, third wipe stays soft, new section resets wipes; co-op wipe → retry at outer camp x 5048 / 5094, wipes 1 → 2 → soft, potions 1 → 2, 80% enemy HP, success then replay starts fresh with no checkpoint).
  - Solo win rule, headless Godot check (temporary script, not in the repo): 20 passed, 0 failed — boss dead with 0/4 and 3/4 civilians shows no success; the last civilian rescue triggers success; 4/4 before the boss dies shows success after the defeat cutscene.
  - `tools/test_menu.gd` — 46 passed, 0 failed.
  - Web export (Godot 4.8, release) — exit 0; local server on port 3000 served the new build.
  - **Browser (Chromium, local build, two players Archer + Templar through the test input queue):** party FF7VMQ, shared intro cutscene skipped → both clients in the mission at x 96 / 142, checkpoint `mission_intro` (section 0, wipes 0). Both walked to Forest Trail (jumping the log) → checkpoint `forest_trail` (section 1). Both were downed by the bandits → MISSION FAILED overlay: `RETRY RESTARTS AT SECTION 2: FOREST TRAIL`, `WIPES AT THIS CHECKPOINT: 1 - TWO WIPES GIVE SOFT RETRY HELP`; `mission.result.checkpoint` wipes 1, soften 0. RETRY MISSION → both respawned at x 808 / 854 (Forest Trail 760 + 48, spaced 46), toast `RESTARTED AT CHECKPOINT - FOREST TRAIL`, HUD `CHECKPOINT: FOREST TRAIL`. Second wipe → overlay: `SOFT RETRY: ENEMY HEALTH 80% AND +1 POTION`; `mission.result.checkpoint` wipes 2, soften 1, enemyHpPercent 80, bonusPotions 1. RETRY MISSION → both at x 808 / 854, toast `SOFT RETRY HELP: ENEMY HEALTH 80%  +1 POTION`, HUD green line `SOFT HELP: ENEMY HEALTH 80%  +1 POTION` and `CHECKPOINT: FOREST TRAIL`; spawned enemies max HP 140.8 (was 176) and 102.4 (was 128) = 80%; potions 3 / 3 (the +1 is capped at 3; the +1 case from 1 to 2 potions is covered by the server test). Screenshots: `shots/coop_wipe1_result.png`, `shots/coop_restart_forest_trail.png`, `shots/coop_wipe2_result.png`, `shots/coop_soft_retry_hud.png`.
  - Not seen in the browser: section 0 restart at the spawn, 3–4 player parties, and the +1 potion when a hero has fewer than 3 potions (server tests only). `tools/test_phase6.gd` was updated for the win rule but not re-run green: like `test_actions.gd` and `test_phase9.gd` it calls `mission_node.setup` without `cutsceneDone: true` and the headless boss video overlay never finishes (both older than this change).

### 12.9 Addendum — 2026-12-23 (CPU companions and find a party)

- **What it is:** co-op no longer needs four humans. The host fills empty lobby seats with up to three CPU companions (`ADD CPU`), and a new **FIND A PARTY** view in the multiplayer menu lists open lobby parties so a player can join one with a click.
- **CPU companions (server-side party members):** the host presses `ADD CPU` in the lobby header (shown while the party has a free seat, hidden at 4/4). Each CPU takes the next seat as `cpu_1`, `cpu_2`, `cpu_3` (`CPU 1`, `CPU 2`, `CPU 3`) with the first free hero of `archer → healer → mage → templar → berserker`. The host sees a `REMOVE` button on each CPU row; guests see a blue `CPU` badge and a green `READY`. CPU heroes count as taken for humans (`hero_taken`: "CPU companion CPU 1 already has that hero. Remove it or pick another hero."). Only the host can add or remove; both are refused with `mission_running` while a mission runs, and `room_full` / `bad_request` / `invalid_hero` are rejected as described in the protocol section.
- **CPU behaviour (`server/src/sim/companion.ts`):** a companion is a normal player in the authoritative simulation, fed the same 30 Hz input a client sends (`driveCompanions`). It potion-revives or holds Revive on downed teammates, attacks enemies in reach and focuses the weakest enemy, blocks arrows and melee windups, kites enemies that get too close, casts healer heal and templar shield on the most hurt ally, drinks a potion below 60% HP, explores ropes, civilians and containers up to the next wave trigger, and does not cross a wave trigger while an enemy is close. During the boss arrival hold it acknowledges the cutscene like a human. Companions stay after a wipe retry; they are not sessions and have no profile, so `mission.result.progress`, profiles and Next Mission counts still cover humans only.
- **Find a party:** `FIND A PARTY` (between the room-code row and the hints) opens a second view in the same multiplayer panel: `FIND A PARTY - OPEN PARTIES`, a green `LIVE` mark, one row per open lobby party with a free seat (`CODE - HOST - players/max - n CPU`), `REFRESH` and `BACK`. The list polls `room.list` every 2.0 s while visible; rows are rebuilt only when the list changes. A click on a row joins that party (`Net.join_party(code)`); ESC or BACK returns to the join menu.
- **Protocol (`shared/protocol/v2.ts`):** new client messages `room.list` (empty), `lobby.addCpu` (optional `heroId`), `lobby.removeCpu` (`cpuId` matching `^cpu_[1-9][0-9]{0,2}$`); new server message `room.list` with `rooms[]` (`code`, `hostName`, `players`, `humans`, `cpus`, `maxPlayers`; lobby rooms only, with a free seat). `room.state.players` gets the CPU entries after the humans with `isCpu: true`, `ready: true`, `connected: true`, `isHost: false`. All three messages are strictly validated (unknown keys, bad hero ids, bad CPU ids, oversized lists).
- **Also fixed (found in the browser pass):** a reloaded page resumes the session on a new WebSocket; the old socket could close late and disconnect the resumed session (host migration, grace expiry, removal from the room). Now a resumed session closes and detaches the older connection of the same player, and a close from a connection that no longer owns the session is ignored (`ConnectionHub` + `RoomManager.handleDisconnect(playerId, connectionId)`).
- **Files:** `shared/protocol/v2.ts`, `server/src/sim/companion.ts` (new), `server/src/lobby/RoomManager.ts`, `server/src/net/ConnectionHub.ts`, `client/src/net/net.gd`, `client/src/ui/lobby_screen.gd`, `client/src/ui/multiplayer_menu.gd`, `tests/sim.test.mjs`, `tests/multiplayer.test.mjs`, `tests/protocol-v2.test.mjs`.
- **Checks:**
  - `cd server && npm test` — 108 / 108 passed (8 new: 3 companion sims on the slice encounter — lone host + 3 companions clear it and a companion potion-revives the downed host, 2-seat host + one healer clears it, a companion holds Revive with no potion; lobby add/remove/permissions/heroes/seats; `room.list` filtering, refresh, join and stats; the mission roster with companions, movement, combat damage, `mission_running` errors, a wipe with 3 downs and a retry that keeps the CPUs; resume takeover where the old connection's late close is ignored; strict protocol validation of the three new messages). Slow full-mission sims (seed 4242, idle human host + companions): archer host + `[healer, mage, templar]` completes the full mission in 592 s, 2-seat archer + `[healer]` in 1254 s; healer, templar, mage and berserker hosts with three companions complete in 423–483 s.
  - Headless Godot check (temporary script, not in the repo): both screens compile; the menu switches between `menu` and `list` views; list rows, `ADD CPU`, `REMOVE` buttons and the debug keys work.
  - Web export (Godot 4.8, release) — exit 0; local server on port 3000 served the new build.
  - **Browser (Chromium, local build, two players, real clicks through the test input queue):** host (Archer "bob") creates party 6TUU27 and adds CPU 1 (Healer) and CPU 2 (Mage) with `ADD CPU` (rows show the CPU badge, hero line and `REMOVE` for the host; healer and mage marked TAKEN in the hero list), screenshot `shots/cpu_lobby_host_2cpus.png`. Guest ("ann") opens MULTIPLAYER → FIND A PARTY: the list shows `6TUU27 - BOB - 3/4 - 2 CPU`, status `ONLINE - CHOOSE AN OPEN PARTY` (`shots/cpu_find_a_party_list.png`); a click on the row joins the party: lobby 4/4 with host, ann (Templar), CPU 1 and CPU 2 rows (CPU badge + green READY, no `REMOVE`), `shots/cpu_lobby_guest_view.png`. The host view at 4/4 hides `ADD CPU` (`shots/cpu_lobby_host_full.png`). Both press READY UP → `EVERYONE IS READY - START THE MISSION!` → START MISSION → shared cutscene skipped → both clients in Bandit Territory with the same four players (host x 96, ann x 142, CPU 1 / CPU 2 spawn x 188 / 234). The host runs right (x 96 → 890) to the companions: the HUD shows ANN 170/170, CPU 1 115/115, CPU 2 100/100; the world draws CPU 2 (Mage) and CPU 1 (Healer) with name plates and health bars next to bandits; events show `damage: cpu_2 → bandit swordsman`, `damage: cpu_1 → bandit swordsman`, waves 1/18 (`shots/cpu_mission_cpus.png`). After LEAVING the mission, the host creates a new party, adds two CPUs and clicks `REMOVE` on CPU 1: the party drops to host + CPU 2 (Mage), 2 seats free, Healer free again in the hero list (`shots/cpu_lobby_after_remove.png`).
  - Not seen in the browser: a team wipe and retry with companions, the boss cutscene hold with companions, CPU revive and Revive hold (server tests only), three CPU companions in one browser party, and the `hero_taken` error text on screen.

### 12.9.1 Addendum — 2026-12-23 (CPU companions stay with the party)

- **What it fixes:** companions walked ahead to the next wave trigger on their own and could arm and clear a wave while the human players were still far behind.
- **Leash (`server/src/sim/companion.ts`):** the controller now picks the nearest human teammate (a living human first, else the nearest downed human; `cpu` seats come from the simulation roster, `MissionPlayer.cpu`, set in `server/src/sim/mission.ts` from the roster built in `RoomManager.launchMission`). Forward limit = `min(nearest human x + 80, triggerX - 6 of every wave that has not spawned)`. At the limit the companion waits (`stayNear`); if it is more than 40 px past the limit it walks back to the party. In explore mode it catches up when a human is more than 130 px ahead. With no human connected the old free behaviour stays. Revive of a downed teammate runs before the leash and ignores it.
- **Heal:** `nearAllyHurt` for the healer now uses the heal reach (`ability.range - 50` = 430 px) instead of 140 px; the aim already picked the most hurt ally within 440 px. Heal still only fires in combat (enemies alive), as before.
- **Files:** `server/src/sim/companion.ts`, `server/src/sim/mission.ts`, `server/src/lobby/RoomManager.ts`, `tests/sim.test.mjs`, `tests/multiplayer.test.mjs`.
- **Checks:** `cd server && npm test` — 151 tests, 150 pass, 1 skipped, 0 fail. `tests/sim.test.mjs` companion tests: idle host + 3 companions (40 s, no wave armed, no events, companions at most 120 px ahead of the host, host downed then revived by a companion); nearest human sets the pace (Ann idle, Bob walks 2 s and stops: both companions follow Bob and wait near him, no wave armed); walking host + 3 companions with the host downed at 4 s (slice cleared, all 4 waves armed by the human at their trigger lines, all civilians rescued, companions at most 100 px ahead, host potion-revived by a companion); two-seat co-op (walking host + CPU healer clears the slice); CPU healer heals the hurt human host (`heal`, `cpu_1` → `p1`); companion without potions holds Revive on the downed host. `tests/multiplayer.test.mjs` WebSocket test: companions wait near the idle host (no wave, no damage), then follow the host who walks to the first wave trigger, damage a bandit and stay within 120 px of the host.
- **Browser check (2026-12-23, Chromium phone emulation 844 × 390, DPR 1, real touches, local build and server on port 3100; script `comp_cases.mjs` in the scratch folder, not in the repo):**
  - One human + three CPU companions: lobby room `MUGRZ8` (host "Hero5033" Archer pressed ADD CPU three times: CPU 1 Healer, CPU 2 Mage, CPU 3 Templar; ADD CPU hidden at 4/4, REMOVE buttons cpu_1..3) → READY → START → cutscene skipped → Bandit Territory, players at x 96 / 178 / 188 / 214. 12 s idle: max ahead of the host 82 / 92 / 118 px (cpu_1 / cpu_2 / cpu_3), 0 waves spawned, 0 enemies. Stick right to x 890 (trigger 780 crossed): wave `forest_trail_1` armed (3 enemies: swordsmen 308 / 308 HP, archer 224 HP); companions at 972–976 (82–86 px ahead of the host), 3 `damage` events from cpu_1..3 in the last-events window, swordsman 308 → 248 HP.
  - Wipe then retry: lobby room `GZRGJJ` (host "Hero2102" Archer + CPU 1 Healer, CPU 2 Mage, CPU 3 Templar); 8 s idle: max ahead 82 / 92 / 118 px, 0 waves. The wipe was injected by the local test server: a scratch hook in the compiled `server/dist/server/src/lobby/RoomManager.js` (`driveCompanions`, enabled by env `YYG_WIPE_TRIGGER` + a file named with the room code) called `takeDamage(99999, "true")` on all four players of that room once; the source was not changed and `dist` was rebuilt clean afterwards. Reason for the injection: a full-mission server sim with a host that never fights ends in success (archer host + Healer/Mage/Templar 569 s, host downed 13 times and revived 13 times; Healer host + Archer/Mage/Templar 637 s), so a wipe is not reachable in a short browser session. 0.3 s after injection: `mission.result` result `failed`, reason `all_players_downed`, stats downs 4, durationSeconds 12.7, checkpoint section `mission_intro` ("Into the Bandit Territory"), wipes 1; visible buttons `retry` (190, 226, 260 × 31) and `menu`; toasts `CPU 1 IS DOWN! ...`, `MISSION FAILED`. Overlay (screenshot `shots/cpu3_wipe_failed.png`): MISSION FAILED – ALL PLAYERS DOWNED, TIME 0:13, DOWNS 4, RETRY RESTARTS AT SECTION 1: INTO THE BANDIT TERRITORY, WIPES AT THIS CHECKPOINT: 1, buttons RETRY MISSION and RETURN TO MAIN MENU.
  - Touch on RETRY MISSION: new seed (1355424663 → 850714701), same four players (`p_…:archer, cpu_1:healer, cpu_2:mage, cpu_3:templar`) at full HP at x 96 / 178 / 188 / 214, toast `RESTARTED AT CHECKPOINT - INTO THE BANDIT TERRITORY`, checkpoint wipes 1, 0 waves. Stick right to x 890: wave 1 armed (3 enemies), companions at 972–976 after 1.3 s (≤ 86 px ahead of the host), 2 `damage` events from cpu_1..3, swordsman 308 → 268 HP.
  - Console: 18 entries = 9 pairs of Godot WebSocket warnings `ERROR: Buffer payload full! Dropping data.` at 1–19 FPS; the session kept running. Screenshots: `shots/cpu3_mission_start.png`, `shots/cpu3_wipe_failed.png`, `shots/cpu3_after_retry.png`, `shots/cpu3_retry_fight.png`.
- **Limits:** the slow full-mission sims from 12.9 were run with an idle human host and are no longer valid under the leash (an idle host now keeps the companions at the start); full Mission 1 with a human host who plays through it was not re-run. In the browser the wipe was injected by the local test server; a wipe earned through normal play with three companions did not happen. Phone emulation in Chromium only; no real phone. **Later on 2026-12-23:** the hosted copies were updated — Fly.io app version 29 and the Freebuff site serve this build; live host + guest check (find a party, lobby, mission, companion fight) in README, "Hosted Copies Updated — Fly.io and Freebuff (2026-12-23)".

### 12.10 Addendum — 2026-12-23 (Phone and tablet play: touch controls, landscape layout, device gates)

- **What it is:** invite links now work when a friend opens them on a phone or tablet. In landscape the game plays with on-screen touch controls (a floating movement stick on the left, action buttons on the right) and the hero aims without a mouse. In portrait the game shows a full-screen **ROTATE YOUR DEVICE** screen; a touch device that cannot play (no touch events, or a window smaller than 480 × 240 CSS px) shows a **USE A COMPUTER** screen. The invite room code is shown on both gate screens.
- **Device detection (`client/src/autoload/touch.gd`, autoload `Touch`):** every 0.2 s on the web it reads one JavaScript value: window size, screen size, `matchMedia('(pointer: coarse)')`, `matchMedia('(pointer: fine)')`, `maxTouchPoints`, `'ontouchstart' in window` and a mobile user-agent test (Android, iPhone, iPad, iPod, Mobile, Silk, Kindle, PlayBook, BlackBerry, Opera Mini, IEMobile, and iPadOS "Macintosh" with more than one touch point). A device is a touch device when it has a mobile user agent, or a coarse pointer (or touch events) with touch points and no fine pointer. A laptop with a touch screen also has a fine pointer, so it stays a computer and plays as before. `device_class` is `tablet` when the long side is at least 1000 px, else `phone`. `gate_state()` is `""` (play), `"rotate"` (touch device in portrait) or `"computer"` (touch device without touch events, or a landscape window under 480 × 240). `controls_active` is true only for a touch device with no gate. Native desktop builds and headless runs always report `computer`. `aim_point()` / `nearest_in_front()` give the touch aim; `debug_force()` / `debug_clear()` and the App debug commands `forceTouch` / `clearTouch` let checks drive the state.
- **Touch controls (`client/src/core/touch_controls.gd`, canvas layer 4):** a Control overlay on the solo mission, the combat arena, the online mission and the test level. The stick sits in the left zone (0–336 × 140–360 of the 640 × 360 canvas) and floats to where the finger lands (clamped to the zone); fingers are tracked by touch index, so the stick and any number of buttons work at the same time. Stick left/right → `move_left` / `move_right` (dead zone 12 px, radius 50 px); stick mostly down → `crouch` (stick down + JUMP still drops through a deck); stick mostly up → `aim_up` (ladders). Buttons (logical canvas positions, hit radius + 6 px): ATTACK `primary_attack` (592, 296) r 32, JUMP `jump` (516, 306) r 26, ABILITY `use_ability` (592, 226) r 24, DASH `dash` (532, 244) r 21, BLOCK `block` (532, 196) r 21, REVIVE `revive` (486, 246) r 21, USE `interact` (612, 136) r 21, POTION `use_potion` (612, 180) r 21. Every touch becomes the normal game action (`InputEventAction` press/release), so all three game modes use the same input path as keyboard and gamepad. Two fingers on the same button keep the action held until the last finger lifts. The overlay draws pixel-style discs with labels (ATTACK highlighted in gold) and lights a button while it is held. Everything is drawn on the 640 × 360 canvas, so any landscape phone or tablet gets the same layout.
- **No stray clicks:** while the overlay is active, Godot's mouse-from-touch emulation is off (`Input.emulate_mouse_from_touch = false`), because the emulated left click from the first finger would hold ATTACK while you walk and click HUD buttons under the stick. The gameplay HUD buttons still work (Godot Controls take touch events directly). Menus, the lobby, pause, results, cutscenes and the settings overlay get emulation back, so taps and the cutscene "click to skip" work there. When the overlay takes over, a left mouse button that is still down from a tap made under emulation (the tap that skipped the cutscene, the story card tap) is released, so the hero never keeps attacking on its own.
- **Pause, results and cutscenes:** the App marks the overlay `blocked` while a gate screen, the settings overlay, or a screen panel owns the input (`touch_controls_blocked()`: mission — pause, briefing, story card, cutscene, boss defeat cutscene, result overlay; arena — pause, tutorial end panel; online mission — boss cutscene, menu open, result overlay, not active). Blocking hides the overlay and lets go of every held action; fingers that were down do nothing when they lift. Portrait gates also block it.
- **Touch aim:** with the touch controls active the cursor no longer decides where the hero aims. Primary attacks aim at the nearest targetable enemy in front (within 480 px, at most 12 px behind the facing side), else at a point 260 px in front of the hero's centre. With an ability armed the point stays 96 px in front, so area abilities (Healer heal, Archer volley, Mage ice blast) land on the hero and the allies next to them; the Templar shield picks the nearest ally to that point and falls back to the hero. Applied in `mission.gd` and `arena.gd` (`_touch_aim_world()` replaces the mouse cursor in `_process`) and `mp_mission.gd` (the cursor aim in the input block, with the browser test-aim branch kept for non-touch runs).
- **Gate screens and layout (`client/src/app.gd`, canvas layer 28):** the gate is a full-screen Control drawn above everything. While it is shown the current screen is frozen (`process_mode DISABLED`) and the logical canvas matches the gate: **360 × 640 portrait** for ROTATE YOUR DEVICE (so the text fills a portrait phone instead of shrinking into a landscape strip), **640 × 360** for USE A COMPUTER; the project default (640 × 360, aspect keep) is restored when the gate clears. Rotate gate: an upright phone outline turns into a bright landscape phone along a pulsing arc, title ROTATE YOUR DEVICE, "THIS GAME PLAYS IN LANDSCAPE.", "TURN YOUR PHONE OR TABLET SIDEWAYS TO CONTINUE.", and a panel: PREFER A COMPUTER? / OPEN THIS LINK ON A COMPUTER TO PLAY / WITH A KEYBOARD AND A MOUSE. / ROOM CODE: XXXXXX (or "THIS INVITE LINK WORKS ON A COMPUTER TOO." when there is no `?room=` code). Computer gate: monitor icon, USE A COMPUTER, "THIS DEVICE CANNOT RUN THE TOUCH CONTROLS.", "OPEN THIS LINK ON A LAPTOP OR DESKTOP TO PLAY.", panel ON A COMPUTER YOU GET / A KEYBOARD, A MOUSE AND A LANDSCAPE SCREEN. / ROOM CODE or the invite-link line. The gate reacts to `Touch.changed` (polled window size and orientation) and to every screen change; a touch on the gate does nothing.
- **Touch wording:** the keyboard hint strips are hidden or replaced when the touch controls are active: online mission bottom strip hidden; prompt lines ("HOLD REVIVE - RELEASE TO CANCEL - NO MOVING OR ATTACKING", "KEEP HOLDING USE TO OPEN", "ABILITY AIM - PRESS ATTACK TO CAST - PRESS ABILITY TO CANCEL", downed line shortened to fit); arena hints ("STICK: MOVE   RIGHT BUTTONS: ATTACK  JUMP  ABILITY", "AIM IS AUTOMATIC   USE: TAKE PEDESTAL BUFF", "AIM IS AUTOMATIC   BLOCK AND DASH: RIGHT BUTTONS"); solo mission story card and briefing lines, story card "TAP TO BEGIN"; tutorial steps (`arena.gd` `TOUCH_STEP_TEXT`: "HOLD THE STICK LEFT OR RIGHT…", "PRESS JUMP…", "…PRESS ATTACK. YOUR HERO AIMS AT THE NEAREST ENEMY IN FRONT.", etc.); loading screen ("TAP TO ENTER THE HALL", "SOUND: TAP TO START THE SOUND", footer "TAP: ENTER THE HALL"). The invite flow itself is unchanged: `?room=CODE` → loading → tap ENTER THE HALL → multiplayer auto-join → lobby.
- **Published debug state:** `window.__realmbreakers` gains `touch` (`Touch.get_debug_state()`: device, touch, portrait, w, h, screen, coarse, fine, touchEvents, touchPoints, mobileUA, gate, controls, forced, polls), `gate` (current gate kind) and `touchControls` (`active`, `enabled`, `blocked`, `visible`, `stickIndex`, `stick`, `stickOrigin`, `pressed`, `held`, `touches`, `actionsSent`).
- **Files:** `client/src/autoload/touch.gd` (new), `client/src/core/touch_controls.gd` (new), `client/project.godot` (autoload `Touch`), `client/src/app.gd`, `client/src/mission/mission.gd`, `client/src/mission/mp_mission.gd`, `client/src/arena/arena.gd`, `client/src/arena/arena_hud.gd`, `client/src/ui/loading_screen.gd`.
- **Checks:**
  - Headless Godot check (temporary script, not in the repo): 129 passed, 0 failed — all changed scripts compile; desktop run has no gate and no overlay; phone landscape has controls and no gate; portrait shows the rotate gate with a 360 × 640 canvas and freezes the screen; tablet landscape restores 640 × 360 and wakes the screen; 400 × 220 landscape and a touch device without touch events show the computer gate; desktop restores everything; aim helpers; the overlay is created on gameplay screens and hidden in menus; stick right/left/up/down, all eight buttons, two fingers on one button, multi-touch stick + attack, touches outside the controls, block/unblock, gate hiding, and the stuck emulated click being let go.
  - Web export (Godot 4.8, release) — exit 0; local server on port 3000 served the new build.
  - **Browser (Chromium, local build, phone emulation 844 × 390, DPR 1.5, coarse pointer, 5 touch points, real CDP touch events):** invite link `?room=3SY3YH` on the phone → loading (detected as `phone`, coarse, touchPoints 5, gate "") → tap ENTER THE HALL → auto-joined party 3SY3YH → lobby (no overlay) → tap READY UP → host (desktop page: `computer`, no gate, no overlay) START MISSION → shared cutscene on the phone skipped with a tap → online mission: overlay active, keyboard strip hidden, hero idle after the cutscene tap (no stuck attack or toast spam). Stick dragged right: stick [50, 0], `move_right` held, hero walked 142 → 415 with `run`, no attack while walking. Second finger ATTACK while walking: both held, attack casts fired; lifting all fingers released both. ABILITY tap twice: armed on / off (bottom line "ABILITY AIM - PRESS ATTACK TO CAST - PRESS ABILITY TO CANCEL"). JUMP: y 320 → 275.7, `jump`, landed. BLOCK held: blocking, stamina 140 → 135.5; released. DASH: stamina 130 → 110, `dash_started`. Rotated to portrait 390 × 844: gate `rotate`, canvas 585 × 1266 device px (360 × 640 logical), overlay hidden and blocked, taps on the gate do nothing, screen kept running; back to landscape: gate cleared, overlay back, stick-left walked 890 → 582.5. A second touch page at 420 × 220 showed the `computer` gate. Screenshots: `shots/touch_loading.png`, `shots/touch_lobby.png`, `shots/touch_mission.png`, `shots/touch_controls_pressed.png`, `shots/touch_ability_armed.png`, `shots/touch_gate_rotate.png`, `shots/touch_gate_computer.png`.
  - Not seen / not verified: a real phone or tablet (no physical device; Chromium touch emulation only), iOS Safari, the rotate gate on a real orientation change (emulated by changing the viewport size), the tutorial and the solo mission with touch in the browser (headless and code path only), the touch heal / volley / ice blast aim points and the USE / REVIVE buttons on real targets (headless aim helper and button action checks only), and the hosted Fly.io / GitHub Pages copies, which this change does not update.

### 12.11 Addendum — 2026-12-24 (frame rate pass: co-op first camp)

- **Symptom:** co-op drops to 33–38 fps once enemies appear in the first camp.
- **Rig:** local Node server (port 3000, `POC_STATIC_DIR=../client/build/web`) behind the chat preview host, Cloud Chromium 936×659 window with the 640×360 low-res render, co-op room host Archer `Hero9971` + CPU Healer, fresh room, walked to the first camp (Forest Trail: wave 1 `west_brush`, wave 2 `east_path`; 7 bandits spawned, 3 in view). Readings: `window.__realmbreakers.perf` (published at 10 Hz: drawCalls, primitives, processMs) and requestAnimationFrame deltas over 0.8–0.85 s windows. Temporary measurement hooks (hide flags for world / backdrop / overlays / actors / effects / HUD layer / HUD cache, a HUD-tick/redraw counter and a "stop HUD updates" flag, debug commands routed to `Screen_mp_mission`) were added to the working copy for the measurements and removed before the final export.
- **Before (first camp, 3 bandits in view, 7 alive, 2 players):**
  - `base` window: 59–65 draw calls, 2,546–2,610 primitives, frame time 29.0 ms mean / 33.3 ms median / 33.4 ms max, 32–37 fps in the 5 s camp sample (median 36).
  - HUD ticks that redrew: 21/21, 18/21 (reasons: toasts 21, teammate `p` 13–15, hurt 8–12, own `me` 4–5, ping 1).
  - HUD redraws off (`nohudupdate`): 36–39 draw calls, 1,352–1,434 primitives, 22.8 ms mean / 16.7 ms median. So a HUD redraw frame adds ~26 draw calls and ~1,200 primitives.
  - Hide matrix in the camp fight (non-redraw frames; figures are deltas of the per-window minimum or the draw calls left when a part is hidden): bandit overlays (bars, names, telegraph arcs) 4 dc / 240 prims for 3 bandits; player overlays (rings, bars, names) 2 dc; actors hidden → 3 dc fewer (2 visible bandits + 2 heroes at that sample); world hidden (2 backdrop strips ≈ 520 prims, terrain, containers, pickups, civilians, all overlays) → 19–22 dc remain (HUD layer 9, actors 3–5, effects 1–4, floor 1). All hidden: 1 dc, 16.7 ms flat.
- **Changes:**
  - `mp_mission.gd`: HUD signature (`_own_hud_sig`, `_mate_hud_sig`, `_toasts_hud_sig`, `_toast_fade_step`, `_hud_signature`) limited to drawn fields and drawn rates: toasts (4 shown, text/colour/fade step 0–10 over the last 0.6 s, not the timer), teammate tab (name, connected, downed, hp, maxHp), own panel (name, hero, hp, maxHp, mana, maxMana, stamina, maxStamina, potions, connected, downed, frozen, stunned, blocking, shield > 0, ability-1 cooldown at 0.1 s with its > 0.05 flag, up to 3 buffs with whole seconds), mission line (state, waves cleared/total, bandits alive, rescued, total civilians, checkpoint enemyHpPercent, bonusPotions, section name, empty flag), `you` (revive target, being revived by, hold seconds, revive / being-revived progress in 2% steps, interact hold as a flag). `_draw_progress_bars` draws the revive bar in the same 2% steps (`floor(ratio * 50) / 50`, label rounded), `_draw_toasts` uses the same fade step. Hurt vignette moved from `_draw_hud` to a `Control` on `HurtLayer` (`CanvasLayer` layer 5, below the HUD layer 10), redrawn every physics tick only while `_hurt_flash > 0` (`_draw_hurt_vignette`, `_update_hurt_vignette`; also called from `_on_mission_started`).
  - `mp_world.gd`: `_draw_enemies` + `_draw_players` replaced by `_draw_actor_overlays` (three passes: arcs → rects → text) with helpers `_actor_feet`, `_enemy_top_y`, `_draw_revive_bars`, `_draw_revive_labels`; `_draw` calls `_draw_actor_overlays()` then `_draw_local_prompts()`.
  - `mp_fx.gd`: `_process` only calls `queue_redraw()` while numbers / rings / slashes / particles exist or `arena.projectiles` / `arena.areas` are not empty (plus one final redraw when they empty out).
- **After (same scenario, fresh room, same rig):** `base` windows 27–35 draw calls (median 30–32), 1,157–1,297 primitives, 23.3–24.6 ms mean / 16.7 ms median / 33.4 ms max, 41–43 fps (47–48 in later windows); HUD redraws 2–3 per 0.85 s (own panel 1–3, ping 0–1). Hide matrix after: `nohudupdate` 27–31 dc / 24.1 ms, overlays hidden 26–28 dc / 727–751 prims / 20.4 ms, effects hidden 21–23 dc, actors hidden 23–25 dc, world hidden 18–20 dc / 16.7 ms, all hidden 1 dc / 16.7 ms / 60 fps.
- **Checks:** export exit 0 (`index.pck` 18,964,340 bytes, SHA-256 `eeacaadc53003b004ad40ec6cd99141906937dcf5285d38d50e22bfd48233ac4`); `tools/test_phase8.gd` 1210 / 0; `tools/test_feedback.gd` 201 / 0; `tools/test_mp_client.gd` 30 / 0 (against the local server on port 3000); headless boot with no script errors; browser screenshots at the camp (HUD, names, HP bars, team rings) and in a fight (bandit names, HP bars, attack telegraph arcs, damage numbers, hurt vignette) looked intact.
- **Limits:** one virtual GPU and one browser; absolute fps varies between browser sessions (the empty hidden floor was 16.7 ms in this session), so the figures above are same-session before/after pairs; the frame-time split between world / actors / effects is within the VM's noise (±2–3 ms between windows), the draw-call and HUD-redraw counts are deterministic; a 4-player party was not measured; the hosted copies were not updated.

### 12.12 Addendum — 2026-12-24 (hosted Fly.io build: two-player co-op session)

- **Build on Fly.io:** the frame rate build of §12.11 (`index.pck` 18,964,340 bytes, SHA-256 `eeacaadc53003b004ad40ec6cd99141906937dcf5285d38d50e22bfd48233ac4`), deployed 2026-12-24 01:40 UTC, Machine `4d891d2dea93e8` healthy, `/healthz` OK, served pck matches the local export. Freebuff and GitHub Pages still serve the tutorial build (`e2dca13b…`, 18,948,248 bytes).
- **Rig:** cloud Chromium (virtual GPU, 1024×768 virtual display), two real players in one Fly.io room: host Archer `p_13ddf37f` in a tab, guest Templar in its own browser window. A background tab renders no frames (requestAnimationFrame 0 per second; its fps reading is stale), and a popup opened by `window.open` from the game page copies sessionStorage and resumes the host's player, so the guest window was opened from a blank page. Perf from `window.__realmbreakers.perf`, sampled every 100 ms on both pages; no temporary hooks (unlike §12.11).
- **Session:** CREATE PARTY (room `E4TX8J`) → invite link → guest joins → both READY → host START MISSION → cutscene skipped on both → Bandit Territory (Archer x 96, 90 HP; Templar x 142, 170 HP) → walk right with D and Space hops to the first camp (7 bandits alive, 3 in view) → both heroes downed → MISSION FAILED `all_players_downed` on both pages → RETRY restarted at the Forest Trail checkpoint → second run in room `UU7VET` (new guest `p_44b78801`, same hero pair): walk to the camp, stand and fire LMB on both for 6 s (host downed in the last ~1.9 s, guest up throughout).
- **Spawn (no enemies), both players:** host 29 fps median (27–30), 18 draw calls median (max 38), 889 primitives; guest 29 fps median (27–31), 18 draw calls (max 38), 889 primitives; process 23.5–23.8 ms, physics 0.5–0.6 ms, publish 1.3–1.4 ms median.
- **First camp, 8 s window, both alive at the start (host x 1265, guest x 1362; 7 alive, 3 in view):** host 22 fps median (20–25), 23 draw calls median (p10 18, p90 46, max 67), 1,380 primitives median (max 3,370), process 29.7 ms; guest 23 fps median (21–24, min 17), 22 draw calls median (p10 16, p90 50, max 66), 1,350 primitives median (max 3,229), process 29.6 ms. Both heroes were downed partway through this window.
- **First camp, 6 s window, both firing, guest up throughout (host x 1405, guest x 1377; 7 alive, 3–4 in view):** host 19 fps median (16–21), 29 draw calls median (p10 24, p90 48, min 21, max 55), 1,257 primitives median (max 2,811), process 36.3 ms, physics 0.9 ms, publish 2.0 ms (max 17.6 ms once); guest 18 fps median (17–20), 29 draw calls median (p10 24, p90 49, min 21, max 51), 1,255 primitives median (max 2,851), process 36.8 ms, physics 0.7 ms, publish 2.1 ms.
- **Limits:** both clients shared one VM and one virtual GPU (a single page on this VM measured 41–43 fps in the camp in §12.11; a desktop GPU was not available); the frame time is the local engine process (23–37 ms) plus rendering, the server link cost 1–2 ms median; a full Mission 1 on the hosted build was not run; Freebuff and GitHub Pages still serve the tutorial build.

### 12.13 Addendum — 2026-12-24 (co-op first camp: wave 2 waits for wave 1; lobby Healer tip; live two-player check)

- **Finding:** on the hosted frame-rate build the first camp of the full co-op Mission 1 armed `forest_trail_2` (4 bandits) as soon as a hero crossed x 1180, while `forest_trail_1` (3 bandits) was still alive — 7 bandits (1,136 HP at 2 players; swordsman 176, archer 128) at once. `missions.json` has `previous_wave_cleared` for the same wave; `encounters.json` has `enter` for all 41 waves.
- **Change 1 (data):** `shared/data/encounters.json`, encounter `m1_bandit_territory`, wave `forest_trail_2`: `trigger` `enter` → `previous_wave_cleared`, `triggerX` stays 1180, `delaySeconds` 0.2 → 0.6. No other wave changed.
- **Change 2 (client lobby):** `client/src/ui/lobby_screen.gd`: `_party_needs_healer()` and `_hero_tip_text()`. When the room has players, a free seat and no hero `healer`, the caption under the hero picker reads "NO HEALER YET - PICK HEALER OR ADD CPU" (host) or "NO HEALER YET - HOST CAN PICK HEALER OR ADD CPU" (other players) in amber; otherwise "PICK OR CHANGE YOUR HERO BEFORE THE START" (as before). `get_debug_state()` adds `heroTip`. Context: the server's ADD CPU picks CPU 1 as the Healer when the Archer seat is taken; an Archer + Templar party of two has no healer.
- **Test:** `tests/phase10.test.mjs` "first camp: forest_trail_2 arms only after forest_trail_1 is cleared (no 7-bandit pile-up)": 2-player sim, both players at x 1260, 3 s: `forest_trail_1` spawned (3 bandits), `forest_trail_2` not armed (`delayLeft` -1) and 0 enemies of wave 2; after killing wave 1 and 1 s: wave 1 cleared, wave 2 spawned with 4 bandits.
- **Verification:**
  - Server: `npm run validate:data` OK; `npm test` 152 tests, 151 pass, 1 skipped (PostgreSQL test without `TEST_DATABASE_URL`), 0 fail.
  - Client headless: `tools/test_phase6.gd` 523 / 0; `tools/test_phase9.gd` 572 / 0 (lobby section 49 / 0).
  - Bot: `node tools/balance_party.mjs --players=2 --heroes=archer,templar --seed=4242 --seconds=420` — success, 18/18 waves, 4/4 civilians, 14/14 containers, boss dead at 405.2 s sim, deaths 0 / 2. Same command with the trigger reverted: success at 398.3 s, deaths 0 / 3. The 2-player bot passed before the change too, so it is not evidence for it.
  - Export: `index.pck` 18,964,852 bytes, SHA-256 `e543dcc06e189af4e631d8093fb70ad69d43fd94372b309b088deb356b98a0b8`. Fly.io deploy 2026-12-24 02:05 UTC: Machine `4d891d2dea93e8` healthy, `/healthz` OK, served `index.pck` / `index.wasm` / `index.js` match the local export. Freebuff and GitHub Pages still serve `e2dca13b…`.
  - Cloud browser (new build): room `XK4P82`, host Archer `p_5b680dd8`, guest Templar `p_e3736038`. Lobby: host tip, guest tip; ADD CPU → CPU 1 Healer, default caption on both pages; REMOVE → tips back. Mission: both at the camp (host x 1405–1426, guest x 1348–1370); 8 s watch: 3 bandits alive (`forest_trail_1_bandit_swordsman_1/2`, `forest_trail_1_bandit_archer_3`), wave 2 count 0 for the whole window; the standing host was downed at 4.5 s; a 22 s fight attempt (templar LMB only) ended with both downed — MISSION FAILED, wave 1 still alive.
  - New tool `tools/live_coop_check.mjs`, run in this VM (Playwright chromium-headless-shell, system libraries extracted to `/tmp`): room `HMJ9RQ`, host `p_56351670`, guest `p_b0fd418b`: spawn both 14 fps (12–14) / 18 draw calls (18–38) / 889 primitives; camp (walked 7.6 s, host x 1364, guest x 1321): host 16 fps (13–16) / 26 draw calls (21–46) / 1,101 primitives, guest 16 fps (13–16) / 27 draw calls (21–50) / 1,101 primitives; wave 1 = 3 alive, wave 2 = 0, 3 in view; RESULT OK, exit 0.
- **Limits:** the tuned first camp was not played by humans (scripted input only: no dodge, block or potions); the live "wave 2 spawns after wave 1 clears" step is covered by the server test only; bot runs do not show the change; the headless Chromium run renders in software (14–16 fps here).

### 12.14 Addendum — 2026-12-24 (mid-mission rejoin: page reload, connection loss, drop-in)

- **Goal:** a player who reloads the page or loses the connection mid-mission comes back into the running mission at the party's position.
- **Protocol (`shared/protocol/v2.ts`):** `room.join` accepts an optional `heroId` (`ROOM_JOIN_KEYS`); `mission.start` carries an optional boolean `rejoined`. Both are validated; older clients keep working.
- **Server simulation (`server/src/sim/mission.ts`):** `REJOIN_SNAP_DISTANCE = 140`, `JOIN_OFFSETS = [-34, 34, -68, 68, -102, 102]`, `addHeroPlayer`, `addPlayer`, `partyJoinPosition`, `floorNear`, `moveHeroToParty`. On `setPlayerConnected(id, true)` during an active mission a hero farther than 140 px from every connected teammate is moved to `partyJoinPosition()` (first live human teammate as anchor, floor near it, no overlap, level bounds) and `player_rejoined` is emitted. `addPlayer` (drop-in) places the new hero at `partyJoinPosition()` and emits `player_joined`.
- **Server rooms (`server/src/lobby/RoomManager.ts`):** `missionStartMessage(room, rejoined)` uses the hero's current x and sets `rejoined`; `sendResumeState` sends it with `rejoined: true`. `joinRoom(session, code, heroId)` routes `room.state === "active"` to `joinActiveRoom`: removes the last CPU companion when all seats are full, answers `room_full` when four humans are in the room, keeps `room.join.heroId` when that hero is free (`freeHeroChoice`) or takes the next free hero, adds the player to the sim, broadcasts `room.state` and sends `mission.start` with `rejoined: true`. Results rooms still answer `mission_running`. The `room.join` dispatcher passes `message.heroId`.
- **Client:** `net.gd`: `RECONNECT_WINDOW_SECONDS` 55 s (the timer is no longer reset by failed retries; timeout emits `connection_lost` with a notice); `rb_room_v2` in `sessionStorage` (`{code, heroId}`, saved on `room.state`, cleared on `room.closed` or a failed rejoin); `_attempt_rejoin()` sends `room.join(code, heroId)` on `welcome.resumed === false` after a resume attempt or while a room was open; an `error` while that join is pending emits `rejoin_failed` with a notice; a missing room code emits `session_expired`. `app.gd`: `resumed_into_mission` (skip the cutscene when the client did not come from the lobby). `mp_mission.gd`: rebuild the local view when the local player id changed, remove ghost hero views that are not in the snapshot, toasts for `player_joined` and `player_rejoined` (the local player sees "REJOINED THE MISSION"). `multiplayer_menu.gd`: shows `Net.last_notice`.
- **Tests/tooling:** `tests/multiplayer.test.mjs` — resume mid-mission after a reload (same player id and hero, hero moved next to the host, `rejoined: true`), drop-in via `room.join` after the grace window with the same hero and working input, CPU seat eviction and `room_full` with four humans; `tests/protocol-v2.test.mjs` — `room.join.heroId` and `mission.start.rejoined` validation. `tools/live_coop_check.mjs`: `checkRejoins()` runs a page-reload check and a connection-loss check in the quiet trail before the first wave trigger; `--no-rejoin` skips them. Connection-loss check (updated 2026-12-24): the guest browser uses a local HTTP proxy owned by the script (`createNetProxy()`); the proxy destroys every open tunnel and refuses new ones past the 45 s server grace, so the guest's WebSocket closes at the network level while the tab keeps running and the client retries every 0.8 s. No test hook (`netDrop`) and no CDP pause are used. After the server has removed the old session, the proxy lets traffic through again; the next retry arrives as a new session (`resumed: false`), the client sends `room.join(code, heroId)`, and the check expects the drop-in result: new player id, same hero, same mission seed, gap beside the host, working input.
- **Verification:**
  - Server: `cd server && npm test` — 155 tests: 154 pass, 1 skipped (PostgreSQL test without `TEST_DATABASE_URL`), 0 fail.
  - Client headless: `tools/test_phase9.gd` — 572 passed, 0 failed.
  - Export: `client/build/web/index.pck` 18,967,988 bytes, SHA-256 `91bffe57d38416d9776c9750ac48d81097000d93091e57184802bb68ee556a25`. Fly.io deploy 2026-12-24: Machine `4d891d2dea93e8` healthy, `/healthz` OK, served `index.pck` and `index.html` match the local export.
  - Local two-player dry run with the real network cut (room `FJ2UYF`, headless Chromium shell, `http://localhost:3100/`): RESULT OK. Reload — guest back as `p_b0def4eb` (templar) at gap 34 px, 12 snapshots/0.6 s, `rejoined: true` (host moved 225 px). Connection loss — guest offline 47.7 s; grace ended after 45.2 s; 44 retries while offline (43 before the grace ended; 44 tunnels refused); after restore the next retry reached the server in 2.7 s; guest back 3.0 s later as new player `p_1ad6e3dd` (templar) at gap 34 px; host moved 225 px while offline; 12 snapshots/0.6 s; step −61 px; `rejoined: true`; same mission seed. Local server log: `Player disconnected` (grace 45 s) → `Grace expired; removing player` → `Player joined running mission` (`templar`, x 662).
  - Live two-player run on the Fly.io link (room `YRWU2W`, host Archer `p_8e00de33`, guest Templar `p_91f096a8`; headless Chromium shell with software rendering): RESULT OK, exit 0. Reload: host moved 271 → 463 (192 px); guest back at x 429, gap 34 px, 12 snapshots/0.6 s, `rejoined: true`. Connection loss: real network cut through the local proxy; guest offline 48 s; grace ended after 45.4 s; 44 retries while offline (43 before the grace ended; 44 tunnels refused); host saw the guest disconnected and walked 463 → 713 (242 px while offline); after the network came back the next retry reached the server in 3.1 s and the guest was back 3.6 s later as new player `p_b9f92234` (templar) at x 679, gap 34 px, 14 snapshots/0.6 s, `rejoined: true`, 61 px left on the first A-key step, same mission seed. Fly.io server log for `YRWU2W`: reload `Player disconnected` → `Player resumed session` (`p_91f096a8`); cut `Player disconnected` (08:40:02, grace 45 s) → `Grace expired; removing player` (08:40:47) → handshake `p_b9f92234` (`resumed: false`) → `Player joined running mission` (hero `templar`, x 679, 08:40:53). Camp after the rejoin (host x 1327, guest x 1348): 3 wave-1 bandits, 0 wave-2 bandits, 3 in view; host 30 HP, guest 117 HP. Spawn 24 / 24 fps, 18 draw calls, 889 primitives; camp 21 / 19 fps, 26 / 25 draw calls, 1,346 / 1,079 primitives.
- **Limits:** the network cut is made by a local HTTP proxy that closes and refuses the guest browser's tunnels; the VM network interface itself is not disabled. The drop-in path is now covered by the two-player browser run and by server tests; drop-in by a brand-new player (not the returning guest) is covered by server and protocol tests only. Toasts and notices were not viewed by eye. No human play-test; real GPU, Firefox and Safari not checked.

---

## 13. Verification summary

| Check | Result |
| --- | --- |
| `cd server && npm test` (build + tests) | 91 / 91 passed |
| `cd server && npm run test:stress` | 2 / 2 passed (24 players, 6 rooms) |
| `node --test tests/phase10.test.mjs` | 7 / 7 passed |
| Godot `tools/test_phase3.gd` | 1097 passed, 0 failed |
| `tools/test_phase4.gd` | 834 passed, 0 failed |
| `tools/test_phase6.gd` | 528 passed, 0 failed |
| `tools/test_phase7.gd` | 428 passed, 0 failed |
| `tools/test_phase8.gd` | 1210 passed, 0 failed |
| `tools/test_phase9.gd` | 562 passed, 0 failed |
| `tools/test_combat.gd` | 885 passed, 0 failed |
| `tools/test_terrain.gd` | 93 passed, 0 failed |
| `tools/test_menu.gd` | 40 passed, 0 failed |
| `tools/test_actions.gd` | 151 passed, 0 failed |
| `tools/verify_input_map.gd` | Input map OK: 13 actions, 26 events |
| `tools/test_mp_client.gd` vs local server (port 3100) | 30 passed, 0 failed |
| Solo bot `tools/playthrough_phase10.gd` | Archer, Mage, Healer succeed; Berserker, Templar fail (see §8.1) |
| Party bot `tools/balance_party.mjs` | Boss-only 2p/3p/4p pass; full encounter 2p/3p/4p fail (see §8.2) |
| Web export (Godot 4.8, release) | exit 0; 10 benign fontconfig loader lines |
| `node site/build_site.mjs` | OK (wasm split into 2 chunks) |
| Hosted production URL (curl + Chromium) | index 200, wasm 200, pck 200, `/healthz` ok, browser checks pass (§10) |
| GitHub Pages URL (curl + Chromium) | index 200, wasm 200 (`application/wasm`), pck 200, browser checks pass (§10) |
| Fly.io URL (curl) | `/healthz` 200, `/` 200, `index.js` / `index.wasm` / `index.pck` 200, SHA-256 matches the local build (§10) |
| Fly.io online co-op (Chromium, 2 browser contexts) | create party → invite link → auto join → 2 players in lobby → READY UP → START MISSION → `mp_mission`, both clients show the same positions; guest movement seen by host (§10) |
| Release `v1.0.0` data archive | 63,356,211 bytes downloaded; SHA-256 matches `75855fede35ee839c6eeadd938a160af65a2e5eda4f99e14186fe6697cd4e151` |

GDScript tests older than Phase 10 that were not re-run in this phase: none known to be affected beyond those above (the suites that cover changed code were re-run after the last edit: phase3, combat, phase4, phase6, phase7, phase8, phase9, menu, actions, input map; terrain was run after the stairs change).

---

## 14. Items for approval (after the user's review)

1. Accept 1.0.0 as the candidate release, pending the unverified items above.
2. Decide on Berserker / Templar solo difficulty: keep the tuned values (Healer 14 dmg, Berserker 140 HP / 21 dmg) or adjust after a human play-test.
3. Decide whether the outer camp waves need a difficulty pass for 2–4 players or this is left to human play-testing.
4. Decide whether the Fly.io single-app deployment (`yes-your-grace-coop`, free plan needs a card, one Machine in `iad`) stays the online host or moves to another Node host.
5. Decide whether a real-GPU performance check and a Firefox/Safari check are required before "finished" is declared.
