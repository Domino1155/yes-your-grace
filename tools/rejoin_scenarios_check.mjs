// Rejoin, drop-in and recovery scenario checks for the hosted game (Playwright).
//
// One scenario per run (or --scenario=all). Each scenario opens real browser
// players, creates a party, starts Mission 1 and checks one path:
//   ingrace    - guest network cut (local proxy) for ~10 s, inside the 45 s grace:
//                same player id and hero come back beside the host.
//   timeout    - invite-link guest offline past the 55 s client window: returns
//                to the party menu; the network comes back while the menu entry
//                connection is pending; the guest must stay in the menu and
//                press JOIN PARTY (room code filled from the invite link) to
//                drop back into the running mission as a new player.
//   rapidreload- guest reloads the page twice in a row while the host walks on:
//                same player id/hero, no ghost or duplicate player.
//   dropin     - host + 3 CPU companions in a running mission; three new players
//                join by invite link (each evicts one CPU); a fifth human gets
//                "room full".
//   outage     - two players, each behind its own local proxy: host cut inside
//                the grace (guest becomes host, host returns); then both cut.
//   restart    - local server spawned and killed mid-mission, then started again
//                (same data folder): clients land in the party menu with a
//                notice; host creates a new party and the other player joins.
//
// Usage (copy to a folder with Playwright installed, for example /tmp/pw):
//   node rejoin_scenarios_check.mjs --scenario=ingrace --url=https://yes-your-grace-coop.fly.dev/
//   node rejoin_scenarios_check.mjs --scenario=timeout --json=/tmp/timeout.json --shots=/tmp/shots
//   node rejoin_scenarios_check.mjs --scenario=restart --repo=/path/to/project --port=3187
//
// Options:
//   --scenario=<name[,name]>  scenario to run (default ingrace; "all" runs every scenario)
//   --url=<link>              game link (default https://yes-your-grace-coop.fly.dev/)
//   --json=<file>             write the summary JSON to this file
//   --shots=<dir>             save PNG screenshots of reconnect screens, toasts and menus
//   --offline=<s>             ingrace: seconds the guest stays offline (default 10)
//   --repo=<dir>              restart: project folder (server and web export live there)
//   --port=<n>                restart: local server port (default 3187)
//
// Like live_coop_check.mjs, this uses window.__realmbreakers for state, clicks
// the game canvas by logical 640 x 360 coordinates and sends real keys.
import http from "node:http";
import net from "node:net";
import { spawn } from "node:child_process";
import { mkdirSync, writeFileSync } from "node:fs";
import { join } from "node:path";

const args = Object.fromEntries(
  process.argv.slice(2).map((a) => {
    const m = a.match(/^--([^=]+)=(.*)$/);
    return m ? [m[1], m[2]] : [a.replace(/^--/, ""), "true"];
  }),
);
const URL_BASE = String(args.url ?? "https://yes-your-grace-coop.fly.dev/");
const SCENARIO = String(args.scenario ?? "ingrace");
const JSON_OUT = args.json ? String(args.json) : "";
const SHOTS = args.shots ? String(args.shots) : "";
const REPO_DIR = args.repo ? String(args.repo) : "";
const RESTART_PORT = Number(args.port ?? 3187);
const INGRACE_OFFLINE_SECONDS = Number(args.offline ?? 10);
const VIEW = { width: 936, height: 659 };
const LOGICAL = { w: 640, h: 360 };
const QUIET = { hostX: 190, guestX: 230 };
const GRACE_SECONDS = 45;
const RECONNECT_WINDOW_SECONDS = 55;

if (SHOTS) mkdirSync(SHOTS, { recursive: true });

let chromium;
try {
  ({ chromium } = await import("playwright"));
} catch {
  console.error("Playwright is not installed. Run: npm i playwright && npx playwright install chromium");
  process.exit(2);
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const log = (...a) => console.log(...a);
const round1 = (n) => Math.round(n * 10) / 10;

// ---------------------------------------------------------------------------
// Reading pages, clicking and typing
// ---------------------------------------------------------------------------

async function state(page) {
  return page.evaluate(() => (window.__realmbreakers ? JSON.parse(JSON.stringify({
    screen: window.__realmbreakers.screen,
    active: window.__realmbreakers.data?.active ?? false,
    data: window.__realmbreakers.data ?? null,
    perf: window.__realmbreakers.perf ?? null,
    net: window.__realmbreakers.net ?? null,
  })) : null));
}

async function stateSafe(page) {
  try {
    return await state(page);
  } catch {
    return null;
  }
}

/** Local player, the other player and the player list (from the screen debug data). */
function meOf(s) {
  const id = String(s?.data?.localId || s?.net?.playerId || "");
  const list = s?.data?.players || [];
  const mine = list.find((p) => p.id === id) || null;
  const other = list.find((p) => p.id !== id) || null;
  return {
    id,
    heroId: String(mine?.heroId || ""),
    x: Number(s?.data?.local?.x ?? 0),
    connected: mine ? mine.connected !== false : false,
    otherId: String(other?.id || ""),
    otherHeroId: String(other?.heroId || ""),
    otherConnected: other ? other.connected !== false : false,
    otherX: other ? Number(other.x ?? 0) : null,
    players: list.length,
  };
}

function playerList(s) {
  return (s?.data?.players || []).map((p) => ({
    id: String(p.id || ""),
    name: String(p.name || ""),
    heroId: String(p.heroId || ""),
    x: Number(p.x ?? 0),
    connected: p.connected !== false,
  }));
}

function shot(page, name) {
  if (!SHOTS) return Promise.resolve("");
  const file = join(SHOTS, name);
  return page.screenshot({ path: file, timeout: 25000 })
    .then(() => { log(`screenshot: ${name}`); return file; })
    .catch((e) => { log(`screenshot failed (${name}): ${e.message}`); return ""; });
}

async function clickLogical(page, lx, ly) {
  const r = await page.evaluate(() => {
    const c = document.querySelector("canvas");
    if (!c) return null;
    const b = c.getBoundingClientRect();
    return { x: b.x, y: b.y, w: b.width, h: b.height };
  });
  if (!r) throw new Error("no canvas on the page");
  const sc = Math.min(r.w / LOGICAL.w, r.h / LOGICAL.h);
  const ox = r.x + (r.w - LOGICAL.w * sc) / 2;
  const oy = r.y + (r.h - LOGICAL.h * sc) / 2;
  await page.mouse.click(ox + lx * sc, oy + ly * sc);
}

async function clickButton(page, key, who) {
  const s = await stateSafe(page);
  const b = s?.data?.buttons?.[key];
  if (!b) throw new Error(`${who}: no button "${key}" on screen "${s?.screen}" (has: ${Object.keys(s?.data?.buttons || {}).join(", ")})`);
  await clickLogical(page, b.x + b.w / 2, b.y + b.h / 2);
  await sleep(650);
}

async function enterGame(page, who) {
  for (let i = 0; i < 180; i += 1) {
    const s = await stateSafe(page);
    if (s && s.screen) {
      if (s.screen === "loading") {
        const b = s.data?.enterButton;
        if (b) {
          await clickLogical(page, b.x + b.w / 2, b.y + b.h / 2);
          await sleep(800);
        }
      } else if (["main_menu", "lobby", "multiplayer", "mp_mission"].includes(s.screen)) {
        return s.screen;
      }
    }
    await sleep(500);
  }
  throw new Error(`${who}: the game did not leave the loading screen`);
}

async function waitFor(page, pred, ms, what, who) {
  const t0 = Date.now();
  while (Date.now() - t0 < ms) {
    const s = await stateSafe(page);
    if (s && pred(s)) return s;
    await sleep(200);
  }
  const last = await stateSafe(page);
  throw new Error(`${who}: timeout waiting for ${what} (screen "${last?.screen}", status "${last?.net?.status}")`);
}

function skipCutscene(page) {
  return page.evaluate(() => {
    (window.__realmbreakersTestQueue = window.__realmbreakersTestQueue || []).push({ op: "debug", target: "app", cmd: "skipCutscene" });
  }).catch(() => {});
}

/** Holds D on a page until its local hero reaches targetX (Space hops when stuck). */
async function walkRight(page, who, targetX, timeoutMs = 12000) {
  await page.keyboard.down("KeyD");
  const t0 = Date.now();
  let lastX = -1e9;
  let lastT = Date.now();
  try {
    while (Date.now() - t0 < timeoutMs) {
      const s = await stateSafe(page);
      if (!s || !s.data || s.screen !== "mp_mission") {
        await sleep(80);
        continue;
      }
      const x = Number(s.data.local.x);
      if (x >= targetX) break;
      const now = Date.now();
      if (Math.abs(x - lastX) > 2) {
        lastX = x;
        lastT = now;
      } else if (now - lastT > 900) {
        await page.keyboard.press("Space");
        lastT = now;
        await sleep(250);
      }
      await sleep(40);
    }
  } finally {
    await page.keyboard.up("KeyD").catch(() => {});
  }
  await sleep(120);
  const s = await stateSafe(page);
  return Number(s?.data?.local?.x ?? 0);
}

async function stepLeft(page) {
  await page.bringToFront();
  await page.keyboard.down("KeyA");
  await sleep(260);
  await page.keyboard.up("KeyA");
  await sleep(320);
}

async function snapshotsIn(page, ms = 600) {
  const a = await stateSafe(page);
  await sleep(ms);
  const b = await stateSafe(page);
  return Number(b?.data?.snapshots ?? 0) - Number(a?.data?.snapshots ?? 0);
}

// ---------------------------------------------------------------------------
// Local HTTP proxy (the real network cut for the guest/host browser context)
// ---------------------------------------------------------------------------

function createNetProxy() {
  const sockets = new Set();
  const stats = { connects: 0, rejected: 0, tunnels: 0, active: 0, cut: false, targets: [] };
  const track = (s) => {
    sockets.add(s);
    s.on("close", () => sockets.delete(s));
    s.on("error", () => {});
  };
  const server = http.createServer((req, res) => {
    if (stats.cut) {
      stats.rejected += 1;
      req.socket.destroy();
      return;
    }
    let target;
    try {
      target = new URL(req.url);
    } catch {
      res.writeHead(400);
      res.end();
      return;
    }
    const headers = { ...req.headers, host: target.host };
    delete headers["proxy-connection"];
    const upReq = http.request(
      {
        host: target.hostname,
        port: Number(target.port || 80),
        method: req.method,
        path: target.pathname + target.search,
        headers,
      },
      (upRes) => {
        res.writeHead(upRes.statusCode ?? 502, upRes.headers);
        upRes.pipe(res);
      },
    );
    upReq.on("socket", (s) => track(s));
    upReq.on("error", () => {
      if (!res.headersSent) res.writeHead(502);
      res.end();
    });
    req.pipe(upReq);
  });
  server.on("connection", (s) => track(s));
  server.on("connect", (req, clientSocket, head) => {
    stats.connects += 1;
    track(clientSocket);
    if (stats.cut) {
      stats.rejected += 1;
      clientSocket.end("HTTP/1.1 502 Bad Gateway\r\nConnection: close\r\nContent-Length: 0\r\n\r\n");
      return;
    }
    const i = req.url.lastIndexOf(":");
    const host = i > 0 ? req.url.slice(0, i) : req.url;
    const port = i > 0 ? Number(req.url.slice(i + 1)) : 443;
    stats.targets.push(`${host}:${port}`);
    let counted = true;
    const upstream = net.connect(port, host, () => {
      clientSocket.write("HTTP/1.1 200 Connection Established\r\n\r\n");
      if (head && head.length) upstream.write(head);
      upstream.pipe(clientSocket);
      clientSocket.pipe(upstream);
    });
    stats.tunnels += 1;
    stats.active += 1;
    track(upstream);
    upstream.on("close", () => {
      if (counted) {
        counted = false;
        stats.active = Math.max(0, stats.active - 1);
      }
    });
    upstream.on("error", () => clientSocket.destroy());
    clientSocket.on("close", () => upstream.destroy());
  });
  return {
    stats,
    cut() {
      stats.cut = true;
      for (const s of [...sockets]) s.destroy();
    },
    restore() {
      stats.cut = false;
    },
    listen: () =>
      new Promise((resolve, reject) => {
        server.once("error", reject);
        server.listen(0, "127.0.0.1", () => resolve(server.address().port));
      }),
    close: () =>
      new Promise((resolve) => {
        for (const s of [...sockets]) s.destroy();
        server.close(() => resolve());
      }),
  };
}

function contextOptions(proxyPort) {
  const opts = { viewport: VIEW };
  if (proxyPort) opts.proxy = { server: `http://127.0.0.1:${proxyPort}`, bypass: "<-loopback>" };
  return opts;
}

// ---------------------------------------------------------------------------
// Opening players and starting a mission
// ---------------------------------------------------------------------------

async function openHost(browser, { url = URL_BASE, name = "host", proxyPort = 0 } = {}) {
  const ctx = await browser.newContext(contextOptions(proxyPort));
  const page = await ctx.newPage();
  await page.goto(url, { waitUntil: "load", timeout: 120000 });
  const screen = await enterGame(page, name);
  if (screen !== "main_menu") throw new Error(`${name}: expected the main menu, got "${screen}"`);
  await page.bringToFront();
  await clickButton(page, "multiplayer", name);
  await waitFor(page, (s) => s.screen === "multiplayer" && s.net?.status === "connected" && s.data?.buttons?.create_party, 25000, "the online menu", name);
  await clickButton(page, "create_party", name);
  const lobby = await waitFor(page, (s) => s.screen === "lobby", 25000, "the lobby", name);
  return { ctx, page, room: String(lobby.data?.roomCode || ""), lobby, name };
}

async function openGuest(browser, { url = URL_BASE, room, name = "guest", proxyPort = 0, invite = true } = {}) {
  const sep = url.includes("?") ? "&" : "?";
  const ctx = await browser.newContext(contextOptions(proxyPort));
  const page = await ctx.newPage();
  await page.goto(invite ? `${url}${sep}room=${room}` : url, { waitUntil: "load", timeout: 120000 });
  const screen = await enterGame(page, name);
  if (screen === "main_menu") {
    // Join by typing the room code in the menu (no invite link in the page URL).
    await page.bringToFront();
    await clickButton(page, "multiplayer", name);
    await waitFor(page, (s) => s.screen === "multiplayer" && s.net?.status === "connected" && s.data?.buttons?.create_party, 25000, "the online menu", name);
    await typeRoomCode(page, room, name);
    await clickButton(page, "join_party", name);
  }
  const lobby = await waitFor(page, (s) => s.screen === "lobby" && (s.data?.players || []).length >= 2, 25000, "the party of two", name);
  return { ctx, page, room, screen, lobby, name };
}

async function waitForMissionPages(pages, ms = 55000) {
  const t0 = Date.now();
  let last = "";
  while (Date.now() - t0 < ms) {
    let ready = 0;
    last = "";
    for (const p of pages) {
      const s = await stateSafe(p);
      last += `${s?.screen || "?"}/${s?.net?.status || "?"} `;
      if (s?.screen === "cutscene") {
        await skipCutscene(p);
      } else if (s && s.screen === "mp_mission" && s.active && s.net?.status === "connected") {
        ready += 1;
      }
    }
    if (ready === pages.length) return;
    await sleep(250);
  }
  throw new Error(`mission did not start on all pages (${last.trim()})`);
}

async function readyAndStart(host, guest) {
  await clickButton(host.page, "ready", "host");
  await clickButton(guest.page, "ready", "guest");
  await waitFor(host.page, (s) => (s.data?.players || []).length === 2 && s.data.players.every((p) => p.ready), 10000, "both players ready", "host");
  await clickButton(host.page, "start", "host");
  await waitForMissionPages([host.page, guest.page]);
  await sleep(1200);
}

async function walkQuiet(host, guest) {
  await host.page.bringToFront();
  await Promise.all([walkRight(host.page, "host", QUIET.hostX, 8000), walkRight(guest.page, "guest", QUIET.guestX, 8000)]);
  await sleep(700);
}

/** Types text into the multiplayer menu's room-code field (real keys, test-queue fallback). */
async function fieldDebug(page) {
  const s = await stateSafe(page);
  const dom = await page.evaluate(() => ({
    focus: document.hasFocus(),
    active: `${document.activeElement?.tagName || ""}#${document.activeElement?.id || ""}`,
  })).catch(() => null);
  return { screen: s?.screen, netStatus: s?.net?.status, statusText: s?.data?.statusText, roomCode: s?.data?.roomCode, dom };
}

async function typeRoomCode(page, code, who) {
  // A tab in the background gets no typed characters in the Godot canvas.
  await page.bringToFront().catch(() => {});
  await sleep(400);
  const s = await stateSafe(page);
  const rect = s?.data?.lineEdits?.code;
  if (!rect) throw new Error(`${who}: no room code field on screen "${s?.screen}"`);
  log(`${who}: field before typing ${JSON.stringify(await fieldDebug(page))}`);
  await clickLogical(page, rect.x + rect.w / 2, rect.y + rect.h / 2);
  await sleep(300);
  log(`${who}: after click ${JSON.stringify(await fieldDebug(page))}`);
  await page.keyboard.press("Control+A").catch(() => {});
  await page.keyboard.press("Backspace").catch(() => {});
  await page.keyboard.type(code, { delay: 90 });
  await sleep(500);
  let text = String((await stateSafe(page))?.data?.roomCode ?? "");
  if (text !== code) {
    log(`${who}: after first type ${JSON.stringify(await fieldDebug(page))}`);
    await page.bringToFront().catch(() => {});
    await clickLogical(page, rect.x + rect.w / 2, rect.y + rect.h / 2);
    await sleep(300);
    await page.keyboard.press("Control+A").catch(() => {});
    await page.keyboard.press("Backspace").catch(() => {});
    await sleep(150);
    await page.evaluate(({ x, y }) => {
      const q = (window.__realmbreakersTestQueue = window.__realmbreakersTestQueue || []);
      q.push({ op: "click", x, y });
    }, { x: rect.x + rect.w / 2, y: rect.y + rect.h / 2 });
    await sleep(300);
    await page.evaluate((t) => {
      const q = (window.__realmbreakersTestQueue = window.__realmbreakersTestQueue || []);
      q.push({ op: "text", text: t });
    }, code);
    await sleep(900);
    text = String((await stateSafe(page))?.data?.roomCode ?? "");
    log(`${who}: after queue text ${JSON.stringify(await fieldDebug(page))}`);
  }
  if (text !== code) throw new Error(`${who}: could not type the room code (field shows "${text}"; ${JSON.stringify(await fieldDebug(page))})`);
}

/** Waits until a page is on the multiplayer menu; returns the last menu state. */
async function waitForMenu(page, who, ms = 30000, pred = null) {
  return waitFor(page, (s) => s.screen === "multiplayer" && s.data && (pred ? pred(s) : true), ms, "the multiplayer menu", who);
}

/** Waits until a page shows a running online mission with its own player connected. */
async function waitForMissionPage(page, who, ms = 45000) {
  return waitFor(page, (s) => s.screen === "mp_mission" && s.active && s.net?.status === "connected" && s.data?.mission?.state === "active", ms, "the running mission", who);
}

/** Polls until pred(state) is true; returns { ok, at, last }. */
async function waitUntil(pages, pred, ms, stepMs = 150) {
  const t0 = Date.now();
  let last = null;
  while (Date.now() - t0 < ms) {
    const states = [];
    for (const p of pages) states.push(await stateSafe(p));
    last = states;
    if (pred(states)) return { ok: true, at: Date.now(), states };
    await sleep(stepMs);
  }
  return { ok: false, at: 0, states: last };
}

// ---------------------------------------------------------------------------
// Scenario: network cut inside the grace window
// ---------------------------------------------------------------------------

async function scenarioIngrace(browser) {
  const proxy = createNetProxy();
  const port = await proxy.listen();
  let host = null;
  let guest = null;
  try {
    host = await openHost(browser);
    guest = await openGuest(browser, { room: host.room, proxyPort: port });
    await readyAndStart(host, guest);
    await walkQuiet(host, guest);
    const beforeH = meOf(await state(host.page));
    const beforeG = meOf(await state(guest.page));
    const seedBefore = Number((await state(guest.page))?.data?.seed ?? 0);
    if (proxy.stats.tunnels < 1 || proxy.stats.active < 1) throw new Error("the guest browser did not send its traffic through the proxy");

    const tOff = Date.now();
    proxy.cut();
    const noticed = await waitUntil([guest.page], ([g]) => g?.net && g.net.status !== "connected", 5000, 30);
    if (!noticed.ok) throw new Error("the guest did not notice the network cut");
    const hostSawOff = await waitUntil([host.page], ([h]) => {
      const m = meOf(h);
      return m.otherId === beforeG.id && m.otherConnected === false;
    }, 8000, 120);
    if (!hostSawOff.ok) throw new Error("the host never saw the guest disconnect");
    // Capture the host's toast while it is still on screen.
    await sleep(250);
    const hostToastsAtDisconnect = ((await stateSafe(host.page))?.data?.toasts || []).slice(-4);
    await shot(host.page, "ingrace_host_guest_offline.png");

    // Host walks on while the guest is offline; the guest tab keeps running.
    const hostXOffline = await walkRight(host.page, "host", 640, 9000);
    const offlineTarget = INGRACE_OFFLINE_SECONDS * 1000;
    while (Date.now() - tOff < offlineTarget) await sleep(100);
    await shot(guest.page, "ingrace_guest_reconnecting.png");
    const gc = await state(guest.page);
    const stillReconnecting = gc?.screen === "mp_mission" && gc?.active === true && gc?.net?.status === "reconnecting";
    const retriesBeforeRestore = Number(gc?.net?.reconnects ?? 0);
    const rejectedWhileOffline = proxy.stats.rejected;
    const guestToastsWhileOffline = (gc?.data?.toasts || []).slice(-4);
    const hostToastsWhileOffline = ((await state(host.page))?.data?.toasts || []).slice(-4);

    const tRestore = Date.now();
    proxy.restore();
    const offlineSeconds = round1((tRestore - tOff) / 1000);
    const waitBack = await waitUntil([guest.page, host.page], ([g, h]) => {
      const gm = meOf(g);
      const hm = meOf(h);
      return g?.screen === "mp_mission" && g.active && g.net?.status === "connected" && gm.id === beforeG.id
        && hm.players === 2 && hm.otherId === beforeG.id && hm.otherConnected === true;
    }, 20000, 150);
    const back = waitBack.ok;
    const rejoinMs = back ? waitBack.at - tRestore : null;

    await sleep(1400);
    const h = await state(host.page);
    const g = await state(guest.page);
    const hm = meOf(h);
    const gm = meOf(g);
    const snaps = await snapshotsIn(guest.page, 600);
    await stepLeft(guest.page);
    const gmMoved = meOf(await state(guest.page));
    await shot(guest.page, "ingrace_guest_rejoined.png");
    await shot(host.page, "ingrace_host_guest_back.png");

    const rec = {
      method: "guest browser proxied through a local HTTP proxy; proxy cut for ~10 s inside the 45 s grace",
      offlineSeconds,
      retriesBeforeRestore,
      tunnelsRefusedWhileOffline: rejectedWhileOffline,
      stillReconnectingBeforeRestore: stillReconnecting,
      sawDisconnectOnHost: hostSawOff.ok,
      guestPlayerBefore: beforeG.id,
      guestPlayerAfter: gm.id,
      samePlayer: gm.id === beforeG.id,
      heroBefore: beforeG.heroId,
      heroAfter: gm.heroId,
      sameHero: gm.heroId === beforeG.heroId,
      rejoinedFlag: Boolean(g.net?.startPayload?.rejoined),
      guestMissionState: g?.data?.mission?.state ?? "",
      missionSeedBefore: seedBefore,
      missionSeedAfter: Number(g?.data?.seed ?? 0),
      sameMission: Number(g?.data?.seed ?? 0) === seedBefore,
      hostXBeforeOffline: Math.round(beforeH.x),
      hostXAtReturn: Math.round(hm.x),
      hostXOfflineEnd: Math.round(hostXOffline),
      hostMovedDuringOffline: Math.round(hostXOffline - beforeH.x),
      guestXAtReturn: Math.round(gm.x),
      gapAtReturn: Math.round(Math.abs(gm.x - hm.x)),
      guestSnapshotsIn600ms: snaps,
      guestStepLeftPx: Math.round(gmMoved.x - gm.x),
      guestReconnects: Number(g.net?.reconnects ?? 0),
      hostSeesGuestConnected: hm.otherConnected === true && hm.otherId === gm.id,
      hostSeesTwoPlayers: hm.players === 2,
      rejoinAfterRestoreMs: rejoinMs,
      guestToastsWhileOffline,
      hostToastsWhileOffline,
      hostToastsAtDisconnect,
      guestToastsAfter: (g?.data?.toasts || []).slice(-4),
      hostToastsAfter: (h?.data?.toasts || []).slice(-4),
    };
    log(`ingrace: offline ${rec.offlineSeconds} s, ${rec.retriesBeforeRestore} retries (${rec.tunnelsRefusedWhileOffline} tunnels refused); back ${rec.rejoinAfterRestoreMs} ms after restore as ${gm.id} (${gm.heroId}), gap ${rec.gapAtReturn} px, ${snaps} snapshots/0.6 s, step ${rec.guestStepLeftPx} px, rejoined ${rec.rejoinedFlag}`);
    log(`ingrace toasts: host at disconnect ${JSON.stringify(rec.hostToastsAtDisconnect)}; host later ${JSON.stringify(rec.hostToastsWhileOffline)}; guest after ${JSON.stringify(rec.guestToastsAfter)}`);
    if (!rec.stillReconnectingBeforeRestore) throw new Error("guest left the reconnect loop before the network came back");
    if (rec.offlineSeconds >= GRACE_SECONDS) throw new Error(`network came back after the grace window (${rec.offlineSeconds} s)`);
    if (rec.retriesBeforeRestore < 4) throw new Error(`guest did not retry while offline (${rec.retriesBeforeRestore})`);
    if (!back) throw new Error("guest did not come back inside the grace window");
    if (!rec.samePlayer) throw new Error(`guest came back with a new player id (${rec.guestPlayerBefore} -> ${rec.guestPlayerAfter})`);
    if (!rec.sameHero) throw new Error(`guest hero changed (${rec.heroBefore} -> ${rec.heroAfter})`);
    if (!rec.sameMission) throw new Error("guest landed in another mission");
    if (rec.guestMissionState !== "active") throw new Error(`guest mission state is "${rec.guestMissionState}"`);
    if (!rec.rejoinedFlag) throw new Error("mission.start was not marked as a rejoin");
    if (!rec.hostSeesGuestConnected || !rec.hostSeesTwoPlayers) throw new Error("host does not see the guest connected");
    if (rec.gapAtReturn > 120) throw new Error(`guest did not come back at the party's position (gap ${rec.gapAtReturn} px)`);
    if (rec.hostMovedDuringOffline < 140) throw new Error(`host did not move on while the guest was offline (${rec.hostMovedDuringOffline} px)`);
    if (rec.guestSnapshotsIn600ms < 3) throw new Error(`guest gets no snapshots (${rec.guestSnapshotsIn600ms}/0.6 s)`);
    if (rec.guestStepLeftPx > -15) throw new Error(`guest did not move with input (${rec.guestStepLeftPx} px)`);
    return rec;
  } finally {
    proxy.restore();
    await proxy.close().catch(() => {});
  }
}

// ---------------------------------------------------------------------------
// Scenario: offline past the 55 s client window, then manual join by room code
// ---------------------------------------------------------------------------

async function scenarioTimeout(browser) {
  const proxy = createNetProxy();
  const port = await proxy.listen();
  let host = null;
  let guest = null;
  try {
    host = await openHost(browser);
    // Invite link: the first join is automatic (the normal invite flow). The
    // room code stays in the page URL and in the menu field after the timeout.
    guest = await openGuest(browser, { room: host.room, proxyPort: port });
    const room = host.room;
    await readyAndStart(host, guest);
    await walkQuiet(host, guest);
    const beforeH = meOf(await state(host.page));
    const beforeG = meOf(await state(guest.page));
    const seedBefore = Number((await state(guest.page))?.data?.seed ?? 0);
    if (proxy.stats.active < 1) throw new Error("the guest browser did not send its traffic through the proxy");

    const tOff = Date.now();
    proxy.cut();
    // The host walks on while the guest is offline.
    const hostXDuring = await walkRight(host.page, "host", 480, 9000);
    let returnedAt = 0;
    let firstMenu = null;
    let screenshotAtReturn = "";
    const timeline = [];
    while (Date.now() - tOff < 65000) {
      const gs = await stateSafe(guest.page);
      if (gs?.screen === "multiplayer") {
        returnedAt = Date.now();
        firstMenu = gs;
        screenshotAtReturn = await shot(guest.page, "timeout_menu_at_return.png");
        break;
      }
      await sleep(100);
    }
    const timeoutAfterCutSeconds = returnedAt ? round1((returnedAt - tOff) / 1000) : null;
    if (!returnedAt) throw new Error("the guest did not leave the mission after the reconnect window");
    const menuStatusAtReturn = String(firstMenu?.data?.statusText || "");
    const pendingAtRestore = String(firstMenu?.net?.status || "") === "connecting";
    timeline.push({ t: 0, text: `${menuStatusAtReturn}|${String(firstMenu?.net?.status || "")}` });
    // Bring the network back while the menu's entry connection attempt is still
    // pending: this is when the invite-link guest used to rejoin by itself.
    proxy.restore();
    const restoreAt = Date.now();
    let settledAt = 0;
    let menuAfterSettle = null;
    while (Date.now() - restoreAt < 15000) {
      const s2 = await stateSafe(guest.page);
      const text = s2?.screen === "multiplayer"
        ? `${s2.data?.statusText || ""}|${s2.net?.status || ""}`
        : `screen:${s2?.screen || "?"}`;
      if (timeline[timeline.length - 1].text !== text) {
        timeline.push({ t: Date.now() - returnedAt, text });
      }
      if (s2?.screen !== "multiplayer") {
        menuAfterSettle = s2;
        break;
      }
      if (s2.net?.status !== "connecting") {
        settledAt = Date.now();
        menuAfterSettle = s2;
        break;
      }
      await sleep(50);
    }
    // Stay idle with the network back: an invite-link guest must stay in the
    // menu until JOIN PARTY is pressed.
    const idleStart = Date.now();
    let autoRejoin = false;
    let idleScreen = String(menuAfterSettle?.screen || "?");
    while (Date.now() - idleStart < 3000) {
      const s3 = await stateSafe(guest.page);
      idleScreen = String(s3?.screen || "?");
      if (s3?.screen !== "multiplayer") {
        autoRejoin = true;
        break;
      }
      await sleep(150);
    }
    const idleMs = Date.now() - idleStart;
    const menuAfterIdle = await state(guest.page);
    const hmIdle = meOf(await state(host.page));
    await shot(guest.page, "timeout_menu_after_settle.png");
    log(`timeout: left the mission ${timeoutAfterCutSeconds} s after the cut; pending at restore ${pendingAtRestore}; timeline ${JSON.stringify(timeline)}; idle ${idleMs} ms, auto rejoin ${autoRejoin}`);
    if (!pendingAtRestore) throw new Error(`the guest menu was already "${firstMenu?.net?.status}" (not "connecting") when the network came back`);
    if (menuAfterIdle?.screen !== "multiplayer") throw new Error(`the invite-link guest left the menu without pressing JOIN PARTY (screen "${idleScreen}")`);

    // Press JOIN PARTY: the invite link already filled the room code, so no typing.
    await guest.page.bringToFront();
    await clickButton(guest.page, "join_party", "guest(timeout)");

    const waitJoin = await waitUntil([guest.page, host.page], ([g, h]) => {
      const gm = meOf(g);
      const hm = meOf(h);
      return g?.screen === "mp_mission" && g.active && g.net?.status === "connected" && gm.id !== "" && gm.id !== beforeG.id
        && hm.players === 2 && hm.otherId === gm.id && hm.otherConnected === true;
    }, 40000, 200);
    const joined = waitJoin.ok;
    await sleep(1400);
    const h = await state(host.page);
    const g = await state(guest.page);
    const hm = meOf(h);
    const gm = meOf(g);
    const snaps = await snapshotsIn(guest.page, 600);
    await stepLeft(guest.page);
    const gmMoved = meOf(await state(guest.page));
    await shot(guest.page, "timeout_guest_rejoined.png");
    await shot(host.page, "timeout_host_guest_back.png");

    const rec = {
      method: "invite-link guest (URL ?room=CODE) behind a local proxy cut and kept offline until the client gives up (55 s); network restored while the menu entry connection is pending; guest stays in the menu; JOIN PARTY pressed without typing",
      timeoutAfterCutSeconds,
      offlineSeconds: round1((restoreAt - tOff) / 1000),
      returnedToMenu: Boolean(firstMenu),
      menuStatusAtReturn,
      menuNetStatusAtReturn: String(firstMenu?.net?.status || ""),
      pendingConnectionAtRestore: pendingAtRestore,
      autoJoinArmedAtReturn: Boolean(firstMenu?.data?.autoJoinArmed),
      statusFitsAtReturn: Boolean(firstMenu?.data?.statusFits),
      statusLinesAtReturn: firstMenu?.data?.statusLines || [],
      menuConnectedAfterRestore: String(menuAfterIdle?.net?.status || "") === "connected",
      menuSettledMs: settledAt ? settledAt - returnedAt : null,
      menuStatusSettled: String(menuAfterIdle?.data?.statusText || ""),
      menuNetStatusSettled: String(menuAfterIdle?.net?.status || ""),
      statusFitsSettled: Boolean(menuAfterIdle?.data?.statusFits),
      statusLinesSettled: menuAfterIdle?.data?.statusLines || [],
      statusLineWidthSettled: Number(menuAfterIdle?.data?.statusLineWidth ?? 0),
      statusFontSizeSettled: Number(menuAfterIdle?.data?.statusFontSize ?? 0),
      menuStatusBeforeJoin: String(menuAfterIdle?.data?.statusText || ""),
      menuStatusTimeline: timeline,
      noticeSeenInMenu: timeline.some((t) => /Connection lost|Join party|room code/i.test(t.text)) || /Connection lost|Join party|room code/i.test(menuStatusAtReturn),
      noticeKeptAfterRestore: /Connection lost|Join party|room code/i.test(String(menuAfterIdle?.data?.statusText || "")),
      pinnedNoticeAfterRestore: String(menuAfterIdle?.data?.pinnedNotice || ""),
      roomCodeAfterRestore: String(menuAfterIdle?.net?.room?.code || ""),
      roomClearedOnTimeout: String(firstMenu?.net?.room?.code || "") === "" && Object.keys(firstMenu?.net?.roomMeta || {}).length === 0,
      rejoinPendingAtMenu: Boolean(menuAfterIdle?.net?.rejoinPending),
      roomMetaAtMenu: menuAfterIdle?.net?.roomMeta ?? null,
      roomMetaAfterJoin: (g?.net?.roomMeta ?? null),
      autoJoinArmedAfterRestore: Boolean(menuAfterIdle?.data?.autoJoinArmed),
      stayedInMenuWhileIdleMs: idleMs,
      autoRejoinedWithoutPress: autoRejoin,
      inviteCodePrefilled: String(menuAfterIdle?.data?.roomCode || "") === room,
      hostPlayersWhileGuestIdle: hmIdle.players,
      screenshotAtReturn,
      guestPlayerBefore: beforeG.id,
      guestPlayerAfter: gm.id,
      newPlayer: gm.id !== beforeG.id,
      heroBefore: beforeG.heroId,
      heroAfter: gm.heroId,
      rejoinedFlag: Boolean(g.net?.startPayload?.rejoined),
      guestMissionState: g?.data?.mission?.state ?? "",
      missionSeedBefore: seedBefore,
      missionSeedAfter: Number(g?.data?.seed ?? 0),
      sameMission: Number(g?.data?.seed ?? 0) === seedBefore,
      hostXBeforeOffline: Math.round(beforeH.x),
      hostXAtReturn: Math.round(hm.x),
      hostMovedDuringOffline: Math.round(hostXDuring - beforeH.x),
      guestXAtReturn: Math.round(gm.x),
      gapAtReturn: Math.round(Math.abs(gm.x - hm.x)),
      guestSnapshotsIn600ms: snaps,
      guestStepLeftPx: Math.round(gmMoved.x - gm.x),
      hostSeesGuestConnected: hm.otherConnected === true && hm.otherId === gm.id,
      hostSeesTwoPlayers: hm.players === 2,
      hostToastsAfter: (h?.data?.toasts || []).slice(-5),
    };
    log(`timeout: left the mission ${rec.timeoutAfterCutSeconds} s after the cut; pending at restore ${rec.pendingConnectionAtRestore}; timeline ${JSON.stringify(timeline)}; idle ${rec.stayedInMenuWhileIdleMs} ms, auto rejoin ${rec.autoRejoinedWithoutPress}; noticeSeen ${rec.noticeSeenInMenu}; noticeKept ${rec.noticeKeptAfterRestore}; fit ${rec.statusFitsAtReturn}/${rec.statusFitsSettled}; invite code filled ${rec.inviteCodePrefilled}; manual join ${joined ? "OK" : "FAILED"} as ${gm.id} (${gm.heroId}) at gap ${rec.gapAtReturn} px, rejoined ${rec.rejoinedFlag}`);
    if (!joined) throw new Error(`manual join after the timeout failed (guest screen "${g?.screen}", status "${g?.net?.status}", error "${g?.net?.lastError?.code}")`);
    if (timeoutAfterCutSeconds < RECONNECT_WINDOW_SECONDS - 3 || timeoutAfterCutSeconds > 62) throw new Error(`unexpected timeout time (${timeoutAfterCutSeconds} s)`);
    if (!rec.pendingConnectionAtRestore) throw new Error(`the menu entry connection was not pending when the network came back (net "${rec.menuNetStatusAtReturn}")`);
    if (!rec.menuConnectedAfterRestore) throw new Error(`the menu did not connect after the network returned (net "${rec.menuNetStatusSettled}")`);
    if (rec.autoRejoinedWithoutPress) throw new Error("the invite-link guest rejoined the mission without pressing JOIN PARTY");
    if (rec.autoJoinArmedAtReturn || rec.autoJoinArmedAfterRestore) throw new Error("the invite auto-join was still armed after the timeout");
    if (rec.roomCodeAfterRestore !== "" || !rec.roomClearedOnTimeout) throw new Error("the old room was not cleared after the reconnect timeout");
    if (rec.rejoinPendingAtMenu) throw new Error("a room.join was still pending after the timeout");
    if (Object.keys(rec.roomMetaAtMenu || {}).length !== 0) throw new Error("the saved room was not forgotten after the timeout");
    if (!rec.noticeKeptAfterRestore) throw new Error(`the rejoin notice was replaced after the timeout (menu status "${rec.menuStatusSettled}")`);
    if (!rec.pinnedNoticeAfterRestore) throw new Error("the rejoin notice is not pinned after the timeout");
    if (!rec.inviteCodePrefilled) throw new Error("the invite-link guest menu does not have the room code filled in");
    if (rec.hostPlayersWhileGuestIdle !== 1) throw new Error(`the host sees ${rec.hostPlayersWhileGuestIdle} players while the guest sits in the menu`);
    if (!rec.newPlayer) throw new Error("manual join did not create a new player session");
    if (!rec.sameMission) throw new Error("manual join landed in another mission");
    if (rec.guestMissionState !== "active") throw new Error(`guest mission state is "${rec.guestMissionState}"`);
    if (!rec.rejoinedFlag) throw new Error("mission.start was not marked as a rejoin");
    if (!rec.hostSeesGuestConnected || !rec.hostSeesTwoPlayers) throw new Error("host does not see the rejoined guest");
    if (rec.gapAtReturn > 120) throw new Error(`guest did not rejoin beside the host (gap ${rec.gapAtReturn} px)`);
    if (rec.hostMovedDuringOffline < 140) throw new Error(`host did not move on while the guest was offline (${rec.hostMovedDuringOffline} px)`);
    if (rec.guestSnapshotsIn600ms < 3) throw new Error(`guest gets no snapshots (${rec.guestSnapshotsIn600ms}/0.6 s)`);
    if (rec.guestStepLeftPx > -15) throw new Error(`guest did not move with input (${rec.guestStepLeftPx} px)`);
    if (!rec.statusFitsAtReturn || !rec.statusFitsSettled) throw new Error(`the status text does not fit the status panel (return ${rec.statusFitsAtReturn}, settled ${rec.statusFitsSettled})`);
    return rec;
  } finally {
    proxy.restore();
    await proxy.close().catch(() => {});
  }
}

// ---------------------------------------------------------------------------
// Scenario: rapid double reload of the guest page
// ---------------------------------------------------------------------------

async function scenarioRapidReload(browser) {
  const host = await openHost(browser);
  const guest = await openGuest(browser, { room: host.room });
  await readyAndStart(host, guest);
  await walkQuiet(host, guest);
  const beforeH = meOf(await state(host.page));
  const beforeG = meOf(await state(guest.page));
  const seedBefore = Number((await state(guest.page))?.data?.seed ?? 0);

  const t0 = Date.now();
  const first = guest.page.reload({ waitUntil: "load", timeout: 90000 }).then(() => "", (e) => String(e?.message ?? e));
  await sleep(700);
  const second = guest.page.reload({ waitUntil: "load", timeout: 90000 }).then(() => "", (e) => String(e?.message ?? e));
  const hostWalk = walkRight(host.page, "host", 420, 9000);
  const [firstRes, secondRes, hostXEnd] = await Promise.all([first, second, hostWalk]);
  const reloadMs = Date.now() - t0;
  if (secondRes) throw new Error(`second guest reload failed: ${secondRes}`);
  await enterGame(guest.page, "guest(rapidreload)");
  const gs = await waitForMissionPage(guest.page, "guest(rapidreload)", 45000);
  await waitFor(host.page, (s) => {
    const m = meOf(s);
    return m.players === 2 && m.otherConnected === true && m.otherId === beforeG.id;
  }, 20000, "the host to see the guest again", "host");
  await sleep(1500);
  const h = await state(host.page);
  const g = await state(guest.page);
  const hm = meOf(h);
  const gm = meOf(g);
  const hostPlayers = playerList(h);
  const guestPlayers = playerList(g);
  const snaps = await snapshotsIn(guest.page, 600);
  await stepLeft(guest.page);
  const gmMoved = meOf(await state(guest.page));
  await shot(guest.page, "rapidreload_guest_back.png");

  const rec = {
    method: "guest page reload twice in a row (650 ms apart) while the host walks on",
    firstReloadResult: firstRes || "ok",
    secondReloadResult: secondRes || "ok",
    reloadWindowMs: reloadMs,
    guestPlayerBefore: beforeG.id,
    guestPlayerAfter: gm.id,
    samePlayer: gm.id === beforeG.id,
    heroBefore: beforeG.heroId,
    heroAfter: gm.heroId,
    sameHero: gm.heroId === beforeG.heroId,
    rejoinedFlag: Boolean(g.net?.startPayload?.rejoined),
    guestMissionState: gs?.data?.mission?.state ?? "",
    missionSeedBefore: seedBefore,
    missionSeedAfter: Number(g?.data?.seed ?? 0),
    sameMission: Number(g?.data?.seed ?? 0) === seedBefore,
    hostPlayers: hostPlayers.map((p) => p.id),
    guestPlayers: guestPlayers.map((p) => p.id),
    hostPlayerCount: hostPlayers.length,
    guestPlayerCount: guestPlayers.length,
    hostMovedDuringReload: Math.round(hostXEnd - beforeH.x),
    hostXAtReturn: Math.round(hm.x),
    guestXAtReturn: Math.round(gm.x),
    gapAtReturn: Math.round(Math.abs(gm.x - hm.x)),
    guestSnapshotsIn600ms: snaps,
    guestStepLeftPx: Math.round(gmMoved.x - gm.x),
    hostSeesGuestConnected: hm.otherConnected === true && hm.otherId === gm.id,
    hostSeesTwoPlayers: hm.players === 2,
    hostEvents: (h?.data?.lastEvents || []).map((e) => e.type).filter((t) => String(t).startsWith("player_")),
    guestToasts: (g?.data?.toasts || []).slice(-5),
  };
  log(`rapidreload: second reload ${reloadMs} ms; guest back as ${gm.id} (${gm.heroId}), host/guest player counts ${rec.hostPlayerCount}/${rec.guestPlayerCount}, gap ${rec.gapAtReturn} px, ${snaps} snapshots/0.6 s, step ${rec.guestStepLeftPx} px, events ${JSON.stringify(rec.hostEvents)}`);
  if (!rec.samePlayer) throw new Error(`guest came back with a new player id (${rec.guestPlayerBefore} -> ${rec.guestPlayerAfter})`);
  if (!rec.sameHero) throw new Error(`guest hero changed (${rec.heroBefore} -> ${rec.heroAfter})`);
  if (!rec.sameMission) throw new Error("guest landed in another mission");
  if (!rec.rejoinedFlag) throw new Error("mission.start was not marked as a rejoin");
  if (rec.hostPlayerCount !== 2 || rec.guestPlayerCount !== 2) throw new Error(`duplicate or missing players after the reloads (host ${rec.hostPlayerCount}, guest ${rec.guestPlayerCount})`);
  if (rec.hostMovedDuringReload < 140) throw new Error(`host did not move on during the reloads (${rec.hostMovedDuringReload} px)`);
  if (!rec.hostSeesGuestConnected) throw new Error("host does not see the guest connected after the reloads");
  if (rec.gapAtReturn > 120) throw new Error(`guest did not come back at the party's position (gap ${rec.gapAtReturn} px)`);
  if (rec.guestSnapshotsIn600ms < 3) throw new Error(`guest gets no snapshots (${rec.guestSnapshotsIn600ms}/0.6 s)`);
  if (rec.guestStepLeftPx > -15) throw new Error(`guest did not move with input (${rec.guestStepLeftPx} px)`);
  return rec;
}

// ---------------------------------------------------------------------------
// Scenario: brand-new players drop into a running mission; CPU seats; room_full
// ---------------------------------------------------------------------------

async function openDropIn(browser, room, label) {
  const sep = URL_BASE.includes("?") ? "&" : "?";
  const ctx = await browser.newContext({ viewport: VIEW });
  const page = await ctx.newPage();
  await page.goto(`${URL_BASE}${sep}room=${room}`, { waitUntil: "load", timeout: 120000 });
  const enterScreen = await enterGame(page, label);
  return { ctx, page, enterScreen };
}

async function scenarioDropin(browser) {
  const host = await openHost(browser);
  const room = host.room;
  // Fill the other three seats with CPU companions.
  for (let i = 0; i < 3; i += 1) {
    await clickButton(host.page, "add_cpu", "host");
    await waitFor(host.page, (s) => (s.data?.players || []).length === i + 2, 10000, `CPU companion ${i + 1}`, "host");
  }
  const lobbyFull = await state(host.page);
  const cpuIds = (lobbyFull?.data?.players || []).filter((p) => p.isCpu).map((p) => p.id);
  if (cpuIds.length !== 3) throw new Error(`expected 3 CPU companions, got ${cpuIds.length}`);
  await clickButton(host.page, "ready", "host");
  await waitFor(host.page, (s) => (s.data?.players || []).length === 4 && s.data.players.every((p) => p.ready), 10000, "all four seats ready", "host");
  await clickButton(host.page, "start", "host");
  await waitForMissionPages([host.page]);
  await sleep(1200);
  const seed = Number((await state(host.page))?.data?.seed ?? 0);
  log(`dropin room ${room}: mission started with host + CPUs ${JSON.stringify(cpuIds)}, seed ${seed}`);

  const joiners = [];
  const stepsRec = [];
  const targets = [260, 380, 500];
  for (let i = 0; i < 3; i += 1) {
    await host.page.bringToFront();
    const hostXAfterWalk = await walkRight(host.page, "host", targets[i], 9000);
    await sleep(300);
    const tOpen = Date.now();
    const joiner = await openDropIn(browser, room, `joiner${i + 1}`);
    const label = `joiner${i + 1}`;
    const gs = await waitForMissionPage(joiner.page, label, 65000);
    const g = await state(joiner.page);
    const joinMs = Date.now() - tOpen;
    await waitFor(host.page, (s) => {
      const list = playerList(s);
      const gm = meOf(g);
      return list.length === 4 && list.some((p) => p.id === gm.id && p.connected);
    }, 20000, `the host to see ${label}`, "host");
    await sleep(1200);
    const hNow = await state(host.page);
    const gm = meOf(await state(joiner.page));
    const hm = meOf(hNow);
    const hostPlayers = playerList(hNow);
    const cpusNow = hostPlayers.filter((p) => p.id.startsWith("cpu_")).map((p) => p.id);
    const snaps = await snapshotsIn(joiner.page, 600);
    await stepLeft(joiner.page);
    const gmMoved = meOf(await state(joiner.page));
    const rec = {
      label,
      id: gm.id,
      heroId: gm.heroId,
      enterScreen: joiner.enterScreen,
      enterMs: joinMs,
      hostX: Math.round(hm.x),
      guestX: Math.round(gm.x),
      gapAtJoin: Math.round(Math.abs(gm.x - hm.x)),
      hostXAfterWalk: Math.round(hostXAfterWalk),
      rejoinedFlag: Boolean(g.net?.startPayload?.rejoined),
      missionSeed: Number(g?.data?.seed ?? 0),
      sameMission: Number(g?.data?.seed ?? 0) === seed,
      guestMissionState: gs?.data?.mission?.state ?? "",
      guestPlayerCount: playerList(g).length,
      hostPlayerCount: hostPlayers.length,
      hostPlayers: hostPlayers.map((p) => p.id),
      cpusLeft: cpusNow,
      cpuCountAfter: cpusNow.length,
      snapshotsIn600ms: snaps,
      stepLeftPx: Math.round(gmMoved.x - gm.x),
      rejoinedToast: (g?.data?.toasts || []).some((t) => /REJOINED|MISSION STARTED/.test(String(t))),
      hostJoinedToast: (hNow?.data?.toasts || []).some((t) => /JOINED THE MISSION/.test(String(t))),
      hostEvents: (hNow?.data?.lastEvents || []).map((e) => e.type).filter((t) => String(t) === "player_joined"),
      toastsGuest: (g?.data?.toasts || []).slice(-4),
      toastsHost: (hNow?.data?.toasts || []).slice(-5),
    };
    stepsRec.push(rec);
    joiners.push(joiner);
    await shot(joiner.page, `dropin_${label}.png`);
    log(`dropin ${label}: joined as ${gm.id} (${gm.heroId}) in ${round1(joinMs / 1000)} s at x ${rec.guestX} (host ${rec.hostX}, gap ${rec.gapAtJoin} px), rejoined ${rec.rejoinedFlag}, CPUs left ${JSON.stringify(cpusNow)}, snapshots ${snaps}, step ${rec.stepLeftPx}`);
    if (!rec.sameMission) throw new Error(`${label}: landed in another mission`);
    if (rec.guestMissionState !== "active") throw new Error(`${label}: mission state is "${rec.guestMissionState}"`);
    if (!rec.rejoinedFlag) throw new Error(`${label}: mission.start was not marked as a rejoin`);
    if (rec.guestPlayerCount !== 4 || rec.hostPlayerCount !== 4) throw new Error(`${label}: expected 4 players (host ${rec.hostPlayerCount}, guest ${rec.guestPlayerCount})`);
    if (rec.cpuCountAfter !== 2 - i) throw new Error(`${label}: expected ${2 - i} CPUs left, got ${rec.cpuCountAfter}`);
    if (rec.gapAtJoin > 120) throw new Error(`${label}: did not drop in beside the host (gap ${rec.gapAtJoin} px)`);
    if (rec.snapshotsIn600ms < 3) throw new Error(`${label}: gets no snapshots (${rec.snapshotsIn600ms}/0.6 s)`);
    if (rec.stepLeftPx > -15) throw new Error(`${label}: did not move with input (${rec.stepLeftPx} px)`);
  }

  // Fifth human: the party now has four humans. Expect "room full".
  const tFull = Date.now();
  const fifth = await openDropIn(browser, room, "fifth");
  const full = await waitFor(fifth.page, (s) => s.screen === "multiplayer" && /ROOM IS FULL/.test(String(s.data?.statusText || "")), 65000, "the room-full message", "fifth");
  const fullMs = Date.now() - tFull;
  await sleep(600);
  const fState = await state(fifth.page);
  const err = fState?.net?.lastError ?? {};
  await shot(fifth.page, "dropin_room_full.png");
  const hostAfter = await state(host.page);
  const hostPlayersAfter = playerList(hostAfter);
  const fullRec = {
    enterScreen: fifth.enterScreen,
    screen: fState?.screen ?? "",
    menuStatus: String(fState?.data?.statusText || ""),
    errorCode: String(err.code || ""),
    errorMessage: String(err.message || ""),
    netStatus: String(fState?.net?.status || ""),
    roomCode: String(fState?.net?.room?.code || ""),
    roomMeta: fState?.net?.roomMeta ?? null,
    timeToMessageMs: fullMs,
    hostPlayerCountAfter: hostPlayersAfter.length,
    hostPlayersAfter: hostPlayersAfter.map((p) => p.id),
    hostMissionState: hostAfter?.data?.mission?.state ?? "",
  };
  log(`dropin fifth: screen "${fullRec.screen}", status "${fullRec.menuStatus}", error ${fullRec.errorCode}; host players ${fullRec.hostPlayerCountAfter}`);
  if (fullRec.screen !== "multiplayer") throw new Error(`fifth player left the menu (${fullRec.screen})`);
  if (fullRec.errorCode !== "room_full") throw new Error(`expected room_full error, got "${fullRec.errorCode}"`);
  if (fullRec.hostPlayerCountAfter !== 4) throw new Error("the full party roster changed after the refused join");
  if (hostPlayersAfter.some((p) => p.id.startsWith("cpu_"))) throw new Error("a CPU companion was not evicted before the fifth human tried");
  const rec = {
    method: "host + 3 CPU companions in a running mission; three new browser players join by invite link; a fifth human tries",
    room,
    missionSeed: seed,
    cpuIdsAtStart: cpuIds,
    joiners: stepsRec,
    fifthHuman: fullRec,
  };
  return rec;
}

// ---------------------------------------------------------------------------
// Scenario: two-player outage (host migration, then both players cut)
// ---------------------------------------------------------------------------

async function scenarioOutage(browser) {
  const hostProxy = createNetProxy();
  const guestProxy = createNetProxy();
  const hostPort = await hostProxy.listen();
  const guestPort = await guestProxy.listen();
  let host = null;
  let guest = null;
  try {
    host = await openHost(browser, { proxyPort: hostPort });
    guest = await openGuest(browser, { room: host.room, proxyPort: guestPort });
    await readyAndStart(host, guest);
    await walkQuiet(host, guest);
    const startH = meOf(await state(host.page));
    const startG = meOf(await state(guest.page));
    const seed = Number((await state(host.page))?.data?.seed ?? 0);
    if (hostProxy.stats.active < 1 || guestProxy.stats.active < 1) throw new Error("one of the browsers did not send its traffic through its proxy");

    // ---- 1. Host loses the network inside the grace window; guest stays online.
    const tHostOff = Date.now();
    hostProxy.cut();
    const sawOff = await waitUntil([guest.page], ([g]) => {
      const m = meOf(g);
      return m.otherId === startH.id && m.otherConnected === false;
    }, 8000, 100);
    if (!sawOff.ok) throw new Error("the guest never saw the host disconnect");
    const migrated = await waitUntil([guest.page], ([g]) => String(g?.net?.room?.hostId || "") === startG.id, 8000, 100);
    const migratedMs = migrated.ok ? migrated.at - tHostOff : null;
    const guestWalk = await walkRight(guest.page, "guest", 430, 9000);
    await shot(host.page, "outage_host_reconnecting.png");
    await shot(guest.page, "outage_guest_host_offline.png");
    while (Date.now() - tHostOff < 8000) await sleep(100);
    const hostCutState = await state(host.page);
    const hostReconnecting = hostCutState?.screen === "mp_mission" && hostCutState?.net?.status === "reconnecting";
    const hostRetries = Number(hostCutState?.net?.reconnects ?? 0);
    const tHostBack = Date.now();
    hostProxy.restore();
    const back1 = await waitUntil([host.page, guest.page], ([h, g]) => {
      const hm = meOf(h);
      const gm = meOf(g);
      return h?.screen === "mp_mission" && h.active && h.net?.status === "connected" && hm.id === startH.id
        && g?.screen === "mp_mission" && g.active && gm.players === 2 && gm.otherId === startH.id && gm.otherConnected === true;
    }, 20000, 150);
    if (!back1.ok) throw new Error("the host did not come back after the cut inside the grace");
    await sleep(1300);
    const h1 = await state(host.page);
    const g1 = await state(guest.page);
    const hm1 = meOf(h1);
    const gm1 = meOf(g1);
    const snaps1 = await snapshotsIn(host.page, 600);
    await stepLeft(host.page);
    const hm1Moved = meOf(await state(host.page));
    const phase1 = {
      hostOfflineSeconds: round1((tHostBack - tHostOff) / 1000),
      guestSawHostDisconnect: sawOff.ok,
      guestBecameHost: migrated.ok,
      hostMigrationAfterMs: migratedMs,
      hostStillInMissionWhileCut: hostReconnecting,
      hostRetriesWhileOffline: hostRetries,
      hostSamePlayer: hm1.id === startH.id,
      hostSameHero: hm1.heroId === startH.heroId,
      hostRejoinedFlag: Boolean(h1.net?.startPayload?.rejoined),
      rejoinedAfterRestoreMs: back1.at - tHostBack,
      hostXAtReturn: Math.round(hm1.x),
      guestXWhileHostOffline: Math.round(guestWalk),
      guestXAtReturn: Math.round(gm1.x),
      gapAtReturn: Math.round(Math.abs(gm1.x - hm1.x)),
      hostSnapshotsIn600ms: snaps1,
      hostStepLeftPx: Math.round(hm1Moved.x - hm1.x),
      hostIdAfter: String(h1.net?.room?.hostId || ""),
      guestId: gm1.id,
      hostNoLongerHost: String(h1.net?.room?.hostId || "") === gm1.id && String(g1.net?.room?.hostId || "") === gm1.id,
      guestSeesHostConnected: gm1.otherConnected === true && gm1.otherId === hm1.id,
      hostEvents: (h1?.data?.lastEvents || []).map((e) => e.type).filter((t) => String(t).startsWith("player_")),
      guestToasts: (g1?.data?.toasts || []).slice(-5),
      hostToasts: (h1?.data?.toasts || []).slice(-5),
    };
    log(`outage host cut: guest became host ${phase1.guestBecameHost} in ${phase1.hostMigrationAfterMs} ms; host back ${phase1.rejoinedAfterRestoreMs} ms after restore as ${hm1.id} (${hm1.heroId}), gap ${phase1.gapAtReturn} px, hostId ${phase1.hostIdAfter}, hostNoLongerHost ${phase1.hostNoLongerHost}`);
    if (!phase1.guestSawHostDisconnect) throw new Error("guest did not see the host disconnect");
    if (!phase1.guestBecameHost) throw new Error("host did not migrate to the guest");
    if (!phase1.hostStillInMissionWhileCut) throw new Error("host left the mission screen while cut");
    if (phase1.hostRetriesWhileOffline < 2) throw new Error(`host did not retry while offline (${phase1.hostRetriesWhileOffline})`);
    if (!phase1.hostSamePlayer || !phase1.hostSameHero) throw new Error("host did not return as the same player and hero");
    if (!phase1.hostRejoinedFlag) throw new Error("host mission.start was not marked as a rejoin");
    if (!phase1.hostNoLongerHost) throw new Error("host jumped back to host after reconnecting");
    if (!phase1.guestSeesHostConnected) throw new Error("guest does not see the host connected again");
    if (phase1.gapAtReturn > 120) throw new Error(`host did not rejoin beside the guest (gap ${phase1.gapAtReturn} px)`);
    if (phase1.hostSnapshotsIn600ms < 3) throw new Error(`host gets no snapshots (${phase1.hostSnapshotsIn600ms}/0.6 s)`);
    if (phase1.hostStepLeftPx > -15) throw new Error(`host did not move with input (${phase1.hostStepLeftPx} px)`);

    // ---- 2. Both players lose the network at the same time for ~6.5 s.
    const before2H = meOf(await state(host.page));
    const before2G = meOf(await state(guest.page));
    const tBoth = Date.now();
    hostProxy.cut();
    guestProxy.cut();
    const bothOff = await waitUntil([host.page, guest.page], ([h, g]) => h?.net?.status === "reconnecting" && g?.net?.status === "reconnecting", 6000, 80);
    if (!bothOff.ok) throw new Error("both players did not notice the network cut");
    await shot(host.page, "outage_both_host_offline.png");
    await shot(guest.page, "outage_both_guest_offline.png");
    while (Date.now() - tBoth < 6500) await sleep(100);
    const cutRetries = [Number((await stateSafe(host.page))?.net?.reconnects ?? 0), Number((await stateSafe(guest.page))?.net?.reconnects ?? 0)];
    const tBothBack = Date.now();
    hostProxy.restore();
    guestProxy.restore();
    const back2 = await waitUntil([host.page, guest.page], ([h, g]) => {
      const hm = meOf(h);
      const gm = meOf(g);
      return h?.screen === "mp_mission" && h.active && h.net?.status === "connected" && hm.id === before2H.id
        && g?.screen === "mp_mission" && g.active && g.net?.status === "connected" && gm.id === before2G.id
        && hm.players === 2 && gm.players === 2 && hm.otherConnected === true && gm.otherConnected === true;
    }, 20000, 150);
    if (!back2.ok) throw new Error("both players did not come back after the shared cut");
    await sleep(1400);
    const h2 = await state(host.page);
    const g2 = await state(guest.page);
    const hm2 = meOf(h2);
    const gm2 = meOf(g2);
    const snaps2 = [await snapshotsIn(host.page, 600), await snapshotsIn(guest.page, 600)];
    await stepLeft(host.page);
    const hm2Moved = meOf(await state(host.page));
    const phase2 = {
      offlineSeconds: round1((tBothBack - tBoth) / 1000),
      hostRetries: cutRetries[0],
      guestRetries: cutRetries[1],
      rejoinedAfterRestoreMs: back2.at - tBothBack,
      hostSamePlayer: hm2.id === before2H.id,
      guestSamePlayer: gm2.id === before2G.id,
      hostSameHero: hm2.heroId === before2H.heroId,
      guestSameHero: gm2.heroId === before2G.heroId,
      hostRejoinedFlag: Boolean(h2.net?.startPayload?.rejoined),
      guestRejoinedFlag: Boolean(g2.net?.startPayload?.rejoined),
      hostXAtReturn: Math.round(hm2.x),
      guestXAtReturn: Math.round(gm2.x),
      gapAtReturn: Math.round(Math.abs(gm2.x - hm2.x)),
      hostSnapshotsIn600ms: snaps2[0],
      guestSnapshotsIn600ms: snaps2[1],
      hostStepLeftPx: Math.round(hm2Moved.x - hm2.x),
      hostIdAfter: String(h2.net?.room?.hostId || ""),
      guestId: gm2.id,
      missionSeed: Number(h2?.data?.seed ?? 0),
      sameMission: Number(h2?.data?.seed ?? 0) === seed && Number(g2?.data?.seed ?? 0) === seed,
      hostMissionState: h2?.data?.mission?.state ?? "",
      guestMissionState: g2?.data?.mission?.state ?? "",
      hostToasts: (h2?.data?.toasts || []).slice(-5),
      guestToasts: (g2?.data?.toasts || []).slice(-5),
      hostEvents: (h2?.data?.lastEvents || []).map((e) => e.type).filter((t) => String(t).startsWith("player_")),
    };
    log(`outage both cut: offline ${phase2.offlineSeconds} s, both back ${phase2.rejoinedAfterRestoreMs} ms after restore, gap ${phase2.gapAtReturn} px, snaps ${snaps2.join("/")}, hostId ${phase2.hostIdAfter}`);
    if (!phase2.hostSamePlayer || !phase2.guestSamePlayer) throw new Error("a player came back with a new id after the shared cut");
    if (!phase2.hostSameHero || !phase2.guestSameHero) throw new Error("a hero changed after the shared cut");
    if (!phase2.hostRejoinedFlag || !phase2.guestRejoinedFlag) throw new Error("a mission.start was not marked as a rejoin");
    if (!phase2.sameMission) throw new Error("the shared cut landed in another mission");
    if (phase2.hostMissionState !== "active" || phase2.guestMissionState !== "active") throw new Error("the mission is not active for both players");
    if (phase2.gapAtReturn > 120) throw new Error(`players are not beside each other after the shared cut (gap ${phase2.gapAtReturn} px)`);
    if (phase2.hostSnapshotsIn600ms < 3 || phase2.guestSnapshotsIn600ms < 3) throw new Error("a player gets no snapshots after the shared cut");
    if (phase2.hostStepLeftPx > -15) throw new Error(`host did not move with input after the shared cut (${phase2.hostStepLeftPx} px)`);
    return {
      method: "both browsers behind their own local proxies; host cut 8 s inside grace (guest becomes host), then both cut 6.5 s at once",
      missionSeed: seed,
      hostPlayer: startH.id,
      guestPlayer: startG.id,
      phase1_hostCut: phase1,
      phase2_bothCut: phase2,
    };
  } finally {
    hostProxy.restore();
    guestProxy.restore();
    await hostProxy.close().catch(() => {});
    await guestProxy.close().catch(() => {});
  }
}

// ---------------------------------------------------------------------------
// Scenario: local server restart mid-mission (local only)
// ---------------------------------------------------------------------------

function spawnLocalServer(repo, port) {
  const child = spawn(process.execPath, ["dist/server/src/index.js"], {
    cwd: join(repo, "server"),
    env: { ...process.env, PORT: String(port), ALLOWED_ORIGINS: `http://localhost:${port}`, POC_STATIC_DIR: "../client/build/web" },
    stdio: ["ignore", "pipe", "pipe"],
  });
  child.logs = [];
  const onData = (d) => {
    for (const line of String(d).split("\n")) {
      const t = line.trim();
      if (t) child.logs.push(t);
    }
  };
  child.stdout.on("data", onData);
  child.stderr.on("data", onData);
  return child;
}

function stopServer(child) {
  return new Promise((resolve) => {
    if (!child || child.exitCode !== null) return resolve();
    const timer = setTimeout(() => {
      try { child.kill("SIGKILL"); } catch { /* ignore */ }
    }, 3000);
    child.once("exit", () => { clearTimeout(timer); resolve(); });
    try { child.kill("SIGTERM"); } catch { clearTimeout(timer); resolve(); }
  });
}

function serverMessages(child, pattern) {
  const out = [];
  for (const line of child?.logs || []) {
    try {
      const d = JSON.parse(line);
      if (pattern.test(String(d.message || ""))) {
        out.push({ time: String(d.time || ""), message: d.message, playerId: d.playerId, roomCode: d.roomCode, resumed: d.resumed, heroId: d.heroId, code: d.code });
      }
    } catch { /* not a JSON log line */ }
  }
  return out;
}

async function waitHealth(port, ms = 25000) {
  const t0 = Date.now();
  while (Date.now() - t0 < ms) {
    try {
      const r = await fetch(`http://localhost:${port}/healthz`);
      if (r.ok) { await r.json(); return true; }
    } catch { /* not up yet */ }
    await sleep(200);
  }
  throw new Error(`server on port ${port} did not become healthy`);
}

async function scenarioRestart(browser) {
  if (!REPO_DIR) throw new Error("restart: pass --repo=<project folder>");
  const port = RESTART_PORT;
  const url = `http://localhost:${port}/`;
  let alive = false;
  try {
    const probe = await fetch(`http://localhost:${port}/healthz`).then(() => true, () => false);
    if (probe) throw new Error(`port ${port} is already serving; pass another --port`);
  } catch (e) {
    if (String(e.message).includes("already serving")) throw e;
  }
  let server1 = spawnLocalServer(REPO_DIR, port);
  let server2 = null;
  try {
    await waitHealth(port);
    let host = await openHost(browser, { url });
    let guest = await openGuest(browser, { url, room: host.room });
    const oldRoom = host.room;
    await readyAndStart(host, guest);
    await walkQuiet(host, guest);
    const beforeH = meOf(await state(host.page));
    const beforeG = meOf(await state(guest.page));
    log(`restart: mission running in room ${oldRoom} (host ${beforeH.id}, guest ${beforeG.id})`);

    // Stop the server mid-mission, keep it down for 1.5 s, start it again.
    const hostLog = (msg) => log(`  [page] ${msg}`);
    host.page.on("console", (m) => { if (m.type() === "error") hostLog(m.text().slice(0, 160)); });
    const tDown = Date.now();
    await stopServer(server1);
    await sleep(1500);
    server2 = spawnLocalServer(REPO_DIR, port);
    await waitHealth(port);
    const serverUpAt = Date.now();

    // Watch both pages until they land in the multiplayer menu.
    const timelines = { host: [], guest: [] };
    const seenMenu = { host: 0, guest: 0 };
    while (Date.now() - tDown < 35000) {
      for (const [key, page] of [["host", host.page], ["guest", guest.page]]) {
        if (seenMenu[key]) continue;
        const s = await stateSafe(page);
        const text = s?.screen === "multiplayer" ? `${s.data?.statusText || ""}|${s.net?.status || ""}` : `screen:${s?.screen || "?"}/${s?.net?.status || "?"}`;
        const tl = timelines[key];
        if (tl.length === 0 || tl[tl.length - 1].text !== text) tl.push({ t: Date.now() - tDown, text });
        if (s?.screen === "multiplayer" && s.data) seenMenu[key] = Date.now();
      }
      if (seenMenu.host && seenMenu.guest) break;
      await sleep(100);
    }
    if (!seenMenu.host || !seenMenu.guest) throw new Error("a client did not return to the party menu after the server restart");
    await sleep(1600);
    const failH = await state(host.page);
    const failG = await state(guest.page);
    await shot(host.page, "restart_host_menu.png");
    await shot(guest.page, "restart_guest_menu.png");

    // Recovery: host creates a new party; guest types the new code and joins.
    await clickButton(host.page, "create_party", "host");
    const lobbyNew = await waitFor(host.page, (s) => s.screen === "lobby", 25000, "the new lobby", "host");
    const newRoom = String(lobbyNew.data?.roomCode || "");
    if (!newRoom) throw new Error("host did not get a new room code after the restart");
    await waitFor(guest.page, (s) => s.screen === "multiplayer" && s.net?.status === "connected" && s.data?.buttons?.join_party, 20000, "the guest menu online", "guest");
    await typeRoomCode(guest.page, newRoom, "guest(restart)");
    await clickButton(guest.page, "join_party", "guest(restart)");
    const lobbyJoined = await waitFor(guest.page, (s) => s.screen === "lobby" && (s.data?.players || []).length === 2, 25000, "the new party of two", "guest");
    await waitFor(host.page, (s) => s.screen === "lobby" && (s.data?.players || []).length === 2, 15000, "the host to see two players in the new party", "host");
    const newHostPlayers = playerList(await state(host.page)).length ? (await state(host.page)).data.players.map((p) => ({ name: p.name, host: p.isHost })) : [];
    await shot(host.page, "restart_host_new_lobby.png");

    const rec = {
      method: "local server spawned by this check on port " + port + ", killed mid-mission, restarted 1.5 s later on the same data folder",
      roomBefore: oldRoom,
      hostPlayerBefore: beforeH.id,
      guestPlayerBefore: beforeG.id,
      serverDownMs: serverUpAt - tDown,
      hostMenuAfterMs: seenMenu.host - tDown,
      guestMenuAfterMs: seenMenu.guest - tDown,
      hostTimeline: timelines.host.slice(0, 14),
      guestTimeline: timelines.guest.slice(0, 14),
      hostAfter: {
        screen: failH?.screen ?? "",
        statusText: String(failH?.data?.statusText || ""),
        statusFits: Boolean(failH?.data?.statusFits),
        statusLines: failH?.data?.statusLines || [],
        statusLineWidth: Number(failH?.data?.statusLineWidth ?? 0),
        statusFontSize: Number(failH?.data?.statusFontSize ?? 0),
        netStatus: String(failH?.net?.status || ""),
        errorCode: String(failH?.net?.lastError?.code || ""),
        errorMessage: String(failH?.net?.lastError?.message || ""),
        roomCode: String(failH?.net?.room?.code || ""),
        roomMeta: failH?.net?.roomMeta ?? null,
      },
      guestAfter: {
        screen: failG?.screen ?? "",
        statusText: String(failG?.data?.statusText || ""),
        statusFits: Boolean(failG?.data?.statusFits),
        statusLines: failG?.data?.statusLines || [],
        statusLineWidth: Number(failG?.data?.statusLineWidth ?? 0),
        statusFontSize: Number(failG?.data?.statusFontSize ?? 0),
        netStatus: String(failG?.net?.status || ""),
        errorCode: String(failG?.net?.lastError?.code || ""),
        errorMessage: String(failG?.net?.lastError?.message || ""),
        roomCode: String(failG?.net?.room?.code || ""),
        roomMeta: failG?.net?.roomMeta ?? null,
      },
      newRoom,
      joinedNewRoom: (lobbyJoined.data?.players || []).length === 2,
      newLobbyPlayers: newHostPlayers,
      server1Messages: serverMessages(server1, /Client completed v2 handshake|Room created|Player joined room|Player disconnected/),
      server2Messages: serverMessages(server2, /Client completed v2 handshake|Room created|Player joined room|Player disconnected/),
    };
    log(`restart: clients in menu after ${rec.hostMenuAfterMs}/${rec.guestMenuAfterMs} ms; host status "${rec.hostAfter.statusText}" (${rec.hostAfter.errorCode}); guest status "${rec.guestAfter.statusText}" (${rec.guestAfter.errorCode}); new room ${newRoom} joined ${rec.joinedNewRoom}`);
    log(`restart timelines: host ${JSON.stringify(rec.hostTimeline)}; guest ${JSON.stringify(rec.guestTimeline)}`);
    if (rec.hostAfter.screen !== "multiplayer" || rec.guestAfter.screen !== "multiplayer") throw new Error("a client is not on the multiplayer menu after the restart");
    if (rec.hostAfter.errorCode !== "room_not_found" || rec.guestAfter.errorCode !== "room_not_found") throw new Error(`expected room_not_found after the restart, got host "${rec.hostAfter.errorCode}", guest "${rec.guestAfter.errorCode}"`);
    if (rec.hostAfter.roomCode !== "" || rec.guestAfter.roomCode !== "") throw new Error("a client still has the old room after the restart");
    if (Object.keys(rec.guestAfter.roomMeta || {}).length !== 0) throw new Error("the guest kept the dead room in its saved room memory");
    for (const who of ["hostAfter", "guestAfter"]) {
      const st = rec[who].statusText;
      if (!/NO PARTY EXISTS|ROOM NOT FOUND|CHECK THE 6-CHARACTER CODE|ROOM CODE/i.test(st)) throw new Error(`${who} menu does not show the room-not-found notice (got "${st}")`);
      if (!rec[who].statusFits) throw new Error(`${who} status text does not fit the status panel (lines ${JSON.stringify(rec[who].statusLines)})`);
    }
    if (rec.hostAfter.netStatus !== "connected" || rec.guestAfter.netStatus !== "connected") throw new Error("a client is not connected to the new server");
    if (!rec.newRoom || rec.newRoom === oldRoom) throw new Error("the new party does not have a fresh room code");
    if (!rec.joinedNewRoom) throw new Error("the guest could not join the new party");
    return rec;
  } finally {
    await stopServer(server2).catch(() => {});
    await stopServer(server1).catch(() => {});
  }
}

// ---------------------------------------------------------------------------
// Main
// ---------------------------------------------------------------------------

const SCENARIOS = {
  ingrace: scenarioIngrace,
  timeout: scenarioTimeout,
  rapidreload: scenarioRapidReload,
  dropin: scenarioDropin,
  outage: scenarioOutage,
  restart: scenarioRestart,
};

const summary = { at: new Date().toISOString(), url: URL_BASE, scenarioArg: SCENARIO, scenarios: {}, notes: [] };
const wanted = SCENARIO === "all" ? Object.keys(SCENARIOS) : SCENARIO.split(",").map((s) => s.trim()).filter(Boolean);
let failed = false;
for (const name of wanted) {
  if (!SCENARIOS[name]) {
    failed = true;
    summary.scenarios[name] = { ok: false, error: `unknown scenario "${name}" (known: ${Object.keys(SCENARIOS).join(", ")})` };
    log(`SCENARIO ${name}: FAILED - unknown scenario`);
    continue;
  }
  const browser = await chromium.launch({ headless: true });
  const t0 = Date.now();
  try {
    const rec = await SCENARIOS[name](browser);
    rec.ok = true;
    rec.seconds = round1((Date.now() - t0) / 1000);
    summary.scenarios[name] = rec;
    log(`SCENARIO ${name}: OK (${rec.seconds} s)`);
  } catch (e) {
    failed = true;
    const msg = String(e?.message ?? e);
    summary.scenarios[name] = { ok: false, seconds: round1((Date.now() - t0) / 1000), error: msg };
    log(`SCENARIO ${name}: FAILED - ${msg}`);
  } finally {
    await browser.close().catch(() => {});
  }
}
summary.ok = !failed;
if (JSON_OUT) writeFileSync(JSON_OUT, JSON.stringify(summary, null, 2));
for (const n of summary.notes) log(`note: ${n}`);
log(failed ? "RESULT: FAILED" : "RESULT: OK");
process.exit(failed ? 1 : 0);
