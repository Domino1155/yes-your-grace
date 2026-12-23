/**
 * Accounts, cloud saves and database (2026-12-23): SQL schema.
 *
 * One small schema in the SQL subset shared by SQLite (local dev, tests, a
 * server without DATABASE_URL) and PostgreSQL (production DATABASE_URL):
 * TEXT, BIGINT, INTEGER, DOUBLE PRECISION, PRIMARY KEY, UNIQUE, plain
 * indexes and `ON CONFLICT ... DO UPDATE`. Timestamps are epoch milliseconds
 * in BIGINT columns (PostgreSQL returns BIGINT as a string; the stores convert
 * with Number()).
 *
 * Tables:
 *   meta          schema version and small server facts
 *   accounts      one row per account (name + scrypt password hash)
 *   sessions      hashed sign-in tokens with an expiry
 *   profiles      one row per player profile key: the online profile AND the
 *                 cloud save (account_id set when the row belongs to an account)
 *   weekly_bests  weekly best-time list rows (ISO week in UTC)
 *   reports       player feedback and automatic error reports
 */

export const SCHEMA_VERSION = 1;

export interface TableSpec {
  name: string;
  columns: readonly string[];
  /** Columns stored as BIGINT (PostgreSQL returns them as strings). */
  numeric: readonly string[];
}

export const TABLES: readonly TableSpec[] = [
  { name: "meta", columns: ["key", "value"], numeric: [] },
  { name: "accounts", columns: ["id", "username", "username_lower", "password_hash", "created_at", "last_login_at"], numeric: ["created_at", "last_login_at"] },
  { name: "sessions", columns: ["token_hash", "account_id", "created_at", "expires_at", "last_seen_at"], numeric: ["created_at", "expires_at", "last_seen_at"] },
  { name: "profiles", columns: ["profile_key", "account_id", "data", "updated_at"], numeric: ["updated_at"] },
  { name: "weekly_bests", columns: ["week_id", "mission_id", "hero_id", "identity", "name", "seconds", "at", "rank", "score"], numeric: ["seconds", "at", "score"] },
  { name: "reports", columns: ["id", "seq", "at", "kind", "category", "message", "contact", "stack", "context", "profile_key"], numeric: ["seq", "at"] },
];

export const SCHEMA_STATEMENTS: readonly string[] = [
  `CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)`,
  `CREATE TABLE IF NOT EXISTS accounts (
    id TEXT PRIMARY KEY,
    username TEXT NOT NULL,
    username_lower TEXT NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    created_at BIGINT NOT NULL,
    last_login_at BIGINT NOT NULL
  )`,
  `CREATE TABLE IF NOT EXISTS sessions (
    token_hash TEXT PRIMARY KEY,
    account_id TEXT NOT NULL,
    created_at BIGINT NOT NULL,
    expires_at BIGINT NOT NULL,
    last_seen_at BIGINT NOT NULL
  )`,
  `CREATE INDEX IF NOT EXISTS idx_sessions_account ON sessions(account_id)`,
  `CREATE TABLE IF NOT EXISTS profiles (
    profile_key TEXT PRIMARY KEY,
    account_id TEXT,
    data TEXT NOT NULL,
    updated_at BIGINT NOT NULL
  )`,
  `CREATE UNIQUE INDEX IF NOT EXISTS idx_profiles_account ON profiles(account_id)`,
  `CREATE TABLE IF NOT EXISTS weekly_bests (
    week_id TEXT NOT NULL,
    mission_id TEXT NOT NULL,
    hero_id TEXT NOT NULL,
    identity TEXT NOT NULL,
    name TEXT NOT NULL,
    seconds DOUBLE PRECISION NOT NULL,
    at BIGINT NOT NULL,
    rank TEXT NOT NULL,
    score INTEGER NOT NULL,
    PRIMARY KEY (week_id, mission_id, hero_id, identity)
  )`,
  `CREATE INDEX IF NOT EXISTS idx_weekly_week_mission ON weekly_bests(week_id, mission_id)`,
  `CREATE TABLE IF NOT EXISTS reports (
    id TEXT PRIMARY KEY,
    seq BIGINT NOT NULL,
    at BIGINT NOT NULL,
    kind TEXT NOT NULL,
    category TEXT NOT NULL,
    message TEXT NOT NULL,
    contact TEXT NOT NULL,
    stack TEXT NOT NULL,
    context TEXT NOT NULL,
    profile_key TEXT NOT NULL
  )`,
  `CREATE INDEX IF NOT EXISTS idx_reports_seq ON reports(seq)`,
];

export const SCHEMA_META_SQL = `INSERT INTO meta (key, value) VALUES ('schema_version', '${SCHEMA_VERSION}') ON CONFLICT(key) DO NOTHING`;
