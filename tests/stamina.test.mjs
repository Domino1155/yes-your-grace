import assert from "node:assert/strict";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { loadGameData } from "../server/dist/server/src/data/loader.js";
import { computeDamage } from "../server/dist/server/src/sim/combat.js";
import { MissionSim } from "../server/dist/server/src/sim/mission.js";
import { parseClientMessageV2 } from "../server/dist/shared/protocol/v2.js";

const repoRoot = fileURLToPath(new URL("..", import.meta.url));
const data = loadGameData(path.join(repoRoot, "shared", "data"));
const DT = 1 / 30;
const RULES = data.balance.rules;

function input(o = {}) {
  return {
    seq: 1, move: 0, aimX: 0, aimY: 300, jump: false, primary: false, ability: false,
    potion: false, interact: false, revive: false, crouch: false, block: false, dash: false, ...o,
  };
}

function send(sim, playerId, o = {}) {
  // Each mission sim has its own input stream: sequence numbers start at 1.
  sim._testSeq = (sim._testSeq ?? 0) + 1;
  sim.queueInput(playerId, input({ seq: sim._testSeq, ...o }));
  sim.step(DT);
  return sim.drainEvents();
}

function makeSim(players) {
  return new MissionSim(data, { seed: 4242, players });
}

test("heroes have different max stamina and balance carries block and dash rules", () => {
  const heroes = Object.fromEntries(data.heroes.heroes.map((h) => [h.id, h.stats.maxStamina]));
  assert.deepEqual(heroes, { archer: 100, templar: 140, berserker: 115, healer: 90, mage: 80 });
  assert.equal(new Set(Object.values(heroes)).size, 5);
  assert.equal(RULES.blockStaminaPerSecond, 15);
  assert.equal(RULES.blockMinStamina, 10);
  assert.equal(RULES.blockDamageReduction, 1.0);
  assert.equal(RULES.dashStaminaCost, 20);
  assert.equal(RULES.dashDistance, 110);
  assert.equal(RULES.dashDurationSeconds, 0.14);
  assert.equal(RULES.dashCooldownSeconds, 0.5);
  assert.equal(RULES.staminaRegenPerSecond, 20);
  assert.equal(RULES.staminaRegenDelaySeconds, 0.6);
});

test("protocol v2 input carries block (held) and dash (press) flags", () => {
  const base = { type: "input", seq: 1, move: 0, aimX: 100, aimY: 300, jump: false, primary: false, ability: false, potion: false, interact: false, revive: false };
  const plain = parseClientMessageV2(base);
  assert.equal(plain.ok, true);
  assert.equal(plain.value.block, false);
  assert.equal(plain.value.dash, false);
  const held = parseClientMessageV2({ ...base, block: true, dash: true });
  assert.equal(held.ok, true);
  assert.equal(held.value.block, true);
  assert.equal(held.value.dash, true);
  assert.equal(parseClientMessageV2({ ...base, block: 1 }).ok, false);
  assert.equal(parseClientMessageV2({ ...base, dash: "true" }).ok, false);
});

test("snapshot players expose stamina, maxStamina, blocking and dashing", () => {
  const sim = makeSim([
    { id: "p1", name: "Ann", heroId: "archer" },
    { id: "p2", name: "Bob", heroId: "templar" },
  ]);
  const s = sim.snapshotFor("p1", 1, []);
  assert.deepEqual(s.players.map((p) => [p.id, p.stamina, p.maxStamina, p.blocking, p.dashing]), [
    ["p1", 100, 100, false, false],
    ["p2", 140, 140, false, false],
  ]);
});

test("block blocks movement and casts, drains stamina, and negates damage", () => {
  const sim = makeSim([{ id: "p1", name: "Ann", heroId: "archer" }]);
  const c = sim.engine.getCombatant("p1");
  const startX = c.position.x;
  send(sim, "p1", { block: true });
  assert.equal(c.isBlocking(), true);
  assert.equal(c.canAct(), false);
  // Guarding lasts one second: stamina drains at blockStaminaPerSecond.
  for (let i = 0; i < 29; i += 1) send(sim, "p1", { block: true, move: 1, aimX: 600 });
  assert.equal(c.isBlocking(), true);
  assert.ok(Math.abs(c.position.x - startX) < 0.001, "blocking roots the hero");
  assert.ok(Math.abs(c.stats.stamina - (100 - 15)) < 0.6, `stamina after 1s block: ${c.stats.stamina}`);
  // The whole hit is negated while blocking: no HP is lost.
  const hpBeforeBlock = c.stats.hp;
  const blockedHit = c.takeDamage(null, { id: "probe", baseDamage: 100 }, { source_id: "probe" });
  assert.equal(blockedHit.amount, 0);
  assert.equal(blockedHit.blocked, true);
  assert.equal(c.stats.hp, hpBeforeBlock, "blocked hit leaves HP unchanged");
  // Casting is rejected while blocking.
  const events = send(sim, "p1", { block: true, primary: true, aimX: 600 });
  assert.ok(events.some((e) => e.type === "cast_failed" && e.reason === "blocking"));
  // Release: the guard ends and damage returns to normal.
  send(sim, "p1", { block: false });
  assert.equal(c.isBlocking(), false);
  assert.equal(computeDamage(null, c.stats, { baseDamage: 100 }, c.rules, null, false).final, 100);
  // Blocking needs blockMinStamina to start.
  c.stats.stamina = RULES.blockMinStamina - 1;
  send(sim, "p1", { block: true });
  assert.equal(c.isBlocking(), false);
});

test("blocking ends when stamina is depleted, then stamina regenerates after the delay", () => {
  const sim = makeSim([{ id: "p1", name: "Ann", heroId: "archer" }]);
  const c = sim.engine.getCombatant("p1");
  c.stats.stamina = 12;
  send(sim, "p1", { block: true });
  assert.equal(c.isBlocking(), true);
  const events = [];
  let guardTicks = 0;
  while (c.isBlocking() && guardTicks < 60) {
    events.push(...send(sim, "p1", { block: true }));
    guardTicks += 1;
  }
  assert.equal(c.isBlocking(), false);
  assert.ok(events.some((e) => e.type === "block_ended" && e.reason === "stamina"));
  assert.equal(c.stats.stamina, 0);
  // A held block button does not restart the guard while stamina is too low.
  send(sim, "p1", { block: true });
  assert.equal(c.isBlocking(), false);
  assert.equal(c.stats.stamina, 0);
  // Regen delay: no stamina for 0.6 s after the block ends.
  for (let i = 0; i < 10; i += 1) send(sim, "p1", { block: false });
  assert.equal(c.stats.stamina, 0);
  // Then 20 stamina per second.
  for (let i = 0; i < 30; i += 1) send(sim, "p1", { block: false });
  assert.ok(c.stats.stamina > 10 && c.stats.stamina < 20, `regen after the delay: ${c.stats.stamina}`);
});

test("dash moves the hero toward the cursor, costs stamina and has a cooldown", () => {
  const sim = makeSim([{ id: "p1", name: "Ann", heroId: "archer" }]);
  const c = sim.engine.getCombatant("p1");
  const startX = c.position.x;
  const events = send(sim, "p1", { dash: true, aimX: startX + 400, aimY: 300 });
  assert.ok(events.some((e) => e.type === "dash_started"));
  assert.equal(c.dashTimeLeft > 0, true);
  assert.ok(Math.abs(c.stats.stamina - (100 - RULES.dashStaminaCost)) < 0.0001);
  assert.equal(sim.snapshotFor("p1", 1, []).players[0].dashing, true);
  // No regen during the dash (regen delay is 0.6 s).
  for (let i = 0; i < 5; i += 1) send(sim, "p1", { aimX: startX + 400, aimY: 300 });
  // 0.14 s dash at 110 px / 0.14 s = 110 px total.
  const movedRight = c.position.x - startX;
  assert.ok(movedRight > 100 && movedRight < 115, `dash right distance: ${movedRight}`);
  assert.equal(c.dashTimeLeft, 0);
  // Cooldown rejects an immediate second dash.
  const staminaBefore = c.stats.stamina;
  const cdEvents = send(sim, "p1", { dash: true, aimX: startX + 400, aimY: 300 });
  assert.equal(cdEvents.some((e) => e.type === "dash_started"), false);
  assert.equal(c.dashTimeLeft, 0);
  assert.equal(c.stats.stamina, staminaBefore);
  // After the cooldown, dashing left moves the hero left.
  for (let i = 0; i < 20; i += 1) send(sim, "p1", { aimX: 0, aimY: 300 });
  const x2 = c.position.x;
  send(sim, "p1", { dash: true, aimX: 0, aimY: 300 });
  for (let i = 0; i < 5; i += 1) send(sim, "p1", { aimX: 0, aimY: 300 });
  const movedLeft = x2 - c.position.x;
  assert.ok(movedLeft > 100 && movedLeft < 115, `dash left distance: ${movedLeft}`);
});

test("dash is refused without enough stamina or while blocking", () => {
  const sim = makeSim([{ id: "p1", name: "Ann", heroId: "archer" }]);
  const c = sim.engine.getCombatant("p1");
  const x0 = c.position.x;
  send(sim, "p1", { block: true, dash: true, aimX: x0 + 400 });
  assert.equal(c.dashTimeLeft, 0);
  assert.equal(c.isBlocking(), true);
  send(sim, "p1", { block: false });
  c.stats.stamina = RULES.dashStaminaCost - 1;
  send(sim, "p1", { dash: true, aimX: x0 + 400 });
  assert.equal(c.dashTimeLeft, 0);
  assert.ok(Math.abs(c.position.x - x0) < 10, "no dash without stamina");
});
