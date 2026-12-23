# Phase 3 Report — Hero Roster and Character Selection

| Field | Value |
| --- | --- |
| Date | 2026-12-21 |
| Build | Web export, `0.4.0`, phase label "PHASE 3 PROTOTYPE" (`index.pck` 1,556,700 bytes) |
| Scope | Five playable heroes (Archer, Templar, Berserker, Healer, Mage), animated character selection screen, hero HUD abilities and cooldowns, Mission 1 solo entry slice |
| Status | **Complete — awaiting approval. Phase 4 has not started.** |
| Evidence | [`docs/evidence/`](evidence) (`phase-3-*`), automated logs and browser results listed in §5 and §6 |

## 1. Summary

- All five heroes are playable in the exported browser build with their own statistics, primary attack, right-click ability, animations, visuals and data.
- The character selection screen was rebuilt: animated 3× showcase stage, hovering highlights a card, plays its showcase loop and shows role, HP, Damage, Mana, primary attack, ability name and ability explanation; clicking selects with a gold frame, check badge, stage ribbon, footer confirmation and an enabled Start button.
- Start in Solo loads Mission 1 ("Bandit Territory"): briefing overlay, then the forest trail slice with the solo player and six practice targets.
- Hero HUD shows the hero's primary and ability slots with mana cost, cooldown overlay and active buff bars.
- Verified: 1082 headless Phase 3 checks, 885 Phase 2 combat regression checks, 13 server tests, data validation, input map check, and browser runs of all five heroes in the Web build (§6).
- No shared data or server code was changed in this phase. Phase 4 was not started.

### Data-rule substitution (from the 2026-12-21 rules)

The prompt text for this phase was written before the 2026-12-21 rules update in [Game Design §3.2/§4](GAME_DESIGN.md#3-controls) and [Roadmap Phase 3](DEVELOPMENT_ROADMAP.md). The data rules supersede the prompt, and `shared/data/heroes.json` already contained them:

| Prompt wording | Implemented per data rules |
| --- | --- |
| Templar ability "SHIELD BLOCK" (raises shield, blocks, restricts movement and attacking) | **Shield** (`shield`, right click): instant temporary shield on the Templar or an aimed ally (60 absorb, 6 s, 40 mana, 11 s cooldown). "Shield Block" was removed on 2026-12-21. |
| Healer ability 1 "HEALING" (selected teammate) and ability 2 "SHIELD BUBBLE" (selected teammate) | **Radiant Bolt** (left click, short-range 280 px magic bolt, never heals allies) and **Heal** (right click, restores 30 HP to every living ally inside a 100 px area at the cursor within 480 px, including the Healer). Single-target Healing and Shield Bubble were removed on 2026-12-21. |
| Every hero: primary attack + ability | Consistent with the data rules: every hero has a left-click primary aimed at the cursor and one right-click ability on a cooldown. |

Everything else in the hero roster follows the prompt exactly.

## 2. Deliverables Checklist

### 2.1 Hero roster

All values come from `shared/data/heroes.json` (no hero constants in code).

| Hero | Role | HP | Damage | Mana (regen) | Speed | Attack interval | Defence | Crit | Primary (left click) | Ability (right click) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Archer | Long-range damage | 90 (lowest) | 14 | 80 (6) | 250 (fastest) | 0.38 s (fastest) | 0 | 20% (highest) | **Longbow Shot**: arrow 720 px/s, range 620 px (longest) | **Volley**: 35 mana, 10 s, 0.25 s cast, area at cursor (max 420 px), radius 170, 5 ticks × 10 dmg |
| Templar | Defensive frontline | 170 (highest) | 18 | 70 (5) | 205 (slowest) | 0.55 s | 25% (highest) | 5% | **Sword Slash**: 100° melee arc, range 84 | **Shield**: 40 mana, 11 s, 0.3 s cast, 60 absorb for 6 s (self or aimed ally) |
| Berserker | Aggressive melee damage | 150 | 23 (highest) | 60 (6) | 230 | 0.42 s | 10% | 10% | **Dual Axe Swing**: 100° arc hitting several targets, range 80, knockback 110 | **Enrage**: 30 mana, 18 s, 6 s buff: +40% damage, +35% attack speed, +10% move speed, gold/orange aura VFX, HUD buff bar |
| Healer | Support | 115 | 11 (lowest) | 120 (8, highest) | 215 | 0.6 s | 5% | 5% | **Radiant Bolt**: 520 px/s, range 280 px, magic damage, never heals allies | **Heal**: 40 mana, 10 s, 0.35 s cast, 30 HP to allies in a 100 px area at the cursor within 480 px |
| Mage | Ranged magic and crowd control | 100 | 20 | 110 (8) | 210 | 0.62 s | 0 | 10% | **Fireball**: projectile 430 px/s, range 520 px, 16 px splash | **Ice Blast**: 45 mana, 12 s, 0.45 s cast, area at cursor (max 380 px), radius 150, 16 dmg, freeze 3 s, 30% slow, freeze immunity 6 s |

Freeze rules verified: frozen enemies cannot move or attack; a frozen enemy gets 6 s freeze immunity after the freeze ends, so repeated freezing cannot lock a target (bosses get a 30% slow instead).

### 2.2 Animations and visual identity

| Item | Where | Verified |
| --- | --- | --- |
| Sprite hero renderer (SpriteFrames per hero, feet pivot (48, 88), integer scales) | `client/src/core/hero_sprite.gd`, sets in `client/assets/sprites/heroes/<hero>/<hero>_frames.tres` | Headless + Browser |
| Gameplay animation driver (idle, run, attack, cast, ability, hurt, downed, revive, victory, jump/fall) | `client/src/core/hero_anim_driver.gd`, used by arena and mission | Headless + Browser screenshots |
| Showcase loop per hero: `showcase` set when present, else composed idle → attack → ability | `HeroSprite.showcase_steps_for`, used by stage (3×) and cards (1×) | Headless + Browser |
| Unique accent colours from `heroes.json` (green, gold, orange, teal, blue) in cards, stage, halo and FX | `hero_card.gd`, `showcase_stage.gd`, `arena_fx.gd` | Browser screenshots |
| Enrage aura (ring, glow, rising sparks) and HUD buff bar | `arena_fx.gd` (`_draw_enrage_aura`), `arena_hud.gd` | Browser (`phase-3-mission1-berserker-enraged-attack.png`) |
| Frozen enemy ice-block render, ice ring, thaw | `arena_fx.gd` | Browser (`phase-3-mission1-mage-ice-blast.png`) |
| Fallback to the procedural `HeroPuppet` if a sprite set is missing | arena, mission, stage, card | Headless |

### 2.3 Character selection screen

| Requirement | Behaviour | Verified |
| --- | --- | --- |
| All five heroes shown | Five 68 × 96 cards (portrait, name, ability name) from the roster data; adding a hero to data adds a card | Headless + Browser |
| Animated preview | Large 260 × 286 stage on the left: 3× hero sprite with showcase loop, accent halo, floor, name + role ribbon, state ribbon; every card also animates | Headless + Browser |
| Hover: highlight hero | Gold frame + top pin on the hovered card, preview cursor moves | Headless + Browser (each of the five) |
| Hover: showcase animation | Stage plays the hovered hero's showcase loop | Headless + Browser |
| Hover: role, HP, Damage, Mana | Role on the stage ribbon; HP/Damage/Mana numeric + bars in the info panel | Headless + Browser |
| Hover: primary attack, ability name, ability explanation | Info panel: primary name + LEFT CLICK + description; ability name + RIGHT CLICK + mana/cooldown tag + description | Headless + Browser |
| Prominent preview | Stage is the largest element (260 × 286 of the left third), followed by the 356 × 182 info panel | Browser screenshots |
| Click: highlight selection | Thick gold frame, corner pins, check badge, `SELECTED` label, `victory` pose when not hovered | Headless + Browser |
| Click: clear confirmation | Stage ribbon "SELECTED - READY TO START", footer notice "<HERO> SELECTED - PRESS START", START label changes to `START MISSION 1` | Headless + Browser |
| Start enabled only after a pick | START disabled with label `SELECT A HERO` until a hero is selected | Headless + Browser |
| Start in Solo → Mission 1 | Emits navigation to the mission scene with `missionId` `mission_1_bandit_territory` | Headless + Browser |
| Solo spawns one player | Mission briefing lists `SOLO - 1 PLAYER - HERO: ...`; mission state `players` has one entry, `spawnedPlayers` = 1 | Headless + Browser |
| Built for multiplayer reuse | `HeroSelection` model: 1..4 slots, active slot, unique-by-default picks, duplicate override, `all_ready`, `start_payload(mode, mission_id)`; screen modes `solo` ("START MISSION 1"), `arena` ("ENTER ARENA"), `multiplayer` ("READY"), payload `slotCount`, `playerNames`, `allowDuplicateHeroes` | Headless (2 and 4 slots, duplicate rule, READY state) |
| Duplicate heroes configurable | `balance.json -> rules.allowDuplicateHeroes` (default `false`, per the Phase 10 uniqueness rule) with per-launch payload override; when duplicates are allowed a taken hero stays pickable and cards are not locked | Headless |
| Keyboard | Left/Right browse preview, Enter selects previewed hero then starts, Esc back | Headless |

Screen modes: `solo` is the default for PLAY SOLO; `arena` comes from the main menu COMBAT ARENA button (select a hero, then ENTER ARENA); `multiplayer` is ready for the Phase 5 lobby to launch with the shared interface (the Phase 1 multiplayer menu shell is unchanged).

### 2.4 Mission 1 entry slice (Solo)

| Item | Behaviour | Verified |
| --- | --- | --- |
| Data source | Loads `mission_1_bandit_territory` from `shared/data/missions.json` (name, chapter, briefing text, 10 roadmap sections, playable section `forest_trail`, spawn 96, size 1600 × 360) | Headless + Browser |
| Briefing overlay | Chapter, mission name, hero + role line, briefing text, 10-section roadmap with FOREST TRAIL marked, Phase 3 slice note, BEGIN MISSION / CHANGE HERO / MAIN MENU | Browser (`phase-3-mission1-briefing.png`) |
| Stage | 1600 × 360 forest trail reusing the arena world/FX/camera/hero controller/HUD; six practice targets from `training.json` dummies (five training dummies, one sparring dummy) | Headless + Browser |
| Play | Walk, jump, primary, ability, potion and pause work with the selected hero; pause → MAIN MENU; CHANGE HERO returns to the selection screen in solo mode | Browser |
| Not in this phase | Bandit enemies, civilians and the full level are Phase 4/6. The slice has practice targets only. | — |

### 2.5 Hero HUD

| Item | Behaviour | Verified |
| --- | --- | --- |
| HP and mana | Name, HP bar, mana bar, numbers; `+N SHIELD` when a shield pool is active | Browser (Templar "+52 SHIELD") |
| Primary slot | Icon, name, `LMB`, `FREE` or cost, cooldown overlay + seconds while cooling down | Browser (all five) |
| Ability slot | Icon, name, `RMB`, mana cost or `NEED N`, cooldown overlay + seconds, ready marker | Browser (all five; e.g. VOLLEY 8.0, SHIELD 6.5, ENRAGE 16, HEAL 8.9, ICE BLAST 11) |
| Buff bar | Buff name + remaining seconds under the HP panel (Enrage) | Browser |
| Contextual text | Top hint (controls + mission name via `hud_subtitle()`), potion count, aim hint, toast (e.g. `HEAL +10 HP`), pause title/exit label via HUD hooks | Browser |

## 3. Data and Server Changes

- **None.** `shared/data/heroes.json`, `buffs.json`, `balance.json`, `missions.json`, `training.json` and the server are unchanged since the Phase 2 acceptance. `rules.allowDuplicateHeroes` was already `false` in `balance.json`.
- `client/src/data/hero_data.gd`: added `load_missions()` and `mission_by_id()` so the mission scene reads `missions.json`.
- Version/phase labels updated to `0.4.0` / phase 3 in `project.godot`, `app.gd`, main menu, settings, credits, loading.

## 4. Code Added or Changed

### 4.1 New

- `client/src/core/hero_sprite.gd` — sprite hero renderer (playback + showcase + data-driven showcase steps).
- `client/src/core/hero_anim_driver.gd` — maps combat/hero state to sprite animations.
- `client/src/ui/hero_selection.gd` — selection model (slots, duplicate rule, readiness, start payload).
- `client/src/ui/showcase_stage.gd` — animated showcase stage with ribbons and ability pulse.
- `client/src/ui/hero_card.gd` — rewritten animated hero card (portrait, states, frames, badge).
- `client/src/mission/mission.gd`, `client/src/mission/mission_world.gd`, `client/scenes/mission/mission.tscn` — Mission 1 solo slice (briefing + forest trail stage with practice targets).
- `tools/test_phase3.gd` — Phase 3 headless suite (11 sections).

### 4.2 Changed

- `client/src/ui/character_select.gd` — rewritten around the new selection model, layout, keyboard, confirmation and modes; debug state keys from Phase 1/2 kept.
- `client/src/arena/arena.gd` — sprite heroes via `HeroSprite` + `HeroAnimDriver` (falls back to `HeroPuppet`), debug keys `heroSprite`/`heroAnim`/`camera`.
- `client/src/arena/arena_fx.gd` — sprite hero drawing, enrage aura.
- `client/src/arena/arena_hud.gd` — optional hooks `hud_hint2`, `hud_subtitle`, `hud_title`, `hud_reset_label` (defaults keep Phase 2 text).
- `client/src/arena/arena_hero.gd` — `snap_to(position)`.
- `client/src/app.gd` — `mission` screen, COMBAT ARENA now goes to the selection screen in arena mode, `players` published, version/phase.
- `client/src/data/hero_data.gd`, menu scripts, `client/project.godot` — as in §3.

### 4.3 Design decisions recorded here

- **Mission 1 runtime**: a new lightweight mission scene was added instead of overloading the arena, because Mission 1 needs a briefing, a forest trail and (later) Phase 4 enemies. It reuses the arena world drawing helpers, FX layer, camera, hero controller and HUD, and keeps Phase 2's arena scene intact for regression.
- **Showcase loop from data**: the stage uses the `showcase` animation from each hero's SpriteFrames; if a set has no such animation it composes idle → attack_primary → ability animation.
- **Selection geometry**: the stage is 260 × 286 and cards are 68 × 96 so names and ability labels fit without clipping (found during browser review, see §6.6).

## 5. Evidence Index

| File | Content |
| --- | --- |
| `docs/evidence/phase-3-tests.txt` | Full output of `tools/test_phase3.gd` (11 sections, 1082 checks) |
| `docs/evidence/phase-3-combat-regression.txt` | Phase 2 combat suite, input map check, headless scene boot |
| `docs/evidence/phase-3-server-tests.txt` | `npm test` and `npm run validate:data` output |
| `docs/evidence/phase-3-browser-results.json` | Values read from the Web build during the browser runs |
| `docs/evidence/phase-3-*.png` | Browser screenshots (list in §6.5) |

## 6. Testing

### 6.1 Automated checks (run on the final code)

| Suite | Result | Log |
| --- | --- | --- |
| Phase 3 headless suite (`tools/test_phase3.gd`) | **1082 passed, 0 failed** | `phase-3-tests.txt` |
| Phase 2 combat regression (`tools/test_combat.gd`) | **885 passed, 0 failed** | `phase-3-combat-regression.txt` |
| Input map check (`tools/verify_input_map.gd`) | 11 actions, 22 events, defaults match Phase 1 | `phase-3-combat-regression.txt` |
| Server tests (`npm test`) | 13 passed, 0 failed | `phase-3-server-tests.txt` |
| Data validation (`npm run validate:data`) | Valid: 5 heroes, 10 abilities, 5 enemy archetypes, 6 buffs, 4 loot containers, 4 loot tables, 1 civilian type, 1 mission | `phase-3-server-tests.txt` |
| Headless scene boot (`combat_arena.tscn`, `mission.tscn`) | Boot with no script errors | `phase-3-combat-regression.txt` |

Phase 3 suite sections (all on the real data, combat engine and scenes):

| Section | Checks | Covers |
| --- | --- | --- |
| roster_configuration | 401 | Five heroes with required roles, unique stats, primary + ability in `primary`/`ability1` slots, ability kinds/targeting/VFX/animation, SpriteFrames set with every needed animation, showcase steps, accent colours |
| hero_archer | 37 | Lowest HP, fastest move/interval, highest crit, longest range; arrow speed/damage/cooldown; Volley clamp, radius, 5 ticks, multi-target, mana, cooldown gate |
| hero_templar | 40 | Highest HP/defence, slowest; sword arc hits several targets; Shield on self and aimed ally, absorb 60, 6 s, absorbs before HP, mana/cooldown gate |
| hero_berserker | 40 | Highest damage, dual axe multi-hit, knockback; Enrage +40% damage, +35% attack speed, +10% move, 6 s, expires, re-cast after cooldown |
| hero_healer | 36 | Lowest damage, highest mana; Radiant Bolt never heals allies; Heal area at cursor (within 480), heals allies inside / not outside, never above max, never enemies, does not affect training dummies |
| hero_mage | 44 | Fireball projectile + damage; Ice Blast area, damage, 3 s freeze (cannot move or attack), slow after thaw, 6 s freeze immunity blocks a second freeze, allowed after immunity, boss slow rule |
| hero_feel_differences | 38 | The five heroes differ in stats, range bands, cadence, HP pool, abilities and time-to-kill; identical inputs give different outcomes |
| selection_model | 51 | Roster order, 1 and 4 slots, active slot, unique picks, duplicates blocked by default, duplicate override, locks, readiness, payload, mission id, invalid input |
| selection_screen_scene | 204 | Real scene: layout rectangles, five cards, hover/stage/info for each hero, select, confirmation, start enable, start signal payload, keyboard, arena mode, multiplayer lobby (2 and 4 players, duplicates allowed), sprites loaded |
| mission_scene_boot | 146 | Real scene: loads Mission 1 data, briefing overlay, 10 sections with forest_trail, BEGIN, hero spawn, sprite, HUD, practice targets, each hero's primary and ability in the mission, CHANGE HERO |
| arena_scene_boot | 45 | Phase 2 arena still works with sprite heroes: boots, HUD, primary and ability for the chosen hero, pedestals, dummies |

### 6.2 Browser build

The exported Web build (`index.pck` 1,556,700 bytes, version 0.4.0, phase 3) was served by the local Node server and driven with Playwright at 1280 × 720 using real mouse moves, clicks and key holds. Values below were read from `window.__realmbreakers`. No console errors were reported in any run.

| Check | Observed |
| --- | --- |
| Main menu | Five buttons present (PLAY SOLO, COMBAT ARENA, MULTIPLAYER, SETTINGS, CREDITS), version 0.4.0 phase 3 (`phase-3-main-menu.png`) |
| Selection intro | Mode solo, five heroes, preview Archer at 3× with showcase running, START disabled labelled `SELECT A HERO` (`phase-3-select-initial.png`) |
| Hover each hero | Preview, stage hero, role, HP/Damage/Mana, primary, ability name, tag and explanation all change to the hovered hero; only that card is highlighted; START stays disabled; showcase active |
| Select Berserker | Confirmation `BERSERKER SELECTED - PRESS START`, START enabled labelled `START MISSION 1`, stage state `selected`, only card 2 selected (`phase-3-select-selected-berserker.png`) |
| Hover another card after selecting | Preview changes to Archer, selection stays on Berserker, START stays enabled, stage ribbon shows PREVIEW, selected card 2 holds `victory` when not hovered, hovered card 1 runs its showcase |
| START → Mission 1 | Mission `mission_1_bandit_territory` "Bandit Territory", briefing overlay, `players` = one Berserker (PLAYER 1), `spawnedPlayers` 1 (`phase-3-mission1-briefing.png`) |
| BEGIN MISSION | Gameplay starts: hero at spawn (96, 320), sprite idle at 2×, HUD slots DUAL AXE SWING / ENRAGE (30 mana), practice targets present (`phase-3-mission1-berserker-spawn.png`) |

Each hero in Mission 1, selected through the screen and played with real input:

| Hero | Primary attack (left click hold at cursor) | Ability (right click) |
| --- | --- | --- |
| Archer | 7 hits × 14 on the training dummy (300 → 202), attack animation, arrow projectile visible, cooldown 0.38 s shown | Volley at cursor: mana 80 → 50, cooldown 10 s shown, 5 area ticks × 10 (202 → 152), area ring and falling arrows visible |
| Templar | 5 hits × 18 on the first dummy (300 → 210) and 2 hits × 18 on the second (300 → 264), sword arc animation | Shield: 60 absorb for 6 s (HUD `+52 SHIELD` after a hit), mana 70 → 33.25, cooldown 11 s; sparring dummy hit absorbed 8 with HP unchanged 170/170, floating `BLOCK 8` |
| Berserker | 3 hits × 23 on the first dummy (300 → 231) + 1 hit × 23 on the second | Enrage: buff applied for 6 s, damage 23 → 32.2, primary cooldown 0.42 → 0.31 s, mana −30, cooldown 18 s, aura ring and HUD buff bar; enraged hits dealt 32 (231 → 167) |
| Healer | Radiant Bolt: 5 hits × 11 (300 → 245) inside its 280 px range; a shot aimed 334 px away expired before reaching the target, as the range rule requires | Took a 10 damage hit from the sparring dummy (115 → 105), walked out of reach, Heal on own area: HP 105 → 115 (capped, heal event amount 10), mana 120 → 85.2, cooldown 10 s, toast `HEAL +10 HP` |
| Mage | Fireball: 4 hits × 20 (300 → 220), fireball visible in flight | Ice Blast at the hero: dummies at 430 and 700 both took 16 and froze for 3 s (ice-block render, ring); the dummy 170 px away was unaffected; mana 110 → 71.4, cooldown 12 s; after thaw frozen = false and freeze immunity 3.73 s remaining |

Screenshots: see the table in §6.5.

### 6.3 Regression in the browser

- Main menu → COMBAT ARENA → character selection in arena mode (`SELECT A HERO` → pick Mage → `ENTER ARENA`) → Phase 2 combat arena loads with the Mage sprite (HP 100/100, mana 110/110, slots FIREBALL / ICE BLAST, 4 dummies, pedestals); holding left click raised combat events to 63 (`phase-3-select-arena-mode.png`, `phase-3-arena-regression.png`, `phase-3-arena-regression-attack.png`).
- Pause (Esc) → RETURN TO MENU works from Mission 1 and returns to the main menu; PLAY SOLO from there starts a fresh selection and mission.

### 6.4 Not covered in the browser (covered by headless tests)

- **Multiplayer lobby with two clients**: needs the Phase 5 network loop. The shared selection screen was run headless in multiplayer mode: 2 and 4 slots, unique picks, duplicate rule, READY state, payload.
- **Second Ice Blast inside the immunity window in the browser**: one Mage cannot do it (12 s cooldown > 3 s freeze + 6 s immunity). Freeze immunity blocking and expiry are covered in `hero_mage` (44 checks).
- **Frozen enemy unable to move or attack in the browser**: the practice targets are passive. Covered in `hero_mage`.
- **Templar Shield on another ally in the browser**: single player only; covered in `hero_templar`.
- **Duplicate heroes allowed in a live lobby**: covered in `selection_model` and `selection_screen_scene`.
- **Arena pedestal buffs and dummies again in full**: covered by the 885 combat checks and `arena_scene_boot` (45 checks); the browser run only booted the arena and attacked.

### 6.5 Screenshots

| File | Shows |
| --- | --- |
| `phase-3-main-menu.png` | Main menu, version 0.4.0 phase 3 |
| `phase-3-select-initial.png` | Selection screen initial state (Archer preview, START disabled) |
| `phase-3-select-hover-templar.png`, `-berserker.png`, `-healer.png`, `-mage.png` | Hover: highlighted card, stage showcase, ribbon, stats, primary, ability |
| `phase-3-select-selected-berserker.png` | Selected state: gold frame, check badge, `SELECTED`, confirmation, START MISSION 1 |
| `phase-3-select-arena-mode.png` | Selection in arena mode (ENTER ARENA) |
| `phase-3-mission1-briefing.png` | Mission 1 briefing overlay with roadmap |
| `phase-3-mission1-berserker-spawn.png` | Mission 1 start, Berserker, HUD |
| `phase-3-mission1-archer-attack.png`, `-archer-volley.png` | Arrow in flight, damage number, Volley area and cooldown |
| `phase-3-mission1-templar-attack.png`, `-templar-shield.png`, `-templar-shield-hit.png` | Sword Slash, Shield active, absorbed hit (`+52 SHIELD`, `BLOCK 8`) |
| `phase-3-mission1-berserker-attack.png`, `-berserker-enrage.png`, `-berserker-enraged-attack.png` | Dual axe swing, Enrage aura + buff bar, enraged hit (32) |
| `phase-3-mission1-healer-attack.png`, `-healer-bolt.png`, `-healer-heal.png` | Radiant Bolt, heal area and toast |
| `phase-3-mission1-mage-fireball.png`, `-mage-ice-blast.png`, `-mage-thaw.png` | Fireball, frozen dummies, thaw |
| `phase-3-arena-regression.png`, `-arena-regression-attack.png` | Phase 2 arena with the Mage sprite |

### 6.6 Fixes made during browser testing

- Card ability labels ("VOLLEY", "ENRAGE", ...) were clipped by the card bottom edge: cards are now 68 × 96 with a taller parchment and text moved up.
- The stage state ribbon ("PREVIEW - CLICK TO SELECT") touched the stage bottom edge: the stage is now 260 × 286 with the name ribbon, role line and state ribbon re-spaced.
- Card lock display: a hero taken by another player was shown as locked even when duplicates were allowed. Locked now means "cannot be picked right now" (`can_pick`), not "picked by someone".
- Debug state: added `camera` (position, zoom) to the arena and mission snapshots (used to aim in browser automation).

## 7. Preserved Systems

Unchanged and re-verified: loading screen, main menu (five buttons), multiplayer menu shell, settings (audio, display, zoom, keybinds, controller, persistence), credits, Phase 1 test level and its geometry, combat arena (Phase 2) with pedestals, dummies, buffs, potions, downed/revive, pause; combat core and ability/buff framework; UI kit; web bridge; input map (11 actions, 22 events); server, protocol v1 and its tests; shared data.

## 8. Outstanding by Design (Not Phase 3 Scope)

- Phase 4: bandit enemies (Swordsman, Archer, Brute, Commander), civilian rescue loop and rewards.
- Mission 1 full level, objectives and Rusk (Phase 6); the current mission scene is the Phase 3 solo slice with practice targets.
- Multiplayer lobby integration and server-authoritative hero selection enforcement (Phase 5). The selection model and payload are ready for it.
- Audio/SFX playback (data has `sfx` names; no audio assets yet).
- Production polish of VFX and UI (Phase 8/9); balance tuning (Phase 10).

## 9. Approval Gate

All Phase 3 deliverables are implemented and demonstrated:

- Five heroes with unique statistics, attacks, abilities, animations and visuals (§2.1, §2.2), verified headless and in the Web build (§6).
- Animated character selection with hover info, selection confirmation, Start to Mission 1 solo, and multiplayer reuse (§2.3), verified headless and in the browser.
- Hero HUD abilities and cooldowns (§2.5), verified in the browser for every hero.
- Hero tests independent per hero, feel-difference checks, all primary attacks and abilities (§6.1, §6.2).
- Not-covered items are listed openly (§6.4).
- Data-rule substitutions (Templar Shield, Healer Radiant Bolt + Heal AOE) are stated in §1.

**Phase 4 has not been started.** Work on Phase 4 begins only after explicit approval of this report.
