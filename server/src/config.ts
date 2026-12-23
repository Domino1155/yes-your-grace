import { existsSync } from "node:fs";
import path from "node:path";
import type { LogLevel } from "./logger.js";

export interface ServerConfig {
  host: string;
  port: number;
  allowedOrigins: ReadonlySet<string>;
  staticDir: string;
  tls: { certFile: string; keyFile: string } | null;
  logLevel: LogLevel;
}

const LOG_LEVELS: readonly LogLevel[] = ["debug", "info", "warn", "error"];

function parsePort(raw: string): number {
  const port = Number(raw);
  if (!Number.isInteger(port) || port < 1 || port > 65535) {
    throw new Error(`PORT must be an integer from 1 to 65535. Received "${raw}".`);
  }
  return port;
}

function parseOrigins(raw: string | undefined): Set<string> {
  const origins = (raw ?? "")
    .split(",")
    .map((value) => value.trim())
    .filter(Boolean);

  if (origins.length === 0) {
    throw new Error(
      "ALLOWED_ORIGINS is required. Set a comma-separated list such as " +
        "ALLOWED_ORIGINS=http://localhost:3000,https://game.example.com",
    );
  }

  const parsed = new Set<string>();
  for (const value of origins) {
    let url: URL;
    try {
      url = new URL(value);
    } catch {
      throw new Error(`ALLOWED_ORIGINS entry "${value}" is not a valid URL origin.`);
    }
    if (url.protocol !== "http:" && url.protocol !== "https:") {
      throw new Error(`ALLOWED_ORIGINS entry "${value}" must use http:// or https://.`);
    }
    if (url.origin !== value) {
      throw new Error(
        `ALLOWED_ORIGINS entry "${value}" must be an exact origin without a path or trailing slash. Use "${url.origin}".`,
      );
    }
    parsed.add(url.origin);
  }
  return parsed;
}

function parseLogLevel(raw: string | undefined): LogLevel {
  const value = (raw ?? "info").toLowerCase();
  if (!(LOG_LEVELS as readonly string[]).includes(value)) {
    throw new Error(`LOG_LEVEL must be one of ${LOG_LEVELS.join(", ")}. Received "${raw}".`);
  }
  return value as LogLevel;
}

export function loadConfig(env: NodeJS.ProcessEnv = process.env): ServerConfig {
  const host = env.HOST?.trim() || "0.0.0.0";
  const port = parsePort(env.PORT?.trim() || "3000");
  const allowedOrigins = parseOrigins(env.ALLOWED_ORIGINS);
  const staticDir = path.resolve(process.cwd(), env.POC_STATIC_DIR?.trim() || "../client/build/web");

  const certFile = env.TLS_CERT_FILE?.trim();
  const keyFile = env.TLS_KEY_FILE?.trim();
  if (Boolean(certFile) !== Boolean(keyFile)) {
    throw new Error("Set both TLS_CERT_FILE and TLS_KEY_FILE, or leave both empty.");
  }

  let tls: ServerConfig["tls"] = null;
  if (certFile && keyFile) {
    const resolvedCert = path.resolve(process.cwd(), certFile);
    const resolvedKey = path.resolve(process.cwd(), keyFile);
    if (!existsSync(resolvedCert) || !existsSync(resolvedKey)) {
      throw new Error(`TLS files not found: ${resolvedCert} / ${resolvedKey}. Run tools/dev-cert.sh first.`);
    }
    tls = { certFile: resolvedCert, keyFile: resolvedKey };
  }

  return {
    host,
    port,
    allowedOrigins,
    staticDir,
    tls,
    logLevel: parseLogLevel(env.LOG_LEVEL),
  };
}
