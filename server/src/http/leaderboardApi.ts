/**
 * Replay rewards: HTTP endpoint for the online weekly best-time list.
 *
 *   GET  /leaderboard/weekly?missionId=<id>&heroId=<id>&key=<profileKey>
 *        -> { ok, weekly: { missionId, heroId, weekId, weekStartMs, weekEndMs, entries, total, you } }
 *   POST /leaderboard/weekly
 *        body { missionId, heroId, seconds, name, profileKey,
 *               stats: { civiliansRescued, containersOpened, downs } }
 *        -> { ok, entry, improved, weekly }
 *
 * The list is the same data the WebSocket `leaderboard.get` request returns.
 * POST lets a solo clear on the same server (the Fly.io deployment serves the
 * game page and this API together) enter the week's list. The server clamps
 * every number and rejects runs that are not a full clear.
 */
import type { IncomingMessage, ServerResponse } from "node:http";
import type { GameData } from "../data/loader.js";
import type { WeeklyBestListEntry, WeeklyBestStore } from "../persistence/WeeklyBestStore.js";
import { evaluateMedals, hasMedalRules } from "../sim/medals.js";

const MAX_BODY_BYTES = 4096;
const MIN_CLEAR_SECONDS = 30;
const MAX_CLEAR_SECONDS = 7200;
const MAX_DOWNS = 99;
const PROFILE_KEY_PATTERN = /^[a-zA-Z0-9_-]{8,64}$/;

interface WeeklyPayload {
  missionId: string;
  heroId: string | null;
  weekId: string;
  weekStartMs: number;
  weekEndMs: number;
  entries: WeeklyBestListEntry[];
  total: number;
  you: { place: number; seconds: number; heroId: string } | null;
}

function sendJson(res: ServerResponse, status: number, body: unknown): void {
  const payload = Buffer.from(JSON.stringify(body), "utf8");
  res.writeHead(status, {
    "Content-Type": "application/json; charset=utf-8",
    "Content-Length": payload.length,
    "Cache-Control": "no-store",
    "X-Content-Type-Options": "nosniff",
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
    "Access-Control-Allow-Headers": "content-type",
  });
  res.end(payload);
}

function bad(res: ServerResponse, status: number, error: string): void {
  sendJson(res, status, { ok: false, error });
}

function cleanMissionId(data: GameData, value: unknown): string | null {
  if (typeof value !== "string" || value.trim() === "") return null;
  const id = value.trim();
  return data.missions.missions.some((m) => m.id === id) ? id : null;
}

function cleanHeroId(data: GameData, value: unknown): string | null | "invalid" {
  if (value === undefined || value === null || value === "") return null;
  if (typeof value !== "string") return "invalid";
  const id = value.trim();
  return data.heroes.heroes.some((h) => h.id === id) ? id : "invalid";
}

function cleanIdentity(value: unknown): string {
  return typeof value === "string" && PROFILE_KEY_PATTERN.test(value) ? value : "";
}

function cleanName(value: unknown): string {
  if (typeof value !== "string") return "";
  return value
    .replace(/[\u0000-\u001f\u007f]/g, " ")
    .replace(/\s+/g, " ")
    .trim()
    .slice(0, 24);
}

function readBody(req: IncomingMessage): Promise<string | null> {
  return new Promise((resolve) => {
    const chunks: Buffer[] = [];
    let size = 0;
    let done = false;
    req.on("data", (chunk: Buffer) => {
      if (done) return;
      size += chunk.length;
      if (size > MAX_BODY_BYTES) {
        done = true;
        resolve(null);
        return;
      }
      chunks.push(chunk);
    });
    req.on("end", () => {
      if (!done) resolve(Buffer.concat(chunks).toString("utf8"));
    });
    req.on("error", () => {
      if (!done) resolve(null);
    });
  });
}

function weeklyPayload(store: WeeklyBestStore, missionId: string, heroId: string | null, identity: string): WeeklyPayload {
  const list = store.list(missionId, { heroId, identity: identity || null });
  return {
    missionId: list.missionId,
    heroId: list.heroId,
    weekId: list.weekId,
    weekStartMs: list.weekStartMs,
    weekEndMs: list.weekEndMs,
    entries: list.entries,
    total: list.total,
    you: list.you,
  };
}

/**
 * Handles `/leaderboard/weekly`. Returns false when the request is for another
 * path so the caller can continue with the static files.
 */
export function handleLeaderboardRequest(
  req: IncomingMessage,
  res: ServerResponse,
  store: WeeklyBestStore,
  data: GameData,
): boolean {
  let url: URL;
  try {
    url = new URL(req.url ?? "/", "http://localhost");
  } catch {
    return false;
  }
  if (url.pathname !== "/leaderboard/weekly") return false;
  const method = req.method ?? "GET";

  if (method === "OPTIONS") {
    res.writeHead(204, {
      "Access-Control-Allow-Origin": "*",
      "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
      "Access-Control-Allow-Headers": "content-type",
      "Content-Length": 0,
    });
    res.end();
    return true;
  }

  if (method === "GET") {
    const missionId = cleanMissionId(data, url.searchParams.get("missionId") ?? data.missions.missions[0]?.id);
    if (!missionId) {
      bad(res, 404, "Unknown mission.");
      return true;
    }
    const heroId = cleanHeroId(data, url.searchParams.get("heroId"));
    if (heroId === "invalid") {
      bad(res, 400, "Unknown hero.");
      return true;
    }
    const identity = cleanIdentity(url.searchParams.get("key"));
    sendJson(res, 200, { ok: true, weekly: weeklyPayload(store, missionId, heroId, identity) });
    return true;
  }

  if (method === "POST") {
    void (async () => {
      const raw = await readBody(req);
      if (raw === null) {
        bad(res, 413, "Request body is too large.");
        return;
      }
      let body: Record<string, unknown>;
      try {
        const parsed: unknown = JSON.parse(raw);
        if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) throw new Error("not an object");
        body = parsed as Record<string, unknown>;
      } catch {
        bad(res, 400, "Expected a JSON object.");
        return;
      }
      const missionId = cleanMissionId(data, body.missionId ?? data.missions.missions[0]?.id);
      const mission = missionId ? data.missions.missions.find((m) => m.id === missionId) : undefined;
      if (!mission) {
        bad(res, 404, "Unknown mission.");
        return;
      }
      if (!hasMedalRules(mission.medals)) {
        bad(res, 400, "This mission has no weekly list rules.");
        return;
      }
      const heroId = cleanHeroId(data, body.heroId);
      if (heroId === null || heroId === "invalid") {
        bad(res, 400, "Unknown hero.");
        return;
      }
      const seconds = typeof body.seconds === "number" && Number.isFinite(body.seconds) ? Math.round(body.seconds * 100) / 100 : NaN;
      if (!Number.isFinite(seconds) || seconds < MIN_CLEAR_SECONDS || seconds > MAX_CLEAR_SECONDS) {
        bad(res, 400, `seconds must be a clear time from ${MIN_CLEAR_SECONDS} to ${MAX_CLEAR_SECONDS}.`);
        return;
      }
      const stats = body.stats && typeof body.stats === "object" ? (body.stats as Record<string, unknown>) : {};
      const numberAt = (value: unknown, min: number, max: number): number => {
        if (typeof value !== "number" || !Number.isFinite(value)) return min;
        return Math.min(max, Math.max(min, Math.floor(value)));
      };
      const requiredCivilians = mission.civilians.length;
      const containerTotal = mission.sections.reduce((sum, s) => sum + s.loot.length, 0);
      const civiliansRescued = numberAt(stats.civiliansRescued, 0, requiredCivilians);
      if (civiliansRescued < requiredCivilians) {
        bad(res, 400, "Only a full clear (all civilians rescued) enters the weekly list.");
        return;
      }
      const containersOpened = numberAt(stats.containersOpened, 0, containerTotal);
      const downs = numberAt(stats.downs, 0, MAX_DOWNS);
      const evaluated = evaluateMedals(mission.medals, { seconds, civiliansRescued, containersOpened, downs });
      if (!evaluated) {
        bad(res, 400, "This mission has no weekly list rules.");
        return;
      }
      const profileKey = cleanIdentity(body.profileKey ?? url.searchParams.get("key"));
      const name = cleanName(body.name) || "HERO";
      const identity = profileKey || `guest:${name.toLowerCase()}`;
      const recorded = store.record({
        missionId: mission.id,
        heroId,
        name,
        identity,
        seconds,
        rank: evaluated.rank,
        score: evaluated.score,
      });
      sendJson(res, 200, {
        ok: true,
        entry: recorded.entry,
        improved: recorded.improved,
        weekly: weeklyPayload(store, mission.id, null, profileKey),
      });
    })();
    return true;
  }

  res.writeHead(405, {
    "Content-Type": "application/json; charset=utf-8",
    "Access-Control-Allow-Origin": "*",
  });
  res.end(JSON.stringify({ ok: false, error: "Use GET or POST /leaderboard/weekly." }));
  return true;
}
