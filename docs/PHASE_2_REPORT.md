# Phase 2 Report — Combat and Ability Framework

| Field | Value |
| --- | --- |
| Date | 2026-12-21 |
| Build | Web export, `0.3.0`, phase label "PHASE 2 PROTOTYPE" |
| Scope | Character statistics, health, mana, combat, ability framework, buff framework, basic HUD, combat test arena |
| Status | **Complete — awaiting approval. Phase 3 has not started.** |
| Evidence | [`docs/evidence/`](evidence) (`phase-2-*`), automated logs and browser results listed in §5 |

## 1. Summary

Phase 2 adds a reusable, data-driven combat core for heroes, enemies and bosses, and a playable combat arena that proves every system with real gameplay in the exported browser build.

- The combat core is pure logic in `client/src/combat/`. It has no scene nodes and no hero or enemy values inside. Every number comes from `shared/data/` (`balance.json`, `heroes.json`, `buffs.json`, `training.json`).
- The arena (`client/src/arena/`) is a test harness on top of that core. The main menu has a new **COMBAT ARENA** entry. Any of the five heroes can be taken into the arena.
- All approved 2026-12-21 aiming and ability rules are implemented: mouse-cursor aiming, one right-click ability at the cursor area (clamped to range), cooldown plus mana cost on every ability, the Templar's **Shield** and the Healer's **Heal**.
- All Phase 1 systems still work. The Phase 1 test level, its hero, HUD, pause overlay, settings, credits and multiplayer shell were checked again in the browser (§5.3).
- Automated checks: **885** headless combat checks passed (21 sections), **13** server/data tests passed, input map check passed. Browser checks: no console errors. Details in §5.

![Arena — Templar between buff pedestals](evidence/phase-2-arena-templar.png)

## 2. Deliverables Checklist

Every item in the Phase 2 request is covered. "Headless" means proven by the automated combat test suite; "Browser" means seen in the exported Web build through real input.

### 2.1 Character statistics

| Requirement | Where | Verified |
| --- | --- | --- |
| Maximum HP, current HP | `CombatStats` fields `hp`, `maxHp`; `max_hp()` includes bonus HP percent | Headless + Browser |
| Damage | `base_damage` + `damage_percent` → `damage()` | Headless + Browser (Battle Fury 22.5, Enrage 32.2) |
| Maximum and current mana | `mana`, `maxMana` | Headless + Browser |
| Movement speed | `move_speed` + `move_speed_percent`, slow, block modifiers | Headless + Browser (Enrage 230 → 253) |
| Attack speed | `attack_interval` + `attack_speed_percent` → `attack_speed()`; attack cooldowns scale with it | Headless + Browser (Enrage 0.42 → 0.311 s) |
| Defence | `defense` (0..1 damage reduction from defence) | Headless + Browser (Templar 25%, dummy 10%) |
| Critical hit chance | `crit_chance` + rule `critMultiplier` | Headless; Browser crit roll occurred once in a 26-hit fight |
| All values configurable | Hero stats in `heroes.json`; dummy stats in `training.json`; rules in `balance.json`; no hero/enemy constants in generic combat scripts | Headless (fixture and boss reuse sections) |

### 2.2 Health system

| Requirement | Behaviour | Verified |
| --- | --- | --- |
| Taking damage | Formula: max(1, round(base × crit × damage % × (1 − defence) × (1 − damage reduction))) → shield pool → HP | Headless + Browser |
| Healing | Clamped to maximum HP; inert on downed or dead targets | Headless + Browser (potions, Heal) |
| HP limits | Clamped 0..max HP always; bonus HP loss clamps current HP | Headless |
| Death / downed | Hero: `downed` at 0 HP, short downed timer, auto-revive at spawn with 35% HP and full potions. Enemies: `death` event, respawn timer for dummies | Headless + Browser (Archer downed → revived at 32/90 HP, 3 potions) |
| Damage numbers | Floating numbers from `damage`/`heal` events (white for normal, gold-orange for crits, green for heals) | Browser screenshots |
| Hit reactions | Hit flash, knockback velocity, flinch (configurable flinch resistance) | Headless + Browser (dummy knocked 470 → 478.3 on one sword hit) |
| Damage reduction | `damageReduction` from buffs/abilities as a fraction (cap 0.80), on top of defence (cap 0.75) | Headless + Browser (Iron Skin 25%) |
| Temporary bonus HP | Buff modifier `bonusMaxHpPercent`; shown as `+N BONUS HP` on the HUD | Headless + Browser (Temporary Vigor: 170 → 221 max HP, +51) |

### 2.3 Mana system

| Requirement | Behaviour | Verified |
| --- | --- | --- |
| Mana consumption | Deducted when a cast starts | Headless + Browser (Shield 70 → 31.17, Heal 120 → 94, Volley 35, Enrage 30, Ice Blast 45) |
| Mana regeneration | Continuous per-second rate; casting does not stop it; modified by `manaRegenPercent` | Headless + Browser |
| Maximum mana | Configurable per hero; clamped | Headless |
| Ability mana costs | `manaCost` on every ability in `heroes.json` | Headless + Browser HUD shows "40 MANA" / "NEED 40" |
| Configurable regeneration rates | `manaRegen` per hero; Arcane Flow pedestal doubles it | Headless |
| Blocked without sufficient mana | `cast_failed` reason `mana`, no cast, no cooldown, no deduction; HUD shows "NOT ENOUGH MANA" and a red cost | Headless only (see §5.4) |

### 2.4 Combat system

| Requirement | Behaviour | Verified |
| --- | --- | --- |
| Melee attacks | `melee_arc`: arc toward the cursor, range, arc angle, multi-target | Headless + Browser (Sword Slash 16 dmg, Dual Axe Swing 29 dmg enraged) |
| Ranged attacks | `projectile` abilities and dummy swings | Headless + Browser (Longbow Shot 13, Radiant Bolt 10, Fireball 18) |
| Projectile attacks | `CombatProjectile` with speed, radius, range, lifetime, gravity option, splash radius; sub-stepped so fast shots do not tunnel | Headless + Browser |
| Area-of-effect attacks | `area_barrage` (Volley: 5 ticks of 9), areas in the engine, alpha radius and tick interval | Headless + Browser (420 → 375) |
| Hitboxes and hurtboxes | Every combatant has a body box and hurtbox (standing/crouching sized); overlap tests for arcs, areas and projectiles | Headless |
| Knockback | Direction from attacker to target, strength, resistance and arena bounds | Headless + Browser |
| Critical hits | `critChance` roll per hit (disabled for DoT), `critMultiplier` 1.5, `crit: true` in events, bigger gold number | Headless |
| Damage-over-time effects | `damage_over_time` ability kind and `StatusSet.dots`; ticks use a snapshot of the caster's damage; ticks do not crit | Headless |
| Enemy death | `death` event with source, target and ability; dummy respawn timer in arena | Headless + Browser ("SPARRING DUMMY DOWN", respawn at 4 s with full HP) |

### 2.5 Ability framework

Every ability in `heroes.json` has: `name`, `description`, `manaCost`, `cooldownSeconds`, `durationSeconds` where used, `range`, damage or healing amount, `targeting`, `animation`, `vfx`, `sfx`. The server validator enforces required fields per ability kind.

| Ability type | Engine kind | Used by (Phase 2) | Verified |
| --- | --- | --- | --- |
| Direct damage | `projectile`, `melee_arc`, `direct_damage` | All primary attacks | Headless + Browser |
| AOE damage | `area_damage`, `area_barrage` | Archer Volley | Headless + Browser |
| Healing | `direct_heal`, `area_heal` | Healer Heal | Headless + Browser |
| Shields | `shield` | Templar Shield (self or cursor ally, 60 absorb, 6 s) | Headless + Browser |
| Damage reduction | `self_buff` with DR modifier / dedicated kind | Pedestal buffs and test fixtures | Headless + Browser (Iron Skin) |
| Attack speed buffs | `self_buff` modifier `attackSpeedPercent` | Berserker Enrage, Quick Hands pedestal | Headless; Enrage in Browser |
| Movement speed buffs | `self_buff` modifier `moveSpeedPercent` | Enrage, Wind Step pedestal | Headless; Enrage in Browser |
| Crowd control | Slow, stun, freeze kinds | Ice Blast freeze, boss slow rule | Headless; Ice Blast in Browser |
| Freezing | `area_freeze` | Mage Ice Blast (3 s freeze, 6 s immunity after) | Headless + Browser |
| Blocking | `block` channel with `damageReduction` and `moveSpeedPercent` | No Phase 2 hero uses it; available for later heroes/enemies | Headless only |

Ability pipeline: `try_cast` checks downed state, cooldown, mana, then starts a cast (cast time from data) or resolves at once. Resolution applies targeting (aimed direction, aimed point clamped to range, cursor ally or self), damage or healing, projectiles, areas, buffs or shields. Casts interrupted by freeze or stun refund mana and start no cooldown; a downed caster cancels the cast with no refund.

### 2.6 Buff framework

| Requirement | Behaviour | Verified |
| --- | --- | --- |
| Configurable strength | `modifiers` in `buffs.json` (percent units for stats, fraction for damage reduction) | Headless |
| Duration | `durationSeconds` per buff | Headless + Browser |
| Activation | `buff_applied` / `buff_refreshed` events, `BUFF: <NAME>` toast, HUD buff row with icon, name and countdown, world orb over the hero | Headless + Browser |
| Expiration | `buff_expired` event, `BUFF ENDED: <NAME>` toast, HUD row removed, world indicator removed | Headless + Browser |
| Visual indicator | HUD buff list (colored diamond + name + seconds) and floating orb colored per buff | Browser screenshots |
| Proper stat removal | Stats are recomputed from the summed active modifiers on every change; expiry restores base values | Headless + Browser (after all buffs expired: damage 18, max HP 170, bonus HP 0, DR 0, move 205, interval 0.55) |
| No indefinite stacking | One entry per buff id in `StatusSet.buffs`; re-applying refreshes the timer only; a shield replaces and never stacks | Headless |

### 2.7 Basic HUD

| Requirement | Where | Verified |
| --- | --- | --- |
| HP (bar, numbers, bonus HP marker) | Top-left status panel | Browser screenshot |
| Mana (bar, numbers) | Top-left status panel | Browser screenshot |
| Ability icons | Two slots: primary and ability 1, each with a per-kind glyph, name, key and mana cost | Browser screenshot |
| Cooldowns | Dark overlay, seconds countdown, recovering bar under the icon, ready pip; "NEED n" when mana is short | Browser screenshot (Ice Blast "11", Heal "8.9") |
| Potion count placeholder | Flask icon, key label and `x3` count; turns red when empty | Browser screenshot |
| Extras | Shield pip on the HP bar, buff list, status flags (FROZEN, STUNNED, SLOWED, BLOCKING), toast line, downed overlay, pause overlay | Browser screenshots |

### 2.8 Combat testing arena

Menu **COMBAT ARENA** → character select (subtitle "COMBAT ARENA", button "ENTER ARENA") → arena.

- Arena floor 1280 × 360 with the ground line at y = 320, camera follow, parallax backdrop, pillars.
- Spawn at x = 96. Sparring Dummy at x = 470 (420 HP, 10% defence, telegraphed swing: 8 damage + base 2, 70 knockback, 2.2 s cooldown, respawn 4 s). Three passive Training Dummies at x = 700, 900, 1100 (300 HP, respawn 4 s).
- Six buff pedestals: Battle Fury (x 130), Quick Hands (175), Wind Step (220), Temporary Vigor (270), Iron Skin (320), Arcane Flow (370). Stand in range (36 px) and press F to take the nearest pedestal's buff; the pedestal then recharges for 4 s.
- Potions: Q heals 40% of max HP, 3 charges, refilled on revive.
- Hero downed → overlay with revive countdown → auto-revive at spawn after 2.5 s with 35% HP and full potions.
- Pause (Esc or MENU): RESUME, RESET ARENA, RETURN TO MENU. Reset rebuilds the fight and zeroes the arena clock.

### 2.9 Reuse for future heroes, enemies and bosses

- `Combatant.from_hero(def, rules)` builds a hero from data. `Combatant.from_definition(def, rules)` builds any enemy, dummy or boss from data (stats, body box, hurtbox, attacks, boss flag).
- The headless suite includes fixture enemies and a boss to prove reuse without arena code: a boss takes 30% slow for 1.5 s instead of a freeze, defence and damage reduction caps hold, DoT, splash on two targets and blocking work on any combatant.
- The arena itself only reads `training.json` and `heroes.json`; a new hero or dummy needs a data entry, not code.

## 3. Data and Server Changes

| File | Change |
| --- | --- |
| `shared/data/heroes.json` | Data version 0.2.0. Ten abilities (primary + one ability per hero). Templar **Shield** (`shield`, cursor ally or self, 40 mana, 11 s cd, 0.30 s cast, 480 range, 70 pick radius, 60 absorb, 6 s). Healer **Heal** (`area_heal`, 40 mana, 10 s cd, 0.35 s cast, 480 range, 100 radius, 30 HP); Radiant Bolt damages enemies only. Every ability has manaCost, cooldown, targeting, animation, vfx, sfx. |
| `shared/data/training.json` | New. Arena size, ground line, spawn, hero respawn time, potion count, pedestal range and cooldown, two dummy definitions (`training_dummy`, `sparring_dummy`), four dummy spawns, six pedestal entries with buff ids. |
| `shared/data/buffs.json` | Unchanged (six buffs). Now also read by the client combat core. |
| `server/src/data/schemas.ts` | Adds the training schema; ability schema enforces kind-specific required fields. |
| `server/src/data/loader.ts` | Loads and validates `training.json`; cross-checks pedestal buff ids, dummy references and arena bounds; summary adds `trainingDummies`, `trainingSpawns`, `buffPedestals`. |
| `tests/data.test.mjs` | Updated for 10 abilities, Shield and Heal, and the training data checks. |
| `client/data/*` | Regenerated with `node tools/sync_client_data.mjs` (8 files including `training.json`). |

`npm run validate:data`: valid — 5 heroes, 10 abilities, 5 enemy archetypes, 6 buffs, 2 training dummies, 4 training spawns, 6 buff pedestals. `npm test`: 13 tests passed.

## 4. Code Added or Changed

### 4.1 Combat core (`client/src/combat/`) — pure logic, no nodes

| File | Role |
| --- | --- |
| `combat_rules.gd` | Rules loaded from `balance.json`: crit multiplier, minimum damage, defence cap, damage reduction cap, freeze immunity, boss slow rule, potion and revive percents, stat factor limits. |
| `combat_stats.gd` | Configurable stats and derived values (damage, attack speed, max HP with bonus HP, move speed, clamping). |
| `combat_resolver.gd` | Static damage math: crit roll, defence, damage reduction, minimum damage, rounding. |
| `status_set.gd` | Timed state: buffs (one entry per id, refresh only), slows, dots, shield, freeze with immunity, stun, blocking. |
| `combat_projectile.gd` | Projectile data: position, velocity, radius, lifetime, range left, splash, gravity. |
| `combatant.gd` | One fighter: stats, body and hurtbox, health, shield, mana, cooldowns, buffs, dots, knockback, downed/dead state, signals and debug snapshot. |
| `combat_engine.gd` | World: combatants, casts, areas, projectiles, event queue, ability resolution for all kinds, targeting and range clamping, attack-speed-scaled cooldowns, boss/enemy helpers. |

### 4.2 Arena (`client/src/arena/`, `client/scenes/mission/combat_arena.tscn`)

| File | Role |
| --- | --- |
| `arena.gd` | Orchestrator: loads data, owns the engine and hero, dummies, pedestals, potions, pause, reset, debug state. |
| `arena_hero.gd` | `CharacterBody2D` input reader with latched press edges for primary, ability, potion, interact, jump, crouch, pause. |
| `arena_world.gd` | Draws floor, pillars, pedestals with staggered labels and the single F prompt, dummies with attack telegraph, ice, shields, HP bars and status marks. |
| `arena_fx.gd` | Reticle, aim and area preview, hero puppet, projectiles, areas, heal pulses, melee slashes, damage and heal numbers, buff orbs, hit flashes. |
| `arena_hud.gd` | CanvasLayer HUD described in §2.7, including the pause overlay and downed overlay. |

### 4.3 Shell, data and tools

- `client/src/app.gd`: registers the `combat_arena` screen, passes the chosen hero to it, version `0.3.0`, phase 2.
- `client/src/ui/main_menu.gd`: fifth button **COMBAT ARENA**; `character_select.gd` supports the arena mode (subtitle, ENTER ARENA); loading, credits and settings labels say Phase 2.
- `client/src/data/hero_data.gd`: `load_buffs()`, `load_training()`.
- `client/project.godot`: version 0.3.0. Input actions are unchanged from Phase 1 (11 actions including the legacy `aim_up`).
- `tools/test_combat.gd`: headless test suite (885 checks) with per-section output.

### 4.4 Design decisions recorded here

1. **Attack cooldowns scale with attack speed.** Cooldowns of `melee_arc`, `projectile`, `direct_damage` and `damage_over_time` divide the data cooldown by the attack speed multiplier. Spell cooldowns are fixed. Enrage therefore shortens the Berserker's swing gap from 0.42 s to 0.311 s but not its 18 s cooldown.
2. **Buffs never stack.** One entry per buff id; re-applying resets the timer to the full duration. Shields replace and never stack. Sums of different buffs are additive, then capped by the rules (defence 0.75, damage reduction 0.80).
3. **Units.** Buff and ability modifiers use percent units (`damagePercent: 25` means +25%). The `damageReduction` modifier is a 0..1 fraction (`0.25` means 25%). The data loader checks the ranges.
4. **Casting and mana.** Casting does not pause mana regeneration. Mana is spent when the cast starts. A freeze or stun during the cast refunds the mana and starts no cooldown. A downed caster loses the cast and the mana.
5. **Freeze and bosses.** A frozen target cannot act and counts as slowed by 100%. When the freeze ends the target is immune to freeze for 6 s. Bosses are not frozen: they get a 30% slow for 1.5 s instead.
6. **`aim_up` is kept only for the Phase 1 test level.** The combat arena does not read `W` or `aim_up`; it aims only with the mouse cursor. Keeping the action preserves the Phase 1 test level exactly; the network input plan will drop it in Phase 5.
7. **Pedestal interaction.** F takes the nearest pedestal in range. A pedestal recharges for 4 s after use. The F prompt is drawn only above that nearest pedestal.
8. **Arena reset.** RESET ARENA rebuilds the engine, hero, dummies and pedestals, and resets the arena clock. It does not touch the Phase 1 test level or any settings.

## 5. Testing

### 5.1 Automated checks (run on the final code)

| Check | Command | Result | Log |
| --- | --- | --- | --- |
| Combat framework (Godot headless) | `cd client && godot --headless --path . --script ../tools/test_combat.gd` | **885 passed, 0 failed** | [`phase-2-combat-tests.txt`](evidence/phase-2-combat-tests.txt) |
| Server data validation | `cd server && npm run validate:data` | valid | — |
| Server contract and data tests | `cd server && npm test` | **13 passed, 0 failed** | [`phase-2-server-data-tests.txt`](evidence/phase-2-server-data-tests.txt) |
| Input map | `cd client && godot --headless --path . --script ../tools/verify_input_map.gd` | OK: 11 actions, 22 events, defaults match Phase 1 | [`phase-2-input-map-check.txt`](evidence/phase-2-input-map-check.txt) |
| Arena scene boot | `godot --headless --path . res://scenes/mission/combat_arena.tscn --quit-after 80` | no script errors | — |
| Web export | `godot --headless --path . --export-release "Web" build/web/index.html` | OK, `index.pck` 392,420 bytes | — |

Combat suite sections (all passing):

| Section | Checks | Section | Checks |
| --- | ---: | --- | ---: |
| rules_and_statistics | 53 | shield_targeting | 21 |
| damage_formula | 19 | enrage_self_buff | 30 |
| health_healing_hit_reaction | 21 | crowd_control_freeze_stun_slow | 48 |
| shields | 25 | cast_interrupts | 23 |
| mana_and_cooldowns | 40 | blocking | 37 |
| buff_framework | 52 | damage_over_time | 24 |
| all_pedestal_buffs | 84 | death_downed_respawn_revive | 39 |
| melee_attacks | 25 | training_data_and_sparring_dummy | 39 |
| projectiles_ranged_splash | 25 | boss_and_enemy_reuse | 34 |
| area_barrage | 23 | ability_metadata_coverage | 199 |
| healing_and_direct_heal | 24 | **Total** | **885** |

The suite uses the canonical data files plus test-fixture definitions, so it proves the core without the arena: stats and rules, every ability kind, every pedestal buff alone and together, interrupts, blocking, DoT, death paths, a fixture boss and metadata coverage for all ten hero abilities.

### 5.2 Browser build

The exported build was served by the local Node server and driven with real mouse and keyboard input in a Chromium browser. Values below were read from the browser debug state after the input. Raw data: [`phase-2-browser-results.json`](evidence/phase-2-browser-results.json). Console errors: none.

**Templar — movement, aim, melee, Shield**

- Walked to the sparring dummy, jumped (apex 42.5 px, landed at ground y 320), kept facing while moving.
- Aimed left and clicked: facing −1, dummy untouched. Aimed right and clicked: Sword Slash hit the dummy for 16 (18 × 0.9 defence), knockback moved it from x 470 to 478.3, cooldown started.
- Right click: Shield cast (0.30 s), mana 70 → 31.17 (40 cost plus regeneration), shield pool 60, 6 s timer, cooldown 11 s, toast "SHIELD ON SELF (+60)".
- A dummy swing of 8 damage was fully absorbed by the shield.
- Right click again during the cooldown: `cast_failed` reason `cooldown`, toast "COOLDOWN 9.0S", HUD slot darkened with a countdown.
- Killed the sparring dummy with 26 swings (26 hits, one critical), death event, toast "SPARRING DUMMY DOWN", respawn after 4 s at x 470 with 420 HP. Dummy knockback pushed it from x 470 to 685.8 over the fight.

**Potions, pause, reset, exit**

- Q at 98/170 HP: 166 HP (+68 = 40%), potions 3 → 2, toast "POTION +68 HP". Second potion capped at 170. Q at full HP: "HP IS ALREADY FULL", potion count unchanged.
- Esc: pause overlay with RESUME, RESET ARENA, RETURN TO MENU (focus on RESUME).
- RESET ARENA: hero 170/170 HP, 70/70 mana, 3 potions, x 96, no buffs, dummy alive at 420 HP; arena clock 6.33 → 0.62.
- RETURN TO MENU: main menu.

**Buff pedestals — activation, stacking check, expiration**

- Temporary Vigor: max HP 170 → 221, bonus HP +51, buff "bonus_health" 20 s, pedestal recharging 4 s, toast "BUFF: TEMPORARY VIGOR".
- Iron Skin: damage reduction 0 → 0.25, buff 15 s, the Vigor buff stayed active, toast "BUFF: IRON SKIN".
- Battle Fury: damage 18 → 22.5 (+25%), buff 20 s, the other two buffs stayed active, toast "BUFF: BATTLE FURY". HUD listed all three buffs with countdowns.
- F again on the same pedestal: "PEDESTAL RECHARGING 3.4S", no second buff entry.
- Iron Skin expired: damage reduction back to 0, toast "BUFF ENDED: IRON SKIN", `buff_expired` event; Fury and Vigor still active with 9.2 s and 3.2 s left.
- After all expired: no buffs, damage 18, max HP 170, bonus HP 0, move speed 205, attack interval 0.55, DR 0. Each buff emitted `buff_expired`.

**Death, downed state and revive (Archer)**

- Stood next to the sparring dummy: 10 damage per hit, 9 hits → downed at 28.2 s (HP 0, downed timer running, overlay "DOWNED" with countdown).
- Revived at spawn after 2.5 s: HP 32 (35% of 90), potions refilled to 3, position (96, 320), toast "REVIVED AT SPAWN". Movement worked again right away.

**Archer — Longbow Shot and Volley**

- Arrow aimed at empty air: expired at maximum range, no hit. Arrow aimed at the dummy: 13 damage (14 × 0.9), events `projectile_spawned`, `damage`, `projectile_hit`.
- Volley: cast 0.25 s, `area_spawned`, 5 ticks of 9 damage (420 → 375 HP, 5 hits), `area_expired`; mana 80 → 45 plus regeneration, cooldown 10 s. Second press: "COOLDOWN 6.2S".

**Berserker — Enrage and attack speed**

- Right click: mana 60 → 30 plus regeneration, cooldown 18 s, buff "enrage_buff" for 6 s. Damage 23 → 32.2 (+40%), attack interval 0.42 → 0.311 s (+35% attack speed), move speed 230 → 253 (+10%), toast "BUFF: ENRAGE".
- Swing while enraged: 29 damage (32.2 × 0.9), against 21 without the buff; dummy knocked from 470 to 485.3.
- After 6 s: `buff_expired`, stats back to 23, 0.42 s and 230.

**Healer — Heal and Radiant Bolt**

- Took one dummy hit: 115 → 105 HP. Stepped back, right click with the cursor on the Healer: cast 0.35 s, HP 105 → 115, mana 120 → 94, cooldown 10 s, events `cast_started`, `heal` (amount 10, target hero), `cast_completed`, rising green pulse VFX.
- Radiant Bolt aimed at the dummy: 420 → 410 HP (10 damage), Healer HP unchanged at 115. Damages enemies only, as approved.

**Mage — Ice Blast and Fireball**

- Ice Blast at the dummy: cast 0.45 s, 420 → 406 HP (14 damage), dummy frozen (flags `frozen`, `slowed`, move speed 0, ice block VFX and area ring), mana 110 → 67.93, cooldown 12 s.
- Freeze ended on its own: flags cleared, freeze immunity 5.72 s left (6 s rule).
- Fireball: projectile flight and hit for 18 damage (406 → 388), events `projectile_spawned`, `damage`, `projectile_hit`.

**Pedestal prompt check**

- Standing between Quick Hands (175) and Wind Step (220): both pedestals reported in range, and only the nearest showed the "F: TAKE" prompt.

### 5.3 Phase 1 regression (same browser session, final build)

- Main menu: version 0.3.0, phase 2, five buttons, focus on PLAY SOLO.
- PLAY SOLO → character select (mode "", button "START RUN", Archer selected) → test level loaded with its Phase 1 HUD ("TEST LEVEL – PLACEHOLDER ART", 11 actions listed including W AIM UP).
- Movement: x 80 → 182 on D. Jump: jump counter 1, landed back on the floor.
- Hold W: `aimingUp` true, `pressedActions` ["aim_up"], action count 1; released: back to false. All 11 actions still bound.
- Esc: pause overlay (RESUME focused, RESPAWN and RETURN TO MENU); RESUME works; HUD MENU → pause → RETURN TO MENU returns to the main menu.
- Settings, Credits and Multiplayer screens open and return to the main menu.
- The Phase 0 proof scene, server `/healthz`, static serving and the 11 protocol tests are untouched.

### 5.4 Not covered in the browser (covered by headless tests)

- **Blocked cast without enough mana.** In the arena, mana regenerates faster than any ability rotation can drain it while the cooldown runs, so this cannot be reached with normal play. The headless suite checks that the cast fails with reason `mana`, spends nothing and starts no cooldown. The HUD "NEED n" state was seen right after a Shield cast.
- **Cast interrupts** (frozen or stunned mid-cast, mana refund, no cooldown) and **downed mid-cast** (no refund).
- **Blocking ability kind**: available and tested; no Phase 2 hero uses it.
- **Boss crowd-control rule**: bosses get a 30% slow for 1.5 s instead of a freeze.
- **Pedestal buffs Quick Hands, Wind Step and Arcane Flow**: tested headless; the browser run took Battle Fury, Temporary Vigor and Iron Skin.
- **Ranged splash on a second target**, **damage over time on a hero**, **flinch resistance** and **defence/damage reduction caps under stacked buffs**.
- **Controller right-stick aiming** is not implemented. Controller buttons for attack, ability, potion, interact, jump and pause work through the action map, but aim direction comes from the mouse cursor only. The mouse-cursor aiming rule is fully implemented for the browser prototype.

### 5.5 Screenshots

| File | Shows |
| --- | --- |
| `phase-2-main-menu.png` | Main menu with COMBAT ARENA, version 0.3.0 |
| `phase-2-character-select-arena.png` | Character select in arena mode ("ENTER ARENA") |
| `phase-2-arena-templar.png` | Arena, Templar, HUD with two ability slots and potion count, pedestal prompt, reticle |
| `phase-2-arena-shield-combat.png`, `phase-2-arena-shield-absorb.png` | Shield active on the Templar, cooldown overlay, HUD shield pip |
| `phase-2-arena-dummy-dead.png` | Sparring dummy down |
| `phase-2-arena-buffs.png`, `phase-2-arena-buff-expired.png` | Three buffs on the HUD and world orbs; buffs after Iron Skin expired |
| `phase-2-arena-enrage.png` | Berserker Enrage buff and stat changes |
| `phase-2-arena-archer-arrows.png`, `phase-2-arena-volley.png` | Arrows and Volley area ticks |
| `phase-2-arena-heal.png` | Healer Heal pulse and cooldown |
| `phase-2-arena-ice-blast.png` | Ice Blast freeze (ice block, area ring, cooldown) |
| `phase-2-arena-downed.png` | Downed overlay with revive countdown |
| `phase-2-arena-pause.png` | Pause overlay (RESUME, RESET ARENA, RETURN TO MENU) |
| `phase-2-phase1-test-level.png`, `phase-2-phase1-aim-up.png`, `phase-2-phase1-pause.png` | Phase 1 test level, aim up hold and pause overlay |
| `phase-2-settings.png`, `phase-2-credits.png`, `phase-2-multiplayer.png` | Phase 1 screens still working |

Note: the gameplay screenshots were taken during the browser runs. The final layout tweaks (wider ability slots, single pedestal prompt, reset clock) were re-checked afterwards on the final build (`phase-2-arena-templar.png` is from the final build); the other gameplay screenshots still show the earlier slot width but the same state values.

### 5.6 Fixes made during browser testing

- HUD ability slots showed "NO ABILITY": the slot drawing expected a nested key that the debug snapshot does not carry. Fixed to read the slot info directly.
- Bottom HUD bar covered the hero's feet and the floor: the bar is now a thin strip below the ground line (y ≥ 322), the controls hint moved to the top centre and the pedestal hint sits on the strip.
- Ability name and cooldown digits overlapped: slots widened to 144 px.
- Pedestal labels overlapped the hero at spawn: the spawn moved to x 96 and pedestal 0 to x 130; only the nearest in-range pedestal shows F: TAKE.
- RESET ARENA kept the old clock value: the arena clock is reset with the arena state.

## 6. Preserved Phase 1 Systems

Unchanged and re-verified: loading screen, main menu (now five buttons), character select for Play Solo, multiplayer menu shell, settings (audio, display, zoom, keybinds, controller, persistence), credits, placeholder hero, test level with its geometry and HUD, camera rig, test backdrop, hero puppets, UI kit, web bridge, input map with 11 actions, Phase 0 proof scene, server, protocol v1 and its tests.

## 7. Outstanding by Design (Not Phase 2 Scope)

- Phase 3: full hero kits, per-hero animation and presentation polish, character select update for the new abilities' final art.
- Controller right-stick aiming.
- Audio and SFX playback (data has `sfx` names; no audio assets yet).
- Networked combat, server-side simulation and prediction (Phase 5).
- Production art, animation frames and final VFX art (Phase 8).
- Balance tuning (Phase 10). All Phase 2 numbers are initial values from `shared/data/`.

## 8. Notes and Risks for Later Phases

1. **Two rule runtimes.** The combat core is GDScript for Solo and the arena. Multiplayer combat will live in the TypeScript server simulation. `balance.json`, `heroes.json`, `buffs.json` and rule values are shared data; conformance vectors for damage, cooldowns and buffs should be built from the headless suite when the server simulation starts.
2. **The arena is a test harness, not the mission runtime.** It calls `CombatEngine` directly. The session boundary (`LocalSession` / `RemoteSession`) is still planned; the pure-logic engine can be wrapped by a session later.
3. **Tuning placeholders.** Dummy damage (8 + base 2), pedestal buffs and arena positions are training values. They are not mission balance.
4. **`aim_up` remains in the input map** for the Phase 1 test level. It is unused in the arena. Removing it later must be done together with the test level and the network input state.
5. **Screen size.** The arena keeps the Phase 1 logical 640 × 360 view; the 1280 px arena scrolls horizontally with the camera.

## 9. Approval Gate

All Phase 2 deliverables are implemented and demonstrated:

- Statistics, health, mana, combat, abilities, buffs, HUD and the combat arena are in the exported browser build (§5.2).
- Automated checks pass: 885 combat checks, 13 server/data tests, data validation, input map check (§5.1).
- Phase 1 regression passes in the browser (§5.3).
- Not-covered items are listed openly in §5.4.

**Phase 3 has not been started.** Work on Phase 3 begins only after explicit approval of this report.
