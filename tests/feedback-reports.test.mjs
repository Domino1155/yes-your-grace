import assert from "node:assert/strict";
import http from "node:http";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { FeedbackStore, cleanBlock, cleanLine, sanitizeContext } from "../server/dist/server/src/persistence/FeedbackStore.js";
import { createFeedbackHandler } from "../server/dist/server/src/http/feedbackApi.js";

// Player feedback and automatic error reports (2026-12-23):
//   - FeedbackStore: clean and clamp each report, bounded list, JSON file
//   - HTTP API: POST /feedback, POST /error-report, GET /reports?key=, CORS, rate limit

// ---------------------------------------------------------------------------
// Store
// ---------------------------------------------------------------------------

test("FeedbackStore: feedback reports are cleaned and clamped (text, category, contact, context)", () => {
  const store = new FeedbackStore({ now: () => 1_798_000_000_000 });
  const entry = store.add({
    kind: "feedback",
    message: "  The\u0000 boss   got stuck\r\n\r\n\r\n\r\nat the gate \t please fix  ",
    category: "BUG",
    contact: "  player@example.com  ",
    context: {
      screen: "mission",
      heroId: "archer",
      fps: 41.23456,
      big: "x".repeat(500),
      "bad key!": "dropped",
      nested: { a: { b: { c: "too deep" } }, list: Array.from({ length: 50 }, (_, i) => i) },
      flag: true,
      nothing: null,
    },
  });
  assert.ok(entry);
  assert.equal(entry.kind, "feedback");
  assert.equal(entry.at, 1_798_000_000_000);
  assert.match(entry.id, /^r_[a-z0-9]+_[0-9a-f]{6}$/);
  assert.equal(entry.message, "The boss got stuck\n\nat the gate please fix");
  assert.equal(entry.category, "bug");
  assert.equal(entry.contact, "player@example.com");
  assert.equal(entry.stack, "");
  assert.equal(entry.context.screen, "mission");
  assert.equal(entry.context.heroId, "archer");
  assert.equal(entry.context.fps, 41.23, "numbers are rounded to 2 decimals");
  assert.equal(String(entry.context.big).length, 200, "long context strings are cut to 200 chars");
  assert.equal("bad key!" in entry.context, false, "unsafe context keys are dropped");
  const nested = entry.context.nested;
  assert.equal(typeof nested, "object");
  assert.equal(nested.a.b, "", "nesting deeper than the limit becomes an empty string");
  assert.equal(nested.list.length, 20, "arrays are cut to 20 items");
  assert.equal(entry.context.flag, true);
  assert.equal(entry.context.nothing, null);
});

test("FeedbackStore: a context object that is too large drops later keys; bad values become safe defaults", () => {
  const big = {};
  for (let i = 0; i < 40; i += 1) big[`key${i}`] = "y".repeat(200);
  const cleaned = sanitizeContext(big);
  assert.ok(Object.keys(cleaned).length > 0);
  assert.ok(Object.keys(cleaned).length < 40, "not every key fits the 4000-character budget");
  assert.ok(JSON.stringify(cleaned).length <= 4000);
  assert.deepEqual(sanitizeContext("text"), {});
  assert.deepEqual(sanitizeContext(["a"]), {});
  assert.deepEqual(sanitizeContext(null), {});
  assert.equal(cleanLine(" a\u0007b\tc ", 50), "a b c");
  assert.equal(cleanLine("abcdef", 3), "abc");
  assert.equal(cleanBlock("a\r\nb\u0007c", 50), "a\nb c");
  assert.equal(cleanLine(123, 50), "");
});

test("FeedbackStore: empty messages are rejected; error reports keep their source and stack", () => {
  const store = new FeedbackStore({ now: () => 1000 });
  assert.equal(store.add({ kind: "feedback", message: "   \n  " }), null);
  assert.equal(store.add({ kind: "feedback", message: "\u0000\u0001" }), null);
  assert.equal(store.count, 0);
  const entry = store.add({
    kind: "error",
    message: "SCRIPT ERROR: Invalid call. Nonexistent function 'foo' in base 'Nil'.",
    category: "console",
    stack: "at foo (mission.gd:123)\n" + "x".repeat(3000),
    context: { screen: "mp_mission" },
  });
  assert.ok(entry);
  assert.equal(entry.kind, "error");
  assert.equal(entry.category, "console");
  assert.equal(entry.stack.length, 2000, "stacks are cut to 2000 characters");
  assert.equal(entry.message.startsWith("SCRIPT ERROR:"), true);
  assert.equal(cleanBlock("a\n\n\n\n\nb", 50), "a\n\nb");
});

test("FeedbackStore: list returns newest first, filters by kind and clamps the limit; the oldest entries drop past the cap", () => {
  let now = 5000;
  const store = new FeedbackStore({ now: () => now++, maxEntries: 3 });
  store.add({ kind: "feedback", message: "first", category: "idea" });
  store.add({ kind: "error", message: "err one", category: "script" });
  store.add({ kind: "feedback", message: "second", category: "bug" });
  store.add({ kind: "feedback", message: "third", category: "other" });
  assert.equal(store.count, 3, "maxEntries keeps only the newest reports");
  const all = store.list();
  assert.deepEqual(all.map((e) => e.message), ["third", "second", "err one"], "newest first, the oldest dropped");
  assert.deepEqual(store.list({ limit: 2 }).map((e) => e.message), ["third", "second"]);
  assert.deepEqual(store.list({ kind: "feedback" }).map((e) => e.message), ["third", "second"]);
  assert.deepEqual(store.list({ kind: "error" }).map((e) => e.message), ["err one"]);
  assert.equal(store.list({ limit: 0 }).length, 1, "limit 0 is clamped to 1");
  assert.equal(store.list({ limit: 9999 }).length, 3, "limit above the entries returns all");
  // Returned entries are copies: editing them does not change the store.
  const copy = store.list()[0];
  copy.message = "changed";
  assert.equal(store.list()[0].message, "third");
});

test("FeedbackStore: reports survive a save and reload from the JSON file; junk rows are cleaned, broken files are ignored", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "yyg-feedback-"));
  try {
    const file = path.join(dir, "nested", "feedback.json");
    let now = 10_000;
    const store = new FeedbackStore({ path: file, now: () => now++ });
    const first = store.add({ kind: "feedback", message: "The reload bug is still there", category: "bug", contact: "ana", context: { browser: "Safari", screen: "lobby" } });
    store.add({ kind: "error", message: "Uncaught TypeError: x is not a function", category: "promise", stack: "at a.js:1", context: { screen: "mp_mission" } });
    assert.ok(first);
    assert.equal(store.writes, 2);
    const onDisk = JSON.parse(readFileSync(file, "utf8"));
    assert.equal(onDisk.version, 1);
    assert.equal(onDisk.entries.length, 2);
    assert.equal(onDisk.entries[0].category, "bug");

    const reloaded = new FeedbackStore({ path: file });
    assert.equal(reloaded.error, "");
    assert.equal(reloaded.count, 2);
    const listed = reloaded.list();
    assert.equal(listed[0].kind, "error");
    assert.deepEqual(listed[1].context, { browser: "Safari", screen: "lobby" });

    // A file with junk rows mixed in keeps only the valid rows and cleans them.
    const mixedFile = path.join(dir, "mixed.json");
    writeFileSync(
      mixedFile,
      JSON.stringify({
        version: 1,
        entries: [
          null,
          { message: "" },
          { message: "  kept  ", kind: "weird", category: "BAD CATEGORY!", at: 1234, context: { ok: 1, "no!": 2 } },
        ],
      }),
    );
    const mixed = new FeedbackStore({ path: mixedFile });
    assert.equal(mixed.count, 1);
    const kept = mixed.list()[0];
    assert.equal(kept.message, "kept");
    assert.equal(kept.kind, "feedback");
    assert.equal(kept.category, "other");
    assert.equal(kept.at, 1234);
    assert.deepEqual(kept.context, { ok: 1 });

    // A broken file is ignored: empty store, error noted, no throw.
    const brokenFile = path.join(dir, "broken.json");
    writeFileSync(brokenFile, "{not json");
    const broken = new FeedbackStore({ path: brokenFile });
    assert.equal(broken.count, 0);
    assert.notEqual(broken.error, "");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

// ---------------------------------------------------------------------------
// HTTP API
// ---------------------------------------------------------------------------

async function withApiServer(fn, handlerOptions = {}) {
  let now = 1_798_000_100_000;
  const store = new FeedbackStore({ now: () => now });
  const handler = createFeedbackHandler(store, { now: () => now, ...handlerOptions });
  const server = http.createServer((req, res) => {
    if (handler(req, res)) return;
    res.writeHead(404, { "Content-Type": "application/json" });
    res.end(JSON.stringify({ ok: false, error: "not found" }));
  });
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  const port = server.address().port;
  const base = `http://127.0.0.1:${port}`;
  try {
    await fn({
      base,
      store,
      advance: (ms) => {
        now += ms;
      },
    });
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
}

test("HTTP /feedback: a player message is stored and listed for the admin key; bad input is rejected", async () => {
  await withApiServer(
    async ({ base, store }) => {
      const post = (body, raw = false) =>
        fetch(`${base}/feedback`, {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: raw ? body : JSON.stringify(body),
        });

      const ok = await post({
        message: "The lobby freezes after I reload the page",
        category: "bug",
        contact: "ana@example.com",
        context: { screen: "lobby", browser: "Safari 17", fps: 28.5 },
      });
      assert.equal(ok.status, 200);
      const okBody = await ok.json();
      assert.equal(okBody.ok, true);
      assert.equal(okBody.kind, "feedback");
      assert.match(okBody.id, /^r_/);
      assert.equal(store.count, 1);
      const stored = store.list()[0];
      assert.equal(stored.message, "The lobby freezes after I reload the page");
      assert.equal(stored.category, "bug");
      assert.equal(stored.contact, "ana@example.com");
      assert.deepEqual(stored.context, { screen: "lobby", browser: "Safari 17", fps: 28.5 });

      // Unknown category becomes "other"; a long message is cut, not rejected.
      const odd = await post({ message: "Nice game", category: "compliment" });
      assert.equal((await odd.json()).ok, true);
      assert.equal(store.list()[0].category, "other");
      const long = await post({ message: "m".repeat(1500), category: "idea" });
      assert.equal(long.status, 200);
      assert.equal(store.list()[0].message.length, 1000);

      // Rejected: no message, empty message, wrong JSON, not an object, huge body, wrong method.
      assert.equal((await post({ category: "bug" })).status, 400);
      assert.equal((await post({ message: "   " })).status, 400);
      assert.equal((await post("not json", true)).status, 400);
      assert.equal((await post("[1,2,3]")).status, 400);
      assert.equal((await post({ message: "x".repeat(40_000) })).status, 413);
      assert.equal((await post({ message: "extra", category: "bug", junk: "x".repeat(20_000) })).status, 413);
      assert.equal((await fetch(`${base}/feedback`)).status, 405);
      assert.equal(store.count, 3, "rejected requests stored nothing");

      // Reading back: needs the admin key when one is set.
      assert.equal((await fetch(`${base}/reports`)).status, 403, "no key: refused");
      assert.equal((await fetch(`${base}/reports?key=wrong`)).status, 403);
      const listed = await fetch(`${base}/reports?key=test-admin-key&limit=2`);
      assert.equal(listed.status, 200);
      const listBody = await listed.json();
      assert.equal(listBody.ok, true);
      assert.equal(listBody.total, 3);
      assert.equal(listBody.entries.length, 2);
      assert.equal(listBody.entries[0].message.length, 1000, "newest first");
      const onlyErrors = await (await fetch(`${base}/reports?key=test-admin-key&kind=error`)).json();
      assert.deepEqual(onlyErrors.entries, []);
      assert.equal((await fetch(`${base}/reports?key=test-admin-key`, { method: "POST" })).status, 405);
    },
    { adminKey: "test-admin-key" },
  );
});

test("HTTP /reports: reading is off (404) when FEEDBACK_KEY is not set on the server", async () => {
  await withApiServer(async ({ base }) => {
    const res = await fetch(`${base}/reports?key=anything`);
    assert.equal(res.status, 404);
    const body = await res.json();
    assert.equal(body.ok, false);
    assert.equal(body.error, "Reports are not enabled.");
  });
});

test("HTTP /error-report: automatic script error reports are stored with source and stack", async () => {
  await withApiServer(
    async ({ base, store }) => {
      const post = (body) =>
        fetch(`${base}/error-report`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) });
      const ok = await post({
        message: "SCRIPT ERROR: Invalid access to property or key 'room' on a base object of type 'Nil'.",
        source: "console",
        stack: "at _ready (lobby_screen.gd:42)\nat ...",
        context: { screen: "mp_mission", net: "connected", fps: 58, ua: "Mozilla/5.0", errors: ["first"] },
      });
      assert.equal(ok.status, 200);
      const body = await ok.json();
      assert.equal(body.ok, true);
      assert.equal(body.kind, "error");
      assert.equal(store.count, 1);
      const entry = store.list()[0];
      assert.equal(entry.kind, "error");
      assert.equal(entry.category, "console");
      assert.equal(entry.contact, "");
      assert.equal(entry.message.startsWith("SCRIPT ERROR:"), true);
      assert.equal(entry.stack, "at _ready (lobby_screen.gd:42)\nat ...");
      assert.equal(entry.context.screen, "mp_mission");
      assert.deepEqual(entry.context.errors, ["first"]);

      // Unknown source becomes "other"; no message is rejected.
      assert.equal((await post({ message: "boom", source: "weird" })).status, 200);
      assert.equal(store.list()[0].category, "other");
      assert.equal((await post({ source: "script" })).status, 400);
      assert.equal((await post({ message: "" })).status, 400);
      assert.equal((await fetch(`${base}/error-report`)).status, 405);
      assert.equal(store.count, 2);
    },
    { adminKey: "k" },
  );
});

test("HTTP feedback API: CORS headers and OPTIONS preflight for cross-origin pages", async () => {
  await withApiServer(async ({ base }) => {
    for (const p of ["/feedback", "/error-report", "/reports"]) {
      const res = await fetch(`${base}${p}`, { method: "OPTIONS" });
      assert.equal(res.status, 204);
      assert.equal(res.headers.get("access-control-allow-origin"), "*");
      assert.match(res.headers.get("access-control-allow-methods") ?? "", /POST/);
      assert.match(res.headers.get("access-control-allow-headers") ?? "", /content-type/);
    }
    const posted = await fetch(`${base}/feedback`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ message: "hi" }) });
    assert.equal(posted.headers.get("access-control-allow-origin"), "*");
    const noOrigin = await fetch(`${base}/feedback`, { method: "GET" });
    assert.equal(noOrigin.headers.get("access-control-allow-origin"), "*");
  });
});

test("HTTP feedback API: each client address gets a small per-minute budget (429, then allowed again)", async () => {
  await withApiServer(
    async ({ base, store, advance }) => {
      const post = (p, body) => fetch(`${base}${p}`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) });
      assert.equal((await post("/feedback", { message: "one" })).status, 200);
      assert.equal((await post("/feedback", { message: "two" })).status, 200);
      const blocked = await post("/error-report", { message: "three", source: "script" });
      assert.equal(blocked.status, 429);
      const body = await blocked.json();
      assert.equal(body.ok, false);
      assert.match(body.error, /Too many reports/);
      assert.ok(Number(blocked.headers.get("retry-after")) >= 1, "Retry-After is set");
      assert.equal(store.count, 2, "the blocked report was not stored");
      advance(61_000);
      assert.equal((await post("/error-report", { message: "after the window", source: "script" })).status, 200);
      assert.equal(store.count, 3);
    },
    { rateLimit: 2, rateWindowMs: 60_000 },
  );
});

test("HTTP feedback API: ignores unrelated paths so static files are served as usual", async () => {
  await withApiServer(async ({ base }) => {
    const res = await fetch(`${base}/index.html`);
    assert.equal(res.status, 404, "not handled by the feedback API: falls through to the fallback 404");
    assert.equal((await res.json()).error, "not found");
    const near = await fetch(`${base}/feedback/extra`, { method: "POST", body: "{}" });
    assert.equal(near.status, 404);
  });
});
