// Builds the static site payload for the Sites deploy.
// Copies the Godot Web export (client/build/web) to site/public without
// index.wasm, then splits index.wasm into chunks below the 25 MiB per-file
// site limit. site/worker.mjs joins the chunks back into /index.wasm.
// Run after every Web export:  node site/build_site.mjs
import { cp, mkdir, open, readdir, rm, stat, writeFile } from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const WEB = path.join(ROOT, "client", "build", "web");
const OUT = path.join(ROOT, "site", "public");
const CHUNK = 16 * 1024 * 1024;

await rm(OUT, { recursive: true, force: true });
await mkdir(OUT, { recursive: true });
for (const entry of await readdir(WEB)) {
  if (entry === "index.wasm") continue;
  await cp(path.join(WEB, entry), path.join(OUT, entry), { recursive: true });
}
const wasmPath = path.join(WEB, "index.wasm");
const { size } = await stat(wasmPath);
await mkdir(path.join(OUT, "wasm"), { recursive: true });
const src = await open(wasmPath, "r");
let index = 0;
for (let offset = 0; offset < size; offset += CHUNK) {
  const length = Math.min(CHUNK, size - offset);
  const buf = Buffer.alloc(length);
  await src.read(buf, 0, length, offset);
  const name = `index.wasm.${index}`;
  await writeFile(path.join(OUT, "wasm", name), buf);
  console.log(`wasm chunk ${name}: ${length} bytes`);
  index += 1;
}
await src.close();
console.log(`site payload: ${OUT} (wasm split into ${index} chunks)`);
