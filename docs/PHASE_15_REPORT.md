# Accounts, Cloud Saves and the Database — Report (2026-12-23)

Request: *"Accounts, cloud saves and a real database. The solo profile lives in the browser. The online profile is a JSON file on one Fly disk, and there are no accounts. Add sign-in and a database with backups when progression grows."*

Scope: new, medium. Status: delivered for review. Nothing was deployed: the Fly.io app and the GitHub Pages copy were not updated.

## 1. Summary

- **One database** now holds accounts, sessions, profiles (the online profile and every cloud save), weekly bests and feedback reports: `server/src/db/`. The server uses **PostgreSQL** when `DATABASE_URL` is set (the production target in the architecture docs) and a **SQLite file** (`DATABASE_PATH`, default `var/game.db`, Node 24 built-in `node:sqlite`, no new dependency) otherwise. The Fly.io machine keeps SQLite on its volume, so the hosted game keeps working with the same one-volume setup.
- **Accounts:** player name + password, no email. Passwords are salted and hashed with scrypt (`scrypt$N$r$p$salt$hash`); the session token is a random 192-bit value, only its SHA-256 hash is stored. Sessions last 30 days.
- **Sign-in in the game:** a new `ACCOUNT: ...` button in the top-right corner of the main menu opens the **Account** screen (SIGN IN / CREATE ACCOUNT / SIGN OUT). Signed-in players see their name and the cloud save state there.
- **Cloud saves:** after sign-in the local profile goes to `POST /profile/sync`; the server **merges** it with the account's save (higher XP, potions from the newer profile, better records, union of unlocks, higher counters) and returns the joined profile. While signed in, every profile change is saved after a 2-second pause.
- **Guest progress is safe:** signing in keeps the device's guest profile in a separate storage slot; signing out (or a session ending) puts it back and removes the token and the password fields. A key that belongs to another account is never taken over.
- **Backups:** the running server writes a consistent backup every `BACKUP_INTERVAL_MINUTES` (60) into `BACKUP_DIR` and keeps the newest `BACKUP_KEEP` (12) files: SQLite snapshots (`VACUUM INTO`, `.db`) or JSON dumps (`.json`, also for PostgreSQL). `npm run backup` and `npm run restore -- <file>` work from the command line. A JSON backup restores all tables inside one transaction.
- **Old JSON data is imported once:** `profiles.json`, `weekly_best.json` and `feedback.json` are read into empty tables at startup and renamed to `*.migrated` (kept, never deleted).
- **`/healthz`** now reports `database` (driver, name, accounts, profiles, weekly entries, reports, legacy imported) and `backups` (enabled, kind, folder, interval, keep, count, last backup).

## 2. Database layer (`server/src/db/`)

| File | What it does |
| --- | --- |
| `schema.ts` | `SCHEMA_VERSION = 1`, the six tables as portable SQL (`TEXT`, `BIGINT`, `DOUBLE PRECISION`), forwarding-only `CREATE TABLE IF NOT EXISTS` statements, the `meta` row (`schema_version`). |
| `db.ts` | Async `Db` interface (`all`, `get`, `run`, `exec`, `transaction`, `close`, `dialect`, `label`). `openDatabase({url, path})` picks PostgreSQL (`pg` pool, max 5) for `DATABASE_URL` or SQLite otherwise; `?` placeholders are rewritten to `$1…$n` for PostgreSQL; SQLite writes run one at a time on a queue with `PRAGMA journal_mode = WAL`, `busy_timeout`, foreign keys. A broken SQLite file is reported (`error`) and the store falls back to an empty in-memory database. |
| `backup.ts` | `exportDatabase` (every table as rows), `validateDump` (shape and cell checks), `importDatabase` (delete + insert in one transaction), `createJsonBackup`, `createSqliteSnapshot`, `readJsonBackup`, `restoreJsonBackup`, `listBackups`, `BackupService` (timer, `runNow`, `status`). |
| `importLegacy.ts` | One-time import of the old JSON stores into empty tables; files are renamed `<name>.migrated`. A broken file is reported and skipped. Only the current ISO week of `weekly_best.json` is imported. |

Tables (one row per record, all created by the server at startup):

| Table | Columns |
| --- | --- |
| `meta` | `key` (PK), `value` |
| `accounts` | `id` (PK, `a_` + 16 hex), `username`, `username_lower` (UNIQUE), `password_hash`, `created_at`, `last_login_at`, `last_seen_at` |
| `sessions` | `token_hash` (PK, SHA-256 hex), `account_id` → accounts (ON DELETE CASCADE), `created_at`, `expires_at`, `last_seen_at` |
| `profiles` | `profile_key` (PK, `rb_…`), `account_id` (nullable, UNIQUE – one save per account; NULL for a guest row), `data` (profile JSON), `updated_at` |
| `weekly_bests` | `week_id`, `mission_id`, `hero_id`, `identity`, `name`, `seconds`, `at`, `rank`, `score`; PK (`week_id`, `mission_id`, `hero_id`, `identity`) |
| `reports` | `id` (PK), `seq`, `at`, `kind`, `category`, `message`, `contact`, `stack`, `context` (JSON text), `profile_key` |

The stores (`ProfileStore`, `WeeklyBestStore`, `FeedbackStore`) keep their in-memory synchronous API for `RoomManager` and the HTTP handlers; `init()` loads, writes are queued and `flush()` waits for them, `close()` closes a database the store opened itself. `ProfileStore` gained `syncCloudProfile(accountId, incoming, incomingKey)` and `accountRow(accountId)`; `mergeProfiles(data, first, second, now)` is exported and unit-tested. If one side is empty, the other side is the whole save (a fresh default profile never overwrites potions).

## 3. Accounts

`server/src/persistence/AccountStore.ts`:

- Player name: 3–20 characters, letters, digits or `_`; trimmed; unique without regard to letter case (`username_lower`); the stored spelling is kept and comes back on sign-in.
- Password: 8–64 characters, spaces allowed. Hash: `scrypt$16384$8$1$<32 hex salt>$<64 hex hash>` (16-byte random salt, scrypt N=16384 r=8 p=1, 32-byte key, compared with `timingSafeEqual`).
- Session token: 24 random bytes, base64url (32 characters). Stored as SHA-256 hex. TTL 30 days. Login is accepted in any letter case of the name. `sessionFor` deletes an expired row on touch; `removeExpiredSessions` is housekeeping; `logout` removes one row.

`server/src/http/accountApi.ts` (all answers JSON, `Cache-Control: no-store`, CORS `*` with `authorization` allowed, `OPTIONS` → 204):

| Route | Body / header | Answers |
| --- | --- | --- |
| `POST /auth/register` | `{username, password}` | 200 `{ok, token, account:{id, username, createdAt}}`; 400 `bad_username` / `bad_password` / `bad_body`; 409 `username_taken`; 413 `too_large`; 429 `rate_limited` + `Retry-After` |
| `POST /auth/login` | `{username, password}` | 200 same as register; 401 `wrong_login`; 400 `bad_body`; 413; 429 |
| `POST /auth/logout` | `Authorization: Bearer <token>` | 200 `{ok:true}` (always; ends that session if it exists) |
| `GET /auth/me` | `Authorization: Bearer <token>` | 200 `{ok, account, cloud:{hasSave, updatedAt}}`; 401 `no_session` |
| `POST /profile/sync` | Bearer token, `{profile:{…}}` | 200 `{ok, key, profile, created, merged, updatedAt}`; 401 `no_session`; 400 `bad_body`; 413 `too_large`; 429 |

Limits: auth bodies 4 KB, sync bodies 64 KB; wrong path methods get 405 with `Allow`. Rate limits per client address (in memory, `X-Forwarded-For` first hop, at most 2000 tracked addresses): 20 auth requests per 10 minutes, 120 sync requests per minute. Register and login failures answer with the same `wrong_login` message for unknown names and wrong passwords. The token is only in the `Authorization` header; it is never put in the published game state or in a log line.

## 4. Cloud saves (`POST /profile/sync`)

`ProfileStore.syncCloudProfile` (one transaction):

1. The incoming profile is normalized with the same rules as any stored profile (unknown missions, heroes, future items and bad values are dropped).
2. **No save for this account yet:** the incoming device key is used when it is free or already a guest row of this server (the guest row is claimed: `created:true, merged:true` and its progress is merged in). A key owned by **another account** is refused: the account gets a new `rb_<20 hex>` key and its own data (`merged:false`). The other account's row is untouched.
3. **The account already has a save:** the incoming profile is merged into it; the account keeps its key. If the device key is a guest row (or this account's own row), it joins the merge and the guest row is removed. A key that belongs to another account is ignored.
4. Merge rules (`mergeProfiles`): XP = higher value (level follows XP); potions = from the profile with the newer `updatedAt`; unlocked heroes = union plus the default roster; completed missions = higher count and lower best time per mission; hero records = the whole record with the better score, then the better time; lifetime stats = higher value per counter; future unlocks = higher count per item. `updatedAt` of the result is the server time.
5. The merged profile is stored and returned with its `profileKey`; the client adopts it (`Profile.adopt_profile`).

`/auth/me` → `cloud.hasSave` is true when the account has a row.

## 5. Backups and restore

- **Automatic (`BackupService`, started by `index.ts`):** `BACKUP_DIR` (default `var/backups`; empty turns the timer off), `BACKUP_INTERVAL_MINUTES` (60), `BACKUP_KEEP` (12). With a SQLite file the backup is a consistent snapshot made with `VACUUM INTO` (`backup-YYYYMMDD-HHMMSS.db`); with PostgreSQL (or without a file path) it is a logical JSON dump (`backup-YYYYMMDD-HHMMSS.json`, format `yyg-db-backup`, version 1). Old files of the same kind beyond the keep count are pruned. The first automatic backup runs after one interval; `/healthz` → `backups` shows the state. A failed backup sets `lastError` and never stops the server.
- **Manual:** `cd server && npm run backup` writes a JSON dump now (works while the server runs). `npm run restore -- <file>`:
  - `.json`: validates the dump, then replaces every table's rows inside one transaction. Stop the server first (it caches data in memory), then start it again.
  - `.db`: checks the snapshot (`PRAGMA integrity_check` and the main tables), copies the current database aside to `<path>.before-restore-<stamp>`, removes stale `-wal` / `-shm` files (also copied aside), copies the snapshot over the database file, opens it, applies the schema if older and checks integrity again. The server must be stopped.
- **What is in a backup:** all tables — accounts (password hashes), sessions (token hashes), profiles, weekly bests, reports. Restoring a JSON backup restores sessions that have not expired.
- **Verified on a real database file (local SQLite):** `npm run backup` while the server ran → wiped all rows → `npm run restore -- <json>` → rows back; `BackupService.runNow` snapshot → wiped → `npm run restore -- <db>` → server started → login, `/auth/me` and `/healthz` correct. The full JSON and PostgreSQL paths are also covered by `tests/accounts-cloud.test.mjs`.
- **Before the first deploy with the new version:** the server imports `profiles.json`, `weekly_best.json` and `feedback.json` (paths from `PROFILE_STORE` / `WEEKLY_BEST_STORE` / `FEEDBACK_STORE`, default `var/…`) into empty tables and renames them to `*.migrated`. On Fly.io the new `DATABASE_PATH=/data/game.db` and `BACKUP_DIR=/data/backups` point at the volume; the old `PROFILE_STORE=/data/profiles.json` path is the default legacy path on the volume, so the online profiles are imported on the first start. The old file stays on the volume as `profiles.json.migrated`.
- **Off-site copies:** backups live on the same disk as the database. Copy `BACKUP_DIR` to another place (for example `fly ssh sftp get` or a volume snapshot) for real disaster recovery; the Fly.io volume snapshots also exist.

## 6. Client (`client/`)

- `src/core/account_client.gd` (`AccountClient`): pure helpers — name and password rules, payloads, headers, answer parsing (`parse_auth_response`, `parse_me_response`, `parse_sync_response`), plain-English error lines, cloud state line, menu label, storage keys.
- `src/autoload/account.gd` (autoload `Account`, after `Profile`): owns one `HTTPRequest` and a small job queue; stores the session (`realmbreakers.account.v1` in localStorage on the web, `user://account.json` on desktop) and the guest backup (`realmbreakers.guest.v1` / `user://guest_profile.json`). `register`, `sign_in`, `sign_out`, `refresh_me` (checks a saved session at start; `401` ends it and restores the guest profile), `sync_now`, debounced auto-save on `Profile.changed` (2 s, retry 15 s, a change during a request keeps the local profile and is sent next), signals `changed`, `auth_finished`, `sync_finished`. Debug commands (browser queue target `"account"`): `signIn`, `register`, `signOut`, `sync`, `me`. Published state: `account: {signedIn, username, accountId, hasToken, guestBackup, syncing, dirty, pending, synced, failed, lastSyncAt, syncError, lastError, storageSource, server, menuLabel}` — never the token.
- `src/ui/account_screen.gd`: full-screen form in the shared menu style. Signed out: PLAYER NAME box (3–20), PASSWORD box (8+, shown as `*`), SIGN IN, CREATE ACCOUNT, BACK, status line, offline line when no server is set. Signed in: name, cloud save state (`CLOUD SAVE IS UP TO DATE.` / `SAVING TO THE CLOUD...` / `CLOUD SAVE NOT REACHED - WE WILL TRY AGAIN.`), SAVE NOW, SIGN OUT, BACK. ESC = BACK. Signing out clears both boxes. `get_debug_state()` exposes the screen facts (not the password, only its length).
- `src/ui/main_menu.gd`: new top-right `_account_button` (`SIGN IN` or `ACCOUNT: NAME`, at least 140 px wide, grows with the name, right edge at x 624, top y 12, outside the left column). The seven column buttons, their focus order and the main-menu tests are unchanged. `get_debug_state()` adds `accountButton` and `account`.
- `src/autoload/profile.gd`: `adopt_profile(server_profile)` (normalizes and stores the server profile including its `profileKey`; returns true when something changed), `raw_json()`, `replace_from_json(raw)` (keeps the current profile when the text is invalid).
- `src/app.gd`: `SCREENS["account"]`, debug command `openAccount`, published `account` block. `src/core/web_bridge.gd`: debug queue target `"account"`.

Player flow: guest plays as before → SIGN IN → CREATE ACCOUNT (name, password) → the local profile is merged into the new cloud save → every mission result, potion use, unlock or reset is saved after 2 s → on another browser, sign in with the same name and password: the merged cloud save replaces the empty local profile → SIGN OUT puts the guest profile of that browser back.

## 7. Configuration

| Variable | Default | Meaning |
| --- | --- | --- |
| `DATABASE_URL` | (empty) | PostgreSQL connection string (`postgres://…`). When set, PostgreSQL is used and `DATABASE_PATH` is ignored. |
| `DATABASE_PATH` | `var/game.db` | SQLite file when `DATABASE_URL` is empty (`/data/game.db` in `fly.toml`). |
| `BACKUP_DIR` | `var/backups` | Backup folder; empty = timer off (`/data/backups` in `fly.toml`). |
| `BACKUP_INTERVAL_MINUTES` | `60` | Minutes between automatic backups. |
| `BACKUP_KEEP` | `12` | Backup files kept per kind. |
| `PROFILE_STORE`, `WEEKLY_BEST_STORE`, `FEEDBACK_STORE` | `var/profiles.json`, `var/weekly_best.json`, `var/feedback.json` | Old JSON files, read once for the import. |

`server/.env.example` documents the new variables. `fly.toml` now sets `DATABASE_PATH=/data/game.db`, `BACKUP_DIR=/data/backups`, `BACKUP_INTERVAL_MINUTES=60`, `BACKUP_KEEP=12` instead of `PROFILE_STORE`. `Dockerfile` comments mention the database paths and `pg`. `pg@8.23.1` (and `@types/pg`) are the only new packages (`server/package.json`, lockfile updated).

For PostgreSQL in production: create a managed database (the architecture document names PostgreSQL 16+ with automated backups / PITR, for example Neon or another managed provider), set `DATABASE_URL` as a Fly.io secret, deploy, and use `npm run backup` for an extra off-site JSON copy. The server creates its tables at startup; `meta.schema_version` is 1.

## 8. Checks

| Check | Result |
| --- | --- |
| `cd server && npm run build` | OK (no errors) |
| `cd server && npm test` (SQLite) | **148 tests: 147 pass, 0 fail, 1 skipped** (the PostgreSQL test skips without `TEST_DATABASE_URL`). Previous suite 136; `tests/accounts-cloud.test.mjs` adds 12. After the run the server folder has no new database file (`server/var/` stays empty; `:memory:` fallback stays in memory). |
| `TEST_DATABASE_URL=postgres://…/yyg_test node --test tests/accounts-cloud.test.mjs` against a real local **PostgreSQL 19.0** | **12 / 12 pass**, including the PostgreSQL test (accounts, sessions, cloud merge, guest claim, weekly bests, reports, JSON backup/wipe/restore, legacy import) |
| `node:sqlite` (SQLite 3.53.4 in Node 24.22.1) | used for every other server test and the local browser run |
| Manual server run (local SQLite): `/healthz`, register → sync → `/auth/me`, `npm run backup`, wipe, `npm run restore` (JSON), snapshot via `BackupService`, wipe, `npm run restore` (`.db`), login + `/auth/me` + `/healthz` after each restore | all OK |
| `tools/test_accounts.gd` (headless, offline) | **175 passed, 0 failed** |
| `tools/test_accounts.gd -- --server=http://127.0.0.1:3000` (live local server) | **179 passed, 0 failed** |
| `tools/test_menu.gd` | 46 passed, 0 failed |
| `tools/test_feedback.gd` | 201 passed, 0 failed |
| `tools/test_replay_rewards.gd` | 214 passed, 0 failed |
| `tools/test_phase9.gd` | 487 passed, 20 failed — the same pre-existing stale checks as before this change |
| `tools/test_phase7.gd` | 386 passed, 38 failed — the same stale potion/buff/future checks as `main` before this change (documented in PHASE_12_REPORT §4) |
| Web export (`--headless --export-release "Web" build/web/index.html`) | exit 0 |
| Data validation (`tests/data.test.mjs`) | pass (part of `npm test`) |

Headless scripts now need the class cache refreshed after a new `class_name` script (`godot --headless --path . --import` once); the Web export does the same.

## 9. Browser check (Chromium, local Web export, same-origin server)

Chromium (headless, software WebGL), viewport 1280 × 720, local server on `http://127.0.0.1:3000` with a fresh SQLite database. One browser context per "device" (no shared storage). The win used the existing Web-only `winMission` helper; the win path, profile save, cloud sync and UI are the normal ones.

1. Guest main menu: `SIGN IN` button at the top right (140 px wide, right edge x 624, y 12); the left column still has 7 buttons. → `account_01_menu_guest.png`
2. SIGN IN opens the Account screen: name box, password box (focused name box), `SIGN IN`, `CREATE ACCOUNT`, `BACK`; no `SAVE NOW` / `SIGN OUT`. → `account_02_signin_form.png`
3. Typed a name and a password (14 characters): the box shows `*` only; the published state has the name and the password length, never the password. → `account_03_form_filled.png`
4. CREATE ACCOUNT: signed in, `CLOUD SAVE IS UP TO DATE.` and `SAVED TO THE CLOUD.`, buttons `SAVE NOW`, `SIGN OUT`, `BACK`; `synced 1`, `failed 0`, guest backup saved, server `http://127.0.0.1:3000`. → `account_04_signed_in.png`
5. BACK: main menu shows `ACCOUNT: BROWSER_H8V80` (same right edge x 624; the button grew from 140 to 149 px to fit the name). → `account_05_menu_signed_in.png`
6. Mission 1 started, quick-won with the helper: profile XP 0 → 500; 2 s later the cloud save ran by itself (`synced 2`, `failed 0`, no further syncs afterwards — the earlier loop of repeated saves was found and fixed in this run). → `account_06_after_mission.png`
7. Second browser context ("another device", empty storage): name typed in the other letter case + a wrong password → `WRONG NAME OR PASSWORD. TRY AGAIN.`, still signed out. → `account_07_wrong_password.png`
8. Cleared the password box with Backspace, typed the right password, SIGN IN: signed in, `CLOUD SAVE IS UP TO DATE.` / `SAVED TO THE CLOUD.`, profile XP **500**, potions 3, mission 1 completed (count 1, best 300 s), profile key present — equal to device 1. localStorage: profile with XP 500 and key, account with token, guest backup saved; the token is not in the published state. → `account_08_second_device_signed_in.png`
9. SIGN OUT: `SIGNED OUT. YOUR GUEST PROGRESS IS BACK ON THIS DEVICE.`, signed out, name and password boxes empty, profile XP 0 (the guest profile), account entry removed from localStorage, guest backup removed; BACK → menu shows `SIGN IN`. → `account_09_signed_out.png`
10. Page reload: still signed out, guest profile kept, `SIGN IN`. SIGN IN again with the same name → XP 500 and the completion are back (`synced 1`, `failed 0`). → `account_10_signin_again.png`
11. Server after the run: `/auth/login` works for the test account, `/auth/me` → `cloud.hasSave: true`; `/healthz` → `database: {driver: "sqlite", accounts: 11, profiles: 11, …}` (this run reused the test database of the earlier attempts), `backups: {enabled: true, kind: "snapshot", …}`.

No script errors, no page errors and no `window.__rbErrors` entries on any page. The only console line was the browser's own `401 (Unauthorized)` network log from the wrong-password test.

## 10. Limits and not verified

- **Hosted copies not redeployed.** The Fly.io app still runs the old code and JSON files, and the GitHub Pages copy is unchanged (it has no account server). The legacy import path was tested with unit tests and a server start on test files, not on the real Fly volume. Deploying needs the volume backup first (see §5); `DATABASE_URL` is optional — without it the Fly machine uses the SQLite file on its volume.
- **PostgreSQL was tested locally** (PostgreSQL 19.0 embedded binaries, trust auth, `TEST_DATABASE_URL`), not against a managed provider with TLS. The connection string supports `?sslmode=…` through `pg`.
- **Only Chromium** was used for the browser check; Firefox and Edge were not re-run for the account screen. A real phone screen was not viewed (the screen uses the same layout helpers as the other menus).
- **Only one account, one device pair and one mission type** were exercised in the browser. Concurrent sign-in from two devices at the exact same second, two devices changing different progress at the same time, and merging a guest row that exists under another key were covered by server tests, not by two real browsers.
- **No password reset or account deletion** exists (no email is collected, so nothing can be recovered: a forgotten password means a new account; the old save stays on the server). No account management page, no display-name change, no email.
- **Rate limits are per server process and per client address** (memory only, reset on restart, `X-Forwarded-For` first hop). Behind Fly's proxy the address comes from `X-Forwarded-For`; a hostile client that can set that header itself is only possible without a proxy.
- **HTTP only on the server side:** run behind HTTPS in production (the Fly.io app terminates TLS at its proxy). The token is stored in `localStorage`, which a script on the same origin can read; the game serves no third-party scripts.
- **Backups are on the same disk** as the database by default and the timer runs in the single server process; there is no off-site copy, no PITR, and no automatic "restore from the cloud provider" flow. No backup was restored into the running Fly app.
- **The account screen is not reachable as an in-game overlay** (only from the main menu), and the page does not show XP/level; progress is seen in the hero select and mission screens as before.
- **Server tests run with `node --test`**; the PostgreSQL test needs `TEST_DATABASE_URL` and clears the tables of that test database (never point it at real data).
- **Old JSON files** stay on disk as `*.migrated`; nothing deletes them.

## 11. Review notes and follow-ups

1. Deploy order for Fly.io: take a volume snapshot → deploy the new image → check `/healthz` (`database.legacyImported > 0` on the first start, `backups.kind = "snapshot"`) → log in on the site.
2. For a managed PostgreSQL: create the database, set `DATABASE_URL` as a secret, redeploy, run `npm run backup` once, and copy backups off the volume. The JSON backup format is engine-neutral, so a `.json` backup from SQLite can be restored into PostgreSQL with `npm run restore -- <file>` (`DATABASE_URL` set).
3. Copy `BACKUP_DIR` off the machine regularly; the automatic backup only protects against bad data, not against losing the volume.
4. Possible next steps: password change/reset, account deletion, "show my cloud save state" in the menu, e-mail reminder on the HUD, a second device merge check in the browser.

## 12. Files

**Server, new:** `src/db/schema.ts`, `src/db/db.ts`, `src/db/backup.ts`, `src/db/importLegacy.ts`, `src/http/accountApi.ts`, `src/persistence/AccountStore.ts`, `src/scripts/backup.ts`, `src/scripts/restore.ts`.

**Server, changed:** `src/persistence/ProfileStore.ts` (database rows, queued writes, cloud sync + merge, account row), `WeeklyBestStore.ts` and `FeedbackStore.ts` (database rows; same public API), `src/index.ts` (database, accounts handler, legacy import, backup service, `/healthz`, clean shutdown with flush), `package.json` / `package-lock.json` (`pg`, `@types/pg`, `backup` and `restore` scripts), `.env.example`.

**Client, new:** `src/core/account_client.gd`, `src/autoload/account.gd`, `src/ui/account_screen.gd`.

**Client, changed:** `project.godot` (autoload `Account`), `src/autoload/profile.gd` (`adopt_profile`, `raw_json`, `replace_from_json`), `src/ui/main_menu.gd` (top-right account button), `src/app.gd`, `src/core/web_bridge.gd` (debug target `account`), Web export (`client/build/web`).

**Tests:** `tests/accounts-cloud.test.mjs` (new, 12 tests); `tests/phase7.test.mjs`, `tests/replay-rewards.test.mjs`, `tests/feedback-reports.test.mjs` updated for the database stores (SQLite row checks, corrupt file handling instead of JSON files); `tests/ws-multiplayer.test.mjs` and `tests/stress-ws.stress.mjs` now give the spawned server a temporary database folder (`DATABASE_PATH` in the system temp folder, `BACKUP_DIR` empty) so no database file is written into the repository; `tools/test_accounts.gd` (new).

**Deployment/docs:** `fly.toml`, `Dockerfile` (comments), `docs/PHASE_15_REPORT.md`, `README.md`, `docs/DEVELOPMENT_ROADMAP.md`, `docs/GAME_DESIGN.md`, `docs/NETWORK_PROTOCOL.md`, `docs/TECHNICAL_ARCHITECTURE.md`, `docs/PROJECT_STRUCTURE.md`; screenshots `docs/art/account_01_menu_guest.png` … `docs/art/account_10_signin_again.png`.
