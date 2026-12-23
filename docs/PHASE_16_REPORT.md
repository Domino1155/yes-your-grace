# Phone Touch Aim on Real Targets — Report (2026-12-23)

Request: *"In the phone emulation, check that touch aim hits real targets for heal, volley, ice blast, USE and REVIVE (not just the buttons and aim point), and fix anything that misses."*

Scope: fix, small–medium. Status: delivered for review. Nothing was deployed: the Fly.io app and the GitHub Pages copy were not updated.

## 1. What was wrong

- With an ability armed, the touch aim point was always **96 px in front of the hero** (`Touch.aim_point(..., short)`), in all three gameplay screens (solo mission, online mission, arena).
- **Heal** (radius 100) was cast near that 96 px spot, so it missed allies behind the hero, or further than about 100 px from that spot (the heal range is 480 px).
- **Volley** (range 420, radius 170) and **Ice Blast** (range 380, radius 150) landed at the 96 px spot: they hit only enemies that walked into that small area near the hero, not the enemy group at the edge of the ability range.
- **USE** and **REVIVE** were already proximity-based, not aim-based (USE opens a chest or barrel next to the hero; REVIVE fills while held next to a downed teammate). They were checked with real touches and needed no change.
- In the online mission, a second problem appeared: a tap on ATTACK while an ability is armed disarmed the button and queued the ability press for the next 30 Hz input packet. The touch aim is computed from `ability_armed`, so the packets after the press reverted to the **normal attack aim** (nearest enemy in front). Because the server merges the input packets of one tick (press edges are OR-merged, the aim is taken from the last packet), the server sometimes cast the ability at the normal attack aim (observed: heal pulse at the swordsman at x 757 instead of the ally at x 445).

## 2. New touch aim (`Touch.aim_for` in `client/src/autoload/touch.gd`)

`Touch.aim_for(origin, facing, enemies, primary_range, ability, radius, allies, hero_hp, hero_max_hp)`:

| Situation | Aim point |
| --- | --- |
| No ability armed (normal attack) | Nearest living enemy in front within the primary attack reach (healer 280, templar 84, mage 560, archer 520, berserker 96); else 260 px ahead. |
| `area_heal` (healer) | The spot that covers the most living allies (the hero and the other heroes online): each living ally in the area counts 1, each hurt ally counts 2; candidates are the hero's spot and every ally's spot; ties keep the hero's spot. |
| `shield`, `cursor_ally`, `cursor_ally_or_self` (templar) | The most hurt living ally in range, else the hero's own spot. |
| `self_buff`, `block`, `targeting: self` (berserker enrage) | The hero's own spot. |
| `area_barrage` (archer volley), `area_freeze` (mage ice blast), `aimed_point` | The enemy point that covers the most enemies in front, clamped to the ability range; else 96 px ahead. |
| Other aimed abilities | Nearest enemy in front within the ability range; else 96 px ahead. |

`_touch_aim_world()` in `mission.gd`, `arena.gd` and `mp_mission.gd` now passes the hero's primary and ability1 definitions. In the online mission the allies come from the snapshot (`players` without the local hero, downed or disconnected players), the hero's HP from the snapshot, enemy points at `(x, y − 22)`, ally points at `(x, y − 30)`, origin at `local_pred + (0, −30)`. `Touch.aim_point` and `Touch.nearest_in_front` stay for compatibility.

## 3. Online cast aim

- `Net.press_ability_at(aim)` (`client/src/net/net.gd`): the packet that carries the `ability: true` press edge uses the given aim point.
- `mp_mission.gd`: on ATTACK while armed, the armed touch aim is computed in the same event handler (`_touch_aim_world()`, with `ability_armed` still true), sent with the press edge, and kept on the armed spot for **0.3 s** (`_touch_cast_aim`) while the remaining packets are sent. Desktop mouse aim is unchanged (`Net.press_ability()`).
- Input message fields and the server are unchanged.

## 4. Checks

### Headless

- `Touch.aim_for` check (scratch script, Godot 4.8 headless): **25 passed, 0 failed** — no-ability cases (nearest in front, none in reach, behind ignored), heal (self, ally behind, ally beyond 110 px, tie keeps the hero, two allies, hurt counts double), shield (most hurt ally, in range only, self), self abilities, volley/ice blast clusters clamped to range, aimed abilities.

### Phone emulation (Chromium 844 × 390, Android user agent, DPR 1, real CDP touch events on the touch overlay)

Solo mission, Mission 1, wave 1 (hero at x 900, bandits at x ~1270–1500), after the fix:

| Ability | Armed cursor (world x) | Result |
| --- | --- | --- |
| Volley (archer) | 1320 (clamped to range 420) | Bandit swordsmen 110 → 60 HP and 110 → 60 HP, archer 110 → 80 HP; area ticks and `cast_completed`. |
| Ice Blast (mage) | 1280 (clamped to range 380) | Both swordsmen 110 → 94 HP and `frozen: true`. |
| Heal (healer, solo, hero 40 / 115 HP) | 1060 (the hero) | Hero HP 40 → 70. |
| USE (healer at x 9145, chest `loot_cache_chest_3` at 9160) | — | Hold USE: chest `opened: true`, `containersOpened: 1`, `container_opened` with `method: "interact"`, loot picked up. |
| REVIVE | — | Checked online (a downed ally is needed). |

Page console errors: none.

Online mission, Mission 1 (healer on the emulated phone as host, templar as a WebSocket protocol partner; the whole flow with touches: MULTIPLAYER → CREATE PARTY → lobby → hero HEALER → READY → START → cutscene skip):

| Step | What happened |
| --- | --- |
| Lobby | Room code from the phone; players: Hero… (healer, host), TouchPal (templar); both ready; START with a tap. Mission `mission_1_bandit_territory`. |
| Get an ally hurt | Templar walks right (jumps the trail log at x 900), triggers wave 1 at x 780, reaches x ~1120; bandit swordsman hits it: 170 → 154 HP. |
| **Heal on a real ally behind** | Phone healer walks right with the stick to x 469 (facing right, full HP). Templar runs back to x 397 (72 px **behind** the healer). Tap ABILITY → armed (aim follows the hurt ally). Tap ATTACK → `heal` event: **amount 16, target the templar, hp 154 → 170** (capped at max); `area_pulse` at (468.7, 290), radius 100, `healed_count: 1`, `affected: [templar]`. The healer (full HP) was not in the affected list. Before the fix the pulse landed at the enemy point (normal attack aim). |
| Ally down | Templar walks right to the bandits and is beaten down at x ~1010 (0 / 170 HP). Bandits return to their posts (x ≥ 1309). |
| **REVIVE** | Phone healer walks to x 955 (jumps the trail log with the JUMP button), 55 px from the downed templar. Hold REVIVE with a real touch: `touchControls.held.revive: true`, `inputDebug.holdsRevive: true`, `reviveTarget` = the templar, `reviveProgress` 0.37 → 10 over 10 s. After 11.2 s hold: templar `downed: false`, **HP 60 / 170 (35 %)**, healer HP 115 unchanged. |

On the final build the online scenario passed twice (the heal landed on the ally in both runs; the revive was in the full run). Earlier builds failed the online heal with the pulse at the enemy point: the first version of the fix (aim kept until the press packet was sent) failed in 2 of 4 runs, and the version with the aim only in the press packet failed in its only run. That led to `Net.press_ability_at` + `_touch_cast_aim` (0.3 s).

Also checked at the start of the online run: the phone's own flow (main menu → MULTIPLAYER → CREATE PARTY) and the touch overlay stayed active through the mission.

### Other checks

- `tools/test_phase3.gd`: 1041 passed, 56 failed — identical to the result on the files before this change (the failures are the older `mission_scene_boot` "briefing closes on BEGIN" checks and are not caused by this change).
- `tools/test_mp_client.gd`: needs a running server on its expected port/origin; not run here.
- Web export rebuilt (`client/build/web`).

## 5. Seen in the online phone run (not changed)

- Two console warnings from Godot's WebSocket: `ERROR: Buffer payload full! Dropping data.` when the emulated page stuttered at 1–4 FPS. The session kept running; the inputs arrived.

## 6. Not checked / limits

- A real phone or tablet was not used: Chromium phone emulation only.
- The solo mission's ally heal was not viewed (solo has no allies); the ally heal was checked in the online mission.
- REVIVE interruption by damage, USE on barrels/civilians and the arena screen were not re-checked in the browser; the arena uses the same `_touch_aim_world` pattern (headless aim checks only).
- Hosted copies (Fly.io, GitHub Pages) were not updated.
- The phone emulation ran at 1–22 FPS (software WebGL), so the timings above are slower than on a real device.

## 7. Files

**Client, changed:** `src/autoload/touch.gd` (`aim_for`, `_heal_point`, `_ally_point`, `_cluster_point`, `_clamp_to_range`), `src/mission/mission.gd` (`_touch_aim_world`), `src/arena/arena.gd` (`_touch_aim_world`), `src/mission/mp_mission.gd` (`_touch_aim_world`, `_local_ability_def`, `_touch_cast_aim`, `Net.press_ability_at`, debug state `aimX/aimY`, `lastEvents` fields), `src/net/net.gd` (`press_ability_at`, last-sent input debug fields), Web export (`client/build/web`).

**Docs:** `README.md`, `docs/PHASE_16_REPORT.md`, `docs/DEVELOPMENT_ROADMAP.md`, `docs/NETWORK_PROTOCOL.md`, `docs/PROJECT_STRUCTURE.md`.
