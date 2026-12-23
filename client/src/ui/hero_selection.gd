extends RefCounted

## Selection model behind the character-selection screen. Pure logic with no
## scene dependencies, so it is shared by solo play, the combat arena and the
## future multiplayer lobby, and can be tested headless.
##
## - Roster: every hero from res://data/heroes.json, in file order. Nothing in
##   here assumes five heroes.
## - Slots: one entry per player (solo uses one slot; a lobby passes four).
## - Duplicate rule: balance.json -> rules.allowDuplicateHeroes (default false).
##   When false, a hero picked by another slot is locked for this slot. When
##   true (allow_duplicates or the override argument), several slots may pick
##   the same hero. Solo play is unaffected either way.
## - Preview cursor: the hero currently shown on the showcase stage (mouse
##   hover or keyboard cursor). Selecting a slot's hero moves the cursor to it.

signal changed

var heroes: Array = []
var slots: Array = []
var active_slot := 0
var allow_duplicates := false
## Phase 7: hero ids locked in the saved profile (filled by the character select UI).
var locked_heroes: Array = []
var preview_index := 0


func configure(hero_list: Array, rules: Dictionary = {}, slot_count: int = 1, allow_dup_override: Variant = null, player_names: Array = []) -> void:
	heroes.clear()
	for entry in hero_list:
		if entry is Dictionary and not str(entry.get("id", "")).is_empty():
			heroes.append(entry)
	if allow_dup_override != null:
		allow_duplicates = bool(allow_dup_override)
	else:
		allow_duplicates = bool(rules.get("allowDuplicateHeroes", false))
	slots.clear()
	var count := maxi(1, slot_count)
	for i in count:
		var name := "PLAYER %d" % (i + 1)
		if i < player_names.size() and str(player_names[i]) != "":
			name = str(player_names[i])
		slots.append({"slot": i, "name": name, "heroId": ""})
	active_slot = 0
	preview_index = 0
	changed.emit()


# ---------------------------------------------------------------------------
# Roster queries
# ---------------------------------------------------------------------------

func hero_count() -> int:
	return heroes.size()


func hero_at(index: int) -> Dictionary:
	if heroes.is_empty():
		return {}
	return heroes[posmod(index, heroes.size())]


func index_of(hero_id: String) -> int:
	for i in heroes.size():
		if str(heroes[i].get("id", "")) == hero_id:
			return i
	return -1


func hero_by_id(hero_id: String) -> Dictionary:
	var i := index_of(hero_id)
	return heroes[i] if i >= 0 else {}


# ---------------------------------------------------------------------------
# Preview cursor
# ---------------------------------------------------------------------------

func preview(index: int) -> void:
	if heroes.is_empty():
		preview_index = 0
		return
	var next := posmod(index, heroes.size())
	if next == preview_index:
		return
	preview_index = next
	changed.emit()


func preview_hero() -> Dictionary:
	return hero_at(preview_index)


func preview_hero_id() -> String:
	return str(preview_hero().get("id", ""))


## True when the previewed hero is the one already selected for the active slot.
func preview_is_selected() -> bool:
	return not preview_hero_id().is_empty() and preview_hero_id() == selected_hero_id(active_slot)


# ---------------------------------------------------------------------------
# Slots and duplicate rule
# ---------------------------------------------------------------------------

func slot_count() -> int:
	return slots.size()


## Phase 7: hero ids that the saved profile has not unlocked yet. The selection
## model only filters on this list; the UI fills it from the Profile autoload.
func set_locked_heroes(ids: Array) -> void:
	if ids == locked_heroes:
		return
	locked_heroes = ids.duplicate()
	changed.emit()


func set_active_slot(index: int) -> void:
	if slots.is_empty():
		return
	var next := clampi(index, 0, slots.size() - 1)
	if next == active_slot:
		return
	active_slot = next
	changed.emit()


## Returns the index of another slot that already picked `hero_id`, or -1.
func picked_by(hero_id: String, slot_index: int) -> int:
	for i in slots.size():
		if i == slot_index:
			continue
		if str(slots[i].get("heroId", "")) == hero_id:
			return i
	return -1


## A hero can be picked by `slot_index` when it exists in the roster and the
## duplicate rule allows it (free hero, duplicates allowed, or same hero again).
func can_pick(hero_id: String, slot_index: int) -> bool:
	if index_of(hero_id) < 0 or slot_index < 0 or slot_index >= slots.size():
		return false
	# Phase 7: heroes locked in the saved profile cannot be picked.
	if locked_heroes.has(hero_id):
		return false
	if allow_duplicates:
		return true
	return picked_by(hero_id, slot_index) < 0


## Selects a hero for a slot. `hero_ref` is a hero id or a roster index.
## Returns false (and changes nothing) when the pick is not allowed.
func select(slot_index: int, hero_ref: Variant) -> bool:
	if slot_index < 0 or slot_index >= slots.size():
		return false
	var hero_id := ""
	if hero_ref is float or hero_ref is int:
		var hero := hero_at(int(hero_ref))
		hero_id = str(hero.get("id", ""))
	else:
		hero_id = str(hero_ref)
	if hero_id.is_empty() or not can_pick(hero_id, slot_index):
		return false
	slots[slot_index]["heroId"] = hero_id
	var idx := index_of(hero_id)
	if idx >= 0:
		preview_index = idx
	changed.emit()
	return true


func clear_slot(slot_index: int) -> void:
	if slot_index < 0 or slot_index >= slots.size():
		return
	if str(slots[slot_index].get("heroId", "")) == "":
		return
	slots[slot_index]["heroId"] = ""
	changed.emit()


func selected_hero_id(slot_index: int = -1) -> String:
	var idx := active_slot if slot_index < 0 else slot_index
	if idx < 0 or idx >= slots.size():
		return ""
	return str(slots[idx].get("heroId", ""))


func selected_hero(slot_index: int = -1) -> Dictionary:
	return hero_by_id(selected_hero_id(slot_index))


## True when every slot has a valid, allowed hero.
func all_ready() -> bool:
	if slots.is_empty():
		return false
	for i in slots.size():
		var hero_id := str(slots[i].get("heroId", ""))
		if hero_id.is_empty() or not can_pick(hero_id, i):
			return false
	return true


# ---------------------------------------------------------------------------
# Payloads
# ---------------------------------------------------------------------------

func selection_payload() -> Dictionary:
	var players: Array = []
	for entry in slots:
		var hero_id := str(entry.get("heroId", ""))
		var hero := hero_by_id(hero_id)
		players.append({
			"slot": int(entry.get("slot", 0)),
			"name": str(entry.get("name", "")),
			"heroId": hero_id,
			"heroName": str(hero.get("name", "")),
		})
	return {
		"players": players,
		"allowDuplicates": allow_duplicates,
		"heroCount": heroes.size(),
	}


## Screen payload for the Start button. Solo launches the mission with the
## active slot's hero; arena keeps its Phase 2 payload keys.
func start_payload(mode: String, mission_id: String = "") -> Dictionary:
	var hero := selected_hero(active_slot)
	var payload := {
		"mode": mode,
		"heroId": str(hero.get("id", "")),
		"heroName": str(hero.get("name", "")),
		"players": selection_payload()["players"],
		"allowDuplicates": allow_duplicates,
	}
	if mode != "arena" and mission_id != "":
		payload["missionId"] = mission_id
	return payload


func get_debug_state() -> Dictionary:
	return {
		"heroes": heroes.size(),
		"slots": slots.size(),
		"activeSlot": active_slot,
		"allowDuplicates": allow_duplicates,
		"preview": preview_index,
		"previewId": preview_hero_id(),
		"selected": selected_hero_id(active_slot),
		"ready": all_ready(),
		"picks": slots.duplicate(true),
	}
