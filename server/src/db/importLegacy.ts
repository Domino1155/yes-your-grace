/**
 * One-time import of the old JSON file stores into the database (2026-12-23).
 *
 * Before the database the server kept three JSON files next to each other
 * (`PROFILE_STORE`, `WEEKLY_BEST_STORE`, `FEEDBACK_STORE`; defaults in
 * `server/var/`). On startup each table that is still empty is filled from
 * its file when that file exists, and the file is renamed to `<name>.migrated`
 * (kept as a backup, never deleted). Tables that already hold rows are left
 * alone, and a broken file is reported and skipped.
 */
import { existsSync, readFileSync, renameSync } from "node:fs";
import type { Logger } from "../logger.js";
import type { GameData } from "../data/loader.js";
import { normalizeFeedbackEntry } from "../persistence/FeedbackStore.js";
import { insertProfileRow, normalizeProfile, sanitizeProfileKey } from "../persistence/ProfileStore.js";
import { isoWeekWindow } from "../persistence/WeeklyBestStore.js";
import type { Db } from "./db.js";

export interface LegacyPaths {
  profilesPath?: string | null;
  weeklyBestPath?: string | null;
  feedbackPath?: string | null;
}

export interface LegacyImportSummary {
  profiles: number;
  weekly: number;
  reports: number;
  files: string[];
  errors: string[];
}

function readJson(file: string): unknown {
  try {
    return JSON.parse(readFileSync(file, "utf8"));
  } catch {
    return null;
  }
}

function cleanText(value: unknown, maxLength: number): string {
  if (typeof value !== "string") return "";
  return value
    .replace(/[\u0000-\u001f\u007f]/g, " ")
    .replace(/\s+/g, " ")
    .trim()
    .slice(0, maxLength);
}

function finiteAtLeast(value: unknown, fallback: number): number {
  return typeof value === "number" && Number.isFinite(value) ? Math.max(0, value) : Math.max(0, fallback);
}

async function tableCount(db: Db, table: string): Promise<number> {
  const row = await db.get<{ n: number | string }>(`SELECT COUNT(*) AS n FROM ${table}`);
  return Number(row?.n ?? 0);
}

function markImported(file: string): void {
  try {
    renameSync(file, `${file}.migrated`);
  } catch {
    // The data is in the database; a leftover file is harmless.
  }
}

/** Imports the old JSON files into empty tables. Returns what was imported. */
export async function importLegacyJson(db: Db, data: GameData, paths: LegacyPaths, nowMs: number = Date.now(), logger: Logger | null = null): Promise<LegacyImportSummary> {
  const summary: LegacyImportSummary = { profiles: 0, weekly: 0, reports: 0, files: [], errors: [] };

  // --- profiles.json -------------------------------------------------------
  const profilesPath = paths.profilesPath ?? "";
  if (profilesPath && existsSync(profilesPath) && (await tableCount(db, "profiles")) === 0) {
    const parsed = readJson(profilesPath);
    const list = parsed && typeof parsed === "object" ? (parsed as Record<string, unknown>).profiles : null;
    if (list && typeof list === "object" && !Array.isArray(list)) {
      let imported = 0;
      await db.transaction(async (tx) => {
        for (const [key, value] of Object.entries(list as Record<string, unknown>)) {
          const cleanKey = sanitizeProfileKey(key);
          if (!cleanKey || !value || typeof value !== "object") continue;
          const raw = value as Record<string, unknown>;
          const profile = normalizeProfile(raw, data, typeof raw.updatedAt === "number" && Number.isFinite(raw.updatedAt) ? Math.trunc(raw.updatedAt) : nowMs);
          await insertProfileRow(tx, cleanKey, profile);
          imported += 1;
        }
      });
      if (imported > 0) {
        summary.profiles = imported;
        summary.files.push(profilesPath);
        markImported(profilesPath);
        logger?.info("Imported legacy profiles JSON into the database", { file: profilesPath, profiles: imported });
      }
    } else {
      summary.errors.push(`profiles file is not readable: ${profilesPath}`);
    }
  }

  // --- weekly_best.json ----------------------------------------------------
  const weeklyPath = paths.weeklyBestPath ?? "";
  if (weeklyPath && existsSync(weeklyPath) && (await tableCount(db, "weekly_bests")) === 0) {
    const parsed = readJson(weeklyPath);
    const weeks = parsed && typeof parsed === "object" ? (parsed as Record<string, unknown>).weeks : null;
    if (weeks && typeof weeks === "object" && !Array.isArray(weeks)) {
      const currentWeek = isoWeekWindow(nowMs).weekId;
      const rows: Array<Array<string | number | null>> = [];
      for (const [weekId, rawEntries] of Object.entries(weeks as Record<string, unknown>)) {
        if (weekId !== currentWeek || !Array.isArray(rawEntries)) continue;
        for (const raw of rawEntries) {
          if (!raw || typeof raw !== "object") continue;
          const e = raw as Record<string, unknown>;
          const missionId = cleanText(e.missionId, 64);
          const heroId = cleanText(e.heroId, 64);
          const identity = cleanText(e.identity, 64).replace(/[^a-zA-Z0-9_:-]/g, "") || "guest";
          if (!missionId || !heroId) continue;
          const name = cleanText(e.name, 24) || "HERO";
          const rankText = typeof e.rank === "string" ? e.rank.trim().toUpperCase() : "";
          const rank = /^[A-Z][A-Z0-9_-]{0,7}$/.test(rankText) ? rankText : "D";
          const seconds = Math.round(finiteAtLeast(e.seconds, 0) * 100) / 100;
          const at = Math.round(finiteAtLeast(e.at, 0));
          const score = Math.max(0, Math.floor(finiteAtLeast(e.score, 0)));
          rows.push([currentWeek, missionId, heroId, identity, name, seconds, at, rank, score]);
        }
      }
      if (rows.length > 0) {
        await db.transaction(async (tx) => {
          for (const row of rows) {
            await tx.run(
              "INSERT INTO weekly_bests (week_id, mission_id, hero_id, identity, name, seconds, at, rank, score) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?) " +
                "ON CONFLICT(week_id, mission_id, hero_id, identity) DO UPDATE SET name = excluded.name, seconds = excluded.seconds, at = excluded.at, rank = excluded.rank, score = excluded.score",
              row,
            );
          }
        });
        summary.weekly = rows.length;
      }
      if (rows.length > 0 || Object.keys(weeks).length > 0) {
        summary.files.push(weeklyPath);
        markImported(weeklyPath);
        logger?.info("Imported legacy weekly best JSON into the database", { file: weeklyPath, entries: rows.length });
      }
    } else {
      summary.errors.push(`weekly best file is not readable: ${weeklyPath}`);
    }
  }

  // --- feedback.json -------------------------------------------------------
  const feedbackPath = paths.feedbackPath ?? "";
  if (feedbackPath && existsSync(feedbackPath) && (await tableCount(db, "reports")) === 0) {
    const parsed = readJson(feedbackPath);
    const list = parsed && typeof parsed === "object" ? (parsed as Record<string, unknown>).entries : null;
    if (Array.isArray(list)) {
      let seq = 0;
      let imported = 0;
      await db.transaction(async (tx) => {
        for (const raw of list) {
          const entry = normalizeFeedbackEntry(raw);
          if (!entry) continue;
          seq += 1;
          await tx.run(
            "INSERT INTO reports (id, seq, at, kind, category, message, contact, stack, context, profile_key) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT(id) DO NOTHING",
            [entry.id, seq, entry.at, entry.kind, entry.category, entry.message, entry.contact, entry.stack, JSON.stringify(entry.context), ""],
          );
          imported += 1;
        }
      });
      if (imported > 0) {
        summary.reports = imported;
        summary.files.push(feedbackPath);
        markImported(feedbackPath);
        logger?.info("Imported legacy feedback JSON into the database", { file: feedbackPath, reports: imported });
      }
    } else {
      summary.errors.push(`feedback file is not readable: ${feedbackPath}`);
    }
  }

  for (const error of summary.errors) logger?.warn("Legacy JSON import skipped a file", { error });
  return summary;
}
