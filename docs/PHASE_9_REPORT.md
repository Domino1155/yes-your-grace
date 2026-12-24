# Phase 9 — UI, Audio and Presentation Polish: Report

| Field | Value |
| --- | --- |
| Status | **Complete — awaiting approval** |
| Build | 0.9.0 (phase marker 9), web export |
| Date | 2026-12-22 |
| Preview | https://yes-your-grace-4k28nh-preview.freebuff.site/ (request `p9prev-20261222-0455`, preview only, production not changed) |
| Test suite | [tools/test_phase9.gd](../tools/test_phase9.gd) — 562 checks |
| Browser evidence | [evidence/phase-9-browser-results.json](evidence/phase-9-browser-results.json) |
| Inventory | [ASSET_INVENTORY.md](ASSET_INVENTORY.md) |

Phase 10 has not started.

## 1. Result in one sentence

The whole game now has sound (51 generated WAV files driven by one audio
director that starts only after a player gesture), the main menu, character
select, lobby, HUD and mission screens have animated polish, the solo mission
has a MISSION FAILED screen with RETRY MISSION and RETURN TO MAIN MENU, and
the browser build was checked at four window sizes, in fullscreen, with
keyboard, mouse and controller input.

## 2. Audit of the existing UI and audio

| Area | Before Phase 9 | After Phase 9 |
| --- | --- | --- |
| Audio | No audio assets, no audio code. `musicCue` was a log hook only. | 51 WAV files and the `Audio` autoload; every hook plays sound. |
| Main menu | Pixel-art backdrop, logo, five buttons, hover focus. | Left shade, logo glint, pulsing highlight band, sliding diamond, underline shimmer, footer control hints + version, menu music. |
| Character select | Stats, ability text, showcase stage, cards. | Pulsing gold frame + diamonds around START when ready, stage accent line, hover / select / deny / back sounds. |
| Lobby | Player rows as text, room code, badges. | Hero portrait per row, HOST badge, pulsing READY / RECONNECTING / room code / connection pip. |
| HUD | HP, mana, stamina, buffs, ability slots, cooldowns, potion, boss bar; the mission subtitle ran under the status panel and the MENU button. | Clean two-line top strip, OBJECTIVE strip with goal and counters (section, bandits, civilians), toasts at the bottom centre, pause labels per stage. |
| Mission | Briefing, story card, Mission Success, MORE MISSIONS COMING SOON, replay. | Same flows plus MISSION FAILED (from pause → ABANDON MISSION) with RETRY MISSION and RETURN TO MAIN MENU. |
| Browser shell | Screen switch, settings, fullscreen in Settings. | Fade-in transition on every screen change, F11 fullscreen, per-screen music, audio on the loading screen, published audio + display state. |

## 3. What changed

### 3.1 Audio assets (new)

- Generator: `art_src/audio/audio_sheet.py` (Python + numpy, no external samples).
- Output: 51 WAV files, 16-bit mono PCM at 22050 Hz, 5,009,752 bytes in
  `client/assets/audio/`:
  - `music/`: 4 seamless loops — `music_menu` (19.2 s, 100 BPM),
    `music_explore` (17.1 s, 112 BPM), `music_combat` (13.3 s, 144 BPM),
    `music_boss` (12.3 s, 156 BPM); 2 jingles — `jingle_victory` (3.4 s),
    `jingle_defeat` (3.0 s).
  - `ambience/`: 2 seamless loops — `ambience_forest`, `ambience_hall` (12 s).
  - `sfx/`: 43 one-shots (`sfx_<id>.wav`): UI (`ui_move`, `ui_confirm`,
    `ui_back`, `ui_deny`), hero attacks (`swing_sword`, `swing_axe`,
    `bow_shot`, `fireball_cast`, `radiant_cast`), abilities and buffs
    (`enrage`, `rally`, `summon_horn`, `ice_blast`, `shield_up`,
    `shield_break`, `heal`, `potion`, `buff`, `cast_fail`), enemy and boss
    attacks (`enemy_slash`, `knife_throw`, `boss_swing`, `boss_whirl`,
    `boss_slam`, `boss_roar`, `boss_die`), hits (`hit`, `hit_crit`,
    `arrow_hit`, `magic_hit`, `player_hurt`, `enemy_die`, `armor_break`),
    loot (`pickup`, `chest_open`, `crate_break`, `reward`), civilians
    (`rope_hit`, `rope_break`, `rescue`), downed / revive (`hero_downed`,
    `revive`), `step`.
- Godot `.import` files generated with `--import`; loops are flagged at runtime
  (`LOOP_FORWARD`, loop end = file length).
- Loop seams were checked numerically: the last sample and the first sample of
  every loop differ by less than 0.02 (normalised).

### 3.2 Audio director (new autoload `Audio`, `client/src/audio/audio_director.gd`)

- Music crossfade (`DEFAULT_FADE` 0.5 s) with two players; ambience loop with
  0.6 s fades; jingle player; 12-voice SFX pool with a per-sound minimum
  interval (`SFX_MIN_INTERVAL`) and volume / pitch / jitter arguments.
- Buses `Music` and `SFX` are the existing buses owned by `Settings`, so the
  volume sliders and mute keep working.
- **Locked until a player gesture:** key press, mouse button, touch or gamepad
  button sets `unlocked = true`; a request made before the gesture is kept and
  starts on unlock (music, ambience and jingle).
- `play_cue(cue)` maps the `missions.json` cues: `mission_1_explore` → explore,
  `mission_1_combat` → combat, `boss_rusk` → boss, `mission_1_victory` →
  victory jingle, `""` → stop.
- `on_screen(name)` maps app screens: main menu, character select, lobby,
  settings, credits, multiplayer → menu music, no ambience; combat arena →
  combat music, no ambience; mission screens keep their own cue.
- `on_combat_event(ev, is_hero_target)` maps combat, civilian, rope, reward
  and area-pulse events to SFX (hero / enemy / boss swings by `vfx` or
  `ability_kind`, projectiles, hits, crits, hero hurt, heal, shield, buff,
  downed, revive, enemy and boss deaths, freeze / heal / slam pulses, rope,
  rescue, reward).
- `get_debug_state()` and `debug_command()` feed the browser state
  (`window.__realmbreakers.audio`) and the WebBridge debug target `audio`.

### 3.3 Hooks

- `mission.gd`: `_set_music` → `Audio.play_cue`; forest ambience on mission
  begin and reset; combat events → `Audio.on_combat_event`; civilian events →
  `Audio.on_combat_event`; SFX for containers (`chest_open`, `crate_break`),
  pickups (`pickup`, `buff`, `reward`), potion and the boss roar; defeat jingle
  on MISSION FAILED; retry restores the exploration cue and forest ambience.
- `arena.gd`: combat music on start, combat event SFX, potion and pedestal
  buff SFX.
- `mp_mission.gd`: combat music + forest ambience on mission start; server
  events → `Audio.on_combat_event` plus online-only cases (potion, potion
  revive, revive completed, block start, cast failures, enemy / boss death);
  victory and defeat jingles on the result message.
- `screen_base.gd`: every wired button plays `ui_move` on focus and its click
  sound on press (`ui_confirm` by default, `ui_back` for BACK).

### 3.4 Main menu

- Left 12-band dark gradient with a thin gold accent line beside the menu
  column (below the logo).
- Pulsing "A CO-OP RUN-AND-GUN" subtitle, title glint sweep every 5 s,
  animated highlight band, sliding diamond, shimmering underline on the
  focused item.
- Footer bar: `V0.9.0 - PROTOTYPE` and `UP/DOWN: NAVIGATE   ENTER: SELECT
  F11: FULLSCREEN`.
- Menu music starts at the first gesture (normally ENTER THE HALL).

### 3.5 Character selection

- 30 fps chrome repaint for the animated state.
- START button: pulsing gold glow frame and diamonds while the selection is
  ready.
- Accent sweep on the stage top edge.
- Sounds: hover (`ui_move`), locked / taken (`ui_deny`), select and START
  (`ui_confirm`), BACK (`ui_back`), keyboard browse (`ui_move`).
- Existing showcase previews, stats bars, ability descriptions, cards and
  selection indicators are unchanged.

### 3.6 Multiplayer lobby

- Hero portrait per player card: 32 x 32 crop at (32, 21) of the hero's
  `idle_right` frame from `<hero>_frames.tres` (1:1 pixels), in a framed tile
  with a connection pip in the corner.
- `HOST` badge in a gold pill; pulsing `READY`, blinking `RECONNECTING...`,
  pulsing connection pip and a pulsing marker in the room code panel.
- Row text moved right to make room for the portrait; 10 Hz repaint for the
  pulses. Debug state adds `time`, `pulse` and `portraits`.

### 3.7 Game HUD

- New OBJECTIVE strip centred under the title line: pulsing diamond +
  `OBJECTIVE` + goal, counters line below. Mission goals: `ADVANCE ALONG THE
  BANDIT ROAD`, `CLEAR THE BANDITS IN THIS AREA`, `RESCUE THE WAITING
  VILLAGER`, `FACE RUSK, THE BANDIT CAPTAIN`, `DEFEAT RUSK, THE BANDIT
  CAPTAIN`; counters: `SEC 02/12  -  BANDITS 3  -  CIVILIANS 0/4`. The strip
  is hidden during briefing, story card, downed state and overlays.
- Top strip fixed: the controls hint is built to fit 306 px (items are dropped
  from the end when labels are too wide; `ESC PAUSE` is dropped on the default
  bindings, the pause screen still shows it), and the second line shows the
  mission title (`MISSION 1 - BANDIT TERRITORY`) or `ARENA FLOOR 1`. Before,
  the long subtitle ran under the status panel and the MENU button.
- Toasts (buff, pickup, shield, potion, warnings) moved to the bottom centre
  above the ability bar, so they never cover the objective strip, the boss
  bar or the MENU button.
- Pause menu labels: solo mission `RESUME` / `RESTART MISSION` / `ABANDON
  MISSION`, arena `RESUME` / `RESET ARENA` / `RETURN TO MENU`.
- Existing readouts unchanged: HP, mana, stamina, buffs, ability icons,
  cooldown numbers, potion count, boss bar with name / phase ticks / poise /
  state label; the online mission draws its own party frames (teammate HP,
  DOWNED, DISCONNECTED).

### 3.8 Mission interface

- Briefing, story card (mission introduction), Mission Success and MORE
  MISSIONS COMING SOON (Next Mission, Replay, Return to Main Menu) are kept
  with their pinned flows.
- **New: MISSION FAILED screen.** Pause → ABANDON MISSION opens it. It shows
  the title, `THE MISSION WAS ABANDONED`, the mission name, rows for time,
  section reached, bandits defeated and civilians rescued, a note that the run
  was not saved, and two buttons: `RETRY MISSION` (focus) and `RETURN TO MAIN
  MENU`. It plays the defeat jingle, stops music and ambience, locks the hero
  and logs a `mission_abandoned` progression event. RETRY MISSION rebuilds the
  mission, restarts the exploration cue and forest ambience, and shows the
  objective strip again.
- Solo gameplay rules are unchanged: the hero still revives when downed, so
  abandoning is the only way to end a run in defeat. The online mission keeps
  its own Mission Failed overlay, Retry, Return and next-mission vote.

### 3.9 Civilian interface

- Existing rescue indicators, `[F] ROPE` / `[F] RESCUE` / `RESCUED` prompts and
  labels, reward toast and reward pickup effects are kept.
- They now play sound: `rope_hit`, `rope_break` (rescue sound on rope break),
  `reward_granted` → `reward`, `civilian_rescued` → `rescue`, pickups →
  `pickup` / `buff` / `reward`.

### 3.10 Browser polish

- `app.gd`: fade-in transition from the navy backdrop on every screen change
  (0.24 s, not on the loading screen); `Audio.on_screen` per screen; F11
  toggles fullscreen; published state adds `audio` and `display`
  (`fullscreen`, `fullscreenToggles`, `viewport`, `window`, `stretchMode`,
  `aspect`), `version` 0.9.0, `phase` 9.
- Loading screen: `SOUND STARTS AFTER YOUR FIRST KEY PRESS OR CLICK` (changes to
  `AUDIO READY` after the gesture) inside the progress panel; `PRESS ENTER,
  CLICK OR GAMEPAD A`; version footer.
- `WebBridge`: debug targets `audio` and `app` added to the test queue.
- Stretch mode is still `canvas_items` with aspect `keep` (640 x 360 logical);
  the canvas fills the window at every size and the 16:9 picture is
  letterboxed on other aspect ratios.
- Controller: all 13 gameplay actions keep their keyboard, mouse and gamepad
  bindings (`tools/verify_input_map.gd` passes); `Settings.apply_input_map()`
  adds A / B and shoulder buttons to `ui_accept` / `ui_cancel` /
  `ui_focus_*`, and the built-in `ui_up/down/left/right` carry the D-pad and
  the left stick.
- Fixed a runtime error found during this phase:
  `UiKit.link_vertical_focus` / `link_horizontal_focus` typed their items as
  `Button`, which failed with the join-code `LineEdit` on the multiplayer
  menu; they now accept any `Control`.

## 4. Deliverable checklist (user request)

| # | Item | Status | Where |
| --- | --- | --- | --- |
| 1 | Main menu: background, title, buttons, hover effects, transitions, music | Done | `main_menu.gd`, `app.gd`, `audio_director.gd` |
| 2 | Character select: animated previews, hero info, stats, ability text, selection indicators, Start | Done (polish added; previews/stats/abilities already existed) | `character_select.gd` |
| 3 | Lobby: player cards, hero portraits, ready status, room code, connection status, host indicator | Done (portraits, host badge, pulses new) | `lobby_screen.gd` |
| 4 | HUD: HP, mana, ability icons, cooldowns, potion count, teammate HP, downed indicators, boss bar | Done (teammate HP / downed are in the online party frames; objective strip new) | `arena_hud.gd`, `mp_mission.gd`, `mission.gd` |
| 5 | Mission: introduction, objectives, Success, Failed, Next Mission confirmation, Replay, Return | Done (MISSION FAILED new; Next Mission confirmation in the online mission; solo shows MORE MISSIONS COMING SOON by design) | `mission.gd`, `mp_mission.gd`, `mission_progression.gd` |
| 6 | Civilian: rescue indicators, prompts, reward notification, pickup effects | Done (existing visuals kept, sounds added) | `mission.gd`, `mission_world.gd`, `arena_fx.gd` |
| 7 | Audio: menu / gameplay / combat / boss music, hero + enemy attacks, abilities, heal, shield, loot, rescue, death, victory, defeat, ambience | Done (51 WAVs, all cues wired) | `audio_director.gd`, `client/assets/audio/` |
| 8 | Browser: canvas scaling, fullscreen, responsive layout, audio activation, loading screen, keyboard, controller | Done (checked in the exported build) | `app.gd`, `loading_screen.gd`, `project.godot`, `settings.gd` |

## 5. Verification

### 5.1 Headless tests (Godot 4.8, `client/`)

| Suite | Command | Result |
| --- | --- | --- |
| Phase 9 (new) | `godot --headless --path . -s ../tools/test_phase9.gd` | **562 passed, 0 failed** |
| Phase 8 | `-s ../tools/test_phase8.gd` | 1210 passed, 0 failed |
| Phase 7 | `-s ../tools/test_phase7.gd` | 428 passed, 0 failed |
| Phase 6 | `-s ../tools/test_phase6.gd` | 528 passed, 0 failed |
| Phase 4 | `-s ../tools/test_phase4.gd` | 834 passed, 0 failed |
| Phase 3 | `-s ../tools/test_phase3.gd` | 1097 passed, 0 failed |
| Menu | `-s ../tools/test_menu.gd` | 40 passed, 0 failed |
| Combat | `-s ../tools/test_combat.gd` | 885 passed, 0 failed |
| Actions | `-s ../tools/test_actions.gd` | 151 passed, 0 failed |
| Terrain | `-s ../tools/test_terrain.gd` | 94 passed, 0 failed |
| Input map | `-s ../tools/verify_input_map.gd` | 13 actions, 26 events, defaults match |

`tools/test_phase9.gd` sections (562 checks):

| Section | Checks | Covers |
| --- | --- | --- |
| audio_assets | 203 | 51 files + imports, WAV headers (PCM, mono, 22050 Hz, 16-bit), durations, levels, loop seams, SFX id set, generator file |
| audio_director | 147 | locked state, gesture unlock, pending requests, music switching + fades, ambience, cues, jingles, per-screen music, all 43 SFX, throttle, every event → SFX mapping, debug state and debug commands |
| ui_sounds | 6 | `screen_base._wire_hover_focus`: focus, click, custom click, silent mode, hover focus |
| project_config | 14 | Audio autoload, version 0.9.0, viewport 640 x 360, stretch mode / aspect, nearest filter, keyboard / mouse / gamepad bindings, controller menu buttons |
| main_menu | 14 | menu music, focus FX fields, animation clock, footer hint, buttons, hover + click sounds |
| character_select | 13 | START pulse off / on, hover / select / back sounds, animation clock |
| lobby | 49 | portraits for 5 heroes (source, region, texture), pulse clock, full 4-player card drawing with host, ready and reconnect states |
| mission_interface | 65 | objective strip state (hidden in briefing and story card, goal + counters in play), pause labels, audio hooks, combat / exploration music switch, ABANDON → MISSION FAILED, RETRY MISSION, RETURN TO MAIN MENU, defeat jingle |
| app_shell | 51 | loading state, published state (version, phase, audio, display), transitions + fade, per-screen music for 8 screens, arena music and labels, F11 toggle, debug commands |

No SCRIPT ERROR and no leaked-instance warning in the Phase 9 run.

### 5.2 Browser pass (preview build, `https://yes-your-grace-4k28nh-preview.freebuff.site/?v=9`)

Real mouse and keyboard events in the Cloud browser; controller through the
test queue. Full data: [phase-9-browser-results.json](evidence/phase-9-browser-results.json).

- **Loading:** `readyToEnter` true, audio locked (`unlocked false`, 0 gestures);
  real click on ENTER THE HALL → `unlocked true`, 1 gesture, main menu with
  `menu` music requested and playing (`musicPlaying true`, `playingTrack
  menu`). Zero page errors.
- **Main menu:** focus on PLAY SOLO; hover moves focus to COMBAT ARENA and
  plays `ui_move`; ArrowDown / ArrowUp move focus (MULTIPLAYER / COMBAT
  ARENA); footer hint lists F11.
- **Fullscreen:** real F11 → `fullscreen true`, `fullscreenToggles 1`,
  `document.fullscreenElement` present; second F11 → `false`, toggles 2, no
  fullscreen element.
- **Window sizes:** 1280 x 720, 1024 x 768, 1600 x 500, 600 x 800 — canvas
  equals the window, logical viewport stays 640 x 360, 16:9 content is
  letterboxed, not stretched. Screenshots viewed.
- **Character select:** hover card 3 → stage plays the Berserker showcase
  (`showcase_right`, showcase flag, tag `ability`), `ui_move`; click → selected,
  START enabled + pulsing, `ui_confirm`. Arena mode: `SELECT A HERO` → pick →
  `ENTER ARENA`.
- **Mission:** briefing (objective hidden, labels RESUME / RESTART MISSION /
  ABANDON MISSION) → BEGIN → story card with explore music + forest ambience →
  play with objective `ADVANCE ALONG THE BANDIT ROAD`, `SEC 01/12  CIVILIANS
  0/4`, hints fit the top strip → teleport to the first wave: combat cue,
  `BANDITS 3`, `bow_shot` / `enemy_slash` / `enrage` sounds → fortress
  teleport: boss cue, `boss_roar`, cinematic name banner, `FACE RUSK...` →
  fight: boss bar with name, HP ratio 1, phase tick, state label, `DEFEAT
  RUSK...` → Escape: pause menu → click ABANDON MISSION: overlay `failed`,
  pause closed, objective hidden, buttons RETRY MISSION / RETURN TO MAIN MENU,
  event `mission_abandoned`, defeat jingle, music and ambience stopped → click
  RETRY MISSION: overlay none, `mission_1_explore`, explore music + forest
  ambience playing, section 1, objective back → pause, abandon, RETURN TO MAIN
  MENU: main menu, menu music playing.
- **Combat arena:** COMBAT ARENA → character select (arena mode) → pick
  Templar → ENTER ARENA: combat music playing, no ambience, hints fit; click →
  `swing_sword`; R + click → `shield_up`, mana 70 → 33, toast at bottom
  centre; pause labels RESUME / RESET ARENA / RETURN TO MENU; exit → main
  menu.
- **Controller:** A activates PLAY SOLO → character select; B goes back to the
  main menu; left stick moves the arena hero (x 517.9 → 689.9); X casts the
  primary attack; START pauses and resumes.
- **Screenshots viewed:** `phase-9-loading-1280x720.png`,
  `phase-9-main-menu-1280x720.png`, `phase-9-main-menu-hover-1280x720.png`,
  `phase-9-menu-1024x768.png`, `phase-9-menu-1600x500.png`,
  `phase-9-menu-600x800.png`, `phase-9-character-select-1280x720.png`,
  `phase-9-character-select-hover-1280x720.png`,
  `phase-9-character-select-selected-1280x720.png`,
  `phase-9-mission-briefing-1280x720.png`, `phase-9-mission-intro-1280x720.png`,
  `phase-9-mission-hud-1280x720.png`, `phase-9-mission-combat-1280x720.png`,
  `phase-9-mission-boss-intro-1280x720.png`, `phase-9-mission-boss-1280x720.png`,
  `phase-9-mission-pause-1280x720.png`, `phase-9-mission-failed-1280x720.png`,
  `phase-9-mission-retry-1280x720.png`, `phase-9-arena-1280x720.png`,
  `phase-9-arena-ability-1280x720.png`, `phase-9-arena-pause-1280x720.png`.

### 5.3 Not verified

- **Sound was not heard.** The evaluator has no audio output. Levels, mix and
  musical quality were not judged by ear; only file format, duration, level
  samples, loop seams, state and counters were checked.
- **Multiplayer lobby with live players was not opened in the browser** (no
  game server session in this pass). The card drawing code ran in the headless
  test with an injected 4-player room (host, ready, reconnecting, 4 different
  heroes) without errors; the portrait crop was previewed as an image
  (`docs/art/phase9_lobby_portraits.png`). Ready / connection / room code
  pulses were not seen in motion in a browser.
- **Online mission in the browser:** not played in this pass; its audio hooks
  and the unchanged Mission Failed / Retry / Return / next-mission flows are
  covered by the headless tests (`test_phase9.gd`, `test_phase6.gd`).
  `tools/test_mp_client.gd` needs a running game server and was not re-run.
- **Mission Success, Next Mission → MORE MISSIONS COMING SOON and the victory
  jingle** were not reached in the browser (unchanged flows pinned by
  `test_phase6.gd`; the victory jingle is checked in `test_phase9.gd`).
- **Some sounds were only checked headlessly:** `hall` ambience, `step`,
  `potion`, `chest_open`, `crate_break`, `pickup`, `rope_hit`, `rope_break`,
  `rescue`, `reward`, `boss_die`, `knife_throw`, `boss_whirl`, `boss_slam`,
  `rally`, `summon_horn`, `ice_blast`, `fireball_cast`, `hit_crit` (each plays
  in the headless audio director test and is mapped from its event).
  `armor_break` and `step` are generated and registered but have no live
  caller in the current code.

## 6. Remaining limits and placeholders

- Audio is synthesised (Mona-style chiptune: square / triangle / noise-like
  tones). It is not recorded music or voice. There is no voice acting, no
  music for the lobby / results screens other than the menu track, and no
  separate "gameplay" track besides `music_explore`, `music_combat`,
  `music_boss`.
- The procedural UI, HUD widgets, Combat Arena room, loot containers,
  overlays and proof screens listed in the [Asset Inventory](ASSET_INVENTORY.md)
  are unchanged from Phase 8 (still procedural, not production sprites).
- The solo mission still has no "game over by dying" state: the hero revives
  after a downed timer. MISSION FAILED is reached through ABANDON MISSION.
- The solo mission's Next Mission button still leads to MORE MISSIONS COMING
  SOON (only Mission 1 exists).
- The hall ambience (`ambience_hall`) is generated and registered but no screen
  requests it yet (there is no throne-room scene).
- Online party frames, the online Mission Failed overlay and the online Next
  Mission confirm vote were not re-styled in this phase (they already showed
  HP, mana, potions, DOWNED and DISCONNECTED).

## 7. Items for approval

1. Accept the synthesised audio set (51 WAVs, 5.0 MB, 16-bit mono 22050 Hz) and
   its mix defaults (music -4 dB, ambience -9 dB under the bus volumes).
2. Accept MISSION FAILED as the result of pause → ABANDON MISSION in the solo
   mission, with solo revive rules unchanged.
3. Accept the HUD top-strip change: `ESC PAUSE` is dropped from the top hint
   line when the bound labels do not fit (pause is still on the pause screen
   and `MENU` button), the mission subtitle line in the HUD is now just the
   mission title, and section / bandit / civilian counters moved into the
   OBJECTIVE strip. (`hud_subtitle()` still returns the full string for the
   pause title and the tests.)
4. Confirm that the lobby with live players and the online mission should be
   part of the Phase 10 browser pass (a server session is needed).
