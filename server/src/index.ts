import { existsSync, readFileSync } from "node:fs";
import http, { type IncomingMessage, type ServerResponse } from "node:http";
import path from "node:path";
import https from "node:https";
import { loadConfig } from "./config.js";
import { handleStaticRequest } from "./http/staticServer.js";
import { handleLeaderboardRequest } from "./http/leaderboardApi.js";
import { createFeedbackHandler } from "./http/feedbackApi.js";
import { createAccountHandler } from "./http/accountApi.js";
import { createLogger } from "./logger.js";
import { loadGameData } from "./data/loader.js";
import { RoomManager } from "./lobby/RoomManager.js";
import { ProfileStore } from "./persistence/ProfileStore.js";
import { WeeklyBestStore } from "./persistence/WeeklyBestStore.js";
import { FeedbackStore } from "./persistence/FeedbackStore.js";
import { AccountStore } from "./persistence/AccountStore.js";
import { BackupService } from "./db/backup.js";
import { openDatabase } from "./db/db.js";
import { importLegacyJson } from "./db/importLegacy.js";
import { ConnectionHub } from "./net/ConnectionHub.js";
import { PROTOCOL_PATH, PROTOCOL_VERSION, WS_SUBPROTOCOL } from "../../shared/protocol/v1.js";
import { PROTOCOL_VERSION_V2, WS_SUBPROTOCOL_V2 } from "../../shared/protocol/v2.js";

function sendJson(res: ServerResponse, status: number, body: unknown, headOnly = false): void {
  const payload = Buffer.from(JSON.stringify(body), "utf8");
  res.writeHead(status, {
    "Content-Type": "application/json; charset=utf-8",
    "Content-Length": payload.length,
    "Cache-Control": "no-store",
    "X-Content-Type-Options": "nosniff",
  });
  res.end(headOnly ? undefined : payload);
}

function positiveNumberEnv(env: NodeJS.ProcessEnv, name: string, fallback: number): number {
  const raw = env[name];
  if (raw === undefined || raw.trim() === "") return fallback;
  const value = Number(raw);
  return Number.isFinite(value) && value > 0 ? value : fallback;
}

async function main(): Promise<void> {
  const config = loadConfig();
  const logger = createLogger(config.logLevel);
  const gameData = loadGameData();

  // 2026-12-23: one database for accounts, profiles (online + cloud saves), weekly bests and reports.
  // DATABASE_URL selects PostgreSQL (managed database with automatic backups);
  // without it the server uses a SQLite file at DATABASE_PATH (default var/game.db).
  const databaseUrl = (process.env.DATABASE_URL || "").trim();
  const databasePath = (process.env.DATABASE_PATH || "").trim() || path.join(process.cwd(), "var", "game.db");
  const db = await openDatabase({ url: databaseUrl, path: databasePath });
  const sqlitePath = db.dialect === "sqlite" ? databasePath : null;

  // Old JSON stores (Phase 7/12/13) are imported once into empty tables and kept as *.migrated files.
  const legacy = await importLegacyJson(
    db,
    gameData,
    {
      profilesPath: process.env.PROFILE_STORE || path.join(process.cwd(), "var", "profiles.json"),
      weeklyBestPath: process.env.WEEKLY_BEST_STORE || path.join(process.cwd(), "var", "weekly_best.json"),
      feedbackPath: process.env.FEEDBACK_STORE || path.join(process.cwd(), "var", "feedback.json"),
    },
    Date.now(),
    logger,
  );

  const profiles = new ProfileStore(gameData, { db });
  await profiles.init();
  if (profiles.error) logger.warn("Profile store load failed", { error: profiles.error });
  const weeklyBest = new WeeklyBestStore({ db });
  await weeklyBest.init();
  if (weeklyBest.error) logger.warn("Weekly best store load failed", { error: weeklyBest.error });
  const feedback = new FeedbackStore({ db });
  await feedback.init();
  if (feedback.error) logger.warn("Feedback store load failed", { error: feedback.error });
  const accounts = new AccountStore(db);
  const feedbackKey = (process.env.FEEDBACK_KEY || "").trim();
  const handleFeedback = createFeedbackHandler(feedback, { adminKey: feedbackKey });
  const handleAccount = createAccountHandler(accounts, profiles, { logger });
  const rooms = new RoomManager(gameData, { logger, profiles, weeklyBest });
  rooms.start(10);
  const hub = new ConnectionHub(config, logger, rooms);

  // Automatic database backups: SQLite snapshots (VACUUM INTO) or JSON dumps when the
  // database is PostgreSQL. BACKUP_DIR empty turns the timer off; BACKUP_KEEP sets the file count.
  const backupDir = process.env.BACKUP_DIR !== undefined ? process.env.BACKUP_DIR.trim() || "" : path.join(process.cwd(), "var", "backups");
  const backups = new BackupService({
    db,
    dir: backupDir,
    sqlitePath,
    intervalMinutes: positiveNumberEnv(process.env, "BACKUP_INTERVAL_MINUTES", 60),
    keep: positiveNumberEnv(process.env, "BACKUP_KEEP", 12),
    logger,
  });
  backups.start();

  const handleRequest = async (req: IncomingMessage, res: ServerResponse): Promise<void> => {
    try {
      let pathname = "";
      try {
        pathname = new URL(req.url ?? "/", "http://localhost").pathname;
      } catch {
        // Static handler returns the 400 response.
      }

      if (pathname === "/healthz") {
        if (req.method !== "GET" && req.method !== "HEAD") {
          sendJson(res, 405, { ok: false, error: "Use GET /healthz" });
          return;
        }
        sendJson(
          res,
          200,
          {
            ok: true,
            service: "realmbreakers-server",
            phase: "phase-5-multiplayer",
            protocolVersion: PROTOCOL_VERSION,
            wsSubprotocol: WS_SUBPROTOCOL,
            protocolVersionV2: PROTOCOL_VERSION_V2,
            wsSubprotocolV2: WS_SUBPROTOCOL_V2,
            wsPath: PROTOCOL_PATH,
            serverTime: Date.now(),
            uptimeSeconds: hub.uptimeSeconds(),
            connections: hub.stats(),
            multiplayer: rooms.stats(),
            reports: { stored: feedback.count, readEnabled: feedbackKey !== "" },
            database: {
              driver: db.dialect,
              name: db.label,
              accounts: await accounts.count(),
              profiles: profiles.size,
              weeklyEntries: weeklyBest.currentCount,
              reports: feedback.count,
              legacyImported: legacy.profiles + legacy.weekly + legacy.reports,
            },
            backups: backups.status(),
          },
          req.method === "HEAD",
        );
        return;
      }

      // Replay rewards: the online weekly best-time list (GET list, POST solo clear submission).
      if (handleLeaderboardRequest(req, res, weeklyBest, gameData)) return;

      // Player feedback and automatic error reports (POST /feedback, POST /error-report, GET /reports?key=).
      if (handleFeedback(req, res)) return;

      // Accounts and cloud saves (POST /auth/register, /auth/login, /auth/logout, GET /auth/me, POST /profile/sync).
      if (handleAccount(req, res)) return;

      handleStaticRequest(req, res, config.staticDir, logger);
    } catch (error) {
      logger.error("Request failed", { url: req.url ?? "", error: error instanceof Error ? error.message : String(error) });
      if (!res.headersSent) sendJson(res, 500, { ok: false, error: "server_error" });
      else res.end();
    }
  };

  const requestHandler = (req: IncomingMessage, res: ServerResponse): void => {
    void handleRequest(req, res);
  };

  const server = config.tls
    ? https.createServer(
        {
          cert: readFileSync(config.tls.certFile),
          key: readFileSync(config.tls.keyFile),
          minVersion: "TLSv1.2",
        },
        requestHandler,
      )
    : http.createServer(requestHandler);

  hub.attach(server);

  server.on("error", (error) => {
    logger.error("HTTP server error", { error: error.message });
    process.exitCode = 1;
  });

  const accountCount = await accounts.count();
  server.listen(config.port, config.host, () => {
    const scheme = config.tls ? "https" : "http";
    const wsScheme = config.tls ? "wss" : "ws";
    logger.info("Server listening", {
      address: `${scheme}://${config.host}:${config.port}`,
      websocket: `${wsScheme}://<public-host>:${config.port}/ws`,
      subprotocol: WS_SUBPROTOCOL,
      protocolVersion: PROTOCOL_VERSION,
      staticDir: config.staticDir,
      webExportPresent: existsSync(config.staticDir),
      tlsTerminatedInNode: Boolean(config.tls),
      allowedOrigins: [...config.allowedOrigins],
      database: { driver: db.dialect, name: db.label, accounts: accountCount, profiles: profiles.size },
      backups: backups.status(),
    });
    if (!existsSync(config.staticDir)) {
      logger.warn("Static web export is missing. The proof page will return 503 until the Godot build exists.", {
        staticDir: config.staticDir,
      });
    }
  });

  let shuttingDown = false;
  const shutdown = (signal: string): void => {
    if (shuttingDown) return;
    shuttingDown = true;
    logger.info("Shutting down", { signal });
    rooms.stop();
    backups.stop();
    hub.close();
    const forceTimer = setTimeout(() => {
      logger.warn("Forced shutdown after timeout");
      server.closeAllConnections();
      process.exit(1);
    }, 3_000);
    forceTimer.unref();
    server.close(() => {
      void (async () => {
        try {
          await Promise.all([profiles.flush(), weeklyBest.flush(), feedback.flush()]);
          await db.close();
        } catch (error) {
          logger.warn("Shutdown flush failed", { error: error instanceof Error ? error.message : String(error) });
        }
        logger.info("Server stopped cleanly");
        process.exit(0);
      })();
    });
  };

  process.on("SIGINT", () => shutdown("SIGINT"));
  process.on("SIGTERM", () => shutdown("SIGTERM"));
}

main().catch((error: unknown) => {
  console.error(
    JSON.stringify({
      time: new Date().toISOString(),
      level: "error",
      service: "realmbreakers-server",
      message: "Server failed to start",
      error: error instanceof Error ? error.message : String(error),
    }),
  );
  process.exit(1);
});
