# Phase 1 Report — Browser Foundation and Basic Gameplay

| Field | Value |
| --- | --- |
| Phase | 1 — Browser foundation, main menu and basic gameplay |
| Date | 2026-12-21 |
| Status | **Complete — awaiting approval** |
| Phase 2 | **Not started** |
| Evidence | [`docs/evidence/`](evidence) — see [§4](#4-tested-in-the-exported-browser-build) |

---

## 1. Summary

Phase 1 turns the Phase 0 Godot project into a playable browser prototype. The exported HTML5 build (Godot 4.8, single-threaded WebGL 2, Compatibility renderer) starts with a custom loading screen, opens a pixel-art main menu, and reaches a test level through Play Solo → character selection → Start Run. The level contains a placeholder "Knight" hero with responsive Metal Slug-style movement, a smooth side-scrolling camera with bounds and zoom, and placeholder platforms, obstacles, hazards and a layered background.

All Phase 1 acceptance checks were run in the **exported browser build**, served by the existing Phase 0 Node server and opened in Chromium. The Phase 0 proof scene, server, shared protocol, data and the 11 Phase 0 tests are untouched and still pass.

No combat, enemy, ability, loot, mission or multiplayer networking work was started. Those are later phases.

---

## 2. Deliverables Checklist

| # | Requirement | Status | Evidence |
| --- | --- | --- | --- |
| 1 | Working Godot HTML5 export that loads in a browser | Done | [phase-1-loading.png](evidence/phase-1-loading.png), [browser results](evidence/phase-1-browser-results.json) |
| 1 | Keyboard, mouse and controller input in the browser | Done | Movement, actions, menus and pause tested; controller tested with a simulated standard-mapping gamepad through the browser Gamepad API |
| 1 | Correct aspect ratio, crisp pixels, resize handling | Done | [phase-1-aspect-900x700.png](evidence/phase-1-aspect-900x700.png), [phase-1-main-menu.png](evidence/phase-1-main-menu.png) |
| 1 | Basic loading screen | Done | [phase-1-loading.png](evidence/phase-1-loading.png) |
| 2 | Pixel-art main menu: title, Play Solo, Multiplayer, Settings, Credits | Done | [phase-1-main-menu.png](evidence/phase-1-main-menu.png) |
| 2 | Play Solo opens character selection | Done | [phase-1-character-select.png](evidence/phase-1-character-select.png) |
| 2 | Multiplayer menu: Create Party, Join Party, Enter Room Code, Back | Done | [phase-1-multiplayer-menu.png](evidence/phase-1-multiplayer-menu.png), [notice](evidence/phase-1-multiplayer-notice.png), [code entry](evidence/phase-1-multiplayer-code.png) |
| 3 | Master, Music, SFX volume; fullscreen; keybinds; controller settings; local persistence | Done | [phase-1-settings.png](evidence/phase-1-settings.png), [rebound](evidence/phase-1-settings-rebound.png) |
| 4 | Placeholder hero: left/right, jump, variable jump, gravity, ground/platform collision, facing, idle/running/jumping/falling | Done | [test level](evidence/phase-1-test-level.png), [run](evidence/phase-1-test-level-run.png) |
| 5 | Side-scrolling camera: smooth tracking, bounds, zoom, multi-player-ready targets | Done | Browser results, camera section |
| 6 | Test level: ground, platforms, obstacles, background, camera scrolling | Done | [test level](evidence/phase-1-test-level.png) |
| 7 | Configurable actions with the specified defaults, no raw key codes in gameplay | Done | [phase-1-automated.txt](evidence/phase-1-automated.txt), runtime InputMap check |
| — | Phase 0 systems preserved, Phase 2 not started | Done | `server npm test` 11/11 pass; proof scene files unchanged |

---

## 3. Implemented

### 3.1 Browser build and project setup

- `client/project.godot`: name "Realmbreakers", version 0.2.0, main scene `res://scenes/app.tscn`, autoload `Settings`, logical viewport 640 × 360, stretch `canvas_items` with aspect `keep`, default texture filter Nearest, pixel snap, Web renderer GL Compatibility, 11 input actions persisted.
- `client/export_presets.cfg`: Web preset, single-threaded, `include_filter="data/*.json"` so the canonical data reaches the browser build.
- `tools/sync_client_data.mjs`: copies the 7 files from `shared/data/` to `client/data/` (gitignored generated copy).
- Export output: `client/build/web/` (index.html 5.3 KB, index.js 283 KB, index.pck 259 KB, index.wasm 32.0 MB, index.png 21 KB; `client/build/` is ignored).

### 3.2 App shell, loading and navigation

- `client/src/app.gd` (`scenes/app.tscn`): root screen manager with the screens `loading`, `main_menu`, `character_select`, `multiplayer`, `settings`, `credits`, `test_level`, plus the unchanged Phase 0 proof scene.
- `client/src/ui/loading_screen.gd`: pixel loading bar and status lines driven by real startup progress (5 hero records loaded, audio buses prepared); Enter, mouse click or controller A enters the menu.
- `client/src/ui/main_menu.gd` + `client/src/ui/pixel_hall_backdrop.gd`: torchlit pixel-art hall with banners, hero silhouettes and the game logo; PLAY SOLO, MULTIPLAYER, SETTINGS, CREDITS.
- `client/src/ui/character_select.gd` + `hero_card.gd`: reads `heroes.json` through `client/src/data/hero_data.gd`; five cards (Archer, Templar, Berserker, Healer, Mage) with procedural pixel puppets (`client/src/core/hero_puppet.gd`), role, HP/DMG/MANA bars, the two ability names per hero and a detail panel; START RUN / Enter loads the test level with the selected hero.
- `client/src/ui/multiplayer_menu.gd`: preliminary interface only. Create Party and Join Party show a "Phase 5" notice; Enter Room Code opens a 6-character input (A–Z, 0–9, uppercased, separators stripped) with validation messages; Back returns to the main menu. No networking.
- `client/src/ui/credits_screen.gd`: credits panel with the placeholder-art statement.
- `client/src/core/ui_kit.gd`: shared pixel UI kit (deep navy panels, antique gold accents, 1 px borders, Silkscreen font, hard shadows, slider and LineEdit styling).
- `client/src/core/web_bridge.gd`: browser-to-Godot debug bridge used only for verification (`window.__realmbreakers` state JSON pushed every 0.05 s and on navigation; `window.__realmbreakersTestQueue` for injected events) and canvas context-menu suppression.

### 3.3 Settings and input

- `client/src/autoload/settings.gd` (`Settings`) and `client/src/ui/settings_menu.gd`:
  - **Audio:** Master, Music, SFX sliders (0–100, step 1; defaults 100 / 80 / 80) mapped to AudioServer buses Master, Music and SFX (Music and SFX buses are created at startup).
  - **Display:** Fullscreen toggle (requested from the button handler; on web a saved state is re-applied after the first user gesture) and Camera Zoom slider (1.0–2.0, step 0.05, default 1.0).
  - **Keyboard & mouse:** 11 bindings, click to capture then press a key or mouse button. Physical key codes are stored; Esc cancels capture; a key or button already in use swaps the two actions; RESET restores all default bindings.
  - **Controller:** Gamepad Input ON/OFF (removes or restores every joypad event on gameplay and built-in UI actions), Stick Deadzone slider (0.1–0.8, step 0.01, default 0.35), detected controllers status (`PAD: NONE` when none). Controller defaults are fixed in Phase 1.
  - **Persistence:** web `localStorage` key `realmbreakers.settings.v1` (synchronous, survives reload); desktop `user://settings.cfg`. Every change saves immediately.
- Runtime InputMap is rebuilt from the saved bindings at startup and on every change, so gameplay scripts read only logical actions.
- **Phase 1 default bindings** (also written to `project.godot`):

| Action | Keyboard / mouse | Controller (standard mapping) |
| --- | --- | --- |
| Move Left / Move Right | `A` / `D` | Left stick left / right |
| Jump | `Space` | A / Cross |
| Crouch | `S` | Left stick down |
| Aim Up | `W` | Left stick up |
| Primary Attack | Left mouse button | X / Square |
| Use Ability | Right mouse button | Y / Triangle |
| Use Potion | `Q` | LB / L1 |
| Revive | `E` | RT / R2 |
| Interact | `F` | RB / R1 |
| Pause | `Esc` | Start |

- `tools/apply_input_map.gd` and `tools/verify_input_map.gd` were updated from the 13 Phase 0 placeholders to these 11 actions (22 events). Running the verifier prints `Input map OK: 11 actions, 22 events, defaults match Phase 1`.
- Built-in UI actions follow the controller switch and deadzone. Because Godot's default `ui_accept` / `ui_cancel` have no controller buttons, `Settings` adds A = confirm and B = cancel (plus LB/RB = previous/next focus) while controller input is enabled, and sets all joypad UI events to any device.

### 3.4 Placeholder hero

`client/src/gameplay/placeholder_hero.gd` — a `CharacterBody2D` drawn procedurally as a placeholder knight (all art in this phase is placeholder):

- Run 160 px/s, crouch 72 px/s, aim-up slow walk, ground acceleration 1500 / deceleration 1900, air control 1150 / 500, gravity 1150, max fall 460.
- Variable-height jump: launch −360, releasing Jump early cuts upward speed to −110 (full apex about 56–59 px, about 0.62 s air time).
- Jump buffer 0.12 s, coyote time 0.10 s, max fall speed, facing direction, states idle / run / jump / fall / crouch / aim-up, and action feedback for Primary Attack, Use Ability, Use Potion, Revive and Interact.
- Collision with solid ground, blocks, platforms and one-way wooden decks; crouch + jump drops through a one-way deck (0.24 s drop window); a low block stops a standing hero and allows a crouch.
- Press edges (jump, attack, ability, potion, revive, interact, aim up, crouch) are captured from input events in `_input`, so a tap shorter than one physics frame is never lost.
- No key codes appear in gameplay scripts; all input uses the logical actions.

### 3.5 Camera

`client/src/gameplay/camera_rig.gd` — a `Camera2D` rig:

- Smooth exponential follow (7.0 smoothing) with a small facing/velocity look-ahead and vertical anchor.
- Hard world bounds (manual clamp plus Camera2D limits), configured by the level to x 0–1920, y 0–360.
- Zoom 1.0–2.0 in 0.05 steps from Settings; pixel-crisp rendering (nearest filter, rounded visual positions).
- `set_targets(Array)` already frames several targets (centroid + horizontal spread). Phase 1 registers one target; this is the structure for later multiplayer.

### 3.6 Test level

`client/scenes/mission/test_level.tscn` + `client/src/gameplay/test_level.gd`, `test_backdrop.gd`, `test_hud.gd`:

- 1920 × 360 hand-built placeholder course defined in the `SOLIDS` / `ONE_WAY` arrays: ground split by a 72 px fall pit (x 760–832), two floating platforms, a raised terrace with a column stub, stepped barricades, a crate, a barrel, three one-way wooden decks, boundary walls, braziers and signposts.
- Three-layer parallax sunset backdrop with mountains, treeline and foreground.
- Placeholder HUD: hero label (`HERO: BERSERKER (PLACEHOLDER KNIGHT)`), state, facing, position, speed, camera center, zoom, jump/fall/action counters, last-action line, binding hints and an in-game MENU button.
- Pause overlay: RESUME, RESPAWN and RETURN TO MENU buttons with keyboard and controller focus navigation. `Esc` / Start opens and closes; respawn returns the hero to the spawn point.
- Falling into the pit respawns the hero at x = 80 and increments the fall counter.

### 3.7 Fixes made during browser testing

- Short taps (key or mouse down and up inside one frame) were missed by polling `is_action_just_pressed` in `_physics_process`; switched to event-driven press edges.
- Controller A/B did not confirm or cancel in menus because Godot's built-in UI actions had no controller buttons; added them in `Settings`.
- The in-game MENU button no longer takes keyboard focus, so Space (Jump) or controller A (Jump) never pauses the game by activating a focused button.

---

## 4. Tested in the Exported Browser Build

Page: `https://pv-5a1485a9f370-agent37-a62ad9ee-511f-4542-b166-a6d3515f74c7.freebuff.site/` (HTTPS, served by the Phase 0 Node server from `client/build/web`), Chromium in the Freebuff cloud browser, viewport 1280 × 720 unless stated. Full numeric results are in [docs/evidence/phase-1-browser-results.json](evidence/phase-1-browser-results.json).

### 4.1 Automated checks

- `tools/verify_input_map.gd`: `Input map OK: 11 actions, 22 events, defaults match Phase 1`.
- `node tools/sync_client_data.mjs`: 7 files (46,843 bytes) synced; copies match `shared/data/` byte for byte.
- `cd server && npm test`: **11 passed, 0 failed** (Phase 0 contract and data tests; Phase 0 intact).
- Godot headless boot of the app scene: 0 script errors.
- Web export: completed with `[DONE] savepack`, no errors.

Output: [docs/evidence/phase-1-automated.txt](evidence/phase-1-automated.txt).

### 4.2 Browser checks (final build)

| Area | Check | Result |
| --- | --- | --- |
| Loading | Progress reaches 100%, roster 5, ENTER THE HALL click, Enter key, controller A | Pass |
| Main menu | Four buttons render; arrow keys and D-pad move focus; Enter / A activates; focus returns to PLAY SOLO | Pass |
| Multiplayer | Create / Join notices; Enter Room Code: `ab12-cd9` → `AB12CD` → "ROOM AB12CD - JOINING ARRIVES IN PHASE 5."; `Z9` → "ENTER A 6-CHARACTER CODE (A-Z, 0-9)."; Esc and controller B return | Pass |
| Settings | Sliders update buses and save; fullscreen enters and leaves browser fullscreen; rebinding Jump → K (+ swap on conflict, mouse capture, Esc cancel, RESET); gamepad OFF removes all joypad events and ON restores them; deadzone updates; camera zoom applied | Pass |
| Persistence | After reload: `loadedFromStorage: true`, Jump = K, Master 29, Music 24, SFX 71, Zoom 1.4, Deadzone 0.30 restored; in the level Space did not jump and K did; defaults restored and persisted after reset | Pass |
| Credits | Opens from the menu, Esc / BACK returns | Pass |
| Solo flow | PLAY SOLO → 5 heroes from `heroes.json` → ArrowRight ×2 selects Berserker → Enter starts the level as Berserker | Pass |
| Movement | Run 160 px/s, facing flips, idle after release, crouch, aim up, jump, fall | Pass |
| Collision | Crate stops run at x = 204; jump clears crate + barrel; lands platform 1 y = 275.9, platform 2 y = 231.9, one-way deck y = 271.9; crouch + jump drops through the deck to y = 320; pit fall respawns at x = 80 with falls = 1 | Pass |
| Variable jump | 45 ms tap rise 42.3 px vs 400 ms hold rise 59.0 px (injected controller button; see note in results) | Pass |
| Actions | `Q` Potion, `E` Revive, `F` Interact, `W` Aim Up, `S` Crouch, LMB Primary Attack, RMB Use Ability; context menu disabled | Pass |
| Camera | Spawn center (320, 180) clamped; followed the hero 350 → 447 → 561 → 587 → 670 → 698 on the ground; at zoom 1.4 view 457.1 × 257.1 and spawn center clamped to (229, 231); at zoom 1.25 vertical follow moved 216 → 202 | Pass |
| Pause | Esc and Start open; RESUME, RESPAWN, RETURN TO MENU work with mouse, keyboard and controller; hero stays frozen while paused | Pass |
| Controller | Simulated standard gamepad through the browser Gamepad API: A jump/confirm, B back, X attack, Y ability, LB potion, RB interact, RT revive, Start pause, D-pad focus, left stick run; GAMEPAD INPUT OFF disables it | Pass |
| Resize / aspect | 1280 × 720 fills at 16:9; 900 × 700 letterboxes the 640 × 360 view with black bars, no stretch; input stayed responsive after resize | Pass |
| Console | Full walkthrough on the final build: 0 console errors, 0 console warnings; page load only shows a harmless `/favicon.ico` 404 and Chromium WebGL ReadPixels performance warnings | Pass |

### 4.3 Screenshots (`docs/evidence/`)

- [phase-1-loading.png](evidence/phase-1-loading.png) — loading screen at 66%
- [phase-1-main-menu.png](evidence/phase-1-main-menu.png) — main menu
- [phase-1-multiplayer-menu.png](evidence/phase-1-multiplayer-menu.png), [phase-1-multiplayer-notice.png](evidence/phase-1-multiplayer-notice.png), [phase-1-multiplayer-code.png](evidence/phase-1-multiplayer-code.png), [phase-1-multiplayer-code-invalid.png](evidence/phase-1-multiplayer-code-invalid.png)
- [phase-1-settings.png](evidence/phase-1-settings.png), [phase-1-settings-rebound.png](evidence/phase-1-settings-rebound.png)
- [phase-1-character-select.png](evidence/phase-1-character-select.png), [phase-1-character-select-selected.png](evidence/phase-1-character-select-selected.png)
- [phase-1-test-level.png](evidence/phase-1-test-level.png), [phase-1-test-level-run.png](evidence/phase-1-test-level-run.png)
- [phase-1-pause.png](evidence/phase-1-pause.png)
- [phase-1-credits.png](evidence/phase-1-credits.png)
- [phase-1-aspect-900x700.png](evidence/phase-1-aspect-900x700.png)

### 4.4 Not tested or not available

- **Physical controller:** no controller was attached to the cloud VM. Controller support was tested with a simulated standard-mapping gamepad fed through the browser's real Gamepad API path (`navigator.getGamepads`), which exercises the same engine input path but not real hardware, non-standard mappings or trigger sensitivity.
- **Audio output:** Phase 1 contains no music or sound files. Volume sliders were verified through AudioServer bus decibel values, not by listening.
- **Fullscreen:** verified in Chromium only.
- **Camera right bound:** bounds are enforced by clamping and were observed holding at the left and bottom edges; the far right end of the level was not reached in the browser run.
- **Touch input:** not a Phase 1 requirement.

---

## 5. Outstanding by Design (Not Phase 1 Scope)

- Combat, damage, HP/mana, abilities, buffs, projectiles, enemies and Rusk: Phase 2 and later.
- Real hero sprites and animation: all art is placeholder. Every hero uses the same placeholder Knight; the selected hero id and name are shown in the HUD and the character-select puppets are simple procedural drawings.
- Multiplayer networking, rooms and lobbies: Phase 5. The multiplayer menu only shows Phase 5 notices.
- Mission 1, levels, loot, potions, buffs and progression: later phases. The test level is not Mission 1.
- Music, sound effects, final UI polish and final fonts/assets beyond the Silkscreen font: Phase 9.
- Localization, touch controls, gamepad remapping (controller defaults are fixed in Phase 1; only ON/OFF and deadzone are configurable).

---

## 6. Design Decisions

1. **Phase 1 controls differ from the long-term Game Design table.** The requested Phase 1 defaults are implemented (Move `A`/`D`, Jump `Space`, Crouch `S`, Aim Up `W`, Primary LMB, Ability RMB, Potion `Q`, Revive `E`, Interact `F`, Pause `Esc`). The Game Design §3 table now lists these Phase 1 values and notes the later-phase actions. All 11 actions are remappable.
2. **RESET resets bindings only.** The button sits in the Keyboard & Mouse panel and reports "DEFAULT BINDINGS RESTORED." Sliders keep their values.
3. **Controller A/B for menus.** Added as built-in UI confirm/cancel while controller input is enabled, because Godot's default `ui_accept` / `ui_cancel` have no controller buttons.
4. **In-game MENU button has no keyboard focus.** Prevents Space / controller A (Jump) from activating it during play. Pause stays on Esc / Start or a mouse click.
5. **Camera zoom starts at 1.0.** At zoom 1.0 the 360 px view height equals the level height, so the camera is fixed vertically and scrolls horizontally; zooming in (up to 2.0) gives vertical follow. Integers views stay pixel-crisp.
6. **Test level geometry lives in code** (`SOLIDS`, `ONE_WAY`, `BRAZIERS` arrays) for Phase 1. Level data moves to `shared/levels/` in Phase 6.
7. **Selected hero is cosmetic in Phase 1.** The level receives the hero id/name, shows it in the HUD, and keeps Phase 2+ hero stats out of scope.
8. **Browser debug bridge.** `window.__realmbreakers` and the test queue exist for automated verification only and do not affect play.

---

## 7. Risks and Notes for Later Phases

- **Single-threaded export:** the build keeps the single-threaded Web export (`index.wasm` 32 MB). Hosting must send the correct MIME types and allow shared-memory-free operation; the Phase 0 static server already serves it.
- **No audio assets yet:** the Music and SFX buses exist and persist volume, but there is nothing to hear until Phase 9 (or earlier placeholder sounds if approved).
- **Physical controller testing:** run a quick hardware pass (Xbox-style and PlayStation-style pads) before Phase 5, especially for triggers (RT = Revive) and D-pad focus.
- **Pause key conflict:** `Esc` cancels binding capture in Settings and pauses during play; the two contexts do not overlap.
- **One-way platforms:** drop-through is crouch + jump; this is placeholder behaviour and can change when Mission 1 traversal is designed.
- **HUD text length:** the hint line lists the current bindings dynamically (`_refresh_hints`), so it stays readable after remapping in English. Re-check layout when translations or more actions arrive.

---

## 8. Phase 2 Readiness

Phase 2 (combat, statistics and ability framework) has **not** started. Ready entry points:

- Logical input actions and press-edge capture already cover attack, ability, potion, revive and interact.
- `client/src/gameplay/` holds the hero and camera that Phase 2 can extend; hero stats come from `shared/data/heroes.json` through the generated `client/data/` copy.
- The Phase 0 `LocalSession` / `RemoteSession` boundary and server protocol are untouched and tested.

---

## 9. Approval Gate

Phase 1 is complete and awaiting written approval. Phase 2 starts only after that approval.

Open questions for the approver:

1. Confirm the Phase 1 control defaults (LMB primary, RMB ability, `E` revive, `F` interact) stay the long-term defaults, or whether Phase 2 returns to the earlier `J`/`K`/`L` layout.
2. Confirm RESET should restore bindings only, or also reset volumes, zoom and deadzone.
3. Confirm the test level may be replaced by the Phase 2 combat arena instead of being kept as a sandbox.
