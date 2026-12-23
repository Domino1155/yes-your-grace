# Yes, Your Grace!

A 1-4 player co-operative 2D side-scrolling run-and-gun for the browser. Built with Godot 4.8 (Web export) and an authoritative Node.js 24 + TypeScript multiplayer server.

## Play now

- **Play with friends (one browser link, online co-op included):** https://yes-your-grace-coop.fly.dev/
- **Solo page (GitHub Pages):** https://domino1155.github.io/yes-your-grace/
- **Mirror (Freebuff site):** https://yes-your-grace-4k28nh.freebuff.site/

No install is needed. The first click starts the audio.

**Play with friends on the Fly.io link:** the game page and the co-op server run together in one app (`yes-your-grace-coop`).

1. Open https://yes-your-grace-coop.fly.dev/ and press ENTER.
2. Choose **MULTIPLAYER**, type your name and press **CREATE PARTY**.
3. Press **COPY LINK** and send the invite link (or the 6-character room code) to your friends (1-4 players).
4. Friends open the link, press ENTER and join the party. Pick heroes and press **READY UP**; the host presses **START MISSION**.

Online rooms run the full Mission 1 "Bandit Territory" (`m1_bandit_territory`: 12 sections, 18 waves, 4 civilians, 14 containers, boss Rusk). The online HUD is compact: a top-left hero panel (HP, mana, stamina, potions, ability state), up to three small teammate tabs with name and HP bar only, one buff line under them, the mission panel, a net pill, and centred toasts and control hints; the boss bar appears when a boss is alive. There is no second hero tab at the bottom of the screen. The mission HUD (solo mission, arena and online co-op) has MUSIC ON/OFF and SFX ON/OFF buttons: they mute the Music bus or the SFX bus for the session (master volume, music and SFX sliders keep their values). Solo Mission 1 (all five heroes) and the Combat Arena run on all three links.

**Story cutscenes:** each level can start with a short story video, set in `shared/data/missions.json` under `missions[].cutscene`. Mission 1 plays a 51.5 s skippable intro video (`client/assets/video/mission_1_intro.ogv`, Ogg Theora, 640 x 360, 15 fps, about 4.3 MB) before the level starts, solo and in online co-op: it shows Eldoria, the King in his throne hall, the dragon Drakmor, the bandits on the northern road, the heroes, the Ashen Crown insignia and the title card. Any key, mouse click or gamepad button skips it.

**Boss arrival cutscene:** when Rusk arrives in Mission 1, a second skippable video plays over the fight (`client/assets/video/mission_1_boss_rusk.ogv`, Ogg Theora, 640 x 360, 15 fps, 30.5 s, about 3.9 MB; set in `shared/data/encounters.json` under `encounters[].boss.cutscene`). It follows the Narrative Bible: the heroes enter the great bandit fortress, Rusk sits on a throne of stolen weapons and treasure, stands up, laughs and raises his cleaver, speaks his two lines ("So the King sends his little heroes to clean up his mess?" / "You're a long way from home. Perhaps I'll send your heads back as a gift!"), then the title card "RUSK, THE BANDIT CAPTAIN - WARLORD OF THE DREADMAW ROAD". Solo: the fight starts (boss bar, boss AI) when the video ends or is skipped. Online co-op: the server freezes the fight until every connected player has finished or skipped the video (or 45 s pass), so nobody is attacked during the video. Any key, mouse click or gamepad button skips it. The videos are made by `art_src/cutscenes/make_mission_1_cutscene.py` and `art_src/cutscenes/make_mission_1_boss_cutscene.py` (shared renderer `art_src/cutscenes/cutscene_kit.py`; Pillow, numpy and ffmpeg with libtheora); key frames: `docs/art/cutscene_mission_1_review.png` and `docs/art/cutscene_mission_1_boss_review.png`.

**Boss defeat cutscene:** when Rusk dies in Mission 1, a third skippable video plays before the mission end screen (`client/assets/video/mission_1_boss_defeat.ogv`, Ogg Theora, 640 x 360, 15 fps, 32.5 s, about 3.2 MB; set in `shared/data/encounters.json` under `encounters[].boss.defeatCutscene`). It follows the Narrative Bible: Rusk falls to his knees and laughs, "You think this is about gold?", "Fools... We were paid to keep everyone away from the northern road.", he throws a black metal insignia onto the ground (the symbol of the Ashen Crown), "The commander... he has the orders... Find him at Blackthorn Fortress...", then the title card "RUSK HAS FALLEN - THE ROAD TO BLACKTHORN FORTRESS". Solo: the video plays after the boss falls and the MISSION SUCCESS screen opens when it ends or is skipped. Online co-op: each player sees the video first when the mission result is a success, then the MISSION COMPLETE screen. Any key, mouse click or gamepad button skips it. The video is made by `art_src/cutscenes/make_mission_1_boss_defeat_cutscene.py`; key frames: `docs/art/cutscene_mission_1_boss_defeat_review.png`.

Online co-op is not hosted on GitHub Pages (static files only). The GitHub Pages and Freebuff copies can connect to the Fly.io server with `?ws=wss://yes-your-grace-coop.fly.dev/ws`.

**Optional tutorial:** the main menu has a **TUTORIAL** button between PLAY SOLO and COMBAT ARENA. It opens the hero select in tutorial mode ("START TUTORIAL") and runs a short guided session in the training arena: MOVE, JUMP, ATTACK, ABILITY, BLOCK, DASH and PEDESTAL steps. A guide card shows the step and names the current keys (the step texts live in `shared/data/training.json` -> `tutorial` and fill in the saved bindings). **SKIP TUTORIAL** (under SETTINGS) ends the run at any time. The end panel ("TUTORIAL COMPLETE" or "TUTORIAL SKIPPED") offers PLAY MISSION 1, REPLAY TUTORIAL and RETURN TO MENU. Solo, arena and online play do not need the tutorial.

**Co-op safety nets and one win rule (2026-12-23):** a mission is won when every wave is cleared (the boss is defeated) and all 4 civilians are rescued, in solo and in co-op. Solo used to win when the boss died. Online co-op saves a party checkpoint when the party first enters a new section. A wipe restarts the party at the current section (section 0 restarts at the start), with earlier waves cleared, rescued civilians kept, opened containers open, potions and pickups kept and the timer carried over. After 2 wipes at the same checkpoint, the next retry gives soft help: enemy HP ×0.8 and +1 potion per hero (up to 3). A new section resets the wipe count. The co-op mission panel shows `CHECKPOINT: <SECTION>` or the green `SOFT HELP: ENEMY HEALTH 80%  +1 POTION` line; the MISSION FAILED overlay names the restart section and the wipe count or soft retry help. Server tests 100/100, headless solo win-rule check 20/20, and a Chromium run on the local build (two players: checkpoint at Forest Trail, wipe → restart at Forest Trail, second wipe → soft retry at 80% enemy HP and +1 potion, capped at 3).

**CPU companions and find a party (2026-12-23):** a lone player can now play co-op without three friends. The host fills empty lobby seats with up to three CPU companions: `ADD CPU` in the lobby header (hidden at 4/4) adds `CPU 1`, `CPU 2`, `CPU 3` in the first free hero of Archer, Healer, Mage, Templar, Berserker; a `REMOVE` button on each CPU row takes one out again. CPU heroes count as taken for human players, and only the host can add or remove. In the mission the companions are full party members driven by the server: they revive downed teammates (potion revive or a held Revive), heal, shield, block and dash, drink potions, clear waves and explore, and they stay after a wipe retry. The multiplayer menu has a new **FIND A PARTY** button: it lists open lobby parties with a free seat (`CODE - HOST - 3/4 - 2 CPU`, refreshed every 2 s) and a click on a row joins that party. Server tests 108/108 (companion sims, lobby rules, find-a-party list, mission with companions, resume takeover, protocol validation) and a Chromium run on the local build (host + guest: add two CPUs, guest finds the party in the list and joins, both start the mission, companions move and fight bandits, `REMOVE` frees the seat and the hero).

**Phone and tablet play (2026-12-23):** invite links now work when a friend opens them on a phone or tablet. In landscape the game shows touch controls: a floating movement stick on the left (left/right walk, down crouch, up climb) and buttons on the right (ATTACK, JUMP, ABILITY, DASH, BLOCK, REVIVE, USE, POTION). The stick and the buttons track their own fingers, so you can walk and attack at the same time, and every touch becomes the normal game action, so solo, arena and online co-op all work. The hero aims without a mouse: attacks hit the nearest enemy in front; with an ability armed the aim stays close so heal, volley and ice blast land on the hero and nearby friends. In portrait the game shows a full-screen **ROTATE YOUR DEVICE** screen that fills the turned phone (360 × 640 portrait canvas) with a "PREFER A COMPUTER?" panel; a touch device that cannot play (no touch events, or a landscape window under 480 × 240) shows **USE A COMPUTER**. Both gates show the invite room code. The keyboard hints (online mission strip, arena hints, tutorial steps, story card, loading screen) switch to touch wording. Mouse-from-touch emulation is off while the touch controls are on, so walking never fires ATTACK, and returns for menus, pause, results and cutscenes. Computers, including touch-screen laptops, play exactly as before.

## Settings and in-game menu

- The main menu SETTINGS screen (Master / Music / SFX volume, fullscreen, camera zoom, key bindings, controller) is also available during a run: the mission HUD and the Combat Arena HUD have a SETTINGS button, and the pause menu has a SETTINGS button. Online co-op has the SETTINGS button and an ESC menu with RESUME GAME / SETTINGS / LEAVE MISSION. The game freezes while the settings menu is open and returns to the same screen when you go BACK.
- **Quality options (Settings → QUALITY, on the main menu, the pause menu and the HUD overlay):** LOW-RES RENDER (ON by default: the game renders at 640 × 360 and scales to the window; OFF renders at window × 2), PARTICLES (FULL / LOW / OFF — hit sparks and burst effects, LOW = half count), SCREEN SHAKE (ON / OFF — camera shake when the hero takes a hit, is downed or a boss falls), FPS COUNTER (OFF / ON — frame rate in the bottom-right corner). Settings save automatically.
- Default volumes: Master 100%, Music 20%, SFX 80%. The browser keeps your saved settings in `localStorage`; clear site data to get the defaults again. The RESET button on the settings screen restores the default key bindings only.
- The Mission 1 story panels were refreshed (the King's throne hall, Rusk on the throne of weapons, Rusk kneeling, the Ashen Crown insignia with five burning points) and the intro, boss arrival and boss defeat videos were rebuilt from them. The kneeling Rusk panel shows a weapon-only throne (swords, a double axe, spears, a round shield with a crown emblem) and one kneeling Rusk.
- The Mission Success, Mission Failed and MORE MISSIONS COMING SOON panels were re-laid out after a full Mission 1 test: the stat rows no longer touch the divider line, and the buttons sit inside the panel. The Web profile save now verifies the written value by reading it back, so it no longer reports a false "localStorage write failed" error.

## All project data

The complete project data is attached to the [v1.0.0 release](https://github.com/Domino1155/yes-your-grace/releases/tag/v1.0.0):

- `yes-your-grace-1.0.0-complete.zip` - 63,356,211 bytes. SHA-256: `75855fede35ee839c6eeadd938a160af65a2e5eda4f99e14186fe6697cd4e151`.
- Content: Godot client (source, assets, audio), Node.js server, shared data, static site Worker, QA tools and tests, docs and evidence, source art, and the ready Godot Web export in `client/build/web`.

This repository holds the full source code (client, server, shared data, site Worker, tools, tests, source art and docs) plus the Fly.io deploy files (`Dockerfile`, `.dockerignore`, `fly.toml`). The ready Godot Web export (`client/build/web`) and the QA evidence screenshots are in the v1.0.0 release archive, not in git. GitHub Actions workflows: `tests.yml` (automatic tests), `deploy-pages.yml` (GitHub Pages) and `upload-data.yml` (data archive upload).

## Controls

| Action | Key |
| --- | --- |
| Move | A / D |
| Jump | SPACE |
| Crouch | S |
| Attack | Left mouse button (aim with the cursor) |
| Ability | R |
| Block | Right mouse button |
| Dash | SHIFT |
| Potion | Q |
| Interact (rope, rescue, loot, revive) | F |
| Pause | ESC |
| Fullscreen | F11 |

Gamepad bindings are in `client/src/core/input_map.gd`.

## Heroes

| Hero | Role |
| --- | --- |
| Archer | Long range, fast shots, Volley area attack |
| Templar | Front line, Shield for self and allies |
| Berserker | Fast melee, Enrage self buff |
| Healer | Ranged support, Heal area |
| Mage | High damage projectiles, Ice Blast freeze |

## Project layout

| Folder | Content |
| --- | --- |
| `client/` | Godot 4.8 project (GDScript, scenes, pixel art, audio) |
| `server/` | Node.js 24 + TypeScript authoritative server (simulation, rooms, WebSocket) |
| `shared/` | Shared data files (heroes, enemies, encounters, balance, loot) and protocol types |
| `site/` | Static site Worker (`worker.mjs`) and site build script |
| `tools/` | Headless test scripts, balance bots, data sync |
| `tests/` | Server and rules tests (`node --test`) |
| `docs/` | Phase reports, roadmap, art direction, cutscene art reviews |
| `art_src/` | Source art files |

## Build and test

The `Tests` workflow (`.github/workflows/tests.yml`) builds the server and runs the Node test suites automatically on every push to `main` and every pull request. It is one Linux job with Node 24 and takes about 15 seconds.

```bash
# Server: build and tests
cd server
npm ci
npm test

# Rules and data tests (from the repository root)
node --test tests/

# Web export (needs Godot 4.8 with the Web export templates)
cd client
godot --headless --path . --export-release "Web" build/web/index.html

# Static site payload (Worker hosting)
node site/build_site.mjs
```

After cloning or unzipping, run `node tools/sync_client_data.mjs` once to create `client/data/` from `shared/data/`. Do not edit `client/data/` by hand.

## Deploy online co-op (Fly.io)

Run from a full project root (the release archive plus `Dockerfile`, `.dockerignore` and `fly.toml`):

```bash
fly apps create yes-your-grace-coop                  # first time only
fly volumes create coop_data --region iad --size 1   # first time only
fly deploy --ha=false --remote-only
fly scale count 1
```

One Machine serves the game page at `/` and the WebSocket at `/ws`. Keep one Machine only: rooms live in memory. The Fly.io free plan needs a payment card. The player profiles are stored in `/data/profiles.json` on the `coop_data` volume.

## Documentation

In the release archive under `docs/`:

- [Phase 10 Report](docs/PHASE_10_REPORT.md) - final QA, balancing, deployment, known bugs and limits (also in this repository)
- `docs/DEVELOPMENT_ROADMAP.md` - phases 0-10, gates and status
- `docs/ASSET_INVENTORY.md` - sprites, audio and placeholders
- `docs/PHASE_*_REPORT.md` - reports for phases 1-10
- `docs/evidence/` - QA JSON results and screenshots

## Release status

Version 1.0.0 (phase marker 10). The main menu footer shows the version ("V1.0.0"). The hosted build was tested in Chromium on a cloud Windows PC with an Intel UHD Graphics GPU.

- **Solo Mission 1, hosted build (2026-12-23, after the art and co-op fixes):** a full Archer run from BEGIN to MISSION SUCCESS in 6:04 — 12 sections, 18/18 waves, 4/4 civilians, 14/14 containers, boss arrival video (skipped), boss fight, phase 2, boss defeat video (skipped), Mission Success. 10 downs, all auto-revived (solo revives by design). Frame rate 10–16 fps; no script errors (only WebGL "GPU stall due to ReadPixels" warnings).
- **Online co-op, hosted Fly.io link:** two Chromium windows (Archer + Healer) completed party create, invite-link join, lobby hero pick, READY, START, the shared intro cutscene, synced waves, enemies and HP on both clients, and MISSION FAILED (`all_players_downed`) on both clients. A 2-player bot run over WebSocket on the hosted server cleared the full mission (18/18 waves, 4/4 civilians, 14/14 containers, boss dead, 494 s, zero sync mismatches). Not yet reached in a browser: the co-op boss arrival video, boss defeat video and MISSION COMPLETE screen.
- **Fixed on 2026-12-23:** a page reload on the co-op result screen used to land on MULTIPLAYER with the old session still in the room, and CREATE PARTY / JOIN PARTY stayed at "CREATING PARTY..." / "JOINING ROOM..." forever. Now a reload returns to the result screen (RETRY MISSION / MENU), and MENU, then MULTIPLAYER, then CREATE PARTY opens a new party. Verified in Chromium on the Fly.io build.
- **Frame rate pass (2026-12-23):** Mission 1 solo at spawn now runs at 36 fps and 25 draw calls (1280×720 window, default low-res render; was 22.5–23.5 fps, 65 draw calls at 640×360 and 13 fps at 1280×720 before the pass). Online co-op at spawn runs at 42–44 fps and 20 draw calls (was 28.8–29.5 fps, 124 draw calls); co-op in the first camp with enemies 33–44 fps. Costs cut: the HUD canvas was replayed every frame at window × 2 resolution (now cached in an off-screen 640×360 texture, redrawn at most 20 times per second only when its visible state changes), the 14800-px co-op forest backdrop was redrawn with ~150 draw calls per frame (now coloured triangles per 512-px strip, one draw call per visible strip), online input was published at 60 Hz (now 10 Hz). Verified in Chromium on the local server: quality page toggles and saved values (kept after reload), FPS counter reads 33–34 FPS in Mission 1, shake counter rises on every hit taken, particle count 12 / 6 / 0 for FULL / LOW / OFF, no console errors in solo or co-op. Not verified: Firefox, Edge, Safari, a real GPU.
- **Optional tutorial (2026-12-23):** new TUTORIAL entry on the main menu (now six buttons) -> hero select in tutorial mode -> training arena with seven data-driven steps, a guide card with the live key bindings, a SKIP TUTORIAL button, a pause menu that reads RESTART TUTORIAL / LEAVE TUTORIAL, and an end panel (PLAY MISSION 1 / REPLAY TUTORIAL / RETURN TO MENU). Checked: server `npm test` 97/97 (new tutorial data test), `tools/test_menu.gd` 46 passed, new `tools/test_tutorial.gd` 133 passed (all seven steps with the real controls, skip, replay, end-panel buttons, plain arena unchanged), and a Chromium run on the local build (all seven steps with real keys and clicks, SKIP TUTORIAL, REPLAY TUTORIAL, PLAY MISSION 1, pause, RETURN TO MENU). The headless suites `tools/test_actions.gd` and `tools/test_phase9.gd` still call `mission._begin_mission()` without `cutsceneDone: true` and fail on the cutscene step on the previous `main` as well (not caused by the tutorial); with that flag `test_actions.gd` passes 154/154.
- **Co-op safety nets (2026-12-23):** party checkpoints at each section start (a wipe restarts at the current section, not at the start), soft retry after 2 wipes at the same checkpoint (enemy HP ×0.8, +1 potion per hero, up to 3; a new section resets the wipes), and one win rule for solo and co-op (all waves cleared / boss defeated and all 4 civilians rescued). Checked: server `npm test` 100/100 (3 new tests), headless solo win-rule check 20/20, `tools/test_menu.gd` 46/46, and a Chromium run on the local build with two players (room FF7VMQ, Archer + Templar): checkpoint at Forest Trail, first wipe → `RETRY RESTARTS AT SECTION 2: FOREST TRAIL` → restart at x 808/854, second wipe → `SOFT RETRY: ENEMY HEALTH 80% AND +1 POTION` → retry with green HUD line `SOFT HELP: ENEMY HEALTH 80% +1 POTION`, enemy HP 80% (140.8 instead of 176, 102.4 instead of 128), potions 3/3 (cap). Not seen in the browser: the section 0 restart and the +1 potion below the cap; 3–4 player parties.
- **CPU companions and find a party (2026-12-23):** CPU companions fill empty co-op seats (host adds with `ADD CPU`, removes with `REMOVE`; default hero order Archer, Healer, Mage, Templar, Berserker) and a FIND A PARTY list in the multiplayer menu joins open lobby parties on click. Checked: server `npm test` 108/108 (8 new tests: 3 companion sims on the slice encounter, lobby add/remove/permissions/heroes/seats, the room list, the mission roster with companions, movement, combat, wipe and retry, resume takeover, protocol validation); full-mission bot sims (idle human host, seed 4242): Archer host + Healer/Mage/Templar 592 s, 2-seat Archer + Healer 1254 s, Healer/Templar/Mage/Berserker hosts with three companions 423–483 s; headless Godot UI check; web export; Chromium run on the local build (room 6TUU27: host adds CPU 1 Healer and CPU 2 Mage, guest finds `6TUU27 - BOB - 3/4 - 2 CPU` in FIND A PARTY and joins → 4/4 lobby, both READY → START → shared cutscene → Bandit Territory with host, guest and both companions; the host runs to the first wave and sees CPU 1 and CPU 2 fighting bandits; REMOVE in a new lobby drops CPU 1, frees the seat and the Healer hero). Also fixed: a late close of the old WebSocket after a page reload no longer disconnects the resumed session. Not seen in the browser: wipe/retry with companions, the boss cutscene hold with companions, CPU revive/Revive hold (server tests only), three CPU companions in one party, the `hero_taken` message on screen.
- **Phone and tablet play (2026-12-23):** touch controls and landscape layout for phones and tablets, ROTATE YOUR DEVICE and USE A COMPUTER gates with the invite room code, cursor-free touch aim, touch wording for hints and tutorial. Checked in Chromium phone emulation (844 × 390, real touch events) through an invite link: join, ready, cutscene tap, online mission; stick walk, multi-touch attack, ability, jump, block, dash, rotate gate, computer gate; desktop page unchanged. Not checked on a real phone or tablet.
- **Known issues:** Berserker and Templar solo bots fail in the outer camp (bot only; no human play-test); 2–4 player bot sims can wipe at outer camp wave 3 (difficulty risk, not confirmed as a bug); frame rate measured only in the cloud Chromium on a virtual Intel UHD adapter (36 fps solo and 42–44 fps co-op at spawn with the default low-resolution render; LOW-RES RENDER OFF is still slow on that adapter); solo has no defeat state except ABANDON MISSION in the pause menu. One win rule for solo and co-op: all waves cleared (boss defeated) and all 4 civilians rescued.
- **Not verified:** Firefox, Edge, Safari, a discrete GPU frame-rate test, human 3–4 player sessions, and the co-op boss videos and MISSION COMPLETE screen in a browser. See the [Phase 10 Report](docs/PHASE_10_REPORT.md) section 12 for the full list.

## License

No license file is included. All rights are reserved by the author unless a license is added.
