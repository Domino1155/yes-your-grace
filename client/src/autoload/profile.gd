extends Node

## Phase 7: solo player profile (autoload `Profile`).
##
## Saves what the player keeps between sessions: potion inventory, progression
## (XP, level, lifetime stats), unlocked heroes, completed missions and future
## unlock items. Rules come from `res://data/progression.json` (`save` block).
##
## Storage:
## - Web builds: `window.localStorage` under `save.soloStorageKey`
##   ("realmbreakers.profile.v1"). localStorage is persistent browser storage,
##   not sessionStorage, so it survives reloads and closing the tab. It is per
##   browser and per origin: it does not follow the player to another browser
##   or device, and it is lost when the player clears site data or uses a
##   private window that discards storage. When localStorage is blocked, the
##   profile stays in memory for the session only (`last_error` says so).
## - Desktop builds: `user://profile.json`.
##
## Multiplayer uses the server-validated store instead (`ProfileStore.ts` on
## the server); this autoload only provides the stable `profile_key()` that the
## client sends in `hello`.

signal changed

const DESKTOP_PATH := "user://profile.json"
const DEFAULT_STORAGE_KEY := "realmbreakers.profile.v1"

var _loaded := false
var _progression: Dictionary = {}
var _save: Dictionary = {}
var _profile: Dictionary = {}
var _hero_ids: Array = []
var _mission_ids: Array = []
var _mission_medals: Dictionary = {}  # mission id -> medals block (missions.json)
var _storage_path := DESKTOP_PATH
var _storage_source := "memory"
var _loaded_from_storage := false
var _writes := 0
var _last_error := ""


func _ready() -> void:
	_ensure_loaded()


# ---------------------------------------------------------------------------
# Loading and storage
# ---------------------------------------------------------------------------

func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_progression = HeroData.load_progression()
	_save = PlayerProfile.save_block(_progression)
	if _save.is_empty():
		_save = {
			"version": 1,
			"soloStorageKey": DEFAULT_STORAGE_KEY,
			"startingPotions": 3,
			"maxPotions": 3,
			"heroes": [],
			"xp": {},
			"levels": [0],
			"futureUnlocks": [],
		}
	_hero_ids = []
	for entry in HeroData.load_heroes():
		if entry is Dictionary:
			_hero_ids.append(str(entry.get("heroId", entry.get("id", ""))))
	_mission_ids = []
	_mission_medals = {}
	var missions: Dictionary = HeroData.load_missions()
	var mission_list: Variant = missions.get("missions", [])
	if mission_list is Array:
		for entry in mission_list:
			if entry is Dictionary:
				var mission_id := str(entry.get("id", ""))
				_mission_ids.append(mission_id)
				var medals: Variant = entry.get("medals", null)
				if MedalRules.has_rules(medals):
					_mission_medals[mission_id] = medals
	_read_storage()


func storage_key() -> String:
	_ensure_loaded()
	return str(_save.get("soloStorageKey", DEFAULT_STORAGE_KEY))


func _now_ms() -> int:
	return int(Time.get_unix_time_from_system() * 1000.0)


func _read_storage() -> void:
	_loaded_from_storage = false
	_last_error = ""
	var raw := ""
	if OS.has_feature("web"):
		_storage_source = "localStorage"
		raw = _web_get(storage_key())
	else:
		_storage_source = _storage_path
		if FileAccess.file_exists(_storage_path):
			raw = FileAccess.get_file_as_string(_storage_path)
	var parsed: Variant = null
	if not raw.is_empty():
		parsed = JSON.parse_string(raw)
	if parsed is Dictionary:
		_profile = PlayerProfile.normalize(parsed, _save, _hero_ids, _mission_ids, _now_ms(), _mission_medals)
		_loaded_from_storage = true
	else:
		_profile = PlayerProfile.default_profile(_save, _now_ms())


func _write_storage() -> void:
	_writes += 1
	var payload := JSON.stringify(_profile)
	if OS.has_feature("web"):
		if not _web_set(storage_key(), payload):
			_last_error = "localStorage write failed; profile kept in memory for this session"
		return
	var file := FileAccess.open(_storage_path, FileAccess.WRITE)
	if file == null:
		_last_error = "Could not write %s (error %d); profile kept in memory for this session" % [_storage_path, FileAccess.get_open_error()]
		return
	file.store_string(payload)
	file.close()


func _web_get(key: String) -> String:
	var raw: Variant = JavaScriptBridge.eval(
		"(function(){try{return window.localStorage.getItem(%s)||'';}catch(e){return '';}})()" % JSON.stringify(key),
		true
	)
	if raw is String:
		return raw
	return ""


func _web_set(key: String, payload: String) -> bool:
	JavaScriptBridge.eval(
		"(function(){try{window.localStorage.setItem(%s,%s);}catch(e){}})()" % [JSON.stringify(key), JSON.stringify(payload)],
		true
	)
	# Read back the value: the eval return value is not a reliable bool on Web.
	return _web_get(key) == payload


# ---------------------------------------------------------------------------
# Profile reads
# ---------------------------------------------------------------------------

func profile() -> Dictionary:
	_ensure_loaded()
	return _profile.duplicate(true)


func potions() -> int:
	_ensure_loaded()
	return int(_profile.get("potions", 0))


func max_potions() -> int:
	_ensure_loaded()
	return PlayerProfile.max_potions(_save)


func xp() -> int:
	_ensure_loaded()
	return int(_profile.get("xp", 0))


func level() -> int:
	_ensure_loaded()
	return int(_profile.get("level", 1))


func future_count(id: String) -> int:
	_ensure_loaded()
	var future: Dictionary = _profile.get("futureUnlocks", {})
	return int(future.get(id, 0))


func hero_unlocked(hero_id: String) -> bool:
	_ensure_loaded()
	var unlocked: Array = _profile.get("unlockedHeroes", [])
	return unlocked.has(hero_id)


func mission_completed(mission_id: String) -> bool:
	_ensure_loaded()
	var completed: Dictionary = _profile.get("completedMissions", {})
	return completed.has(mission_id)


func completion_count(mission_id: String) -> int:
	_ensure_loaded()
	var completed: Dictionary = _profile.get("completedMissions", {})
	var entry: Variant = completed.get(mission_id, {})
	if entry is Dictionary:
		return int(entry.get("count", 0))
	return 0


func best_seconds(mission_id: String) -> float:
	_ensure_loaded()
	var completed: Dictionary = _profile.get("completedMissions", {})
	var entry: Variant = completed.get(mission_id, {})
	if entry is Dictionary:
		return float(entry.get("bestSeconds", 0.0))
	return 0.0


## Replay rewards: saved record of one hero for one mission ({} when none).
func hero_record(mission_id: String, hero_id: String) -> Dictionary:
	_ensure_loaded()
	return PlayerProfile.hero_record(_profile, mission_id, hero_id)


## Replay rewards: this hero's best clear time on the mission (0.0 when none).
func best_seconds_for_hero(mission_id: String, hero_id: String) -> float:
	_ensure_loaded()
	var record := PlayerProfile.hero_record(_profile, mission_id, hero_id)
	return float(record.get("bestSeconds", 0.0))


## Replay rewards: the medals block of a mission from missions.json ({} when none).
func mission_medals(mission_id: String) -> Dictionary:
	_ensure_loaded()
	var medals: Variant = _mission_medals.get(mission_id, {})
	if medals is Dictionary:
		return (medals as Dictionary).duplicate(true)
	return {}


# ---------------------------------------------------------------------------
# Profile changes
# ---------------------------------------------------------------------------

## Sets the potion inventory (clamped to 0..maxPotions). Returns true on change.
func set_potions(count: int) -> bool:
	_ensure_loaded()
	var next := clampi(count, 0, max_potions())
	if next == int(_profile.get("potions", 0)):
		return false
	_profile["potions"] = next
	_commit()
	return true


## Adds one potion when there is room. Returns false at the three-potion cap.
func add_potion() -> bool:
	_ensure_loaded()
	var current := int(_profile.get("potions", 0))
	if current >= max_potions():
		return false
	return set_potions(current + 1)


## Spends one potion. Returns false when the inventory is empty.
func spend_potion() -> bool:
	_ensure_loaded()
	var current := int(_profile.get("potions", 0))
	if current <= 0:
		return false
	return set_potions(current - 1)


## Unlocks a hero for the roster. Returns true when the hero exists and was locked.
func unlock_hero(hero_id: String) -> bool:
	_ensure_loaded()
	if not _hero_ids.has(hero_id):
		return false
	var unlocked: Array = _profile.get("unlockedHeroes", [])
	if unlocked.has(hero_id):
		return false
	unlocked.append(hero_id)
	_profile["unlockedHeroes"] = unlocked
	_commit()
	return true


## Adds future unlock items to the profile (loot `future:<id>` pickups).
## Unknown ids are ignored. Returns the new count.
func add_future_unlock(id: String, count: int = 1) -> int:
	_ensure_loaded()
	if count <= 0:
		return future_count(id)
	var known := false
	var entries: Variant = _save.get("futureUnlocks", [])
	if entries is Array:
		for entry in entries:
			if entry is Dictionary and str(entry.get("id", "")) == id:
				known = true
				break
	if not known:
		return future_count(id)
	var future: Dictionary = _profile.get("futureUnlocks", {})
	var next := int(future.get(id, 0)) + count
	future[id] = next
	_profile["futureUnlocks"] = future
	_commit()
	return next


## Records a finished solo mission: potions kept, XP, level, completion, future
## items, stats. `run` holds `result` ("success"/"failed") and the run counters
## (`banditsDefeated`, `civiliansRescued`, `containersOpened`,
## `pickupsCollected`, `deaths`). `hero_id` + `medals` (the mission's medals
## block; defaults to the one in missions.json) save the per-hero record:
## best time, medals and rank. Returns the progress summary.
func record_mission(mission_id: String, run: Dictionary, seconds: float, potions: int, future_unlocks: Dictionary = {}, hero_id: String = "", medals: Variant = null) -> Dictionary:
	_ensure_loaded()
	var rules: Variant = medals
	if rules == null:
		rules = _mission_medals.get(mission_id, null)
	var recorded := PlayerProfile.record_mission(_profile, _save, mission_id, run, seconds, potions, future_unlocks, hero_id, rules)
	_profile = recorded["profile"]
	_profile["updatedAt"] = _now_ms()
	_commit()
	var summary := {
		"xpGained": int(recorded["xpGained"]),
		"xp": int(_profile.get("xp", 0)),
		"level": int(_profile.get("level", 1)),
		"levelBefore": int(recorded["levelBefore"]),
		"levelAfter": int(recorded["levelAfter"]),
		"levelUp": bool(recorded["levelUp"]),
		"potions": int(_profile.get("potions", 0)),
	}
	for key in ["heroId", "medals", "score", "rank", "rankTitle", "bestSeconds", "newBestTime", "newBestScore", "heroRecord"]:
		if recorded.has(key):
			summary[key] = recorded[key]
	return summary


## Resets the profile to a new one (defaults from progression.json).
func reset_profile() -> void:
	_ensure_loaded()
	var keep_key := str(_profile.get("profileKey", ""))
	_profile = PlayerProfile.default_profile(_save, _now_ms())
	if PlayerProfile.valid_key(keep_key):
		_profile["profileKey"] = keep_key
	_commit()


func _commit() -> void:
	_write_storage()
	changed.emit()


# ---------------------------------------------------------------------------
# Cloud saves (accounts, 2026-12-23)
# ---------------------------------------------------------------------------

## Replaces the local profile with the profile returned by the cloud sync
## (POST /profile/sync). The server profile is normalized with the same rules
## as a stored profile; it includes `profileKey`, which becomes this device's
## key. Returns true when the profile changed.
func adopt_profile(server_profile: Dictionary) -> bool:
	_ensure_loaded()
	if server_profile.is_empty():
		return false
	var normalized := PlayerProfile.normalize(server_profile, _save, _hero_ids, _mission_ids, _now_ms(), _mission_medals)
	var next_json := JSON.stringify(normalized)
	if next_json == JSON.stringify(_profile):
		return false
	_profile = normalized
	_commit()
	return true


## The profile as stored (the JSON text that goes to localStorage / disk).
func raw_json() -> String:
	_ensure_loaded()
	return JSON.stringify(_profile)


## Replaces the local profile from stored JSON text (for example the guest
## backup restored at sign-out). Returns false and keeps the current profile
## when the text is not a valid profile object.
func replace_from_json(raw: String) -> bool:
	_ensure_loaded()
	var json := JSON.new()
	if raw == "" or json.parse(raw) != OK:
		return false
	var parsed: Variant = json.data
	if not (parsed is Dictionary):
		return false
	_profile = PlayerProfile.normalize(parsed, _save, _hero_ids, _mission_ids, _now_ms(), _mission_medals)
	_commit()
	return true


# ---------------------------------------------------------------------------
# Multiplayer profile key
# ---------------------------------------------------------------------------

## Stable key sent in `hello` so the server can load and save this player's
## profile. Generated once and saved with the profile.
func profile_key() -> String:
	_ensure_loaded()
	var key := str(_profile.get("profileKey", ""))
	if PlayerProfile.valid_key(key):
		return key
	var crypto := Crypto.new()
	var generated := PlayerProfile.new_key(crypto.generate_random_bytes(16).hex_encode())
	if generated.is_empty():
		generated = PlayerProfile.new_key("rb_default_%d_%d" % [Time.get_ticks_usec(), randi()])
	_profile["profileKey"] = generated
	_commit()
	return generated


func has_profile_key() -> bool:
	_ensure_loaded()
	return PlayerProfile.valid_key(str(_profile.get("profileKey", "")))


# ---------------------------------------------------------------------------
# Debug and test helpers
# ---------------------------------------------------------------------------

func is_loaded_from_storage() -> bool:
	_ensure_loaded()
	return _loaded_from_storage


func storage_source() -> String:
	_ensure_loaded()
	return _storage_source


func write_count() -> int:
	_ensure_loaded()
	return _writes


func last_error() -> String:
	_ensure_loaded()
	return _last_error


## Test helper: use another desktop storage path and reload from it.
func set_storage_path(path: String) -> void:
	_storage_path = path
	_loaded = false
	_ensure_loaded()


## Test helper: re-read the storage (keeps the current in-memory profile out).
func reload_from_storage() -> void:
	_ensure_loaded()
	_read_storage()


func to_debug() -> Dictionary:
	_ensure_loaded()
	var out := PlayerProfile.to_debug(_profile)
	out["storageSource"] = _storage_source
	out["loadedFromStorage"] = _loaded_from_storage
	out["writes"] = _writes
	out["hasProfileKey"] = has_profile_key()
	out["lastError"] = _last_error
	out["maxPotions"] = max_potions()
	return out


## Commands for the browser test queue (`debug` op with target "profile").
func debug_command(cmd: String, args: Dictionary = {}) -> Dictionary:
	_ensure_loaded()
	match cmd:
		"setPotions":
			set_potions(int(args.get("count", 0)))
		"spendPotion":
			spend_potion()
		"addFuture":
			add_future_unlock(str(args.get("id", "")), int(args.get("count", 1)))
		"unlockHero":
			unlock_hero(str(args.get("heroId", "")))
		"reset":
			reset_profile()
		"reload":
			_loaded = false
			_ensure_loaded()
		"key":
			profile_key()
		_:
			return {"ok": false, "error": "unknown profile command %s" % cmd, "profile": to_debug()}
	return {"ok": true, "profile": to_debug()}
