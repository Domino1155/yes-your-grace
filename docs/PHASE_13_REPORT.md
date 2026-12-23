# Player Feedback and Automatic Error Reports: Report

| Field | Value |
| --- | --- |
| Date | 2026-12-23 |
| Scope | New, cheap player-listening feature on the existing pipeline: an in-game SEND FEEDBACK form (server, client, UI, tests, docs) and automatic browser error reports. No change to normal gameplay |
| Build | Same build as 1.0.0 (version 1.0.0, phase marker 10); no hosted copy was updated |
| Evidence | `docs/art/feedback_*.png` (browser screenshots) |
| Status | delivered for review; limits listed in §7 |

---

## 1. Result in one sentence

Players can now send feedback from the main menu or from the pause / in-game menu, and the game automatically sends a report when a script error happens in the browser, with the screen, browser, device and recent errors attached.

Checks: server `npm test` **136 / 136 pass** (11 new in `tests/feedback-reports.test.mjs`); headless `tools/test_feedback.gd` **201 passed, 0 failed**; no regression in `tools/test_menu.gd` **46 / 0**, `tools/test_tutorial.gd` **133 / 0**, `tools/test_replay_rewards.gd` **214 / 0**, `tools/test_mp_client.gd` **30 / 0**, `tools/test_mission2.gd` **585 / 0**; `tools/test_phase9.gd` **487 passed, 20 failed** (pre-existing stale checks; `main` before this change: 450 passed, 57 failed on the same machine — see §4); data validation OK. Browser (Chromium, local Web export, same-origin server): main-menu form, IDEA send, automatic reports for a thrown error, a rejected promise and a console error, pause-menu SEND FEEDBACK in Mission 1, overlay send, BACK returns to the paused game with focus, ESC resumes.

---

## 2. What was added

### 2.1 Server: feedback store and HTTP routes

- **`server/src/persistence/FeedbackStore.ts`** (new): JSON file store (`FEEDBACK_STORE` env, default `var/feedback.json`), in memory plus atomic save (temp file + rename), at most 500 entries, oldest drop first. `add({kind, message, category, contact, stack, context})` cleans and clamps every field: message required, feedback 1000 chars, error message 2000 chars, contact 80 chars, stack 2000 chars, category from a small allow-list (else `other`), context object up to 4000 characters of safe keys, numbers rounded, long strings cut to 200 chars, arrays cut to 20 items, depth 2. `list({limit, kind})` returns copies, newest first. Broken files or junk rows are ignored on load.
- **`server/src/http/feedbackApi.ts`** (new): `createFeedbackHandler(store, options)` handles
  - `POST /feedback` body `{ message, category?, contact?, context?, profileKey? }` → `{ ok, id, at, kind: "feedback" }`
  - `POST /error-report` body `{ message, source?, stack?, context?, profileKey? }` → `{ ok, id, at, kind: "error" }`; `source` is `script | promise | console | other`
  - `GET /reports?key=<FEEDBACK_KEY>&kind=&limit=` → `{ ok, total, entries[] }` (newest first). Reading over HTTP is off when `FEEDBACK_KEY` is not set on the server (404); wrong key → 403; `limit` is clamped to 1..200 (default 50)
  - `OPTIONS` preflight; CORS `*`; body limit 16 KB (413); bad JSON, wrong shape, empty message → 400; wrong method → 405; 30 reports per minute per client address (429 with `Retry-After`, the blocked report is not stored); unrelated paths fall through to static files.
- **`server/src/index.ts`**: creates the store and handler, routes requests after the leaderboard route, and reports `reports: { stored, readEnabled }` in `/healthz`.

### 2.2 Client: error capture, reporting and the feedback form

- **`client/src/core/web_bridge.gd`**: `install()` now also starts browser error capture into `window.__rbErrors` (max 40 items, own `__rb` messages ignored): `window` `error` events (script errors with file, line, column and stack), `unhandledrejection` (promise rejections), and a `console.error` wrapper that records lines containing `SCRIPT ERROR`, `Uncaught` or `ERROR:`. New `drain_errors()` returns the collected items and clears the queue (desktop / headless: `[]`).
- **`client/src/core/feedback_client.gd`** (new, `class_name FeedbackClient`): pure helpers shared by the form and App: `sanitize_text`, `clean_multiline`, `normalize_category`, `normalize_error_source`, `normalize_base_url`, `server_base_url()` (web: `?ws=` / `?server=` or page origin; desktop: `--ws=` / `--server=`; otherwise offline), `build_feedback_payload`, `build_error_payload`, `error_signature`, `new_errors` (dedupe and budget), `device_info()` (web: user agent, language, platform, screen, pixel ratio, cores, memory, touch points, connection type / downlink / RTT, WebGL GPU; desktop: OS facts), `collect_context()`. The Mission 1 weekly list now uses the same `server_base_url()`.
- **`client/src/app.gd`**: owns one `HTTPRequest` for reports. Twice a second (web only) it drains `WebBridge.drain_errors()`, reports each unique error once (signature = kind + file + first 160 lower-case message characters), at most **5 automatic reports per session**, one at a time, no retry; offline → skipped. The published state gains `reports: { sent, failed, skipped, queued, budget, seen, lastErrors[] }` and `overlayData` (debug state of the open overlay). `feedback_context()` collects version, screen, overlay, hero, FPS, process/physics frame time, window and viewport size, network status, room, players, latency, touch facts, the latest 5 errors, device facts and the screen's own `feedback_state()`.
- **The overlay slot is now shared** by settings and feedback: `_open_overlay("settings" | "feedback")` swaps the overlay when the other one is requested, `_overlay_kind` is published as `overlay`, closing goes through `__close_settings` (old name kept) or `__close_overlay`, and App calls `on_overlay_closed()` on the game screen so the pause / in-game menu takes keyboard focus back.
- **`client/src/ui/feedback_screen.gd`** (new): title, panel with three category buttons (BUG / IDEA / OTHER, BUG default, gold for the selected one), one-line message box (400 chars), optional name-or-email box (80 chars), a privacy note, the status line, SEND and BACK. ENTER sends, ESC goes back. States: empty message → `PLEASE TYPE A MESSAGE FIRST.`; offline → `OFFLINE - CONNECT TO THE GAME SERVER TO SEND FEEDBACK.`; sending → `SENDING...`; sent → `THANK YOU! YOUR FEEDBACK WAS SENT.` (boxes cleared); errors for 429, 400, 413 and network failure. Main-menu mode: BACK → `main_menu`; overlay mode (`{overlay: true}`): BACK → `__close_overlay`; from settings: BACK → `settings`.
- **Where the button is:**
  - Main menu: 7th plain item `SEND FEEDBACK` (column starts at y 146, pitch 27, so the 7th row ends above the footer strip; the six old rows keep their order for tests).
  - Pause menu (solo mission, combat arena, tutorial): `SEND FEEDBACK` between SETTINGS and RESET; the panel is now 300 × 268 (170, 44) and all five buttons are 224 wide at x 208 so the widest label (ABANDON MISSION) fits. It keeps the mission paused and opens the form as an overlay; BACK returns to the pause menu with RESUME focused.
  - Online mission in-game menu: `SEND FEEDBACK` between SETTINGS and LEAVE MISSION; the panel is now 320 × 240 (160, 60). Online play has no pause, so the party keeps playing while the form is open.
- **Web-only verification helpers (test queue, no effect on normal play):** App `openFeedback` and `closeOverlay` debug commands.

### 2.3 Transport

- HTTP `POST /feedback`, `POST /error-report`, `GET /reports?key=` and `OPTIONS` on the game server; CORS `*`. Same origin as the game page on the local server and the Fly.io deployment, so no setup is needed. Without a server (desktop, static page) the form shows the offline line and automatic reports are skipped.

## 3. Files changed

| File | Change |
| --- | --- |
| `server/src/persistence/FeedbackStore.ts` | New: report store, cleaning, clamps, JSON file |
| `server/src/http/feedbackApi.ts` | New: `/feedback`, `/error-report`, `/reports`, CORS, rate limit |
| `server/src/index.ts` | Store and handler wiring; `/healthz` `reports` block |
| `client/src/core/web_bridge.gd` | Error capture in `install()`, `drain_errors()` |
| `client/src/core/feedback_client.gd` | New: payloads, cleaning, dedupe, URL, device facts |
| `client/src/ui/feedback_screen.gd` | New: the feedback form (main-menu and overlay modes) |
| `client/src/app.gd` | Error reporter, `feedback_context()`, shared overlay slot, `reports` and `overlayData` in published state, `on_overlay_closed()` hook |
| `client/src/ui/main_menu.gd` | `SEND FEEDBACK` item; column starts at y 146 |
| `client/src/arena/arena_hud.gd` | Pause menu `SEND FEEDBACK` button, signal `feedback_requested`, `refocus_pause()`, wider panel and buttons |
| `client/src/mission/mission.gd` | `_on_feedback_pressed()`, `on_overlay_closed()`, `feedback_state()`; weekly URL now via `FeedbackClient` |
| `client/src/arena/arena.gd` | `_on_feedback_pressed()`, `on_overlay_closed()`, `feedback_state()` |
| `client/src/mission/mp_mission.gd` | In-game menu `SEND FEEDBACK` button, `_on_feedback_pressed()`, `on_overlay_closed()`, `feedback_state()`; wider panel |
| `tests/feedback-reports.test.mjs` | New: 11 server tests (store, API, CORS, rate limit, read key) |
| `tools/test_feedback.gd` | New: 201 headless checks |
| Docs | This report, README, GAME_DESIGN (§10.5 and changelog), NETWORK_PROTOCOL (§3 and §8.0.5), DEVELOPMENT_ROADMAP (status board, content drop), PROJECT_STRUCTURE |

## 4. Automated checks

| Check | Result |
| --- | --- |
| `cd server && npm run build && npx tsx src/scripts/validateData.ts` | build OK, data validation OK |
| `cd server && npm test` | **136 passed, 0 failed** (125 before + 11 new) |
| `tools/test_feedback.gd` | **201 passed, 0 failed** |
| `tools/test_menu.gd` | **46 passed, 0 failed** |
| `tools/test_tutorial.gd` | **133 passed, 0 failed** |
| `tools/test_replay_rewards.gd` | **214 passed, 0 failed** |
| `tools/test_mp_client.gd` | **30 passed, 0 failed** |
| `tools/test_mission2.gd` | **585 passed, 0 failed** |
| `tools/test_phase9.gd` | 487 passed, 20 failed — not caused by this change: the suite does not compile on `main` either (`Identifier not found: Settings`, a `-s` script referencing `UiKit` directly at compile time). Fresh clone of `main` before this change: 450 passed, 57 failed. All 20 failures here are the stale main-menu / character-select / lobby / mission-interface checks documented in PHASE_10_REPORT.md; none mention feedback, pause labels or this feature |
| Web export | exit 0; browser loaded the fresh `index.pck` |

New GDScript checks in `tools/test_feedback.gd`: `FeedbackClient` pure functions (cleaning, cuts, categories, sources, URL rules, desktop offline, payloads, error signatures, dedupe and budget, device facts, context); feedback screen layout and states (category buttons, boxes, limits, placeholder fits, empty-message error, offline send, buttons, BACK in main-menu / overlay / from-settings modes, ESC on the overlay); main menu (7 buttons, `SEND FEEDBACK` at y 308, ends above the footer, focus chain wraps, opens `feedback` with `{"from": "main_menu"}`); HUD pause menu (labels, `SEND FEEDBACK` at (208, 184, 224), order, no overlap, fits the panel, column shares one x, focus chain, signal, focus release, `refocus_pause`); solo mission (starts in play with `cutsceneDone`, pause menu `SEND FEEDBACK` pauses the mission and emits `feedback` with `{"overlay": true}`, no result overlay opens, `feedback_state()` facts, `on_overlay_closed()` refocuses RESUME, RESUME still works).

New server checks in `tests/feedback-reports.test.mjs`: store cleaning, clamps, context budget, empty message rejected, error source and stack, newest-first list with kind filter and limit clamp, entry cap, returned copies, save / reload / junk rows / broken file; HTTP `/feedback` ok and rejected inputs (400 / 405 / 413), `/reports` key and kind filter, 404 when reading is off, `/error-report`, CORS and OPTIONS, per-address rate limit with `Retry-After` and recovery after the window, unrelated paths fall through.

## 5. Browser verification (Chromium, local Web export, same-origin server)

Server on port 3000 with `FEEDBACK_STORE=/tmp/yyg_feedback/feedback.json` (a local test file outside the repo).

1. **Main menu:** seven items visible, `SEND FEEDBACK` at the bottom, no overlap with the footer strip. Screenshot: [feedback_menu.png](art/feedback_menu.png).
2. **Main-menu form:** opened `feedback` (overlay `""`, offline `false`, status `info`); BUG gold by default. Screenshot: [feedback_form.png](art/feedback_form.png).
3. **Send from the main menu:** clicked IDEA, typed `The co-op lobby froze after I reloaded the page` and `ana@example.com`, pressed SEND → status `sent`, `THANK YOU! YOUR FEEDBACK WAS SENT.`, sent 1, failed 0, boxes cleared. Screenshot: [feedback_sent.png](art/feedback_sent.png). Store entry: kind `feedback`, category `idea`, message and contact as typed; context had screen `feedback`, FPS, frame time, window `[936, 659]`, viewport `[640, 360]`, network status, and device facts from the browser (Chrome user agent, `en-US`, `Win32`, 8 cores, 8 GB, 1024×768, pixel ratio 1, `4g`, GPU `ANGLE (Intel, Intel(R) UHD Graphics ... D3D11)`, touch points 0).
4. **BACK** returned to the main menu.
5. **Automatic error reports:** `setTimeout(() => { throw new Error('test boom from browser check'); })`, `Promise.reject(new Error('test promise rejection from browser check'))` and `console.error('SCRIPT ERROR: synthetic console error from browser check')` → within about one second the state showed `reports: { sent: 3, failed: 0, skipped: 0, seen: 3, budget: 5 }` and the browser queue was empty. Store entries: three `error` rows with categories `script`, `promise`, `console`, the messages, the thrown error stack, screen `main_menu`, and (for the script error) `errorLine` and `errorFile`; each carried the device facts and `recentErrors`. No automatic report was sent for anything the player did not cause: the whole session up to that point had sent 0 (the queue was empty while loading, in the menu and on the form).
6. **Mission pause menu:** started Mission 1 as Archer (`startMission` debug helper, briefing BEGIN, cutscene skipped). ESC opened the pause menu with five uniform buttons RESUME / SETTINGS / SEND FEEDBACK / RESTART MISSION / ABANDON MISSION (all 224 wide at x 208), hint line inside the panel, RESUME focused. Screenshot: [feedback_pause.png](art/feedback_pause.png).
7. **Feedback over the paused mission:** clicked SEND FEEDBACK → overlay `feedback`, screen still `mission`, mission paused; the form covered the frozen game. Screenshot: [feedback_form_overlay.png](art/feedback_form_overlay.png). Typed a message, picked IDEA, pressed SEND → overlay data showed `status: sent`, sent 1, failed 0, message cleared, mission still paused. Screenshot: [feedback_overlay_sent.png](art/feedback_overlay_sent.png). Store entry: kind `feedback`, category `idea`, context with screen `mission`, overlay `feedback`, missionId `mission_1_bandit_territory`, phase `solo`, section `mission_intro`, paused `true`, FPS 15, frame time 12.8 ms, mission time, the three earlier errors in `recentErrors`, device facts.
8. **BACK** closed the overlay: overlay `""`, screen `mission`, mission still paused, HUD focus back on `RESUME`. **ESC** then resumed the mission (`paused: false`).

## 6. Not verified in the browser (covered by headless or server tests only)

- Combat arena and tutorial pause-menu `SEND FEEDBACK` (same shared HUD button and signal as the mission pause menu; covered by `tools/test_feedback.gd` and `tools/test_tutorial.gd`).
- Online mission in-game menu `SEND FEEDBACK` and its new panel layout (no second browser client in this session; covered by code review and `tools/test_mp_client.gd`, which does not build the HUD menu).
- `GET /reports` over HTTP in this run (server `FEEDBACK_KEY` was not set; covered by the server tests, including 404 / 403 / wrong key / kind filter / limit).
- The rate limit (429) in the browser (server tests only).
- Other browsers and real slow machines: the device fields were proven with one Chromium instance only. Firefox, Safari, Edge and real phones were not available.

## 7. Known limits and notes

- Feedback is stored in a JSON file on the server (`FEEDBACK_STORE`, default `var/feedback.json`), the same pattern as the profile and weekly stores. On Fly.io the file lives on the machine's disk; it is not a shared database.
- Reading reports needs `FEEDBACK_KEY` set in the server environment (`GET /reports?key=...`). Without it the route answers 404. There is no admin page.
- Automatic reports: browser-only, at most 5 per session, one per unique error (kind + file + first 160 message characters), no retry. Errors that happen after the budget is used still appear in the "recent errors" part of a player feedback message. Desktop builds and pages without a server send nothing.
- The browser error capture uses `console.error` wrapping and `window` error events: errors that a script catches and never logs are invisible. Resource load failures (images, scripts) are ignored on purpose.
- The feedback message is one line (400 characters in the form, 1000 accepted by the server); the server keeps line breaks if a client sends them.
- The main menu column moved up by 6 px (starts at y 146 instead of 152) to fit the seventh row above the footer; the pause panel is wider than before (300 px instead of 280 px) and the online in-game menu panel is taller (240 px instead of 192 px).
- No hosted copy was updated: the Fly.io deployment does not serve `/feedback` or `/error-report` yet. On an old deployment the form shows `COULD NOT SEND...` (404) and automatic reports count as `failed` (at most 5 requests per session).
- There is no privacy notice beyond the one line on the form; the device facts and recent error messages are sent with every report. Contact is optional and only sent when typed.

## 8. Items for review

1. Approve the retained data: message, category, optional contact, error message / stack, browser and device facts (user agent, screen, cores, memory, GPU, network type), FPS / frame time, screen state and the latest 5 error messages.
2. Decide whether the Fly.io deployment should be updated to serve the feedback routes and to set `FEEDBACK_KEY` and `FEEDBACK_STORE`.
3. Decide whether settings should also link to the feedback form (it is reachable from the main menu and from every pause / in-game menu today).
