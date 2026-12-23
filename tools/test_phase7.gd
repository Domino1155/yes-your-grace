extends SceneTree
##
## Phase 7 headless test: Loot, Inventory and Player Progression.
##   A. Data: progression.json (save rules), loot.json (containers, mana/future rewards,
##      worldPickup), buffs.json (6 buffs with duration, strength, visual effect)
##   B. PlayerProfile pure logic: defaults, normalize/clamp, XP, levels, record_mission
##   C. Profile autoload: solo persistence (potions, progression, future unlocks, key),
##      save/reload from disk, reset
##   D. Full mission scene: potion inventory from the profile, HUD count, 3-potion cap,
##      potion use, potion collection, mana pickup, future unlock pickup, buff pickup with
##      FX + HUD indicator + strength text, buff expiration, no free refill on respawn,
##      container loot tables (potion/buff/mana/future/nothing), Mission Success saves the
##      profile once, replay keeps saved potions, slice start/respawn unchanged
##

const GROUND := 320.0
const DEFAULT_PROFILE_PATH := "user://profile.json"
const TMP_PROFILE_PATH := "user://test_phase7_profile.json"
const BUFF_IDS := ["damage_up", "attack_speed_up", "move_speed_up", "bonus_health", "damage_reduction", "mana_regen"]
const BUFF_MODIFIER := {
	"damage_up": ["damagePercent", 25.0],
	"attack_speed_up": ["attackSpeedPercent", 20.0],
	"move_speed_up": ["moveSpeedPercent", 20.0],
	"bonus_health": ["bonusMaxHpPercent", 30.0],
	"damage_reduction": ["damageReduction", 25.0],
	"mana_regen": ["manaRegenPercent", 100.0],
}
const BUFF_DURATION := {
	"damage_up": 20.0, "attack_speed_up": 20.0, "move_speed_up": 20.0,
	"bonus_health": 20.0, "damage_reduction": 15.0, "mana_regen": 20.0,
}

var passed := 0
var failed := 0
var failures: Array = []
var section_name := ""
var balance: Dictionary = {}
var heroes_data: Dictionary = {}
var buffs_data: Dictionary = {}
var missions_data: Dictionary = {}
var loot_data: Dictionary = {}
var progression_data: Dictionary = {}
var save: Dictionary = {}
var rules: CombatRules = null
var keep_alive_node: Node = null
## The `Profile` autoload node (tools scripts live outside res://, so autoload
## identifiers are not visible here; fetch the node from the scene tree).
var Profile: Node = null


func _initialize() -> void:
	balance = _read_json("res://data/balance.json")
	heroes_data = _read_json("res://data/heroes.json")
	buffs_data = _read_json("res://data/buffs.json")
	missions_data = _read_json("res://data/missions.json")
	loot_data = _read_json("res://data/loot.json")
	progression_data = _read_json("res://data/progression.json")
	save = PlayerProfile.save_block(progression_data)
	rules = RulesScript.from_balance(balance)
	_run()


const RulesScript = preload("res://src/combat/combat_rules.gd")


func _run() -> void:
	await process_frame
	Profile = root.get_node_or_null("Profile")
	if Profile == null:
		print("PHASE 7 TEST: cannot find the Profile autoload")
		quit(1)
		return
	_section_data()
	_section_profile_logic()
	_section_profile_autoload()
	await _section_mission_scene()
	await _section_slice_unchanged()
	print("")
	print("PHASE 7 TEST: %d passed, %d failed" % [passed, failed])
	for f in failures:
		print("  FAIL " + str(f))
	quit(1 if failed > 0 else 0)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _read_json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		return parsed
	return {}


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		failures.append("[%s] %s" % [section_name, label])


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	var ok := false
	if actual is float or expected is float:
		ok = absf(float(actual) - float(expected)) < 0.0001
	else:
		ok = actual == expected
	if not ok:
		failed += 1
		failures.append("[%s] %s (expected %s, got %s)" % [section_name, label, str(expected), str(actual)])
	else:
		passed += 1


func _wait_frames(count: int) -> void:
	for i in count:
		await process_frame


func _wait_physics(count: int) -> void:
	for i in count:
		await physics_frame


func _wait_until(predicate: Callable, max_frames: int) -> bool:
	for i in max_frames:
		await physics_frame
		if predicate.call():
			return true
	return bool(predicate.call())


func _hero_def(hero_id: String) -> Dictionary:
	for entry in heroes_data.get("heroes", []):
		if entry is Dictionary and str(entry.get("id", "")) == hero_id:
			return entry
	return {}


func _buff_def(buff_id: String) -> Dictionary:
	for entry in buffs_data.get("buffs", []):
		if entry is Dictionary and str(entry.get("id", "")) == buff_id:
			return entry
	return {}


func _loot_table(table_id: String) -> Dictionary:
	for entry in loot_data.get("lootTables", []):
		if entry is Dictionary and str(entry.get("id", "")) == table_id:
			return entry
	return {}


func _loot_events_of(m: Node, ev_type: String) -> Array:
	var out: Array = []
	for ev in m.loot_events:
		if ev is Dictionary and str((ev as Dictionary).get("type", "")) == ev_type:
			out.append(ev)
	return out


func _fx_texts(m: Node) -> Array:
	var out: Array = []
	for n in m.fx.numbers:
		if n is Dictionary:
			out.append(str((n as Dictionary).get("text", "")))
	return out


func _make_mission(encounter_id: String = "") -> Node:
	var hero := _hero_def("archer")
	var hero_name := str(hero.get("name", "Archer"))
	var mission_node = load("res://src/mission/mission.gd").new()
	var payload := {
		"mode": "solo", "heroId": "archer", "heroName": hero_name,
		"missionId": "mission_1_bandit_territory", "missionName": "Bandit Territory",
		# Back from the pre-mission cutscene video: the mission starts at once (no
		# briefing, no section 1 story card).
		"cutsceneDone": true,
		"players": [{"slot": 0, "name": "PLAYER 1", "heroId": "archer", "heroName": hero_name}],
	}
	if encounter_id != "":
		payload["encounterId"] = encounter_id
	mission_node.setup(payload)
	root.add_child(mission_node)
	return mission_node


func _start_full(mission_node: Node) -> void:
	mission_node._begin_mission()
	await _wait_frames(2)
	mission_node._dismiss_story()
	await _wait_physics(3)


func _drop(m: Node, kind: String, extra: Dictionary = {}) -> void:
	var cmd := {"action": "dropPickup", "kind": kind, "dx": 8.0}
	for key in extra.keys():
		cmd[key] = extra[key]
	m.web_debug(cmd)


# ---------------------------------------------------------------------------
# A. Data
# ---------------------------------------------------------------------------

func _section_data() -> void:
	section_name = "data"
	# progression.json save block
	_eq(int(progression_data.get("schemaVersion", 0)), 1, "progression.json schemaVersion 1")
	_eq(str(save.get("soloStorageKey", "")), "realmbreakers.profile.v1", "progression.json soloStorageKey")
	_eq(int(save.get("startingPotions", -1)), 3, "progression.json startingPotions 3")
	_eq(int(save.get("maxPotions", -1)), 3, "progression.json maxPotions 3")
	_eq(int(save.get("maxPotions", -1)), rules.max_potions, "progression.json maxPotions matches balance rules.maxPotions")
	_var_check_int("save.version")
	var hero_entries: Array = save.get("heroes", [])
	_eq(hero_entries.size(), 5, "progression.json lists all 5 heroes")
	var all_unlocked := true
	var hero_ids: Array = []
	for entry in hero_entries:
		if not bool((entry as Dictionary).get("unlocked", false)):
			all_unlocked = false
		hero_ids.append(str((entry as Dictionary).get("heroId", "")))
	_check(all_unlocked, "progression.json: every roster hero is unlocked by default (existing hero select unchanged)")
	for hero in heroes_data.get("heroes", []):
		_check(hero_ids.has(str((hero as Dictionary).get("id", ""))), "progression.json has hero %s" % str((hero as Dictionary).get("id", "")))
	var xp: Dictionary = save.get("xp", {})
	_eq(int(xp.get("bandit", -1)), 5, "xp table: bandit 5")
	_eq(int(xp.get("boss", -1)), 150, "xp table: boss 150")
	_eq(int(xp.get("civilian", -1)), 25, "xp table: civilian 25")
	_eq(int(xp.get("container", -1)), 10, "xp table: container 10")
	_eq(int(xp.get("pickup", -1)), 5, "xp table: pickup 5")
	_eq(int(xp.get("missionComplete", -1)), 200, "xp table: missionComplete 200")
	var levels: Array = save.get("levels", [])
	_eq(levels.size(), 10, "levels: 10 thresholds")
	_eq(int(levels[0]), 0, "levels start at 0")
	var ascending := true
	for i in range(1, levels.size()):
		if int(levels[i]) <= int(levels[i - 1]):
			ascending = false
	_check(ascending, "levels are strictly ascending")
	var futures: Array = save.get("futureUnlocks", [])
	_check(futures.size() >= 1, "at least one future unlock item")
	var relic: Dictionary = futures[0] if futures.size() > 0 else {}
	_eq(str(relic.get("id", "")), "relic_shard", "future unlock: relic_shard")
	_check(str(relic.get("name", "")) != "" and str(relic.get("color", "")) != "", "future unlock has a name and a color")

	# loot.json containers
	var containers: Array = loot_data.get("containers", [])
	_eq(containers.size(), 4, "loot.json: 4 container types")
	var c_by_id := {}
	for c in containers:
		c_by_id[str((c as Dictionary).get("id", ""))] = c
	for pair in [["barrel", "attack"], ["wooden_crate", "attack"], ["treasure_chest", "interact"], ["supply_box", "interact"]]:
		var cid := str(pair[0])
		_check(c_by_id.has(cid), "loot.json has container %s" % cid)
		if c_by_id.has(cid):
			var cd: Dictionary = c_by_id[cid]
			_eq(str(cd.get("openMethod", "")), str(pair[1]), "container %s open method" % cid)
			_check(not _loot_table(str(cd.get("lootTableId", ""))).is_empty(), "container %s loot table exists" % cid)
			_check(str(cd.get("name", "")) != "", "container %s has a name" % cid)

	# loot.json worldPickup
	var wp: Dictionary = loot_data.get("worldPickup", {})
	_eq(float(wp.get("potionPickupRadius", 0.0)), 34.0, "worldPickup: potion radius 34")
	_eq(float(wp.get("buffPickupRadius", 0.0)), 34.0, "worldPickup: buff radius 34")
	_eq(float(wp.get("manaPickupRadius", 0.0)), 34.0, "worldPickup: mana radius 34")
	_eq(float(wp.get("defaultPickupRadius", 0.0)), 34.0, "worldPickup: default radius 34")
	_eq(float(wp.get("manaRestoreAmount", 0.0)), 40.0, "worldPickup: mana restore 40")
	_eq(str(wp.get("potionAtCapacity", "")), "leave_in_world", "worldPickup: potion at capacity stays in the world")
	_eq(str(wp.get("manaAtFull", "")), "leave_in_world", "worldPickup: mana at full stays in the world")

	# loot tables: weights, rewards
	var tables: Array = loot_data.get("lootTables", [])
	_eq(tables.size(), 4, "loot.json: 4 loot tables (one per container)")
	for t in tables:
		var table: Dictionary = t
		var total := 0.0
		var rewards := {}
		for entry in table.get("entries", []):
			total += float((entry as Dictionary).get("weight", 0.0))
			rewards[str((entry as Dictionary).get("reward", ""))] = true
		_eq(total, 100.0, "loot table %s weights total 100" % str(table.get("id", "")))
		_check(rewards.has("potion"), "loot table %s can give a health potion" % str(table.get("id", "")))
		_check(rewards.has("mana"), "loot table %s can give mana recovery" % str(table.get("id", "")))
		_check(rewards.has("future:relic_shard"), "loot table %s can give a future reward" % str(table.get("id", "")))
		# A treasure chest always holds loot; the other containers can be empty.
		if str(table.get("id", "")) != "treasure_chest":
			_check(rewards.has("nothing"), "loot table %s can give nothing (not every object holds loot)" % str(table.get("id", "")))
		for bid in BUFF_IDS:
			_check(rewards.has("buff:" + bid), "loot table %s can give buff %s" % [str(table.get("id", "")), bid])

	# buffs.json: 6 buffs with configurable duration/strength and a visual effect
	_eq((buffs_data.get("buffs", []) as Array).size(), 6, "buffs.json: 6 buffs")
	for bid in BUFF_IDS:
		var def := _buff_def(bid)
		_check(not def.is_empty(), "buff %s exists" % bid)
		if def.is_empty():
			continue
		var mod_spec: Array = BUFF_MODIFIER[bid]
		var mods: Dictionary = def.get("modifiers", {})
		_eq(absf(float(mods.get(str(mod_spec[0]), 0.0))), float(mod_spec[1]), "buff %s strength %s" % [bid, str(mod_spec[0])])
		_eq(absf(float(def.get("durationSeconds", 0.0))), float(BUFF_DURATION[bid]), "buff %s duration" % bid)
		_check(str(def.get("color", "")) != "" and str(def.get("applyVfx", "")) != "" and str(def.get("expireVfx", "")) != "", "buff %s has color, apply VFX and expire VFX" % bid)
		_check(str(def.get("name", "")) != "", "buff %s has a HUD name" % bid)
	_eq(float(balance.get("rules", {}).get("potionHealPercent", 0.0)), 0.4, "rules: potion heals 40% HP")
	_check(true, "HUD strength labels are checked on the live HUD in the mission scene section")


func _var_check_int(_label: String) -> void:
	_check(int(save.get("version", 0)) >= 1, "progression.json save.version >= 1")


# ---------------------------------------------------------------------------
# B. PlayerProfile pure logic
# ---------------------------------------------------------------------------

func _section_profile_logic() -> void:
	section_name = "profile_logic"
	var hero_ids: Array = ["archer", "templar", "berserker", "healer", "mage"]
	var mission_ids: Array = ["mission_1_bandit_territory"]
	var def := PlayerProfile.default_profile(save, 1000)
	_eq(int(def.get("potions", -1)), 3, "default profile: 3 potions")
	_eq(int(def.get("xp", -1)), 0, "default profile: 0 XP")
	_eq(int(def.get("level", -1)), 1, "default profile: level 1")
	_eq((def.get("unlockedHeroes", []) as Array).size(), 5, "default profile: 5 unlocked heroes")
	_eq((def.get("completedMissions", {}) as Dictionary).size(), 0, "default profile: no completed missions")
	_eq((def.get("futureUnlocks", {}) as Dictionary).size(), 0, "default profile: no future unlocks")

	# normalize clamps and filters
	var raw := {
		"potions": 9, "xp": 460, "unlockedHeroes": ["archer", "not_a_hero"],
		"completedMissions": {"mission_1_bandit_territory": {"count": 2, "bestSeconds": 120.555}, "fake_mission": {"count": 5}},
		"stats": {"banditsDefeated": 12, "bogus": 99},
		"futureUnlocks": {"relic_shard": 3, "not_real": 7},
	}
	var norm := PlayerProfile.normalize(raw, save, hero_ids, mission_ids, 2000)
	_eq(int(norm.get("potions", -1)), 3, "normalize: potions above the cap clamp to 3")
	_eq(int(norm.get("level", -1)), 4, "normalize: 460 XP is level 4 (thresholds 0/100/250/450 reached)")
	_eq((norm.get("completedMissions", {}) as Dictionary).has("fake_mission"), false, "normalize: unknown mission dropped")
	_eq(int(((norm.get("completedMissions", {}) as Dictionary)["mission_1_bandit_territory"] as Dictionary).get("count", 0)), 2, "normalize: known mission kept")
	_eq(int((norm.get("stats", {}) as Dictionary).get("banditsDefeated", 0)), 12, "normalize: stat kept")
	_eq((norm.get("stats", {}) as Dictionary).has("bogus"), false, "normalize: unknown stat dropped")
	_eq(int((norm.get("futureUnlocks", {}) as Dictionary).get("relic_shard", 0)), 3, "normalize: future unlock kept")
	_eq((norm.get("futureUnlocks", {}) as Dictionary).has("not_real"), false, "normalize: unknown future unlock dropped")
	_eq((norm.get("stats", {}) as Dictionary).get("deaths", -1), 0, "normalize: missing stats default to 0")
	var neg := PlayerProfile.normalize({"potions": -5, "xp": -10}, save, hero_ids, mission_ids, 2000)
	_eq(int(neg.get("potions", -1)), 0, "normalize: negative potions clamp to 0")
	_eq(int(neg.get("xp", -1)), 0, "normalize: negative XP clamps to 0")
	_check(not (neg.get("profileKey", "") as String).is_empty() == false, "normalize: no profile key unless stored")
	var weird := PlayerProfile.normalize("not a dictionary", save, hero_ids, mission_ids, 2000)
	_eq(int(weird.get("potions", -1)), 3, "normalize: invalid save falls back to defaults")

	# level thresholds
	_eq(PlayerProfile.level_for_xp(0, save.get("levels", []) as Array), 1, "level: 0 XP -> 1")
	_eq(PlayerProfile.level_for_xp(99, save.get("levels", []) as Array), 1, "level: 99 XP -> 1")
	_eq(PlayerProfile.level_for_xp(100, save.get("levels", []) as Array), 2, "level: 100 XP -> 2")
	_eq(PlayerProfile.level_for_xp(450, save.get("levels", []) as Array), 4, "level: 450 XP -> 4")
	_eq(PlayerProfile.level_for_xp(999999, save.get("levels", []) as Array), 10, "level: caps at the last threshold (10)")
	var default_profile := PlayerProfile.default_profile(save, 0)
	_eq(PlayerProfile.xp_for_next_level(default_profile, save), 100, "xp to next level at level 1 is 100")

	# XP per run
	var win_run := {"result": "success", "banditsDefeated": 72, "civiliansRescued": 4, "containersOpened": 14, "pickupsCollected": 10, "deaths": 2}
	_eq(PlayerProfile.xp_for_run(save, win_run), 72 * 5 + 4 * 25 + 14 * 10 + 10 * 5 + 150 + 200, "XP: full clear = kills + rescues + containers + pickups + boss + mission complete")
	var lose_run := {"result": "failed", "banditsDefeated": 10, "civiliansRescued": 1, "containersOpened": 2, "pickupsCollected": 3}
	_eq(PlayerProfile.xp_for_run(save, lose_run), 10 * 5 + 1 * 25 + 2 * 10 + 3 * 5, "XP: failed run gets no boss or completion bonus")

	# record_mission
	var p0 := PlayerProfile.default_profile(save, 0)
	var rec := PlayerProfile.record_mission(p0, save, "mission_1_bandit_territory", win_run, 300.5, 2, {"relic_shard": 1})
	var p1: Dictionary = rec["profile"]
	_eq(int(rec["xpGained"]), 72 * 5 + 4 * 25 + 14 * 10 + 10 * 5 + 150 + 200, "record: xpGained")
	_eq(int(p1["xp"]), int(rec["xpGained"]), "record: profile XP updated")
	_eq(int(rec["levelBefore"]), 1, "record: levelBefore 1")
	_eq(bool(rec["levelUp"]), true, "record: levelUp true")
	_eq(int(p1["potions"]), 2, "record: potions kept = the count after the mission")
	var comp: Dictionary = (p1["completedMissions"] as Dictionary)["mission_1_bandit_territory"]
	_eq(int(comp["count"]), 1, "record: completion count 1")
	_eq(float(comp["bestSeconds"]), 300.5, "record: best time stored")
	_eq(int((p1["stats"] as Dictionary)["missionsCompleted"]), 1, "record: stats.missionsCompleted 1")
	_eq(int((p1["stats"] as Dictionary)["bossesDefeated"]), 1, "record: stats.bossesDefeated 1")
	_eq(int((p1["stats"] as Dictionary)["banditsDefeated"]), 72, "record: stats.banditsDefeated 72")
	_eq(int((p1["stats"] as Dictionary)["deaths"]), 2, "record: stats.deaths 2")
	_eq(float((p1["stats"] as Dictionary)["playSeconds"]), 300.5, "record: stats.playSeconds")
	_eq(int((p1["futureUnlocks"] as Dictionary)["relic_shard"]), 1, "record: future unlock saved once")
	_eq((p0.get("completedMissions", {}) as Dictionary).size(), 0, "record: does not mutate the input profile")
	var rec2 := PlayerProfile.record_mission(p1, save, "mission_1_bandit_territory", win_run, 250.0, 9, {"relic_shard": 1})
	var p2: Dictionary = rec2["profile"]
	var comp2: Dictionary = (p2["completedMissions"] as Dictionary)["mission_1_bandit_territory"]
	_eq(int(comp2["count"]), 2, "record: second completion counts up")
	_eq(float(comp2["bestSeconds"]), 250.0, "record: best time improves")
	_eq(int(p2["potions"]), 3, "record: potions clamp to 3")
	_eq(int((p2["futureUnlocks"] as Dictionary)["relic_shard"]), 2, "record: future unlock stacks across runs")
	var rec3 := PlayerProfile.record_mission(p2, save, "mission_1_bandit_territory", lose_run, 60.0, 1, {})
	var p3: Dictionary = rec3["profile"]
	_eq(int((p3["stats"] as Dictionary)["missionsFailed"]), 1, "record: failed run adds missionsFailed")
	_eq(int(((p3["completedMissions"] as Dictionary)["mission_1_bandit_territory"] as Dictionary)["count"]), 2, "record: failed run does not change completion count")
	_eq(int(p3["potions"]), 1, "record: failed run keeps remaining potions")

	# profile keys
	_check(PlayerProfile.valid_key("rb_abcdef0123456789"), "key: valid rb_ key")
	_check(not PlayerProfile.valid_key("short"), "key: too short rejected")
	_check(not PlayerProfile.valid_key("has space in it"), "key: invalid characters rejected")
	_check(not PlayerProfile.valid_key(""), "key: empty rejected")
	_eq(PlayerProfile.new_key("0123456789abcdef0123456789abcdef"), "rb_0123456789abcdef0123456789abcdef", "key: new_key builds rb_ + hex")
	_check(PlayerProfile.valid_key(PlayerProfile.new_key("0123456789abcdef")), "key: generated key is valid")


# ---------------------------------------------------------------------------
# C. Profile autoload (solo persistence)
# ---------------------------------------------------------------------------

func _remove_file(path: String) -> void:
	var abs_path := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(abs_path)


func _section_profile_autoload() -> void:
	section_name = "profile_autoload"
	_remove_file(TMP_PROFILE_PATH)
	Profile.set_storage_path(TMP_PROFILE_PATH)
	Profile.reset_profile()
	_eq(Profile.storage_key(), "realmbreakers.profile.v1", "autoload: storage key from progression.json")
	_eq(Profile.max_potions(), 3, "autoload: max potions 3")
	_eq(Profile.potions(), 3, "autoload: new profile starts with 3 potions")
	_eq(Profile.xp(), 0, "autoload: new profile 0 XP")
	_eq(Profile.level(), 1, "autoload: new profile level 1")
	for hid in ["archer", "templar", "berserker", "healer", "mage"]:
		_check(Profile.hero_unlocked(hid), "autoload: %s unlocked by default" % hid)
	_check(not Profile.hero_unlocked("nobody"), "autoload: unknown hero is not unlocked")
	_check(not Profile.mission_completed("mission_1_bandit_territory"), "autoload: mission not completed yet")
	_eq(Profile.completion_count("mission_1_bandit_territory"), 0, "autoload: completion count 0")
	_check(not Profile.unlock_hero("nobody"), "autoload: unlock_hero rejects unknown hero")
	_check(not Profile.unlock_hero("archer"), "autoload: already unlocked hero returns false")
	_eq(Profile.future_count("relic_shard"), 0, "autoload: no future unlocks yet")

	# potion inventory rules
	_check(not Profile.add_potion(), "autoload: cannot add a potion at the 3-potion cap")
	_eq(Profile.potions(), 3, "autoload: still 3 after the refused add")
	_check(Profile.spend_potion(), "autoload: spend one potion")
	_eq(Profile.potions(), 2, "autoload: 2 left")
	_check(Profile.add_potion(), "autoload: add a potion below the cap")
	_eq(Profile.potions(), 3, "autoload: back to 3")
	_check(Profile.set_potions(1), "autoload: set potions to 1")
	_eq(Profile.potions(), 1, "autoload: 1 potion")
	_check(not Profile.set_potions(1), "autoload: setting the same count is a no-op")
	Profile.set_potions(99)
	_eq(Profile.potions(), 3, "autoload: set_potions clamps to 3")
	Profile.set_potions(-4)
	_eq(Profile.potions(), 0, "autoload: set_potions clamps to 0")
	_check(not Profile.spend_potion(), "autoload: cannot spend a potion at 0")
	Profile.set_potions(2)

	# future unlock items
	_eq(Profile.add_future_unlock("relic_shard", 1), 1, "autoload: add future unlock relic_shard -> 1")
	_eq(Profile.add_future_unlock("relic_shard", 2), 3, "autoload: add future unlock stacks -> 3")
	_eq(Profile.add_future_unlock("unknown_item", 1), 0, "autoload: unknown future item ignored")
	_eq(Profile.future_count("relic_shard"), 3, "autoload: future count 3")

	# record a mission run
	var run := {"result": "success", "banditsDefeated": 5, "civiliansRescued": 1, "containersOpened": 2, "pickupsCollected": 3, "deaths": 1}
	var expected_xp := 5 * 5 + 1 * 25 + 2 * 10 + 3 * 5 + 150 + 200
	var res: Dictionary = Profile.record_mission("mission_1_bandit_territory", run, 180.0, 1, {"relic_shard": 1})
	_eq(int(res.get("xpGained", 0)), expected_xp, "autoload: record_mission xpGained")
	_eq(Profile.xp(), expected_xp, "autoload: profile XP after the run")
	_eq(Profile.level(), 3, "autoload: XP %d -> level 3" % expected_xp)
	_check(bool(res.get("levelUp", false)), "autoload: levelUp reported")
	_eq(Profile.potions(), 1, "autoload: potions kept from the run")
	_check(Profile.mission_completed("mission_1_bandit_territory"), "autoload: mission marked complete")
	_eq(Profile.completion_count("mission_1_bandit_territory"), 1, "autoload: completion count 1")
	_eq(Profile.best_seconds("mission_1_bandit_territory"), 180.0, "autoload: best time 180 s")
	_eq(Profile.future_count("relic_shard"), 4, "autoload: future unlock from the run added once (3 + 1)")

	# persistence: saved to disk and reloaded
	_check(is_equal_approx(Profile.best_seconds("mission_1_bandit_territory"), 180.0), "autoload: best time readable")
	var file := FileAccess.open(TMP_PROFILE_PATH, FileAccess.READ)
	_check(file != null, "autoload: profile file written to disk")
	var disk: Variant = null
	if file != null:
		disk = JSON.parse_string(file.get_as_text())
		file.close()
	_check(disk is Dictionary, "autoload: profile file is valid JSON")
	_eq(Profile.storage_source(), TMP_PROFILE_PATH, "autoload: desktop storage path is the profile file")
	var writes_before: int = int(Profile.write_count())
	Profile.reload_from_storage()
	_eq(Profile.potions(), 1, "autoload: potions persisted across reload")
	_eq(Profile.xp(), expected_xp, "autoload: XP persisted across reload")
	_eq(Profile.level(), 3, "autoload: level persisted across reload")
	_eq(Profile.future_count("relic_shard"), 4, "autoload: future unlocks persisted across reload")
	_eq(Profile.completion_count("mission_1_bandit_territory"), 1, "autoload: completed missions persisted across reload")
	_check(Profile.hero_unlocked("mage"), "autoload: unlocked heroes persisted across reload")
	_check(Profile.is_loaded_from_storage(), "autoload: reload reports loaded from storage")
	_check(Profile.write_count() >= writes_before, "autoload: writes counted")
	# corrupt file falls back to a fresh profile
	var bad := FileAccess.open(TMP_PROFILE_PATH, FileAccess.WRITE)
	if bad != null:
		bad.store_string("{not json")
		bad.close()
	Profile.reload_from_storage()
	_eq(Profile.potions(), 3, "autoload: corrupt save falls back to a new profile (3 potions)")
	_eq(Profile.xp(), 0, "autoload: corrupt save falls back to 0 XP")

	# profile key: generated once, valid, stable across reload
	var key1: String = str(Profile.profile_key())
	_check(PlayerProfile.valid_key(key1), "autoload: profile key is valid: %s" % key1)
	_check(Profile.has_profile_key(), "autoload: has_profile_key true after generating")
	Profile.reload_from_storage()
	_eq(Profile.profile_key(), key1, "autoload: profile key stable across reload")
	var dbg: Dictionary = Profile.to_debug()
	_eq(int(dbg.get("potions", -1)), 3, "autoload: to_debug potions")
	_eq(bool(dbg.get("hasProfileKey", false)), true, "autoload: to_debug hasProfileKey")
	_check(not dbg.has("profileKey"), "autoload: to_debug does not expose the key value")
	# debug command surface
	var cmd: Dictionary = Profile.debug_command("setPotions", {"count": 2})
	_eq(int((cmd.get("profile", {}) as Dictionary).get("potions", -1)), 2, "autoload: debug_command setPotions")
	Profile.debug_command("reset", {})
	_eq(Profile.potions(), 3, "autoload: debug_command reset -> 3 potions")
	_eq(Profile.profile_key(), key1, "autoload: reset keeps the profile key")
	_remove_file(TMP_PROFILE_PATH)
	Profile.set_storage_path(DEFAULT_PROFILE_PATH)


# ---------------------------------------------------------------------------
# D. Full mission scene
# ---------------------------------------------------------------------------

func _section_mission_scene() -> void:
	section_name = "mission_scene"
	_remove_file(TMP_PROFILE_PATH)
	Profile.set_storage_path(TMP_PROFILE_PATH)
	Profile.reset_profile()

	# --- A saved inventory sets the potions carried into the mission ---
	Profile.set_potions(2)
	var m: Node = _make_mission()
	keep_alive_node = m
	await _wait_frames(4)
	_eq(m.hero.potions, 2, "start: full mission starts with the saved profile potions (2)")
	await _start_full(m)
	var dbg: Dictionary = m.get_debug_state()
	_eq(str((dbg.get("mission", {}) as Dictionary).get("slice", "")), "full", "mission: full layout")
	var hud_dbg: Dictionary = dbg.get("hud", {})
	_eq(int((dbg.get("inventory", {}) as Dictionary).get("potions", -1)), 2, "debug: inventory.potions 2")
	_eq(int((dbg.get("inventory", {}) as Dictionary).get("maxPotions", -1)), 3, "debug: inventory.maxPotions 3")
	_eq(str(hud_dbg.get("potionText", "")), "x2/3", "HUD: potion slot text x2/3")
	_eq(int((dbg.get("profile", {}) as Dictionary).get("potions", -1)), 2, "debug: profile.potions 2")
	_check((dbg.get("profile", {}) as Dictionary).has("level") and (dbg.get("profile", {}) as Dictionary).has("xp"), "debug: profile exposes level and XP")

	# --- Three-potion maximum: a pickup at 3 stays in the world ---
	m.hero.potions = 3
	Profile.set_potions(3)
	_drop(m, "potion")
	await _wait_physics(8)
	_eq(m.pickups.size(), 1, "cap: potion pickup stays in the world at 3/3")
	_eq(m.hero.potions, 3, "cap: hero still has 3 potions")
	_eq(Profile.potions(), 3, "cap: profile still has 3 potions")
	_eq(_loot_events_of(m, "pickup_collected").size(), 0, "cap: no pickup_collected event at the cap")
	m.pickups.clear()

	# --- Potion usage: HP restored, HUD and profile update ---
	m.hero.stats.base_max_hp = 500.0
	m.hero.stats.hp = 100.0
	var hp_before: float = float(m.hero.stats.hp)
	m.control_potion()
	await _wait_frames(2)
	_check(m.hero.stats.hp > hp_before + 150.0, "use: potion restores HP (%.1f -> %.1f)" % [hp_before, m.hero.stats.hp])
	_eq(m.hero.potions, 2, "use: one potion consumed")
	_eq(Profile.potions(), 2, "use: profile potions updated to 2")
	dbg = m.get_debug_state()
	_eq(str((dbg.get("hud", {}) as Dictionary).get("potionText", "")), "x2/3", "use: HUD updated to x2/3")

	# --- Potion collection below the cap ---
	_drop(m, "potion")
	await _wait_physics(8)
	_eq(m.pickups.size(), 0, "collect: a potion pickup is collected when below the cap")
	_eq(m.hero.potions, 3, "collect: potion count 3")
	_eq(Profile.potions(), 3, "collect: profile potions updated to 3")
	var potion_events := _loot_events_of(m, "pickup_collected")
	_eq(potion_events.size(), 1, "collect: one pickup_collected event")
	if potion_events.size() > 0:
		_eq(str((potion_events[0] as Dictionary).get("kind", "")), "potion", "collect: event kind potion")
	_check(str(m.hud.toast_text).find("+1 HEALTH POTION (3/3)") >= 0, "collect: toast shows the new count: %s" % str(m.hud.toast_text))
	# a potion pickup at the cap after a manual spend also refuses to exceed 3
	m.hero.potions = 3
	m.hero.stats.hp = 100.0
	for i in 6:
		m.control_potion()
		if m.hero.potions == 0:
			break
		m.hero.stats.hp = 100.0
	_eq(m.hero.potions, 0, "use: potions stop at 0 (cannot go negative)")
	_eq(Profile.potions(), 0, "use: profile potions 0")
	_drop(m, "potion")
	await _wait_physics(8)
	_eq(m.hero.potions, 1, "collect: collecting one potion after using all")
	_drop(m, "potion")
	await _wait_physics(8)
	_eq(m.hero.potions, 2, "collect: second potion")
	_drop(m, "potion")
	await _wait_physics(8)
	_eq(m.hero.potions, 3, "collect: third potion reaches the cap")
	_drop(m, "potion")
	await _wait_physics(8)
	_eq(m.hero.potions, 3, "cap: a fourth potion pickup never exceeds 3")
	_eq(m.pickups.size(), 1, "cap: the fourth potion stays in the world")
	_eq(Profile.potions(), 3, "cap: profile stays at 3")
	m.pickups.clear()

	# --- Mana recovery pickup ---
	m.web_debug({"action": "heroMana", "mana": 0.0})
	var mana_before: float = float(m.hero.stats.mana)
	_drop(m, "mana")
	await _wait_physics(4)
	_check(m.hero.stats.mana >= mana_before + 35.0, "mana: pickup restores about 40 mana (%.1f -> %.1f)" % [mana_before, m.hero.stats.mana])
	_check(m.hero.stats.mana <= m.hero.stats.max_mana() + 0.01, "mana: pickup never exceeds max mana")
	_eq(m.pickups.size(), 0, "mana: pickup consumed")
	_eq(m.hero.potions, 3, "mana: pickup does not change potions")
	var mana_events := _loot_events_of(m, "pickup_collected")
	var found_mana := false
	for ev in mana_events:
		if str((ev as Dictionary).get("kind", "")) == "mana":
			found_mana = true
	_check(found_mana, "mana: pickup_collected event kind mana")
	# at full mana the draught stays in the world
	m.web_debug({"action": "heroMana", "mana": m.hero.stats.max_mana()})
	_drop(m, "mana")
	await _wait_physics(8)
	_eq(m.pickups.size(), 1, "mana: draught stays in the world at full mana")
	m.pickups.clear()

	# --- Future reward pickup ---
	var future_before: int = int(Profile.future_count("relic_shard"))
	_drop(m, "future", {"futureId": "relic_shard"})
	await _wait_physics(4)
	_eq(m.pickups.size(), 0, "future: pickup collected")
	_eq(Profile.future_count("relic_shard"), future_before + 1, "future: profile future unlock count +1")
	_eq(int((m.get_debug_state().get("futureUnlocksRun", {}) as Dictionary).get("relic_shard", 0)), 1, "future: run counter tracked")
	_check(str(m.hud.toast_text).find("SAVED FOR A FUTURE UNLOCK") >= 0, "future: toast explains the item is saved: %s" % str(m.hud.toast_text))

	# --- Buff pickup: activation, effect, HUD indicator and strength ---
	var base_move: float = float(m.hero.stats.move_speed())
	_drop(m, "buff", {"buffId": "move_speed_up"})
	await _wait_physics(3)
	var buffs: Array = m.hero.buffs_debug()
	var ms_buff := {}
	for b in buffs:
		if str((b as Dictionary).get("id", "")) == "move_speed_up":
			ms_buff = b
	_check(not ms_buff.is_empty(), "buff: Wind Step active after pickup")
	if not ms_buff.is_empty():
		_eq(str(ms_buff.get("name", "")), "Wind Step", "buff: HUD name Wind Step")
		_check(absf(float(ms_buff.get("remaining", 0.0)) - 20.0) <= 0.2, "buff: starts with its configured 20 s duration (%.2f)" % float(ms_buff.get("remaining", 0.0)))
		_eq(float((ms_buff.get("modifiers", {}) as Dictionary).get("moveSpeedPercent", 0.0)), 20.0, "buff: modifiers moveSpeedPercent 20")
	_check(m.hero.stats.move_speed() > base_move + 1.0, "buff: move speed increased (%.1f -> %.1f)" % [base_move, m.hero.stats.move_speed()])
	_check(_fx_texts(m).has("WIND STEP"), "buff: visual effect text WIND STEP shown")
	var hud_buffs: Array = (m.get_debug_state().get("hud", {}) as Dictionary).get("buffRows", [])
	_check(hud_buffs.size() >= 1, "buff: HUD indicator row present")
	_eq(str((m.get_debug_state().get("hud", {}) as Dictionary).get("toast", "")), str(m.hud.toast_text), "hud: toast readable")
	var strength: String = m.hud.buff_strength_text(ms_buff.get("modifiers", {}))
	_eq(strength, "+20% MOVE", "buff: HUD strength text +20% MOVE")
	# every buff has a HUD strength label built from its modifiers
	for bid in BUFF_IDS:
		var st: String = m.hud.buff_strength_text(_buff_def(bid).get("modifiers", {}))
		_check(st.find("%") >= 0, "HUD strength label for %s: %s" % [bid, st])
	# damage buff stacking as a second indicator
	_drop(m, "buff", {"buffId": "damage_up"})
	await _wait_physics(3)
	hud_buffs = (m.get_debug_state().get("hud", {}) as Dictionary).get("buffRows", [])
	_eq(hud_buffs.size(), 2, "buff: two HUD indicator rows for two active buffs")
	var dmg_entry := {}
	for b in m.hero.buffs_debug():
		if str((b as Dictionary).get("id", "")) == "damage_up":
			dmg_entry = b
	_eq(str(m.hud.buff_strength_text(dmg_entry.get("modifiers", {}))), "+25% DMG", "buff: HUD strength text +25% DMG")
	_check(_fx_texts(m).has("BATTLE FURY"), "buff: visual effect text BATTLE FURY shown")

	# --- Buff expiration: effect ends, stats return, HUD row disappears ---
	for bid in ["move_speed_up", "damage_up"]:
		if m.hero.status.buffs.has(bid):
			(m.hero.status.buffs[bid] as Dictionary)["remaining"] = 0.12
	await _wait_physics(12)
	var still: Array = []
	for b in m.hero.buffs_debug():
		still.append(str((b as Dictionary).get("id", "")))
	_check(not still.has("move_speed_up"), "expire: move speed buff removed after its timer")
	_check(not still.has("damage_up"), "expire: damage buff removed after its timer")
	_check(absf(m.hero.stats.move_speed() - base_move) < 0.01, "expire: move speed back to base (%.2f)" % m.hero.stats.move_speed())
	_check(_fx_texts(m).has("WIND STEP ENDED"), "expire: visual effect text WIND STEP ENDED shown")
	_check(_fx_texts(m).has("BATTLE FURY ENDED"), "expire: visual effect text BATTLE FURY ENDED shown")
	_eq((m.get_debug_state().get("hud", {}) as Dictionary).get("buffRows", []).size(), 0, "expire: HUD buff rows cleared")

	# --- All six buff pickups work through the same path ---
	for bid in BUFF_IDS:
		_drop(m, "buff", {"buffId": bid})
		await _wait_physics(2)
		var active := false
		for b in m.hero.buffs_debug():
			if str((b as Dictionary).get("id", "")) == bid:
				active = true
		_check(active, "buff pickup: %s activates" % bid)
		if m.hero.status.buffs.has(bid):
			(m.hero.status.buffs[bid] as Dictionary)["remaining"] = 0.05
		await _wait_physics(6)
		var gone := true
		for b in m.hero.buffs_debug():
			if str((b as Dictionary).get("id", "")) == bid:
				gone = false
		_check(gone, "buff timer: %s expires on its own" % bid)

	# --- Loot tables: every container type can give potions, buffs, mana, future or nothing ---
	m.encounter_rng.seed = 20261222
	var kinds := {}
	var buff_ids_seen := {}
	var nothing_count := 0
	for t in loot_data.get("lootTables", []):
		var table: Dictionary = t
		for i in 400:
			var reward: Dictionary = m._roll_loot_entry(table)
			var kind := str(reward.get("kind", ""))
			kinds[kind] = int(kinds.get(kind, 0)) + 1
			if kind == "buff":
				buff_ids_seen[str(reward.get("buffId", ""))] = true
			if kind == "none":
				nothing_count += 1
			if kind == "future":
				_eq(str(reward.get("futureId", "")), "relic_shard", "loot roll: future reward is relic_shard")
	for kind in ["potion", "buff", "mana", "future", "none"]:
		_check(int(kinds.get(kind, 0)) > 0, "loot rolls produce kind %s (%d)" % [kind, int(kinds.get(kind, 0))])
	_check(nothing_count > 0, "loot rolls: not every object yields loot (%d empty rolls)" % nothing_count)
	for bid in BUFF_IDS:
		_check(buff_ids_seen.has(bid), "loot rolls: buff %s can drop" % bid)

	# --- Opening a container in the scene spawns its loot ---
	var spawned_from_container := false
	var opened_count := 0
	for rec in m.container_states:
		var r: Dictionary = rec
		if bool(r.get("opened", false)):
			continue
		var before_pickups: int = int(m.pickups.size())
		m._open_container(r, "attack")
		opened_count += 1
		if m.pickups.size() > before_pickups:
			spawned_from_container = true
	_check(opened_count >= 1, "container: opened %d containers in the scene" % opened_count)
	_check(spawned_from_container, "container: at least one opened container spawned a pickup")
	_eq(_loot_events_of(m, "container_opened").size(), opened_count, "container: container_opened logged")
	var spawned_events := _loot_events_of(m, "pickup_spawned")
	_check(spawned_events.size() >= 1, "container: pickup_spawned logged")
	m.pickups.clear()

	# --- Mission success: saves profile once, shows level/XP/potions ---
	var xp_before: int = int(Profile.xp())
	var stats_now: Dictionary = m.stats
	var expected_gain: int = (int(stats_now.get("banditsDefeated", 0)) * 5 + int(stats_now.get("civiliansRescued", 0)) * 25 + int(stats_now.get("containersOpened", 0)) * 10 + int(stats_now.get("pickupsCollected", 0)) * 5 + 150 + 200)
	m.hero.potions = 2
	m._show_mission_success()
	await _wait_frames(3)
	dbg = m.get_debug_state()
	_eq(str(dbg.get("overlay", "")), "success", "success: Mission Success overlay shown")
	var pr: Dictionary = m.profile_result
	_eq(int(pr.get("xpGained", -1)), expected_gain, "success: XP from run stats + boss + completion")
	_eq(Profile.xp(), xp_before + expected_gain, "success: profile XP saved")
	_eq(int(pr.get("potions", -1)), 2, "success: potions kept = 2")
	_eq(Profile.potions(), 2, "success: profile potions saved (2)")
	_check(Profile.mission_completed("mission_1_bandit_territory"), "success: completed mission saved")
	_eq(Profile.completion_count("mission_1_bandit_territory"), 1, "success: completion count 1")
	_eq(Profile.future_count("relic_shard"), future_before + 1, "success: future unlock kept and saved once")
	_eq(_loot_events_of(m, "profile_recorded").size(), 1, "success: profile_recorded event once")
	var hud_inv: Dictionary = (dbg.get("hud", {}) as Dictionary).get("inventory", {})
	_eq(int(hud_inv.get("potions", -1)), 2, "success: HUD inventory 2")
	_eq(str((dbg.get("hud", {}) as Dictionary).get("potionText", "")), "x2/3", "success: HUD text x2/3")
	# recording again (e.g. duplicate signal) does not double count
	m._show_mission_success()
	await _wait_frames(2)
	_eq(Profile.xp(), xp_before + expected_gain, "success: XP recorded only once")

	# --- Replay: starts again with the saved potions, overlay cleared ---
	m._on_replay_pressed()
	await _wait_frames(3)
	dbg = m.get_debug_state()
	_eq(str(dbg.get("overlay", "")), "none", "replay: overlay cleared")
	_eq(m.hero.potions, 2, "replay: hero starts with the saved 2 potions")
	_eq(m.profile_result.size(), 0, "replay: profile_result cleared")
	_eq(Profile.completion_count("mission_1_bandit_territory"), 1, "replay: profile not re-recorded on reset")

	# --- No free refill on respawn in the full mission ---
	m.hero.potions = 1
	Profile.set_potions(1)
	m._respawn_hero()
	await _wait_frames(2)
	_eq(m.hero.potions, 1, "respawn: full mission keeps the saved potions (no free refill)")
	_eq(Profile.potions(), 1, "respawn: profile potions stay 1")

	# --- New mission instance uses the persisted potions ---
	m.queue_free()
	keep_alive_node = null
	await _wait_frames(3)
	Profile.set_potions(1)
	var m2: Node = _make_mission()
	await _wait_frames(4)
	_eq(m2.hero.potions, 1, "persist: a new mission starts with the persisted 1 potion")
	m2.queue_free()
	await _wait_frames(3)

	# --- Save file on disk holds the profile after the mission ---
	Profile.reload_from_storage()
	_eq(Profile.potions(), 1, "persist: potions reload from disk")
	_check(Profile.mission_completed("mission_1_bandit_territory"), "persist: completed mission reloads from disk")
	_eq(Profile.future_count("relic_shard"), future_before + 1, "persist: future unlock reloads from disk")
	_eq(Profile.completion_count("mission_1_bandit_territory"), 1, "persist: completion count reloads from disk")
	_remove_file(TMP_PROFILE_PATH)
	Profile.set_storage_path(DEFAULT_PROFILE_PATH)


# ---------------------------------------------------------------------------
# E. Slice unchanged (Phase 4/6 regression guard)
# ---------------------------------------------------------------------------

func _section_slice_unchanged() -> void:
	section_name = "slice"
	_remove_file(TMP_PROFILE_PATH)
	Profile.set_storage_path(TMP_PROFILE_PATH)
	Profile.reset_profile()
	Profile.set_potions(0)
	var m: Node = _make_mission("m1_forest_road_slice")
	keep_alive_node = m
	await _wait_frames(4)
	_eq(str((m.get_debug_state().get("mission", {}) as Dictionary).get("slice", "")), "phase4", "slice: phase4 layout loaded")
	_eq(m.hero.potions, 3, "slice: fixed 3 potions start (profile not used by the slice)")
	_eq(Profile.potions(), 0, "slice: slice play does not write the profile")
	await _start_full(m)
	m.hero.potions = 0
	m._respawn_hero()
	await _wait_frames(2)
	_eq(m.hero.potions, 3, "slice: respawn refill kept for the slice (unchanged)")
	_eq(Profile.potions(), 0, "slice: profile still 0 after slice respawn")
	m.queue_free()
	keep_alive_node = null
	await _wait_frames(3)
	_remove_file(TMP_PROFILE_PATH)
	Profile.set_storage_path(DEFAULT_PROFILE_PATH)
	Profile.reset_profile()
