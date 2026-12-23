/**
 * Database backups and restore (2026-12-23).
 *
 * Two backup formats, one restore command:
 *   - `backup-<UTC stamp>.json`: a logical dump of every table (rows as
 *     arrays in schema column order). Works for SQLite and PostgreSQL and
 *     restores into either engine. `npm run backup` writes one of these.
 *   - `backup-<UTC stamp>.db`: a consistent SQLite snapshot made with
 *     `VACUUM INTO` (hosted Postgres relies on its provider's automatic
 *     backups instead). The server's BackupService writes these on a timer
 *     into BACKUP_DIR and keeps the newest BACKUP_KEEP files.
 *
 * Restore:
 *   - JSON dumps are imported inside one transaction (all rows or none).
 *   - `.db` snapshots replace the SQLite file; run `npm run restore` with the
 *     server stopped for that case.
 */
import { mkdirSync, readdirSync, readFileSync, renameSync, rmSync, statSync, writeFileSync } from "node:fs";
import path from "node:path";
import type { Logger } from "../logger.js";
import type { Db, SqlParam } from "./db.js";
import { TABLES } from "./schema.js";

const DUMP_FORMAT = "yyg-db-backup";
const DUMP_VERSION = 1;
const JSON_PREFIX = "backup-";
const JSON_SUFFIX = ".json";
const SNAPSHOT_SUFFIX = ".db";

export interface DbDump {
  format: typeof DUMP_FORMAT;
  version: number;
  createdAt: number;
  driver: string;
  tables: Record<string, Array<Array<string | number | null>>>;
}

export interface BackupInfo {
  file: string;
  kind: "json" | "snapshot";
  bytes: number;
  createdAt: number;
}

export interface BackupFileInfo {
  name: string;
  kind: "json" | "snapshot";
  bytes: number;
  modifiedAt: number;
}

/** UTC stamp for backup file names: 20261223-180000. */
export function backupStamp(nowMs: number): string {
  const d = new Date(nowMs);
  const pad = (n: number): string => String(n).padStart(2, "0");
  return `${d.getUTCFullYear()}${pad(d.getUTCMonth() + 1)}${pad(d.getUTCDate())}-${pad(d.getUTCHours())}${pad(d.getUTCMinutes())}${pad(d.getUTCSeconds())}`;
}

function numericCell(spec: { numeric: readonly string[] }, column: string, value: unknown): string | number | null {
  if (value === null || value === undefined) return null;
  if (typeof value === "number") return Number.isFinite(value) ? value : null;
  if (typeof value === "string") {
    if (spec.numeric.includes(column)) {
      const n = Number(value);
      return Number.isFinite(n) ? n : 0;
    }
    return value;
  }
  if (typeof value === "bigint") return Number(value);
  return String(value);
}

/** Reads every table into one plain JSON-serializable dump. */
export async function exportDatabase(db: Db, nowMs: number = Date.now()): Promise<DbDump> {
  const tables: DbDump["tables"] = {};
  for (const spec of TABLES) {
    const rows = await db.all<Record<string, unknown>>(`SELECT * FROM ${spec.name}`);
    tables[spec.name] = rows.map((row) => spec.columns.map((column) => numericCell(spec, column, row[column])));
  }
  return { format: DUMP_FORMAT, version: DUMP_VERSION, createdAt: nowMs, driver: db.dialect, tables };
}

/** Checks an untrusted backup object; returns a clean dump or null when it is not a valid backup. */
export function validateDump(raw: unknown): DbDump | null {
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) return null;
  const source = raw as Record<string, unknown>;
  if (source.format !== DUMP_FORMAT || source.version !== DUMP_VERSION) return null;
  if (!source.tables || typeof source.tables !== "object" || Array.isArray(source.tables)) return null;
  const sourceTables = source.tables as Record<string, unknown>;
  const tables: DbDump["tables"] = {};
  for (const spec of TABLES) {
    const value = sourceTables[spec.name];
    if (value === undefined) {
      tables[spec.name] = [];
      continue;
    }
    if (!Array.isArray(value)) return null;
    const rows: Array<Array<string | number | null>> = [];
    for (const rawRow of value) {
      if (!Array.isArray(rawRow) || rawRow.length !== spec.columns.length) return null;
      const row: Array<string | number | null> = [];
      for (let i = 0; i < rawRow.length; i += 1) {
        const cell = rawRow[i] as unknown;
        const column = spec.columns[i] ?? "";
        if (cell === null || typeof cell === "number" || typeof cell === "string") {
          row.push(typeof cell === "number" && !Number.isFinite(cell) ? 0 : cell);
        } else {
          return null;
        }
        if (spec.numeric.includes(column) && typeof cell === "string") {
          const n = Number(cell);
          if (!Number.isFinite(n)) return null;
        }
      }
      rows.push(row);
    }
    tables[spec.name] = rows;
  }
  return {
    format: DUMP_FORMAT,
    version: DUMP_VERSION,
    createdAt: typeof source.createdAt === "number" && Number.isFinite(source.createdAt) ? source.createdAt : 0,
    driver: typeof source.driver === "string" ? source.driver : "",
    tables,
  };
}

/** Replaces every table's rows with the dump inside one transaction. Returns row counts per table. */
export async function importDatabase(db: Db, dump: DbDump): Promise<Record<string, number>> {
  return db.transaction(async (tx) => {
    for (const spec of [...TABLES].reverse()) {
      await tx.run(`DELETE FROM ${spec.name}`);
    }
    const counts: Record<string, number> = {};
    for (const spec of TABLES) {
      const rows = dump.tables[spec.name] ?? [];
      const columns = spec.columns.map((column) => (spec.numeric.includes(column) ? `CAST(? AS ${db.dialect === "postgres" ? "BIGINT" : "INTEGER"})` : "?"));
      if (spec.name === "weekly_bests") {
        // seconds is DOUBLE PRECISION and must not be cast to an integer type.
        const index = spec.columns.indexOf("seconds");
        if (index >= 0) columns[index] = "?";
      }
      const sql = `INSERT INTO ${spec.name} (${spec.columns.join(", ")}) VALUES (${columns.join(", ")})`;
      for (const row of rows) {
        await tx.run(sql, row as SqlParam[]);
      }
      counts[spec.name] = rows.length;
    }
    return counts;
  });
}

/** Lists the backup files in `dir`, newest first. Missing folder: empty list. */
export function listBackups(dir: string): BackupFileInfo[] {
  let names: string[] = [];
  try {
    names = readdirSync(dir);
  } catch {
    return [];
  }
  const out: BackupFileInfo[] = [];
  for (const name of names) {
    const kind = name.startsWith(JSON_PREFIX) && name.endsWith(JSON_SUFFIX) ? "json" : name.startsWith(JSON_PREFIX) && name.endsWith(SNAPSHOT_SUFFIX) ? "snapshot" : null;
    if (!kind) continue;
    try {
      const stat = statSync(path.join(dir, name));
      out.push({ name, kind, bytes: stat.size, modifiedAt: Math.round(stat.mtimeMs) });
    } catch {
      // File vanished between list and stat.
    }
  }
  return out.sort((a, b) => (a.name < b.name ? 1 : a.name > b.name ? -1 : 0));
}

function pruneBackups(dir: string, keep: number, suffix: string): void {
  const files = listBackups(dir).filter((f) => f.name.endsWith(suffix));
  for (const file of files.slice(Math.max(1, keep))) {
    try {
      rmSync(path.join(dir, file.name), { force: true });
    } catch {
      // A leftover old backup is harmless.
    }
  }
}

function uniquePath(dir: string, base: string, suffix: string): string {
  let candidate = path.join(dir, `${base}${suffix}`);
  let n = 1;
  while (listBackups(dir).some((f) => path.join(dir, f.name) === candidate)) {
    n += 1;
    candidate = path.join(dir, `${base}-${n}${suffix}`);
  }
  return candidate;
}

export interface BackupOptions {
  dir: string;
  now?: () => number;
  /** How many backup files of this kind to keep (default 12). */
  keep?: number;
}

/** Writes a logical JSON dump into `dir` and prunes old JSON dumps. */
export async function createJsonBackup(db: Db, options: BackupOptions): Promise<BackupInfo> {
  const now = options.now ?? (() => Date.now());
  const dir = path.resolve(options.dir);
  mkdirSync(dir, { recursive: true });
  const createdAt = now();
  const dump = await exportDatabase(db, createdAt);
  const file = uniquePath(dir, `${JSON_PREFIX}${backupStamp(createdAt)}`, JSON_SUFFIX);
  const tmp = `${file}.tmp`;
  writeFileSync(tmp, JSON.stringify(dump), "utf8");
  renameSync(tmp, file);
  pruneBackups(dir, Math.max(1, Math.floor(options.keep ?? 12)), JSON_SUFFIX);
  const bytes = statSync(file).size;
  return { file, kind: "json", bytes, createdAt };
}

/**
 * Writes a consistent SQLite snapshot into `dir` with `VACUUM INTO` and prunes
 * old snapshots. Only for SQLite databases that live in a file.
 */
export async function createSqliteSnapshot(db: Db, sqlitePath: string, options: BackupOptions): Promise<BackupInfo> {
  if (db.dialect !== "sqlite") throw new Error("SQLite snapshots need a SQLite database.");
  const now = options.now ?? (() => Date.now());
  const dir = path.resolve(options.dir);
  mkdirSync(dir, { recursive: true });
  const createdAt = now();
  const file = uniquePath(dir, `${JSON_PREFIX}${backupStamp(createdAt)}`, SNAPSHOT_SUFFIX);
  const escaped = file.replace(/'/g, "''");
  await db.exec(`VACUUM INTO '${escaped}'`);
  pruneBackups(dir, Math.max(1, Math.floor(options.keep ?? 12)), SNAPSHOT_SUFFIX);
  const bytes = statSync(file).size;
  return { file, kind: "snapshot", bytes, createdAt };
}

/** Reads a JSON backup file and checks its shape. Throws a clear error when it is not a valid backup. */
export function readJsonBackup(file: string): DbDump {
  let parsed: unknown;
  try {
    parsed = JSON.parse(readFileSync(file, "utf8"));
  } catch (error) {
    throw new Error(`Backup file is not readable JSON: ${(error as Error).message}`);
  }
  const dump = validateDump(parsed);
  if (!dump) throw new Error("Backup file is not a valid game database backup.");
  return dump;
}

/** Restores a JSON backup into the open database. Returns row counts per table. */
export async function restoreJsonBackup(db: Db, file: string): Promise<Record<string, number>> {
  const dump = readJsonBackup(file);
  return importDatabase(db, dump);
}

export interface BackupServiceOptions {
  db: Db;
  /** Folder for backup files. Empty string disables the service. */
  dir: string;
  /** SQLite file path: when set, SQLite backups are `VACUUM INTO` snapshots instead of JSON dumps. */
  sqlitePath?: string | null;
  /** Minutes between automatic backups (default 60). */
  intervalMinutes?: number;
  /** Backup files kept (default 12). */
  keep?: number;
  now?: () => number;
  logger?: Logger;
}

export interface BackupStatus {
  enabled: boolean;
  kind: "json" | "snapshot" | "off";
  dir: string;
  intervalMinutes: number;
  keep: number;
  count: number;
  lastAt: number;
  lastFile: string;
  lastError: string;
}

/** Timer-driven automatic backups while the server runs. */
export class BackupService {
  private readonly db: Db;
  private readonly dir: string;
  private readonly sqlitePath: string | null;
  private readonly intervalMs: number;
  private readonly keep: number;
  private readonly now: () => number;
  private readonly logger: Logger | null;
  private timer: NodeJS.Timeout | null = null;
  private count = 0;
  private lastAt = 0;
  private lastFile = "";
  private lastError = "";
  private running = false;

  constructor(options: BackupServiceOptions) {
    this.db = options.db;
    this.dir = (options.dir ?? "").trim();
    this.sqlitePath = options.sqlitePath && options.sqlitePath !== ":memory:" ? options.sqlitePath : null;
    this.intervalMs = Math.max(1, Math.floor(options.intervalMinutes ?? 60)) * 60_000;
    this.keep = Math.max(1, Math.floor(options.keep ?? 12));
    this.now = options.now ?? (() => Date.now());
    this.logger = options.logger ?? null;
    this.count = this.dir ? listBackups(this.dir).length : 0;
  }

  get enabled(): boolean {
    return this.dir !== "";
  }

  get kind(): "json" | "snapshot" | "off" {
    if (!this.enabled) return "off";
    return this.db.dialect === "sqlite" && this.sqlitePath ? "snapshot" : "json";
  }

  /** Starts the timer (first backup after one interval). Safe to call twice. */
  start(): void {
    if (!this.enabled || this.timer) return;
    this.timer = setInterval(() => {
      void this.runNow("schedule");
    }, this.intervalMs);
    this.timer.unref?.();
  }

  stop(): void {
    if (this.timer) clearInterval(this.timer);
    this.timer = null;
  }

  /** Writes one backup now (skips when the service is disabled or one is already running). */
  async runNow(reason = "manual"): Promise<BackupInfo | null> {
    if (!this.enabled || this.running) return null;
    this.running = true;
    try {
      const options = { dir: this.dir, now: this.now, keep: this.keep };
      const info = this.kind === "snapshot" && this.sqlitePath ? await createSqliteSnapshot(this.db, this.sqlitePath, options) : await createJsonBackup(this.db, options);
      this.lastAt = info.createdAt;
      this.lastFile = path.basename(info.file);
      this.lastError = "";
      this.count = listBackups(this.dir).length;
      this.logger?.info("Database backup written", { reason, kind: info.kind, file: this.lastFile, bytes: info.bytes });
      return info;
    } catch (error) {
      this.lastError = (error as Error).message;
      this.logger?.warn("Database backup failed", { reason, error: this.lastError });
      return null;
    } finally {
      this.running = false;
    }
  }

  status(): BackupStatus {
    return {
      enabled: this.enabled,
      kind: this.kind,
      dir: this.enabled ? this.dir : "",
      intervalMinutes: Math.round(this.intervalMs / 60_000),
      keep: this.keep,
      count: this.enabled ? listBackups(this.dir).length : 0,
      lastAt: this.lastAt,
      lastFile: this.lastFile,
      lastError: this.lastError,
    };
  }
}
