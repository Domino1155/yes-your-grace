/**
 * Database restore from a backup file:
 *
 *   cd server && npm run restore -- var/backups/backup-20261223-180000.json
 *   cd server && npm run restore -- var/backups/backup-20261223-180000.db
 *
 * - `.json` (logical dump, from `npm run backup` or a Postgres backup): every
 *   table is replaced inside one transaction. The server may stay running,
 *   but stop it before restoring so it does not hold old data in memory.
 * - `.db` (SQLite snapshot from the running server): the current database
 *   file is copied aside to `<path>.before-restore-<stamp>` and the snapshot
 *   replaces it. Stop the server first (it keeps the file open).
 *
 * Reads the same settings as the server: DATABASE_URL, DATABASE_PATH (default
 * `var/game.db`), BACKUP_DIR (default `var/backups` for a relative file name).
 */
import { copyFileSync, existsSync, mkdirSync, rmSync } from "node:fs";
import path from "node:path";
import { DatabaseSync } from "node:sqlite";
import { backupStamp, restoreJsonBackup } from "../db/backup.js";
import { openDatabase } from "../db/db.js";
import { SCHEMA_STATEMENTS } from "../db/schema.js";

function checkSnapshotFile(file: string): void {
  const raw = new DatabaseSync(file, { readOnly: true });
  try {
    const integrity = raw.prepare("PRAGMA integrity_check").get() as { integrity_check?: string } | undefined;
    if (String(integrity?.integrity_check ?? "").toLowerCase() !== "ok") throw new Error("Snapshot failed the SQLite integrity check.");
    const names = raw.prepare("SELECT name FROM sqlite_master WHERE type = 'table'").all() as Array<{ name?: string }>;
    const have = new Set(names.map((row) => String(row.name ?? "")));
    const required = ["profiles", "accounts", "sessions", "weekly_bests", "reports"];
    const missing = required.filter((name) => !have.has(name));
    if (missing.length > 0) throw new Error(`Snapshot is missing tables: ${missing.join(", ")}`);
  } finally {
    raw.close();
  }
}

async function run(): Promise<void> {
  const requested = (process.argv[2] || "").trim();
  if (!requested) throw new Error("Pass a backup file: npm run restore -- var/backups/backup-YYYYMMDD-HHMMSS.json");
  const dir = (process.env.BACKUP_DIR || "").trim() || path.join(process.cwd(), "var", "backups");
  const file = path.isAbsolute(requested) ? requested : existsSync(requested) ? path.resolve(requested) : path.resolve(dir, requested);
  if (!existsSync(file)) throw new Error(`Backup file not found: ${file}`);

  const url = (process.env.DATABASE_URL || "").trim();
  const dbPath = path.resolve((process.env.DATABASE_PATH || "").trim() || path.join(process.cwd(), "var", "game.db"));

  if (file.endsWith(".db")) {
    if (url) throw new Error("A .db snapshot can only be restored into the SQLite database (DATABASE_URL is set).");
    checkSnapshotFile(file);
    const stamp = backupStamp(Date.now());
    if (existsSync(dbPath)) {
      const aside = `${dbPath}.before-restore-${stamp}`;
      copyFileSync(dbPath, aside);
      console.log(JSON.stringify({ currentDbCopiedTo: aside }));
    }
    // Stale write-ahead logs of the old database must not be replayed on top of the snapshot.
    for (const suffix of ["-wal", "-shm"]) {
      const side = `${dbPath}${suffix}`;
      if (existsSync(side)) {
        copyFileSync(side, `${side}.before-restore-${stamp}`);
        rmSync(side, { force: true });
      }
    }
    mkdirSync(path.dirname(dbPath), { recursive: true });
    copyFileSync(file, dbPath);
    // Check that the restored database opens and migrate if the snapshot is from an older schema.
    const check = new DatabaseSync(dbPath);
    try {
      for (const statement of SCHEMA_STATEMENTS) check.exec(statement);
      const ok = check.prepare("PRAGMA integrity_check").get() as { integrity_check?: string } | undefined;
      if (String(ok?.integrity_check ?? "").toLowerCase() !== "ok") throw new Error("Restored database failed the SQLite integrity check.");
    } finally {
      check.close();
    }
    console.log(JSON.stringify({ ok: true, restoredFrom: file, database: dbPath, kind: "snapshot" }));
    return;
  }

  const db = await openDatabase({ url, path: dbPath });
  try {
    const counts = await restoreJsonBackup(db, file);
    console.log(JSON.stringify({ ok: true, restoredFrom: file, driver: db.dialect, tables: counts }));
  } finally {
    await db.close();
  }
}

run().catch((error: unknown) => {
  console.error(JSON.stringify({ ok: false, error: error instanceof Error ? error.message : String(error) }));
  process.exit(1);
});
