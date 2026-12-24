// Two-player live co-op check for the hosted game (Playwright).
//
// Opens the hosted link as two real browser players (host: Archer, guest:
// Templar), creates a party, joins it through the invite link, starts Mission 1
// (skips the intro cutscene), walks both heroes to the first camp and prints
// the frame rate and draw calls for both players. Exits with 1 when a player
// does not reach the first camp with enemies.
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
//
// What it reads from each page: window.__realmbreakers = { screen, data, perf }.
// perf = { fps, drawCalls, primitives, processMs, physicsMs, publishMs }.
//
// Note on one machine: two WebGL pages are slower than one page, and a page in
// a background tab stops rendering (requestAnimationFrame 0/s). The script
// prints the measured rAF rate of each page; if a page is hidden it warns that
// its fps is not valid.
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
const VIEW = { width: 936, height: 659 };
const CAMP = { hostX: 1245, guestX: 1305 };
const LOGICAL = { w: 640, h: 360 };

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

async function main() {
  const summary = { url: URL_BASE, at: new Date().toISOString(), notes: [] };
  const browser = await chromium.launch({ headless: !HEADED });
  const hostCtx = await browser.newContext({ viewport: VIEW });
  const guestCtx = await browser.newContext({ viewport: VIEW });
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
    if (guestScreen !== "lobby") throw new Error(`guest: expected the lobby after the invite link, got "${guestScreen}"`);
    const gl = await waitFor(guest, (s) => s.screen === "lobby" && (s.data?.players || []).length >= 2, 15000, "the party of two", "guest");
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

    // ---- Walk both heroes right to the first camp (D, Space hops when stuck) ----
    await host.keyboard.down("KeyD");
    await guest.keyboard.down("KeyD");
    const walkT0 = Date.now();
    const last = { host: { x: 0, t: Date.now() }, guest: { x: 0, t: Date.now() } };
    const done = { host: false, guest: false };
    while (Date.now() - walkT0 < 16000) {
      const hs = await state(host);
      const gs = await state(guest);
      const hx = hs.data.local.x;
      const gx = gs.data.local.x;
      const now = Date.now();
      if (!done.host && hx >= CAMP.hostX) { await host.keyboard.up("KeyD"); done.host = true; }
      if (!done.guest && gx >= CAMP.guestX) { await guest.keyboard.up("KeyD"); done.guest = true; }
      if (done.host && done.guest) break;
      if (!done.host) {
        if (Math.abs(hx - last.host.x) > 2) { last.host.x = hx; last.host.t = now; }
        else if (now - last.host.t > 900) { await host.keyboard.press("Space"); last.host.t = now; await sleep(250); }
      }
      if (!done.guest) {
        if (Math.abs(gx - last.guest.x) > 2) { last.guest.x = gx; last.guest.t = now; }
        else if (now - last.guest.t > 900) { await guest.keyboard.press("Space"); last.guest.t = now; await sleep(250); }
      }
      await sleep(40);
    }
    await host.keyboard.up("KeyD").catch(() => {});
    await guest.keyboard.up("KeyD").catch(() => {});
    const at = await state(host);
    const atG = await state(guest);
    summary.campPositions = {
      seconds: Math.round((Date.now() - walkT0) / 100) / 10,
      hostX: Math.round(at.data.local.x),
      guestX: Math.round(atG.data.local.x),
    };
    log(`walked to the camp in ${summary.campPositions.seconds} s: host x ${summary.campPositions.hostX}, guest x ${summary.campPositions.guestX}`);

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
  }
  process.exit(failed ? 1 : 0);
}

await main();
