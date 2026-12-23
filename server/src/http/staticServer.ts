import { createReadStream, existsSync, statSync } from "node:fs";
import type { IncomingMessage, ServerResponse } from "node:http";
import path from "node:path";
import type { Logger } from "../logger.js";

const MIME_TYPES: Record<string, string> = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".mjs": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".wasm": "application/wasm",
  ".pck": "application/octet-stream",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
  ".svg": "image/svg+xml",
  ".ico": "image/x-icon",
  ".webmanifest": "application/manifest+json",
  ".map": "application/json; charset=utf-8",
};

function sendText(res: ServerResponse, status: number, body: string, extraHeaders: Record<string, string> = {}): void {
  const payload = Buffer.from(body, "utf8");
  res.writeHead(status, {
    "Content-Type": "text/plain; charset=utf-8",
    "Content-Length": payload.length,
    "Cache-Control": "no-store",
    "X-Content-Type-Options": "nosniff",
    ...extraHeaders,
  });
  res.end(payload);
}

function resolveRequestPath(staticDir: string, rawUrl: string | undefined): { filePath: string } | { status: number; message: string } {
  let pathname: string;
  try {
    pathname = new URL(rawUrl ?? "/", "http://localhost").pathname;
  } catch {
    return { status: 400, message: "Bad request URL." };
  }

  let decoded: string;
  try {
    decoded = decodeURIComponent(pathname);
  } catch {
    return { status: 400, message: "Bad URL encoding." };
  }

  if (decoded.includes("\0") || decoded.includes("\\")) {
    return { status: 400, message: "Bad request path." };
  }

  const segments = decoded.split("/").filter(Boolean);
  if (segments.some((segment) => segment === ".." || segment === ".")) {
    return { status: 400, message: "Bad request path." };
  }

  let relative: string;
  if (segments.length === 0) {
    relative = "index.html";
  } else {
    relative = segments.join("/");
    if (decoded.endsWith("/")) relative = path.posix.join(relative, "index.html");
  }

  const root = path.resolve(staticDir);
  const filePath = path.resolve(root, relative);
  if (filePath !== root && !filePath.startsWith(`${root}${path.sep}`)) {
    return { status: 400, message: "Bad request path." };
  }

  return { filePath };
}

/**
 * Serves the exported Godot build for the Phase 0 proof of concept.
 * Production traffic will normally be served by a reverse proxy or CDN.
 */
export function handleStaticRequest(
  req: IncomingMessage,
  res: ServerResponse,
  staticDir: string,
  logger: Logger,
): void {
  if (req.method !== "GET" && req.method !== "HEAD") {
    sendText(res, 405, "Method Not Allowed", { Allow: "GET, HEAD" });
    return;
  }

  if (!existsSync(staticDir)) {
    sendText(res, 503, "Web export not built. Run the Godot Web export first.");
    return;
  }

  const resolved = resolveRequestPath(staticDir, req.url);
  if ("status" in resolved) {
    sendText(res, resolved.status, resolved.message);
    return;
  }

  let filePath = resolved.filePath;
  let stats;
  try {
    stats = statSync(filePath);
    if (stats.isDirectory()) {
      filePath = path.join(filePath, "index.html");
      stats = statSync(filePath);
    }
  } catch {
    const isRootIndex = filePath === path.join(path.resolve(staticDir), "index.html");
    if (isRootIndex) {
      sendText(
        res,
        503,
        "Web export not built. From client/, run: godot --headless --path . --export-release \"Web\" build/web/index.html",
      );
    } else {
      sendText(res, 404, "Not Found");
    }
    return;
  }

  if (!stats.isFile()) {
    sendText(res, 404, "Not Found");
    return;
  }

  const extension = path.extname(filePath).toLowerCase();
  const contentType = MIME_TYPES[extension] ?? "application/octet-stream";

  res.writeHead(200, {
    "Content-Type": contentType,
    "Content-Length": stats.size,
    "Cache-Control": "no-cache",
    "X-Content-Type-Options": "nosniff",
  });

  if (req.method === "HEAD") {
    res.end();
    return;
  }

  const stream = createReadStream(filePath);
  stream.on("error", (error) => {
    logger.error("Static file stream failed", { file: path.basename(filePath), error: error.message });
    res.destroy(error);
  });
  stream.pipe(res);
}
