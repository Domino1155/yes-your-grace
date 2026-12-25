import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { dataSummary, loadGameData } from "../server/dist/server/src/data/loader.js";

const repoRoot = fileURLToPath(new URL("..", import.meta.url));
const data = loadGameData(path.join(repoRoot, "shared", "data"));
const summary = dataSummary(data);

test("canonical data loads and matches the baseline counts", () => {
  assert.equal(summary.heroes, 5);
  assert.equal(summary.abilities, 10);
  assert.equal(summary.enemyArchetypes, 15);
  assert.equal(summary.buffs, 6);
  assert.equal(summary.lootContainers, 4);
  assert.equal(summary.lootTables, 4);
  assert.equal(summary.civilianTypes, 1);
  assert.equal(summary.missions, 4);
  // dataSummary reports Mission 1 (the start mission) totals.
  assert.equal(summary.missionEnemySpawns, 72);
  assert.equal(summary.missionCivilians, 4);
  assert.ok(Math.abs(summary.missionTargetMinutes - 1075 / 60) < 1e-9);
  assert.equal(summary.trainingDummies, 2);
  assert.equal(summary.trainingSpawns, 4);
  assert.equal(summary.buffPedestals, 6);
});

test("boss arrival cutscene: Rusk's intro video is configured and shipped", () => {
  const enc = data.encounters.encounters.find((e) => e.id === "m1_bandit_territory");
  const cut = enc?.boss?.cutscene;
  assert.ok(cut, "encounters.json boss.cutscene exists");
  assert.equal(cut.id, "mission_1_boss_rusk");
  assert.equal(cut.video, "res://assets/video/mission_1_boss_rusk.ogv");
  assert.equal(cut.skippable, true);
  assert.ok(cut.durationSeconds > 0, "the cutscene has a length");
  assert.ok(cut.holdSeconds >= cut.durationSeconds, "the online hold outlasts the video");
  const bossVideo = readFileSync(path.join(repoRoot, "client", "assets", "video", "mission_1_boss_rusk.ogv"));
  assert.equal(bossVideo.subarray(0, 4).toString("ascii"), "OggS", "boss cutscene is an Ogg Theora file");
  assert.ok(bossVideo.length > 500 * 1024, "boss cutscene video is not a stub");
  // The boss arrival video is separate from the mission intro video.
  const missions = JSON.parse(readFileSync(path.join(repoRoot, "shared", "data", "missions.json"), "utf8"));
  const intro = missions.missions[0].cutscene;
  assert.equal(intro.video, "res://assets/video/mission_1_intro.ogv");
  assert.notEqual(intro.video, cut.video);
});

test("boss defeat cutscene: Rusk's last words video is configured and shipped", () => {
  const enc = data.encounters.encounters.find((e) => e.id === "m1_bandit_territory");
  const defeat = enc?.boss?.defeatCutscene;
  assert.ok(defeat, "encounters.json boss.defeatCutscene exists");
  assert.equal(defeat.id, "mission_1_boss_defeat");
  assert.equal(defeat.video, "res://assets/video/mission_1_boss_defeat.ogv");
  assert.equal(defeat.skippable, true);
  assert.ok(defeat.durationSeconds > 0, "the defeat cutscene has a length");
  // The defeat video is separate from the arrival and mission intro videos.
  assert.notEqual(defeat.video, enc.boss.cutscene.video);
  const video = readFileSync(path.join(repoRoot, "client", "assets", "video", "mission_1_boss_defeat.ogv"));
  assert.equal(video.subarray(0, 4).toString("ascii"), "OggS", "defeat cutscene is an Ogg Theora file");
  assert.ok(video.length > 500 * 1024, "defeat cutscene video is not a stub");
});

test("Mission 2 cutscenes: intro, Kael arrival and Kael defeat videos are configured and shipped", () => {
  const rawMissions = JSON.parse(readFileSync(path.join(repoRoot, "shared", "data", "missions.json"), "utf8"));
  const intro = rawMissions.missions[1].cutscene;
  assert.ok(intro, "Mission 2 missions.json cutscene exists");
  assert.equal(intro.id, "mission_2_intro");
  assert.equal(intro.video, "res://assets/video/mission_2_intro.ogv");
  assert.equal(intro.skippable, true);
  assert.ok(intro.durationSeconds > 0, "the Mission 2 intro cutscene has a length");
  assert.notEqual(intro.video, rawMissions.missions[0].cutscene.video, "Mission 2 has its own intro video");
  const enc = data.encounters.encounters.find((e) => e.id === "m2_blackthorn_fortress");
  const arrival = enc?.boss?.cutscene;
  assert.ok(arrival, "Mission 2 boss.cutscene exists");
  assert.equal(arrival.id, "mission_2_boss_kael");
  assert.equal(arrival.video, "res://assets/video/mission_2_boss_kael.ogv");
  assert.equal(arrival.skippable, true);
  assert.ok(arrival.durationSeconds > 0, "the Kael arrival cutscene has a length");
  assert.ok(arrival.holdSeconds >= arrival.durationSeconds, "the online hold outlasts the Kael arrival video");
  const defeat = enc?.boss?.defeatCutscene;
  assert.ok(defeat, "Mission 2 boss.defeatCutscene exists");
  assert.equal(defeat.id, "mission_2_boss_defeat");
  assert.equal(defeat.video, "res://assets/video/mission_2_boss_defeat.ogv");
  assert.equal(defeat.skippable, true);
  assert.ok(defeat.durationSeconds > 0, "the Kael defeat cutscene has a length");
  const files = [intro, arrival, defeat].map((c) => path.basename(c.video));
  assert.equal(new Set(files).size, 3, "the three Mission 2 cutscenes use separate video files");
  for (const name of files) {
    const video = readFileSync(path.join(repoRoot, "client", "assets", "video", name));
    assert.equal(video.subarray(0, 4).toString("ascii"), "OggS", `${name} is an Ogg Theora file`);
    assert.ok(video.length > 500 * 1024, `${name} is not a stub`);
  }
});

test("Mission 3 cutscenes: intro, Vespera arrival and Vespera defeat videos are configured and shipped", () => {
  const rawMissions = JSON.parse(readFileSync(path.join(repoRoot, "shared", "data", "missions.json"), "utf8"));
  const intro = rawMissions.missions[2].cutscene;
  assert.ok(intro, "Mission 3 missions.json cutscene exists");
  assert.equal(intro.id, "mission_3_intro");
  assert.equal(intro.video, "res://assets/video/mission_3_intro.ogv");
  assert.equal(intro.skippable, true);
  assert.ok(intro.durationSeconds > 0, "the Mission 3 intro cutscene has a length");
  assert.notEqual(intro.video, rawMissions.missions[1].cutscene.video, "Mission 3 has its own intro video");
  const enc = data.encounters.encounters.find((e) => e.id === "m3_forgotten_graveyard");
  const arrival = enc?.boss?.cutscene;
  assert.ok(arrival, "Mission 3 boss.cutscene exists");
  assert.equal(arrival.id, "mission_3_boss_vespera");
  assert.equal(arrival.video, "res://assets/video/mission_3_boss_vespera.ogv");
  assert.equal(arrival.skippable, true);
  assert.ok(arrival.durationSeconds > 0, "the Vespera arrival cutscene has a length");
  assert.ok(arrival.holdSeconds >= arrival.durationSeconds, "the online hold outlasts the Vespera arrival video");
  const defeat = enc?.boss?.defeatCutscene;
  assert.ok(defeat, "Mission 3 boss.defeatCutscene exists");
  assert.equal(defeat.id, "mission_3_boss_defeat");
  assert.equal(defeat.video, "res://assets/video/mission_3_boss_defeat.ogv");
  assert.equal(defeat.skippable, true);
  assert.ok(defeat.durationSeconds > 0, "the Vespera defeat cutscene has a length");
  const files = [intro, arrival, defeat].map((c) => path.basename(c.video));
  assert.equal(new Set(files).size, 3, "the three Mission 3 cutscenes use separate video files");
  for (const name of files) {
    const video = readFileSync(path.join(repoRoot, "client", "assets", "video", name));
    assert.equal(video.subarray(0, 4).toString("ascii"), "OggS", `${name} is an Ogg Theora file`);
    assert.ok(video.length > 500 * 1024, `${name} is not a stub`);
  }
});

test("Mission 4 cutscenes: intro, Thyria arrival and Thyria defeat videos are configured and shipped", () => {
  const rawMissions = JSON.parse(readFileSync(path.join(repoRoot, "shared", "data", "missions.json"), "utf8"));
  const intro = rawMissions.missions[3].cutscene;
  assert.ok(intro, "Mission 4 missions.json cutscene exists");
  assert.equal(intro.id, "mission_4_intro");
  assert.equal(intro.video, "res://assets/video/mission_4_intro.ogv");
  assert.equal(intro.skippable, true);
  assert.ok(intro.durationSeconds > 0, "the Mission 4 intro cutscene has a length");
  assert.notEqual(intro.video, rawMissions.missions[2].cutscene.video, "Mission 4 has its own intro video");
  const enc = data.encounters.encounters.find((e) => e.id === "m4_temple_of_mirrors");
  const arrival = enc?.boss?.cutscene;
  assert.ok(arrival, "Mission 4 boss.cutscene exists");
  assert.equal(arrival.id, "mission_4_boss_thyria");
  assert.equal(arrival.video, "res://assets/video/mission_4_boss_thyria.ogv");
  assert.equal(arrival.skippable, true);
  assert.ok(arrival.durationSeconds > 0, "the Thyria arrival cutscene has a length");
  assert.ok(arrival.holdSeconds >= arrival.durationSeconds, "the online hold outlasts the Thyria arrival video");
  const defeat = enc?.boss?.defeatCutscene;
  assert.ok(defeat, "Mission 4 boss.defeatCutscene exists");
  assert.equal(defeat.id, "mission_4_boss_defeat");
  assert.equal(defeat.video, "res://assets/video/mission_4_boss_defeat.ogv");
  assert.equal(defeat.skippable, true);
  assert.ok(defeat.durationSeconds > 0, "the Thyria defeat cutscene has a length");
  const files = [intro, arrival, defeat].map((c) => path.basename(c.video));
  assert.equal(new Set(files).size, 3, "the three Mission 4 cutscenes use separate video files");
  for (const name of files) {
    const video = readFileSync(path.join(repoRoot, "client", "assets", "video", name));
    assert.equal(video.subarray(0, 4).toString("ascii"), "OggS", `${name} is an Ogg Theora file`);
    assert.ok(video.length > 500 * 1024, `${name} is not a stub`);
  }
});

test("Mission 1 to Mission 4 are configured in order and follow the Narrative Bible", () => {
  assert.equal(data.missions.missions.length, 4);
  const mission = data.missions.missions[0];
  assert.ok(mission);
  assert.equal(mission.id, "mission_1_bandit_territory");
  assert.equal(mission.nextMissionId, "mission_2_blackthorn_fortress");
  assert.equal(mission.sections.length, 12);
  assert.equal(mission.sections[0]?.id, "mission_intro");
  assert.equal(mission.sections[0]?.kind, "intro");
  assert.deepEqual(
    mission.sections.map((s) => s.id),
    [
      "mission_intro", "forest_trail", "forest_paths", "first_captive", "outer_camp", "mixed_groups",
      "loot_cache", "cave_hidden_path", "wooden_bridge", "fortress_approach", "bandit_captain", "rusk_hall",
    ],
  );
  assert.equal(mission.boss.enemyId, "rusk");
  assert.equal(mission.boss.sectionId, "rusk_hall");
  assert.equal(mission.boss.introCinematicId, "rusk_intro");
  assert.equal(mission.boss.stopEnemySpawnsOnDeath, true);
  assert.equal(mission.sections.reduce((sum, section) => sum + section.targetSeconds, 0), 1075);
  assert.equal(mission.completion.title, "Mission Success");
});

test("Mission 2: Blackthorn Fortress follows the Narrative Bible and leads to Mission 3", () => {
  const m2 = data.missions.missions[1];
  assert.ok(m2, "second mission exists");
  assert.equal(m2.id, "mission_2_blackthorn_fortress");
  assert.equal(m2.order, 2);
  assert.equal(m2.chapter, "Mission 2");
  assert.equal(m2.name, "Blackthorn Fortress");
  assert.equal(m2.nextMissionId, "mission_3_forgotten_graveyard", "Mission 2 points to Mission 3");
  assert.equal(m2.encounterId, "m2_blackthorn_slice", "online co-op uses the compact Mission 2 slice");
  assert.equal(m2.environmentTheme, "blackthorn_fortress");
  // The pre-mission cutscene entry is presentation-only (raw JSON); the raw
  // Mission 2 cutscene check is in the test above.
  assert.equal(m2.music.exploration, "mission_2_explore");
  assert.equal(m2.music.combat, "mission_2_combat");
  assert.equal(m2.music.boss, "boss_kael");
  assert.equal(m2.music.victory, "mission_2_victory");
  // Presentation-only fields (ambience, enemyPlural, storyCard, briefingCard, toasts)
  // are stripped by the server schema on purpose; the client reads the raw JSON.
  assert.equal(m2.enemyPlural, undefined, "server schema keeps gameplay fields only");
  assert.deepEqual(
    m2.sections.map((s) => s.id),
    [
      "fortress_road", "outer_gate", "arrow_run", "training_yard", "prison_steps", "undercroft",
      "siege_yard", "prison_block", "murder_holes", "inner_bailey", "war_council", "kael_courtyard",
    ],
  );
  assert.equal(m2.sections.length, 12);
  assert.equal(m2.sections.reduce((sum, section) => sum + section.targetSeconds, 0), 1025);
  const est = m2.estimatedMinutes;
  assert.ok(1025 / 60 >= est.min && 1025 / 60 <= est.max, "section targets fit the estimated minutes");
  assert.equal(m2.civilians.length, 4, "4 prisoners to rescue");
  assert.equal(m2.boss.enemyId, "kael_vorn");
  assert.equal(m2.boss.sectionId, "kael_courtyard");
  assert.equal(m2.boss.introCinematicId, "kael_intro");
  assert.equal(m2.boss.stopEnemySpawnsOnDeath, true);
  assert.equal(m2.boss.arenaCameraLock, true);
  assert.equal(m2.completion.title, "Mission Success");
  assert.match(m2.completion.summary, /Vespera/, "completion summary hooks the next chapter");
  assert.equal(m2.sections[0].kind, "intro");
  assert.equal(m2.sections[11].kind, "boss");
});

test("Mission 2 enemies: mercenary halberdier, mercenary crossbowman and General Kael Vorn", () => {
  const byId = new Map(data.enemies.enemies.map((e) => [e.id, e]));
  const halberdier = byId.get("merc_halberdier");
  assert.ok(halberdier, "merc_halberdier exists");
  assert.equal(halberdier.factionId, "mercenaries");
  assert.equal(halberdier.tier, "regular");
  assert.equal(halberdier.ai.profile, "heavy_melee");
  assert.deepEqual(halberdier.attacks.map((a) => a.id), ["halberd_thrust", "halberd_sweep"]);
  assert.equal(halberdier.attacks[0].kind, "melee_arc");
  assert.equal(halberdier.attacks[1].kind, "aoe_self");

  const crossbowman = byId.get("merc_crossbowman");
  assert.ok(crossbowman, "merc_crossbowman exists");
  assert.equal(crossbowman.factionId, "mercenaries");
  assert.equal(crossbowman.tier, "regular");
  assert.equal(crossbowman.ai.profile, "ranged_kiter");
  assert.deepEqual(crossbowman.attacks.map((a) => a.id), ["crossbow_bolt"]);
  assert.equal(crossbowman.attacks[0].kind, "projectile");
  assert.equal(crossbowman.attacks[0].range, 360);

  const kael = byId.get("kael_vorn");
  assert.ok(kael, "kael_vorn exists");
  assert.equal(kael.factionId, "mercenaries");
  assert.equal(kael.tier, "boss");
  assert.equal(kael.name, "General Kael Vorn, the Iron Warlord");
  assert.equal(kael.ai.profile, "boss");
  assert.equal(kael.sprite.cellWidth, 224);
  assert.equal(kael.sprite.cellHeight, 192);
  assert.deepEqual(kael.attacks.map((a) => a.id), [
    "kael_executioners_strike", "kael_shield_breaker", "kael_whirlwind", "kael_commanding_shout", "kael_iron_defence",
  ]);
  const strike = kael.attacks[0];
  assert.equal(strike.kind, "melee_arc");
  const breaker = kael.attacks[1];
  assert.equal(breaker.kind, "aoe_self");
  const whirlwind = kael.attacks[2];
  assert.equal(whirlwind.kind, "aoe_self");
  const shout = kael.attacks[3];
  assert.equal(shout.kind, "summon_allies");
  assert.equal(shout.maxUses, 2);
  assert.deepEqual(shout.summons, [
    { enemyId: "merc_halberdier", count: 1 },
    { enemyId: "merc_crossbowman", count: 1 },
  ]);
  const iron = kael.attacks[4];
  assert.equal(iron.kind, "self_buff");
  assert.deepEqual(iron.buffModifiers, { damageReduction: 50 });
  assert.equal(iron.durationSeconds, 6);
  assert.equal(kael.phases.length, 2);
  assert.equal(kael.phases[0].hpAtOrBelowPercent, 100);
  assert.equal(kael.phases[1].hpAtOrBelowPercent, 50);
  assert.ok(kael.phases[1].attackGapSeconds < kael.phases[0].attackGapSeconds, "phase 2 attacks faster");
  assert.ok(kael.phases[1].attackWeights.kael_iron_defence > kael.phases[0].attackWeights.kael_iron_defence, "phase 2 guards more often");
  assert.equal(kael.boss.intro.cinematicId, "kael_intro");
  assert.equal(kael.boss.intro.musicCue, "boss_kael");
  assert.equal(kael.boss.death.stopEnemySpawns, true);
  assert.equal(kael.boss.death.invulnerable, true);
  // Mission 1 boss data is unchanged by the shared code paths.
  const rusk = byId.get("rusk");
  assert.equal(rusk.boss.intro.cinematicId, "rusk_intro");
  assert.equal(rusk.phases[1].attackWeights.rusk_whirlwind, 3);
});

test("full Mission 2 encounter: 16 mercenary waves, boss, prisoner rescues and 3 arrow-volley lanes", () => {
  const enc = data.encounters.encounters.find((e) => e.id === "m2_blackthorn_fortress");
  assert.ok(enc, "full Mission 2 layout exists");
  assert.equal(enc.missionId, "mission_2_blackthorn_fortress");
  assert.equal(enc.layout, "full");
  assert.equal(enc.default, true);
  assert.equal(enc.width, 13600);
  assert.equal(enc.enemyHpScale, 1.5);
  assert.equal(enc.sections.length, 12);
  assert.equal(enc.waves.length, 17);
  const regular = enc.waves.filter((w) => w.trigger !== "boss_intro");
  assert.equal(regular.length, 16);
  assert.equal(regular.reduce((n, w) => n + w.spawns.length, 0), 62);
  const kinds = new Set(regular.flatMap((w) => w.spawns.map((s) => s.enemyId)));
  assert.deepEqual([...kinds].sort(), ["merc_crossbowman", "merc_halberdier"], "regular waves use only the two new mercenary types");
  const bossWave = enc.waves.find((w) => w.id === "boss_spawn");
  assert.equal(bossWave?.trigger, "boss_intro");
  assert.equal(bossWave?.triggerX, 12560);
  assert.equal(bossWave?.spawns[0]?.enemyId, "kael_vorn");
  assert.equal(enc.boss.enemyId, "kael_vorn");
  assert.equal(enc.boss.arenaX0, 12500);
  assert.equal(enc.boss.arenaX1, 13600);
  assert.equal(enc.boss.spawnX, 13160);
  assert.equal(enc.boss.cutscene.id, "mission_2_boss_kael", "Kael arrival video cutscene is configured");
  assert.equal(enc.boss.defeatCutscene.id, "mission_2_boss_defeat", "Kael defeat video cutscene is configured");
  assert.equal(enc.civilians.length, 4);
  assert.equal(enc.loot.length, 10);
  // Spawns with their own height (undercroft archers on the deck) stand on a solid top.
  for (const w of enc.waves) {
    for (const sp of w.spawns) {
      if (sp.y === undefined) continue;
      const on = enc.terrain.solids.find((s) => sp.x >= s.x0 && sp.x <= s.x1 && Math.abs(sp.y - s.top) < 0.01);
      assert.ok(on, `wave ${w.id} spawn at x ${sp.x} stands on a solid top at y ${sp.y}`);
    }
  }
  for (const s of enc.terrain.solids) {
    for (const w of enc.waves) {
      for (const sp of w.spawns) {
        if (sp.patrolFromX === undefined) continue;
        if (sp.y !== undefined && Math.abs(sp.y - s.top) < 0.01) continue;
        assert.ok(!(sp.patrolFromX < s.x1 && sp.patrolToX > s.x0), `wave ${w.id} patrol overlaps solid ${s.id}`);
      }
    }
  }
  // Every solid on the main path must be passable with a running jump. The jump
  // apex is 45.3 px, so blocking solids stay at 42 px or less above the floor;
  // the only taller solid is the undercroft deck, which has a stair ramp at each end.
  for (const s of enc.terrain.solids) {
    const h = enc.groundY - s.top;
    if (s.id === "undercroft_deck") {
      assert.ok(h > 42, "the undercroft deck stays the tall platform");
      const up = enc.terrain.stairs.find((r) => Math.abs(r.x1 - s.x0) < 0.01 && Math.abs(r.y1 - s.top) < 0.01 && Math.abs(r.y0 - enc.groundY) < 0.01);
      const down = enc.terrain.stairs.find((r) => Math.abs(r.x0 - s.x1) < 0.01 && Math.abs(r.y0 - s.top) < 0.01 && Math.abs(r.y1 - enc.groundY) < 0.01);
      assert.ok(up, "the undercroft deck has a stair ramp up to its left end");
      assert.ok(down, "the undercroft deck has a stair ramp down from its right end");
      continue;
    }
    assert.ok(h <= 42, `${s.id}: solid is ${h} px above the floor and cannot be jumped (limit 42 px)`);
  }
  // New mechanic: tower arrow volleys (hazard lanes) on the solo client.
  assert.equal(enc.hazards.length, 3);
  const lanes = enc.hazards.map((h) => [h.id, h.x0, h.x1]);
  assert.deepEqual(lanes, [
    ["arrow_run_volley", 2560, 3120],
    ["siege_yard_volley", 7680, 8040],
    ["murder_holes_volley", 10080, 10440],
  ]);
  for (const hz of enc.hazards) {
    assert.equal(hz.kind, "arrow_volley");
    assert.ok(hz.sectionId, "lane names its section");
    assert.ok(hz.periodSeconds >= 3 && hz.periodSeconds <= 6, "lane cycle is 3-6 s");
    const safe = hz.periodSeconds - hz.warningSeconds - hz.activeSeconds;
    const crossing = (hz.x1 - hz.x0) / 205; // slowest hero speed px/s
    assert.ok(safe >= crossing + 0.4, `${hz.id}: safe window ${safe.toFixed(2)} s fits a crossing (${crossing.toFixed(2)} s + 0.4 s)`);
    assert.ok(hz.damage > 0 && hz.knockback > 0, `${hz.id}: deals damage and knockback`);
    // The lane fits inside its section.
    const sec = enc.sections.find((s) => s.id === hz.sectionId);
    assert.ok(sec && hz.x0 >= sec.x0 && hz.x1 <= sec.x1, `${hz.id} sits inside its section`);
    // No solid block inside the open lane (the run must be clear).
    for (const s of enc.terrain.solids) {
      assert.ok(!(s.x1 > hz.x0 && s.x0 < hz.x1), `${hz.id}: no solid ${s.id} blocks the lane`);
    }
  }
  // Online co-op slice for Mission 2 (compact layout, no hazards, no boss).
  const slice = data.encounters.encounters.find((e) => e.id === "m2_blackthorn_slice");
  assert.ok(slice, "Mission 2 co-op slice exists");
  assert.equal(slice.missionId, "mission_2_blackthorn_fortress");
  assert.equal(slice.width, 2600);
  assert.equal(slice.sections, undefined, "slice has no section tracker (like the Mission 1 slice)");
  assert.equal(slice.waves.length, 4);
  assert.equal(slice.waves.reduce((n, w) => n + w.spawns.length, 0), 10);
  assert.equal(slice.civilians.length, 4);
  assert.equal(slice.loot.length, 3);
  assert.equal(slice.hazards, undefined, "the slice has no hazard lanes");
  const sliceKinds = new Set(slice.waves.flatMap((w) => w.spawns.map((s) => s.enemyId)));
  assert.deepEqual([...sliceKinds].sort(), ["merc_crossbowman", "merc_halberdier"]);
  assert.equal(data.encounters.encounters[0].id, "m1_forest_road_slice", "encounter order is kept (slice first)");
});

test("Mission 3: The Forgotten Graveyard follows the Narrative Bible and leads to Mission 4", () => {
  const m3 = data.missions.missions[2];
  assert.ok(m3, "third mission exists");
  assert.equal(m3.id, "mission_3_forgotten_graveyard");
  assert.equal(m3.order, 3);
  assert.equal(m3.chapter, "Mission 3");
  assert.equal(m3.name, "The Forgotten Graveyard");
  assert.equal(m3.nextMissionId, "mission_4_temple_of_mirrors", "Mission 3 points to Mission 4");
  assert.equal(m3.encounterId, "m3_graveyard_slice", "online co-op uses the compact Mission 3 slice");
  assert.equal(m3.environmentTheme, "forgotten_graveyard");
  assert.equal(m3.music.exploration, "mission_3_explore");
  assert.equal(m3.music.combat, "mission_3_combat");
  assert.equal(m3.music.boss, "boss_vespera");
  assert.equal(m3.music.victory, "mission_3_victory");
  // The pre-mission cutscene entry is presentation-only (raw JSON), checked above.
  assert.equal(m3.cutscene, undefined, "server schema keeps gameplay fields only");
  assert.deepEqual(
    m3.sections.map((s) => s.id),
    [
      "graveyard_gate", "ashen_road", "grave_mist", "broken_statues", "hallowed_crypt", "catacombs",
      "green_flames", "tomb_of_scribes", "grave_procession", "undead_court", "necromancers_spire", "vespera_crypt",
    ],
  );
  assert.equal(m3.sections.length, 12);
  assert.equal(m3.sections.reduce((sum, s) => sum + s.targetSeconds, 0), 1025);
  assert.equal(m3.boss.enemyId, "vespera");
  assert.equal(m3.boss.sectionId, "vespera_crypt");
  assert.equal(m3.boss.introCinematicId, "vespera_intro");
  assert.equal(m3.civilians.length, 4);
  assert.match(m3.completion.summary, /Temple of Mirrors/, "Mission 3 completion hooks the Temple of Mirrors (Mission 4)");
  // Presentation-only completion fields are stripped by the server schema: check the raw JSON.
  const rawM3 = JSON.parse(readFileSync(path.join(repoRoot, "shared", "data", "missions.json"), "utf8")).missions.find((m) => m.id === "mission_3_forgotten_graveyard");
  assert.equal(rawM3.completion.bossDefeated, "Vespera, the Necromancer Queen");
  assert.equal(rawM3.boss.stopEnemySpawnsOnDeath, true);
});

test("undead faction: Skeleton Warrior, Bone Archer and Vespera, the Necromancer Queen", () => {
  const undead = data.enemies.factions.find((f) => f.id === "undead");
  assert.ok(undead, "undead faction exists");
  assert.deepEqual([...undead.enemyIds].sort(), ["bone_archer", "skeleton_warrior", "vespera"]);
  const byId = new Map(data.enemies.enemies.map((e) => [e.id, e]));
  const sk = byId.get("skeleton_warrior");
  assert.ok(sk);
  assert.equal(sk.tier, "regular");
  assert.equal(sk.ai.profile, "heavy_melee");
  assert.deepEqual(sk.attacks.map((a) => a.kind).sort(), ["aoe_self", "melee_arc"]);
  assert.equal(sk.attacks.every((a) => a.animation === "attack_slash"), true, "skeleton animations exist in its sprite set");
  const ar = byId.get("bone_archer");
  assert.ok(ar);
  assert.equal(ar.ai.profile, "ranged_kiter");
  assert.equal(ar.attacks[0].kind, "projectile");
  assert.equal(ar.attacks[0].animation, "attack_bow");
  const ves = byId.get("vespera");
  assert.ok(ves);
  assert.equal(ves.tier, "boss");
  assert.equal(ves.name, "Vespera, the Necromancer Queen");
  assert.equal(ves.factionId, "undead");
  assert.equal(ves.attacks.length, 6, "Vespera has the six abilities from the Narrative Bible");
  const kits = Object.fromEntries(ves.attacks.map((a) => [a.id, a]));
  assert.equal(kits.vespera_skeleton_summoning.kind, "summon_allies");
  assert.equal(kits.vespera_bone_storm.kind, "projectile");
  assert.equal(kits.vespera_soul_drain.kind, "melee_arc");
  assert.equal(kits.vespera_grave_eruption.kind, "aoe_self");
  assert.equal(kits.vespera_undead_army.kind, "summon_allies");
  assert.equal(kits.vespera_undead_army.minPhase, 2);
  assert.equal(kits.vespera_death_nova.kind, "aoe_self");
  assert.equal(kits.vespera_death_nova.minPhase, 2);
  assert.equal(kits.vespera_undead_army.summons.length, 2);
  assert.equal(ves.phases.length, 2);
  assert.equal(ves.phases[1].hpAtOrBelowPercent, 50, "phase 2 at 50% HP");
  assert.equal(ves.boss.intro.cinematicId, "vespera_intro");
  assert.equal(ves.boss.intro.musicCue, "boss_vespera");
  // Presentation-only fields (toast, clue) are stripped by the server schema: check the raw JSON.
  const rawVes = JSON.parse(readFileSync(path.join(repoRoot, "shared", "data", "enemies.json"), "utf8")).enemies.find((e) => e.id === "vespera");
  assert.equal(rawVes.phases[1].enterToast, "VESPERA: NECROMANCER QUEEN");
  assert.equal(rawVes.boss.intro.name, "VESPERA, THE NECROMANCER QUEEN");
  assert.equal(rawVes.boss.intro.title, "MISTRESS OF THE FORGOTTEN GRAVEYARD");
  assert.equal(rawVes.boss.intro.awaitToast, "VESPERA AWAITS");
  assert.equal(rawVes.boss.death.clueTitle, "AN ANCIENT TABLET");
  assert.match(rawVes.boss.death.clueLine, /Temple of Mirrors/, "death clue points to Mission 4");
});

test("full Mission 3 encounter: 16 undead waves, Vespera boss, 4 scholar rescues and 3 grave-fire lanes", () => {
  const enc = data.encounters.encounters.find((e) => e.id === "m3_forgotten_graveyard");
  assert.ok(enc, "full Mission 3 layout exists");
  assert.equal(enc.missionId, "mission_3_forgotten_graveyard");
  assert.equal(enc.layout, "full");
  assert.equal(enc.default, true);
  assert.equal(enc.width, 13600);
  assert.equal(enc.enemyHpScale, 1.8);
  assert.equal(enc.sections.length, 12);
  assert.equal(enc.waves.length, 17);
  const regular = enc.waves.filter((w) => w.trigger !== "boss_intro");
  assert.equal(regular.length, 16);
  assert.equal(regular.reduce((n, w) => n + w.spawns.length, 0), 62);
  const kinds = new Set(regular.flatMap((w) => w.spawns.map((s) => s.enemyId)));
  assert.deepEqual([...kinds].sort(), ["bone_archer", "skeleton_warrior"], "regular waves use only the two undead types");
  const bossWave = enc.waves.find((w) => w.id === "boss_spawn");
  assert.equal(bossWave?.trigger, "boss_intro");
  assert.equal(bossWave?.triggerX, 12560);
  assert.equal(bossWave?.spawns[0]?.enemyId, "vespera");
  assert.equal(enc.boss.enemyId, "vespera");
  assert.equal(enc.boss.arenaX0, 12500);
  assert.equal(enc.boss.arenaX1, 13600);
  assert.equal(enc.boss.spawnX, 13160);
  assert.equal(enc.boss.cutscene.id, "mission_3_boss_vespera", "Vespera arrival video cutscene is configured");
  assert.equal(enc.boss.defeatCutscene.id, "mission_3_boss_defeat", "Vespera defeat video cutscene is configured");
  assert.equal(enc.civilians.length, 4);
  assert.equal(enc.loot.length, 10);
  // Spawns with their own height (catacombs archers on the walkway) stand on a solid top.
  for (const w of enc.waves) {
    for (const sp of w.spawns) {
      if (sp.y === undefined) continue;
      const on = enc.terrain.solids.find((s) => sp.x >= s.x0 && sp.x <= s.x1 && Math.abs(sp.y - s.top) < 0.01);
      assert.ok(on, `wave ${w.id} spawn at x ${sp.x} stands on a solid top at y ${sp.y}`);
    }
  }
  for (const s of enc.terrain.solids) {
    for (const w of enc.waves) {
      for (const sp of w.spawns) {
        if (sp.patrolFromX === undefined) continue;
        if (sp.y !== undefined && Math.abs(sp.y - s.top) < 0.01) continue;
        assert.ok(!(sp.patrolFromX < s.x1 && sp.patrolToX > s.x0), `wave ${w.id} patrol overlaps solid ${s.id}`);
      }
    }
  }
  // Green grave-fire lanes (same lane hazard system as Mission 2, new kind).
  assert.equal(enc.hazards.length, 3);
  const lanes = enc.hazards.map((h) => [h.id, h.x0, h.x1]);
  assert.deepEqual(lanes, [
    ["grave_mist_fire", 2560, 3120],
    ["green_flames_fire", 7680, 8040],
    ["grave_procession_fire", 10080, 10440],
  ]);
  for (const hz of enc.hazards) {
    assert.equal(hz.kind, "grave_fire");
    assert.equal(hz.name, "Grave Fire");
    assert.ok(hz.sectionId, "lane names its section");
    const safe = hz.periodSeconds - hz.warningSeconds - hz.activeSeconds;
    const crossing = (hz.x1 - hz.x0) / 205;
    assert.ok(safe >= crossing + 0.4, `${hz.id}: safe window ${safe.toFixed(2)} s fits a crossing (${crossing.toFixed(2)} s + 0.4 s)`);
    assert.ok(hz.damage > 0 && hz.knockback > 0, `${hz.id}: deals damage and knockback`);
    const sec = enc.sections.find((s) => s.id === hz.sectionId);
    assert.ok(sec && hz.x0 >= sec.x0 && hz.x1 <= sec.x1, `${hz.id} sits inside its section`);
    for (const s of enc.terrain.solids) {
      assert.ok(!(s.x1 > hz.x0 && s.x0 < hz.x1), `${hz.id}: no solid ${s.id} blocks the lane`);
    }
  }
  // Online co-op slice for Mission 3.
  const slice = data.encounters.encounters.find((e) => e.id === "m3_graveyard_slice");
  assert.ok(slice, "Mission 3 co-op slice exists");
  assert.equal(slice.missionId, "mission_3_forgotten_graveyard");
  assert.equal(slice.width, 2600);
  assert.equal(slice.sections, undefined);
  assert.equal(slice.waves.length, 4);
  assert.equal(slice.waves.reduce((n, w) => n + w.spawns.length, 0), 10);
  assert.equal(slice.civilians.length, 4);
  assert.equal(slice.loot.length, 3);
  assert.equal(slice.hazards, undefined, "the slice has no hazard lanes");
  const sliceKinds = new Set(slice.waves.flatMap((w) => w.spawns.map((s) => s.enemyId)));
  assert.deepEqual([...sliceKinds].sort(), ["bone_archer", "skeleton_warrior"]);
});

test("Mission 4: The Temple of Mirrors follows the Narrative Bible and ends the chain", () => {
  const m4 = data.missions.missions[3];
  assert.ok(m4, "fourth mission exists");
  assert.equal(m4.id, "mission_4_temple_of_mirrors");
  assert.equal(m4.order, 4);
  assert.equal(m4.chapter, "Mission 4");
  assert.equal(m4.name, "The Temple of Mirrors");
  assert.equal(m4.nextMissionId, null, "Mission 4 is the last mission in this build");
  assert.equal(m4.encounterId, "m4_mirror_slice", "online co-op uses the compact Mission 4 slice");
  assert.equal(m4.environmentTheme, "temple_of_mirrors");
  assert.equal(m4.music.exploration, "mission_4_explore");
  assert.equal(m4.music.combat, "mission_4_combat");
  assert.equal(m4.music.boss, "boss_thyria");
  assert.equal(m4.music.victory, "mission_4_victory");
  assert.deepEqual(
    m4.sections.map((s) => s.id),
    [
      "temple_gate", "marble_steps", "hall_of_mirrors", "petrified_gallery", "gorgon_roost", "pillar_vault",
      "mirror_court", "oracle_chamber", "sun_terrace", "queens_antechamber", "inner_sanctum", "thyria_throne",
    ],
  );
  assert.equal(m4.sections.length, 12);
  assert.equal(m4.sections.reduce((sum, s) => sum + s.targetSeconds, 0), 1030);
  assert.equal(m4.boss.enemyId, "thyria");
  assert.equal(m4.boss.sectionId, "thyria_throne");
  assert.equal(m4.boss.introCinematicId, "thyria_intro");
  assert.equal(m4.cutscene, undefined, "server schema keeps gameplay fields only");
  assert.equal(m4.civilians.length, 4);
  assert.match(m4.completion.summary, /Skyreach Peaks/, "Mission 4 completion hooks the Skyreach Peaks (Mission 5)");
  const rawMissions = JSON.parse(readFileSync(path.join(repoRoot, "shared", "data", "missions.json"), "utf8"));
  const rawM4 = rawMissions.missions.find((m) => m.id === "mission_4_temple_of_mirrors");
  assert.equal(rawM4.completion.bossDefeated, "Thyria, the Gorgon Queen");
  assert.equal(rawM4.cutscene.video, "res://assets/video/mission_4_intro.ogv", "Mission 4 has a pre-mission cutscene video (mission_4_intro)");
  assert.equal(rawM4.boss.stopEnemySpawnsOnDeath, true);
  assert.match(rawM4.briefing, /Petrified/);
  assert.doesNotMatch(rawM4.briefing, /Petrifed/);
});

test("gorgon faction: Petrified Guardian, Gorgon Stalker, Petrified Sentinel and Thyria, the Gorgon Queen", () => {
  const gorgons = data.enemies.factions.find((f) => f.id === "gorgons");
  assert.ok(gorgons, "gorgons faction exists");
  assert.deepEqual([...gorgons.enemyIds].sort(), ["gorgon_stalker", "petrified_guardian", "petrified_sentinel", "thyria"]);
  const byId = new Map(data.enemies.enemies.map((e) => [e.id, e]));
  const gd = byId.get("petrified_guardian");
  assert.ok(gd);
  assert.equal(gd.tier, "regular");
  assert.equal(gd.factionId, "gorgons");
  assert.equal(gd.stats.hp, 75);
  assert.equal(gd.ai.profile, "heavy_melee");
  assert.deepEqual(gd.attacks.map((a) => a.kind).sort(), ["aoe_self", "melee_arc"]);
  const st = byId.get("gorgon_stalker");
  assert.ok(st);
  assert.equal(st.tier, "regular");
  assert.equal(st.stats.hp, 42);
  assert.equal(st.ai.profile, "ranged_kiter");
  assert.equal(st.attacks[0].kind, "projectile");
  assert.equal(st.attacks[0].animation, "attack_bow");
  const se = byId.get("petrified_sentinel");
  assert.ok(se);
  assert.equal(se.tier, "elite");
  assert.equal(se.stats.hp, 120);
  assert.deepEqual(se.attacks.map((a) => a.kind).sort(), ["melee_arc", "projectile"]);
  const th = byId.get("thyria");
  assert.ok(th);
  assert.equal(th.tier, "boss");
  assert.equal(th.name, "Thyria, the Gorgon Queen");
  assert.equal(th.factionId, "gorgons");
  assert.equal(th.stats.hp, 2600);
  assert.equal(th.attacks.length, 6, "Thyria has the six abilities from the Narrative Bible");
  const kits = Object.fromEntries(th.attacks.map((a) => [a.id, a]));
  assert.equal(kits.thyria_mirror_illusion.kind, "summon_allies");
  assert.equal(kits.thyria_mirror_illusion.summons[0].enemyId, "gorgon_stalker");
  assert.equal(kits.thyria_petrifying_gaze.kind, "melee_arc");
  assert.equal(kits.thyria_serpent_strike.kind, "melee_arc");
  assert.equal(kits.thyria_stone_curse.kind, "aoe_self");
  assert.equal(kits.thyria_serpent_army.kind, "summon_allies");
  assert.equal(kits.thyria_serpent_army.minPhase, 2);
  assert.equal(kits.thyria_serpent_army.summons.length, 2);
  assert.equal(kits.thyria_stone_prison.kind, "aoe_self");
  assert.equal(kits.thyria_stone_prison.minPhase, 2);
  assert.equal(th.phases.length, 2);
  assert.equal(th.phases[1].hpAtOrBelowPercent, 50, "phase 2 at 50% HP");
  assert.equal(th.boss.intro.cinematicId, "thyria_intro");
  assert.equal(th.boss.intro.musicCue, "boss_thyria");
  // Presentation-only fields (toast, name plate, clue) are stripped by the server schema: check the raw JSON.
  const rawThy = JSON.parse(readFileSync(path.join(repoRoot, "shared", "data", "enemies.json"), "utf8")).enemies.find((e) => e.id === "thyria");
  assert.equal(rawThy.phases[1].enterToast, "THYRIA: GORGON QUEEN");
  assert.equal(rawThy.boss.intro.name, "THYRIA, THE GORGON QUEEN");
  assert.equal(rawThy.boss.intro.title, "MISTRESS OF THE TEMPLE OF MIRRORS");
  assert.equal(rawThy.boss.intro.awaitToast, "THYRIA AWAITS");
  assert.equal(rawThy.boss.death.clueTitle, "THE EYE OF TRUTH");
  assert.match(rawThy.boss.death.clueLine, /Skyreach Peaks/, "death clue points to Mission 5");
});

test("full Mission 4 encounter: 16 gorgon waves, Thyria boss, 4 traveller rescues and 3 mirror-beam lanes", () => {
  const enc = data.encounters.encounters.find((e) => e.id === "m4_temple_of_mirrors");
  assert.ok(enc, "full Mission 4 layout exists");
  assert.equal(enc.missionId, "mission_4_temple_of_mirrors");
  assert.equal(enc.layout, "full");
  assert.equal(enc.default, true);
  assert.equal(enc.width, 14200);
  assert.equal(enc.enemyHpScale, 2);
  assert.equal(enc.sections.length, 12);
  assert.equal(enc.waves.length, 17);
  const regular = enc.waves.filter((w) => w.trigger !== "boss_intro");
  assert.equal(regular.length, 16);
  assert.equal(regular.reduce((n, w) => n + w.spawns.length, 0), 62);
  const kinds = new Set(regular.flatMap((w) => w.spawns.map((s) => s.enemyId)));
  assert.deepEqual([...kinds].sort(), ["gorgon_stalker", "petrified_guardian", "petrified_sentinel"], "regular waves use only the gorgon types");
  const counts = {};
  for (const w of regular) for (const sp of w.spawns) counts[sp.enemyId] = (counts[sp.enemyId] || 0) + 1;
  assert.deepEqual(counts, { petrified_guardian: 31, gorgon_stalker: 25, petrified_sentinel: 6 });
  const bossWave = enc.waves.find((w) => w.id === "boss_spawn");
  assert.equal(bossWave?.trigger, "boss_intro");
  assert.equal(bossWave?.triggerX, 12860);
  assert.equal(bossWave?.spawns[0]?.enemyId, "thyria");
  assert.equal(enc.boss.enemyId, "thyria");
  assert.equal(enc.boss.arenaX0, 12800);
  assert.equal(enc.boss.arenaX1, 14200);
  assert.equal(enc.boss.spawnX, 13460);
  assert.equal(enc.boss.cutscene.id, "mission_4_boss_thyria", "Thyria arrival video cutscene is configured");
  assert.equal(enc.boss.defeatCutscene.id, "mission_4_boss_defeat", "Thyria defeat video cutscene is configured");
  assert.equal(enc.civilians.length, 4);
  assert.equal(enc.loot.length, 10);
  // Mirror beam lanes.
  assert.equal(enc.hazards.length, 3);
  const lanes = enc.hazards.map((h) => [h.id, h.x0, h.x1]);
  assert.deepEqual(lanes, [
    ["hall_of_mirrors_beam", 2540, 3100],
    ["mirror_court_beam", 7940, 8300],
    ["sun_terrace_beam", 10440, 10800],
  ]);
  for (const hz of enc.hazards) {
    assert.equal(hz.kind, "mirror_beam");
    assert.equal(hz.name, "Mirror Beam");
    assert.ok(hz.sectionId, "lane names its section");
    const safe = hz.periodSeconds - hz.warningSeconds - hz.activeSeconds;
    const crossing = (hz.x1 - hz.x0) / 205;
    assert.ok(safe >= crossing + 0.4, `${hz.id}: safe window ${safe.toFixed(2)} s fits a crossing (${crossing.toFixed(2)} s + 0.4 s)`);
    assert.ok(hz.damage > 0 && hz.knockback > 0, `${hz.id}: deals damage and knockback`);
    const sec = enc.sections.find((s) => s.id === hz.sectionId);
    assert.ok(sec && hz.x0 >= sec.x0 && hz.x1 <= sec.x1, `${hz.id} sits inside its section`);
    for (const s of enc.terrain.solids) {
      assert.ok(!(s.x1 > hz.x0 && s.x0 < hz.x1), `${hz.id}: no solid ${s.id} blocks the lane`);
    }
  }
  // Loot containers and captured travellers never sit inside a mirror-beam lane.
  for (const hz of enc.hazards) {
    for (const l of enc.loot) {
      assert.ok(!(l.x >= hz.x0 && l.x <= hz.x1), `${l.id}: loot container at x ${l.x} is not inside lane ${hz.id}`);
    }
    for (const c of enc.civilians) {
      assert.ok(!(c.x >= hz.x0 && c.x <= hz.x1), `${c.id}: civilian at x ${c.x} is not inside lane ${hz.id}`);
    }
  }
  // Online co-op slice for Mission 4.
  const slice = data.encounters.encounters.find((e) => e.id === "m4_mirror_slice");
  assert.ok(slice, "Mission 4 co-op slice exists");
  assert.equal(slice.missionId, "mission_4_temple_of_mirrors");
  assert.equal(slice.width, 2600);
  assert.equal(slice.sections, undefined);
  assert.equal(slice.waves.length, 4);
  assert.equal(slice.waves.reduce((n, w) => n + w.spawns.length, 0), 10);
  assert.equal(slice.civilians.length, 4);
  assert.equal(slice.loot.length, 3);
  assert.equal(slice.hazards, undefined, "the slice has no hazard lanes");
  const sliceKinds = new Set(slice.waves.flatMap((w) => w.spawns.map((s) => s.enemyId)));
  assert.deepEqual([...sliceKinds].sort(), ["gorgon_stalker", "petrified_guardian", "petrified_sentinel"]);
});

test("Rusk is the 128 px bandit captain with the Phase 6 boss kit", () => {
  const rusk = data.enemies.enemies.find((enemy) => enemy.id === "rusk");
  assert.ok(rusk);
  assert.equal(rusk.name, "Rusk, the Bandit Captain");
  assert.equal(rusk.tier, "boss");
  assert.equal(rusk.sprite.visualHeight, 128);
  assert.equal(rusk.sprite.cellWidth, 224);
  assert.equal(rusk.sprite.cellHeight, 192);
  assert.equal(rusk.poise?.maxPoise, 140);
  assert.equal(rusk.poise?.breakSeconds, 2.4);
  assert.deepEqual(
    rusk.attacks.map((attack) => attack.name),
    ["Cleaver Smash", "Ground Slam", "Shoulder Charge", "Blazing Flask", "Berserker Rage", "Whirlwind Cleave", "Reinforcements"],
  );
  const flask = rusk.attacks.find((attack) => attack.id === "rusk_blazing_flask");
  assert.ok(flask);
  assert.equal(flask.kind, "projectile");
  assert.ok(flask.splashRadius > 0 && flask.splashDamageScale > 0, "Blazing Flask explodes in an area");
  const whirlwind = rusk.attacks.find((attack) => attack.id === "rusk_whirlwind");
  assert.ok(whirlwind);
  assert.equal(whirlwind.kind, "aoe_self");
  assert.equal(whirlwind.minPhase, 2);
  const charge = rusk.attacks.find((attack) => attack.id === "rusk_shoulder_charge");
  assert.ok(charge);
  assert.equal(charge.kind, "charge");
  assert.ok(charge.wallImpactStaggerSeconds > 0);
  assert.equal(rusk.sprite.visualHeight, 128);
  assert.equal(rusk.sprite.feetX, 112);
  assert.equal(rusk.sprite.feetY, 184);

  const rage = rusk.attacks.find((attack) => attack.id === "rusk_berserker_rage");
  assert.ok(rage);
  assert.equal(rage.kind, "self_buff");
  assert.equal(rage.minPhase, 2);
  assert.equal(rage.dealsDamage, false);
  assert.equal(rage.durationSeconds, 7);
  assert.deepEqual(rage.buffModifiers, { attackSpeedPercent: 35, moveSpeedPercent: 25 });

  const reinforcements = rusk.attacks.find((attack) => attack.id === "rusk_reinforcements");
  assert.ok(reinforcements);
  assert.equal(reinforcements.kind, "summon_allies");
  assert.equal(reinforcements.minPhase, 1);
  assert.equal(reinforcements.maxUses, 2);
  assert.equal(reinforcements.dealsDamage, false);
  assert.deepEqual(reinforcements.summons, [
    { enemyId: "bandit_swordsman", count: 2 },
    { enemyId: "bandit_archer", count: 1 },
  ]);

  assert.equal(rusk.phases?.length, 2);
  assert.equal(rusk.phases?.[0]?.hpAtOrBelowPercent, 100);
  assert.equal(rusk.phases?.[1]?.hpAtOrBelowPercent, 50);
  assert.ok(!("rusk_berserker_rage" in (rusk.phases?.[0]?.attackWeights ?? {})));
  assert.equal(rusk.phases?.[1]?.attackWeights.rusk_berserker_rage, 3);
  assert.equal(rusk.boss?.intro.cinematicId, "rusk_intro");
  assert.equal(rusk.boss?.intro.musicCue, "boss_rusk");
  assert.equal(rusk.boss?.death.stopEnemySpawns, true);
  assert.ok(!("rusk_whirlwind" in (rusk.phases?.[0]?.attackWeights ?? {})), "Whirlwind Cleave is locked to the enraged phase");
  assert.equal(rusk.phases?.[1]?.attackWeights.rusk_whirlwind, 3);
  assert.ok(rusk.phases?.[1]?.attackGapSeconds < rusk.phases?.[0]?.attackGapSeconds, "enraged phase attacks faster");
});

test("full Mission 1 encounter layout is data-driven and wired to the boss", () => {
  const enc = data.encounters.encounters.find((e) => e.id === "m1_bandit_territory");
  assert.ok(enc, "full Mission 1 layout exists");
  assert.equal(enc.layout, "full");
  assert.equal(enc.default, true);
  assert.equal(enc.width, 14800);
  assert.equal(enc.sections.length, 12);
  assert.equal(enc.waves.length, 18);
  assert.equal(enc.waves.reduce((n, w) => n + w.spawns.length, 0), 72);
  assert.equal(enc.enemyHpScale, 2);
  assert.equal(enc.civilians.length, 4);
  assert.equal(enc.loot.length, 14);
  assert.equal(enc.boss.enemyId, "rusk");
  assert.equal(enc.boss.arenaX0, 13680);
  assert.equal(enc.boss.arenaX1, 14720);
  const bossWave = enc.waves.find((w) => w.id === "boss_spawn");
  assert.equal(bossWave?.trigger, "boss_intro");
  assert.equal(bossWave?.spawns[0]?.enemyId, "rusk");
  const kinds = new Set(enc.waves.flatMap((w) => w.spawns.map((s) => s.enemyId)));
  for (const id of ["bandit_swordsman", "bandit_archer", "bandit_brute", "bandit_commander", "rusk"]) {
    assert.ok(kinds.has(id), `full Mission 1 uses ${id}`);
  }
  // A spawn with its own height must stand on the top of a solid block (for
  // example a camp guard on the raised watch deck), never in the air or in a base.
  for (const w of enc.waves) {
    for (const sp of w.spawns) {
      if (sp.y === undefined) continue;
      const on = enc.terrain.solids.find((s) => sp.x >= s.x0 && sp.x <= s.x1 && Math.abs(sp.y - s.top) < 0.01);
      assert.ok(on, `wave ${w.id} spawn at x ${sp.x} stands on a solid top at y ${sp.y}`);
    }
  }
  for (const s of enc.terrain.solids) {
    for (const w of enc.waves) {
      for (const sp of w.spawns) {
        if (sp.patrolFromX === undefined) continue;
        // Ground patrols must not overlap a solid block. A spawn placed on top of
        // a solid (spawn y = its top, for example a guard on a raised deck) may
        // patrol across it.
        if (sp.y !== undefined && Math.abs(sp.y - s.top) < 0.01) continue;
        assert.ok(!(sp.patrolFromX < s.x1 && sp.patrolToX > s.x0), `wave ${w.id} patrol overlaps solid ${s.id}`);
      }
    }
  }
  const slice = data.encounters.encounters.find((e) => e.id === "m1_forest_road_slice");
  assert.ok(slice, "Phase 4 slice layout is kept for the multiplayer server");
  assert.equal(data.encounters.encounters[0].id, "m1_forest_road_slice");
});

test("Phase 2 hero abilities follow the 2026-12-21 design update", () => {
  const templar = data.heroes.heroes.find((hero) => hero.id === "templar");
  assert.ok(templar);
  assert.deepEqual(templar.abilities.map((a) => a.id), ["sword_slash", "shield"]);
  const shield = templar.abilities[1];
  assert.equal(shield.kind, "shield");
  assert.equal(shield.targeting, "cursor_ally_or_self");
  assert.equal(shield.manaCost, 40);
  assert.equal(shield.cooldownSeconds, 11);
  assert.equal(shield.shield, 60);
  assert.equal(shield.durationSeconds, 6);
  assert.equal(shield.range, 480);

  const healer = data.heroes.heroes.find((hero) => hero.id === "healer");
  assert.ok(healer);
  assert.deepEqual(healer.abilities.map((a) => a.id), ["radiant_bolt", "heal"]);
  const heal = healer.abilities[1];
  assert.equal(heal.kind, "area_heal");
  assert.equal(heal.targeting, "aimed_point");
  assert.equal(heal.manaCost, 40);
  assert.equal(heal.cooldownSeconds, 10);
  assert.equal(heal.healing, 30);
  assert.equal(heal.radius, 100);
  assert.equal(heal.range, 480);
  const bolt = healer.abilities[0];
  assert.equal(bolt.kind, "projectile");
  assert.equal(bolt.baseDamage, 0);
  assert.equal(bolt.damageScale, 1);
  assert.equal(bolt.healing, undefined);

  for (const hero of data.heroes.heroes) {
    assert.equal(hero.abilities.length, 2);
    assert.equal(hero.abilities[0].inputSlot, "primary");
    assert.equal(hero.abilities[1].inputSlot, "ability1");
    for (const ability of hero.abilities) {
      assert.ok(ability.cooldownSeconds > 0, `${ability.id} needs a cooldown`);
      assert.ok(ability.animation && ability.vfx, `${ability.id} needs animation and vfx`);
    }
  }
});

test("training arena data is configurable and wired to buffs", () => {
  const { arena, dummies, spawns, pedestals } = data.training;
  assert.equal(arena.width, 1280);
  assert.equal(arena.groundY, 320);
  const sparring = dummies.find((d) => d.id === "sparring_dummy");
  assert.ok(sparring);
  assert.equal(sparring.attacks.length, 1);
  assert.equal(sparring.attacks[0].kind, "melee_arc");
  assert.ok(spawns.some((s) => s.dummyId === "sparring_dummy"));
  const buffIds = new Set(data.buffs.buffs.map((b) => b.id));
  for (const pedestal of pedestals) {
    assert.ok(buffIds.has(pedestal.buffId));
  }
});

test("optional tutorial: data-driven steps use real input actions", () => {
  const tutorial = data.training.tutorial;
  assert.ok(tutorial, "training.json has a tutorial block");
  assert.ok(tutorial.title.length > 0 && tutorial.subtitle.length > 0);
  assert.ok(tutorial.completeTitle.length > 0 && tutorial.completeText.length > 0);
  assert.ok(tutorial.stepDoneSeconds > 0, "completed steps pause briefly before the next step");
  assert.deepEqual(
    tutorial.steps.map((s) => s.goal),
    ["move", "jump", "attack", "ability", "block", "dash", "interact"],
  );
  const ids = new Set(tutorial.steps.map((s) => s.id));
  assert.equal(ids.size, tutorial.steps.length, "every tutorial step has a unique id");
  const actions = new Set([
    "move_left", "move_right", "jump", "crouch", "primary_attack", "use_ability",
    "block", "dash", "use_potion", "interact", "revive", "pause",
  ]);
  const placeholders = new Set();
  for (const step of tutorial.steps) {
    assert.ok(step.title.length > 0 && step.text.length > 0, `step ${step.id} has a title and text`);
    for (const match of step.text.matchAll(/\{([a-z_]+)\}/g)) {
      assert.ok(actions.has(match[1]), `step ${step.id} placeholder {${match[1]}} is a real input action`);
      placeholders.add(match[1]);
    }
  }
  // The tutorial names the core controls, and its numbers are usable.
  for (const name of ["move_left", "move_right", "jump", "primary_attack", "use_ability", "block", "dash", "interact"]) {
    assert.ok(placeholders.has(name), `tutorial text names {${name}}`);
  }
  const move = tutorial.steps.find((s) => s.goal === "move");
  assert.ok(move.amount > 0 && move.amount < data.training.arena.width, "move step distance fits the arena");
  const block = tutorial.steps.find((s) => s.goal === "block");
  assert.ok(block.seconds > 0 && block.seconds < 5, "block hold time is short");
  // The attack step needs dummies in the arena, and the pedestal step needs buffs.
  assert.ok(data.training.spawns.length >= 1, "the arena has dummies to hit");
  assert.ok(data.training.pedestals.length >= 1, "the arena has pedestals to interact with");
});
