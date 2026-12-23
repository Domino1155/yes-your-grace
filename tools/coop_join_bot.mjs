// QA helper (not shipped): joins an existing online room over the real
// WebSocket protocol v2, picks a hero, readies up and then sends simple
// inputs. Used to measure the browser client in a real two-player room
// without a second browser tab (background tabs do not render).
//
// Usage: node tools/coop_join_bot.mjs <roomCode> [name] [heroId] [idle|active] [wsUrl] [origin]
import WebSocket from "../server/node_modules/ws/index.js";

const code = String(process.argv[2] || "").toUpperCase();
const name = String(process.argv[3] || "BotPal");
const hero = String(process.argv[4] || "templar");
const mode = String(process.argv[5] || "idle");
const wsUrl = String(process.argv[6] || "ws://127.0.0.1:3000/ws");
const origin = String(process.argv[7] || "http://127.0.0.1:3000");
if (!code) {
  console.error("room code required");
  process.exit(1);
}
const ws = new WebSocket(wsUrl, "realmbreakers.v2", { origin, handshakeTimeout: 5000 });
let seq = 0;
let joined = false;
let selected = false;
let started = false;

ws.on("open", () => {
  ws.send(JSON.stringify({ type: "hello", protocol: 2, name, client: "coop-join-bot" }));
});
ws.on("message", (data) => {
  let m;
  try {
    m = JSON.parse(data.toString("utf8"));
  } catch {
    return;
  }
  if (m.type === "welcome") {
    ws.send(JSON.stringify({ type: "room.join", code }));
  } else if (m.type === "room.state") {
    if (!joined) {
      joined = true;
      console.log("joined", code, "players", (m.room?.players || []).length);
    }
    if (!selected) {
      selected = true;
      ws.send(JSON.stringify({ type: "lobby.selectHero", heroId: hero }));
      setTimeout(() => ws.send(JSON.stringify({ type: "lobby.ready", ready: true })), 250);
    }
  } else if (m.type === "mission.start") {
    started = true;
    console.log("mission started", m.missionId || "", "players", (m.players || []).length);
  } else if (m.type === "error") {
    console.error("error", m.code, m.message);
  }
});
setInterval(() => {
  if (!started || ws.readyState !== WebSocket.OPEN) return;
  seq += 1;
  const move = mode === "active" ? 1 : 0;
  ws.send(JSON.stringify({
    type: "input", seq, move,
    aimX: mode === "active" ? 560 : 320, aimY: 292,
    jump: false, primary: false, ability: false, potion: false, interact: false, revive: false,
  }));
}, 50);
ws.on("close", () => {
  console.log("closed");
  process.exit(0);
});
ws.on("error", (err) => {
  console.error("ws error", err.message);
  process.exit(1);
});
