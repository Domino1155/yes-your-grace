# Realmbreakers — Game Design Document

| Field | Value |
| --- | --- |
| Document version | 0.5 (Phase 2 implementation notes; 2026-12-21 core gameplay update) |
| Date | 2026-12-21 |
| Status | Design baseline. Phase 1 shell and test level plus the Phase 2 combat framework and combat arena are implemented. The 2026-12-21 aiming and ability rules are implemented in the arena and in the data. |
| Working title | **Realmbreakers** (working title, not final branding) |
| Related documents | [Narrative Bible](NARRATIVE_BIBLE.md), [Network Protocol](NETWORK_PROTOCOL.md), [Technical Architecture](TECHNICAL_ARCHITECTURE.md), [Art Direction](ART_DIRECTION.md), [Development Roadmap](DEVELOPMENT_ROADMAP.md), [Phase 0 Report](PHASE_0_REPORT.md), [Phase 1 Report](PHASE_1_REPORT.md), [Phase 2 Report](PHASE_2_REPORT.md) |
| Canonical data | [`shared/data/`](../shared/data) |

Numbers in this document come from [`shared/data/`](../shared/data), which is the single source of truth. Change the data files first, then update the document. All values are initial baselines for playtesting, not final balance.

> **Core gameplay update — 2026-12-21 (supersedes older text and older phase prompts):**
>
> - **Aiming:** heroes aim with the mouse cursor. The cursor sets the attack direction and the direction the hero faces. Heroes can move left and right, crouch and jump at the same time. Holding `W` to aim up is a Phase 1 placeholder only; the combat arena (Phase 2) does not use it. The action stays in the input map only so the preserved Phase 1 test level still works.
> - **Abilities:** right click uses the hero's ability at the cursor area (within the ability's range). Every ability requires a cooldown, plus its mana cost. There is no second ability button and no teammate-selection button.
> - **Healer:** Radiant Bolt (left click) damages enemies only and never heals allies. The Healer's ability is **Heal** (right click): it restores HP to allies in an area (AOE) at the cursor. It replaces single-target Healing and Shield Bubble.
> - **Templar:** the Templar's ability is **Shield** (right click on himself or an ally): it grants a temporary shield that absorbs damage. It replaces Shield Block.
>
> If an older phase prompt or older text names Shield Block, Shield Bubble, single-target Healing, teammate selection (`Tab`), Ability 2 (`L`), Aim Down, or holding `W` to aim up, these rules win. The [Design Change Log](#16-design-change-log) records the change. Phase 2 updated `shared/data/heroes.json`, the schema and the tests to Shield and Heal (10 abilities).

---

## 1. Vision

**Realmbreakers** is a 1–4 player cooperative side-scrolling action game in a modern pixel-art style inspired by Metal Slug. Players choose fantasy heroes, fight through a hand-built bandit-held forest, rescue captured villagers, collect supplies, and defeat a large boss at the end of each 15–20 minute mission.

### Story and campaign frame

The main story, *The Legend of Drakmor*, is recorded in the [Narrative Bible](NARRATIVE_BIBLE.md). That document is the authoritative source for characters, world history, all nine missions, boss identities, dialogue and narrative rules. This design document controls gameplay rules and numbers for Mission 1.

- **Kingdom:** Eldoria, protected for centuries by the Eternal Seal.
- **Hidden threat:** Nharos, the God of Ruin, is imprisoned beneath the volcanic mountain Dreadmaw. The Seal is maintained by five ancient relics.
- **True villain:** Lord Malrec, the King's trusted advisor, secretly leads the Order of the Ashen Crown. He wants Princess Elara's blood to free Nharos and rule beside him.
- **Apparent villain:** Drakmor, the ancient dragon of Dreadmaw. The kingdom believes he destroyed villages and kidnapped Princess Elara. The truth is revealed later in the campaign.
- **Heroes' patron:** King Aldric III.
- **Campaign shape:** nine connected missions. Each boss reveals a clue that leads to the next mission. Missions 1 and 2 (Blackthorn Fortress) are built in the current development scope.

### Design pillars

1. **Readable co-op action.** Every enemy attack has a clear telegraph. Every hero has a distinct silhouette, role and colour identity.
2. **Hero identity over generic damage.** Each of the five heroes changes how the team solves a fight: range, defence, melee pressure, support or crowd control.
3. **Rescue has a cost and a reward.** Ropes are attacked, not civilians. The player who frees and interacts with a civilian earns the reward, and that claim is protected by the server.
4. **A complete short adventure.** A mission has an introduction, rising encounters, breathing room, a boss build-up and a clear ending. It is not an endless enemy spawner.
5. **The browser is the product.** Solo play works in a normal browser tab. Co-op uses a room code or invite link and an authoritative server that never trusts client-reported damage, loot or progress.

### Non-goals for v1

- No PvP, competitive ranking, guilds, trading or real-money systems.
- No 3D gameplay, C# code or browser-incompatible networking.
- No procedural level generation. Mission 1 is hand-built.
- No Missions 3–9 content in the current scope. The [Narrative Bible](NARRATIVE_BIBLE.md) is the blueprint for later missions, but only Missions 1 and 2 are configured and playable until the next mission is approved.

---

## 2. Platform, Modes and Session Flow

- **Primary platform:** Desktop web browser through the Godot 4.8 Web export (WebAssembly + WebGL 2.0, Compatibility renderer, single-threaded).
- **Modes:** Play Solo (one player) and Multiplayer (1–4 players in a private party).
- **Input:** Keyboard and mouse, and game controllers. Bindings are configurable in Settings.
- **Hosting:** A website URL. No download or installation. Online play uses secure WSS.

### Screen flow

```text
Loading screen
  -> Main Menu
       -> Play Solo -> Character Selection -> Mission 1 -> Mission Results
       -> Multiplayer -> Create Party / Join Party / Enter Room Code
                         -> Lobby (hero select, ready, host start)
                         -> Mission 1 -> Mission Results -> Next Mission confirmation
       -> Settings (audio, fullscreen, camera zoom, keybinds, controller)
       -> Credits
  -> Mission Results -> Replay Mission / Next Mission / Return to Main Menu
  -> Mission Failed -> Retry Mission / Return to Main Menu
```

Invitation links use the form `https://<game-host>/?room=<ROOM_CODE>`. The link opens the game, fills in the room code and joins through the normal lobby validation.

---

## 3. Controls

### 3.1 Phase 1 implemented defaults (current browser prototype)

These bindings are implemented in the Phase 1 browser build. Keyboard and mouse bindings are remappable in Settings; no raw key codes appear in gameplay code.

| Action | Keyboard / mouse default | Controller default (standard mapping) |
| --- | --- | --- |
| Move Left / Move Right | `A` / `D` | Left stick left / right |
| Jump (variable height) | `Space` | A / Cross |
| Crouch | `S` | Left stick down |
| Aim Up (Phase 1 placeholder only) | `W` | Left stick up |
| Primary Attack | Left mouse button | X / Square |
| Use Ability | Right mouse button | Y / Triangle |
| Use Potion | `Q` | LB / L1 |
| Revive (hold near a downed teammate) | `E` | RT / R2 held |
| Interact (civilians, chests, supply boxes) | `F` | RB / R1 |
| Pause / menu | `Esc` | Start |

- Remapping: click a binding in Settings, then press a key or mouse button. Esc cancels capture. A key or button already in use swaps the two actions. RESET restores all default bindings.
- Controller defaults are fixed in Phase 1. Settings can switch all controller input ON or OFF and set the stick deadzone (0.1–0.8, default 0.35).
- Menus use arrow keys / left stick / D-pad to move focus, Enter or controller A to confirm, and Esc or controller B to go back.
- Crouch + Jump drops through one-way wooden platforms (placeholder traversal rule for the test level).
- Touch controls are not a Phase 1 requirement. The layout stays touch-ready, but desktop browser play comes first.
- The browser prevents fullscreen unless it is requested from a real input event. Fullscreen is wired to a button or key handler, not a background call.

### 3.2 Aiming and abilities (approved 2026-12-21, from Phase 2 onward)

- **Mouse aiming:** the hero aims at the mouse cursor. The cursor position sets both the attack direction and the direction the hero looks (facing). The hero can move left and right, crouch and jump at the same time; movement never changes facing. The hero turns to face the cursor.
- **Left click = primary attack:** attacks toward the cursor. Ranged heroes fire a projectile toward the cursor. Melee heroes swing toward the cursor side, with an upward or downward arc when the cursor is clearly above or below the hero.
- **Right click = ability:** uses the hero's ability. Area and targeted abilities land at the cursor area, clamped to the ability's maximum range from the hero. Self-only abilities (such as Enrage) affect the hero directly.
- **Cooldowns:** every ability has a cooldown (and a mana cost where listed). An ability cannot be used while its cooldown is running or when there is not enough mana. The HUD shows the cooldown state.
- **Aim Up removed from new gameplay:** holding `W` to aim up is a Phase 1 placeholder only. The combat arena (Phase 2) does not read `aim_up` or `W`. The action is kept in the input map only so the preserved Phase 1 test level still works; it is removed with that test level when the mission runtime arrives.
- **Implemented in Phase 2:** mouse-cursor aiming, facing from the cursor, one right-click ability on cooldown with a mana cost, ability range clamping, and the full attack list in §4 (Sword Slash, Longbow Shot, Volley, Dual Axe Swing, Enrage, Radiant Bolt, Heal, Fireball, Ice Blast, Shield).
- **Controller aiming (outstanding):** the right stick should aim and set facing (twin-stick style); X attacks toward the aim direction and Y uses the ability toward it. Controller buttons for attack, ability, potion, interact, jump and pause already work through the action map, but aim direction currently comes from the mouse cursor only.

Planned later-phase actions (added to the remappable set when their systems arrive, not present in Phase 1):

| Action | Keyboard / mouse default | Controller default |
| --- | --- | --- |
| Aim | Mouse cursor position | Right stick |
| Potion revive (near a downed teammate) | `Q` while near the teammate | `LB` / `L1` while near the teammate |

Removed planned actions (2026-12-21): Aim Down (`S`), Ability 2 (`L`) and Select next teammate (`Tab`). Cursor aiming covers aiming downward, each hero has one right-click ability, and the Healer's Heal targets the cursor area instead of a selected teammate.

---

## 4. Heroes

All five initial heroes are unlocked by default. Each hero has maximum HP, current HP, damage, maximum mana, current mana, mana regeneration, movement speed, attack interval, defence, critical hit chance and a unique set of abilities. Values are defined in [`heroes.json`](../shared/data/heroes.json).

### 4.1 Roster summary

| Hero | Role | HP | Damage | Mana | Mana regen/s | Move speed | Attack interval | Defence | Crit | Primary | Ability |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- | --- |
| Archer | Long-range damage | 90 | 14 | 80 | 6.0 | 250 | 0.38 s | 0% | 20% | Longbow Shot | Volley |
| Templar | Defensive frontline | 170 | 18 | 70 | 5.0 | 205 | 0.55 s | 25% | 5% | Sword Slash | Shield (self or ally) |
| Berserker | Aggressive melee damage | 150 | 23 | 60 | 6.0 | 230 | 0.42 s | 10% | 10% | Dual Axe Swing | Enrage |
| Healer | Support | 115 | 11 | 120 | 8.0 | 215 | 0.60 s | 5% | 5% | Radiant Bolt (damages enemies) | Heal (AOE) |
| Mage | Ranged magic and crowd control | 100 | 20 | 110 | 8.0 | 210 | 0.62 s | 0% | 10% | Fireball | Ice Blast |

### 4.2 Archer

- **Role:** Long-range damage dealer. Low HP, high ranged damage, fast attacks and the longest basic attack range.
- **Longbow Shot (primary, left click):** fast arrow fired toward the cursor, 620 px range, 14 physical damage, 0.38 s interval, no mana cost. Can critically hit for 1.5× damage.
- **Volley (Ability, right click):** 35 mana, 10 s cooldown. Marks a ground area at the cursor, clamped to 420 px from the Archer. Over 1.25 s, five ticks of arrows hit every enemy inside a 170 px radius. Each tick deals `6 + 0.3 × Damage` physical damage, applied on the server. Enemies can leave the area between ticks.
- **Weakness:** lowest HP and no defensive ability. Positioning and team protection matter.

### 4.3 Templar

- **Role:** Defensive frontline. Highest HP and defence, broad sword attacks, and a shield he can place on himself or on an ally.
- **Sword Slash (primary, left click):** 110° arc toward the cursor side, 84 px range, 18 physical damage, 0.55 s interval, 80 knockback. No mana cost.
- **Shield (Ability, right click):** targets the Templar or an ally at the cursor, clamped to 480 px. The target gains a temporary shield for 6 s that absorbs up to 60 incoming damage before health is reduced. Excess absorption is lost when the shield expires. A new Shield replaces the previous shield on the same target; it does not stack. 40 mana, 11 s cooldown, 0.30 s cast. If no ally is at the cursor area, the Templar shields himself.
- The shield is instant and does not restrict the Templar: he can still move, jump and attack. **Shield replaces the old Shield Block channel ability** (removed 2026-12-21).
- **Team value:** shields himself or an ally before telegraphed boss attacks, protects downed teammates during a revive and protects the back line.
- Values are provisional and reuse the tuning of the removed Shield Bubble until the Phase 10 balance pass.

### 4.4 Berserker

- **Role:** Aggressive melee damage. High HP and the strongest basic melee attack.
- **Dual Axe Swing (primary, left click):** alternating left/right axe animation toward the cursor side, 100° arc, 80 px range, 23 physical damage, 0.42 s interval, 110 knockback. One hit is resolved per swing; the axe hand alternates for the animation.
- **Enrage (Ability, right click):** 30 mana, 18 s cooldown, 6 s duration. Self-buff: it affects the Berserker directly, not the cursor area. While active: +40% damage, +35% attack speed and +10% movement speed. A red-orange aura and altered idle/attack frames make the state obvious to the player and teammates.
- **Weakness:** no block or team protection. Enrage is a window, not a permanent state.

### 4.5 Healer

- **Role:** Support. Moderate HP, lower direct damage and area healing. Like every hero, the Healer can fight: the basic attack damages enemies.
- **Radiant Bolt (primary, left click):** short-range holy bolt fired toward the cursor, 280 px range, 520 px/s projectile speed, 11 magic damage, 0.60 s interval. No mana cost. It **damages enemies only and never heals allies** (changed 2026-12-21).
- **Heal (Ability, right click):** restores HP to all living allies inside an area (AOE) at the cursor, clamped to 480 px cast range. 100 px radius, heals 30 HP per ally (never above maximum HP), 40 mana, 10 s cooldown, 0.35 s cast. The Healer is healed too if inside the area. It does not affect enemies and cannot target downed allies (use Revive or a potion for downed allies).
- **Heal replaces the old single-target Healing and Shield Bubble** (removed 2026-12-21). No teammate selection is needed: the cursor area decides who is healed.
- Values are provisional until the Phase 10 balance pass.

### 4.6 Mage

- **Role:** Ranged magic and crowd control. Moderate HP, strong area control.
- **Fireball (primary, left click):** projectile fired toward the cursor, 520 px range, 430 px/s, 20 magic damage on direct hit. Other enemies within 36 px of the impact take 50% of the damage. 0.62 s interval. No mana cost.
- **Ice Blast (Ability, right click):** 45 mana, 12 s cooldown, 0.45 s cast. Targets an area at the cursor within 380 px. Enemies in a 150 px radius take `12 + 0.2 × Damage` magic damage (16 at baseline). Affected enemies are frozen for 3 s and slowed by 30% for 2 s after the freeze ends. Frozen enemies cannot move, attack or turn. A target that has been frozen gains freeze immunity for 6 s, so repeated Ice Blasts cannot lock enemies forever. Bosses are not frozen; they are slowed by 30% for 1.5 s instead.

### 4.7 Hero uniqueness in multiplayer

The master brief contains two related rules: Phase 3 says duplicate heroes are allowed "unless otherwise configured", while Phase 10 says a selected hero cannot be selected by another player. The production default resolves this in favour of the final Phase 10 rule:

- `balance.json -> rules.allowDuplicateHeroes = false`.
- In a multiplayer lobby, a hero selected by one player is disabled for other players. The server also rejects a duplicate selection attempt.
- Solo play is unaffected.
- The framework remains configurable. Tests or alternate modes can set `allowDuplicateHeroes = true` without rewriting the selection screen.

Hero definitions are data-driven. Adding a sixth hero later means adding a data entry, a sprite set and a showcase scene binding; the selection screen layout reads the hero list instead of hardcoding five cards.

---

## 5. Core Combat Model

The same combat pipeline serves heroes and enemies. The server computes results in multiplayer; solo mode uses the same rules locally.

### 5.1 Damage calculation

For one hit:

```text
raw       = attack.baseDamage + attacker.damage × attack.damageScale
outgoing  = raw × (1 + totalDamagePercent / 100)
if the hit can crit and the crit roll succeeds:
    outgoing = outgoing × critMultiplier                (1.5 at baseline)
afterDef = outgoing × (1 - min(defender.defense, maxDefenseReduction))
afterDR  = afterDef × (1 - min(totalDamageReduction, maxDamageReduction))
final     = max(minDamage, round(afterDR))              (minimum 1)
```

- Shield absorption is applied to `final` before HP is reduced.
- `maxDefenseReduction` is 0.75. `maxDamageReduction` is 0.80, so stacking buffs and the Templar's Shield cannot make a hero immune.
- Damage modifiers from buffs are added together. Attack-speed modifiers are added together. Movement-speed modifiers are added together and clamped so movement never drops below 25% or rises above 250% of base speed.
- Enemy attacks never apply the party-size damage multiplier. Party size scales HP only.
- Damage numbers are displayed on the target. Critical hits use a larger, brighter style.
- Hit reactions: regular enemies flinch according to `flinchResistance`; the boss uses poise and stagger instead of normal flinching.

### 5.2 Health, downed state and revives

- HP is clamped from 0 to maximum HP. Healing cannot exceed maximum HP.
- Reaching 0 HP puts a hero in the **downed** state. Downed heroes cannot move, attack, use abilities or use items. They remain visible on the battlefield with a downed indicator.
- **Normal revive:** a living teammate stays within 100 px and holds Revive for 10 uninterrupted seconds. The reviver cannot move or attack. Any damage to the reviver cancels the channel; the server resets progress. On completion, the downed hero returns with 35% of maximum HP.
- **Potion revive:** a living teammate within 100 px uses one health potion on the downed hero. This revives instantly with 35% of maximum HP and consumes one potion from the reviver's inventory.
- If no player is downed or the target is not downed, the action is rejected.
- If all active, connected players are downed at the same time, the mission fails.

### 5.3 Mana and cooldowns

- Abilities require enough current mana to pay the full cost. The server checks the cost before starting an ability.
- **Every ability requires a cooldown.** An ability cannot be used while its cooldown is running; the server checks both mana and cooldown before accepting it. Cooldowns start on server acceptance and are shown on the HUD. Cooldown reduction is not part of v1.
- **Aim and area targeting:** the client sends the cursor position in world coordinates with the ability press. The server clamps it to the ability's maximum range and resolves the effect at that area. Self-only abilities ignore the cursor.
- Mana regenerates at each hero's rate, modified by `manaRegenPercent`. Mana is clamped to maximum. The old Shield Block channel drain no longer exists.
- Primary attacks cost no mana and have no cooldown; they follow the hero's attack interval.

### 5.4 Buffs and status effects

Buffs are defined in [`buffs.json`](../shared/data/buffs.json). A player holds at most one instance of each buff. A new application refreshes its duration. Different buffs stack additively within the same modifier category.

| Buff ID | Name | Effect | Duration |
| --- | --- | --- | ---: |
| `damage_up` | Battle Fury | +25% damage | 20 s |
| `attack_speed_up` | Quick Hands | +20% attack speed | 20 s |
| `move_speed_up` | Wind Step | +20% movement speed | 20 s |
| `bonus_health` | Temporary Vigor | +30% maximum HP; current HP clamps when it ends | 20 s |
| `damage_reduction` | Iron Skin | +25% damage reduction | 15 s |
| `mana_regen` | Arcane Flow | +100% mana regeneration | 20 s |

Every buff has a configurable strength, duration, HUD icon, activation effect, expiration feedback and stacking rule.

The reusable status framework also supports **damage over time** (for future abilities, hazards or boss fire patches), **slowing**, **freezing**, **shields** (used by the Templar's Shield), **blocking**, **healing over time**, and **crowd-control immunity**. No starting hero uses damage over time in Mission 1.

Resistance rules:

- After a freeze ends, the target cannot be frozen again for 6 s.
- Bosses treat freeze as a 30% slow for 1.5 s and do not stop acting.
- A frozen target takes normal damage and is rendered with an ice overlay and frozen idle frame.
- Stun, root and knockback use the same server-side control ledger as freeze so that immunity is applied consistently.

### 5.5 Combat entity ledger (server-side)

Each combat entity has: `id`, `kind`, `position`, `velocity`, `facing`, `hp`, `maxHp`, `mana`, `maxMana`, `state`, `cooldowns`, `activeBuffs`, `statusEffects`, `poise`, `actionLock`. The server advances this ledger on a fixed tick. Clients receive snapshots and never send HP, cooldown, position or loot values as truth.

---

## 6. Enemies and AI

The first faction is the **Bandits**. All four regular archetypes and the boss are defined in [`enemies.json`](../shared/data/enemies.json).

### 6.1 Bandit archetypes

| Enemy | Tier | HP | Damage | Move speed | Defence | Visual height | Role and behaviour |
| --- | --- | ---: | ---: | ---: | ---: | ---: | --- |
| Bandit Swordsman | Regular | 27.5 | 10 | 130 | 0% | 64 px | Melee chaser. Closes distance and uses a short sword slash. |
| Bandit Archer | Regular | 20 | 9 | 115 | 0% | 64 px | Ranged skirmisher. Keeps about 300 px away, fires arrows, retreats when a player comes within 170 px. |
| Bandit Brute | Regular | 80 | 18 | 75 | 10% | 84 px | Slow heavy melee. Uses a cleave and a ground slam with a 0.8 s warning. |
| Bandit Commander | Elite | 110 | 16 | 105 | 15% | 72 px | Veteran fighter. Uses a sword cut, a throwing knife at mid range, and Rallying Cry. |
| Rusk, the Bandit Captain | Boss | 1800 base | 24 | 88 | 15% | 128 px | Mission 1 boss. Paid to block the northern road. See Section 7. |

Base HP is multiplied by the party-size HP multiplier. Damage stays at baseline for every party size. Base HP of every non-boss enemy was halved on 2026-12-24 (boss base HP is unchanged).

### 6.2 Attack definitions

| Enemy | Attack | Kind | Damage at baseline | Range / trigger | Cooldown | Telegraph |
| --- | --- | --- | ---: | --- | ---: | ---: |
| Swordsman | Rusty Slash | Melee arc, 100° | 10 | 66 px | 1.4 s | 0.32 s |
| Archer | Bandit Arrow | Projectile, 420 px/s | 9 | 520 px; prefers ~300 px | 2.0 s | 0.45 s |
| Brute | Crushing Cleave | Melee arc, 110° | 20 | 88 px | 2.2 s | 0.55 s |
| Brute | Ground Slam | Self-centred AOE, 150 px | 22 | Used within 140 px | 6.0 s | 0.80 s |
| Commander | Officer's Cut | Melee arc, 110° | 16 | 78 px | 1.2 s | 0.30 s |
| Commander | Throwing Knife | Projectile, 480 px/s | 12.8 → 13 | 360 px; used at 180–380 px | 4.5 s | 0.35 s |
| Commander | Rallying Cry | Ally buff, 280 px | +15% damage, +15% attack speed for 6 s | At least 1 nearby ally | 14.0 s | 0.60 s |

Every dangerous attack has a visible warning: a weapon pose plus a ground marker, arc flash or projectile line in the bandit amber/red warning colour. Telegraphs are generated from server state so every player sees the same timing.

### 6.3 AI state machine

Enemies use a reusable profile-driven state machine on the server:

1. **Idle / Patrol** — waits at a spawn or patrols a small platform range until a player enters detection range.
2. **Alert** — short reaction delay and alert animation; detection respects line-of-sight where the level provides it.
3. **Pursue** — moves toward the target using platform-aware steering and a simple jump/drop controller.
4. **Attack** — plays a telegraphed wind-up, resolves the hit during the active window, then recovers.
5. **Reposition** — archers and wounded ranged units retreat to a preferred range; commanders create space for throwing knives.
6. **Use special ability** — brute ground slam, commander Rallying Cry and all boss attacks.
7. **React to damage** — flinch scaled by resistance; bosses use poise and stagger.
8. **Die** — play the death animation, drop loot where defined and notify the mission director.

Enemies return to their posts if every player moves far beyond the disengage range, unless the encounter arena is locked. Enemy AI pauses when no player is connected or alive, and when the server counts zero active players in the room.

---

## 7. Boss: Rusk, the Bandit Captain

Rusk is about twice the visible height of a regular 64 px bandit or hero (128 px visual height, 224×192 px sprite cell). His silhouette is wider and heavier: scarred face, thick beard, battered metal shoulder armour, a fur-lined cloak and an enormous two-handed cleaver. He must read as a boss at a glance. His story role and dialogue are defined in the [Narrative Bible](NARRATIVE_BIBLE.md).

### 7.1 Identity and stats

- **Name:** Rusk, the Bandit Captain. **Enemy data ID:** `rusk`.
- **Character:** ruthless leader of the bandit company on the forest road. He is not particularly intelligent, but he is extremely aggressive. Mission 1 reveals he was paid to block the northern road, not to raid for gold.
- **Base HP:** 1800. **Base damage stat:** 24. **Defence:** 15%. **Move speed:** 88 px/s.
- **Poise:** 320. Incoming HP damage contributes 35% of its raw value as poise damage. Poise recovers at 25 per second after a short delay. When poise breaks, Rusk staggers for 2.4 s, takes normal damage and cannot act. After a stagger, poise cannot break again for 8 s.
- **Charge stagger:** if Shoulder Charge hits a solid arena wall, Rusk is staggered for 1.5 s. This rewards positioning and dodging.
- **Health scaling:** party size multiplies boss HP by 1.0 / 1.6 / 2.2 / 2.8. Boss damage is never multiplied by party size.

### 7.2 Attacks

| Attack | Kind | Baseline damage | Telegraph | Cooldown | Behaviour and counterplay |
| --- | --- | ---: | ---: | ---: | --- |
| Cleaver Smash | Melee arc, 125°, 130 px | 24 | 0.55 s | 5.0 s | Heavy two-handed cleave. Move behind him or block as Templar. |
| Ground Slam | AOE around self, 185 px | 26 | 0.85 s | 9.0 s | Slams his cleaver into the ground. A red ground ring shows the danger zone. Jumping does not avoid it; leave the ring. |
| Shoulder Charge | Charge, up to 440 px at 520 px/s | 24 | 0.90 s | 10.0 s | Lines up a lane, then charges. Hits the first player in the lane; a wall collision staggers Rusk. |
| Berserker Rage | Self buff, 7 s | None | 0.70 s | 20.0 s | **Phase 2 only.** Rusk roars, gains a red aura, and gains +35% attack speed and +25% move speed for 7 s. Keep distance until the rage ends. |
| Reinforcements | Summons 2 Bandit Swordsmen and 1 Bandit Archer | None | 0.80 s | 26.0 s | Usable in both phases, at most 2 times per fight. Rusk raises his cleaver and calls bandits into the arena. Adds enter from the arena edge. Spawning stops when Rusk dies. |

All attacks are selected by the server from the current phase's weighted table. An attack is only chosen when its cooldown is ready, its use limit is not spent and its range condition is met. The server enforces a gap between attacks: 0.95 s in Phase 1 and 0.70 s in Phase 2. Berserker Rage speeds up Rusk's attacks only while the buff is active. It does not change the phase table's base attack gap or any damage numbers. Reinforcements can add at most 6 regular bandits over the whole fight.

### 7.3 Phases

| Phase | HP condition | Attack gap | Move speed | Attack weights |
| --- | --- | ---: | ---: | --- |
| Phase 1 — Rusk | Above 50% HP | 0.95 s | Base | Cleaver Smash 4, Ground Slam 2, Shoulder Charge 3, Reinforcements 1 |
| Phase 2 — Berserker Rage | At or below 50% HP | 0.70 s | +10% | Cleaver Smash 4, Ground Slam 3, Shoulder Charge 3, Berserker Rage 2, Reinforcements 1 |

Entering Phase 2 triggers an enrage VFX and SFX and unlocks Berserker Rage immediately. Reinforcements stays available up to its 2-use limit. Phase 2 is more aggressive without increasing damage numbers above the baseline. Berserker Rage is a temporary buff, separate from entering Phase 2.

### 7.4 Introduction, story and death

- **Introduction:** entering the bandit fortress hall locks the camera and starts a 4.5 s cinematic. Rusk sits on a throne made from stolen weapons and treasure. He stands up, laughs and raises his cleaver:

  > **Rusk:** "So the King sends his little heroes to clean up his mess?"
  >
  > "You're a long way from home. Perhaps I'll send your heads back as a gift!"

  The camera focuses on him, the boss name appears, and boss music begins at `boss_rusk`. He is invulnerable during the introduction. The boss health bar appears at 2.5 s, once his name is shown.
- **Fight:** the arena is camera-locked inside the bandit fortress. The floor is flat with a few low platforms that do not block the Shoulder Charge lane completely; this is confirmed during Phase 6 level testing. The throne and stolen treasure are background dressing and do not block movement. Reinforcements enter from the arena edge at spawn points defined in level data.
- **Death:** at 0 HP, all enemy spawning stops, remaining damage is ignored, and a 3.8 s unique death sequence plays. Rusk falls to his knees, laughs, throws a black metal Ashen Crown insignia onto the ground and says:

  > **Rusk:** "You think this is about gold?"
  >
  > "Fools... We were paid to keep everyone away from the northern road."
  >
  > "The commander... he has the orders... Find him at Blackthorn Fortress..."

- **Story reveal:** after Rusk dies, the heroes find the Ashen Crown insignia, a map showing a mercenary fortress and documents proving the bandits were paid by an unknown organisation. The clue points to Blackthorn Fortress. Mission 1 must not name Malrec or reveal Drakmor's true role.
- **Victory flow:** victory effects, Mission Success and completion information follow. No further enemies spawn after Rusk dies.

---

## 8. Mission 1 — Bandit Territory

### 8.1 Overview

- **Chapter:** Mission 1 — Bandit Territory.
- **Story frame:** Mission 1 opens in the royal castle throne room. King Aldric III tells the heroes that Princess Elara has vanished, several villages have been destroyed and royal caravans have been attacked. He blames Drakmor and asks the heroes to travel to Dreadmaw. Bandits block the road. See the [Narrative Bible](NARRATIVE_BIBLE.md).
- **Enemy faction:** Bandits.
- **Environment:** Royal castle throne room, then a hand-built medieval forest road, abandoned and burning settlements, bandit camps, watchtower, bridge, hidden cave and the bandit fortress.
- **Target length:** 15–20 minutes of normal play. Section targets sum to 16.5 minutes (990 s), leaving room for reading, rescues, loot and first-time caution.
- **Boss:** Rusk, the Bandit Captain.
- **Configured missions after Mission 1:** Mission 2 — Blackthorn Fortress (`mission_2_blackthorn_fortress`, see §8.6). `nextMissionId` points to it, and it is playable.

### 8.2 Level structure and pacing

| # | Section | Kind | Target time | Enemy spawns | Civilians | Loot containers | Purpose |
| --- | --- | --- | ---: | ---: | ---: | ---: | --- |
| 1 | The King's Summons | Story intro | 0:45 | 0 | 0 | 0 | Royal castle throne room. King Aldric III blames Drakmor and asks the heroes to bring Elara home. No combat. |
| 2 | Into the Bandit Territory | Intro | 0:15 | 0 | 0 | 0 | Show the forest road, the bandit blockade and the objective; let players orient. |
| 3 | Forest Trail | Combat | 1:35 | 5 (4 swordsmen, 1 archer) | 0 | 0 | First two-wave fight. Teaches spacing and archer priority. |
| 4 | The First Captive | Rescue | 1:20 | 3 (2 swordsmen, 1 archer) | 1 | 1 wooden crate | First rope-cut rescue and first reward. |
| 5 | The Outer Camp | Combat | 2:20 | 9 (5 swordsmen, 3 archers, 1 brute) | 1 | 2 barrels, 1 crate | Three-wave camp fight. Introduces the Brute. |
| 6 | The Broken Bridge | Traversal + combat | 1:15 | 3 (2 archers, 1 swordsman) | 0 | 1 crate | Bridge fight, ranged enemies across a gap, short breather after. |
| 7 | The Hidden Cave | Explore + ambush | 2:00 | 6 (2 swordsmen, 2 archers, 1 brute, 1 commander) | 1 | 1 treasure chest, 1 barrel | Hidden path, optional cache and the first Commander. |
| 8 | The Fortress Gate | Elite combat | 2:30 | 11 (4 swordsmen, 4 archers, 1 brute, 2 commanders) | 1 | 1 supply box | Hardest wave section. Commanders buff groups and throw knives. |
| 9 | Before the Keep | Rest | 1:00 | 0 | 0 | 1 barrel, 1 crate | Breathing room, final supplies and a clear view of the fortress gate. |
| 10 | Rusk, the Bandit Captain | Boss | 3:30 | 1 boss; Reinforcements add up to 6 bandits | 0 | 0 | Throne intro, two-phase fight with Berserker Rage and Reinforcements, Ashen Crown clue. |

**Mission totals:** 38 initial enemy spawns including Rusk (Reinforcements can add up to 6 more during the boss fight), 4 captured civilians, 10 loot containers, and 10 sections. Section targets sum to 990 seconds (16.5 minutes).

Pacing rules:

- Enemies arrive in waves tied to clear progress; they do not trickle in forever.
- The boss fight starts with Rusk alone. Reinforcements are the only regular enemies that enter the boss arena, at most 2 times per fight, and spawning stops when Rusk dies.
- Each combat section ends with a short pause before the next trigger.
- Exploration and rest sections have no forced combat.
- Loot is never guaranteed from every container. Barrels and crates have an empty-result weight.
- Difficulty rises across the mission: swordsmen → mixed archers → brutes → commanders → boss.
- Co-op checkpoints (2026-12-23): the party checkpoint is saved at the start of each section. Retry after a wipe restarts the party at the current section (section 0 restarts at the start of the mission). After 2 wipes at the same checkpoint the next retry gives soft help: enemy HP ×0.8 and +1 potion per hero (up to 3). A new section saves a fresh checkpoint and resets the wipe count. Mission failure offers Retry Mission and Return to Main Menu.
- Win rule (solo and co-op, 2026-12-23): a mission is won when every wave is cleared (the boss is defeated) and all 4 civilians are rescued.
- CPU companions (co-op, 2026-12-23): the host can fill empty seats with up to three server-side companions (default hero order archiver, healer, mage, templar, berserker, skipped when the hero is taken). They are full party members in the mission (revive, heal, shield, potions, combat) and can be removed in the lobby. Companions stay with the party (2026-12-23): they follow the nearest human, wait for that human before moving on, never cross a wave trigger ahead of the humans, and still go back for a downed teammate and heal a hurt ally in reach.

- Phone and tablet play (2026-12-23): invite links open on phones and tablets. Landscape touch play: a floating left stick (left/right walk, down crouch, up climb) and right-side buttons (ATTACK, JUMP, ABILITY, DASH, BLOCK, REVIVE, USE, POTION); the hero aims itself (nearest enemy in front for attacks; a close forward point while an ability is armed so heal, volley and ice blast land on the hero and nearby allies). Portrait shows a full-screen ROTATE YOUR DEVICE screen; a touch device that cannot play (no touch events, or a landscape window under 480 × 240) shows USE A COMPUTER; both show the invite room code. Touch-screen laptops (fine pointer present) stay computers.

### 8.3 Environment beats

- **Royal castle throne room:** torchlit stone hall, Eldoria banners, the King's throne and royal guards. A short story scene with no combat.
- **Forest paths:** layered canopy, sun shafts, ferns, roots, uneven platforms, abandoned huts and the smoking edge of a burning village. Foreground layers never hide enemies or telegraphs.
- **Bandit camps:** tents, cookfires, weapon racks, supply carts, stolen goods, wooden barricades, captured villagers and watchtowers.
- **Structures:** timber palisades, a fortified gate, watchtowers, ruined stonework, archer walkways and the bandit fortress. Inside the fortress hall stands Rusk's throne, made from stolen weapons and treasure.
- **Cave / hidden path:** darker palette, lantern pools of light, smugglers' cache, a deeper ambush and a clear exit back toward the fortress.
- **Wooden bridge:** rope-and-plank bridge over a ravine, broken rail sections and ranged enemies on the far bank.
- **Obstacles:** destructible barricades, crates, barrels and breakable rope crossings. Hazards must be readable and fair, not invisible damage.
- **Background:** multi-layer parallax with distant ridges, forest canopy, ruins, distant village smoke and foreground foliage. Details are in the [Art Direction](ART_DIRECTION.md).

### 8.4 Mission objectives and completion

- Primary objective: hear King Aldric III's request in the royal castle, reach the bandit fortress and defeat Rusk, the Bandit Captain.
- **Story clue:** when Rusk falls, his defeat scene plus the black Ashen Crown insignia, the mercenary fortress map and the payment documents show that the bandits were paid by an unknown organisation. This is the first clue about the Ashen Crown and it points to Blackthorn Fortress. Mission 1 does not reveal Malrec's guilt or Drakmor's true role.
- Optional objective: rescue captured civilians for potions and temporary buffs.
- The HUD shows the mission name and a compact current objective or section cue.
- On victory, show Mission Success, mission time, civilians rescued, potions collected, total kills and per-hero summary, then the story clue summary.

### 8.5 Next Mission framework

- On victory, the server reads `nextMissionId` from the completed mission.
- When it is `null`, the result screen shows **More Missions Coming Soon**, **Replay Mission**, and **Return to Main Menu**.
- When a later mission is configured, the result screen shows **Next Mission**.
- In multiplayer, every connected player must confirm Next Mission. The screen lists confirmed and pending players. The server loads the next mission only when every connected player has confirmed and only if that mission exists in data.
- Mission 1 `nextMissionId` is `mission_2_blackthorn_fortress`, so a finished Mission 1 offers **Next Mission** and loads Mission 2 (online: `m2_blackthorn_slice`). Mission 2 `nextMissionId` is `mission_3_forgotten_graveyard`, so a finished Mission 2 offers **Next Mission** and loads Mission 3 (online: `m3_graveyard_slice`). Mission 3 `nextMissionId` is `null`, so a finished Mission 3 shows **More Missions Coming Soon**.

### 8.6 Mission 2 — Blackthorn Fortress (playable, 2026-12-23)

- **Chapter:** Mission 2 — Blackthorn Fortress. **Boss:** General Kael Vorn, the Iron Warlord. **Enemy faction:** Mercenaries.
- **Story:** Rusk's map points to Blackthorn Fortress, where Kael Vorn's mercenaries block the mountain road. The heroes break the fortress, free the captives, defeat Kael and take his sealed letter, which names Vespera in the burial city (the Mission 3 hook).
- **Target length:** 15–20 minutes; 12 section targets sum to 17.1 minutes (1025 s).
- **New enemies (2 regular):**
  - **Mercenary Halberdier** (`merc_halberdier`, heavy melee, 55 HP, 17 damage, speed 100): Halberd Thrust (melee arc, range 112) and Halberd Sweep (area attack, radius 124).
  - **Mercenary Crossbowman** (`merc_crossbowman`, ranged kiter, 30 HP, 12 damage, speed 100): Crossbow Bolt (projectile, range 360).
- **New mechanic — tower arrow-volley lanes (hazard):** three lanes (`arrow_volley` kind) in the Arrow Run, the Siege Yard and the Murder Holes. Each lane cycles safe → warning → volley → safe; a hero inside the lane during the volley takes lane damage (12 / 14 / 15) and knockback. The safe window always fits a slowest-hero crossing plus 0.4 s. In the current build hazards run on the solo client only.
- **Level structure:** 01 The Road to Blackthorn, 02 The Outer Gate, 03 The Arrow Run, 04 The Training Yard, 05 The Prison Steps, 06 The Undercroft, 07 The Siege Yard, 08 The Prison Block, 09 The Murder Holes, 10 The Inner Bailey, 11 The Iron Warlord, 12 General Kael Vorn, the Iron Warlord.
- **Encounters:** 16 regular waves = 62 mercenary spawns + 1 boss wave; encounter HP scale 1.5× (halberdier 82.5 HP, crossbowman 45 HP); 4 prisoners (Captured Royal Scout, Siege Engineer, Courier, Archivist), 10 loot containers, 17 solids (the Undercroft deck has two stairs), 3 hazard lanes.
- **Boss — General Kael Vorn, the Iron Warlord:** 2200 HP, defense 0.2, poise 170. Attacks: Executioner's Strike (melee arc), Shield Breaker (self area, radius 150), Whirlwind (self area, radius 225), Commanding Shout (summons 1 halberdier + 1 crossbowman, twice at most) and Iron Defence (self buff: +50 % damage reduction for 6 s). Two phases: phase 2 at ≤ 50 % HP (toast "KAEL VORN: IRON WARLORD", faster, 12 % faster movement, more Whirlwind and Iron Defence). Cutscenes (2026-12-24): pre-mission intro `mission_2_intro` (53 s, skippable), boss arrival `mission_2_boss_kael` (31 s, skippable; replaces the 5.4 s in-engine `kael_intro`, which stays as fallback data) and boss defeat `mission_2_boss_defeat` (35 s, skippable, before the result logic); the 3.8 s death with the clue "A SEALED LETTER" pointing to Vespera remains as fallback. The courtyard arena locks the camera and the gate.
- **Online co-op:** `m2_blackthorn_slice`, a compact 2600 px gatehouse encounter on the existing authoritative simulation: 4 waves = 10 mercenary spawns, 4 prisoners, 3 loot containers, no hazards, no boss.
- **Full details and limits:** [PHASE_11_REPORT.md](PHASE_11_REPORT.md).

### 8.7 Mission 3 — The Forgotten Graveyard (playable, 2026-12-24)

- **Chapter:** Mission 3 — The Forgotten Graveyard. **Boss:** Vespera, the Necromancer Queen. **Enemy faction:** Undead (Skeleton Warrior, Bone Archer, Vespera).
- **Story:** Kael's letter names Vespera, a necromancer in the burial city. The dead rise among the tombs and green flames burn in the streets. The heroes break through the burial city, free the captured scholars and stop the Necromancer Queen; her last words and the ancient tablet point to the Temple of Mirrors (the Mission 4 hook).
- **Target length:** 15–20 minutes; 12 section targets sum to 17.1 minutes (1025 s).
- **New enemies (2 regular):**
  - **Skeleton Warrior** (`skeleton_warrior`, heavy melee, 45 HP, 15 damage, speed 108, defense 0.1): Rusted Blade (melee arc, range 96, 90°) and Grave Cleave (self area, radius 122).
  - **Bone Archer** (`bone_archer`, ranged kiter, 27.5 HP, 13 damage, speed 104): Bone Shard (projectile, range 350).
- **New mechanic — grave-fire lanes (hazard):** the Mission 2 lane system with the new kind `grave_fire` and green flame visuals. Three lanes: Grave Mist (x 2560–3120, 4.8 s cycle, warning 1.1 s, burn 0.45 s, 12 damage), Green Flames (7680–8040, 3.8 s, 14 damage) and Grave Procession (10080–10440, 3.6 s, 15 damage). Each lane cycles safe → warning → burn; a hero inside the lane during the burn takes lane damage and knockback. The safe window always fits a slowest-hero crossing plus 0.4 s. In the current build hazards run on the solo client only.
- **Level structure:** 01 The Graveyard Gate, 02 The Ashen Road, 03 The Grave Mist, 04 The Broken Statues, 05 The Hallowed Crypt, 06 The Catacombs, 07 The Green Flames, 08 The Tomb of Scribes, 09 The Grave Procession, 10 The Undead Court, 11 The Black Spire, 12 Vespera, the Necromancer Queen.
- **Encounters:** 16 regular waves = 62 undead spawns (36 skeleton warriors + 26 bone archers) + 1 boss wave; encounter HP scale 1.8× (skeleton warrior 81 HP, bone archer 49.5 HP); 4 captured scholars (Captured Scholar, Scribe, Historian, Apprentice), 10 loot containers, 17 solids (the Catacombs walkway has two stairs), 3 hazard lanes.
- **Boss — Vespera, the Necromancer Queen:** 2400 HP, defense 0.15, poise 150. Attacks: Skeleton Summoning (summons 2 skeleton warriors, max 2 uses, max 4 active allies), Bone Storm (projectile, range 140–360, splash radius 100), Soul Drain (melee arc, range 240, 40°), Grave Eruption (self area, radius 200), Undead Army (phase 2 only: 2 skeleton warriors + 2 bone archers, once, max 5 active allies) and Death Nova (phase 2 only: self area, radius 240). Two phases: phase 2 at ≤ 50 % HP (toast "VESPERA: NECROMANCER QUEEN", attack gap 0.6 s, +18 % move speed, Undead Army and Death Nova unlocked). Cutscenes (2026-12-24): pre-mission intro `mission_3_intro` (53 s, skippable), boss arrival `mission_3_boss_vespera` (31 s, skippable; replaces the 5.4 s in-engine `vespera_intro`, which stays as fallback data) and boss defeat `mission_3_boss_defeat` (35 s, skippable, with the ancient tablet and the line "Seek the Temple of Mirrors...", before the result logic); the 3.8 s death with the clue "AN ANCIENT TABLET" ("The five relics... the Seal is failing... Seek the Temple of Mirrors." - Vespera) remains as fallback. The crypt arena (x 12500–13600) locks the camera and the gate.
- **Online co-op:** `m3_graveyard_slice`, a compact 2600 px burial-ground encounter on the existing authoritative simulation: 4 waves = 10 undead spawns (6 skeleton warriors + 4 bone archers), 4 captured scholars, 3 loot containers, no hazards, no boss.
- **Full details and limits:** [PHASE_17_REPORT.md](PHASE_17_REPORT.md).

---

### 8.8 Mission 4 — The Temple of Mirrors (playable, 2026-12-25)

- **Chapter:** Mission 4 — The Temple of Mirrors. **Boss:** Thyria, the Gorgon Queen. **Enemy faction:** Gorgons (Petrified Guardian, Gorgon Stalker, Petrified Sentinel, Thyria). **Theme:** `temple_of_mirrors` (procedural marble, gold and emerald temple). **Preceding mission:** Mission 3 (`nextMissionId`). **Next:** none in data (MORE MISSIONS COMING SOON); the completion summary points to the Skyreach Peaks.
- **Story:** Vespera's tablet names the Temple of Mirrors and its gorgon queen. Petrified warriors and gorgon stalkers hold the halls, mirror beams sweep the mirror lanes, travellers are held in the temple, and Thyria falls on her throne to reveal the Eye of Truth.
- **Target length:** 12 section targets sum to 17.2 minutes (1030 s); estimated 16 / 18 / 21 minutes.
- **New enemies (2 regular + 1 elite):**
  - **Petrified Guardian** (`petrified_guardian`, heavy melee, 37.5 HP at base, 18 damage): Stone Fist (melee arc, range 96) and Temple Quake (self area, radius 138).
  - **Gorgon Stalker** (`gorgon_stalker`, ranged kiter, 21 HP at base, 14 damage): Venom Bolt (projectile, range 340).
  - **Petrified Sentinel** (`petrified_sentinel`, elite commander, 60 HP at base, 20 damage): Marble Cleave (melee arc, range 112), Shard Throw (projectile, range 300) and Stone Ward (ally buff).
- **New mechanic — mirror-beam lanes (hazard):** the lane system with the kind `mirror_beam` (gold/white charging line, beam flash at body height, "FLASH!", safe hint "MIRROR BEAM LANE  -  CROSS RIGHT AFTER THE FLASH", warning hint "MIRROR BEAM CHARGING  -  GET CLEAR!"). Three lanes: Hall of Mirrors (x 2540–3100, 4.8 / 1.1 / 0.45 s, 13 damage), Mirror Court (x 7940–8300, 3.9 / 1.0 / 0.4 s, 15 damage), Sun Terrace (x 10440–10800, 3.7 / 0.9 / 0.4 s, 16 damage).
- **Level structure:** 01 The Temple Gate, 02 The Marble Steps, 03 The Hall of Mirrors, 04 The Petrified Gallery, 05 The Gorgon Roost, 06 The Pillar Vault, 07 The Mirror Court, 08 The Oracle Chamber, 09 The Sun Terrace, 10 The Queen's Antechamber, 11 The Inner Sanctum, 12 Thyria's Throne.
- **Encounters:** 16 regular waves = 62 spawns (31 petrified guardians + 25 gorgon stalkers + 6 petrified sentinels) + 1 boss wave; encounter HP scale 2.0×; 4 captured travellers at x 5520 / 8560 / 9640 / 10090; 10 loot containers.
- **Boss — Thyria, the Gorgon Queen:** 2600 HP, defense 0.18, poise 160. Attacks: Mirror Illusion (summons 2 gorgon stalkers, max 2 uses, max 4 active allies), Petrifying Gaze (melee arc, range 320, 26°), Serpent Strike (melee arc, range 170, 70°), Stone Curse (self area, trigger 190, radius 200), Serpent Army (phase 2 only: 1 petrified guardian + 1 gorgon stalker, once, max 5 active allies) and Stone Prison (phase 2 only: self area, trigger 170, radius 180). Phase 2 at ≤ 50 % HP: toast "THYRIA: GORGON QUEEN", attack gap 0.95 → 0.6 s, +18 % move speed. In-engine intro `thyria_intro` (5.4 s) and 3.8 s death clue "THE EYE OF TRUTH". No cutscene videos yet.
- **Online co-op:** `m4_mirror_slice`, a compact 2600 px temple encounter: 4 waves = 10 gorgon spawns (5 guardians + 4 stalkers + 1 sentinel), 4 travellers, 3 loot containers, no hazards, no boss.
- **Full details and limits:** [PHASE_18_REPORT.md](PHASE_18_REPORT.md).

## 9. Civilians, Loot, Potions and Buffs

### 9.1 Captured civilians

- Four captured villagers appear in Mission 1: a Woodcutter, a Cook, a Scout and a Merchant. They use the same `captured_villager` type and may be extended with more types and reward tables later.
- Each civilian has 24 rope HP. The rope is a separate hurtbox. The civilian has no damageable hitbox; attacks cannot hurt the civilian. Area attacks may hit ropes inside their area, but never the civilian.
- Flow:
  1. The civilian starts in the `tied` state with a tied-up idle animation.
  2. Player attacks reduce rope HP only. Each hit plays a rope reaction.
  3. At 0 rope HP, the rope breaks and the civilian enters the `freed` state with a rescue stand-up animation.
  4. A freed civilian shows an interaction indicator. A nearby player presses Interact.
  5. The server verifies state, range and that the civilian has not been claimed, selects one reward from the reward table, marks the civilian `rescued`, and grants the reward to the interacting player only.
  6. The civilian plays a thank-you animation and can never be claimed again.
- Multiple players attacking the rope share the cut, but only the player who interacts claims the reward.
- In multiplayer the server broadcasts rope HP, freed state, rescued state and reward events so all clients stay in sync and duplicate claims are impossible.

### 9.2 Civilian reward table

`standard_civilian` has one roll with these weights:

| Reward | Weight |
| --- | ---: |
| Health potion | 40 |
| Battle Fury (damage) | 12 |
| Quick Hands (attack speed) | 12 |
| Wind Step (move speed) | 12 |
| Iron Skin (damage reduction) | 12 |
| Temporary Vigor (bonus health) | 6 |
| Arcane Flow (mana regeneration) | 6 |

If the potion result is rolled while the claiming player already carries 3 potions, the table re-rolls among the buff entries only. The claim is still resolved once and never wasted. Reward selection uses the server's mission RNG, not a client roll.

### 9.3 Health potions

- Each player can carry at most 3 health potions.
- A potion restores 40% of the hero's maximum HP.
- A potion used on a downed teammate revives them instantly with 35% of maximum HP.
- Potions persist between missions.
- A player at capacity cannot collect another potion pickup; the pickup stays in the world for another player or until it expires.
- Potion use, targets and inventory counts are validated by the server in multiplayer.

### 9.4 Loot containers

| Container | Open method | Contents table | Behaviour |
| --- | --- | --- | --- |
| Barrel | Attack | `common_barrel` | 45% empty; otherwise potion or buff. |
| Wooden Crate | Attack | `wooden_crate` | 30% empty; otherwise potion or buff. |
| Treasure Chest | Interact, 0.6 s hold | `treasure_chest` | Always a reward (potion 50%, otherwise a buff). Found in the cave cache. |
| Supply Box | Interact, 0.4 s hold | `supply_box` | 10% empty, 50% potion, otherwise a buff. |

Exact weights for every table are in [`loot.json`](../shared/data/loot.json). Container state, opened state, drops and pickup claims are server-owned in multiplayer. Dropped pickups are world entities; each has a short claim lock so two players cannot receive the same pickup.

### 9.5 Temporary buff pickups and feedback

- Buffs from pickups and civilian rewards share the same six definitions in [`buffs.json`](../shared/data/buffs.json).
- Receiving a buff plays an activation effect and sound, adds a HUD icon with a radial or bar duration display, and logs the buff in the player's state.
- When a buff expires, its icon flashes out, a short expiration effect plays, and modifiers are removed. Temporary Vigor clamps current HP to the normal maximum if needed.
- All buff modifiers are authoritative on the server in multiplayer.

---

## 10. Progression and Persistence

### 10.1 Saved data

The progression model stores:

- Health potion inventory (0–3).
- Unlocked heroes.
- Per-hero progression (level/experience fields reserved for later; Phase 7 starts with level 1, 0 XP).
- Completed missions, completion counts, first/last completion time and best time.
- Per-hero mission records for Mission 1 (`records[missionId][heroId]`: clears, best time, score, rank, rank title, medals) — see §10.4.
- Highest unlocked content flags.
- Future unlockables.

All five starting heroes are unlocked at launch. No hero is locked behind Mission 1.

### 10.2 Solo mode

- Solo play uses Godot's browser file system (`user://`), which is stored in browser IndexedDB.
- A versioned save file holds the fields above. Loading validates and clamps every value to the rules in `balance.json`.
- If storage is unavailable (private mode, blocked storage, browser eviction), the game still runs for the session and shows a clear non-persistent warning. It does not pretend that progress was saved.
- Browser storage can be cleared by the user or evicted by the browser. Solo saves are local to one browser profile.
- **Optional account (2026-12-23):** a player can sign in from the main menu with a player name and a password (no e-mail). Signing in keeps the local progress and joins it with the account's cloud save on the server; while signed in, progress is saved to the cloud after every change. Signing out puts the guest profile of that browser back. Guests keep playing exactly as before. See [PHASE_15_REPORT.md](PHASE_15_REPORT.md).

### 10.3 Multiplayer mode

- Multiplayer progression is stored in the server database (SQLite file or PostgreSQL) and validated by the server.
- Players do not need an account to join a party: online play identifies a player by a stable `profileKey` (and a per-tab resume token), not by a cookie. **As implemented (2026-12-23):** optional name + password accounts (`accounts`, `sessions` tables) with cloud saves (`profiles.account_id`), sessions sent as `Authorization: Bearer` tokens instead of cookies; the planned guest-cookie account is not used.
- Optional account linking (email or an external identity provider) can be added later without changing the progression schema.
- Clients never send "I completed the mission" or "give me a potion" as truth. The server records mission results from its own simulation.
- The working inventory for a mission is copied from the database at mission start. Potion use and pickups change the working copy. The final inventory, mission completion and unlocks are committed in one database transaction when the mission ends (success, failure or final disconnect). A repeated result submission is idempotent.

---

### 10.4 Replay rewards: medals, rank and weekly best times (2026-12-23)

- **Goal:** give Mission 1 a reason to be replayed. Only numbers the game already records are used: clear time, civilians rescued, containers opened and downs (times a hero was downed).
- **Scope:** Mission 1 (`mission_1_bandit_territory`) only; the rules live in `missions[].medals` in `shared/data/missions.json`. Mission 2 has no `medals` block yet, so no medals, record or weekly list for it. Only a full clear of the full Mission 1 layout is recorded.
- **Medals (per category, inclusive thresholds):**

| Category | Gold | Silver | Bronze | Best direction |
| --- | --- | --- | --- | --- |
| TIME | 10:00 or faster (600 s) | 13:00 or faster (780 s) | 17:00 or faster (1020 s) | lower |
| CIVILIANS | 4 rescued | 3 rescued | 2 rescued | higher |
| CONTAINERS | 14 opened | 10 opened | 6 opened | higher |
| DOWNS | 0 | 1 | 2 | lower |

- A run outside the bronze limit gets no medal in that category (0 points). Points: gold 3, silver 2, bronze 1 (maximum 12).
- **Rank of a run:** S LEGEND 11+, A VETERAN 9+, B RAIDER 6+, C FIGHTER 3+, D RECRUIT 0+.
- **Profile record per hero:** `records[missionId][heroId] = { clears, bestSeconds, score, rank, rankTitle, medals }`. `clears` counts completed runs; `bestSeconds` is the fastest clear; `score`, `rank`, `rankTitle` and `medals` come from the best-scoring run of that hero. A slower replay keeps the record. The solo profile and the server `ProfileStore` store the same fields; the server computes the same rules in `server/src/sim/medals.ts`, the client mirrors them in `client/src/core/medal_rules.gd`.
- **Weekly best-time list:** online, one entry per player per mission per ISO week (UTC; resets Monday 00:00 UTC, week id like `2026-W52`). A player's slower run does not replace their weekly entry. The list shows the top 10 (place, name, hero, time, rank, score), the total count and your own place and time; old weeks are pruned. Online runs enter the list from the server's own mission result (full clear only); solo full clears post to `POST /leaderboard/weekly` on the same origin. The server clamps times to 30–7200 s and counts to the mission totals and rejects runs that did not rescue all 4 civilians.
- **Where it shows:** hero select info panel (`BEST: RANK S (LEGEND) - 07:30` or `NO CLEAR WITH THIS HERO YET`); Mission 1 briefing (best record line and medal targets); solo Mission Success overlay (best time + `NEW BEST!` on the completion row, medal block for TIME / CIVILIANS / CONTAINERS / DOWNS, `RANK A - VETERAN`, weekly hint line `WEEKLY BEST: YOU #1 OF 3 - TOP NAME (HERO) 07:30`); online results (hero rank, best time, NEW BEST, weekly top 5 and your place; missions with medal rules only).
- **Offline behaviour:** a failed or unavailable weekly request never blocks the result screen. The hint line shows `WEEKLY BEST: SENDING THIS RUN...` while posting, then the place line or the usual replay hint. A desktop or headless run without `--server=` / `--ws=` does not send requests.
- **Full details, tests and limits:** [PHASE_12_REPORT.md](PHASE_12_REPORT.md).

### 10.5 Player feedback and automatic error reports (2026-12-23)

- **Why:** problems on other browsers or slow machines stayed invisible until someone tested by hand (the co-op reload bug was found only that way). Players can now report a problem in one click, and the browser reports script errors by itself.
- **Where the button is:** main menu (`SEND FEEDBACK`, seventh item); pause menu of the solo mission, combat arena and tutorial (between SETTINGS and RESET, keeps the game paused, opens the form as an overlay); online mission in-game menu (between SETTINGS and LEAVE MISSION; online play has no pause).
- **The form:** category BUG / IDEA / OTHER (BUG default), one-line message (400 characters), optional name or email (80 characters), SEND and BACK. ENTER sends, ESC goes back. BACK from an in-game overlay returns to the pause menu with RESUME focused.
- **What goes with a message:** game version, screen and its state (mission id, section, time, paused; arena mode; online players, snapshots), FPS and frame time, window and viewport size, network status, the latest 5 errors of the session, and browser / device facts (user agent, language, platform, screen, pixel ratio, cores, memory, touch points, connection type, GPU name).
- **Automatic error reports:** on the web, uncaught script errors, unhandled promise rejections and console errors with `SCRIPT ERROR` / `Uncaught` / `ERROR:` are collected in the browser. App sends each unique error once as `POST /error-report`, at most 5 per session, one at a time, no retry. Offline pages and desktop builds send nothing. The published state exposes `reports: { sent, failed, skipped, queued, budget, seen, lastErrors }`.
- **Server:** `FeedbackStore` (max 500 entries, newest first; in the `reports` table of the game database since 2026-12-23, earlier the JSON file `FEEDBACK_STORE`, default `var/feedback.json`, which is imported once) and the routes `POST /feedback`, `POST /error-report` and `GET /reports?key=<FEEDBACK_KEY>` (reading is off without `FEEDBACK_KEY`). CORS `*`, body limit 16 KB, message required, 30 reports per minute per client address. `/healthz` shows `reports: { stored, readEnabled }`.
- **Full details, tests and limits:** [PHASE_13_REPORT.md](PHASE_13_REPORT.md).

### 10.6 Cross-browser and sound check (2026-12-23)

- **Why:** only Chromium had been tested, and nobody had listened to the music and effects. Low-cost numeric check, no game change.
- **Browsers:** the same smoke flow (main menu → PLAY SOLO → character select → Mission 1 briefing → intro cutscene → skip → play with real input → ESC pause → resume) passed in Chromium 161, Firefox 162 and Microsoft Edge for Linux 159 with zero script or console errors. All three ran with software WebGL on a VM without a GPU (Firefox in a window on Xvfb because headless Firefox had no WebGL there).
- **Audio state (same in all three):** audio unlocks on the first click; `menu` music in the menus and briefing, `explore` music + `forest` ambience in Mission 1; `ui_move`, `ui_confirm`, `ui_back` and `bow_shot` ×4 logged; every requested file loaded (`missing` empty). Music and ambience keep playing while the pause menu is open.
- **Measured output (Chromium and Edge):** a Web Audio analyser on the output path showed a running AudioContext and a non-silent stream (RMS 0.023–0.031, peak 0.075–0.123). Firefox cannot start audio in this VM (no sound device), so Firefox output was not measured.
- **All 51 WAV files:** 16-bit mono 22.05 kHz, no clipping, peaks −6.0 to −1.3 dBFS, DC offset about 0, loop seam 0 for all music and ambience. Music lengths: menu 19.20 s, explore 17.14 s, combat 13.33 s, boss 12.31 s; jingles 3.40 s and 3.00 s; ambiences 12.00 s.
- **Findings for review (not changed):** eight UI / stinger effects (`ui_deny`, `cast_fail`, `ui_confirm`, `rally`, `summon_horn`, `pickup`, `ui_back`, `ui_move`) are about +6 to +9 dB louder than the music bed in RMS; some effects have long quiet parts (`rescue` 31 %, `knife_throw` 26 %, `reward` 26 %, `fireball_cast` 21 %, `buff` 18 % near-silent); the pause menu does not quiet music or ambience.
- **Limits:** **no person listened** to the audio; the VM has no sound device; software-rendering FPS and start times are not real-hardware numbers; Edge was Edge for Linux (Chromium engine); Safari, phones and other screen sizes were not tested; the browser run triggered only explore music, forest ambience, UI sounds and `bow_shot`.
- **Full details and limits:** [PHASE_14_REPORT.md](PHASE_14_REPORT.md).

---

## 11. Multiplayer Co-op Rules

- Party size: 1–4 players. The party creator becomes the host for lobby management and mission start. Empty seats can be filled with CPU companions: the host adds and removes them in the lobby (`ADD CPU` / `REMOVE`), and they count as ready, connected party members for the mission.
- Room codes are short, unambiguous and server-generated. Players can join by room code or invitation URL, or pick an open party from the **FIND A PARTY** list in the multiplayer menu (open lobby rooms with a free seat, refreshed while the list is open).
- Lobby shows each player's name, chosen hero, ready status, host marker and connection status.
- Hero uniqueness default is enforced by the server as described in Section 4.7.
- The host can start when every connected player is ready and each has a valid hero. If the host leaves the lobby, the earliest joined remaining player becomes host. If the lobby becomes empty, it closes.
- The server is authoritative for movement validation, HP, mana, cooldowns, damage, healing, shields, buffs, enemy AI, enemy deaths, projectiles, loot, civilian rewards, revives, potion use, mission progression and results.
- The client sends input intentions and receives snapshots. Client-side prediction smooths local movement; remote entities are interpolated. Details are in the [Technical Architecture](TECHNICAL_ARCHITECTURE.md).
- **Mission failure:** if every active, connected player is downed, the server ends the mission, shows Mission Failed and offers Retry Mission and Return to Main Menu.
- **Disconnects:** a disconnected player enters a reconnect grace state and does not count as an active living player for wipe checks. Lobby/in-mission grace is 45 s in a mission and 120 s in a lobby. A reconnecting player with the same session rejoins their party and hero. Host loss during a mission does not stop the simulation; the party host role moves to the next connected player. After grace expires, the character is removed from the active party and the remaining players continue. A room with no connected players stays open for the grace period, then closes.
- **Tab backgrounding:** browsers pause Godot when a tab is hidden. The lobby and in-game UI warn players to keep the tab visible. The server uses WebSocket control-frame heartbeats and a grace window so a short interruption can recover. A full reconnect restores the player from the server's room state.

---

## 12. Difficulty and Balance Baseline

### 12.1 Party-size scaling

| Party size | Enemy HP | Boss HP | Enemy damage | Boss damage |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 1.0× | 1.0× | 1.0× | 1.0× |
| 2 | 1.6× | 1.6× | 1.0× | 1.0× |
| 3 | 2.2× | 2.2× | 1.0× | 1.0× |
| 4 | 2.8× | 2.8× | 1.0× | 1.0× |

Additional difficulty at higher party sizes should come from enemy composition and encounter pressure, not from extra damage multipliers.

### 12.2 Balance targets

- A solo first clear should take 15–20 minutes, including deaths/retries being excluded from a single successful run time.
- No hero should be mandatory. Every hero should have a clear reason to be picked and a clear weakness.
- The Templar should survive a telegraphed boss hit significantly better than the Archer or Mage. The Healer should enable a team to recover from mistakes, not make the team immortal. The Berserker should out-damage others in short melee windows at real risk. The Archer should be the safest sustained damage dealer at the cost of lowest HP. The Mage should be the best multi-target controller at the cost of direct durability.
- Boss health is tuned so a competent group fights for roughly 2–3.5 minutes, not a single burst window.
- Revival must remain a 10 s commitment. Instant potion revive is limited by the 3-potion cap.
- Tuning checklist: hero HP, hero damage, enemy HP, enemy damage, attack speeds, mana costs, cooldowns, healing, buffs, potion strength, boss HP, boss patterns and revive times. Results are recorded in Phase 10.

---

## 13. User Interface Summary

| Screen | Required content |
| --- | --- |
| Loading | Game mark, loading bar and progress where available, start prompt when audio needs a user gesture. |
| Main Menu | Game title, Play Solo, Multiplayer, Settings, Credits. |
| Character Selection | Five hero cards, animated previews, hover highlight and showcase animation, role, HP/Damage/Mana bars, primary attack, abilities and descriptions, clear selection marker, Start button. |
| Settings | Master, music and SFX volume; fullscreen; keybind configuration; graphics options where applicable. |
| Multiplayer Entry | Create Party, Join Party, room-code field, Back. |
| Lobby | Four player cards with name, hero, ready and host indicator; room code and copyable invite link; hero picker; ready toggle; host Start button; connection status. |
| HUD | HP, mana, ability icons and cooldown overlays, potion count (0–3), active buffs, teammate health, downed indicators, revive progress, boss health bar, mission name/objective, interaction prompts. |
| Results | Mission Success or Mission Failed, mission stats, Next Mission / confirmation status or More Missions Coming Soon, Replay Mission, Return to Main Menu. |

UI visual rules are in the [Art Direction](ART_DIRECTION.md).

---

## 14. Audio Direction (Summary)

- Music: menu theme, exploration music, combat music, boss music and victory music.
- SFX: hero attacks, enemy attacks, abilities, healing, shields, rescue, rope cut, loot, potions, deaths, revives, boss telegraphs, impacts, explosions and environmental ambience.
- Audio starts only after a player gesture (click, tap or key press), as required by browser autoplay policies.
- The Web export uses Godot 4.8's default Sample playback for low latency without threads. AudioEffects, reverb and doppler are not available in that mode. Phase 9 audio is authored to work without those effects, or uses Stream mode deliberately after testing latency.
- Full audio production belongs to Phase 9.

---

## 15. Phase 0 Scope Boundary

Phase 0 delivers design, the narrative bible, architecture, the network protocol, data frameworks, shared TypeScript protocol contracts, automated tests, the default input map configuration and a connection proof. It does not deliver a menu, movement, runtime input handling, combat, enemies, art, audio, saved progress or multiplayer rooms. Those arrive in Phases 1–10 only after approval. See the [Development Roadmap](DEVELOPMENT_ROADMAP.md).

---

## 16. Design Change Log

| Date | Change | Status |
| --- | --- | --- |
| 2026-12-21 | **Aiming:** mouse-cursor aiming sets attack direction and hero facing. Move, crouch and jump stay independent of aim. `W` Aim Up is a Phase 1 placeholder and is not used by the combat arena. | Approved; implemented in Phase 2. `aim_up` kept only for the preserved Phase 1 test level |
| 2026-12-21 | **Abilities:** right click uses the hero's ability at the cursor area, clamped to range. Every ability requires a cooldown and its mana cost. Ability 2 (`L`), Aim Down and teammate selection (`Tab`) are removed from the plan. | Approved; implemented in Phase 2 |
| 2026-12-21 | **Healer:** Radiant Bolt (left click) damages enemies only and never heals allies. The ability is **Heal** (right click): an AOE heal for allies at the cursor. Replaces single-target Healing and Shield Bubble. | Approved; implemented in Phase 2 (data and arena) |
| 2026-12-21 | **Templar:** the ability is **Shield** (right click on himself or an ally): a temporary damage-absorbing shield. Replaces Shield Block. | Approved; implemented in Phase 2 (data and arena) |
| 2026-12-23 | **Mission 1 replay rewards:** medals in four categories (time, civilians, containers, downs) and an S–D rank per run; best time and best rank/medals saved per hero in the profile; weekly online best-time list (one entry per player per week, Monday 00:00 UTC reset). Uses only numbers already recorded. Mission 1 data (`medals` block); Mission 2 has none yet. | Implemented (2026-12-23); delivered for review — see [PHASE_12_REPORT.md](PHASE_12_REPORT.md) §8 |
| 2026-12-23 | **Player feedback and automatic error reports:** `SEND FEEDBACK` in the main menu, in every pause / in-game menu, with category, message, optional contact, and screen / browser / device / recent-error facts. Automatic browser error reports for script errors, promise rejections and console errors (max 5 per session). New server routes `POST /feedback`, `POST /error-report`, `GET /reports?key=`. No gameplay change. | Implemented (2026-12-23); delivered for review — see [PHASE_13_REPORT.md](PHASE_13_REPORT.md) §8 |
| 2026-12-23 | **Accounts, cloud saves and the database:** optional player-name + password sign-in (no e-mail) from the main menu; the local profile and the account's cloud save are merged at sign-in and saved after changes; the server keeps accounts, sessions, profiles, weekly bests and feedback in one database (PostgreSQL via `DATABASE_URL` or SQLite via `DATABASE_PATH`), with automatic backups (`BACKUP_DIR`, snapshot or JSON), `npm run backup` / `npm run restore`, and a one-time import of the old JSON files. | Implemented (2026-12-23); delivered for review — see [PHASE_15_REPORT.md](PHASE_15_REPORT.md) |
| 2026-12-23 | **Cross-browser and sound check:** smoke flow passed in Chromium 161, Firefox 162 and Edge for Linux 159 with zero errors; all 51 audio files analysed offline (no clipping, clean loops); non-silent output stream measured in Chromium and Edge; audio state correct in all three; Firefox output not measurable (no sound device in the VM); nobody listened. Findings: loud UI / stinger effects (+6 to +9 dB over music RMS), some effects with long quiet parts, pause does not mute music. No game change. | Check done (2026-12-23); pending review — see [PHASE_14_REPORT.md](PHASE_14_REPORT.md) §8 |
| 2026-12-24 | **Mission 3 — The Forgotten Graveyard:** third mission (undead faction: Skeleton Warrior, Bone Archer; boss Vespera, the Necromancer Queen with six attacks and two phases; 12 sections; 16 waves = 62 undead spawns + boss; 4 captured scholars; 3 grave-fire lanes on the existing hazard system with a new `grave_fire` kind; procedural graveyard theme; boss arrival and defeat use the in-engine timelines, no cutscene videos yet). Mission 2 `nextMissionId` now points to Mission 3; Mission 3 ends in MORE MISSIONS COMING SOON. | Implemented (2026-12-24); delivered for review — see [PHASE_17_REPORT.md](PHASE_17_REPORT.md) |
| 2026-12-24 | **Mission 3 cutscenes:** pre-mission intro `mission_3_intro` (53 s), Vespera arrival `mission_3_boss_vespera` (31 s, online hold 45 s) and Vespera defeat `mission_3_boss_defeat` (35 s, with the ancient tablet and the Temple of Mirrors line). The in-engine `vespera_intro` timeline and the 3.8 s clue stay as fallback data. No rule change. | Implemented (2026-12-24); delivered for review — see [PHASE_17_REPORT.md](PHASE_17_REPORT.md) §10 |
| 2026-12-24 | **Enemy health halved:** base HP of all 8 non-boss enemies halved in `enemies.json` (Bandit Swordsman 55→27.5, Bandit Archer 40→20, Bandit Brute 160→80, Bandit Commander 220→110, Mercenary Halberdier 110→55, Mercenary Crossbowman 60→30, Skeleton Warrior 90→45, Bone Archer 55→27.5). Bosses unchanged (Rusk 1800, Kael Vorn 2200, Vespera 2400). No change to damage, AI, scaling factors or game rules. | Implemented (2026-12-24) |
| 2026-12-24 | **Mission 3 cutscene review:** all Mission 3 cutscene panels checked against the Narrative Bible, hero data and canonical art, and corrected (4 panels replaced, 1 repaired in place, 1 new panel `vespera_crypt_entry` for the first shot of the Vespera arrival video; 3 kept); the three videos re-rendered with the same 53 / 31 / 35 s durations; captions and title cards unchanged. No game rules changed. | Implemented (2026-12-24); delivered for review — see [PHASE_17_REPORT.md](PHASE_17_REPORT.md) §12 |
| 2026-12-24 | **Mission 2 cutscene review:** all 10 Mission 2 cutscene panels checked against the Narrative Bible, hero data and canonical art, and corrected (7 panels replaced, 3 repaired in place: document text, Ashen Crown flames, cloth emblem, banner emblems, letter badge and knife); the three videos re-rendered with the same 53 / 31 / 35 s durations; captions and title cards unchanged. No game rules changed. | Implemented (2026-12-24); delivered for review — see [PHASE_11_REPORT.md](PHASE_11_REPORT.md) §10 |
| 2026-12-24 | **Mission 2 terrain fix:** the undercroft pillar solid (`undercroft_pillar`, x 6440–6476) had its top 50 px above the floor, more than the 45.3 px jump apex, so it blocked the undercroft path; top lowered to y 292 (28 px high, like the gate barricade). Data only; a guard test now checks that every Mission 2 solid is at most 42 px high (except the stair-connected undercroft deck). | Implemented (2026-12-24); delivered for review — see [PHASE_11_REPORT.md](PHASE_11_REPORT.md) §11 |

Follow-up status:

- **Done in Phase 2:** `shared/data/heroes.json` now has Shield and Heal (10 abilities), the schema, loader and tests are updated, and `client/data` is regenerated. Data validates and tests pass.
- **Input map:** `aim_up` is no longer used by the combat arena but stays in the input map for the Phase 1 test level. The network input state (mouse aim position, no `aim_up`) belongs to the Phase 5 protocol work; `docs/NETWORK_PROTOCOL.md` is unchanged so far.
- **Outstanding:** controller right-stick aiming; the Phase 1 test level still lists `W` Aim Up in its hint line.
- Later phase prompts may still mention the old abilities. Use the rules in this document instead.
