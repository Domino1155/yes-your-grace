// Two-player live co-op check for the hosted game (Playwright).
//
// Opens the hosted link as two real browser players (host: Archer, guest:
// Templar), creates a party, joins it through the invite link, starts Mission 1
// (skips the intro cutscene), checks the mid-mission rejoin:
//   1. RELOAD: the guest reloads the page while the host walks on. The guest
//      must come back to the same hero in the running mission, beside the host.
//   2. CONNECTION LOSS: the guest browser's network is cut for longer than the
//      45 s server grace window. All guest traffic goes through a local HTTP
//      proxy owned by this script; the proxy closes every open tunnel and
//      refuses new tunnels, so the guest's real WebSocket closes and the guest
//      page keeps retrying its connection (no test hook, tab not paused). Once
//      the server drops the old guest session, the proxy accepts traffic
//      again; the next retry reaches the server and the guest drops into the
//      running mission with the same hero, beside the host.
// Then both heroes walk to the first camp, and the script prints the frame
// rate and draw calls for both players. Exits with 1 when a check fails.
//
// Usage (once: install Playwright with Chromium, for example in a temp folder):
//   npm i playwright && npx playwright install chromium
//   node tools/live_coop_check.mjs --url=https://yes-your-grace-coop.fly.dev/
//   node tools/live_coop_check.mjs --seconds=8 --headed --json=/tmp/coop.json
//
// Options:
//   --url=<link>       game link (default https://yes-your-grace-coop.fly.dev/)
//   --seconds=<n>      sample seconds at spawn and in the camp (default 5)
//   --headed           show the browser windows (default headless)
//   --keep             leave the browser open at the end (for a look)
//   --json=<file>      write the full summary JSON to this file
//   --no-rejoin        skip the reload and connection-loss rejoin checks
//
// What it reads from each page: window.__realmbreakers = { screen, data, perf, net }.
// perf = { fps, drawCalls, primitives, processMs, physicsMs, publishMs }.
//
// Note on one machine: two WebGL pages are slower than one page, and a page in
// a background tab stops rendering (requestAnimationFrame 0/s). The script
// prints the measured rAF rate of each page; if a page is hidden it warns that
// its fps is not valid.
import http from "node:http";
import net from "node:net";
import { writeFileSync } from "node:fs";

const args = Object.fromEntries(
  process.argv.slice(2).map((a) => {
    const m = a.match(/^--([^=]+)=(.*)$/);
    return m ? [m[1], m[2]] : [a.replace(/^--/, ""), "true"];
  }),
);
const URL_BASE = String(args.url ?? "https://yes-your-grace-coop.fly.dev/");
const SAMPLE_SECONDS = Number(args.seconds ?? 5);
const HEADED = args.headed === "true";
const KEEP = args.keep === "true";
const JSON_OUT = args.json ? String(args.json) : "";
const REJOIN = args["no-rejoin"] !== "true";
const VIEW = { width: 936, height: 659 };
const CAMP = { hostX: 1245, guestX: 1305 };
// The first wave (forest_trail_1) arms at x = 780; the rejoin checks stay left of it.
const QUIET = { hostX: 190, guestX: 230, reloadHostX: 400, dropHostX: 640 };
const LOGICAL = { w: 640, h: 360 };
// Connection-loss check. The server drops a disconnected player after the 45 s
// reconnect grace; the client keeps retrying for 55 s after the first failure.
const GRACE_SECONDS = 45;
const RETRY_AFTER_GRACE_MS = 2400;

let chromium;
try {
  ({ chromium } = await import("playwright"));
} catch {
  console.error("Playwright is not installed. Run: npm i playwright && npx playwright install chromium");
  process.exit(2);
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const log = (...a) => console.log(...a);

function state(page) {
  return page.evaluate(() => (window.__realmbreakers ? JSON.parse(JSON.stringify({
    screen: window.__realmbreakers.screen,
    active: window.__realmbreakers.data?.active ?? false,
    data: window.__realmbreakers.data ?? null,
    perf: window.__realmbreakers.perf ?? null,
    net: window.__realmbreakers.net ?? null,
  })) : null));
}

/** Player id, hero and x of the page's local hero, and the connected state of the other player. */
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
  const s = await state(page);
  const b = s?.data?.buttons?.[key];
  if (!b) throw new Error(`${who}: no button "${key}" on screen "${s?.screen}" (has: ${Object.keys(s?.data?.buttons || {}).join(", ")})`);
  await clickLogical(page, b.x + b.w / 2, b.y + b.h / 2);
  await sleep(650);
}

/** Waits until the loading gate is gone: clicks ENTER when the gate asks for it. */
async function enterGame(page, who) {
  for (let i = 0; i < 140; i += 1) {
    const s = await state(page);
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
    const s = await state(page);
    if (s && pred(s)) return s;
    await sleep(250);
  }
  throw new Error(`${who}: timeout waiting for ${what}`);
}

function stats(values) {
  const a = values.filter((v) => typeof v === "number" && Number.isFinite(v)).sort((x, y) => x - y);
  if (a.length === 0) return null;
  const q = (p) => a[Math.min(a.length - 1, Math.floor(a.length * p))];
  const r = (v) => Math.round(v * 10) / 10;
  const mean = a.reduce((x, y) => x + y, 0) / a.length;
  return { n: a.length, median: r(q(0.5)), mean: r(mean), p10: r(q(0.1)), p90: r(q(0.9)), min: r(a[0]), max: r(a[a.length - 1]) };
}

/** Samples perf and the requestAnimationFrame rate on both pages for ms. */
async function sample(pages, ms) {
  for (const p of pages) {
    await p.evaluate(() => {
      const rec = { perf: [], raf: 0, on: true };
      window.__coopRec = rec;
      const tick = () => {
        if (!rec.on) return;
        rec.raf += 1;
        window.__coopRaf = requestAnimationFrame(tick);
      };
      window.__coopRaf = requestAnimationFrame(tick);
      rec.iv = setInterval(() => {
        const s = window.__realmbreakers;
        if (s && s.perf) rec.perf.push({ ...s.perf });
      }, 100);
    });
  }
  await sleep(ms);
  const out = [];
  for (const p of pages) {
    out.push(await p.evaluate(() => {
      const rec = window.__coopRec;
      rec.on = false;
      cancelAnimationFrame(window.__coopRaf);
      clearInterval(rec.iv);
      const d = window.__realmbreakers;
      const cam = d?.data?.camera?.x ?? 0;
      const alive = (d?.data?.enemies || []).filter((e) => e.alive);
      return {
        perf: rec.perf,
        rafPerSec: rec.raf,
        vis: document.visibilityState,
        local: d?.data?.local ? { x: Math.round(d.data.local.x), hp: Math.round(d.data.local.hp), downed: Boolean(d.data.local.downed) } : null,
        enemiesAlive: alive.length,
        enemiesVisible: alive.filter((e) => Math.abs(e.renderX - cam) < 320).length,
        enemyIds: alive.map((e) => String(e.id)),
        mission: d?.data?.mission ?? null,
      };
    }));
  }
  return out;
}

function fmtPerf(label, who, s) {
  const fps = stats(s.perf.map((x) => x.fps));
  const dc = stats(s.perf.map((x) => x.drawCalls));
  const prim = stats(s.perf.map((x) => x.primitives));
  const proc = stats(s.perf.map((x) => x.processMs));
  const pub = stats(s.perf.map((x) => x.publishMs));
  const line = `${label.padEnd(6)} ${who.padEnd(14)} fps ${fps?.median ?? "-"} (${fps?.min ?? "-"}–${fps?.max ?? "-"}), `
    + `draw calls ${dc?.median ?? "-"} (${dc?.min ?? "-"}–${dc?.max ?? "-"}), primitives ${prim?.median ?? "-"}, `
    + `process ${proc?.median ?? "-"} ms, publish ${pub?.median ?? "-"} ms, rAF ${s.rafPerSec}/${Math.round(SAMPLE_SECONDS)} s, page ${s.vis}`;
  log(line);
  return { fps, drawCalls: dc, primitives: prim, processMs: proc, publishMs: pub, rafPerSec: s.rafPerSec, visibility: s.vis };
}

/** Holds D on a page until its local hero reaches targetX (Space hops when stuck). */
async function walkRight(page, who, targetX, timeoutMs = 12000) {
  await page.keyboard.down("KeyD");
  const t0 = Date.now();
  let lastX = -1e9;
  let lastT = Date.now();
  let reached = false;
  try {
    while (Date.now() - t0 < timeoutMs) {
      const s = await state(page);
      if (!s || !s.data || s.screen !== "mp_mission") {
        await sleep(80);
        continue;
      }
      const x = Number(s.data.local.x);
      if (x >= targetX) {
        reached = true;
        break;
      }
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
  const s = await state(page);
  const x = Number(s?.data?.local?.x ?? 0);
  if (!reached) log(`note: ${who} walk to ${targetX} timed out at x ${Math.round(x)}`);
  return x;
}

/** Waits until a page is back in the running online mission. */
async function waitForMission(page, who, ms = 30000) {
  return waitFor(page, (s) => s.screen === "mp_mission" && s.active && s.data?.mission?.state === "active" && s.net?.status === "connected", ms, "the running mission", who);
}

/** Number of new snapshots the page received in ms. */
async function snapshotsIn(page, ms = 600) {
  const a = await state(page);
  await sleep(ms);
  const b = await state(page);
  return Number(b?.data?.snapshots ?? 0) - Number(a?.data?.snapshots ?? 0);
}

/**
 * Local HTTP proxy for the guest browser. During the connection-loss check the
 * proxy cuts the guest's network: it destroys every open tunnel and refuses
 * new tunnels until restored. The guest's WebSocket then closes and its
 * reconnect attempts fail at the network level, while the host stays direct.
 */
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

/**
 * Mid-mission rejoin checks on the Fly link:
 *   reload    - the guest reloads the page while the host walks on.
 *   reconnect - the guest's network is cut past the server's 45 s grace while
 *               the host walks on, then comes back.
 * Both must bring the guest back beside the host in the same running mission
 * with the same hero. Within the grace the guest keeps its player id; after
 * the grace it joins again through the saved room code (new player id).
 */
async function checkRejoins(host, guest, proxy, summary) {
  // Walk both to a quiet part of the trail (before the first wave trigger at x 780).
  await host.bringToFront();
  await Promise.all([walkRight(host, "host", QUIET.hostX, 6000), walkRight(guest, "guest", QUIET.guestX, 6000)]);
  await sleep(900);
  const quietH = meOf(await state(host));
  const quietG = meOf(await state(guest));
  log(`quiet trail spot: host x ${Math.round(quietH.x)}, guest x ${Math.round(quietG.x)}`);

  // ---- 1. Page reload mid-mission -------------------------------------------------
  {
    const reloadErr = guard(guest.reload({ waitUntil: "load", timeout: 90000 }));
    await sleep(700);
    // The party walks on while the guest's page reloads.
    const hostAtReturn = await walkRight(host, "host", QUIET.reloadHostX, 9000);
    const err = await reloadErr;
    if (err) throw new Error(`guest reload failed: ${err}`);
    const screenAfterEnter = await enterGame(guest, "guest(reload)");
    const gs = await waitForMission(guest, "guest(reload)", 40000);
    await sleep(1600);
    const h = await state(host);
    const g = await state(guest);
    const hm = meOf(h);
    const gm = meOf(g);
    const snaps = await snapshotsIn(guest, 600);
    const rec = {
      method: "page reload (F5) on the guest tab",
      screenAfterEnter,
      guestPlayerBefore: quietG.id,
      guestPlayerAfter: gm.id,
      samePlayer: gm.id === quietG.id,
      heroBefore: quietG.heroId,
      heroAfter: gm.heroId,
      sameHero: gm.heroId === quietG.heroId,
      hostXBefore: Math.round(quietH.x),
      hostXAtReturn: Math.round(hm.x),
      guestXAtReturn: Math.round(gm.x),
      gapAtReturn: Math.round(Math.abs(gm.x - hm.x)),
      hostMovedDuringReload: Math.round(hm.x - quietH.x),
      guestSnapshotsIn600ms: snaps,
      rejoinedFlag: Boolean(g.net?.startPayload?.rejoined),
      guestMissionState: gs?.data?.mission?.state ?? "",
      hostSeesGuestConnected: hm.otherConnected === true && hm.otherId === gm.id,
      hostSeesTwoPlayers: hm.players === 2,
    };
    summary.reload = rec;
    log(`reload: guest back in mission ${gm.id} (${gm.heroId}) at x ${rec.guestXAtReturn}, host x ${rec.hostXAtReturn}, gap ${rec.gapAtReturn} px; host moved ${rec.hostMovedDuringReload} px during the reload; ${snaps} snapshots/0.6 s; rejoined flag ${rec.rejoinedFlag}`);
    if (!rec.samePlayer) throw new Error(`reload: guest came back as a new player (${rec.guestPlayerBefore} -> ${rec.guestPlayerAfter})`);
    if (!rec.sameHero) throw new Error(`reload: guest hero changed (${rec.heroBefore} -> ${rec.heroAfter})`);
    if (rec.hostMovedDuringReload < 150) throw new Error(`reload: host did not move on during the reload (${rec.hostMovedDuringReload} px)`);
    if (!rec.guestMissionState || rec.guestMissionState !== "active") throw new Error(`reload: guest is not in an active mission (${rec.guestMissionState})`);
    if (!rec.hostSeesGuestConnected || !rec.hostSeesTwoPlayers) throw new Error("reload: host does not see the guest connected");
    if (rec.guestSnapshotsIn600ms < 3) throw new Error(`reload: guest gets no snapshots (${rec.guestSnapshotsIn600ms}/0.6 s)`);
    if (rec.gapAtReturn > 120) throw new Error(`reload: guest did not rejoin at the party's position (gap ${rec.gapAtReturn} px)`);
    if (!rec.rejoinedFlag) throw new Error("reload: mission.start was not marked as a rejoin");
  }

  // ---- 2. Connection loss mid-mission (real network cut past the grace) -----------
  {
    const beforeH = meOf(await state(host));
    const beforeGS = await state(guest);
    const beforeG = meOf(beforeGS);
    const seedBefore = Number(beforeGS?.data?.seed ?? 0);
    const method = "real network cut: the guest browser goes through a local proxy; every tunnel is closed and new tunnels are refused until the server grace window has ended";
    if (proxy.stats.tunnels < 1 || proxy.stats.active < 1) {
      throw new Error("reconnect: the guest browser did not send its traffic through the proxy");
    }
    const proxyTunnelsBeforeCut = proxy.stats.tunnels;
    const proxyActiveBeforeCut = proxy.stats.active;

    // Cut the guest's network: close every open tunnel (its WebSocket and page
    // connection) and refuse new tunnels. The guest tab is not paused: the
    // client keeps retrying its connection every 0.8 s while the cut lasts.
    const tOff = Date.now();
    proxy.cut();
    let sawDisconnect = false;
    let hostDuringOfflineX = beforeH.x;
    let graceExpiredSeen = false;
    let graceExpiredAt = 0;
    let reconnectsAtGrace = 0;
    let stillReconnectingBeforeRestore = false;
    let reconnectsBeforeRestore = 0;
    let rejectedBeforeRestore = 0;
    let tRestore = 0;
    try {
      let noticed = false;
      while (Date.now() - tOff < 5000) {
        const gs = await state(guest);
        if (gs?.net && gs.net.status !== "connected") {
          noticed = true;
          break;
        }
        await sleep(40);
      }
      if (!noticed) throw new Error("reconnect: the guest did not notice the network cut");
      // The server sees the socket close; the host must see the guest disconnected.
      while (Date.now() - tOff < 8000) {
        const hm = meOf(await state(host));
        if (hm.otherId === beforeG.id && hm.otherConnected === false) {
          sawDisconnect = true;
          break;
        }
        await sleep(120);
      }
      if (!sawDisconnect) throw new Error("reconnect: the host never saw the guest disconnect");
      // The party walks on while the guest is offline.
      hostDuringOfflineX = await walkRight(host, "host", QUIET.dropHostX, 9000);
      // Wait for the server to drop the old guest session (the 45 s grace ends),
      // then keep the cut for RETRY_AFTER_GRACE_MS more so the browser retries
      // after the grace window too.
      while (Date.now() - tOff < 52000) {
        const hm = meOf(await state(host));
        if (!graceExpiredSeen && hm.players === 1 && hm.otherId === "") {
          graceExpiredSeen = true;
          graceExpiredAt = Date.now();
          reconnectsAtGrace = Number((await state(guest))?.net?.reconnects ?? 0);
        }
        if (graceExpiredSeen && Date.now() - graceExpiredAt >= RETRY_AFTER_GRACE_MS) break;
        await sleep(200);
      }
      if (!graceExpiredSeen) throw new Error("reconnect: the server did not drop the old guest session during the cut");
      const gc = await state(guest);
      stillReconnectingBeforeRestore = gc?.screen === "mp_mission" && gc?.active === true && gc?.net?.status === "reconnecting";
      reconnectsBeforeRestore = Number(gc?.net?.reconnects ?? 0);
      rejectedBeforeRestore = proxy.stats.rejected;
    } finally {
      // Let the guest's network work again: the next retry reaches the server.
      tRestore = Date.now();
      proxy.restore();
    }
    const offlineMs = tRestore - tOff;
    // Wait for the next retry to reach the server and drop the guest back in.
    const tWait = Date.now();
    let tWelcome = 0;
    let back = false;
    while (Date.now() - tWait < 20000) {
      const gs = await state(guest);
      if (!tWelcome && gs?.net?.status === "connected") tWelcome = Date.now();
      const gmNow = meOf(gs);
      const hm = meOf(await state(host));
      if (
        gs && gs.screen === "mp_mission" && gs.active && gs.net?.status === "connected"
        && gmNow.id !== "" && gmNow.id !== beforeG.id
        && hm.players === 2 && hm.otherId === gmNow.id && hm.otherConnected === true
      ) {
        back = true;
        break;
      }
      await sleep(150);
    }
    const rejoinAt = Date.now();
    await sleep(1400);
    const h = await state(host);
    const g = await state(guest);
    const hm = meOf(h);
    const gm = meOf(g);
    const snaps = await snapshotsIn(guest, 600);
    // The rejoined guest can move at once (short step left, away from the wave trigger).
    await guest.bringToFront();
    await guest.keyboard.down("KeyA");
    await sleep(260);
    await guest.keyboard.up("KeyA");
    await sleep(300);
    const gmMoved = meOf(await state(guest));
    const rec = {
      method,
      proxyTunnelsBeforeCut,
      proxyActiveBeforeCut,
      proxyRejectedWhileOffline: rejectedBeforeRestore,
      sawDisconnect,
      graceExpiredSeen,
      graceExpiredAfterSeconds: Math.round((graceExpiredAt - tOff) / 100) / 10,
      offlineSeconds: Math.round(offlineMs / 100) / 10,
      guestStillReconnectingBeforeRestore: stillReconnectingBeforeRestore,
      guestReconnectsAtGrace: reconnectsAtGrace,
      guestReconnectsBeforeRestore: reconnectsBeforeRestore,
      guestReconnectsTotal: Number(g.net?.reconnects ?? 0),
      welcomeAfterRestoreMs: tWelcome ? tWelcome - tRestore : null,
      rejoinAfterRestoreMs: back ? rejoinAt - tRestore : null,
      guestPlayerBefore: beforeG.id,
      guestPlayerAfter: gm.id,
      newPlayerAfterGrace: gm.id !== "" && gm.id !== beforeG.id,
      heroBefore: beforeG.heroId,
      heroAfter: gm.heroId,
      sameHero: gm.heroId === beforeG.heroId,
      missionSeedBefore: seedBefore,
      missionSeedAfter: Number(g?.data?.seed ?? 0),
      sameMission: Number(g?.data?.seed ?? 0) === seedBefore,
      guestMissionState: g?.data?.mission?.state ?? "",
      guestXBeforeOffline: Math.round(beforeG.x),
      hostXBeforeOffline: Math.round(beforeH.x),
      hostXAtReturn: Math.round(hm.x),
      guestXAtReturn: Math.round(gm.x),
      gapAtReturn: Math.round(Math.abs(gm.x - hm.x)),
      hostMovedDuringOffline: Math.round(hostDuringOfflineX - beforeH.x),
      guestStepLeftPx: Math.round(gmMoved.x - gm.x),
      guestSnapshotsIn600ms: snaps,
      rejoinedFlag: Boolean(g.net?.startPayload?.rejoined),
      hostSeesGuestConnected: hm.otherConnected === true && hm.otherId === gm.id,
      hostSeesTwoPlayers: hm.players === 2,
    };
    summary.reconnect = rec;
    log(`reconnect (${method}): guest offline ${rec.offlineSeconds} s; grace ended after ${rec.graceExpiredAfterSeconds} s; the guest retried ${rec.guestReconnectsBeforeRestore} times while offline (${rec.guestReconnectsAtGrace} before the grace ended, ${rec.proxyRejectedWhileOffline} tunnels refused); after the network came back the next retry reached the server in ${rec.welcomeAfterRestoreMs ?? "-"} ms and the guest was back in the mission ${rec.rejoinAfterRestoreMs ?? "-"} ms later as new player ${gm.id} (${gm.heroId}) at x ${rec.guestXAtReturn}, host x ${rec.hostXAtReturn}, gap ${rec.gapAtReturn} px; host moved ${rec.hostMovedDuringOffline} px while the guest was offline; ${snaps} snapshots/0.6 s; step ${rec.guestStepLeftPx} px; retries total ${rec.guestReconnectsTotal}`);
    if (!rec.guestStillReconnectingBeforeRestore) throw new Error("reconnect: the guest left the reconnect loop before the network came back");
    if (rec.offlineSeconds <= GRACE_SECONDS) throw new Error(`reconnect: the network came back before the grace window ended (${rec.offlineSeconds} s)`);
    if (rec.guestReconnectsBeforeRestore < 20) throw new Error(`reconnect: the guest did not keep retrying while offline (${rec.guestReconnectsBeforeRestore} retries)`);
    if (rec.guestReconnectsBeforeRestore <= rec.guestReconnectsAtGrace) throw new Error("reconnect: the guest did not retry after the grace window ended");
    if (!back) throw new Error("reconnect: the guest did not come back to the mission after the network came back");
    if (!rec.newPlayerAfterGrace) throw new Error(`reconnect: the old session came back after the grace window (${rec.guestPlayerBefore} -> ${rec.guestPlayerAfter})`);
    if (!rec.sameHero) throw new Error(`reconnect: guest hero changed (${rec.heroBefore} -> ${rec.heroAfter})`);
    if (!rec.sameMission) throw new Error(`reconnect: the guest landed in another mission (seed ${rec.missionSeedBefore} -> ${rec.missionSeedAfter})`);
    if (rec.guestMissionState !== "active") throw new Error(`reconnect: guest is not in an active mission (${rec.guestMissionState})`);
    if (!rec.hostSeesGuestConnected || !rec.hostSeesTwoPlayers) throw new Error("reconnect: host does not see the guest connected");
    if (rec.guestSnapshotsIn600ms < 3) throw new Error(`reconnect: guest gets no snapshots (${rec.guestSnapshotsIn600ms}/0.6 s)`);
    if (rec.gapAtReturn > 120) throw new Error(`reconnect: guest did not rejoin at the party's position (gap ${rec.gapAtReturn} px)`);
    if (!rec.rejoinedFlag) throw new Error("reconnect: mission.start was not marked as a rejoin");
    if (rec.hostMovedDuringOffline < 140) throw new Error(`reconnect: host did not move on while the guest was offline (${rec.hostMovedDuringOffline} px)`);
    if (rec.guestStepLeftPx > -15) throw new Error(`reconnect: rejoined guest did not move with input (${rec.guestStepLeftPx} px)`);
    if (rec.guestReconnectsTotal <= rec.guestReconnectsBeforeRestore) throw new Error("reconnect: the guest did not reconnect through its retry loop");
  }
}

/** Turns a promise rejection into a value so the main flow can keep working. */
function guard(promise) {
  return promise.then(() => "", (e) => String(e?.message ?? e));
}

async function main() {
  const summary = { url: URL_BASE, at: new Date().toISOString(), notes: [] };
  // The guest browser sends all its traffic through a local proxy; cutting the
  // proxy is the real network cut used by the connection-loss check.
  const proxy = createNetProxy();
  const proxyPort = await proxy.listen();
  const browser = await chromium.launch({ headless: !HEADED });
  const hostCtx = await browser.newContext({ viewport: VIEW });
  const guestCtx = await browser.newContext({ viewport: VIEW, proxy: { server: `http://127.0.0.1:${proxyPort}`, bypass: "<-loopback>" } });
  const host = await hostCtx.newPage();
  const guest = await guestCtx.newPage();
  let failed = false;
  try {
    // ---- Host: main menu -> MULTIPLAYER -> CREATE PARTY ----
    await host.goto(URL_BASE, { waitUntil: "load", timeout: 90000 });
    const hostScreen = await enterGame(host, "host");
    if (hostScreen !== "main_menu") throw new Error(`host: expected the main menu, got "${hostScreen}" (a resumed session?)`);
    await host.bringToFront();
    await clickButton(host, "multiplayer", "host");
    await waitFor(host, (s) => s.screen === "multiplayer" && s.net?.status === "connected" && s.data?.buttons?.create_party, 20000, "the online menu", "host");
    await clickButton(host, "create_party", "host");
    const lobby = await waitFor(host, (s) => s.screen === "lobby", 20000, "the lobby", "host");
    const room = String(lobby.data?.roomCode || "");
    if (!room) throw new Error("host: the lobby has no room code");
    summary.room = room;
    summary.hostPlayer = lobby.data?.you ?? null;
    log(`room ${room}  host ${lobby.data?.you?.playerId} (${lobby.data?.you?.heroId})  hero tip: "${lobby.data?.heroTip ?? ""}"`);

    // ---- Guest: invite link in its own browser context (own player id) ----
    const sep = URL_BASE.includes("?") ? "&" : "?";
    await guest.goto(`${URL_BASE}${sep}room=${room}`, { waitUntil: "load", timeout: 90000 });
    const guestScreen = await enterGame(guest, "guest");
    if (guestScreen !== "lobby" && guestScreen !== "multiplayer") throw new Error(`guest: expected the lobby or the join flow after the invite link, got "${guestScreen}"`);
    const gl = await waitFor(guest, (s) => s.screen === "lobby" && (s.data?.players || []).length >= 2, 20000, "the party of two", "guest");
    summary.guestPlayer = gl.data?.you ?? null;
    log(`guest ${gl.data?.you?.playerId} (${gl.data?.you?.heroId})  hero tip: "${gl.data?.heroTip ?? ""}"`);

    // ---- READY on both, START on the host, skip the cutscene on both ----
    await clickButton(host, "ready", "host");
    await clickButton(guest, "ready", "guest");
    await waitFor(host, (s) => (s.data?.players || []).length === 2 && s.data.players.every((p) => p.ready), 8000, "both players ready", "host");
    await clickButton(host, "start", "host");
    const t0 = Date.now();
    for (;;) {
      const hs = await state(host);
      const gs = await state(guest);
      if (hs.screen === "cutscene") {
        await host.evaluate(() => { (window.__realmbreakersTestQueue = window.__realmbreakersTestQueue || []).push({ op: "debug", target: "app", cmd: "skipCutscene" }); });
      }
      if (gs.screen === "cutscene") {
        await guest.evaluate(() => { (window.__realmbreakersTestQueue = window.__realmbreakersTestQueue || []).push({ op: "debug", target: "app", cmd: "skipCutscene" }); });
      }
      if (hs.screen === "mp_mission" && hs.active && gs.screen === "mp_mission" && gs.active) break;
      if (Date.now() - t0 > 40000) throw new Error(`mission did not start (host "${hs.screen}", guest "${gs.screen}")`);
      await sleep(400);
    }
    await sleep(1500);
    const start = await state(host);
    summary.mission = start.data?.mission ? { state: start.data.mission.state, wavesTotal: start.data.mission.wavesTotal } : null;
    log(`mission started: host x ${Math.round(start.data.local.x)} hp ${Math.round(start.data.local.hp)}, guest x ${Math.round((await state(guest)).data.local.x)}`);

    // ---- Spawn sample (no enemies) ----
    await host.bringToFront();
    await sleep(600);
    const spawn = await sample([host, guest], SAMPLE_SECONDS * 1000);
    summary.spawn = {
      host: fmtPerf("spawn", "host(Archer)", spawn[0]),
      guest: fmtPerf("spawn", "guest(Templar)", spawn[1]),
    };
    if (spawn.some((s) => s.rafPerSec < 5)) summary.notes.push("a page rendered almost no frames during the spawn sample (background tab?)");

    // ---- Mid-mission rejoin: page reload and connection loss ----
    if (REJOIN) await checkRejoins(host, guest, proxy, summary);

    // ---- Walk both heroes right to the first camp (D, Space hops when stuck) ----
    await host.bringToFront();
    await Promise.all([walkRight(host, "host", CAMP.hostX, 16000), walkRight(guest, "guest", CAMP.guestX, 16000)]);
    const at = await state(host);
    const atG = await state(guest);
    summary.campPositions = {
      hostX: Math.round(at.data.local.x),
      guestX: Math.round(atG.data.local.x),
    };
    log(`walked to the camp: host x ${summary.campPositions.hostX}, guest x ${summary.campPositions.guestX}`);

    // ---- Camp sample (wave 1 spawned; wait 3 s so it is on the field) ----
    await host.bringToFront();
    await sleep(3000);
    const camp = await sample([host, guest], SAMPLE_SECONDS * 1000);
    const wave = (ids, w) => ids.filter((id) => id.startsWith(w)).length;
    summary.camp = {
      host: fmtPerf("camp", "host(Archer)", camp[0]),
      guest: fmtPerf("camp", "guest(Templar)", camp[1]),
      enemiesHost: { alive: camp[0].enemiesAlive, visible: camp[0].enemiesVisible, wave1: wave(camp[0].enemyIds, "forest_trail_1_"), wave2: wave(camp[0].enemyIds, "forest_trail_2_") },
      enemiesGuest: { alive: camp[1].enemiesAlive, visible: camp[1].enemiesVisible, wave1: wave(camp[1].enemyIds, "forest_trail_1_"), wave2: wave(camp[1].enemyIds, "forest_trail_2_") },
      hostHp: camp[0].local?.hp ?? null,
      guestHp: camp[1].local?.hp ?? null,
      wavesCleared: camp[0].mission?.wavesCleared ?? null,
    };
    log(`camp enemies (host view): wave 1 = ${summary.camp.enemiesHost.wave1} alive, wave 2 = ${summary.camp.enemiesHost.wave2} alive, ${camp[0].enemiesVisible} in view; hero HP host ${summary.camp.hostHp}, guest ${summary.camp.guestHp}`);
    if (camp[0].enemiesAlive === 0) summary.notes.push("no enemies alive in the camp sample");
    if (summary.camp.enemiesHost.wave2 > 0 && summary.camp.enemiesHost.wave1 > 0) summary.notes.push("wave 2 is alive while wave 1 is alive (first-camp wave trigger)");
    if (summary.campPositions.hostX < CAMP.hostX || summary.campPositions.guestX < CAMP.guestX) failed = true;
    if (camp[0].enemiesAlive === 0 || camp[0].enemiesVisible === 0) failed = true;
    if (camp.some((s) => s.rafPerSec < 5)) summary.notes.push("a page rendered almost no frames during the camp sample (background tab?)");
  } catch (e) {
    failed = true;
    summary.error = String(e?.message ?? e);
    console.error(`ERROR: ${summary.error}`);
  } finally {
    summary.ok = !failed;
    for (const n of summary.notes) console.log(`note: ${n}`);
    if (JSON_OUT) writeFileSync(JSON_OUT, JSON.stringify(summary, null, 2));
    log(failed ? "RESULT: FAILED" : "RESULT: OK");
    if (KEEP) log("browser left open (--keep); close it to exit");
    else await browser.close();
    await proxy.close().catch(() => {});
  }
  process.exit(failed ? 1 : 0);
}

await main();
