# Realmbreakers — Asset Inventory (Phase 10)

| Field | Value |
| --- | --- |
| Date | 2026-12-22 |
| Build | 1.0.0 (phase marker 10) |
| Art direction | [ART_DIRECTION.md](ART_DIRECTION.md) |
| Phase report | [PHASE_10_REPORT.md](PHASE_10_REPORT.md) (audio assets listed in PHASE_9_REPORT.md section 8) |

Conventions: 1 texture pixel = 1 logical pixel; cells include room for weapons and
effects; the pivot is the feet point: `(48, 88)` in the 96 x 96 cells (heroes,
bandit swordsman, archer and commander, civilians), `(64, 104)` for the Brute in
128 x 112, and `feetX 112, feetY 184` for Rusk in 224 x 192. Every PNG imports
lossless, without mipmaps, without premultiply and with the nearest texture
filter (project default).

## 1. Heroes — production sprite sets

Runtime: `client/assets/sprites/heroes/<hero>/` (`<hero>_frames.tres`, `<hero>_meta.json`,
frame strips `<hero>_<anim>_<right|left>.png`).
Sources: `art_src/<hero>/` (`<hero>_draw.py`, `<hero>_anims.py`, `export.py`, `frames/`).
Cell 96 x 96. Mirror rule: one right-facing build, left side mirrored by the exporter.

| Hero | SpriteFrames animations (x2 sides) | PNG strips | Frames per side (no aim) | Aim strip frame cells | `showcase` |
| --- | ---: | ---: | ---: | ---: | --- |
| Archer | 27 (18 base + 9 aim strips) | 60 | 86 | 524 | 14 frames, 8 fps = 1.75 s |
| Templar | 18 | 36 | 90 | — | 19 frames, 10 fps = 1.9 s |
| Berserker | 18 | 36 | 89 | — | 18 frames, 10 fps = 1.8 s |
| Healer | 18 | 36 | 90 | — | 19 frames, 10 fps = 1.9 s |
| Mage | 18 | 36 | 89 | — | 18 frames, 10 fps = 1.8 s |

Note: strip counts include left/right pairs and split chunks where a strip is
longer than 64 frames (archer aim strips).

Animations present for every hero: `idle` (4, loop 6 fps), `run` (8, loop), `jump`,
`fall` (loop), `land`, `aim_up`, `attack_primary`, `attack_primary_up`,
`ability_<id>` (archer `ability_volley`, templar `ability_shield`, berserker
`ability_enrage`, healer `ability_heal`, mage `ability_ice_blast`), `hurt`,
`knockdown`, `downed` (loop), `revive`, `heal`, `victory` (loop), `block` (loop),
`dash`, and **`showcase`** (new in Phase 8). All are left/right pairs.
Archer extras: 9 aim strips (`aim_idle`, `aim_run`, `aim_jump`, `aim_fall`,
`aim_land`, `aim_block`, `aim_dash`, `aim_attack_primary`, `aim_ability_volley`),
each with 13 aim-angle directions (-90 to +90 degrees in 15 degree steps) and
split into chunk textures where longer than 64 frames.

**Showcase (new):** one signature loop per hero, played by the character-select
stage, the hero cards on hover, the keyboard cursor and the main menu lineup:
- Archer: settle, draw the bow high, loose two arrows, lower.
- Templar: raise shield and sword in a glowing guard, victory hop, settle.
- Berserker: twin-axe cleave, coil, roar with both axes raised, settle.
- Healer: lift the staff with a mint halo, bless, victory hop, settle.
- Mage: gather and release flame, open the tome, conjure the ice crystal, settle.

Review sheets: `docs/art/phase8_showcase_<hero>.png` (2x).

## 2. Bandits — production sprite sets

Runtime: `client/assets/sprites/enemies/<id>/`. Sources: `art_src/<id>/`.

| Enemy | Cell | Animations (frames per side) | Strips |
| --- | --- | --- | ---: |
| Bandit Swordsman | 96 x 96 | idle 4, walk 8, alert 4, attack_slash 9, hurt 3, die 8 | 12 |
| Bandit Archer | 96 x 96 | idle 4, walk 8, retreat 8, alert 4, attack_bow 9, hurt 3, die 8 | 14 |
| Bandit Brute | 128 x 112 | idle 4, walk 8, alert 4, attack_cleave 12, attack_slam 13, hurt 3, die 10 | 14 |
| Bandit Commander | 96 x 96 | idle 4, walk 8, alert 4, attack_slash 9, attack_throw 9, behavior_rally 8, hurt 3, die 8 | 16 |

Every attack animation name in `shared/data/enemies.json` exists in the matching
set (`attack_slash`, `attack_bow`, `attack_cleave`, `attack_slam`, `attack_throw`,
`behavior_rally`).

## 3. Rusk, the Bandit Captain (boss)

Runtime: `client/assets/sprites/enemies/rusk/`. Source: `art_src/rusk/`. Cell
**224 x 192** (visible height 128 px = 2x a regular bandit; Brute is 128 x 112 with 84 px).

| Animations (frames per side) |
| --- |
| idle 4, walk 6, attack_cleave 6, attack_slam 7, attack_charge 4, attack_throw 5, attack_rage 6, attack_whirl 6, attack_summon 5, hurt 2, stagger 4, die 8, intro_emerge 6, intro_taunt 6 |

28 strips (14 x right/left). Enraged phase visual: `attack_rage` pose plus the new
`boss_enrage` ember aura sprite (see section 5).

## 4. Civilians — production sprite sets

Runtime: `client/assets/sprites/civilians/civilian_<role>/`. Source: `art_src/civilians/`.
Roles: `woodcutter`, `cook`, `scout`, `merchant`. Cell 96 x 96.

| Animation | Frames | Loop | Purpose |
| --- | ---: | --- | --- |
| `tied_idle` | 6 | yes | captured idle, rope visible |
| `rope_hit` | 3 | no | rope takes a hit |
| `rope_break` | 5 | no | rope destruction |
| `rescue_stand` | 8 | no | rescue (stands up) |
| `freed_idle` | 4 | yes | freed state, interaction-ready |
| `thank_you` | 8 | no | reward animation |
| `rescued_idle` | 4 | yes | after the reward |

## 5. Visual effects — production sprite set (new in Phase 8)

Runtime: `client/assets/sprites/vfx/` — `vfx_<name>.png` strips plus manifest
`vfx.json` (file, cell, frames, fps, loop, dirs, anchor, description).
Source: `art_src/vfx/vfx_sheet.py` (Pillow, deterministic, 1x pixels, opaque
pixels only, palette ramps from ART_DIRECTION 4.3). Review sheet:
`docs/art/phase8_vfx_overview.png`. Runtime helper: `client/src/core/vfx_kit.gd`.

**37 effects, 314 frame cells.** Direction order for `dirs > 1`: E, SE, S, SW, W,
NW, N, NE (screen angle = index x 45 degrees).

| Family | Effect | Cell | Frames | Dirs | fps | Loop | Anchor |
| --- | --- | --- | ---: | ---: | ---: | --- | --- |
| Projectiles | `arrow_player` | 32x32 | 2 | 8 | 18 | yes | center |
| | `arrow_enemy` | 32x32 | 2 | 8 | 14 | yes | center |
| | `knife_enemy` | 24x24 | 4 | 8 | 18 | yes | center |
| | `fireball` | 32x32 | 4 | 8 | 14 | yes | center |
| | `radiant_bolt` | 32x32 | 4 | 8 | 14 | yes | center |
| | `ice_shard` | 24x24 | 2 | 8 | 14 | yes | center |
| Melee | `slash_sword` | 64x64 | 4 | 2 | 20 | no | center |
| | `slash_axe` | 64x64 | 4 | 2 | 20 | no | center |
| | `slash_bandit` | 56x56 | 4 | 2 | 16 | no | center |
| | `slash_boss` | 128x128 | 5 | 2 | 12 | no | center |
| | `slash_whirl` | 144x144 | 4 | 1 | 12 | no | center |
| Impacts | `impact_sword` | 32x32 | 4 | 1 | 18 | no | center |
| | `impact_block` | 32x32 | 3 | 1 | 16 | no | center |
| | `impact_arrow` | 24x24 | 3 | 1 | 18 | no | center |
| | `impact_arcane` | 32x32 | 4 | 1 | 18 | no | center |
| | `impact_ice` | 24x24 | 3 | 1 | 18 | no | center |
| Explosions | `explosion_small` | 48x48 | 6 | 1 | 16 | no | center |
| | `explosion` | 112x112 | 7 | 1 | 14 | no | center |
| Ice | `ice_burst` | 112x112 | 7 | 1 | 12 | no | center |
| Healing | `heal_ring` | 112x112 | 7 | 1 | 12 | no | center |
| Shield | `shield_cast` | 96x96 | 5 | 1 | 16 | no | center |
| | `shield_pop` | 88x88 | 5 | 1 | 18 | no | center |
| | `shield_bubble` | 72x72 | 4 | 1 | 8 | yes | center |
| Civilian rescue | `rescue_burst` | 88x88 | 6 | 1 | 14 | no | center |
| Boss attacks | `boss_slam` | 192x96 | 7 | 1 | 14 | no | center |
| | `boss_charge_dust` | 64x40 | 4 | 1 | 12 | no | center |
| Auras | `enrage_embers` | 80x104 | 6 | 1 | 12 | yes | feet |
| | `boss_enrage` | 168x172 | 6 | 1 | 10 | yes | feet |
| Loot | `loot_glint` | 32x32 | 5 | 1 | 16 | no | center |
| | `pickup_potion` | 24x28 | 2 | 1 | 3 | yes | center |
| | `pickup_buff` | 24x28 | 2 | 1 | 3 | yes | center |
| | `pickup_mana` | 24x28 | 2 | 1 | 3 | yes | center |
| | `pickup_future` | 24x28 | 2 | 1 | 3 | yes | center |
| Flames | `flame_campfire` | 40x48 | 8 | 1 | 12 | yes | feet |
| | `flame_brazier` | 28x34 | 8 | 1 | 12 | yes | feet |
| | `flame_torch` | 20x28 | 8 | 1 | 12 | yes | feet |
| | `flame_small` | 16x20 | 8 | 1 | 12 | yes | feet |

Wiring status: 33 of the 37 effects are called from live code paths. These 3 are
generated, imported and covered by `tools/test_phase8.gd`, but no live event
calls them yet: `impact_ice` (ice_damage events use the arcane impact), `boss_slam`
(the ground slam uses the procedural telegraph ring plus the `damage` pulse),
`boss_charge_dust` (the charge lane is procedural). `ice_shard` is wired only in
the multiplayer projectile map (`ice`, `ice_shard`, `frost` vfx ids); no current
ability fires it. `explosion` is used for an `area_pulse` with kind `damage`
(the default kind when the event omits one).

Integration (visual only; every call falls back to the old procedural drawing if
the asset is missing):
- `client/src/arena/arena_fx.gd` (solo Mission 1 and Combat Arena): projectiles
  (arrows, knife, fireball, radiant bolt), melee slashes by vfx id / colour
  (`slash_sprite_for`), ground pulses (`pulse_sprite_for`: heal, freeze, splash,
  damage, shield), hit impacts (sword, block, arcane, arrow), shield bubble and
  pop, enrage ember aura, loot glint (buff pickup, civilian reward), rescue burst.
- `client/src/mission/mission_world.gd`: pickup sprites (potion, tinted buff
  crystal, mana, relic shard) with the loot glint, animated campfire / brazier /
  torch / lantern flames for the 20 scene fires, `boss_enrage` aura ring in
  phase 2.
- `client/src/mission/mp_fx.gd` (online co-op): projectile sprites from server
  `vfx` ids (`projectile_sprite_for`) and slash sprites with the same colour rule.

## 6. Mission 1 environment set

Runtime: `client/assets/sprites/world/m1/`. Source: `art_src/mission1/mission_scene.py`.
Review sheet: `docs/art/mission1_overview.png`.

- Parallax: `m1_sky.png` 640x360, `m1_far.png` 1024x360, `m1_mid.png` 1024x360,
  `m1_fg.png` 640x360; factors in `m1_scene.json -> parallax`.
- 12 section backdrops (380–2100 px x 360, total 14,720 px): mission intro /
  forest trail, old forest paths, first captive wrecked cart, outer camp (tents,
  campfire, watch post, palisade, banners), mixed groups / barricade, loot cache
  (ruined hut, wagon), cave hidden path, wooden bridge over the ravine, fortress
  approach (ruined keep), bandit captain gate, Rusk's fortress hall (stone,
  Ashen Crown banners, weapon racks, throne dais, braziers, carpet).
- 20 fires in `m1_scene.json`: 7 brazier, 6 torch, 4 lantern, 3 campfire. Each now
  draws a production flame sprite loop (`flame_brazier`, `flame_torch`,
  `flame_small`, `flame_campfire`) over the light glow.

## 7. Menu and UI art

- `client/assets/sprites/ui/`: `menu_sky.png` 640x360, `menu_backdrop.png`
  640x360, `menu_clouds.png` 960x236, `menu_logo.png` 230x109, `menu_scene.json`.
  Source `art_src/ui/menu_scene.py`. Review `docs/art/menu_scene_review.png`.
- Fonts: Silkscreen and Alice (SIL OFL 1.1, license files in `client/assets/fonts/`
  and `art_src/ui/fonts/`). Not reworked in Phase 8.

## 8. Audio — music, jingles, ambience and SFX (new in Phase 9)

All audio is generated by `art_src/audio/audio_sheet.py` (Python + numpy, no
external samples): 16-bit mono PCM WAV at 22050 Hz. 51 files, 5,009,752 bytes.
Runtime: autoload `Audio` (`client/src/audio/audio_director.gd`); loops are
flagged at runtime (`LOOP_FORWARD`, loop end = file length).

### 8.1 Music loops (`client/assets/audio/music/`)

| File | Use | Length | Tempo | Loop |
| --- | --- | --- | --- | --- |
| `music_menu.wav` | main menu, character select, lobby, settings, credits, multiplayer menu | 19.2 s | 100 BPM | seamless |
| `music_explore.wav` | Mission 1 exploration (`mission_1_explore`) | 17.1 s | 112 BPM | seamless |
| `music_combat.wav` | Combat Arena and Mission 1 fights (`mission_1_combat`, online mission) | 13.3 s | 144 BPM | seamless |
| `music_boss.wav` | Rusk boss intro and fight (`boss_rusk`) | 12.3 s | 156 BPM | seamless |

### 8.2 Jingles (`client/assets/audio/music/`)

| File | Use | Length |
| --- | --- | --- |
| `jingle_victory.wav` | `mission_1_victory` cue, online mission success | 3.4 s |
| `jingle_defeat.wav` | Mission Failed / abandoned run, online mission failed | 3.0 s |

### 8.3 Ambience loops (`client/assets/audio/ambience/`)

| File | Use | Length |
| --- | --- | --- |
| `ambience_forest.wav` | Mission 1 (forest, camp, cave, bridge), online mission | 12 s, seamless |
| `ambience_hall.wav` | registered; no screen requests it yet | 12 s, seamless |

### 8.4 Sound effects (`client/assets/audio/sfx/sfx_<id>.wav`, 43 files)

| Group | IDs |
| --- | --- |
| UI | `ui_move`, `ui_confirm`, `ui_back`, `ui_deny` |
| Hero attacks | `swing_sword`, `swing_axe`, `bow_shot`, `fireball_cast`, `radiant_cast` |
| Abilities and buffs | `enrage`, `rally`, `summon_horn`, `ice_blast`, `shield_up`, `shield_break`, `heal`, `potion`, `buff`, `cast_fail` |
| Enemy and boss attacks | `enemy_slash`, `knife_throw`, `boss_swing`, `boss_whirl`, `boss_slam`, `boss_roar`, `boss_die` |
| Hits and deaths | `hit`, `hit_crit`, `arrow_hit`, `magic_hit`, `player_hurt`, `enemy_die`, `armor_break`* |
| Loot | `pickup`, `chest_open`, `crate_break`, `reward` |
| Civilians | `rope_hit`, `rope_break`, `rescue` |
| Downed / revive | `hero_downed`, `revive` |
| Movement | `step`* |

\* generated and registered, no live caller yet.

## 9. Remaining placeholders (not production art)

These items are still drawn procedurally in code or are missing. They are not
called production-ready.

| Item | Where | Status |
| --- | --- | --- |
| Combat Arena sparring room (stone floor, walls, six buff pedestals, four dummies) | `client/src/arena/arena_world.gd` | procedural pixel drawing, no sprite set |
| Loot containers: barrel, wooden crate, supply box, treasure chest (closed and opened) | `client/src/mission/mission_world.gd` (`_draw_container`) | procedural pixel drawing, no sprite sheets |
| Combat telemetry overlays: HP bars, name tags, cast bars, damage numbers, interaction prompts, aim reticle, guard arc, frozen/stunned overlays | `arena_fx.gd`, `mission_world.gd`, `arena_world.gd` | procedural by design (information layer; polish candidate for Phase 9) |
| Enemy/boss ground telegraphs: slam and whirlwind rings, charge lane, flask landing zone | `mission_world.gd` (`_draw_boss_overlay`), `arena_fx.gd` (`_draw_areas`) | procedural by design (danger telegraphs, ART_DIRECTION section 7) |
| Thin procedural slash wedge under every melee cast | `arena_fx.gd` (`_draw_wedge`) | kept as the gameplay reach read under the slash sprite |
| Terrain collision drawing helper (solids, stairs, one-way decks) | `client/src/mission/terrain_view.gd` | procedural; used by the slice / arena, the full Mission 1 uses baked backdrops |
| UI panels, frames, HUD widgets, buttons | `client/src/core/ui_kit.gd`, HUD scripts | procedural pixel UI drawing |
| Phase 0/1 proof screens (placeholder hero puppet, test level) | `client/src/gameplay/placeholder_hero.gd`, `test_level.gd`, `test_backdrop.gd` | procedural puppets for tooling screens only, not part of Mission 1 or multiplayer |
| "The King's Summons" royal castle throne room scene | — | Mission 1 opens with a story text card; no throne-room scene art exists (the main menu uses the castle exterior `menu_*.png`) |
| Rusk `intro_throne` seated pose, separate `enrage_transition` clip, `attack_wall_stun` clip | `client/assets/sprites/enemies/rusk/` | the cinematic uses `intro_emerge` + `intro_taunt`; the wall stun uses `stagger`; phase 2 uses `attack_rage` + the `boss_enrage` aura sprite |
| Environmental hazards (spikes, falling rocks, fire jets, trap zones) | — | no hazard mechanic exists in Mission 1; fires are light sources, not damaging hazards. No hazard sprites exist. |
| Audio assets (music, SFX) | `art_src/audio/audio_sheet.py` → `client/assets/audio/` | **resolved in Phase 9**: 51 synthesised WAV files, see section 8. Synthesised chiptune, not recorded music or voice. |
