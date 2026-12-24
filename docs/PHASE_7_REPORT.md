# Phase 7 Report — Loot, Inventory and Player Progression

| Field | Value |
| --- | --- |
| Date | 2026-12-22 |
| Build | Web export `0.7.0`, app phase label 7 (`index.pck` 3,784,136 bytes, `index.wasm` 32,012,415 bytes, 02:54 UTC). Preview site `https://yes-your-grace-4k28nh-preview.freebuff.site/` (preview environment only; production was not redeployed). |
| Scope | Health potions (max 3, persist between missions), six buff pickups, lootable containers with potion / buff / mana / future-reward / empty rolls, a potion inventory on the HUD, a save system (unlocked heroes, progression, potion inventory, completed missions, future unlocks) with browser-compatible solo storage and server-validated multiplayer persistence. |
| Status | **Complete — awaiting approval. Phase 8 has not started.** |
| Evidence | [`docs/evidence/`](evidence) `phase7_playthrough.json` (bot), `phase-7-browser-results.json`, screenshots `phase-7-hud.png`, `phase-7-buff-hud.png`, `phase-7-mission-success.png` (and `-zoom` crops) |

## 1. Summary

- **Health potions:** each player carries at most **3**. Potions are collected from world pickups (containers, civilian rewards), restore 40 % HP (`balance.rules.potionHealPercent`), revive a downed teammate instantly in multiplayer (existing simulation rule, untouched), **persist between missions**, and are capped at 3 everywhere: a pickup in the world stays there while the hero is at 3/3.
- **Saved potions drive the mission start.** Solo: the full Mission 1 starts with the profile's potion count (0–3) from `Profile`. Multiplayer: the server's `ProfileStore` passes the stored potion count into the authoritative simulation roster on mission start and retry. The Phase 4/6 slice (`m1_forest_road_slice`) keeps its fixed 3-potion start and respawn refill so the legacy slice tests and slice balance are unchanged. **The full mission no longer refills potions on respawn** (Phase 6 did); the inventory the hero ends with is the inventory the profile keeps.
- **Six buff pickups** (data-driven in `shared/data/buffs.json`, already complete from Phase 2, now reachable from loot and verified end to end): Battle Fury (+25 % damage, 20 s), Quick Hands (+20 % attack speed, 20 s), Wind Step (+20 % move speed, 20 s), Temporary Vigor (+30 % max HP, 20 s), Iron Skin (25 % damage reduction, 15 s), Arcane Flow (+100 % mana regeneration, 20 s). Each has a duration, a strength value, an activation/expiry visual effect (`arena_fx.gd` numbers and bursts), a HUD row with remaining time and a **strength label** (e.g. `+25% DMG`), and proper expiry (stats return to base, row disappears, `BUFF ENDED` effect and toast).
- **Lootable objects:** four container types (`barrel`, `wooden_crate`, `treasure_chest`, `supply_box`) with four loot tables. A roll can give a **health potion, a buff, mana recovery, a future reward (`future:relic_shard` → "Relic Shard") or nothing**. Barrels, crates and supply boxes can be empty (38 % / 25 % / 8 %); a treasure chest always holds loot. All weights are data in `shared/data/loot.json` and total 100 per table.
- **Inventory:** the HUD potion slot shows **`xN/3`** (count / max from the rules) and updates on every collect and use; a pickup at the cap shows "+1 HEALTH POTION (3/3)" only when it is actually collected.
- **Persistent data:** one profile shape holds **potion inventory, XP / level / lifetime stats, unlocked heroes, completed missions (count + best time) and future unlock items**. Solo: `Profile` autoload + `progression.json` rules, stored in `window.localStorage` (`realmbreakers.profile.v1`) on the web and `user://profile.json` on desktop. Multiplayer: **server-validated** `ProfileStore` on the server; clients only send a stable `profileKey` in `hello`, and the server records potions, XP, completion and future items from the authoritative simulation.
- **Solo saving:** browser-compatible `localStorage` (persistent storage, not session data). Limits are documented in §6.3 and in `client/src/autoload/profile.gd`.

## 2. Health Potions

| Rule | Value / behaviour | Where |
| --- | --- | --- |
| Maximum per player | 3 (`balance.rules.maxPotions`, `progression.json save.maxPotions`) | `combat_rules.gd`, `ProfileStore.ts`, `PlayerProfile` |
| Collect | Walk within `potionPickupRadius` (34 px) of a potion pickup when below 3 | `mission.gd` `_update_pickups`, `mission.ts` `updatePickups` |
| At capacity | Pickup stays in the world (`potionAtCapacity: "leave_in_world"`), no event | both simulations |
| Use | `Q` / `use_potion`: −1 potion, +40 % of max HP (clamped), refused at 0 or full HP | `mission.gd` `control_potion` |
| Revive a downed teammate | 1 potion revives the nearest downed ally at 35 % HP (existing rule, unchanged) | `mission.ts` `usePotion`, `mp_mission` input |
| Persist between missions | Solo: `Profile.set_potions` on every change; full mission starts with `Profile.potions()`. MP: stored potions → `launchMission` roster → sim; result saves the sim's final count | `mission.gd`, `profile.gd`, `RoomManager.ts`, `ProfileStore.ts` |
| Sync in multiplayer | Potions live in the authoritative sim; clients see them in every snapshot; `pickup_collected` carries the new count; a server-validated profile records the result | `mission.ts`, `RoomManager.ts` |
| Respawn | Full mission: potions kept, **no refill**. Slice: unchanged refill to 3 | `mission.gd` `_respawn_hero` |

A fourth potion pickup never raises the count above 3 (tested in solo and server-side).

## 3. Buff Pickups

| Buff id | Name | Effect | Strength | Duration | HUD label |
| --- | --- | --- | ---: | ---: | --- |
| `damage_up` | Battle Fury | More damage | +25 % | 20 s | `+25% DMG` |
| `attack_speed_up` | Quick Hands | Faster attacks | +20 % | 20 s | `+20% ATK SPD` |
| `move_speed_up` | Wind Step | Faster movement | +20 % | 20 s | `+20% MOVE` |
| `bonus_health` | Temporary Vigor | Bonus max HP (current HP clamped on expiry) | +30 % | 20 s | `+30% MAX HP` |
| `damage_reduction` | Iron Skin | Damage taken reduced | 25 % | 15 s | `-25% TAKEN` |
| `mana_regen` | Arcane Flow | Mana regeneration | +100 % | 20 s | `+100% MANA` |

- **Configurable:** duration and strength are the `durationSeconds` / `modifiers` values in `shared/data/buffs.json`; the HUD strength label is built from the active modifiers (`arena_hud.gd buff_strength_text`), so changing a number in data changes the text and the effect.
- **Visual effect:** activation shows the buff name and colour burst (`arena_fx.gd`: `buff_applied`, `buff_refreshed`), expiry shows `<NAME> ENDED`; the HUD shows a buff panel with a colour diamond, name, strength and remaining seconds (e.g. `BATTLE FURY  +25% DMG  20.0s`).
- **HUD indicator / expiration:** each active buff is one row; one instance per buff, re-pickup refreshes the duration; on expiry the modifiers are removed, the row disappears and the toast reads `BUFF ENDED: <NAME>`.
- **Pickup path:** `hero.apply_buff(def, "loot:" + id)` in solo, `Combatant.applyBuff` in the simulation; all six buffs are reachable from every container loot table (weights in `loot.json`).

## 4. Lootable Objects and Loot Tables

Containers (`shared/data/loot.json`, unchanged geometry; `encounters.json` places 14 in Mission 1):

| Container | Open method | Loot table | Potion | Mana | Future | Buffs (6 total) | Nothing |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |
| Barrel | attack | `common_barrel` | 22 | 8 | 2 | 30 | 38 |
| Wooden Crate | attack | `wooden_crate` | 22 | 8 | 3 | 42 | 25 |
| Treasure Chest | hold Interact 0.6 s | `treasure_chest` | 42 | 8 | 6 | 44 | 0 (always holds loot) |
| Supply Box | hold Interact 0.4 s | `supply_box` | 44 | 8 | 4 | 36 | 8 |

- Rewards are data strings: `nothing`, `potion`, `buff:<id>`, `mana` (new), `future:<id>` (new; `future:relic_shard` is the first entry of `progression.json save.futureUnlocks`).
- **Mana recovery:** a Mana Draught pickup restores 40 mana (`worldPickup.manaRestoreAmount`, capped at max mana) and stays in the world while the hero's mana is full (`manaAtFull: "leave_in_world"`).
- **Future rewards:** a Relic Shard pickup is saved to the profile (solo immediately; multiplayer at mission end from the simulation's per-player count).
- Server validation: `rewardRefSchema` accepts `nothing|potion|mana|buff:<id>|future:<id>`, cross-reference checks verify every reward exists, every table totals more than zero weight, and at least one table can still give nothing.

## 5. Inventory and HUD

- **HUD potion slot:** `POTION`, the bound key, flask icon and `xN/3` (red when 0). Updates on collect and on use; debug state exposes `hud.potionText`, `hud.inventory` and `inventory {potions, maxPotions}`.
- **Multiplayer HUD:** `POTIONS xN/3  [Q]` in the party status panel (`mp_mission.gd`), from the server snapshot.
- **Toasts:** `+1 HEALTH POTION (n/3)`, `BUFF: <NAME>`, `REFRESHED: <NAME>`, `BUFF ENDED: <NAME>`, `+N MANA`, `FOUND: RELIC SHARD - SAVED FOR A FUTURE UNLOCK`, `POTION +N HP`.
- **Mission Success overlay:** new saved-progression line `LEVEL n - +X XP - POTIONS n/3 SAVED` (prefixed `LEVEL UP!` when the run raised the level), drawn below the button row (`mission.gd _draw_success`).
- **Multiplayer result overlay:** `PROFILE: +X XP - LEVEL n - POTIONS n/3 SAVED` from the server's `mission.result.progress` entry for the local player.

## 6. Persistence

### 6.1 Profile shape (solo `PlayerProfile` in `client/src/core/player_profile.gd`, server `ProfileStore.ts` — same rules)

```json
{
  "version": 1,
  "potions": 3,
  "xp": 0,
  "level": 1,
  "unlockedHeroes": ["archer", "templar", "berserker", "healer", "mage"],
  "completedMissions": { "mission_1_bandit_territory": { "count": 1, "bestSeconds": 60.68 } },
  "stats": { "missionsCompleted": 0, "missionsFailed": 0, "banditsDefeated": 0, "bossesDefeated": 0, "civiliansRescued": 0, "containersOpened": 0, "pickupsCollected": 0, "deaths": 0, "playSeconds": 0 },
  "futureUnlocks": { "relic_shard": 1 },
  "updatedAt": 1797907724549,
  "profileKey": ""
}
```

- **Rules in `shared/data/progression.json` (`save`):** version 1, `soloStorageKey` `realmbreakers.profile.v1`, `startingPotions` 3, `maxPotions` 3, the five heroes (all `unlocked: true` by default, so **character select behaves exactly as before**; a hero missing from the list shows as `LOCKED` and cannot be picked), XP table (bandit 5, boss 150, civilian 25, container 10, pickup 5, missionComplete 200), 10 level thresholds (0, 100, 250, 450, 700, 1000, 1400, 1900, 2500, 3200), future unlocks (`relic_shard` "Relic Shard").
- **Level** = 1 + number of thresholds reached (0 XP → 1, 100 → 2, 250 → 3, 450 → 4, 700 → 5 … capped at 10).
- **XP per run** = bandits × 5 + civilians × 25 + containers × 10 + pickups × 5 + (boss 150 + completion 200 on success only). Solo XP is recorded on Mission Success (`_record_profile_success`, once per success); a failed multiplayer run records its partial stats and keeps remaining potions, without completion or boss XP.
- **Normalization:** every load clamps potions to 0..3, clamps numbers to ≥ 0, drops unknown heroes / missions / future items and recomputes the level. A corrupt or unreadable save falls back to a new profile.

### 6.2 Multiplayer (server-validated)

- **Protocol v2** (`shared/protocol/v2.ts`): `hello.profileKey?` (optional, `^[a-zA-Z0-9_-]{8,64}$`, rejected by validation otherwise) and `mission.result.progress?` (array of `{playerId, xpGained, xp, level, levelUp, potions, unlockedHeroes, futureUnlocks}`). Older clients that omit `profileKey` keep the old behaviour: no profile, no `progress`, full 3-potion start.
- **Trust model:** the client only sends its opaque key. Potions start from the server store, every use/collect happens in `MissionSim`, and the server records the final potions, pickups it awarded, future items the sim attached to that player, stats from `finishStats()` and the outcome. There is no client message that sets potions, XP or unlocks.
- **When the server saves:** on mission end (`finishMission` → `recordMission` per profiled player, then `progress` is added to the result), when a player leaves or disconnects mid-mission (current potion count), and nothing for players without a key.
- **Retry** reuses the stored potions (0 potions means an empty belt).
- **Store:** `ProfileStore` (`server/src/persistence/ProfileStore.ts`), JSON file at `server/var/profiles.json` or `PROFILE_STORE` env path, written atomically (temp file + rename); in-memory when no path is given (tests). Load ignores a corrupt file and reports the error. `server/src/index.ts` wires it into `RoomManager`.

### 6.3 Solo saving and browser storage limits

- Storage: `window.localStorage` key `realmbreakers.profile.v1` on the web (written through `JavaScriptBridge`), `user://profile.json` on desktop. `localStorage` is persistent browser storage (not `sessionStorage`), so the profile survives reloads, new tabs and closing the browser.
- **Limits (documented, visible to the player through the debug state and `Profile.last_error()`):**
  - It is **per browser and per origin**: another browser, device or a cleared site-data reset starts a new profile. There is no account or cloud sync for solo play.
  - Private/incognito windows and browsers with storage blocked may discard or refuse the write; if the write fails, the profile stays in memory for that session only and `lastError` says so (`localStorage write failed; profile kept in memory for this session`).
  - Browser quota eviction (rare for a < 1 KB value) can remove the key; the game then starts from a new profile.
  - The save is plain JSON in `localStorage` and is validated (clamped / filtered) on every load; it is not encrypted or signed. Editing it only changes the local solo profile; multiplayer progress is stored on the server.
  - While a mission is running, only the potion inventory is mirrored to the save; XP, completion and future items are written on Mission Success (a closed tab mid-mission keeps the potions in use, not the run's XP).

## 7. Verification

### 7.1 Automated checks (run on the final data and code)

| Check | Command | Result |
| --- | --- | --- |
| Phase 7 headless checks (new) | `tools/test_phase7.gd` | **428 passed, 0 failed** |
| Data / protocol / server tests (root) | `node --test tests/*.test.mjs` | **80 passed, 0 failed** (64 existing + 16 new in `tests/phase7.test.mjs`) |
| Server build + tests | `cd server && npm test` | **84 passed, 0 failed** |
| Data validation | `cd server && npm run validate:data` | OK (futureUnlocks 1, levels 10) |
| Phase 6 checks | `tools/test_phase6.gd` | **528 passed, 0 failed** |
| Phase 4 checks | `tools/test_phase4.gd` | **834 passed, 0 failed** |
| Phase 3 checks | `tools/test_phase3.gd` | **1102 passed, 0 failed** |
| Combat checks | `tools/test_combat.gd` | **885 passed, 0 failed** |
| Action checks | `tools/test_actions.gd` | **151 passed, 0 failed** |
| Terrain checks | `tools/test_terrain.gd` | **94 passed, 0 failed** |
| Menu checks | `tools/test_menu.gd` | **40 passed, 0 failed** |
| Real multiplayer client (8 GDScript clients, 2 rooms) | `tools/test_mp_client.gd -- --ws=…` against a local server build (port 3100, `PROFILE_STORE` temp file) | 29 + 1 (known lobby-wave timing flake, same as Phase 6), then **30 passed, 0 failed** |
| Bot full Mission 1 | `tools/playthrough_phase6.gd` | **COMPLETE: YES** (§7.1.1) |

Phase 7 checks cover (new `tools/test_phase7.gd` §A–E and `tests/phase7.test.mjs`):

- **Data:** progression rules vs balance/roster, XP table, levels, future unlocks; 4 containers and 4 tables (weights 100, potion/buff/mana/future/nothing); six buffs with strength, duration, colour and VFX.
- **Potion collection / usage / 3-max:** pickup at 3/3 stays in the world; use restores HP, decrements count, updates the HUD `xN/3` and the profile; potion use stops at 0; collect 1→2→3; a fourth pickup never exceeds 3; sim-side cap in multiplayer.
- **Potion revive:** the existing server rule (potion revive consumes one potion, revives at 35 %) is unchanged; `tests/sim.test.mjs` and the Phase 5/6 protocol tests still pass, and the Phase 7 sim tests confirm a profile with 0 potions cannot use one. (No new Phase 7 test drives a revive; it is covered by the existing revive tests.)
- **Buff activation / expiration:** each of the 6 buffs activates from a pickup, applies its modifiers, shows a HUD row and strength label, shows activation text, and expires by itself (row gone, stats back to base, `… ENDED` text).
- **Loot:** every table rolls all five reward kinds over 400 seeded rolls; every buff id can drop; "nothing" rolls happen; containers open in the scene and spawn pickups; treasure chest never empty.
- **Inventory persistence:** solo profile file save → reload (potions, XP, level, completion, future unlocks, heroes); new mission starts with the persisted potions; replay keeps them; respawn keeps them; mission success records XP/level/completion once; corrupt save falls back to defaults; profile key stable.
- **Multiplayer sync / persistence:** `hello.profileKey` parsing (valid/invalid/missing), stored potions carried into the mission (0, 2, 9→3, missing→3), result `progress` per profiled player with server-computed XP and potions, file reload through a second `ProfileStore`, retry with 0 potions, leaving mid-mission saves potions, players without a key see the old behaviour.
- **Slice unchanged:** the Phase 4 slice still starts and respawns with 3 potions and never writes the solo profile.
- **Real client:** `test_mp_client.gd` (8 clients) sent its generated `profileKey` in `hello`; the local server's profile file received those profiles (observed in the temp `PROFILE_STORE` file during the test).

#### 7.1.1 Bot playthrough (`tools/playthrough_phase6.gd`, with Phase 7 potion rules)

`docs/evidence/phase7_playthrough.json` (also written to `phase6_playthrough.json` by the same bot): **COMPLETE: YES**, 377.78 s simulated (6.30 min), 21.33 s wall, 18/17 waves, 76 bandits, 4/4 civilians, 14/14 containers, 5 pickups, **7 potions used across 27 deaths** (starting 3 + collected potions; no respawn refill), boss defeated, success overlay. With no free refill the bot took longer than in Phase 6 (377.8 s vs 351.4 s) but still completes; human time is not measured.

### 7.2 Browser verification (preview build, `https://yes-your-grace-4k28nh-preview.freebuff.site/`)

Done in the preview browser (app phase 7, version 0.7.0) on the redeployed preview build. Real clicks through the test queue; values read from `window.__realmbreakers`; full values in `docs/evidence/phase-7-browser-results.json`.

| Check | Result | Screenshot |
| --- | --- | --- |
| Boot: phase 7, profile in `localStorage`, 3 potions, 5 heroes unlocked; ENTER THE HALL → PLAY SOLO → all 5 cards unlocked | OK | — |
| Briefing: `inventory {potions 3, maxPotions 3}`, HUD `x3/3` | OK | — |
| Potion pickup at 3/3 stays in the world (no count change) | OK | — |
| Buff pickup (Battle Fury): HUD row `BATTLE FURY +25% DMG 20.0s`, toast `BUFF: BATTLE FURY` | OK | `phase-7-buff-hud.png` (+ zoom) |
| Potion use: HP 40 → 76, count 3 → 2, waiting pickup then collected → 3, toast `+1 HEALTH POTION (3/3)`, profile saved (writes 2) | OK | — |
| Potion use again below the cap: HP 30 → 66, count 2, HUD `x2/3`, profile 2, `realmbreakers.profile.v1` holds potions 2 | OK | — |
| Browser reload: profile loads from `localStorage` (potions 2, `loadedFromStorage: true`); next mission starts with 2 potions | OK | — |
| Mana pickup: mana 0 → 45 (max 80) | OK | — |
| Future pickup: Relic Shard saved to the profile (`futureUnlocks {relic_shard: 1}`), toast `FOUND: RELIC SHARD - SAVED FOR A FUTURE UNLOCK` | OK | — |
| Buff expiry: Wind Step row 19.1 s → 6.3 s → row gone after about 20 s | OK | — |
| Mission Success (verification-only teleport + boss damage): XP 365 = 150 + 200 + 3 × 5, level 1 → 3 (LEVEL UP), potions 2/3 saved, completion count 1, best 60.68 s | OK | `phase-7-mission-success.png` (re-taken on the final build, see below) |
| Replay Mission: overlay cleared, hero starts with the saved 2 potions, profile unchanged | OK | — |
| After a layout fix, second success on the final build: `LEVEL UP! LEVEL 5 - +350 XP - POTIONS 2/3 SAVED` below the buttons, no overlap; XP 365 → 715, completion count 2 | OK | `phase-7-mission-success.png`, `-zoom.png` |
| HUD potion slot `x3/3` | OK | `phase-7-hud.png`, `-zoom.png` |

### 7.3 Not verified in the browser (covered by headless tests or not covered anywhere)

- **Opening containers with real inputs in the browser:** not done; the browser pass placed each pickup kind with the verification-only `dropPickup` hook. Container opening and all loot rolls are covered headless (`tools/test_phase7.gd`, `tests/sim.test.mjs`, `tests/phase7.test.mjs`).
- **Potion revive of a downed teammate and live multiplayer potion sync in a browser session:** not viewed; covered by the server simulation tests, `tests/phase7.test.mjs` and `tools/test_mp_client.gd` (real GDScript clients against a local server).
- **Locked hero card:** not viewed, because all five heroes are unlocked by default in `progression.json`; the lock path is exercised only by code (`hero_selection.gd locked_heroes`, `character_select.gd` "LOCKED" label).
- **Human play time and feel:** not measured.
- **Desktop `user://profile.json` storage:** exercised headlessly (`tools/test_phase7.gd`), not in a desktop build.
- **Audio:** no audio files exist; none added in this phase.

## 8. Files (this phase)

- **Data:** `shared/data/progression.json` (new; save rules, XP table, levels, future unlocks), `shared/data/loot.json` (worldPickup mana/radius keys, `mana` and `future:relic_shard` rewards in all four tables, weights rebalanced to 100), synced to `client/data/` by `tools/sync_client_data.mjs`.
- **Shared protocol:** `shared/protocol/v2.ts` (`HelloV2.profileKey?`, `MissionProgressV2`, `MissionResultV2.progress?`, `HELLO_KEYS`, `parseHello`, `parseServerMessageV2`).
- **Server:** `server/src/persistence/ProfileStore.ts` (new), `server/src/sim/mission.ts` (roster `potions?`, mana/future pickups, per-player `pickupsCollected` / `futureUnlocks`, `profileSnapshot`), `server/src/lobby/RoomManager.ts` (`Session.profileKey`, profiles option, mission start potions, result `progress`, leave/disconnect persistence), `server/src/index.ts` (`PROFILE_STORE` / `server/var/profiles.json`), `server/src/data/schemas.ts` and `loader.ts` (`progressionSchema`, reward refs, loot worldPickup keys, cross-validation, data summary).
- **Client:** `client/src/core/player_profile.gd` (new), `client/src/autoload/profile.gd` (new autoload `Profile`, registered in `client/project.godot`), `client/src/data/hero_data.gd` (`load_progression`), `client/src/net/net.gd` (`profileKey` in `hello`), `client/src/mission/mission.gd` (starting potions, profile sync, no full-mission respawn refill, mana/future pickups, `_record_profile_success`, success overlay line, `web_debug` `heroMana`/`setPotions`/`dropPickup`, debug `inventory`/`profile`), `client/src/arena/arena_hud.gd` (`xN/3`, `buff_strength_text`, buff strength label, debug `inventory`/`potionText`/`buffRows`), `client/src/mission/mp_mission.gd` (`POTIONS xN/3`, result `PROFILE:` line, debug `progress`), `client/src/ui/hero_selection.gd` / `character_select.gd` / `hero_card.gd` (locked heroes), `client/src/core/web_bridge.gd` (`debug` op `target: "profile"`), `client/src/app.gd` (`phase: 7`, `version 0.7.0`, publishes `profile`).
- **Tests and tools:** `tools/test_phase7.gd` (new, 428 checks), `tests/phase7.test.mjs` (new, 16 tests), `tests/sim.test.mjs` (loot kinds include mana/future; pickup collection makes room), `tools/test_phase6.gd` (temp profile file so tests never touch the real solo profile; phase marker 7), `tools/test_phase4.gd` (phase marker 7), `docs/evidence/phase7_playthrough.json`, `docs/evidence/phase-7-browser-results.json`, `docs/evidence/phase-7-*.png`.
- **Docs:** this report, `docs/DEVELOPMENT_ROADMAP.md`, `README.md`, `docs/NETWORK_PROTOCOL.md` (Phase 7 notes).

## 9. Notes and Limits

- **Roadmap deviation — PostgreSQL:** the Phase 7 roadmap line asked for multiplayer progression in PostgreSQL with guest sessions and transactional updates. This phase implements **server-validated persistence in a JSON file store** (`ProfileStore`, atomic file replace) with an opaque per-browser guest `profileKey` instead. Reasons: the project has no database dependency yet, the test/CI environment has no PostgreSQL, and the store interface is isolated so swapping in PostgreSQL later touches only `ProfileStore`. The validation model (server-owned data, no client-authoritative inventory) is implemented as planned. This is recorded as an open item for approval.
- **No hero lock is visible in normal play:** all five heroes are `unlocked: true` in `progression.json` to preserve existing character select behaviour. A future phase can set `unlocked: false` for some heroes and unlock them through `Profile.unlock_hero` / the server profile; the lock UI and model are in place.
- **Solo vs multiplayer profiles are separate:** solo progress lives in the browser (`localStorage`), multiplayer progress on the server. They share the same rules and shape but are not merged; a player's solo potions do not carry into online play and vice versa. This matches the roadmap split (solo browser save, server-validated MP persistence) but should be decided explicitly in a later phase (accounts).
- **Future rewards in solo are saved at pickup** so they survive a closed tab; in multiplayer they are counted from the simulation at mission end (the server ignores client-side claims).
- **Bot timing:** no free respawn refill makes the headless bot slower (377.8 s vs 351.4 s simulated) with 27 deaths and 7 potions; it still completes Mission 1. Human pacing was not measured.
- **Test isolation:** `tools/test_phase6.gd` and `tools/test_phase7.gd` use temporary profile files; the bot run uses the real desktop path (`user://profile.json`).
- **Browser-only hooks:** the Web build keeps the Phase 6 `debug` op and adds `heroMana`, `setPotions`, `dropPickup` (mission) and `target: "profile"` (`setPotions`/`spendPotion`/`addFuture`/`unlockHero`/`reset`/`reload`/`key`). They exist for verification only and have no effect in normal play or in desktop builds.
- **Preview deploy only:** production (`yes-your-grace-4k28nh.freebuff.site`, then named `realmbreakers-1c4qyq.freebuff.site`) was not redeployed. The preview deploy used for the final screenshots is `p7prev-20261222-0305-b2`.

## 10. Approval Gate

Phase 7 is complete and awaits approval. Phase 8 (pixel art production and animation pipeline) has not started.
