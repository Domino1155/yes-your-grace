import assert from "node:assert/strict";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { loadGameData } from "../server/dist/server/src/data/loader.js";
import { CombatEngine, Combatant, CombatRules } from "../server/dist/server/src/sim/combat.js";
import { Terrain, TERRAIN_NO_IGNORE } from "../server/dist/server/src/sim/terrain.js";
import { MissionSim } from "../server/dist/server/src/sim/mission.js";

// Terrain tests for the authoritative server simulation (Phase 6): jump-over
// obstacles, stairs, one-way decks, walk-off edges and the Crouch + Jump
// drop-down. Mirrors tools/test_terrain.gd (GDScript solo engine) so both
// engines keep the same movement rules.

const repoRoot = fileURLToPath(new URL("..", import.meta.url));
const data = loadGameData(path.join(repoRoot, "shared", "data"));
const DT = 1 / 30;
const GROUND = 320;

const near = (actual, expected, eps = 0.01, msg = "") =>
  assert.ok(Math.abs(actual - expected) <= eps, `${msg} expected ${expected} ± ${eps}, got ${actual}`);

function encounter() {
  const enc = data.encounters.encounters.find((e) => e.id === "m1_forest_road_slice");
  assert.ok(enc, "encounter m1_forest_road_slice exists");
  return enc;
}

const terrain = new Terrain();
terrain.loadFromEncounter(encounter());

function makeEngine(withTerrain = true) {
  const rules = new CombatRules();
  const engine = new CombatEngine(rules, 12345);
  engine.bounds = { x: 0, y: 0, w: 2600, h: 360 };
  if (withTerrain) engine.terrain = terrain;
  return { engine, rules };
}

function spawnHero(engine, rules, x, y = GROUND) {
  const hero = Combatant.fromHero(
    "h",
    { id: "archer", name: "Archer", stats: { maxHp: 90, moveSpeed: 250, critChance: 0 }, abilities: [] },
    rules,
  );
  engine.addCombatant(hero, { x, y }, 1);
  return hero;
}

const step = (engine, c, axis, jump = false, crouch = false) => engine.applyMovement(c, DT, axis, jump, false, crouch);

test("terrain loads solids, platforms and stairs from the encounter data", () => {
  assert.equal(terrain.solids.length, 3);
  assert.deepEqual(terrain.solids.map((s) => s.kind), ["log", "barricade", "terrace"]);
  assert.equal(terrain.platforms.length, 3);
  assert.equal(terrain.stairs.length, 2);
  assert.equal(terrain.groundY, 320);
  near(terrain.walkFloor(500, 320), 320);
  near(terrain.walkFloor(980, 320), 320, 0.001, "ground under a deck stays on the ground");
  assert.ok(Number.isNaN(terrain.walkFloor(1035, 284)), "no floor within step range off the deck edge");
  near(terrain.floorBelow(960, 284), 320);
  near(terrain.dropFloor(960, 284), 320, 0.001, "Crouch+Jump on a deck drops to the ground");
  assert.ok(Number.isNaN(terrain.dropFloor(1140, 244)), "no drop-through on the solid terrace");
  assert.ok(Number.isNaN(terrain.dropFloor(600, 320)), "no drop-through on plain ground");
  // Solid faces.
  near(terrain.blockX(800, 812, 320, 10), 806, 0.001, "log blocks walking at x1 - half width");
  near(terrain.blockX(806, 814, 320, 10), 806, 0.001, "log keeps blocking while feet are below its top");
  near(terrain.blockX(800, 812, 280, 10, false), 812, 0.001, "airborne hero above the log top passes");
  near(terrain.blockX(870, 860, 320, 10), 862, 0.001, "barricade blocks walking left at x2 + half width");
  // Stairs and terrace.
  near(terrain.stairY(terrain.stairs[0], 1090), 282, 0.05, "left ramp rises at mid ramp");
  near(terrain.walkFloor(1090, 283), 282, 0.05, "walking snaps to the left ramp height");
  near(terrain.stairY(terrain.stairs[1], 1204), 282, 0.05, "right ramp descends at mid ramp");
  near(terrain.walkFloor(1140, 244), 244, 0.001, "terrace top is flat at 244");
  near(terrain.blockX(1100, 1130, 320, 10), 1108, 0.001, "terrace side wall blocks from the left");
  near(terrain.blockX(1186, 1170, 320, 10), 1186, 0.001, "terrace side wall blocks from the right");
  assert.equal(TERRAIN_NO_IGNORE, -1.0e9);
});

test("jumping clears the fallen log and the barricade", () => {
  let { engine, rules } = makeEngine();
  let hero = spawnHero(engine, rules, 780);
  for (let i = 0; i < 30; i += 1) step(engine, hero, 1);
  near(hero.position.x, 806, 0.01, "walking into the log stops at 806");
  near(hero.position.y, 320, 0.01);
  assert.equal(hero.onGround, true);

  ({ engine, rules } = makeEngine());
  hero = spawnHero(engine, rules, 784);
  let maxX = hero.position.x;
  let minY = hero.position.y;
  let landed = false;
  for (let i = 0; i < 60; i += 1) {
    step(engine, hero, 1, i === 0);
    maxX = Math.max(maxX, hero.position.x);
    minY = Math.min(minY, hero.position.y);
    if (hero.onGround && i > 0) {
      landed = true;
      break;
    }
  }
  assert.ok(minY <= 292, `jump rises above the log top (min y ${minY})`);
  assert.ok(maxX > 862, `jump carries the hero past the log (max x ${maxX})`);
  assert.equal(landed, true);

  ({ engine, rules } = makeEngine());
  hero = spawnHero(engine, rules, 868);
  maxX = hero.position.x;
  landed = false;
  for (let i = 0; i < 60; i += 1) {
    step(engine, hero, 1, i === 0);
    maxX = Math.max(maxX, hero.position.x);
    if (hero.onGround && i > 0) {
      landed = true;
      break;
    }
  }
  assert.ok(maxX > 926, `jump clears the barricade (max x ${maxX})`);
  assert.equal(landed, true);

  // A lower hop from the log lands on the barricade's top edge (or is held at
  // its face) instead of falling inside the solid at ground level.
  ({ engine, rules } = makeEngine());
  hero = spawnHero(engine, rules, 790);
  let onTopOrFront = true;
  for (let i = 0; i < 60; i += 1) {
    step(engine, hero, 1, i === 0);
    if (hero.onGround && i > 0) break;
    if (hero.onGround) {
      const insideBarricade = hero.position.x > 884 && hero.position.x < 916 && hero.position.y > 294.5;
      const insideLog = hero.position.x > 816 && hero.position.x < 852 && hero.position.y > 292.5;
      if (insideBarricade || insideLog) onTopOrFront = false;
    }
  }
  assert.equal(onTopOrFront, true, "never stands at ground level inside an obstacle");
  assert.ok(
    Math.abs(hero.position.y - 294) < 0.01 || (Math.abs(hero.position.y - 320) < 0.01 && hero.position.x <= 874.01),
    `lands on the barricade top or in front of its face (x ${hero.position.x}, y ${hero.position.y})`,
  );
  for (let i = 0; i < 30; i += 1) step(engine, hero, 1);
  if (hero.position.x < 900) {
    // Held at the barricade face: a second jump from there clears it.
    near(hero.position.x, 874, 0.01, "barricade face holds the hero at 874");
    for (let i = 0; i < 60; i += 1) {
      step(engine, hero, 1, i === 0);
      if (hero.onGround && i > 0) break;
    }
  }
  assert.ok(hero.position.x > 926, `hero continues past the barricade (x ${hero.position.x})`);
});

test("one-way decks: jump up onto them, walk across, fall off the edges", () => {
  let { engine, rules } = makeEngine();
  let hero = spawnHero(engine, rules, 965);
  for (let i = 0; i < 40; i += 1) {
    step(engine, hero, 0, i === 0);
    if (hero.onGround && i > 0) break;
  }
  near(hero.position.y, 284, 0.01, "jump under the deck lands on the deck");
  near(hero.groundY, 284, 0.01);
  for (let i = 0; i < 6; i += 1) step(engine, hero, 1);
  near(hero.position.y, 284, 0.01, "deck is flat to walk on");
  near(hero.position.x, 965 + 6 * 250 * DT, 0.05, "walking on the deck moves at run speed");

  // Walk off the left edge: fall onto the barricade top, walk off it and get
  // stopped by the log on the left.
  ({ engine, rules } = makeEngine());
  hero = spawnHero(engine, rules, 960, 284);
  hero.groundY = 284;
  let fell = false;
  for (let i = 0; i < 40; i += 1) {
    step(engine, hero, -1);
    if (!hero.onGround) fell = true;
  }
  assert.equal(fell, true, "walking off the deck edge starts a fall");
  near(hero.position.y, 320, 0.01, "hero ends on the ground after the drop");
  near(hero.position.x, 862, 0.05, "hero is stopped by the log after the drop");
  assert.equal(hero.onGround, true);

  // Watch deck can be jumped onto from the ground under it.
  ({ engine, rules } = makeEngine());
  hero = spawnHero(engine, rules, 1440);
  for (let i = 0; i < 40; i += 1) {
    step(engine, hero, 0, i === 0);
    if (hero.onGround && i > 0) break;
  }
  near(hero.position.y, 284, 0.01, "watch deck can be jumped onto from below");
});

test("Crouch + Jump drops through a deck, and jumps normally on solid ground", () => {
  const { engine, rules } = makeEngine();
  let hero = spawnHero(engine, rules, 975, 284);
  hero.groundY = 284;
  step(engine, hero, 0, true, true);
  assert.equal(hero.onGround, false, "Crouch+Jump leaves the deck");
  assert.ok(hero.jumpVelocity >= 0, `drop falls instead of jumping (velocity ${hero.jumpVelocity})`);
  near(hero.groundY, 320, 0.01, "drop targets the floor below");
  let minY = hero.position.y;
  for (let i = 0; i < 30; i += 1) {
    step(engine, hero, 0, false, true);
    minY = Math.min(minY, hero.position.y);
  }
  assert.ok(minY >= 283.99, `drop never rises above the deck (min y ${minY})`);
  near(hero.position.y, 320, 0.01, "drop lands on the ground below");
  assert.equal(hero.onGround, true);
  near(hero.position.x, 975, 0.001);

  // Plain ground (no deck above): Crouch + Jump is a normal jump.
  let h2 = spawnHero(engine, rules, 600);
  step(engine, h2, 0, true, true);
  assert.ok(h2.jumpVelocity < 0, "Crouch+Jump on the ground jumps up");
  minY = h2.position.y;
  for (let i = 0; i < 40; i += 1) {
    step(engine, h2, 0, false, true);
    minY = Math.min(minY, h2.position.y);
    if (h2.onGround && i > 0) break;
  }
  assert.ok(minY <= 282, `ground Crouch+Jump rises about 40 px (min y ${minY})`);
  near(h2.position.y, 320, 0.01, "ground Crouch+Jump lands back on the ground");

  // Jump under a deck: lands back on the deck.
  const h3 = spawnHero(engine, rules, 975);
  for (let i = 0; i < 40; i += 1) {
    step(engine, h3, 0, i === 0);
    if (h3.onGround && i > 0) break;
  }
  near(h3.position.y, 284, 0.01, "jump under the deck lands on the deck again");

  // Solid terrace: normal jump (no drop-through).
  const h4 = spawnHero(engine, rules, 1120, 244);
  h4.groundY = 244;
  step(engine, h4, 0, true, true);
  assert.ok(h4.jumpVelocity < 0, "Crouch+Jump on the terrace is a normal jump");
  for (let i = 0; i < 40; i += 1) {
    step(engine, h4, 0, false, true);
    if (h4.onGround && i > 0) break;
  }
  near(h4.position.y, 244, 0.01, "terrace Crouch+Jump lands back on the terrace");

  // Crouch stops horizontal movement.
  const h5 = spawnHero(engine, rules, 600);
  for (let i = 0; i < 10; i += 1) step(engine, h5, 1, false, true);
  near(h5.position.x, 600, 0.001, "crouch stops horizontal movement");
  step(engine, h5, 1, false, false);
  near(h5.position.x, 600 + 250 * DT, 0.01, "releasing crouch walks again");

  // Watch deck drop.
  const h6 = spawnHero(engine, rules, 1440, 284);
  h6.groundY = 284;
  step(engine, h6, 0, true, true);
  for (let i = 0; i < 30; i += 1) step(engine, h6, 0, false, true);
  near(h6.position.y, 320, 0.01, "watch deck drop lands on the ground");
  assert.equal(h6.onGround, true);
});

test("stairs: walking climbs the left ramp, crosses the terrace and descends the right ramp", () => {
  let { engine, rules } = makeEngine();
  let hero = spawnHero(engine, rules, 1040);
  let onTerrace = false;
  let onLeftRamp = false;
  let onRightRamp = false;
  let highest = 320;
  for (let i = 0; i < 60; i += 1) {
    const beforeX = hero.position.x;
    step(engine, hero, 1);
    highest = Math.min(highest, hero.position.y);
    if (hero.position.x > 1120 && hero.position.x < 1174 && Math.abs(hero.position.y - 244) < 0.01) onTerrace = true;
    if (beforeX < 1090 && hero.position.x >= 1090 && Math.abs(hero.position.y - terrain.stairY(terrain.stairs[0], hero.position.x)) < 0.05) onLeftRamp = true;
    if (beforeX < 1204 && hero.position.x >= 1204 && Math.abs(hero.position.y - terrain.stairY(terrain.stairs[1], hero.position.x)) < 0.05) onRightRamp = true;
  }
  assert.equal(onLeftRamp, true, "left ramp raises the hero");
  assert.equal(onTerrace, true, "terrace top reached at y 244");
  assert.equal(onRightRamp, true, "right ramp lowers the hero");
  near(highest, 244, 0.01, "terrace is the highest point");
  near(hero.position.y, 320, 0.01, "back on the ground after the stairs");
  near(hero.position.x, 1040 + 60 * 250 * DT, 0.1, "stairs do not slow horizontal speed");
  assert.equal(hero.onGround, true);

  // Walking left from 1250: climbs the right ramp, crosses the terrace, goes
  // down the left ramp and is blocked by the barricade at 926.
  ({ engine, rules } = makeEngine());
  hero = spawnHero(engine, rules, 1250);
  let reachedTerrace = false;
  for (let i = 0; i < 60; i += 1) {
    step(engine, hero, -1);
    if (Math.abs(hero.position.y - 244) < 0.01 && hero.position.x > 1120 && hero.position.x < 1174) reachedTerrace = true;
  }
  assert.equal(reachedTerrace, true, "walking left climbs to the terrace");
  near(hero.position.x, 926, 0.05, "barricade blocks the hero walking left at 926");
  near(hero.position.y, 320, 0.01, "back on the ground after descending");
});

test("an airborne hero sweeping low over the stairs lands on the ramp, not under it", () => {
  const { engine, rules } = makeEngine();
  const hero = spawnHero(engine, rules, 956);
  let landedOnRamp = false;
  for (let i = 0; i < 60; i += 1) {
    step(engine, hero, 1, i === 0);
    if (hero.onGround && i > 0) {
      landedOnRamp = !Number.isNaN(terrain.rampLand(hero.position.x, hero.position.x, hero.position.y - 0.01, hero.position.y + 0.01)) || hero.position.x < 1040;
      break;
    }
  }
  assert.ok(hero.position.x > 1062, `jump carries the hero onto the stairs (x ${hero.position.x})`);
  assert.ok(hero.position.y <= 316.9 && hero.position.y < 320, `lands on the ramp surface, not the ground inside it (y ${hero.position.y})`);
  near(hero.position.y, terrain.stairY(terrain.stairs[0], hero.position.x), 0.02, "feet rest on the left ramp");
  assert.equal(hero.onGround, true);
  // The hero can now keep walking right up to the terrace.
  for (let i = 0; i < 40; i += 1) step(engine, hero, 1);
  assert.ok(hero.position.x > 1180, `hero walks off the ramp and across the terrace (x ${hero.position.x})`);
  assert.ok(hero.position.y === 244 || hero.position.y > 244, `hero is on the terrace or descending (y ${hero.position.y})`);
  void landedOnRamp;
});

test("AI actors (moveActorX) walk over stairs and are blocked by solids; plain engines keep flat ground", () => {
  let { engine, rules } = makeEngine();
  let actor = spawnHero(engine, rules, 1040);
  let onTerrace = false;
  for (let i = 0; i < 20; i += 1) {
    engine.moveActorX(actor, actor.position.x + 8);
    if (actor.position.x > 1120 && actor.position.x < 1174 && Math.abs(actor.position.y - 244) < 0.01) onTerrace = true;
  }
  assert.equal(onTerrace, true, "actor walks up the stairs onto the terrace");
  for (let i = 0; i < 20; i += 1) engine.moveActorX(actor, actor.position.x + 8);
  near(actor.position.y, 320, 0.01, "actor walks down the far stairs to the ground");

  ({ engine, rules } = makeEngine());
  actor = spawnHero(engine, rules, 780);
  for (let i = 0; i < 10; i += 1) engine.moveActorX(actor, actor.position.x + 8);
  near(actor.position.x, 806, 0.01, "actor is blocked by the log");

  const plain = makeEngine(false);
  const hero = spawnHero(plain.engine, plain.rules, 800);
  step(plain.engine, hero, 1);
  near(hero.position.x, 800 + 250 * DT, 0.01, "no terrain: walking is unobstructed");
  step(plain.engine, hero, 0, true, true);
  assert.ok(hero.jumpVelocity < 0, "no terrain: Crouch+Jump is a normal jump");
  for (let i = 0; i < 30; i += 1) step(plain.engine, hero, 0, false, true);
  near(hero.position.y, 320, 0.01, "no terrain: hero lands on the flat ground");
});

test("MissionSim: the fallen log blocks the walk, Jump clears it, Crouch stops the hero", () => {
  const sim = new MissionSim(data, { seed: 4242, players: [{ id: "p1", name: "Ann", heroId: "archer" }] });
  const base = { seq: 1, move: 0, aimX: 0, aimY: 300, jump: false, primary: false, ability: false, potion: false, interact: false, revive: false, crouch: false };
  let seq = 1;
  const send = (o) => {
    seq += 1;
    sim.queueInput("p1", { ...base, seq, ...o });
    sim.step(DT);
  };
  // Walk right for 8 s: the hero is stopped by the fallen log at 806.
  for (let i = 0; i < 240; i += 1) send({ move: 1 });
  let s = sim.snapshotFor("p1", 1, []);
  let p = s.players[0];
  near(p.x, 806, 0.5, "log blocks the player at 806");
  near(p.y, 320, 0.01, "player stays on the ground at the log");

  // Hold Crouch with move held: the hero stays still.
  for (let i = 0; i < 20; i += 1) send({ move: 1, crouch: true });
  s = sim.snapshotFor("p1", 1, []);
  p = s.players[0];
  near(p.x, 806, 0.5, "crouch keeps the hero still");

  // Jump (crouch released) while walking right: clears the log. The hero may
  // land on the barricade top or be held at its face; a further jump clears it.
  send({ move: 1, jump: true });
  for (let i = 0; i < 60; i += 1) send({ move: 1 });
  s = sim.snapshotFor("p1", 1, []);
  p = s.players[0];
  assert.ok(p.x > 862, `jump carries the player past the log (x ${p.x})`);
  assert.equal(p.onGround, true, "player lands after jumping the log");
  assert.ok(p.y <= 320.01, `player lands on the ground or an obstacle top (y ${p.y})`);
  for (let round = 0; round < 3 && p.x < 930; round += 1) {
    send({ move: 1, jump: true });
    for (let i = 0; i < 60; i += 1) send({ move: 1 });
    s = sim.snapshotFor("p1", 1, []);
    p = s.players[0];
  }
  assert.ok(p.x > 930, `player clears the barricade and reaches the deck underpass (x ${p.x})`);
  assert.ok(p.y <= 320.01 && p.onGround, `player is on the ground or a floor (y ${p.y})`);
});
