#!/usr/bin/env node
/**
 * Copies the canonical JSON data from shared/data/ into client/data/.
 * The Web export packs client/data/*.json (see the include_filter in
 * client/export_presets.cfg). Never edit files in client/data/ by hand.
 *
 * Usage (from the repository root):
 *   node tools/sync_client_data.mjs
 */
import { cpSync, existsSync, mkdirSync, readdirSync, rmSync, statSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const sourceDir = path.join(root, "shared", "data");
const targetDir = path.join(root, "client", "data");

if (!existsSync(sourceDir)) {
  console.error(`Missing canonical data directory: ${sourceDir}`);
  process.exit(1);
}

const files = readdirSync(sourceDir)
  .filter((name) => name.endsWith(".json"))
  .sort();

if (files.length === 0) {
  console.error(`No JSON files found in ${sourceDir}`);
  process.exit(1);
}

rmSync(targetDir, { recursive: true, force: true });
mkdirSync(targetDir, { recursive: true });

let totalBytes = 0;
for (const name of files) {
  const from = path.join(sourceDir, name);
  const to = path.join(targetDir, name);
  cpSync(from, to);
  totalBytes += statSync(to).size;
}

console.log(`Synced ${files.length} data files to client/data/ (${totalBytes} bytes): ${files.join(", ")}`);
