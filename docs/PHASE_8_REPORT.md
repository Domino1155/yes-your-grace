# Phase 8 — Production Art and Animation Pipeline: Report

| Field | Value |
| --- | --- |
| Status | **Complete — awaiting approval** |
| Build | 0.8.0 (phase marker 8), web export |
| Date | 2026-12-22 |
| Preview | https://yes-your-grace-4k28nh-preview.freebuff.site/ (request `p8prev-20261222-0330-a1`, preview only, production not changed) |
| Inventory | [ASSET_INVENTORY.md](ASSET_INVENTORY.md) |
| Browser evidence | [evidence/phase-8-browser-results.json](evidence/phase-8-browser-results.json) |
| Art direction | [ART_DIRECTION.md](ART_DIRECTION.md) |

Phase 9 has not started.

## 1. Result in one sentence

The existing production sprite sets for the five heroes, four bandits, Rusk, the
civilians and the Mission 1 environment were checked against the art direction
and wiring, and the gaps were closed: a dedicated `showcase` animation for each
hero, a new set of 37 production VFX sprites with a runtime kit, and their
integration in the solo Mission 1, the Combat Arena and the online FX layer.

## 2. Audit of the existing art

The art produced in Phases 3, 4 and 6 already met most of the deliverable list:
hero craft with idle, run, jump, fall, attacks, ability, hurt, downed, revive,
victory and block; four distinct bandit sets; the 224 x 192 Rusk set; civilian
tied / rope / rescue / thanks sets; and the full Mission 1 environment with four
parallax layers, twelve sections and 20 fire sources. All of it was already
bound to gameplay (`HeroSprite`, `EnemySprite`, `CivilianSprite`,
`mission_world.gd`).

Checks run on that art in this phase (`tools/test_phase8.gd`): frame counts match
the data animation names and frame counts, every strip has the expected cell
size, all pixels are fully opaque or fully transparent, no frame is empty,
left/right pairs exist, the Rusk cell is more than 2x the regular bandit cell in
each dimension, and the menu / select screens use the production sets. The
audit found no missing animation and no broken asset.

Gaps found and closed in this phase:
1. No dedicated showcase animation existed; the hover preview replayed an
   existing attack pose. Fixed: one `showcase` loop per hero.
2. No production VFX sprites existed; every slash, projectile, impact, pulse,
   aura, pickup and flame was drawn procedurally. Fixed: 37-effect VFX set and
   integration.
3. Godot import settings were default. Checked and pinned (section 7).

## 3. What changed

| Area | Change |
| --- | --- |
| Hero showcases | `showcase_poses()` added in `art_src/<hero>/<hero>_anims.py` (5 heroes); `showcase` registered in each table; strips exported (`<hero>_showcase_right.png`, `_left.png`); `<hero>_frames.tres` and `_meta.json` updated. `hero_sprite.gd`: a showcase step carries `tag: "ability"` so the stage accent ring fires. Review sheets `docs/art/phase8_showcase_<hero>.png`. |
| VFX set | New `art_src/vfx/vfx_sheet.py`: 37 effects, 314 frame cells, 37 PNG + `vfx.json` in `client/assets/sprites/vfx/` (328 KB on disk, 37 `.import` files). Overview sheet `docs/art/phase8_vfx_overview.png`. |
| VFX runtime | New `client/src/core/vfx_kit.gd` (static: `has`, `info`, `length`, `texture`, `dir_index`, `draw`; returns `false` when an asset is missing, so the old procedural drawing stays as fallback). |
| VFX integration | `arena_fx.gd`: projectiles, slashes (vfx id or colour rule), pulses (heal ring, ice burst, splash, shield cast, damage explosion), impacts (sword, block, arcane, arrow), shield bubble, shield pop, enrage ember aura, loot glint, rescue burst. `mission_world.gd`: pickup sprites + glint, the 20 camp / brazier / torch / lantern flames, `boss_enrage` aura ring in phase 2. `mp_fx.gd`: projectile and slash sprites for the online layer. |
| Tests | New `tools/test_phase8.gd` (1210 passed). `test_phase3.gd` showcase assertions updated (1097 passed). `test_phase4.gd`, `test_phase6.gd` build markers expect phase 8. |
| Version | `app.gd` VERSION 0.8.0 phase 8; `project.godot` 0.8.0; mission debug state `phase: 8`. |
| Docs | This report, `ASSET_INVENTORY.md`, `evidence/phase-8-browser-results.json`, `ART_DIRECTION.md` section 11, roadmap, README. |

No gameplay rule, damage value, cooldown, hitbox, collision, AI or network
message was changed. `shared/data/*.json` was not touched.

## 4. Deliverable checklist

| Request | State | Where |
| --- | --- | --- |
| 1. Hero artwork: idle, run, jump, fall, primary, ability, damage, death, victory | Present and verified for all five heroes (18 animations x left/right per hero, 27 for the archer with aim strips) | `client/assets/sprites/heroes/`, inventory section 1 |
| 2. Character selection art: distinct showcase per hero, plays on hover | **New** `showcase` loop per hero; verified in the browser on the stage, all five cards and the main menu lineup | inventory section 1, screenshots below |
| 3. Bandit artwork (Swordsman, Archer, Brute, Commander) | Present and verified; every attack named in `enemies.json` exists | inventory section 2 |
| 4. Bandit Captain (Rusk) boss sprite: idle, movement, multiple attacks, specials, damage, stagger, enraged, death | Present and verified: 14 animations, 224 x 192 cell, 128 px visible height against 64–84 px for regular bandits; enraged phase = `attack_rage` + `boss_enrage` aura | inventory section 3 |
| 5. Civilian artwork: captured idle, rope destruction, freed, rescue, reward | Present and verified (4 roles x 7 animations) | inventory section 4 |
| 6. Environments: forest, camp, wooden structures, watchtowers, bridges, ruins, background layers, foreground props, hazards | Present and verified except hazards: Mission 1 has no hazard mechanic, so no hazard art exists (section 9) | inventory section 6 |
| 7. Visual effects: sword impacts, arrows, fireballs, ice, healing, shields, enrage, explosions, boss attacks, loot, rescue | **New** 37 effects + integration; 33 wired, 3 generated not wired, 1 multiplayer-only (see section 5) | inventory section 5 |
| 8. Art quality: pixel density, proportions, pivots, transparency, alignment, silhouettes, no blurry scaling | Checked: 1:1 pixels, nearest filter, opaque/transparent alpha only, fixed per-set cells and feet pivots, consistent visible heights, no scaled runtime drawing | `test_phase8.gd`, section 7 |
| 9. Asset import: Godot import settings, verified in the game, inventory, remaining placeholders | Import settings pinned and re-imported; verified in the exported web build; inventory done | sections 6–8 |

## 5. VFX set and wiring

37 effects in 11 families: projectiles (6), melee slashes (5), impacts (5),
explosions (2), ice (1), healing (1), shields (3), civilian rescue (1), boss
attacks (2), auras (2), loot and pickups (5), flames (4). Full table with cell,
frames, directions, fps, loop and anchor: inventory section 5.

Wiring limits:
- Not called by any live event yet: `impact_ice`, `boss_slam`,
  `boss_charge_dust`. `ice_shard` is wired only in the multiplayer projectile
  map (`ice`, `ice_shard`, `frost` vfx ids) and no current ability fires it.
- `explosion` (112 px) is the pulse sprite for an `area_pulse` with kind
  `damage` (default when the kind is omitted).
- All calls are visual only. If the VFX folder is missing, every call returns
  `false` and the previous procedural drawing appears.

## 6. Art quality check details

- Pixel density: all strips are 1x; cells 96 x 96 (heroes, bandits, civilians),
  128 x 112 (Brute), 224 x 192 (Rusk); VFX cells 16 to 192 px. No runtime
  scaling other than whole-number zoom on the character-select stage (3.0) with
  nearest filtering.
- Transparency: each frame pixel is alpha 0 or 255 (checked by the Phase 8
  suite on the VFX and sprite strips); no semi-transparent halo pixels.
- Pivots: feet point as listed in the inventory header; VFX manifest `anchor`
  is `center` or `feet`.
- Alignment: every strip is `frames x cell` wide and one cell tall; no empty
  frame; left/right strips have identical frame counts.
- Proportions: humanoids ~64–72 px visible; heroes share one cell and one feet
  line; Rusk 128 px visible (2x a regular bandit).

## 7. Asset import

- `client/project.godot`: `rendering/textures/canvas_textures/default_texture_filter=0`
  (nearest) for the whole project, so no sprite is filtered or blurred.
- Every sprite `.import`: `compress/mode=0` (lossless), `mipmaps/generate=false`,
  `process/premultiply_alpha=false`, `vram_texture=false`. The 37 VFX `.import`
  files were generated by `godot --headless --import` and checked by
  `test_phase8.gd` (8 checks).
- Web export after the change: `index.pck` 4,466,776 bytes (includes the VFX
  set), wasm 32,012,415 bytes. `node site/build_site.mjs` OK.

## 8. Verification

### Headless tests (Godot 4.8, `client/`)

| Suite | Result |
| --- | --- |
| `tools/test_phase8.gd` (new) | **1210 passed, 0 failed** — sections: vfx_kit_assets 390, vfx_pixels 5, hero_showcase 76, hero_sets 307, bandit_sets 99, boss_set 57, civilian_sets 92, environment 92, fx_integration 52, import_settings 8, selection_hover 32 |
| `tools/test_phase7.gd` | 428 passed |
| `tools/test_phase6.gd` | 528 passed |
| `tools/test_phase4.gd` | 834 passed |
| `tools/test_phase3.gd` | 1097 passed (showcase assertions updated) |
| `tools/test_phase2_combat.gd` | 885 passed |
| `tools/test_phase2_actions.gd` | 151 passed |
| `tools/test_terrain.gd` | 94 passed |
| `tools/test_menu.gd` | 40 passed |

All 56 `res://` scripts load. No SCRIPT ERROR in any run.

### Browser pass (exported web build, preview URL)

Full record: `docs/evidence/phase-8-browser-results.json`.

| Check | Result | Screenshot |
| --- | --- | --- |
| Boot | app `realmbreakers`, version `0.8.0`, phase 8, platform web | — |
| Main menu | all 5 heroes play `showcase` (`showcase_left`), `showcase: true`, tag `ability` | `phase-8-main-menu-showcase.png` (+ zoom) |
| Character select start | stage shows the archer `showcase`, frame advances, tag `ability` | — |
| Hover, all 5 cards | stage switches to the hovered hero and plays `showcase`; the hovered card also plays `showcase`; the other four cards do not | `phase-8-select-hover-berserker.png`, `phase-8-select-hover-mage.png` (+ zooms) |
| Mission 1 pickups (debug drop) | potion, buff crystal (orange tint), mana draught, Relic Shard sprites with bob and glint | `phase-8-pickups.png` (+ zoom) |
| Outer camp fires | `flame_campfire` at x 5600, lantern / torch sprites at x 5206 and 5290 | `phase-8-camp-flames.png` (+ zoom) |
| Melee attack (berserker primary) | orange `slash_axe` crescent, white-gold `impact_sword` star on hit | `phase-8-combat-impact.png`, `phase-8-combat-vfx-zoom.png` |
| Boss hall, phase 2 | `hurtBoss 2000`: boss bar `ENRAGED - PHASE 2`, `boss_enrage` ember aura around Rusk, wall braziers / torches | `phase-8-boss-enraged.png` |
| Combat Arena, mage fireball | fireball sprite with ember tail in flight; `explosion_small` splash on the dummy; dummy HP 420 to 348 | `phase-8-arena-fireball.png` (+ zoom) |
| Combat Arena, mage Ice Blast | `ice_burst` crystal shards inside the cyan area ring; dummy frozen, HP 312 to 298 | `phase-8-arena-ice-blast.png` (+ zoom) |

Inputs used in the browser: normal mouse motion, clicks, `primary_attack` hold,
`use_ability` to arm + click to cast; debug test hooks for teleport, god,
`hurtBoss` and `dropPickup`.

### Not viewed in the browser

These are covered by headless tests and code paths only:
- Enemy arrow and knife projectile sprites (projectile count checked, sprite not
  isolated in a screenshot).
- `heal_ring`, `shield_cast`, `shield_bubble`, `shield_pop`, `radiant_bolt`,
  `impact_block`, `impact_arcane`, `impact_arrow`, `impact_ice`.
- `slash_boss`, `slash_whirl`, `boss_slam`, `boss_charge_dust`, `explosion`
  (large), `rescue_burst`, `enrage_embers` (berserker aura), `loot_glint` on
  collection.
- Multiplayer FX layer (`mp_fx.gd`) rendering — the online mode was not run in
  the browser in this phase.
- Combat Arena environment: still procedural (see section 9).

## 9. Remaining placeholders and limits

Full list with reasons: inventory section 8. Summary:
1. **Environmental hazards**: Mission 1 has no hazard mechanic (no spikes, rock
   falls, fire jets or trap zones). Fires are light sources. No hazard art was
   made.
2. **Combat Arena sparring room**: procedural pixel drawing in
   `arena_world.gd`, no sprite set.
3. **Loot containers** (barrel, crate, supply box, chest, closed and opened):
   procedural in `mission_world.gd`.
4. **Information overlays and telegraphs** (HP bars, name tags, cast bars,
   damage numbers, prompts, aim reticle, guard arc, slam / whirlwind rings,
   charge lane, flask landing zone, reach wedge under a slash): procedural by
   design, kept as the gameplay read layer.
5. **UI frames and panels**: procedural pixel UI (`ui_kit.gd`).
6. **Phase 0/1 proof screens**: `placeholder_hero.gd`, `test_level.gd` — tooling
   screens, not part of Mission 1 or multiplayer.
7. **Royal castle throne room**: the Mission 1 opening is a story text card; no
   throne-room scene art exists. The main menu uses the castle exterior
   `menu_*.png` set.
8. **Rusk extras**: no separate seated `intro_throne` pose, no separate
   `enrage_transition` clip, no `attack_wall_stun` clip. The cinematic uses
   `intro_emerge` then `intro_taunt`; the wall stun uses `stagger`; phase 2 uses
   `attack_rage` plus the `boss_enrage` aura sprite.
9. **Audio**: none (Phase 9 on the roadmap).
10. **VFX wiring**: `impact_ice`, `boss_slam`, `boss_charge_dust` generated but
    not attached to a live event; `ice_shard` only in the multiplayer map.

## 10. Items for approval

- The showcase loops and the 37-effect VFX set.
- The 3 unwired VFX and the 10 remaining placeholder items above — confirm they
  stay out of Phase 8 or name the ones to add now.
- Preview deploy only: the production site was not touched.
- No git commit or push was made; all Phase 8 files are untracked.
