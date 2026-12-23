/**
 * Accounts, cloud saves and database (2026-12-23): the small database layer.
 *
 * Two engines behind one async interface:
 *   - SQLite through Node's built-in `node:sqlite` (no extra dependency): the
 *     default for local development, tests and a server without DATABASE_URL.
 *     The file lives at DATABASE_PATH (default `var/game.db`); `:memory:` gives
 *     a throwaway database for tests.
 *   - PostgreSQL through `pg` when DATABASE_URL is set (managed PostgreSQL
 *     with automatic backups is the production target).
 *
 * SQL is written once with `?` placeholders; the PostgreSQL driver rewrites
 * them to `$1, $2, ...` (no SQL string in this project contains a literal `?`).
 * Every statement is parameterized; values are string | number | null.
 */
import { existsSync, mkdirSync } from "node:fs";
import path from "node:path";
import { DatabaseSync } from "node:sqlite";
import pg from "pg";
import { SCHEMA_META_SQL, SCHEMA_STATEMENTS } from "./schema.js";

export type SqlParam = string | number | null;

export interface Db {
  readonly dialect: "sqlite" | "postgres";
  /** Short label for logs and /healthz, for example "sqlite:var/game.db" or "postgres". */
  readonly label: string;
  /** Runs one or more statements without parameters (schema setup). */
  exec(sql: string): Promise<void>;
  /** Runs one statement and returns the number of changed rows. */
  run(sql: string, params?: SqlParam[]): Promise<number>;
  /** First row of a query, or undefined. */
  get<T = Record<string, unknown>>(sql: string, params?: SqlParam[]): Promise<T | undefined>;
  /** All rows of a query. */
  all<T = Record<string, unknown>>(sql: string, params?: SqlParam[]): Promise<T[]>;
  /** Runs `fn` inside a transaction on one connection; rolls back on a throw. */
  transaction<T>(fn: (tx: Db) => Promise<T>): Promise<T>;
  close(): Promise<void>;
}

export interface DatabaseOptions {
  /** SQLite file path; `:memory:` for a throwaway database. Ignored when `url` is set. */
  path?: string | null;
  /** PostgreSQL connection string (postgres://... or postgresql://...). */
  url?: string | null;
}

function normalizeParams(params: SqlParam[] | undefined): SqlParam[] {
  return (params ?? []).map((value) => (value === undefined ? null : value));
}

/** Rewrites `?` placeholders to PostgreSQL `$1, $2, ...`. */
export function toPostgresSql(sql: string): string {
  let index = 0;
  return sql.replace(/\?/g, () => {
    index += 1;
    return `$${index}`;
  });
}

class SqliteDb implements Db {
  readonly dialect = "sqlite" as const;
  private tail: Promise<void> = Promise.resolve();
  private closed = false;

  constructor(
    private readonly raw: DatabaseSync,
    readonly label: string,
    private readonly queued = true,
  ) {}

  /** Runs work in order behind every earlier statement (the queue keeps transactions isolated). */
  private enqueue<T>(work: () => T | Promise<T>): Promise<T> {
    const result = this.tail.then(work);
    this.tail = result.then(
      () => undefined,
      () => undefined,
    );
    return result;
  }

  /** Transaction handle: runs directly; the outer queue keeps other work out. */
  private direct(): Db {
    return new SqliteDb(this.raw, this.label, false);
  }

  exec(sql: string): Promise<void> {
    if (!this.queued) {
      this.raw.exec(sql);
      return Promise.resolve();
    }
    return this.enqueue(() => this.raw.exec(sql));
  }

  run(sql: string, params?: SqlParam[]): Promise<number> {
    const values = normalizeParams(params);
    const work = (): number => {
      const result = this.raw.prepare(sql).run(...values);
      return Number(result.changes ?? 0);
    };
    return this.queued ? this.enqueue(work) : Promise.resolve(work());
  }

  get<T = Record<string, unknown>>(sql: string, params?: SqlParam[]): Promise<T | undefined> {
    const values = normalizeParams(params);
    const work = (): T | undefined => {
      const row = this.raw.prepare(sql).get(...values);
      return row === undefined ? undefined : ({ ...(row as Record<string, unknown>) } as T);
    };
    return this.queued ? this.enqueue(work) : Promise.resolve(work());
  }

  all<T = Record<string, unknown>>(sql: string, params?: SqlParam[]): Promise<T[]> {
    const values = normalizeParams(params);
    const work = (): T[] => {
      const rows = this.raw.prepare(sql).all(...values);
      return rows.map((row) => ({ ...(row as Record<string, unknown>) }) as T);
    };
    return this.queued ? this.enqueue(work) : Promise.resolve(work());
  }

  transaction<T>(fn: (tx: Db) => Promise<T>): Promise<T> {
    if (!this.queued) {
      return Promise.reject(new Error("Nested transactions are not supported."));
    }
    return this.enqueue(async () => {
      this.raw.exec("BEGIN IMMEDIATE");
      try {
        const out = await fn(this.direct());
        this.raw.exec("COMMIT");
        return out;
      } catch (error) {
        try {
          this.raw.exec("ROLLBACK");
        } catch {
          // The original error is more useful.
        }
        throw error;
      }
    });
  }

  async close(): Promise<void> {
    if (this.closed) return;
    this.closed = true;
    await this.tail.catch(() => undefined);
    try {
      this.raw.close();
    } catch {
      // Already closed.
    }
  }
}

class PgDb implements Db {
  readonly dialect = "postgres" as const;

  constructor(
    private readonly target: pg.Pool | pg.PoolClient,
    readonly label: string,
  ) {}

  private query(sql: string, params?: SqlParam[]): Promise<pg.QueryResult> {
    return this.target.query(toPostgresSql(sql), normalizeParams(params));
  }

  async exec(sql: string): Promise<void> {
    await this.target.query(sql);
  }

  async run(sql: string, params?: SqlParam[]): Promise<number> {
    const result = await this.query(sql, params);
    return result.rowCount ?? 0;
  }

  async get<T = Record<string, unknown>>(sql: string, params?: SqlParam[]): Promise<T | undefined> {
    const result = await this.query(sql, params);
    return result.rows[0] as T | undefined;
  }

  async all<T = Record<string, unknown>>(sql: string, params?: SqlParam[]): Promise<T[]> {
    const result = await this.query(sql, params);
    return result.rows as T[];
  }

  async transaction<T>(fn: (tx: Db) => Promise<T>): Promise<T> {
    if (!(this.target instanceof pg.Pool)) {
      throw new Error("Nested transactions are not supported.");
    }
    const client = await this.target.connect();
    try {
      await client.query("BEGIN");
      const out = await fn(new PgDb(client, this.label));
      await client.query("COMMIT");
      return out;
    } catch (error) {
      try {
        await client.query("ROLLBACK");
      } catch {
        // The original error is more useful.
      }
      throw error;
    } finally {
      client.release();
    }
  }

  async close(): Promise<void> {
    if (this.target instanceof pg.Pool) await this.target.end();
  }
}

/** Creates the tables when they do not exist yet and records the schema version. */
export async function migrate(db: Db): Promise<void> {
  for (const statement of SCHEMA_STATEMENTS) {
    await db.exec(statement);
  }
  await db.exec(SCHEMA_META_SQL);
}

function sqliteLabel(file: string): string {
  if (file === ":memory:") return "sqlite:memory";
  const relative = path.relative(process.cwd(), file);
  return `sqlite:${relative && !relative.startsWith("..") ? relative : path.basename(file)}`;
}

/** Opens a SQLite database (file or `:memory:`), runs the schema and returns the handle. */
export async function openSqlite(file: string): Promise<Db> {
  if (file !== ":memory:") mkdirSync(path.dirname(file), { recursive: true });
  const raw = new DatabaseSync(file);
  const db = new SqliteDb(raw, sqliteLabel(file));
  try {
    if (file !== ":memory:") {
      raw.exec("PRAGMA journal_mode = WAL");
    }
    raw.exec("PRAGMA busy_timeout = 5000");
    raw.exec("PRAGMA foreign_keys = ON");
    await migrate(db);
  } catch (error) {
    await db.close();
    throw error;
  }
  return db;
}

/** Opens PostgreSQL from a connection string, runs the schema and returns the handle. */
export async function openPostgres(url: string): Promise<Db> {
  const pool = new pg.Pool({ connectionString: url, max: 5, idleTimeoutMillis: 10_000, connectionTimeoutMillis: 10_000 });
  // An idle client error must not crash the server.
  pool.on("error", () => undefined);
  const db = new PgDb(pool, "postgres");
  try {
    await pool.query("SELECT 1");
    await migrate(db);
  } catch (error) {
    await db.close();
    throw error;
  }
  return db;
}

/**
 * Opens the game database: PostgreSQL when a URL is configured, SQLite
 * otherwise (file path, or `:memory:` for a throwaway database).
 */
export async function openDatabase(options: DatabaseOptions = {}): Promise<Db> {
  const url = (options.url ?? "").trim();
  if (url) {
    if (!/^postgres(ql)?:\/\//i.test(url)) {
      throw new Error("DATABASE_URL must start with postgres:// or postgresql://");
    }
    return openPostgres(url);
  }
  // `:memory:` must stay as-is: path.resolve(":memory:") would create a file with that name.
  const file = !options.path || options.path === ":memory:" ? ":memory:" : path.resolve(options.path);
  return openSqlite(file);
}

/** True when the database file exists and is a readable SQLite file (used by the restore script). */
export function sqliteFileLooksValid(file: string): boolean {
  if (!existsSync(file)) return false;
  try {
    const raw = new DatabaseSync(file, { readOnly: true });
    try {
      const row = raw.prepare("PRAGMA integrity_check").get() as { integrity_check?: string } | undefined;
      return String(row?.integrity_check ?? "").toLowerCase() === "ok";
    } finally {
      raw.close();
    }
  } catch {
    return false;
  }
}
