import { existsSync, readFileSync } from "node:fs";
import http, { type IncomingMessage, type ServerResponse } from "node:http";
import path from "node:path";
import https from "node:https";
import { loadConfig } from "./config.js";
import { handleStaticRequest } from "./http/staticServer.js";
import { handleLeaderboardRequest } from "./http/leaderboardApi.js";
import { createFeedbackHandler } from "./http/feedbackApi.js";
import { createLogger } from "./logger.js";
import { loadGameData } from "./data/loader.js";
import { RoomManager } from "./lobby/RoomManager.js";
import { ProfileStore } from "./persistence/ProfileStore.js";
import { WeeklyBestStore } from "./persistence/WeeklyBestStore.js";
import { FeedbackStore } from "./persistence/FeedbackStore.js";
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

function main(): void {
  const config = loadConfig();
  const logger = createLogger(config.logLevel);
  const gameData = loadGameData();
  // Phase 7: server-validated profiles live in a JSON file (PROFILE_STORE overrides the path).
  const profilesPath = process.env.PROFILE_STORE || path.join(process.cwd(), "var", "profiles.json");
  const profiles = new ProfileStore(gameData, { path: profilesPath });
  if (profiles.error) logger.warn("Profile store load failed", { path: profilesPath, error: profiles.error });
  // Replay rewards: the weekly best-time list lives in a JSON file (WEEKLY_BEST_STORE overrides the path).
  const weeklyBestPath = process.env.WEEKLY_BEST_STORE || path.join(process.cwd(), "var", "weekly_best.json");
  const weeklyBest = new WeeklyBestStore({ path: weeklyBestPath });
  if (weeklyBest.error) logger.warn("Weekly best store load failed", { path: weeklyBestPath, error: weeklyBest.error });
  // Feedback reports: player feedback and automatic error reports live in a JSON file (FEEDBACK_STORE overrides the path).
  // FEEDBACK_KEY (optional) enables GET /reports?key=<key> to read them over HTTP.
  const feedbackPath = process.env.FEEDBACK_STORE || path.join(process.cwd(), "var", "feedback.json");
  const feedback = new FeedbackStore({ path: feedbackPath });
  if (feedback.error) logger.warn("Feedback store load failed", { path: feedbackPath, error: feedback.error });
  const feedbackKey = (process.env.FEEDBACK_KEY || "").trim();
  const handleFeedback = createFeedbackHandler(feedback, { adminKey: feedbackKey });
  const rooms = new RoomManager(gameData, { logger, profiles, weeklyBest });
  rooms.start(10);
  const hub = new ConnectionHub(config, logger, rooms);

  const requestHandler = (req: IncomingMessage, res: ServerResponse): void => {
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
        },
        req.method === "HEAD",
      );
      return;
    }

    // Replay rewards: the online weekly best-time list (GET list, POST solo clear submission).
    if (handleLeaderboardRequest(req, res, weeklyBest, gameData)) return;

    // Player feedback and automatic error reports (POST /feedback, POST /error-report, GET /reports?key=).
    if (handleFeedback(req, res)) return;

    handleStaticRequest(req, res, config.staticDir, logger);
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
    hub.close();
    server.close(() => {
      logger.info("Server stopped cleanly");
      process.exit(0);
    });
    const forceTimer = setTimeout(() => {
      logger.warn("Forced shutdown after timeout");
      server.closeAllConnections();
      process.exit(1);
    }, 3_000);
    forceTimer.unref();
  };

  process.on("SIGINT", () => shutdown("SIGINT"));
  process.on("SIGTERM", () => shutdown("SIGTERM"));
}

try {
  main();
} catch (error) {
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
}
