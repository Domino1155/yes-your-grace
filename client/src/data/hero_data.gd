class_name HeroData
extends RefCounted

## Reads the generated read-only copy of shared/data/heroes.json
## (client/data/heroes.json, packed into the Web export).
## Never edit files in client/data/ by hand: run tools/sync_client_data.mjs.

const HEROES_PATH := "res://data/heroes.json"
const BALANCE_PATH := "res://data/balance.json"
const BUFFS_PATH := "res://data/buffs.json"
const TRAINING_PATH := "res://data/training.json"
const MISSIONS_PATH := "res://data/missions.json"
const ENEMIES_PATH := "res://data/enemies.json"
const CIVILIANS_PATH := "res://data/civilians.json"
const ENCOUNTERS_PATH := "res://data/encounters.json"
const LOOT_PATH := "res://data/loot.json"
const PROGRESSION_PATH := "res://data/progression.json"


static func load_heroes() -> Array:
	var parsed: Variant = _read_json(HEROES_PATH)
	if parsed is Dictionary and parsed.get("heroes") is Array:
		return parsed["heroes"]
	return []


static func load_balance() -> Dictionary:
	var parsed: Variant = _read_json(BALANCE_PATH)
	if parsed is Dictionary:
		return parsed
	return {}


static func load_buffs() -> Dictionary:
	var parsed: Variant = _read_json(BUFFS_PATH)
	if parsed is Dictionary:
		return parsed
	return {}


static func load_training() -> Dictionary:
	var parsed: Variant = _read_json(TRAINING_PATH)
	if parsed is Dictionary:
		return parsed
	return {}


static func load_missions() -> Dictionary:
	var parsed: Variant = _read_json(MISSIONS_PATH)
	if parsed is Dictionary:
		return parsed
	return {}


static func load_enemies() -> Dictionary:
	var parsed: Variant = _read_json(ENEMIES_PATH)
	if parsed is Dictionary:
		return parsed
	return {}


static func load_civilians() -> Dictionary:
	var parsed: Variant = _read_json(CIVILIANS_PATH)
	if parsed is Dictionary:
		return parsed
	return {}


static func load_encounters() -> Dictionary:
	var parsed: Variant = _read_json(ENCOUNTERS_PATH)
	if parsed is Dictionary:
		return parsed
	return {}


static func load_loot() -> Dictionary:
	var parsed: Variant = _read_json(LOOT_PATH)
	if parsed is Dictionary:
		return parsed
	return {}


## Phase 7: save system rules (potion limits, XP table, levels, future unlocks).
static func load_progression() -> Dictionary:
	var parsed: Variant = _read_json(PROGRESSION_PATH)
	if parsed is Dictionary:
		return parsed
	return {}



## Returns the encounter layout for a mission id. Selection order:
## 1. `encounter_id` when given and found (explicit layout request, e.g. the
##    Phase 4 slice "m1_forest_road_slice" or the full "m1_bandit_territory").
## 2. The entry of the mission marked `default: true` (the full mission layout).
## 3. The first entry whose missionId matches.
## 4. The first encounter.
static func encounter_for_mission(mission_id: String, encounter_id: String = "") -> Dictionary:
	var data: Dictionary = load_encounters()
	var list: Array = data.get("encounters", [])
	if encounter_id != "":
		for entry in list:
			if entry is Dictionary and str(entry.get("id", "")) == encounter_id:
				return entry
	for entry in list:
		if entry is Dictionary and str(entry.get("missionId", "")) == mission_id and bool(entry.get("default", false)):
			return entry
	for entry in list:
		if entry is Dictionary and str(entry.get("missionId", "")) == mission_id:
			return entry
	if not list.is_empty() and list[0] is Dictionary:
		return list[0]
	return {}


## Returns the mission dictionary for `mission_id`, or the start mission when
## the id is empty or unknown.
static func mission_by_id(mission_id: String = "") -> Dictionary:
	var data: Dictionary = load_missions()
	var list: Array = data.get("missions", [])
	var wanted := mission_id if mission_id != "" else str(data.get("startMissionId", ""))
	for entry in list:
		if entry is Dictionary and str(entry.get("id", "")) == wanted:
			return entry
	if not list.is_empty() and list[0] is Dictionary:
		return list[0]
	return {}


static func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return null
	return JSON.parse_string(text)
