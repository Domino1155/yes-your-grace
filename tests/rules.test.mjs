import assert from "node:assert/strict";
import { test } from "node:test";
import { CombatEngine, CombatRules, CombatStats, Combatant, Rng, computeDamage } from "../server/dist/server/src/sim/combat.js";

// Expected values in this file were generated from the GDScript combat core
// (client/src/combat: CombatResolver.compute_damage, CombatStats, CombatEngine
// effective_cooldown / apply_movement) so the server port is checked for rule
// parity with solo play.

function stats(block, rules = new CombatRules()) {
  const s = new CombatStats();
  s.applyBlock(block, rules);
  return s;
}

const near = (actual, expected, eps = 0.01) => assert.ok(Math.abs(actual - expected) <= eps, `expected ${expected} ± ${eps}, got ${actual}`);

test("damage formula matches the GDScript combat resolver vectors", () => {
  const rules = new CombatRules();
  const rng = new Rng(20261221);

  const a = stats({ damage: 20, critChance: 0 });
  const d = stats({ defense: 0.25 });
  d.damageReductionPercent = 20;
  const r1 = computeDamage(a, d, { baseDamage: 5, damageScale: 1.5 }, rules, rng, true);
  assert.equal(r1.final, 21);
  assert.equal(r1.outgoing, 35);
  assert.equal(r1.afterDefense, 26.25);
  assert.equal(r1.afterReduction, 21);
  assert.equal(r1.crit, false);

  const b = stats({ damage: 14, critChance: 1 });
  const d2 = stats({ defense: 2 });
  const r2 = computeDamage(b, d2, { baseDamage: 0, damageScale: 1 }, rules, rng, true);
  assert.equal(r2.final, 5);
  assert.equal(r2.outgoing, 21);
  assert.equal(r2.crit, true);
  assert.equal(r2.defenseReduction, 0.75);

  const r3 = computeDamage(null, stats({ defense: 0 }), { baseDamage: 0, damageScale: 0 }, rules, rng, true);
  assert.equal(r3.final, 1);

  const d3 = stats({ defense: 0 });
  d3.damageReductionPercent = 50;
  const r4 = computeDamage(stats({ damage: 11, critChance: 0 }), d3, { baseDamage: 0, damageScale: 1 }, rules, rng, true);
  assert.equal(r4.final, 6); // 5.5 rounds half away from zero

  const r5 = computeDamage(b, stats({ defense: 0 }), { baseDamage: 0, damageScale: 1 }, rules, rng, false);
  assert.equal(r5.final, 14);
  assert.equal(r5.crit, false);
});

test("derived statistics match the GDScript values (caps, intervals, regen)", () => {
  const rules = new CombatRules();
  const s = stats({ maxHp: 100, damage: 14, maxMana: 80, manaRegenPerSecond: 6, moveSpeed: 250, attackIntervalSeconds: 0.38, defense: 0.25, critChance: 0.2 }, rules);
  s.moveSpeedPercent = 130;
  s.attackSpeedPercent = 50;
  s.damagePercent = 25;
  s.bonusMaxHpPercent = 20;
  s.manaRegenPercent = 50;
  assert.equal(s.maxHp(), 120);
  assert.equal(s.damage(), 17.5);
  near(s.moveSpeed(), 575);
  near(s.attackInterval(), 0.253333333333333);
  assert.equal(s.manaRegen(), 9);
  assert.equal(s.defense(), 0.25);
  s.moveSpeedPercent = -90;
  near(s.moveSpeed(), 62.5); // floor at 25% of base speed
});

test("cooldowns divide by attack speed only for weapon-like kinds", () => {
  const rules = new CombatRules();
  const engine = new CombatEngine(rules, 1);
  const caster = Combatant.fromHero(
    "test",
    {
      id: "archer",
      name: "Archer",
      stats: { damage: 14, attackIntervalSeconds: 0.38, critChance: 0 },
      abilities: [
        { id: "longbow_shot", kind: "projectile", inputSlot: "primary", cooldownSeconds: 0.38 },
        { id: "volley", kind: "area_barrage", inputSlot: "ability1", cooldownSeconds: 10 },
      ],
    },
    rules,
  );
  caster.stats.attackSpeedPercent = 50;
  near(engine.effectiveCooldown(caster, caster.abilityInSlot("primary")), 0.253333333333333);
  assert.equal(engine.effectiveCooldown(caster, caster.abilityInSlot("ability1")), 10);
});

test("movement and jump integrate the same way as CombatEngine.apply_movement", () => {
  const rules = new CombatRules();
  const engine = new CombatEngine(rules, 1);
  engine.bounds = { x: 0, y: 0, w: 2600, h: 360 };
  const m = Combatant.fromHero("m", { id: "archer", name: "Archer", stats: { maxHp: 90, moveSpeed: 250, critChance: 0 }, abilities: [] }, rules);
  engine.addCombatant(m, { x: 100, y: 320 }, 1);
  for (let i = 0; i < 30; i += 1) engine.applyMovement(m, 1 / 30, 1, false, false);
  near(m.position.x, 350, 0.01);
  engine.applyMovement(m, 1 / 30, 0, true, false);
  // Phase 10: velocity Verlet integration (apex 45.3 px at 30 Hz and 60 Hz; the old
  // semi-implicit Euler step gave 40.0 px here and 42.7 px in the 60 Hz client).
  near(m.position.y, 309.6667, 0.01);
  near(m.jumpVelocity, -290, 0.01);
  for (let i = 0; i < 29; i += 1) engine.applyMovement(m, 1 / 30, 0, false, false);
  assert.equal(m.position.y, 320);
  assert.equal(m.onGround, true);
});
