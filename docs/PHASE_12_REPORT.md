# Replay Rewards — Medals, Rank and Weekly Best Times: Report

| Field | Value |
| --- | --- |
| Date | 2026-12-23 |
| Scope | Mission 1 replay rewards on the existing pipeline (data, server, protocol, client, tests, docs). No new tracking: only numbers the game already records (time, civilians, containers, downs) |
| Build | Same build as 1.0.0 (version 1.0.0, phase marker 10); no hosted copy was updated |
| Mission id | `mission_1_bandit_territory` (Mission 2 has no medal rules yet; all code is optional and data-driven) |
| Evidence | `docs/art/replay_*.png` (browser screenshots) |
| Status | delivered for review; limits listed in §7 |

---

## 1. Result in one sentence

Mission 1 now gives medals and a rank per hero from the numbers the game already records, saves the best time and best rank per hero in the profile, and shows a weekly best-time list online.

Checks: server `npm test` **125 / 125 pass** (13 new); headless `tools/test_replay_rewards.gd` **214 passed, 0 failed**; `tools/test_mission2.gd` **585 passed, 0 failed**; `tools/test_phase7.gd` **386 passed, 38 failed** (same result as `main` before this change; see §4); data validation OK. Browser (Chromium, local Web export with the same-origin server): hero select record lines, Mission 1 briefing lines, success overlay with medals / rank / NEW BEST / weekly line, weekly submit and list, saved record after reload.

---

## 2. What was added

### 2.1 Medal rules (Mission 1, data in `shared/data/missions.json`)

The rules live in `missions[].medals` for Mission 1 (after `completion`):

```json
"medals": {
  "categories": {
    "time":       { "label": "TIME",       "gold": 600,  "silver": 780, "bronze": 1020, "lowerIsBetter": true },
    "civilians":  { "label": "CIVILIANS",  "gold": 4,    "silver": 3,   "bronze": 2,    "lowerIsBetter": false },
    "containers": { "label": "CONTAINERS", "gold": 14,   "silver": 10,  "bronze": 6,    "lowerIsBetter": false },
    "downs":      { "label": "DOWNS",      "gold": 0,    "silver": 1,   "bronze": 2,    "lowerIsBetter": true }
  },
  "points": { "gold": 3, "silver": 2, "bronze": 1 },
  "ranks": [
    { "id": "S", "title": "LEGEND",  "minPoints": 11 },
    { "id": "A", "title": "VETERAN", "minPoints": 9 },
    { "id": "B", "title": "RAIDER",  "minPoints": 6 },
    { "id": "C", "title": "FIGHTER", "minPoints": 3 },
    { "id": "D", "title": "RECRUIT", "minPoints": 0 }
  ]
}
```

| Category | Gold | Silver | Bronze | Best direction |
| --- | --- | --- | --- | --- |
| Time | 10:00 or faster (600 s) | 13:00 or faster (780 s) | 17:00 or faster (1020 s) | lower |
| Civilians rescued | 4 | 3 | 2 | higher |
| Containers opened | 14 | 10 | 6 | lower is not better: more is better |
| Downs | 0 | 1 | 2 | lower |

- Every threshold is inclusive. A run outside the bronze limit gets no medal in that category (0 points).
- Medal points: gold 3, silver 2, bronze 1 (maximum 12).
- Rank: **S LEGEND** 11+, **A VETERAN** 9+, **B RAIDER** 6+, **C FIGHTER** 3+, **D RECRUIT** 0+.
- The rules are mirrored in `server/src/sim/medals.ts` (TypeScript) and `client/src/core/medal_rules.gd` (GDScript). The server owns the mission result and the weekly list; the client computes the same values for the solo overlay.
- Only the full Mission 1 layout (`_full`) records medals, the profile record and a weekly entry.

### 2.2 Profile records (per mission, per hero)

- The solo profile (`client/src/core/player_profile.gd`, `client/src/autoload/profile.gd`) and the server profile (`server/src/persistence/ProfileStore.ts`) get `records[missionId][heroId]`:

```json
{
  "clears": 2,
  "bestSeconds": 450,
  "score": 12,
  "rank": "S",
  "rankTitle": "LEGEND",
  "medals": { "time": "gold", "civilians": "gold", "containers": "gold", "downs": "gold" }
}
```

- `clears` counts completed runs. `bestSeconds` is the lowest clear time. `score`, `rank`, `rankTitle` and `medals` come from the best-scoring run of that hero on that mission.
- A replay with a slower time and a lower score keeps the saved best time and the saved rank/medals; the result overlay still shows the medals and rank of the run that just ended (the summary carries this run's values, the saved record keeps the best).
- Old profiles without `records` load with an empty map (normalised on load).

### 2.3 Weekly best-time list (online)

- New server store `server/src/persistence/WeeklyBestStore.ts`: JSON file (`WEEKLY_BEST_STORE`, default `var/weekly_best.json`), ISO week in UTC (week id like `2026-W52`, starts Monday 00:00 UTC, ends next Monday 00:00 UTC).
- One entry per identity per mission (the player's best time of the week; a slower run does not replace it). One line per player: top 10 by time (`place`, `name`, `heroId`, `seconds`, `rank`, `score`), plus `total` and `you` (your place and time).
- Old weeks are pruned (the store keeps the current and the previous week only).
- Identity: the player's profile key for solo HTTP calls (`profileKey` / `?key=`), or `guest:<lowercase name>` when no key is present; online it is the session's profile key (or `player:<id>` when there is no profile key).
- Recorded on an online mission success in `RoomManager.finishMission` (only for missions with medal rules), and by the solo client with `POST /leaderboard/weekly` after a full clear.

### 2.4 Transport

- WebSocket protocol v2 (`shared/protocol/v2.ts`): client request `leaderboard.get { missionId?, heroId? }` → server answer `leaderboard.weekly { missionId, heroId, weekId, weekStartMs, weekEndMs, entries[], total, you }`. `mission.result.progress[]` gets optional `heroId`, `rank`, `rankTitle`, `score`, `bestSeconds`, `newBestTime`, `newBestScore`.
- HTTP `server/src/http/leaderboardApi.ts` on the game server (same origin as the Web page):
  - `GET /leaderboard/weekly?missionId=<id>&heroId=<id>&key=<profileKey>` → `{ ok, weekly }`
  - `POST /leaderboard/weekly` body `{ missionId, heroId, seconds, name, profileKey, stats: { civiliansRescued, containersOpened, downs } }` → `{ ok, entry, improved, weekly }`
  - CORS `*` with `OPTIONS`; body limit 4096 bytes; times clamped to 30–7200 s; counts clamped to the mission totals; a run with fewer civilians than the mission total (not a full clear) is rejected; unknown mission/hero rejected.
  - The page origin works without configuration (the Fly.io deployment serves the game page and this API together). `?ws=` / `?server=` (or `--ws=` / `--server=` on desktop) point at another server. A desktop or headless run without those arguments stays offline: no request is sent.

### 2.5 Client UI

- **Hero select** (`client/src/ui/character_select.gd`, info panel): `BEST: RANK S (LEGEND)  -  07:30` when the hero has a record on this mission, else `NO CLEAR WITH THIS HERO YET`. Long ability texts (5+ lines) use a 9 px line pitch so the record line stays inside the panel.
- **Mission 1 briefing** (`client/src/mission/mission.gd`): `YOUR BEST WITH ARCHER: RANK S (LEGEND)  -  BEST TIME 09:00` (or `NO CLEAR WITH ARCHER YET  -  SET A TIME AND A RANK`) at y 277 and `MEDALS G/S/B: TIME 10:00/13:00/17:00 - CIVILIANS 4/3/2 - CONTAINERS 14/10/6 - DOWNS 0/1/2` at y 287.
- **Solo Mission Success overlay**:
  - completion row: `COMPLETE  -  CLEAR #2  -  BEST 07:30  -  NEW BEST!` (`NEW BEST!` only on a new best time);
  - medal block: one column per category (label above, diamond + tier below: `GOLD` / `SILVER` / `BRONZE` / `-`), `RANK` + `A - VETERAN` at the right;
  - weekly hint line (y 300): `WEEKLY BEST: YOU #1 OF 3  -  TOP BOB (ARCHER) 07:30`, `WEEKLY BEST THIS WEEK: FAST MAGE (MAGE) 08:20` (no place yet), `WEEKLY BEST: SENDING THIS RUN...` while posting, or the usual replay hint when offline.
- **Online results** (`client/src/mission/mp_mission.gd`): `HERO RANK A (VETERAN)  -  BEST TIME 07:30  -  NEW BEST!` and a weekly block (`WEEKLY BEST  -  BANDIT TERRITORY`, `WEEK <weekId>`, top 5 lines `1. NAME (HERO)   MM:SS  RANK`, your place and `N PLAYERS THIS WEEK  -  THE LIST STARTS AGAIN MONDAY`). Shown only for missions with medal rules (Mission 2 has none, so nothing is requested or drawn there).
- **Browser verification helpers** (Web build only, through the test queue; no effect on normal play): `web_debug` action `winMission` (finishes the run as a full clear with given seconds, containers, downs, bandits, pickups) and `requestWeekly` (asks the server again for the weekly list).

---

## 3. Files changed

- **Data:** `shared/data/missions.json` (Mission 1 `medals` block); `client/data/` regenerated with `node tools/sync_client_data.mjs`.
- **Server:** `server/src/data/schemas.ts`, `server/src/data/loader.ts`, new `server/src/sim/medals.ts`, `server/src/persistence/ProfileStore.ts`, new `server/src/persistence/WeeklyBestStore.ts`, new `server/src/http/leaderboardApi.ts`, `server/src/lobby/RoomManager.ts`, `server/src/index.ts`, `shared/protocol/v2.ts`.
- **Client:** new `client/src/core/medal_rules.gd` (+ `.uid`), `client/src/core/player_profile.gd`, `client/src/autoload/profile.gd`, `client/src/mission/mission.gd`, `client/src/mission/mp_mission.gd`, `client/src/net/net.gd`, `client/src/ui/character_select.gd`.
- **Tests:** new `tests/replay-rewards.test.mjs`, new `tools/test_replay_rewards.gd`.
- **Docs:** `README.md`, `docs/PHASE_12_REPORT.md` (this file), `docs/GAME_DESIGN.md`, `docs/DEVELOPMENT_ROADMAP.md`, `docs/NETWORK_PROTOCOL.md`, `docs/PROJECT_STRUCTURE.md`, screenshots in `docs/art/replay_*.png`.

---

## 4. Automated checks

| Check | Command | Result |
| --- | --- | --- |
| Data validation | `cd server && npx tsx src/scripts/validateData.ts` | OK |
| Server tests (incl. build) | `cd server && npm test` | **125 / 125 pass** (was 112; 13 new in `tests/replay-rewards.test.mjs`) |
| Replay rewards headless test | `cd client && godot --headless --path . -s ../tools/test_replay_rewards.gd` | **214 passed, 0 failed** |
| Mission 2 test | `cd client && godot --headless --path . -s ../tools/test_mission2.gd` | **585 passed, 0 failed** |
| Phase 7 test | `cd client && godot --headless --path . -s ../tools/test_phase7.gd` | 386 passed, 38 failed — the same result as `main` before this change (checked in a fresh clone of `main`), all in the stale potion/buff part of the `mission_scene` group; not caused by this work |
| Web export | `godot --headless --path . --export-release "Web" build/web/index.html` | exit 0 |

### 4.1 Server tests (13 new)

`tests/replay-rewards.test.mjs`: medal evaluation for each category and tier boundary, inclusive thresholds, missing medals (no points), rank thresholds (12→S, 11→S, 9→A, 6→B, 3→C, 0→D), profile record merge (first clear, slower replay keeps best time/rank, faster replay updates best time, higher score updates rank/medals, per-hero records separate), weekly store (one entry per identity, slower run does not replace, faster run improves, top 10, `you`, ISO week window and Monday reset, old weeks pruned, persistence reload), protocol validation for `leaderboard.get` / `leaderboard.weekly` / progress fields, HTTP `GET`/`POST`/`OPTIONS` (clamping, full-clear rule, unknown mission/hero, CORS), and the online `RoomManager` flow (`leaderboard.get` over WS, weekly recorded on a full-clear success only, progress carries rank/best time/NEW BEST).

### 4.2 Client test (`tools/test_replay_rewards.gd`, 214 checks)

- **A. Data:** Mission 1 has medal rules for time, civilians, containers and downs; Mission 2 has none; thresholds match the design table.
- **B. MedalRules:** tier boundaries (inclusive), `none` when outside bronze, rank ladder at 12 / 11 / 9 / 6 / 3 / 0 points, `has_rules` for Mission 1 and Mission 2, tier labels/colours, time formatting.
- **C. PlayerProfile:** record merge rules with the real Mission 1 `medals` block; slower replay keeps the best time, rank and medals; faster replay updates the best time; higher score updates rank and medals; per-hero records stay separate; old profiles without `records` load cleanly; save/load round trip.
- **D. Profile autoload:** `record_mission` with hero id and medals block, `hero_record`, `best_seconds_for_hero`, `mission_medals`; `record_mission` without rule data keeps the old result shape.
- **E. Full Mission 1 scene (real scene, headless):** first clear records `S / LEGEND / 12 / 540 s` and fills `profile_result`; slower replay shows the run's own rank and medals, keeps the saved best time and the saved best rank, and reports `newBestTime: false`; faster run after **REPLAY MISSION** sets `NEW BEST!` and a new best time; the briefing record line and medal targets line; the overlay hint line for `ok` with a place, `ok` without a place, `loading` and `offline`.

The client-side `leaderboard.weekly` parsing is covered by the server protocol test (`tests/replay-rewards.test.mjs`); `Net.request_weekly_best` was exercised in the browser run (§5).

---

## 5. Browser verification (Chromium, local Web export, same-origin server)

Local setup: Node server on port 3000 (`dist/server/src/index.js`) serving `client/build/web` with `WEEKLY_BEST_STORE=/tmp/yyg_replay/weekly_best.json`. Two entries were seeded with `POST /leaderboard/weekly` (Fast Mage 08:20, mage; Slow Bob 15:00, templar) so the list had other players. The browser profile had one earlier archer clear (`S / LEGEND / 12 / 09:00`, saved before a page reload) so the saved-record states could be seen.

| What | Result | Screenshot |
| --- | --- | --- |
| Hero select, no clear | Mage info panel shows `NO CLEAR WITH THIS HERO YET` inside the panel after the 5-line ability text | [replay_hero_select_no_clear.png](art/replay_hero_select_no_clear.png) |
| Hero select, saved record | Archer info panel shows `BEST: RANK S (LEGEND)  -  07:30` | [replay_hero_select_best.png](art/replay_hero_select_best.png) |
| Mission 1 briefing (with record) | `YOUR BEST WITH ARCHER: RANK S (LEGEND)  -  BEST TIME 09:00` and `MEDALS G/S/B: TIME 10:00/13:00/17:00 - CIVILIANS 4/3/2 - CONTAINERS 14/10/6 - DOWNS 0/1/2`, both inside the panel | [replay_briefing_medals.png](art/replay_briefing_medals.png) |
| Success, faster replay (07:30, 13 containers, 1 down) | `COMPLETE  -  CLEAR #1  -  BEST 07:30  -  NEW BEST!`; medals TIME gold, CIVILIANS gold, CONTAINERS silver, DOWNS silver; `RANK  A - VETERAN`; `WEEKLY BEST: YOU #1 OF 3  -  TOP BOB (ARCHER) 07:30`; weekly store got the new entry (place 1, 450 s, rank A) | [replay_success_new_best.png](art/replay_success_new_best.png) |
| Success, slower replay (15:00, 7 containers, 2 downs) after **REPLAY MISSION** | `COMPLETE  -  CLEAR #2  -  BEST 07:30` (no NEW BEST); medals TIME bronze, CIVILIANS gold, CONTAINERS bronze, DOWNS bronze; `RANK  B - RAIDER`; weekly unchanged (`YOU #1 OF 3`, 450 s); saved record stays `S / LEGEND / 12 / 07:30` | [replay_success_lower_rank.png](art/replay_success_lower_rank.png) |
| Saved record after reload and after both replays | Profile loaded from browser storage with `clears: 3`, `bestSeconds: 450`, `rank: S`, `score: 12`; hero select shows `BEST: RANK S (LEGEND)  -  07:30` | — |
| Weekly list over HTTP | `GET /leaderboard/weekly?missionId=mission_1_bandit_territory` returned seeded entries and the browser entry in place order | — |

Notes from the browser pass:
- The success overlay layout was changed after the first look: the single-line medal row overlapped the rank text, and the clue's second line touched the medals row. The medal block is now two lines (labels, then values) with the rank at the right, and the rows above it moved up 4–6 px. The screenshots above show the final layout.
- The browser flow used the Web-only `winMission` helper to finish the run with fixed numbers (540 s, 450 s, 900 s); the win path, profile save, overlay and weekly POST are the normal ones. A full manual 18-minute clear was not played.
- Live online names: the browser profile's display name wasn't changed; the weekly line showed `BOB` from the local profile name.

---

## 6. Not verified in the browser (covered by headless or server tests only)

- **Online results weekly list** (`mp_mission.gd` `_draw_weekly_list`, rank line, `leaderboard.get` over WebSocket from a real room): not viewed in the browser. The server flow (`leaderboard.get` → `leaderboard.weekly`, weekly recorded on online full clear, progress rank fields) is covered by `tests/replay-rewards.test.mjs`; the client request/parse is covered by `tools/test_replay_rewards.gd`. The drawing code was checked by reading only; a two-browser online room win was not run.
- **Weekly week rollover in real time** (Monday 00:00 UTC reset): covered by the store tests with an injected clock only.
- **Desktop/headless builds with `--server=`**: the weekly request path for desktop is code-reviewed only; the browser (Web build) path was tested.

---

## 7. Known limits and notes

- Medal rules exist for Mission 1 only. Mission 2 has no `medals` block, so no medals, no rank, no profile record and no weekly list for Mission 2 yet; the code reads the block from data, so adding Mission 2 rules is a data change.
- The saved record keeps the best time and the best rank from possibly different runs (rank/medals come from the best-scoring run, `bestSeconds` from the fastest run).
- The solo weekly POST trusts the client's numbers (clamped and checked for a full clear by the server); online runs are recorded from the server simulation. This matches the existing solo/online split.
- The weekly list is per mission and shows all heroes together (one line per player, with the hero used for that time).
- `tools/test_phase7.gd` has 38 failing checks in the stale potion/buff `mission_scene` group; the same 38 fail on `main` before this change (checked in a fresh clone).
- Hosted copies (Fly.io, GitHub Pages, the static mirror) were not updated; the feature works on them after a redeploy because the page origin already serves `/leaderboard/weekly`.
- The Web export and the server `dist/` build were rebuilt locally for the browser check; they are not committed.

---

## 8. Items for review

1. Medal thresholds and rank table: time 10:00 / 13:00 / 17:00, civilians 4 / 3 / 2, containers 14 / 10 / 6, downs 0 / 1 / 2; ranks S 11, A 9, B 6, C 3, D 0.
2. The record rule: best time and best rank saved separately (rank and medals from the best-scoring run). An alternative is to save the rank from the best-time run.
3. The weekly list identity: profile key (solo) or session profile (online) when present, otherwise `guest:<name>`; one entry per player per week, reset Monday 00:00 UTC, top 10.
4. The solo weekly POST accepts client-reported numbers (clamped, full clear required). Decide whether solo entries may mix with online entries, or should be marked.
5. Whether to add medal rules for Mission 2 next (data only), and whether the online results weekly list needs a browser check with two clients before approval.
