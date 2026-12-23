# Phase 4 Report — Bandit Enemy Faction and Civilian Rescue System

| Field | Value |
| --- | --- |
| Date | 2026-12-21 |
| Build | Web export, `0.5.0`, phase label "PHASE 4 PROTOTYPE" (`index.pck` 2,707,636 bytes) |
| Scope | Four bandit archetypes with working AI, reusable enemy data, captured-civilian rescue loop with rope-only damage and data-driven rewards, Mission 1 Phase 4 playable slice |
| Status | **Complete — awaiting approval. Phase 5 has not started.** |
| Evidence | [`docs/evidence/`](evidence) (`phase-4-*`), automated logs and browser results listed in §5 and §6 |

## 1. Summary

- Four bandit archetypes are live and data-driven: Bandit Swordsman, Bandit Archer, Bandit Brute and Bandit Commander (Rusk, the Mission 1 boss, stays unchanged in `enemies.json`).
- One profile-driven AI state machine (`EnemyAI`) runs every archetype: patrol, detection (alert), pursuit, telegraphed attacks, reposition, special abilities (Ground Slam, Rallying Cry, Throwing Knife), damage reactions (flinch scaled by `flinchResistance`, frozen, death) and return to post.
- Civilian rescue works end to end: captured civilians are tied up; attacks hit **only the separate rope**; breaking the rope plays the rope-break and stand-up animations, then the freed civilian waits with an interaction indicator; walking close and pressing Interact grants **one** reward from the civilian's reward table (a potion, or a temporary buff); a second Interact is refused.
- The system is future-proof: new enemy archetypes, civilian types, roles, reward tables and encounter layouts are data only; every civilian state change is an event, and the full state can be snapshotted, restored and updated from authority events for Phase 5 multiplayer.
- Mission 1 now runs a Phase 4 encounter layout after the unchanged practice stretch: 4 waves, 9 bandit spawns, 4 captured civilians, camp scenery, rescue HUD line and prompts.
- Verified: 833 Phase 4 headless checks (12 sections), 1082 Phase 3 regression checks, 885 combat regression checks, input map check, 13 server tests, data validation, and a real-input browser run of the Web build through all 4 waves and all 4 rescues (§6).
- Existing systems and tests are preserved: Phase 3 test expectations (6 practice targets, practice attacks, arena, selection) pass unchanged.

## 2. Deliverables Checklist

### 2.1 Bandit archetypes

All values come from `shared/data/enemies.json` (no enemy constants in code). Damage = `baseDamage + damage × damageScale`.

| Archetype | Role | HP | Damage | Speed | Defence | Flinch res. | Interval | AI profile (detect / disengage / spacing) | Attacks and behaviours |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| **Bandit Swordsman** | Melee chaser | 55 | 10 | 130 | 0% | 0 | 1.4 s | `melee_chaser` (480 / 760 / 56, reposition 0.8 s) | **Rusty Slash**: 100° melee arc, range 66, 10 dmg, telegraph 0.32 s, active 0.16 s, recovery 0.38 s, cooldown 1.4 s, knockback 70, anim `attack_slash`, vfx `enemy_slash` |
| **Bandit Archer** | Ranged skirmisher | 40 | 9 | 115 | 0% | 0 | 2.0 s | `ranged_kiter` (560 / 820 / preferred 300, retreat inside 170 at +15% speed, reposition 0.7 s) | **Bandit Arrow**: projectile range 520, speed 420, radius 5, 9 dmg, telegraph 0.45 s, active 0.08 s, recovery 0.3 s, cooldown 2.0 s, knockback 35, anim `attack_bow`, vfx `enemy_arrow` |
| **Bandit Brute** | Heavy melee | 160 | 18 | 75 | 10% | 0.5 | 2.2 s | `heavy_melee` (500 / 800 / 74, reposition 1.2 s) | **Crushing Cleave**: 110° arc, range 88, 20 dmg, telegraph 0.55 s, active 0.22 s, recovery 0.5 s, cooldown 2.2 s, knockback 140, anim `attack_cleave`, vfx `enemy_cleave`. **Ground Slam**: `aoe_self` at triggerRange 140, radius 150, 22 dmg, telegraph 0.8 s, active 0.2 s, recovery 0.65 s, cooldown 6.0 s, knockback 160, anim `attack_slam`, vfx `ground_slam`; emits a `damage` area pulse with `hit_count` and `affected` |
| **Bandit Commander** | Elite melee and buffer | 220 | 16 | 105 | 15% | 0.35 | 1.2 s | `commander` (540 / 840 / preferred 150, knife band 180–380, reposition 1.0 s) | **Officer's Cut**: 110° arc, range 78, 16 dmg, telegraph 0.3 s, active 0.16 s, recovery 0.35 s, cooldown 1.2 s, knockback 90, anim `attack_slash`, vfx `enemy_slash`. **Throwing Knife**: projectile range 360, speed 480, radius 6, 12.8 dmg, telegraph 0.35 s, active 0.08 s, recovery 0.3 s, cooldown 4.5 s, knockback 40, anim `attack_throw`, vfx `enemy_knife`. **Rallying Cry**: `ally_buff`, radius 280, needs ≥ 1 nearby ally, cooldown 14 s, telegraph 0.6 s, duration 6 s, **+15% damage and +15% attack speed** to nearby bandits, anim `behavior_rally`, vfx `bandit_rally` |

Notes: Ground Slam hits only the opposing team inside its radius. Rallying Cry affects same-team AI enemies only (not the commander itself, not dummies and not ropes). Damage is reduced by the target's defence as in the Phase 2 rules (for example a hero's 23 damage hit on the Brute deals 20.7).

### 2.2 Enemy AI, animations and reactions

| Requirement | Behaviour | Verified |
| --- | --- | --- |
| Patrol | Spawned enemies walk their post between `patrolFromX` and `patrolToX` at 45% speed and cast nothing while no hero is in `detectRange` | Headless + Browser |
| Detection | Hero inside `detectRange` → `alert` for 0.35 s, enemy faces the hero, then `pursue`; a hero beyond `detectRange` never triggers it | Headless + Browser |
| Pursuit | Enemy chases the nearest living hero; spacing depends on the profile (see §2.1) | Headless + Browser |
| Attack | Telegraphed windup (`telegraphSeconds`, enemy stands still) → cast through `CombatEngine` (melee arc, projectile, area pulse) → recover; the attack cooldown gates the next attack | Headless + Browser |
| Reposition | Profile spacing: the Archer backs off when a hero enters `retreatRange` and holds its preferred range; the Commander throws knives in its 180–380 band and closes for melee; the Brute and Swordsman close to their preferred range; `repositionCooldownSeconds` limits how often a profile re-decides | Headless + Browser (Archer at the right bound) |
| Special abilities | Brute Ground Slam (telegraphed self-centred area), Commander Rallying Cry (telegraphed ally buff) and Throwing Knife; used when their trigger, ally-count and cooldown conditions are met | Headless |
| Damage reactions | Hit → `hurt`/flinch (0.24 s) scaled by `flinchResistance`; a flinch never cancels a committed windup; frozen enemies hold position and cannot act; other hits during the windup do not stop the attack | Headless |
| Death | Death event → `dead` state at once, `die` animation, no further casts or movement, death toast in the mission | Headless + Browser (enemy list `state: dead`) |
| Return | Hero beyond `disengageRange` → `return` to the post at 85% speed, then `patrol` | Headless |
| Windup visual | Warning diamond above the enemy, Ground Slam ring on the ground, Rallying Cry ring; frozen pips and buff aura on rallied bandits; name tag and HP bar | Headless (state values) + Browser screenshots |
| Reusable data | `EnemyAI` reads the profile, spacing, attacks, behaviours, buffs and visuals from the archetype; an unknown profile falls back to a melee chaser using `attacks[0]`. New bandit archetypes need data only | Headless |

### 2.3 Civilian rescue system

| Requirement | Behaviour | Verified |
| --- | --- | --- |
| Captured | Civilian placed from the encounter layout: tied, rope at full HP (24), indicator off. The civilian is never a combatant and never takes damage | Headless + Browser |
| Rope only | The rope is a separate hurtbox (`Combatant.from_rope`, team enemy, `is_rope`), so hero attacks, arrows and areas damage the rope through the normal combat pipeline. A second hit inside the 0.12 s `ropeHitInvulnerability` window is ignored (`ignored: true, immune: true`) | Headless + Browser (`rope_hit` events) |
| Rope damaged | Rope HP below maximum → phase `rope_damaged`; the rope shows its hit animation and ROPE bar | Headless + Browser |
| Freed | Rope reaches 0 → `rope_broken`, `rope_break` (0.5 s) then `rescue_stand` (0.9 s); interacting during this animation is refused (`not_ready`) | Headless + Browser |
| Waiting | After the rescue animation the civilian is `waiting` with the interaction indicator on (`freed_idle`) and the interaction plate; toast "… IS WAITING - PRESS F TO RESCUE" | Headless + Browser (`phase-4-rescue-waiting.png`) |
| Interact | In range (`interactRange` 80 from `balance.json`) the HUD hint switches to the rescue prompt; pressing Interact claims. Out of range → `too_far`; tied/freed → `not_ready` | Headless + Browser |
| Rewarded | One weighted roll on the civilian's reward table, granted to the interacting player only. The civilian plays `thank_you`, then rests in `rescued_idle`; indicator off; phase `rewarded`; toast names the reward | Headless + Browser (`RESCUED! WIND STEP`) |
| Claim once | A rescued civilian can never be claimed again (`already_claimed`, toast `ALREADY RESCUED`, no new event, reward log unchanged); `allowMultipleClaims: false` in the type | Headless + Browser |
| Events | `rope_hit`, `rope_broken`, `civilian_freed`, `civilian_waiting`, `reward_granted`, `civilian_rescued`, `civilian_state` (fed to HUD, FX and world) | Headless + Browser |
| Visuals | Civilian sprite view per role (woodcutter, cook, scout, merchant; fallback for new roles), rope bar labelled ROPE, bouncing `F: RESCUE` plate with chevron, reward sparkles, `RESCUED` tag | Browser screenshots |
| HUD | Top line `MISSION 1 - BANDIT TERRITORY   BANDITS n   RESCUED x/4`; rescue prompt in the hint line when a waiting civilian is in range | Browser screenshots |

### 2.4 Rewards (data-driven)

`shared/data/civilians.json`, table `standard_civilian` (1 roll):

| Entry | Weight | Reward |
| --- | --- | --- |
| `potion` | 40 | +1 carried Health Potion (capped at `rules.maxPotions` = 3; not an instant heal) |
| `buff:damage_up` | 12 | Temporary buff: +25% damage |
| `buff:attack_speed_up` | 12 | Temporary buff: +20% attack speed |
| `buff:move_speed_up` | 12 | **Wind Step**: +20% move speed, 20 s |
| `buff:damage_reduction` | 12 | Temporary buff: +25% damage reduction |
| `buff:bonus_health` | 6 | Temporary buff: +30% max HP |
| `buff:mana_regen` | 6 | Temporary buff: +100% mana regeneration |

Buff names, colours, durations and modifiers come from `shared/data/buffs.json`.

- `potionAtCapacity: "reroll_among_buffs"`: when the player already carries the maximum number of potions, potion entries are dropped before the roll and one buff is granted instead (`rerolled: true`), so a claim is never wasted.
- Every table entry can be rolled when potions are below capacity; buffs are applied through the normal buff system with source `civilian:<id>`; the reward record and the applied result are written to the rescue reward log.

### 2.5 Future-proofing and multiplayer readiness

| Requirement | Implementation | Verified |
| --- | --- | --- |
| New civilian types and reward tables | Types, rope HP, hurtbox, animations, sprite sets, reward tables and claim flag all come from `civilians.json`; a custom type and reward table were added at runtime with no code change | Headless (`custom_types_and_sync`) |
| Placement overrides | `rewardTableId` on a placement wins over the type default; an unknown type id falls back to the first available type instead of crashing | Headless |
| New roles and appearance | A new role without a sprite set falls back cleanly to the procedural view | Headless |
| New enemy archetypes and layouts | Archetypes in `enemies.json`; encounter layouts in the new `shared/data/encounters.json` (placement only: waves, spawns, patrol bounds, civilians, reward table) | Headless |
| State sync | Every state change is a plain event; `snapshot()` / `apply_snapshot()` save and restore phases (rewarded, rope damaged, waiting, captured); a damaged rope on a joining client still breaks, then waits and can be claimed; `apply_remote_state()` applies authority outcomes (remote rope break, remote rescue, full `{"type":"snapshot"}` blob); claim-once holds for every source | Headless |
| Server boundary | The manager and AI are pure logic on `CombatEngine` with no scene nodes, so the same code can run under the Phase 5 authoritative server. Server-side validation of rescues and rewards is Phase 5 work | — |

### 2.6 Mission 1 Phase 4 playable slice

Encounter `m1_forest_road_slice` for `mission_1_bandit_territory`, section `forest_trail` (`shared/data/encounters.json`):

| Item | Value |
| --- | --- |
| Width / ground / spawn | 2600 / 320 / 96 (was 1600 in Phase 3) |
| Practice stretch | Unchanged: 6 practice dummies from `training.json` (`practiceTargets`), no bandits trigger there |
| Wave 1 `trail_guard` | Trigger `enter` at x 1620, delay 0.3 s: Swordsman 1840, Swordsman 1910 |
| Wave 2 `camp_defenders` | Trigger after wave 1 cleared, delay 0.8 s: Swordsman 2010, Archer 2130 |
| Wave 3 `brute_guard` | Trigger after wave 2 cleared, delay 0.8 s: Brute 2170, Archer 2280 |
| Wave 4 `command_post` | Trigger after wave 3 cleared, delay 0.8 s: Swordsman 2330, Commander 2390, Archer 2480 |
| Civilian `civ_forest_1` | Captured Woodcutter, x 1735, table `standard_civilian` |
| Civilian `civ_camp_2` | Captured Cook, x 1985 |
| Civilian `civ_cave_3` | Captured Scout, x 2245 |
| Civilian `civ_gate_4` | Captured Merchant, x 2455 |
| Scenery | Bandit camp props between x 1650 and 2560: gate, tents, crates, campfire, banners |
| Wave feedback | Toast per wave (`BANDITS - <WAVE>`), enemy death toast, wave events in the debug state |
| Reset | Pause menu RESTART MISSION rebuilds the encounter: all waves unspawned, all 4 civilians captured, hero at spawn with full HP and potions |
| Party scaling | Enemy HP uses the `partySizeScaling` rule from `balance.json` (solo ×1) |

## 3. Data and Server Changes

- **New file `shared/data/encounters.json`** (schema 1): encounter layouts only; references existing `enemies.json`, `civilians.json` and `training.json` ids. Synced to `client/data/encounters.json` by `tools/sync_client_data.mjs`.
- **No other shared data changed.** `enemies.json`, `civilians.json`, `balance.json`, `heroes.json`, `buffs.json`, `missions.json`, `training.json` and the server code are unchanged.
- Server tests still pass unchanged (13 tests, counts in the data test unchanged: 5 enemy archetypes, 1 civilian type, 38 mission enemy spawns, 4 mission civilians, 2 training dummies); `npm run validate:data` reports valid data.
- Version/phase labels updated to `0.5.0` / phase 4 in `project.godot`, `app.gd`, loading screen, mission briefing and debug state (`mission.phase = 4`, `mission.slice = "phase4"`).

## 4. Code Added or Changed

### 4.1 New

- `client/src/combat/enemy_ai.gd` — profile-driven enemy AI state machine (`EnemyAI`).
- `client/src/combat/civilian_manager.gd` — civilian rescue system (`CivilianManager`): rope phases, claim, reward roll, events, snapshot and remote state.
- `client/src/core/enemy_sprite.gd` — bandit sprite view (SpriteFrames per enemy, hurt/flinch tint, death, frozen tint).
- `client/src/core/civilian_sprite.gd` — civilian sprite view per role.
- `shared/data/encounters.json` — Mission 1 Phase 4 encounter layout.
- `tools/test_phase4.gd` — Phase 4 headless suite (12 sections, 833 checks).

### 4.2 Changed

- `client/src/combat/combat_rules.gd` — `interact_range` (80) and rope hit invulnerability rule values.
- `client/src/combat/combat_stats.gd` — `CombatStats.from_enemy(...)`.
- `client/src/combat/combatant.gd` — `from_enemy`, `from_rope`, `is_rope`, `is_ai_enemy`, `hit_immunity` with `update` decay.
- `client/src/combat/combat_engine.gd` — new ability kinds `aoe_self` (self-centred area) and `ally_buff` (buff nearby same-team AI enemies); area pulse events carry `hit_count`/`affected`; new VFX colour entries (`enemy_slash`, `enemy_cleave`, `enemy_arrow`, `enemy_knife`, `ground_slam`, `bandit_rally`, `rope_cut`, `civilian_reward`).
- `client/src/data/hero_data.gd` — `load_enemies`, `load_civilians`, `load_encounters`, `encounter_for_mission`.
- `client/src/mission/mission.gd` — encounter load, wave manager (arm / trigger / delay / spawn / clear), enemy views and AI updates, civilian views, interact handling, HUD hooks, reset, extra debug state (`encounter`, `enemies`, `waves`, `civilians`, `rescue`, `waveEvents`, `civilianEvents`).
- `client/src/mission/mission_world.gd` — camp props and Phase 4 overlays (name tags, HP bars, windup and slam/rally rings, ROPE bar, `F: RESCUE` plate, sparkles, `RESCUED` tag).
- `client/src/arena/arena_fx.gd` — rope, reward, rally and projectile FX.
- `client/src/app.gd`, `client/src/ui/loading_screen.gd`, `client/project.godot` — version/phase labels.

### 4.3 Design decisions recorded here

- **Rope as a combatant**: the rope has its own hurtbox so "only the rope takes damage" needs no special case in attacks, projectiles or areas. The civilian is not in the combat engine at all.
- **One AI for all archetypes**: `EnemyAI` is driven by the `ai` profile and the archetype's own attack list, so adding a bandit is data only and boss/arena reuse stays possible.
- **Encounter layouts in a separate data file**: keeps `missions.json` (Phase 0 data and its server tests) untouched while still making layouts data.
- **Wave 1 trigger at x 1620**: outside the Phase 3 practice tests (hero at x ≤ 1340), so the Phase 3 practice expectations remain valid.

## 5. Evidence Index

| File | Content |
| --- | --- |
| `docs/evidence/phase-4-tests.txt` | Full output of `tools/test_phase4.gd` (12 sections, 833 checks) |
| `docs/evidence/phase-4-regression-phase3.txt` | Phase 3 regression suite (1082 checks) on the Phase 4 code |
| `docs/evidence/phase-4-regression-combat.txt` | Combat core regression suite (885 checks) |
| `docs/evidence/phase-4-regression-input.txt` | Input map check |
| `docs/evidence/phase-4-server-tests.txt` | `npm test` (13 tests) and `npm run validate:data` output |
| `docs/evidence/phase-4-browser-results.json` | Values read from the Web build during the browser run, and what was not observed there |
| `docs/evidence/phase-4-*.png` | Browser screenshots (list in §6.4) |

## 6. Testing

### 6.1 Automated checks (run on the final code)

| Suite | Result | Log |
| --- | --- | --- |
| Phase 4 headless suite (`tools/test_phase4.gd`) | **833 passed, 0 failed** | `phase-4-tests.txt` |
| Phase 3 regression (`tools/test_phase3.gd`) | **1082 passed, 0 failed** | `phase-4-regression-phase3.txt` |
| Combat regression (`tools/test_combat.gd`) | **885 passed, 0 failed** | `phase-4-regression-combat.txt` |
| Input map check (`tools/verify_input_map.gd`) | OK: 11 actions, 22 events | `phase-4-regression-input.txt` |
| Server tests (`npm test`) | 13 passed, 0 failed | `phase-4-server-tests.txt` |
| Data validation (`npm run validate:data`) | Valid: 5 heroes, 10 abilities, 5 enemy archetypes, 6 buffs, 4 loot containers, 4 loot tables, 1 civilian type, 1 mission, 38 enemy spawns, 4 mission civilians, 2 training dummies, 4 training spawns, 6 buff pedestals | `phase-4-server-tests.txt` |

Phase 4 suite sections (all on the real data, combat engine and Mission 1 scene):

| Section | Checks | Covers |
| --- | --- | --- |
| `enemy_configs` | 120 | The four archetypes exist in `enemies.json`, join the enemy team, are flagged AI enemies, keep their HP, damage, speed, defence, attack interval, flinch resistance, hurtbox and ability slots from data, and differ in role, stats, profile and attacks; sprite sets, sprite views and left/right frames exist; `hp_scale` multiplies enemy HP; a new archetype is data only; an unknown archetype falls back |
| `ai_patrol_detect_attack` | 33 | Patrol without casting, detection inside `detectRange`, alert 0.35 s facing the hero, pursuit, no alert beyond `detectRange`, telegraphed slash, damage, cooldown gate, death state and `die` animation, no casts after death |
| `ai_archer_kiter` | 14 | Holds range, retreat inside `retreatRange`, fires the arrow projectile, arrow damages the hero |
| `ai_brute_slam` | 19 | Ground Slam inside triggerRange 140, `attack_slam`, stands still during the 0.8 s telegraph, `damage` area pulse with `ground_slam` vfx, hits only the hero inside radius 150, heavy damage, 6 s cooldown, falls back to Crushing Cleave, slow speed |
| `ai_commander` | 25 | Officer's Cut, Throwing Knife at mid range, Rallying Cry: nearby ally buffed (+15% damage, +15% attack speed), buff expires after 6 s, no rally without a nearby ally |
| `ai_reactions_and_return` | 42 | Flinch when damaged (hurt animation, flinch counted, resumes after the flinch time), damage during a windup does not interrupt the attack, frozen enemies hold position and cannot cast, move again after the freeze, return to post after disengage, resume patrol after returning, stop hunting and casting when no hero is alive |
| `rope_only_damage` | 58 | Interact range (80) and rope hit invulnerability come from balance rules; rope HP 24, hurtbox and invulnerability flag from `civilians.json`; the civilian is never added as a combatant; the rope is on the enemy team with `is_rope`; melee, hero arrow and area ability damage the rope; an enemy melee attack passes through the rope untouched; a second hit inside the 0.12 s window is ignored (`immune`) and lands again after it; with the rule disabled there is no window; rope break → freed; a destroyed rope ignores further damage; the civilian record has no HP pool; a second civilian is independent |
| `civilian_states` | 45 | Labels and phases: Captured → Rope damaged → Freed → Waiting for interaction → Rewarded; `tied_idle`, hit reaction then `tied_idle`; `rope_break` (0.5 s) then `rescue_stand` (0.9 s); indicator off during the rescue animation and on at 1.4 s; waiting loop `freed_idle`; `nearest_interactable` finds only waiting civilians in range; `rope_hit`, `rope_broken`, `civilian_freed`, `civilian_waiting`, `civilian_state` events; one-hit rope break; custom animation lengths from the sprite set |
| `claim_and_rewards` | 58 | Claim on a tied civilian fails; no reward before waiting; out-of-range claim (81 > 80) fails and grants nothing; in-range claim (79 ≤ 80) succeeds; potion reward gives +1 potion and no buff; buff reward applies the buff and no potion; `thank_you` then `rescued_idle`, indicator off, `claimed_by`, `claims` = 1, one reward-log entry; `reward_granted` and `civilian_rescued` once; a second claim fails and changes nothing; another player's claim fails and that player gets no potion or buff (reward belongs to the interacting player); the nearest waiting civilian is picked, the farther one stays waiting |
| `reward_table_rolls` | 136 | `standard_civilian` exists and its weights sum to 100; rolls below potion capacity follow the weights (potion ≈ 40%) and every entry comes up; at max potions no roll gives a potion, every roll is flagged `rerolled` and buffs keep their relative weights; each reward applied through a real claim changes the right stat (damage +25%, attack speed +20%, move speed +20%, damage reduction +25%, max HP +30%, mana regen +100%) with the duration from `buffs.json`; a potion reward is a carried potion, not an instant heal; a claim at max potions succeeds with a rerolled buff applied and the potion count capped |
| `custom_types_and_sync` | 122 | Custom civilian type and reward table added at runtime; placement reward table override; unknown type fallback; new role view fallback; snapshot / restore for rescued, rope damaged, waiting and captured; damaged rope on a restored client breaks, waits and is claimed; remote break / remote rescue / snapshot blob applied from authority events |
| `mission_scene_phase4` | 161 | Real Mission 1 scene: practice area free of bandits; wave 1 armed by walking past x 1620; AI alert and chase; killing wave 1 shows death animation and clears the wave; waves 2–4 spawn after the delay; archer arrows; brute Ground Slam next to the hero; commander rally with allies; rope cut on `civ_forest_1` with the hero's real primary attack; interact during the rescue animation does nothing; waiting + indicator; out-of-range interact fails; in-range interact grants one reward; second interact changes nothing; second civilian end to end; rescued civilian again refused; remaining two still captured; rescued civilians cannot be damaged; reset returns the encounter to its initial state and wave 1 can trigger again |

### 6.2 Browser build

The exported Web build (`index.pck` 2,707,636 bytes, version 0.5.0, phase 4) was served by the local Node server and driven with Playwright using real mouse moves, button holds and key presses. Values were read from `window.__realmbreakers.data` after each step. Full data in `phase-4-browser-results.json`.

| Check | Observed |
| --- | --- |
| Main menu | Version 0.5.0, phase 4 prototype (`phase-4-main-menu.png`) |
| Mission 1 → BEGIN | Berserker 150 HP, 3 potions; mission `mission_1_bandit_territory`, slice `phase4`, width 2600; encounter `m1_forest_road_slice` with 4 waves and 4 civilians; 6 practice dummies; 4 civilians `captured` with rope HP 24 (`phase-4-mission1-spawn.png`) |
| Wave 1 | Walked right with the real `d` key; wave armed and spawned (toast `BANDITS - TRAIL GUARD`); two Swordsmen shown with name tags, HP bars and the ROPE bar (`phase-4-wave1-swordsmen.png`); states seen: patrol, windup, recover, pursue, dead; both killed with 3 hero hits each (`swordsman_slash` casts 4 and 3); wave cleared, wave 2 armed and spawned after the delay |
| Wave 2 | Swordsman killed (2 hits, 9 casts); Archer fired arrows (`archer_shot`, 25 casts) and retreated to the right bound, damaging the hero; Archer killed (2 hits); wave cleared, wave 3 spawned |
| Wave 3 | Brute (160 HP, `brute_cleave`, 12 casts) and Archer (14 casts) killed, Brute took 8 hero hits; the hero was downed once (DOWNED overlay, revive at 35% HP with full potions); wave cleared |
| Wave 4 | Swordsman (2 hits), Commander (8 hits, 10 casts, `commander_slash`, 220 HP) and Archer (2 hits) killed; wave cleared; all 4 waves `cleared = true` |
| Ropes | `rope_hit` events on all four ropes, then `rope_broken` → `civilian_freed` → `civilian_waiting` for each; all four ropes (24 HP) broke from the hero's real swings during the fights; all four civilians reached `waiting` with the indicator on; toast `CAPTURED WOODCUTTER IS WAITING - PRESS F TO RESCUE` (`phase-4-rescue-waiting.png`) |
| Rescue `civ_forest_1` | At hero x 1755, prompt on; real `f` key → toast `RESCUED! WIND STEP`; reward `buff:move_speed_up` (Wind Step, +20% move speed, 20 s) applied to the hero and shown as a HUD buff chip; `reward_granted`, `civilian_rescued`, `civilian_state` events; reward log 1; rescued 1 / waiting 3; civilian `rewarded`, indicator off |
| Interact again | Second real `f` → toast `ALREADY RESCUED`, no new event, reward log still 1, rescued still 1 (`phase-4-rescue-reward.png` shows the buff chip, `RESCUED 1/4`, the `RESCUED` tag and the Bandit Brute HP bar) |
| Remaining civilians | Rewards recorded: `civ_cave_3` potion (potions 1 → 2), `civ_camp_2` potion (2 → 3), `civ_gate_4` potion (stayed 3; a potion was used between claims, so this claim was not at the cap and no reroll appeared in the browser); final: rescued 4 / 4, waiting 0, all four `rewarded`, indicators off; top line `BANDITS 0   RESCUED 4/4` (`phase-4-all-rescued.png`) |
| Pause and reset | `Esc` pauses (RESUME / RESTART MISSION / MAIN MENU); keyboard focus on RESTART MISSION + Enter → hero at spawn with 150 HP and 3 potions, no enemies, all waves unspawned, 4 civilians captured, toast `MISSION RESET` |

### 6.3 Not covered in the browser (covered by headless tests)

- **Brute Ground Slam** telegraph, ring and hit: the brute used Crushing Cleave in the browser run before the automation lost track of the fight; Ground Slam is covered by `ai_brute_slam` (19 checks) and `mission_scene_phase4`.
- **Commander Rallying Cry** visual buff aura on allies and Throwing Knife: covered by `ai_commander` (25 checks) and `mission_scene_phase4`.
- **Potion-at-capacity reward reroll** in the browser: the third potion claim happened after a potion was used, so the hero was not at the cap at claim time. Covered by `reward_table_rolls` (136 checks).
- **Flinch and death animations by eye**: enemy state `dead` and `die` animation names are checked headless (`ai_patrol_detect_attack`, `ai_reactions_and_return`); the browser run shows dead bandits on the ground in `phase-4-all-rescued.png` but did not record the animation frames.
- **Multiplayer**: separate clients and server authority are Phase 5. Snapshot, restore and remote-outcome application are verified headless (`custom_types_and_sync`).
- **Waves 3 and 4** were cleared while the browser automation was between tool calls; their results were read from the debug state (dead enemies, hit counts, wave events) and the end state was captured in `phase-4-all-rescued.png`.

### 6.4 Screenshots

| File | Shows |
| --- | --- |
| `phase-4-main-menu.png` | Main menu, version 0.5.0, phase 4 prototype |
| `phase-4-mission1-briefing.png` | Mission 1 briefing with the Phase 4 slice note and controls |
| `phase-4-mission1-spawn.png` | Mission 1 start, Berserker 150/150, `BANDITS 0   RESCUED 0/4` |
| `phase-4-wave1-swordsmen.png` | Wave 1: two Bandit Swordsmen with name tags and HP bars, ROPE bar, wave toast |
| `phase-4-rescue-waiting.png` | Freed woodcutter with the `F: RESCUE` plate and waiting indicator |
| `phase-4-rescue-reward.png` | Downed overlay at the rescue moment; HUD buff chip `WIND STEP`, `RESCUED 1/4`, `RESCUED` tag, Bandit Brute name tag and HP bar |
| `phase-4-all-rescued.png` | End state: `BANDITS 0   RESCUED 4/4`, freed civilians, `RESCUED` tags, dead bandits |

## 7. Preserved Systems

Unchanged and re-verified: loading screen, main menu, multiplayer menu shell, settings, credits, Phase 1 test level and input map, combat arena and the Phase 2 combat core (885 checks), the five heroes, character selection and Mission 1 briefing/practice stretch (1082 Phase 3 checks, including the 6 practice targets and practice attacks at x up to 1340), the connection proof, the server and protocol v1, all existing shared data files.

## 8. Outstanding by Design (Not Phase 4 Scope)

- Phase 5: online multiplayer, server-authoritative combat/rescue/rewards, lobby, revive and mission failure flow. The rescue manager already exposes events, snapshots and remote-state entry points for it.
- Phase 6: full Mission 1 level, objectives, story scenes and Rusk, the Bandit Captain; the current Mission 1 scene is the Phase 4 playable slice.
- Phase 7: loot containers and progression. Rewards here come only from civilian reward tables.
- Audio/SFX playback (data has `sfx` names; no audio assets yet).
- Production polish of the enemy/civilian VFX and UI (Phase 8/9); balance tuning (Phase 10).

## 9. Approval Gate

All Phase 4 deliverables are implemented and demonstrated:

- Four bandit archetypes with patrol, detection, pursuit, attacking, reposition, special abilities, damage reactions and death (§2.1, §2.2), verified headless and in the Web build (§6).
- Enemy configurations, AI profiles, attack lists and behaviours come from reusable data (§2.1, §2.2).
- Civilian rescue: rope-only damage, rope break → rescue animation → waiting → indicator → Interact → one reward, claim-once, rewards from configurable tables with potion-at-capacity reroll (§2.3, §2.4), verified headless and in the Web build.
- Future-proofing for new civilian types, reward tables, enemy archetypes and encounter layouts, plus the snapshot / remote-state path for multiplayer (§2.5), verified headless.
- Not-covered browser items are listed openly (§6.3).

**Phase 5 has not been started.** Work on Phase 5 begins only after explicit approval of this report.
