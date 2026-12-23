extends SceneTree
##
## Replay rewards headless test: Mission 1 medals, hero rank, per-hero best
## times in the profile, and the weekly best-time list (client side).
##   A. Data: missions.json Mission 1 `medals` block (time, civilians,
##      containers, downs; points; ranks); Mission 2 has no medals block yet
##   B. MedalRules pure logic: tiers, rank ladder, evaluate, merge_record,
##      normalize_record (mirrors server/src/sim/medals.ts)
##   C. PlayerProfile pure logic: per-hero records (best time, medals, rank),
##      failed runs, unknown missions/heroes, normalize
##   D. Profile autoload: hero_record / best_seconds_for_hero / mission_medals,
##      save and reload from disk, reset
##   E. Full Mission 1 scene: Mission Success saves the hero record once,
##      first clear is a NEW BEST, replay with a slower / lower-score run keeps
##      the best time and best medals, a faster run improves the best time, the
##      weekly hint line formats the server answer
##

const M1_ID := "mission_1_bandit_territory"
const M2_ID := "mission_2_blackthorn_fortress"
const TMP_PROFILE_PATH := "user://test_replay_profile.json"

var passed := 0
var failed := 0
var failures: Array = []
var section_name := ""
var heroes_data: Dictionary = {}
var missions_data: Dictionary = {}
var progression_data: Dictionary = {}
var save: Dictionary = {}
var rules: Dictionary = {}
var Profile: Node = null
var keep_alive_node: Node = null


func _initialize() -> void:
	heroes_data = _read_json("res://data/heroes.json")
	missions_data = _read_json("res://data/missions.json")
	progression_data = _read_json("res://data/progression.json")
	save = PlayerProfile.save_block(progression_data)
	_run()


func _run() -> void:
	await process_frame
	Profile = root.get_node_or_null("Profile")
	if Profile == null:
		print("REPLAY REWARDS TEST: cannot find the Profile autoload")
		quit(1)
		return
	_section_data()
	_section_medal_rules()
	_section_player_profile()
	await _section_profile_autoload()
	await _section_mission_scene()
	print("")
	print("REPLAY REWARDS TEST: %d passed, %d failed" % [passed, failed])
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


func _mission_def(mission_id: String) -> Dictionary:
	for entry in missions_data.get("missions", []):
		if entry is Dictionary and str((entry as Dictionary).get("id", "")) == mission_id:
			return entry
	return {}


func _remove_file(path: String) -> void:
	var abs_path := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(abs_path)


func _hero_ids() -> Array:
	var ids: Array = []
	for entry in heroes_data.get("heroes", []):
		if entry is Dictionary:
			ids.append(str((entry as Dictionary).get("id", "")))
	return ids


func _make_mission(hero_id: String, encounter_id: String = "") -> Node:
	var hero_name := "Archer"
	for entry in heroes_data.get("heroes", []):
		if entry is Dictionary and str((entry as Dictionary).get("id", "")) == hero_id:
			hero_name = str((entry as Dictionary).get("name", "Hero"))
			break
	var mission_node = load("res://src/mission/mission.gd").new()
	var payload := {
		"mode": "solo", "heroId": hero_id, "heroName": hero_name,
		"missionId": M1_ID, "missionName": "Bandit Territory",
		"players": [{"slot": 0, "name": "PLAYER 1", "heroId": hero_id, "heroName": hero_name}],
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


## Marks every civilian as rescued so Mission Success records 4/4 rescued.
func _rescue_all(mission_node: Node) -> void:
	if mission_node.civilian_mgr == null:
		return
	for rec in mission_node.civilian_mgr.civilians:
		if rec is Dictionary:
			(rec as Dictionary)["state"] = "rescued"


# ---------------------------------------------------------------------------
# A. Data
# ---------------------------------------------------------------------------

func _section_data() -> void:
	section_name = "data"
	var m1 := _mission_def(M1_ID)
	var m2 := _mission_def(M2_ID)
	var medals: Variant = m1.get("medals", null)
	_check(medals is Dictionary, "Mission 1 has a medals block")
	if not (medals is Dictionary):
		return
	var md: Dictionary = medals
	_eq(int(md.get("version", 0)), 1, "medals.version 1")
	var points: Dictionary = md.get("points", {})
	_eq(int(points.get("gold", -1)), 3, "points: gold 3")
	_eq(int(points.get("silver", -1)), 2, "points: silver 2")
	_eq(int(points.get("bronze", -1)), 1, "points: bronze 1")
	var cats: Dictionary = md.get("categories", {})
	_eq(cats.keys(), ["time", "civilians", "containers", "downs"], "categories: time, civilians, containers, downs")
	_eq(str((cats.get("time", {}) as Dictionary).get("direction", "")), "lower", "time: lower is better")
	_eq(str((cats.get("downs", {}) as Dictionary).get("direction", "")), "lower", "downs: lower is better")
	_eq(str((cats.get("civilians", {}) as Dictionary).get("direction", "")), "higher", "civilians: higher is better")
	_eq(str((cats.get("containers", {}) as Dictionary).get("direction", "")), "higher", "containers: higher is better")
	var time_cat: Dictionary = cats.get("time", {})
	_eq(float(time_cat.get("gold", 0.0)), 600.0, "time gold 10:00")
	_eq(float(time_cat.get("silver", 0.0)), 780.0, "time silver 13:00")
	_eq(float(time_cat.get("bronze", 0.0)), 1020.0, "time bronze 17:00")
	var civ_cat: Dictionary = cats.get("civilians", {})
	_eq(int(civ_cat.get("gold", 0)), 4, "civilians gold 4")
	_check(int(civ_cat.get("gold", 0)) <= (m1.get("civilians", []) as Array).size(), "civilians gold is reachable on Mission 1")
	var loot_total := 0
	for sec in m1.get("sections", []):
		if sec is Dictionary:
			loot_total += ((sec as Dictionary).get("loot", []) as Array).size()
	var cont_cat: Dictionary = cats.get("containers", {})
	_eq(int(cont_cat.get("gold", 0)), 14, "containers gold 14")
	_check(int(cont_cat.get("gold", 0)) <= loot_total, "containers gold is reachable on Mission 1 (%d containers)" % loot_total)
	var down_cat: Dictionary = cats.get("downs", {})
	_eq(int(down_cat.get("gold", 0)), 0, "downs gold 0")
	_eq(int(down_cat.get("silver", 0)), 1, "downs silver 1")
	_eq(int(down_cat.get("bronze", 0)), 2, "downs bronze 2")
	var ranks: Array = md.get("ranks", [])
	_check(ranks.size() >= 3, "medals: rank ladder exists (%d ranks)" % ranks.size())
	var last_rank: Dictionary = ranks[ranks.size() - 1] if not ranks.is_empty() else {}
	_eq(int(last_rank.get("minScore", -1)), 0, "medals: lowest rank starts at 0 points")
	_eq(str((ranks[0] as Dictionary).get("id", "")), "S", "medals: top rank S")
	_check(M2_ID == M2_ID and not m2.has("medals"), "Mission 2 has no medals block yet")
	_eq(Profile.mission_medals(M1_ID).size() > 0, true, "Profile.mission_medals returns Mission 1 rules")
	_eq(Profile.mission_medals(M2_ID).size(), 0, "Profile.mission_medals returns {} for Mission 2")


# ---------------------------------------------------------------------------
# B. MedalRules pure logic
# ---------------------------------------------------------------------------

func _section_medal_rules() -> void:
	section_name = "medal_rules"
	var m1_rules: Dictionary = _mission_def(M1_ID).get("medals", {})
	rules = m1_rules
	_check(MedalRules.has_rules(m1_rules), "rules: Mission 1 medals block is valid")
	_check(not MedalRules.has_rules(null), "rules: null is not valid")
	_check(not MedalRules.has_rules({}), "rules: empty dict is not valid")
	_check(not MedalRules.has_rules({"points": {"gold": 3}, "ranks": [], "categories": {}}), "rules: incomplete dict is not valid")

	# Tiers: lower is better.
	var time_rules: Dictionary = (m1_rules["categories"] as Dictionary)["time"]
	_eq(MedalRules.tier_for("time", 500.0, time_rules), "gold", "time 500 s -> gold")
	_eq(MedalRules.tier_for("time", 600.0, time_rules), "gold", "time 600 s (edge) -> gold")
	_eq(MedalRules.tier_for("time", 600.01, time_rules), "silver", "time 600.01 s -> silver")
	_eq(MedalRules.tier_for("time", 780.0, time_rules), "silver", "time 780 s (edge) -> silver")
	_eq(MedalRules.tier_for("time", 1020.0, time_rules), "bronze", "time 1020 s (edge) -> bronze")
	_eq(MedalRules.tier_for("time", 1020.01, time_rules), "none", "time 1020.01 s -> no medal")
	# Higher is better.
	var civ_rules: Dictionary = (m1_rules["categories"] as Dictionary)["civilians"]
	_eq(MedalRules.tier_for("civilians", 4.0, civ_rules), "gold", "civilians 4 -> gold")
	_eq(MedalRules.tier_for("civilians", 3.0, civ_rules), "silver", "civilians 3 -> silver")
	_eq(MedalRules.tier_for("civilians", 2.0, civ_rules), "bronze", "civilians 2 -> bronze")
	_eq(MedalRules.tier_for("civilians", 1.0, civ_rules), "none", "civilians 1 -> no medal")
	var cont_rules: Dictionary = (m1_rules["categories"] as Dictionary)["containers"]
	_eq(MedalRules.tier_for("containers", 14.0, cont_rules), "gold", "containers 14 -> gold")
	_eq(MedalRules.tier_for("containers", 10.0, cont_rules), "silver", "containers 10 -> silver")
	_eq(MedalRules.tier_for("containers", 6.0, cont_rules), "bronze", "containers 6 -> bronze")
	_eq(MedalRules.tier_for("containers", 5.0, cont_rules), "none", "containers 5 -> no medal")
	var down_rules: Dictionary = (m1_rules["categories"] as Dictionary)["downs"]
	_eq(MedalRules.tier_for("downs", 0.0, down_rules), "gold", "downs 0 -> gold")
	_eq(MedalRules.tier_for("downs", 1.0, down_rules), "silver", "downs 1 -> silver")
	_eq(MedalRules.tier_for("downs", 2.0, down_rules), "bronze", "downs 2 -> bronze")
	_eq(MedalRules.tier_for("downs", 3.0, down_rules), "none", "downs 3 -> no medal")

	# Evaluate: all gold = 12 points = rank S.
	var perfect := MedalRules.evaluate(m1_rules, {"seconds": 540.0, "civiliansRescued": 4, "containersOpened": 14, "downs": 0})
	_eq(int(perfect.get("score", -1)), 12, "evaluate: all gold = 12 points")
	_eq(str(perfect.get("rank", "")), "S", "evaluate: 12 points -> rank S")
	_eq(str(perfect.get("rankTitle", "")), "LEGEND", "evaluate: rank S title LEGEND")
	_eq(int(perfect.get("maxScore", 0)), 12, "evaluate: maxScore 12")
	_eq((perfect.get("medals", {}) as Dictionary).get("time", ""), "gold", "evaluate: time gold")
	_eq((perfect.get("medals", {}) as Dictionary).get("downs", ""), "gold", "evaluate: downs gold")
	# Accepts durationSeconds and deaths as aliases (profile run dicts use those names).
	var alias := MedalRules.evaluate(m1_rules, {"durationSeconds": 700.0, "civiliansRescued": 4, "containersOpened": 8, "deaths": 0})
	# 700 s silver (2) + gold civilians (3) + bronze containers (1) + gold downs (3) = 9 -> A.
	_eq(int(alias.get("score", -1)), 9, "evaluate: aliases durationSeconds/deaths -> 9 points")
	_eq(str(alias.get("rank", "")), "A", "evaluate: 9 points -> rank A")
	_eq(str(alias.get("rankTitle", "")), "VETERAN", "evaluate: rank A title VETERAN")
	# Ladder edges: 11 -> S, 10 -> A, 6 -> B, 3 -> C, 0 -> D.
	_eq(str(MedalRules.rank_for_score(m1_rules, 11).get("id", "")), "S", "rank ladder: 11 -> S")
	_eq(str(MedalRules.rank_for_score(m1_rules, 10).get("id", "")), "A", "rank ladder: 10 -> A")
	_eq(str(MedalRules.rank_for_score(m1_rules, 6).get("id", "")), "B", "rank ladder: 6 -> B")
	_eq(str(MedalRules.rank_for_score(m1_rules, 3).get("id", "")), "C", "rank ladder: 3 -> C")
	_eq(str(MedalRules.rank_for_score(m1_rules, 0).get("id", "")), "D", "rank ladder: 0 -> D")
	var slow := MedalRules.evaluate(m1_rules, {"seconds": 2000.0, "civiliansRescued": 1, "containersOpened": 2, "downs": 5})
	_eq(int(slow.get("score", -1)), 0, "evaluate: no threshold reached = 0 points")
	_eq(str(slow.get("rank", "")), "D", "evaluate: 0 points -> rank D (RECRUIT)")
	_eq(MedalRules.evaluate({}, {"seconds": 100.0}).size(), 0, "evaluate: no rules -> {}")
	_eq(MedalRules.evaluate(m1_rules, {"seconds": -50.0, "civiliansRescued": 4, "containersOpened": 14, "downs": -3}).get("rank", ""), "S", "evaluate: negative numbers clamp to the best values")

	# merge_record: keeps best time and best-medal run.
	var run1 := MedalRules.evaluate(m1_rules, {"seconds": 700.0, "civiliansRescued": 4, "containersOpened": 8, "downs": 0})
	var first := MedalRules.merge_record({}, 700.0, run1)
	_check(bool(first.get("newBestTime", false)), "merge: first clear is a new best time")
	_check(bool(first.get("newBestScore", false)), "merge: first clear is a new best score")
	var rec1: Dictionary = first["record"]
	_eq(int(rec1.get("clears", 0)), 1, "merge: clears 1")
	_eq(float(rec1.get("bestSeconds", 0.0)), 700.0, "merge: best time 700")
	_eq(str(rec1.get("rank", "")), "A", "merge: rank A (9 points)")
	_eq(int(rec1.get("score", 0)), 9, "merge: score 9")
	# Faster clear with a lower score: best time improves, medals stay.
	var run2 := MedalRules.evaluate(m1_rules, {"seconds": 620.0, "civiliansRescued": 4, "containersOpened": 6, "downs": 2})
	# 620 silver (2) + gold civilians (3) + bronze containers (1) + bronze downs (1) = 7 -> B.
	_eq(int(run2.get("score", 0)), 7, "run2: score 7 (rank B)")
	var second := MedalRules.merge_record(rec1, 620.0, run2)
	_check(bool(second.get("newBestTime", false)), "merge: faster clear is a new best time")
	_check(not bool(second.get("newBestScore", false)), "merge: lower score is not a new best score")
	var rec2: Dictionary = second["record"]
	_eq(int(rec2.get("clears", 0)), 2, "merge: clears 2")
	_eq(float(rec2.get("bestSeconds", 0.0)), 620.0, "merge: best time 620")
	_eq(int(rec2.get("score", 0)), 9, "merge: score stays 9")
	_eq(str(rec2.get("rank", "")), "A", "merge: rank stays A")
	_eq((rec2.get("medals", {}) as Dictionary).get("containers", ""), "bronze", "merge: medals stay from the best-score run")
	# Slower clear with a better score: best time stays, medals improve.
	var run3 := MedalRules.evaluate(m1_rules, {"seconds": 900.0, "civiliansRescued": 4, "containersOpened": 14, "downs": 0})
	# 900 bronze (1) + gold (3) + gold (3) + gold (3) = 10 -> A.
	_eq(int(run3.get("score", 0)), 10, "run3: score 10")
	var third := MedalRules.merge_record(rec2, 900.0, run3)
	_check(not bool(third.get("newBestTime", false)), "merge: slower clear is not a new best time")
	_check(bool(third.get("newBestScore", false)), "merge: higher score is a new best score")
	var rec3: Dictionary = third["record"]
	_eq(float(rec3.get("bestSeconds", 0.0)), 620.0, "merge: best time stays 620")
	_eq(int(rec3.get("score", 0)), 10, "merge: score improves to 10")
	_eq((rec3.get("medals", {}) as Dictionary).get("time", ""), "bronze", "merge: medals from the best-score run")
	_eq((rec3.get("medals", {}) as Dictionary).get("containers", ""), "gold", "merge: containers gold from the best-score run")

	# normalize_record
	var fresh := MedalRules.normalize_record(null, m1_rules)
	_eq(int(fresh.get("clears", -1)), 0, "normalize: fresh clears 0")
	_eq(str(fresh.get("rank", "")), "D", "normalize: fresh rank D")
	var junk := MedalRules.normalize_record({"clears": -3, "bestSeconds": "fast", "score": 999, "medals": {"time": "platinum", "downs": "gold"}}, m1_rules)
	_eq(int(junk.get("clears", -1)), 0, "normalize: negative clears clamp to 0")
	_eq(float(junk.get("bestSeconds", -1.0)), 0.0, "normalize: bad best time -> 0")
	_eq(int(junk.get("score", -1)), 12, "normalize: score clamps to max (12)")
	_eq(str(junk.get("rank", "")), "S", "normalize: rank derived from the clamped score")
	_eq((junk.get("medals", {}) as Dictionary).get("time", ""), "none", "normalize: unknown medal tier dropped")
	_eq((junk.get("medals", {}) as Dictionary).get("downs", ""), "gold", "normalize: valid medal tier kept")
	_eq(MedalRules.format_time(540.0), "09:00", "format_time: 540 s -> 09:00")
	_eq(MedalRules.format_time(1020.4), "17:00", "format_time: 1020.4 s -> 17:00")
	_eq(MedalRules.tier_label("gold"), "GOLD", "tier_label gold")
	_eq(MedalRules.tier_label("none"), "", "tier_label none is empty")


# ---------------------------------------------------------------------------
# C. PlayerProfile pure logic
# ---------------------------------------------------------------------------

func _section_player_profile() -> void:
	section_name = "player_profile"
	var hero_ids := _hero_ids()
	var mission_ids: Array = [M1_ID, M2_ID]
	var medal_rules := {M1_ID: _mission_def(M1_ID).get("medals", {})}
	var win_run := {"result": "success", "banditsDefeated": 72, "civiliansRescued": 4, "containersOpened": 14, "pickupsCollected": 10, "deaths": 0}
	var p0 := PlayerProfile.default_profile(save, 0)
	_check(p0.has("records"), "default profile has records {}")
	_eq((p0.get("records", {}) as Dictionary).size(), 0, "default profile records empty")

	# Successful run with hero + medals block saves the hero record.
	var rec := PlayerProfile.record_mission(p0, save, M1_ID, win_run, 540.5, 2, {}, "archer", medal_rules[M1_ID])
	var p1: Dictionary = rec["profile"]
	_eq(str(rec.get("heroId", "")), "archer", "record: heroId returned")
	_eq(str(rec.get("rank", "")), "S", "record: 540.5 s + all gold = rank S")
	_eq(str(rec.get("rankTitle", "")), "LEGEND", "record: rank title LEGEND")
	_eq(int(rec.get("score", -1)), 12, "record: score 12")
	_eq(bool(rec.get("newBestTime", false)), true, "record: first clear is a new best time")
	_eq(bool(rec.get("newBestScore", false)), true, "record: first clear is a new best score")
	_eq(float(rec.get("bestSeconds", 0.0)), 540.5, "record: bestSeconds 540.5")
	var medals1: Dictionary = rec.get("medals", {})
	_eq(str(medals1.get("time", "")), "gold", "record: time gold")
	_eq(str(medals1.get("civilians", "")), "gold", "record: civilians gold")
	_eq(str(medals1.get("containers", "")), "gold", "record: containers gold")
	_eq(str(medals1.get("downs", "")), "gold", "record: downs gold")
	var saved1 := PlayerProfile.hero_record(p1, M1_ID, "archer")
	_eq(int(saved1.get("clears", 0)), 1, "record: profile stores records[M1].archer.clears 1")
	_eq(float(saved1.get("bestSeconds", 0.0)), 540.5, "record: profile stores records[M1].archer.bestSeconds")
	_eq(PlayerProfile.hero_record(p1, M1_ID, "mage").size(), 0, "record: other heroes have no record")
	_eq((p0.get("records", {}) as Dictionary).size(), 0, "record: does not mutate the input profile")

	# Second hero: separate per-hero record.
	var run_mage := {"result": "success", "banditsDefeated": 72, "civiliansRescued": 4, "containersOpened": 8, "pickupsCollected": 5, "deaths": 1}
	var rec_mage := PlayerProfile.record_mission(p1, save, M1_ID, run_mage, 700.0, 3, {}, "mage", medal_rules[M1_ID])
	var p2: Dictionary = rec_mage["profile"]
	_eq(str(rec_mage.get("rank", "")), "B", "record: mage 700 s (silver 2), 8 containers (bronze 1), 1 down (silver 2) + gold civilians (3) = 8 -> B")
	_eq(float(PlayerProfile.hero_record(p2, M1_ID, "mage").get("bestSeconds", 0.0)), 700.0, "record: mage best time 700")
	_eq(float(PlayerProfile.hero_record(p2, M1_ID, "archer").get("bestSeconds", 0.0)), 540.5, "record: archer best time kept (540.5)")

	# Archer replay slower with a lower score: best time and medals stay.
	var run_slow := {"result": "success", "banditsDefeated": 72, "civiliansRescued": 4, "containersOpened": 4, "pickupsCollected": 3, "deaths": 3}
	var rec_slow := PlayerProfile.record_mission(p2, save, M1_ID, run_slow, 1100.0, 3, {}, "archer", medal_rules[M1_ID])
	var p3: Dictionary = rec_slow["profile"]
	_eq(bool(rec_slow.get("newBestTime", true)), false, "record: slower run is not a new best time")
	_eq(bool(rec_slow.get("newBestScore", true)), false, "record: lower score is not a new best score")
	var archer3 := PlayerProfile.hero_record(p3, M1_ID, "archer")
	_eq(int(archer3.get("clears", 0)), 2, "record: archer clears 2")
	_eq(float(archer3.get("bestSeconds", 0.0)), 540.5, "record: archer best time stays 540.5")
	_eq(str(archer3.get("rank", "")), "S", "record: archer rank stays S")
	_eq(str((archer3.get("medals", {}) as Dictionary).get("containers", "")), "gold", "record: archer medals stay from the best run")
	_eq(float(PlayerProfile.hero_record(p3, M1_ID, "archer").get("bestSeconds", 0.0)), 540.5, "record: archer best time 540.5")
	# Faster run: best time improves (same score possible).
	var rec_fast := PlayerProfile.record_mission(p3, save, M1_ID, win_run, 500.0, 3, {}, "archer", medal_rules[M1_ID])
	_eq(bool(rec_fast.get("newBestTime", false)), true, "record: faster run is a new best time")
	_eq(float(PlayerProfile.hero_record(rec_fast["profile"] as Dictionary, M1_ID, "archer").get("bestSeconds", 0.0)), 500.0, "record: archer best time improves to 500")

	# Failed run: no record and no completion change.
	var lose_run := {"result": "failed", "banditsDefeated": 10, "civiliansRescued": 1, "containersOpened": 2, "pickupsCollected": 3, "deaths": 4}
	var rec_fail := PlayerProfile.record_mission(p3, save, M1_ID, lose_run, 60.0, 1, {}, "templar", medal_rules[M1_ID])
	_check(not rec_fail.has("rank"), "record: failed run returns no medal summary")
	_eq(PlayerProfile.hero_record(rec_fail["profile"] as Dictionary, M1_ID, "templar").size(), 0, "record: failed run saves no hero record")

	# No hero id or a mission without medals: no hero record.
	var rec_nohero := PlayerProfile.record_mission(p0, save, M1_ID, win_run, 300.0, 2, {})
	_check(not rec_nohero.has("rank"), "record: no hero id -> no hero record (old callers unchanged)")
	_eq(((rec_nohero["profile"] as Dictionary).get("records", {}) as Dictionary).size(), 0, "record: no hero id -> records empty")
	var rec_m2 := PlayerProfile.record_mission(p0, save, M2_ID, win_run, 300.0, 2, {}, "archer", null)
	_eq(((rec_m2["profile"] as Dictionary).get("records", {}) as Dictionary).size(), 0, "record: Mission 2 has no medals -> no hero record")

	# normalize: keeps known mission/hero records, drops unknown, clamps values.
	var raw := {
		"potions": 2,
		"records": {
			M1_ID: {
				"archer": {"clears": 3, "bestSeconds": 700.25, "score": 9, "rank": "B", "rankTitle": "OLD TITLE", "medals": {"time": "silver", "civilians": "gold", "containers": "bronze", "downs": "gold"}},
				"dragon": {"clears": 9},
				"mage": {"clears": -2, "bestSeconds": -5, "score": 999, "medals": {"time": "diamond", "downs": "silver"}},
			},
			"no_such_mission": {"archer": {"clears": 1}},
		},
	}
	var norm := PlayerProfile.normalize(raw, save, hero_ids, mission_ids, 5000, medal_rules)
	var norm_records: Dictionary = norm.get("records", {})
	_eq(norm_records.size(), 1, "normalize: only known mission kept")
	var norm_m1: Dictionary = norm_records.get(M1_ID, {})
	_eq(norm_m1.has("dragon"), false, "normalize: unknown hero dropped")
	var norm_archer: Dictionary = norm_m1.get("archer", {})
	_eq(int(norm_archer.get("clears", 0)), 3, "normalize: archer clears 3")
	_eq(float(norm_archer.get("bestSeconds", 0.0)), 700.25, "normalize: archer best time 700.25")
	_eq(str(norm_archer.get("rank", "")), "A", "normalize: archer rank derived from score 9 -> A")
	_eq(str(norm_archer.get("rankTitle", "")), "VETERAN", "normalize: archer rank title from rules")
	var norm_mage: Dictionary = norm_m1.get("mage", {})
	_eq(int(norm_mage.get("clears", -1)), 0, "normalize: negative clears clamp to 0")
	_eq(float(norm_mage.get("bestSeconds", -1.0)), 0.0, "normalize: negative best time clamp to 0")
	_eq(int(norm_mage.get("score", -1)), 12, "normalize: score clamps to 12")
	_eq((norm_mage.get("medals", {}) as Dictionary).get("time", ""), "none", "normalize: bad medal tier -> none")
	_eq((norm_mage.get("medals", {}) as Dictionary).get("downs", ""), "silver", "normalize: valid medal tier kept")
	# Without rules (older caller), stored rank is kept.
	var norm_norules := PlayerProfile.normalize(raw, save, hero_ids, mission_ids, 5000)
	var nr_archer: Dictionary = ((norm_norules.get("records", {}) as Dictionary).get(M1_ID, {}) as Dictionary).get("archer", {})
	_eq(str(nr_archer.get("rank", "")), "B", "normalize without rules: stored rank kept")
	_eq(str(nr_archer.get("rankTitle", "")), "OLD TITLE", "normalize without rules: stored rank title kept")
	# Old profile without records gets an empty records dict.
	var legacy := PlayerProfile.normalize({"potions": 1, "xp": 50}, save, hero_ids, mission_ids, 5000, medal_rules)
	_eq((legacy.get("records", {}) as Dictionary).size(), 0, "normalize: old profile without records -> {}")
	var dbg := PlayerProfile.to_debug(norm)
	_check(dbg.has("records"), "to_debug includes records")
	_eq(((dbg.get("records", {}) as Dictionary).get(M1_ID, {}) as Dictionary).size(), 2, "to_debug records has archer and mage")


# ---------------------------------------------------------------------------
# D. Profile autoload
# ---------------------------------------------------------------------------

func _section_profile_autoload() -> void:
	section_name = "profile_autoload"
	_remove_file(TMP_PROFILE_PATH)
	Profile.set_storage_path(TMP_PROFILE_PATH)
	Profile.reset_profile()
	_eq(Profile.hero_record(M1_ID, "archer").size(), 0, "autoload: new profile has no hero record")
	_eq(Profile.best_seconds_for_hero(M1_ID, "archer"), 0.0, "autoload: new profile has no hero best time")
	_check(Profile.mission_medals(M1_ID).size() > 0, "autoload: Mission 1 medals loaded from missions.json")
	_eq(Profile.mission_medals(M2_ID).size(), 0, "autoload: Mission 2 has no medals")

	var run := {"result": "success", "banditsDefeated": 72, "civiliansRescued": 4, "containersOpened": 14, "pickupsCollected": 10, "deaths": 0}
	var res: Dictionary = Profile.record_mission(M1_ID, run, 600.0, 2, {}, "archer")
	_eq(str(res.get("heroId", "")), "archer", "autoload: record_mission returns heroId")
	_eq(str(res.get("rank", "")), "S", "autoload: 10:00 flat is gold time -> rank S")
	_eq(int(res.get("score", -1)), 12, "autoload: score 12")
	_eq(bool(res.get("newBestTime", false)), true, "autoload: first clear is a new best time")
	var rec_archer: Dictionary = Profile.hero_record(M1_ID, "archer")
	_eq(int(rec_archer.get("clears", 0)), 1, "autoload: hero_record clears 1")
	_eq(float(rec_archer.get("bestSeconds", 0.0)), 600.0, "autoload: hero_record bestSeconds 600")
	_eq(Profile.best_seconds_for_hero(M1_ID, "archer"), 600.0, "autoload: best_seconds_for_hero 600")
	_eq(Profile.hero_record(M1_ID, "healer").size(), 0, "autoload: healer has no record yet")
	_eq(Profile.best_seconds(M1_ID), 600.0, "autoload: overall best time also 600")

	# Explicit medals block argument ({} -> no hero record).
	var no_medals: Dictionary = Profile.record_mission(M1_ID, run, 500.0, 2, {}, "healer", {})
	_check(not no_medals.has("rank"), "autoload: empty medals block saves no hero record")
	_eq(Profile.hero_record(M1_ID, "healer").size(), 0, "autoload: healer still has no record")

	# Second run with a lower score keeps the best medals and time.
	var run2 := {"result": "success", "banditsDefeated": 72, "civiliansRescued": 4, "containersOpened": 3, "pickupsCollected": 1, "deaths": 2}
	var res2: Dictionary = Profile.record_mission(M1_ID, run2, 700.0, 2, {}, "archer")
	_eq(bool(res2.get("newBestTime", true)), false, "autoload: slower run is not a new best time")
	_eq(float(Profile.best_seconds_for_hero(M1_ID, "archer")), 600.0, "autoload: best time stays 600")
	_eq(str(Profile.hero_record(M1_ID, "archer").get("rank", "")), "S", "autoload: rank stays S")
	_eq(int(Profile.hero_record(M1_ID, "archer").get("clears", 0)), 2, "autoload: clears 2")

	# Persistence: records live in the saved profile and reload from disk.
	var file := FileAccess.open(TMP_PROFILE_PATH, FileAccess.READ)
	_check(file != null, "autoload: profile file written to disk")
	var disk: Variant = null
	if file != null:
		disk = JSON.parse_string(file.get_as_text())
		file.close()
	_check(disk is Dictionary, "autoload: profile file is valid JSON")
	if disk is Dictionary:
		var disk_records: Variant = (disk as Dictionary).get("records", null)
		_check(disk_records is Dictionary and (disk_records as Dictionary).has(M1_ID), "autoload: records saved in the profile file")
	Profile.reload_from_storage()
	var reloaded: Dictionary = Profile.hero_record(M1_ID, "archer")
	_eq(float(reloaded.get("bestSeconds", 0.0)), 600.0, "autoload: reload keeps archer best time 600")
	_eq(str(reloaded.get("rank", "")), "S", "autoload: reload keeps archer rank S")
	_eq(int(reloaded.get("clears", 0)), 2, "autoload: reload keeps archer clears 2")

	# Reset clears the records.
	Profile.reset_profile()
	_eq(Profile.hero_record(M1_ID, "archer").size(), 0, "autoload: reset clears hero records")


# ---------------------------------------------------------------------------
# E. Full Mission 1 scene
# ---------------------------------------------------------------------------

func _section_mission_scene() -> void:
	section_name = "mission_scene"
	Profile.set_storage_path(TMP_PROFILE_PATH)
	Profile.reset_profile()
	_remove_file(TMP_PROFILE_PATH)
	Profile.set_storage_path(TMP_PROFILE_PATH)
	Profile.reset_profile()
	var m = _make_mission("archer")
	keep_alive_node = m
	await _start_full(m)
	_eq(str(m.get_debug_state().get("overlay", "")), "none", "scene: no overlay before the win")

	# Win at 540 s (09:00) with all civilians, all containers and no downs.
	m.wave_clock = 540.0
	m.stats["banditsDefeated"] = 72
	m.stats["containersOpened"] = 14
	m.stats["deaths"] = 0
	m.hero.potions = 3
	_rescue_all(m)
	m._show_mission_success()
	await _wait_frames(3)
	var dbg: Dictionary = m.get_debug_state()
	_eq(str(dbg.get("overlay", "")), "success", "scene: Mission Success overlay shown")
	var replay: Dictionary = dbg.get("replay", {})
	_eq(str(replay.get("heroId", "")), "archer", "scene: replay.heroId archer")
	_eq(str(replay.get("rank", "")), "S", "scene: 09:00 + 4/4 civilians + 14/14 containers + 0 downs = rank S")
	_eq(str(replay.get("rankTitle", "")), "LEGEND", "scene: rank title LEGEND")
	_eq(int(replay.get("score", -1)), 12, "scene: score 12")
	_eq(float(replay.get("bestSeconds", 0.0)), 540.0, "scene: best time 540 s")
	_eq(bool(replay.get("newBestTime", false)), true, "scene: first clear reports NEW BEST")
	var rep_medals: Dictionary = replay.get("medals", {})
	for key in ["time", "civilians", "containers", "downs"]:
		_eq(str(rep_medals.get(key, "")), "gold", "scene: medal %s gold" % key)
	var hero_rec: Dictionary = replay.get("heroRecord", {})
	_eq(int(hero_rec.get("clears", 0)), 1, "scene: hero record clears 1")
	_eq(float(Profile.best_seconds_for_hero(M1_ID, "archer")), 540.0, "scene: profile saved archer best time 540")
	var recorded_events := 0
	for ev in m.loot_events:
		if ev is Dictionary and str((ev as Dictionary).get("type", "")) == "profile_recorded":
			recorded_events += 1
	_eq(recorded_events, 1, "scene: profile_recorded event once")

	# Weekly hint line: formats the server answer (YOU place + top time).
	m._weekly = {}
	m._weekly_status = "offline"
	check_default_hint(m._success_hint_line())
	m._weekly_status = "ok"
	m._weekly = {
		"missionId": M1_ID, "heroId": null, "weekId": "2026-W52", "total": 4,
		"entries": [
			{"place": 1, "name": "Fast Mage", "heroId": "mage", "seconds": 500.0, "rank": "S", "score": 12},
			{"place": 2, "name": "Player One", "heroId": "archer", "seconds": 540.0, "rank": "S", "score": 12},
		],
		"you": {"place": 2, "seconds": 540.0, "heroId": "archer"},
	}
	_eq(m._success_hint_line(), "WEEKLY BEST: YOU #2 OF 4  -  TOP FAST MAGE (MAGE) 08:20", "scene: weekly hint line with your place and the top time")
	m._weekly["you"] = null
	_eq(m._success_hint_line(), "WEEKLY BEST THIS WEEK: FAST MAGE (MAGE) 08:20", "scene: weekly hint line without your place")
	m._weekly_status = "offline"
	m._weekly = {}
	m._weekly_status = "loading"
	_eq(m._success_hint_line(), "WEEKLY BEST: SENDING THIS RUN...", "scene: weekly hint line while sending")
	m._weekly_status = "offline"
	# Briefing lines: saved record + medal targets.
	_eq(m._briefing_record_line().begins_with("YOUR BEST WITH ARCHER: RANK S (LEGEND)"), true, "scene: briefing record line shows the saved hero record")
	var medals_line: String = m._briefing_medals_line()
	_check(medals_line.contains("TIME 10:00/13:00/17:00"), "scene: briefing medals line lists the time targets (%s)" % medals_line)
	_check(medals_line.contains("CIVILIANS 4/3/2") and medals_line.contains("CONTAINERS 14/10/6") and medals_line.contains("DOWNS 0/1/2"), "scene: briefing medals line lists civilians, containers and downs")

	# Replay: slower and lower score keeps the best time and medals.
	m._on_replay_pressed()
	await _wait_frames(3)
	_eq(str(m.get_debug_state().get("overlay", "")), "none", "scene: replay clears the overlay")
	_eq((m.profile_result as Dictionary).size(), 0, "scene: replay clears profile_result")
	m.wave_clock = 900.0
	m.stats["banditsDefeated"] = 72
	m.stats["containersOpened"] = 6
	m.stats["deaths"] = 2
	_rescue_all(m)
	m._show_mission_success()
	await _wait_frames(3)
	replay = m.get_debug_state().get("replay", {})
	_eq(str(replay.get("rank", "")), "B", "scene: replay 15:00, 6 containers, 2 downs = 7 points -> rank B")
	_eq(bool(replay.get("newBestTime", true)), false, "scene: slower replay is not a NEW BEST")
	_eq(float(replay.get("bestSeconds", 0.0)), 540.0, "scene: hero best time stays 540 s")
	var rec_after: Dictionary = Profile.hero_record(M1_ID, "archer")
	_eq(int(rec_after.get("clears", 0)), 2, "scene: hero record clears 2 after replay")
	_eq(str(rec_after.get("rank", "")), "S", "scene: hero record best rank stays S")
	_eq((rec_after.get("medals", {}) as Dictionary).get("containers", ""), "gold", "scene: hero record keeps the best-run medals")

	# Replay again: faster clear improves the best time.
	m._on_replay_pressed()
	await _wait_frames(3)
	m.wave_clock = 500.0
	m.stats["banditsDefeated"] = 72
	m.stats["containersOpened"] = 14
	m.stats["deaths"] = 0
	_rescue_all(m)
	m._show_mission_success()
	await _wait_frames(3)
	replay = m.get_debug_state().get("replay", {})
	_eq(bool(replay.get("newBestTime", false)), true, "scene: 08:20 replay is a NEW BEST")
	_eq(float(replay.get("bestSeconds", 0.0)), 500.0, "scene: hero best time improves to 500 s")
	_eq(float(Profile.best_seconds_for_hero(M1_ID, "archer")), 500.0, "scene: profile best time for archer is 500 s")
	_eq(Profile.completion_count(M1_ID), 3, "scene: completion count 3")

	# A second hero on the same mission has its own record.
	keep_alive_node = null
	m.queue_free()
	await _wait_frames(3)
	var m2 = _make_mission("mage")
	keep_alive_node = m2
	await _start_full(m2)
	m2.wave_clock = 800.0
	m2.stats["banditsDefeated"] = 72
	m2.stats["containersOpened"] = 10
	m2.stats["deaths"] = 1
	m2.hero.potions = 3
	_rescue_all(m2)
	m2._show_mission_success()
	await _wait_frames(3)
	var replay2: Dictionary = m2.get_debug_state().get("replay", {})
	_eq(str(replay2.get("heroId", "")), "mage", "scene: second hero replay.heroId mage")
	_eq(str(replay2.get("rank", "")), "B", "scene: mage 800 s bronze time (1) + gold civilians (3) + silver containers (2) + silver downs (2) = 8 -> B")
	_eq(float(Profile.best_seconds_for_hero(M1_ID, "mage")), 800.0, "scene: mage best time 800 saved")
	_eq(float(Profile.best_seconds_for_hero(M1_ID, "archer")), 500.0, "scene: archer best time 500 unchanged by the mage run")
	var all_records: Dictionary = (Profile.to_debug().get("records", {}) as Dictionary).get(M1_ID, {})
	_eq(all_records.size(), 2, "scene: profile records two heroes for Mission 1")
	keep_alive_node = null
	m2.queue_free()
	await _wait_frames(3)
	# Restore the normal profile storage path and remove the temp file.
	Profile.set_storage_path("user://profile.json")
	_remove_file(TMP_PROFILE_PATH)


func check_default_hint(hint_line: String) -> void:
	_eq(hint_line, "NEXT MISSION  -  OR REPLAY / RETURN TO THE MAIN MENU", "scene: offline hint line is the usual replay hint")
