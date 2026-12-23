/**
 * Manual database backup: writes a logical JSON dump of every table into
 * BACKUP_DIR (default `var/backups`) and keeps the newest BACKUP_KEEP files.
 *
 *   cd server && npm run backup
 *
 * Reads the same database settings as the server: DATABASE_URL (PostgreSQL)
 * or DATABASE_PATH (SQLite, default `var/game.db`). Works while the server is
 * running. Restore with `npm run restore -- <file>`.
 */
import path from "node:path";
import { createJsonBackup } from "../db/backup.js";
import { openDatabase } from "../db/db.js";

async function run(): Promise<void> {
  const url = (process.env.DATABASE_URL || "").trim();
  const dbPath = (process.env.DATABASE_PATH || "").trim() || path.join(process.cwd(), "var", "game.db");
  const dir = (process.env.BACKUP_DIR || "").trim() || path.join(process.cwd(), "var", "backups");
  const keep = Math.max(1, Math.floor(Number(process.env.BACKUP_KEEP || 12) || 12));
  const db = await openDatabase({ url, path: dbPath });
  try {
    const info = await createJsonBackup(db, { dir, keep });
    console.log(JSON.stringify({ ok: true, backup: info.file, bytes: info.bytes, driver: db.dialect, createdAt: new Date(info.createdAt).toISOString() }));
  } finally {
    await db.close();
  }
}

run().catch((error: unknown) => {
  console.error(JSON.stringify({ ok: false, error: error instanceof Error ? error.message : String(error) }));
  process.exit(1);
});
