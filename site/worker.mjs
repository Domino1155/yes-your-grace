// Yes, Your Grace! static site worker: serves the Godot Web export from ASSETS.
// Solo missions and the combat arena are fully playable here. Multiplayer
// rooms need the Node game server (not part of this static site).
// index.wasm and index.pck are uploaded as chunks (wasm/index.wasm.0, .1, ...;
// pck/index.pck.0, .1, ...) to stay under the 25 MiB per-file site limit; this
// worker joins them into /index.wasm and /index.pck. The chunk list is found
// at request time (chunk 0, 1, 2, ... until one is missing), so a build with
// more chunks (for example a 3-chunk Mission 3 pck) is served in full.
//
// Phase 10:
//  - GET /healthz returns a small JSON status (basic uptime monitoring).
//  - errors are logged as one JSON line to the Worker console and answered with
//    a 500 JSON body instead of an empty failure.
const RELEASE = "1.0.0";
const WASM_BASE = "wasm/index.wasm";
const PCK_BASE = "pck/index.pck";
const MAX_CHUNKS = 64;

function json(status, body) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "no-store",
      "X-Content-Type-Options": "nosniff",
    },
  });
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === "/healthz") {
      if (request.method !== "GET" && request.method !== "HEAD") return json(405, { ok: false, error: "Use GET /healthz" });
      const body = { ok: true, service: "yes-your-grace-site", release: RELEASE, serverTime: Date.now() };
      if (request.method === "HEAD") return new Response(null, { status: 200, headers: { "Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store" } });
      return json(200, body);
    }
    try {
      if (url.pathname === "/index.wasm") {
        return await serveChunks(request, env, url, WASM_BASE, "application/wasm", "WASM");
      }
      if (url.pathname === "/index.pck") {
        return await serveChunks(request, env, url, PCK_BASE, "application/octet-stream", "PCK");
      }
      const response = await env.ASSETS.fetch(request);
      const headers = new Headers(response.headers);
      if (url.pathname === "/" || url.pathname === "/index.html" || url.pathname.endsWith(".pck")) {
        headers.set("Cache-Control", "no-cache");
      }
      headers.set("X-Content-Type-Options", "nosniff");
      return new Response(response.body, { status: response.status, statusText: response.statusText, headers });
    } catch (error) {
      console.error(JSON.stringify({ level: "error", service: "yes-your-grace-site", release: RELEASE, path: url.pathname, message: String(error && error.message ? error.message : error), time: new Date().toISOString() }));
      return json(500, { ok: false, error: "internal_error" });
    }
  },
};

async function serveChunks(request, env, url, base, contentType, label) {
  if (request.method !== "GET" && request.method !== "HEAD") {
    return new Response("Method Not Allowed", { status: 405 });
  }
  // Chunk list: base.0, base.1, ... until the first missing chunk.
  const parts = [];
  for (let i = 0; i < MAX_CHUNKS; i += 1) {
    const part = await env.ASSETS.fetch(new URL(`/${base}.${i}`, url).toString());
    if (!part.ok) {
      if (i === 0) return new Response(`${label} chunk missing`, { status: 502 });
      break;
    }
    parts.push(part);
  }
  const total = parts.reduce((sum, part) => sum + Number(part.headers.get("Content-Length") || 0), 0);
  const headers = {
    "Content-Type": contentType,
    "Content-Length": String(total),
    "Cache-Control": "no-cache",
    "X-Content-Type-Options": "nosniff",
  };
  if (request.method === "HEAD") {
    return new Response(null, { status: 200, headers });
  }
  const readers = parts.map((part) => part.body.getReader());
  let current = 0;
  const body = new ReadableStream({
    async pull(controller) {
      while (current < readers.length) {
        const { done, value } = await readers[current].read();
        if (!done) {
          controller.enqueue(value);
          return;
        }
        current += 1;
      }
      controller.close();
    },
    cancel() {
      for (const reader of readers) {
        reader.cancel().catch(() => {});
      }
    },
  });
  return new Response(body, { status: 200, headers });
}
