// Yes, Your Grace! static site worker: serves the Godot Web export from ASSETS.
// Solo missions and the combat arena are fully playable here. Multiplayer
// rooms need the Node game server (not part of this static site).
// index.wasm and index.pck are uploaded as chunks (wasm/index.wasm.0, .1, ...;
// pck/index.pck.0, .1, ...) to stay under the 25 MiB per-file site limit; this
// worker joins them into /index.wasm and /index.pck. The chunk list is found
// at request time (chunk 0, 1, 2, ... until one is missing), so a build with
// more chunks (for example a 4-chunk Mission 4 pck) is served in full.
// Chunks are fetched one at a time while the response streams: fetching all
// chunks up front left later response bodies idle, and the platform dropped
// them before they were read, which cut /index.pck short without an error.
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
  // Chunk list: base.0, base.1, ... until the first missing chunk. HEAD
  // requests only find the count; no response bodies are held open.
  const partUrls = [];
  for (let i = 0; i < MAX_CHUNKS; i += 1) {
    const partUrl = new URL(`/${base}.${i}`, url).toString();
    const part = await env.ASSETS.fetch(partUrl, { method: "HEAD" });
    if (!part.ok) break;
    partUrls.push(partUrl);
  }
  if (partUrls.length === 0) return new Response(`${label} chunk missing`, { status: 502 });
  const headers = {
    "Content-Type": contentType,
    "Cache-Control": "no-cache",
    "X-Content-Type-Options": "nosniff",
  };
  if (request.method === "HEAD") {
    return new Response(null, { status: 200, headers });
  }
  let next = 0;
  let reader = null;
  const body = new ReadableStream({
    async pull(controller) {
      for (;;) {
        if (!reader) {
          if (next >= partUrls.length) {
            controller.close();
            return;
          }
          const partIndex = next;
          next += 1;
          const part = await env.ASSETS.fetch(partUrls[partIndex]);
          if (!part.ok || !part.body) {
            controller.error(new Error(`${label} chunk ${partIndex} failed (${part.status})`));
            return;
          }
          reader = part.body.getReader();
        }
        const { done, value } = await reader.read();
        if (done) {
          reader = null;
          continue;
        }
        controller.enqueue(value);
        return;
      }
    },
    cancel(reason) {
      if (reader) reader.cancel(reason).catch(() => {});
    },
  });
  return new Response(body, { status: 200, headers });
}
