// Builds the static site payload for the Sites deploy.
// Copies the Godot Web export (client/build/web) to site/public without
// index.wasm and index.pck, then splits both into chunks below the 25 MiB
// per-file site limit. site/worker.mjs joins the chunks back into /index.wasm
// and /index.pck.
// Run after every Web export:  node site/build_site.mjs
import { cp, mkdir, open, readdir, rm, stat, writeFile } from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const WEB = path.join(ROOT, "client", "build", "web");
const OUT = path.join(ROOT, "site", "public");
const CHUNK = 16 * 1024 * 1024;
const SPLIT = [
  { name: "index.wasm", dir: "wasm" },
  { name: "index.pck", dir: "pck" },
];

await rm(OUT, { recursive: true, force: true });
await mkdir(OUT, { recursive: true });
for (const entry of await readdir(WEB)) {
  if (SPLIT.some((item) => item.name === entry)) continue;
  await cp(path.join(WEB, entry), path.join(OUT, entry), { recursive: true });
}
for (const { name, dir } of SPLIT) {
  const filePath = path.join(WEB, name);
  const { size } = await stat(filePath);
  await mkdir(path.join(OUT, dir), { recursive: true });
  const src = await open(filePath, "r");
  let index = 0;
  for (let offset = 0; offset < size; offset += CHUNK) {
    const length = Math.min(CHUNK, size - offset);
    const buf = Buffer.alloc(length);
    await src.read(buf, 0, length, offset);
    const chunkName = `${name}.${index}`;
    await writeFile(path.join(OUT, dir, chunkName), buf);
    console.log(`${dir} chunk ${chunkName}: ${length} bytes`);
    index += 1;
  }
  await src.close();
  console.log(`${name}: ${size} bytes in ${index} chunks`);
}
console.log(`site payload: ${OUT} (wasm and pck split into ${CHUNK / 1024 / 1024} MiB chunks)`);
