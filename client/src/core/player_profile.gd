class_name PlayerProfile
extends RefCounted

## Phase 7: pure helpers for the saved player profile. The profile holds the
## potion inventory, player progression (XP, level, lifetime stats), unlocked
## heroes, completed missions and future unlock items. `progression.json`
## (`save` block) defines the limits, XP table, level thresholds and the
## future-unlock items. The autoload `Profile` owns loading and saving; these
## functions only transform dictionaries so they are easy to test.
##
## The same rules exist on the server (`server/src/persistence/ProfileStore.ts`)
## for multiplayer, so solo and multiplayer profiles have the same shape.

const KEY_PATTERN := "^[a-zA-Z0-9_-]{8,64}$"
const STAT_KEYS: Array[String] = [
	"missionsCompleted",
	"missionsFailed",
	"banditsDefeated",
	"bossesDefeated",
	"civiliansRescued",
	"containersOpened",
	"pickupsCollected",
	"deaths",
]


## Returns the `save` block of progression.json (empty when the file is missing).
static func save_block(progression: Dictionary) -> Dictionary:
	var save: Variant = progression.get("save", {})
	if save is Dictionary:
		return save
	return {}


static func _as_array(value: Variant) -> Array:
	if value is Array:
		return value
	return []


static func _as_dict(value: Variant) -> Dictionary:
	if value is Dictionary:
		return value
	return {}


static func _empty_stats() -> Dictionary:
	var stats: Dictionary = {}
	for key in STAT_KEYS:
		stats[key] = 0
	stats["playSeconds"] = 0.0
	return stats


static func _int_at_least(value: Variant, fallback: int, minimum: int = 0) -> int:
	if value is int or value is float:
		return maxi(minimum, int(value))
	return maxi(minimum, fallback)


static func _float_at_least(value: Variant, fallback: float) -> float:
	if value is int or value is float:
		return maxf(0.0, float(value))
	return maxf(0.0, fallback)


static func max_potions(save: Dictionary) -> int:
	return maxi(1, int(save.get("maxPotions", 3)))


## A new profile: starting potion inventory, default unlocked heroes and zero XP.
static func default_profile(save: Dictionary, now_ms: int) -> Dictionary:
	var unlocked: Array = []
	var heroes: Variant = save.get("heroes", [])
	if heroes is Array:
		for entry in heroes:
			if entry is Dictionary and bool(entry.get("unlocked", false)):
				unlocked.append(str(entry.get("heroId", "")))
	return {
		"version": _int_at_least(save.get("version", 1), 1, 1),
		"potions": clampi(int(save.get("startingPotions", 3)), 0, max_potions(save)),
		"xp": 0,
		"level": 1,
		"unlockedHeroes": unlocked,
		"completedMissions": {},
		"stats": _empty_stats(),
		"futureUnlocks": {},
		"updatedAt": now_ms,
		"profileKey": "",
	}


## Level from XP: 1 + the number of level thresholds reached (levels start at 0).
static func level_for_xp(xp: int, levels: Array) -> int:
	var level := 1
	for i in range(1, levels.size()):
		if xp >= int(levels[i]):
			level = i + 1
		else:
			break
	return level


## Normalizes any stored value into a valid profile: potions are clamped to
## 0..maxPotions, unknown heroes, missions and future unlocks are dropped, and
## every number is non-negative. Mirrors ProfileStore.normalizeProfile.
static func normalize(raw: Variant, save: Dictionary, hero_ids: Array, mission_ids: Array, now_ms: int) -> Dictionary:
	var base := default_profile(save, now_ms)
	if not (raw is Dictionary):
		return base
	var source: Dictionary = raw
	var potions := clampi(_int_at_least(source.get("potions", base["potions"]), int(base["potions"])), 0, max_potions(save))
	var xp := _int_at_least(source.get("xp", 0), 0)

	# Unlocked heroes: the data defaults are always unlocked; extra heroes come from the save.
	var listed: Dictionary = {}
	var raw_heroes: Variant = source.get("unlockedHeroes", null)
	if raw_heroes is Array:
		for id in raw_heroes:
			if (id is String or id is StringName) and hero_ids.has(str(id)):
				listed[str(id)] = true
	var unlocked: Array = []
	var hero_entries: Variant = save.get("heroes", [])
	if hero_entries is Array:
		for entry in hero_entries:
			if not (entry is Dictionary):
				continue
			var hero_id := str(entry.get("heroId", ""))
			if bool(entry.get("unlocked", false)) or listed.has(hero_id):
				unlocked.append(hero_id)

	var completed: Dictionary = {}
	var raw_completed: Variant = source.get("completedMissions", null)
	if raw_completed is Dictionary:
		for mission_id in raw_completed.keys():
			var key := str(mission_id)
			var value: Variant = raw_completed[mission_id]
			if not mission_ids.has(key) or not (value is Dictionary):
				continue
			var rec: Dictionary = value
			completed[key] = {
				"count": _int_at_least(rec.get("count", 0), 0),
				"bestSeconds": snappedf(_float_at_least(rec.get("bestSeconds", 0.0), 0.0), 0.01),
			}

	var stats := _empty_stats()
	var raw_stats: Variant = source.get("stats", null)
	if raw_stats is Dictionary:
		for key in STAT_KEYS:
			stats[key] = _int_at_least(raw_stats.get(key, 0), 0)
		stats["playSeconds"] = snappedf(_float_at_least(raw_stats.get("playSeconds", 0.0), 0.0), 0.01)

	var future: Dictionary = {}
	var known_future: Dictionary = {}
	var future_entries: Variant = save.get("futureUnlocks", [])
	if future_entries is Array:
		for entry in future_entries:
			if entry is Dictionary:
				known_future[str(entry.get("id", ""))] = true
	var raw_future: Variant = source.get("futureUnlocks", null)
	if raw_future is Dictionary:
		for id in raw_future.keys():
			var key := str(id)
			if not known_future.has(key):
				continue
			var count := _int_at_least(raw_future[id], 0)
			if count > 0:
				future[key] = count

	return {
		"version": _int_at_least(save.get("version", 1), 1, 1),
		"potions": potions,
		"xp": xp,
		"level": level_for_xp(xp, _as_array(save.get("levels", []))),
		"unlockedHeroes": unlocked,
		"completedMissions": completed,
		"stats": stats,
		"futureUnlocks": future,
		"updatedAt": _int_at_least(source.get("updatedAt", now_ms), now_ms),
		"profileKey": str(source.get("profileKey", "")) if valid_key(str(source.get("profileKey", ""))) else "",
	}


## XP earned by one mission run, from progression.json save.xp. `run` holds
## `result` ("success" or "failed") and the stat counters of the run.
static func xp_for_run(save: Dictionary, run: Dictionary) -> int:
	var table: Variant = save.get("xp", {})
	if not (table is Dictionary):
		return 0
	var xp_table: Dictionary = table
	var xp := 0
	xp += _int_at_least(run.get("banditsDefeated", 0), 0) * int(xp_table.get("bandit", 0))
	xp += _int_at_least(run.get("civiliansRescued", 0), 0) * int(xp_table.get("civilian", 0))
	xp += _int_at_least(run.get("containersOpened", 0), 0) * int(xp_table.get("container", 0))
	xp += _int_at_least(run.get("pickupsCollected", 0), 0) * int(xp_table.get("pickup", 0))
	if str(run.get("result", "failed")) == "success":
		xp += int(xp_table.get("boss", 0)) + int(xp_table.get("missionComplete", 0))
	return maxi(0, xp)


## Records one finished mission in the profile. Returns
## `{profile, xpGained, levelBefore, levelAfter, levelUp}`. `future_unlocks`
## holds the future items the player picked up during this run (added once).
static func record_mission(profile: Dictionary, save: Dictionary, mission_id: String, run: Dictionary, seconds: float, potions: int, future_unlocks: Dictionary) -> Dictionary:
	var next: Dictionary = profile.duplicate(true)
	var levels: Array = _as_array(save.get("levels", []))
	var level_before := level_for_xp(int(next.get("xp", 0)), levels)
	var xp_gained := xp_for_run(save, run)
	next["potions"] = clampi(potions, 0, max_potions(save))
	next["xp"] = int(next.get("xp", 0)) + xp_gained
	next["level"] = level_for_xp(int(next["xp"]), levels)
	var duration := maxf(0.0, seconds)
	var completed: Dictionary = _as_dict(next.get("completedMissions", {}))
	if str(run.get("result", "failed")) == "success":
		var prev: Dictionary = completed.get(mission_id, {})
		var count := _int_at_least(prev.get("count", 0), 0) + 1
		var best := duration
		if not prev.is_empty():
			var prev_best := _float_at_least(prev.get("bestSeconds", 0.0), 0.0)
			if prev_best > 0.0:
				best = minf(prev_best, duration)
		completed[mission_id] = {"count": count, "bestSeconds": snappedf(best, 0.01)}
	next["completedMissions"] = completed
	var stats: Dictionary = _as_dict(next.get("stats", _empty_stats()))
	if str(run.get("result", "failed")) == "success":
		stats["missionsCompleted"] = _int_at_least(stats.get("missionsCompleted", 0), 0) + 1
		stats["bossesDefeated"] = _int_at_least(stats.get("bossesDefeated", 0), 0) + 1
	else:
		stats["missionsFailed"] = _int_at_least(stats.get("missionsFailed", 0), 0) + 1
	stats["banditsDefeated"] = _int_at_least(stats.get("banditsDefeated", 0), 0) + _int_at_least(run.get("banditsDefeated", 0), 0)
	stats["civiliansRescued"] = _int_at_least(stats.get("civiliansRescued", 0), 0) + _int_at_least(run.get("civiliansRescued", 0), 0)
	stats["containersOpened"] = _int_at_least(stats.get("containersOpened", 0), 0) + _int_at_least(run.get("containersOpened", 0), 0)
	stats["pickupsCollected"] = _int_at_least(stats.get("pickupsCollected", 0), 0) + _int_at_least(run.get("pickupsCollected", 0), 0)
	stats["deaths"] = _int_at_least(stats.get("deaths", 0), 0) + _int_at_least(run.get("deaths", 0), 0)
	stats["playSeconds"] = snappedf(_float_at_least(stats.get("playSeconds", 0.0), 0.0) + duration, 0.01)
	next["stats"] = stats
	var future: Dictionary = _as_dict(next.get("futureUnlocks", {}))
	var known: Dictionary = {}
	var future_entries: Variant = save.get("futureUnlocks", [])
	if future_entries is Array:
		for entry in future_entries:
			if entry is Dictionary:
				known[str(entry.get("id", ""))] = true
	for id in future_unlocks.keys():
		var key := str(id)
		if not known.has(key):
			continue
		var count := _int_at_least(future_unlocks[id], 0)
		if count > 0:
			future[key] = _int_at_least(future.get(key, 0), 0) + count
	next["futureUnlocks"] = future
	return {
		"profile": next,
		"xpGained": xp_gained,
		"levelBefore": level_before,
		"levelAfter": int(next["level"]),
		"levelUp": int(next["level"]) > level_before,
	}


static func valid_key(key: String) -> bool:
	var re := RegEx.new()
	if re.compile(KEY_PATTERN) != OK:
		return false
	return re.search(key) != null


## Builds a stable profile key for multiplayer from random hex characters.
static func new_key(hex: String) -> String:
	var clean := ""
	for ch in hex:
		if (ch >= "0" and ch <= "9") or (ch >= "a" and ch <= "f"):
			clean += ch
	if clean.length() > 40:
		clean = clean.substr(0, 40)
	if clean.length() < 8:
		return ""
	return "rb_" + clean


static func xp_for_next_level(profile: Dictionary, save: Dictionary) -> int:
	var levels: Array = _as_array(save.get("levels", []))
	var level := int(profile.get("level", 1))
	if level >= levels.size():
		return int(profile.get("xp", 0))
	return maxi(0, int(levels[level]) - int(profile.get("xp", 0)))


## Small debug/read-back copy for the browser bridge (no stat spam).
static func to_debug(profile: Dictionary) -> Dictionary:
	var future: Dictionary = _as_dict(profile.get("futureUnlocks", {}))
	return {
		"potions": int(profile.get("potions", 0)),
		"xp": int(profile.get("xp", 0)),
		"level": int(profile.get("level", 1)),
		"unlockedHeroes": _as_array(profile.get("unlockedHeroes", [])).duplicate(),
		"completedMissions": _as_dict(profile.get("completedMissions", {})).duplicate(true),
		"futureUnlocks": future.duplicate(true),
	}
