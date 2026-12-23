extends "res://src/ui/screen_base.gd"

## Character selection (Phase 3). Data-driven from res://data/heroes.json:
##   - showcase stage (left): the previewed hero at 3x sprite scale playing the
##     showcase loop, with name, role and a PREVIEW / SELECTED ribbon;
##   - info panel (top right): ROLE stats (HP, Damage, Mana), primary attack
##     and ability name, cost/cooldown and explanation for the previewed hero;
##   - hero cards (bottom right): one animated card per roster hero. Hover or
##     the keyboard cursor previews a hero; a click selects it (gold frame,
##     check badge, SELECTED ribbons, START enabled).
## Modes (payload "mode"): "" / "solo" -> Mission 1, "arena" -> combat arena,
## "tutorial" -> optional guided tutorial in the training arena,
## "multiplayer" -> lobby selection (slot count and duplicate rule come from
## the payload; balance.json -> rules.allowDuplicateHeroes is the default).
## Keyboard / controller: left-right (A/D) previews, Enter / gamepad A confirms
## then starts, Esc / gamepad B goes back. Mouse: hover previews, click selects.

const HeroCard := preload("res://src/ui/hero_card.gd")
const ShowcaseStage := preload("res://src/ui/showcase_stage.gd")
const HeroSelection := preload("res://src/ui/hero_selection.gd")

const STAGE_POS := Vector2(8, 38)
const INFO_RECT := Rect2(276, 40, 356, 182)
const CARD_Y := 228.0
const CARD_W := 68.0
const CARD_H := 96.0
const CARD_X0 := 276.0
const CARD_PITCH := 72.0
const CARD_SPAN := 356.0
const INFO_X0 := 288.0
const INFO_X1 := 620.0
const INFO_W := 332.0
const START_X := 418.0
const START_W := 212.0
const HINT_X := 260.0

var _mode := "solo"
var _heroes: Array = []
var _rules: Dictionary = {}
var _selection: RefCounted = null
var _cards: Array = []
var _stage: Control = null
var _chrome: Control = null
var _back_button: Button = null
var _start_button: Button = null
var _focus_layer: Control = null
var _hovered := -1
var _starting := false
var _mission_id := ""
var _mission_name := ""
var _stat_max := {"hp": 1.0, "damage": 1.0, "mana": 1.0}
var _confirm_text := ""
var _confirm_t := 0.0
var _time := 0.0
var _anim_accum := 0.0


var _payload: Dictionary = {}


func setup(payload: Dictionary) -> void:
	_payload = payload.duplicate(true)
	_mode = str(payload.get("mode", ""))
	if _mode == "":
		_mode = "solo"
	if not _mode in ["solo", "arena", "multiplayer", "tutorial"]:
		_mode = "solo"


func _ready() -> void:
	_add_backdrop(0.45)
	_chrome = _add_chrome(_draw_chrome)
	_heroes = HeroData.load_heroes()
	_rules = HeroData.load_balance().get("rules", {})
	_load_mission()

	_selection = HeroSelection.new()
	var slot_count := 1
	if _mode == "multiplayer":
		slot_count = int(_selector_payload().get("slotCount", 4))
	var allow_dup_override: Variant = null
	if _selector_payload().has("allowDuplicateHeroes"):
		allow_dup_override = bool(_selector_payload()["allowDuplicateHeroes"])
	var names: Array = _selector_payload().get("playerNames", [])
	_selection.configure(_heroes, _rules, slot_count, allow_dup_override, names)
	_apply_profile_locks()
	_compute_stat_max()

	# Prominent showcase stage.
	_stage = ShowcaseStage.new()
	_stage.name = "ShowcaseStage"
	_stage.position = STAGE_POS
	_stage.size = ShowcaseStage.STAGE_SIZE
	add_child(_stage)
	_stage.connect("chosen", _on_stage_chosen)

	# Hero cards: one per roster entry, laid out to fit the row.
	var count := _heroes.size()
	var pitch := CARD_PITCH
	if count > 1:
		pitch = minf(CARD_PITCH, maxf(CARD_W, (CARD_SPAN - CARD_W) / float(count - 1)))
	for i in count:
		var card: Control = HeroCard.new()
		card.setup(_heroes[i], i)
		card.position = Vector2(roundf(CARD_X0 + float(i) * pitch), CARD_Y)
		add_child(card)
		card.connect("hovered", _on_card_hovered)
		card.connect("exited", _on_card_exited)
		card.connect("chosen", _on_card_chosen)
		_cards.append(card)

	# Footer controls: plain-text menu items in the main-menu style.
	_back_button = MenuStyle.make_menu_button("BACK", 16, true, 92)
	_start_button = MenuStyle.make_menu_button("SELECT A HERO", 16, false, START_W)
	_place(_back_button, 10, 316, 92, 24)
	_place(_start_button, START_X, 316, START_W, 24)
	add_child(_back_button)
	add_child(_start_button)
	_wire_hover_focus(_back_button, "ui_back")
	_wire_hover_focus(_start_button)
	_back_button.pressed.connect(func() -> void: go("main_menu"))
	_start_button.pressed.connect(_start)
	UiKit.link_horizontal_focus([_back_button, _start_button], true)
	_focus_layer = _add_chrome(_draw_focus_layer)
	set_process(true)
	_refresh()


func _selector_payload() -> Dictionary:
	return _payload


func _load_mission() -> void:
	var missions: Dictionary = HeroData.load_missions()
	var list: Array = missions.get("missions", [])
	_mission_id = str(_payload.get("missionId", missions.get("startMissionId", "")))
	var mission: Dictionary = {}
	for entry in list:
		if entry is Dictionary and str(entry.get("id", "")) == _mission_id:
			mission = entry
			break
	if mission.is_empty() and not list.is_empty() and list[0] is Dictionary:
		mission = list[0]
		_mission_id = str(mission.get("id", ""))
	_mission_name = str(mission.get("name", ""))


func _compute_stat_max() -> void:
	for stat_key in _stat_max.keys():
		_stat_max[stat_key] = 1.0
	for entry in _heroes:
		var stats: Dictionary = entry.get("stats", {})
		_stat_max["hp"] = maxf(float(_stat_max["hp"]), float(stats.get("maxHp", 0.0)))
		_stat_max["damage"] = maxf(float(_stat_max["damage"]), float(stats.get("damage", 0.0)))
		_stat_max["mana"] = maxf(float(_stat_max["mana"]), float(stats.get("maxMana", 0.0)))


func _process(delta: float) -> void:
	_time += delta
	if _confirm_t > 0.0:
		_confirm_t = maxf(0.0, _confirm_t - delta)
	# Phase 9: the START button and the selection indicator pulse, so the
	# chrome redraws at 30 fps while a hero is ready.
	_anim_accum += delta
	if _anim_accum >= 1.0 / 30.0:
		_anim_accum = 0.0
		if _chrome != null:
			_chrome.queue_redraw()
	if _focus_layer != null and is_instance_valid(_focus_layer):
		_focus_layer.queue_redraw()


# ---------------------------------------------------------------------------
# Mode / helper labels
# ---------------------------------------------------------------------------

func _mode_label() -> String:
	match _mode:
		"arena":
			return "COMBAT ARENA - PICK YOUR HERO"
		"tutorial":
			return "TUTORIAL - PICK YOUR HERO"
		"multiplayer":
			return "LOBBY - PICK YOUR HERO"
		_:
			return "SOLO - PICK YOUR HERO"


func _start_label() -> String:
	if _selection == null or not _selection.all_ready():
		return "SELECT A HERO"
	match _mode:
		"arena":
			return "ENTER ARENA"
		"tutorial":
			return "START TUTORIAL"
		"multiplayer":
			return "READY"
		_:
			return "START MISSION 1"


func _slot_ability(hero: Dictionary, slot: String) -> Dictionary:
	for entry in hero.get("abilities", []):
		if entry is Dictionary and str(entry.get("inputSlot", "")) == slot:
			return entry
	return {}


func _accent_of(hero: Dictionary) -> Color:
	var raw := str(hero.get("accentColor", "#e2b85b"))
	if raw.is_empty():
		return Color("e2b85b")
	return Color(raw)


func _ability_tag(ability: Dictionary) -> String:
	var cost := float(ability.get("manaCost", 0.0))
	var cd := float(ability.get("cooldownSeconds", 0.0))
	var parts: Array = []
	parts.append(("%d MANA" % int(roundf(cost))) if cost > 0.0 else "NO MANA")
	if cd > 0.0:
		if is_equal_approx(cd, roundf(cd)):
			parts.append("%dS COOLDOWN" % int(roundf(cd)))
		else:
			parts.append("%.1fS COOLDOWN" % cd)
	return "  -  ".join(parts)


func _wrap_text(text: String, font: Font, font_size: int, max_width: float) -> Array:
	var lines: Array = []
	var words := text.split(" ", false)
	var current := ""
	for word in words:
		var candidate := word if current.is_empty() else current + " " + word
		if font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= max_width or current.is_empty():
			current = candidate
		else:
			lines.append(current)
			current = word
	if not current.is_empty():
		lines.append(current)
	return lines


# ---------------------------------------------------------------------------
# Interaction
# ---------------------------------------------------------------------------

func _preview_hero() -> Dictionary:
	if _selection == null:
		return {}
	return _selection.preview_hero()


func _on_card_hovered(index: int) -> void:
	if _hovered != index:
		Audio.play_sfx("ui_move")
	_hovered = index
	if _selection != null:
		_selection.preview(index)
	_refresh()


func _on_card_exited(index: int) -> void:
	if _hovered == index:
		_hovered = -1


func _on_card_chosen(index: int) -> void:
	_hovered = index
	if _selection == null or _heroes.is_empty():
		return
	_selection.preview(index)
	_select_previewed()


func _on_stage_chosen(_index: int) -> void:
	_select_previewed()


## Selects the previewed hero for the active slot. Shows the confirmation and
## enables START. Locked heroes (picked by another slot) give a clear reason.
func _select_previewed() -> void:
	if _selection == null or _heroes.is_empty():
		return
	var hero_id: String = str(_selection.preview_hero_id())
	if hero_id.is_empty():
		return
	if _selection.preview_is_selected():
		return
	var locked_by: int = _selection.picked_by(hero_id, _selection.active_slot)
	if not Profile.hero_unlocked(hero_id):
		Audio.play_sfx("ui_deny")
		_confirm_text = "LOCKED - COMPLETE MISSIONS TO UNLOCK"
		_confirm_t = 1.8
		if _chrome != null:
			_chrome.queue_redraw()
		return
	if not _selection.can_pick(hero_id, _selection.active_slot):
		Audio.play_sfx("ui_deny")
		_confirm_text = "PICKED BY %s" % str(_selection.slots[locked_by].get("name", "ANOTHER PLAYER")).to_upper()
		_confirm_t = 1.8
		if _chrome != null:
			_chrome.queue_redraw()
		return
	if _selection.select(_selection.active_slot, hero_id):
		Audio.play_sfx("ui_confirm")
		var hero_name := str(_selection.preview_hero().get("name", "")).to_upper()
		_confirm_text = "%s SELECTED - PRESS START" % hero_name
		_confirm_t = 2.4
		_refresh()


func _start() -> void:
	if _starting or _selection == null or _heroes.is_empty() or not _selection.all_ready():
		return
	_starting = true
	Audio.play_sfx("ui_confirm")
	var payload: Dictionary = _selection.start_payload(_mode, _mission_id)
	if _mode == "arena" or _mode == "tutorial":
		payload["missionName"] = ""
		go("combat_arena", payload)
		return
	payload["missionName"] = _mission_name
	go("mission", payload)


func _unhandled_input(event: InputEvent) -> void:
	if _selection == null or _heroes.is_empty():
		if event.is_action_pressed("ui_cancel"):
			go("main_menu")
		return
	if event.is_action_pressed("ui_cancel"):
		Audio.play_sfx("ui_back")
		go("main_menu")
		return
	if event.is_action_pressed("ui_left") or event.is_action_pressed("move_left"):
		_hovered = -1
		Audio.play_sfx("ui_move")
		_selection.preview(_selection.preview_index - 1)
		_refresh()
		return
	if event.is_action_pressed("ui_right") or event.is_action_pressed("move_right"):
		_hovered = -1
		Audio.play_sfx("ui_move")
		_selection.preview(_selection.preview_index + 1)
		_refresh()
		return
	if event.is_action_pressed("ui_accept"):
		if _selection.preview_is_selected():
			_start()
		else:
			_select_previewed()
		return


# ---------------------------------------------------------------------------
# Refresh
# ---------------------------------------------------------------------------

## Phase 7: tells the selection model which roster heroes the saved profile has
## not unlocked yet (all five are unlocked by default).
func _apply_profile_locks() -> void:
	if _selection == null:
		return
	var locked: Array = []
	for hero in _heroes:
		if hero is Dictionary and not Profile.hero_unlocked(str(hero.get("id", ""))):
			locked.append(str(hero.get("id", "")))
	_selection.set_locked_heroes(locked)


func _refresh() -> void:
	if _selection == null:
		return
	_apply_profile_locks()
	var preview_index: int = _selection.preview_index
	for i in _cards.size():
		var card: Control = _cards[i]
		var hero_id := str(_heroes[i].get("id", ""))
		var is_selected: bool = _selection.selected_hero_id(_selection.active_slot) == hero_id
		var unlocked: bool = Profile.hero_unlocked(hero_id)
		var is_locked: bool = not is_selected and (not unlocked or not _selection.can_pick(hero_id, _selection.active_slot))
		card.set_states(is_selected, i == preview_index, is_locked, "LOCKED" if not unlocked else "PICKED")
	if _stage != null and not _heroes.is_empty():
		_stage.show_hero(_selection.preview_hero(), preview_index)
		_stage.set_state("selected" if _selection.preview_is_selected() else "preview")
	if _start_button != null:
		var label := _start_label()
		if _start_button.text != label:
			_start_button.text = label
		_start_button.disabled = not _selection.all_ready()
		_start_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not _start_button.disabled else Control.CURSOR_ARROW
	if _chrome != null:
		_chrome.queue_redraw()


# ---------------------------------------------------------------------------
# Chrome drawing
# ---------------------------------------------------------------------------

func _draw_chrome(ci: CanvasItem) -> void:
	UiKit.draw_text_centered(ci, "CHOOSE YOUR HERO", 320, 2, 24, UiKit.COLOR_GOLD, true, true, 3, Color("2a1608"), Vector2(2, 2))
	var mode_text := _mode_label()
	var mw: float = UiKit.text_size(mode_text, 8, false).x
	UiKit.draw_text_centered(ci, mode_text, 320, 28, 8, UiKit.COLOR_GOLD_LIGHT, false, true)
	var mx := 320.0 - mw * 0.5
	UiKit.draw_pixel_diamond(ci, Vector2(mx - 14, 33), UiKit.COLOR_GOLD, 2)
	ci.draw_rect(Rect2(mx - 8, 33, 6, 1), UiKit.COLOR_GOLD_DEEP)
	ci.draw_rect(Rect2(mx + mw + 2, 33, 6, 1), UiKit.COLOR_GOLD_DEEP)
	UiKit.draw_pixel_diamond(ci, Vector2(mx + mw + 14, 33), UiKit.COLOR_GOLD, 2)

	UiKit.draw_text(ci, "ROSTER", Vector2(8, 28), 8, UiKit.COLOR_MUTED, false, true)
	if not _heroes.is_empty() and _selection != null:
		UiKit.draw_text_right(ci, "%d / %d" % [_selection.preview_index + 1, _heroes.size()], 632, 28, 8, UiKit.COLOR_MUTED, false, true)
	_draw_info(ci)

	# Footer strip (same as the main menu): version left, key hints right.
	# The confirmation message replaces the key hints while it shows, so the
	# two texts never overlap.
	var confirm_shown := _confirm_t > 0.0 and _confirm_text != ""
	MenuStyle.draw_footer(ci, "" if confirm_shown else "A/D BROWSE  CLICK: SELECT  ENTER: CONFIRM  ESC: BACK")
	if confirm_shown:
		var alpha := clampf(_confirm_t / 0.35, 0.0, 1.0)
		UiKit.draw_text_centered(ci, _confirm_text, 320, 345, 8, Color(1.0, 0.9, 0.66, alpha), true, true)

	# Phase 9: pulsing ready diamonds inside the START item once a hero is
	# chosen, and a slow accent sweep along the top of the stage frame.
	if _start_button != null and is_instance_valid(_start_button) and not _start_button.disabled:
		var sr := _start_button.get_global_rect()
		var pulse := 0.5 + 0.5 * sin(_time * 5.0)
		var glow := Color(1.0, 0.93, 0.7, 0.55 + 0.45 * pulse)
		UiKit.draw_pixel_diamond(ci, Vector2(sr.position.x + 8, sr.position.y + sr.size.y * 0.5 + 1), glow, 3)
		UiKit.draw_pixel_diamond(ci, Vector2(sr.end.x - 8, sr.position.y + sr.size.y * 0.5 + 1), glow, 3)
	var accent := _accent_of(_preview_hero()) if not _preview_hero().is_empty() else UiKit.COLOR_GOLD
	var sweep_x := STAGE_POS.x + fmod(_time * 46.0, ShowcaseStage.STAGE_SIZE.x)
	ci.draw_rect(Rect2(sweep_x, STAGE_POS.y - 1, 26, 2), Color(accent.r, accent.g, accent.b, 0.55))


func _draw_focus_layer(ci: CanvasItem) -> void:
	MenuStyle.draw_focus_for(ci, [_back_button, _start_button], _time)


func _draw_info(ci: CanvasItem) -> void:
	UiKit.draw_panel(ci, INFO_RECT, Color(0.047, 0.078, 0.14, 0.94), UiKit.COLOR_PANEL_BORDER, true, true)
	var hero := _preview_hero()
	if hero.is_empty():
		UiKit.draw_text_centered(ci, "NO HERO DATA FOUND", 454, 96, 16, UiKit.COLOR_RED, true)
		UiKit.draw_text_centered(ci, "RUN: NODE TOOLS/SYNC_CLIENT_DATA.MJS", 454, 126, 8, UiKit.COLOR_TEXT)
		UiKit.draw_text_centered(ci, "THEN REBUILD THE WEB EXPORT.", 454, 140, 8, UiKit.COLOR_TEXT)
		return
	var accent := _accent_of(hero)
	# Accent identity strip on the left edge of the panel.
	ci.draw_rect(Rect2(INFO_RECT.position.x + 2, INFO_RECT.position.y + 3, 3, INFO_RECT.size.y - 6), accent.darkened(0.15))
	ci.draw_rect(Rect2(INFO_RECT.position.x + 2, INFO_RECT.position.y + 3, 1, INFO_RECT.size.y - 6), accent.lightened(0.25))

	# Stats: HP, DAMAGE, MANA.
	var stats: Dictionary = hero.get("stats", {})
	var cells := [
		{"label": "HP", "value": float(stats.get("maxHp", 0.0)), "max": float(_stat_max["hp"]), "text": Color("7de08f"), "fill": Color("62d47c")},
		{"label": "DAMAGE", "value": float(stats.get("damage", 0.0)), "max": float(_stat_max["damage"]), "text": Color("ffb066"), "fill": Color("f0a04a")},
		{"label": "MANA", "value": float(stats.get("maxMana", 0.0)), "max": float(_stat_max["mana"]), "text": Color("9cc8ff"), "fill": Color("5aa7ff")},
	]
	for i in cells.size():
		var cell: Dictionary = cells[i]
		var cx := INFO_X0 + float(i) * 114.0
		UiKit.draw_text(ci, str(cell["label"]), Vector2(cx, 49), 8, UiKit.COLOR_MUTED, false, false)
		UiKit.draw_text_right(ci, str(int(roundf(float(cell["value"])))), cx + 100.0, 42, 16, cell["text"], true, false)
		ci.draw_rect(Rect2(cx - 1, 65, 102, 7), Color("070d18"))
		ci.draw_rect(Rect2(cx, 66, 100, 5), Color("1c2233"))
		var ratio := clampf(float(cell["value"]) / maxf(1.0, float(cell["max"])), 0.06, 1.0)
		var fill_w := roundf(100.0 * ratio)
		var fill: Color = cell["fill"]
		ci.draw_rect(Rect2(cx, 66, fill_w, 5), fill)
		ci.draw_rect(Rect2(cx, 66, fill_w, 1), fill.lightened(0.35))
		ci.draw_rect(Rect2(cx, 70, fill_w, 1), fill.darkened(0.3))
	UiKit.draw_divider(ci, INFO_X0, INFO_X1, 77)

	# Primary attack (left click).
	var primary := _slot_ability(hero, "primary")
	UiKit.draw_text(ci, str(primary.get("name", "")).to_upper(), Vector2(INFO_X0, 81), 16, UiKit.COLOR_CREAM, true, true)
	UiKit.draw_text_right(ci, "LEFT CLICK", INFO_X1, 88, 8, UiKit.COLOR_GOLD_LIGHT, true, false)
	var plines := _wrap_text(str(primary.get("description", "")), UiKit.font_regular(), 8, INFO_W)
	for i in mini(plines.size(), 2):
		UiKit.draw_text(ci, str(plines[i]), Vector2(INFO_X0, 104 + i * 10), 8, UiKit.COLOR_TEXT, false, false)
	UiKit.draw_divider(ci, INFO_X0, INFO_X1, 127)

	# Ability (right click).
	var ability := _slot_ability(hero, "ability1")
	UiKit.draw_text(ci, str(ability.get("name", "")).to_upper(), Vector2(INFO_X0, 131), 16, accent.lightened(0.38), true, true)
	UiKit.draw_text_right(ci, "RIGHT CLICK", INFO_X1, 133, 8, UiKit.COLOR_GOLD_LIGHT, true, false)
	UiKit.draw_text_right(ci, _ability_tag(ability), INFO_X1, 144, 8, Color("9cc8ff"), false, false)
	var alines := _wrap_text(str(ability.get("description", "")), UiKit.font_regular(), 8, INFO_W)
	# Long ability texts (5+ lines) use a tighter line pitch so the record line below fits.
	var a_lines: int = mini(alines.size(), 6)
	var a_pitch := 9.0 if a_lines > 4 else 10.0
	for i in a_lines:
		UiKit.draw_text(ci, str(alines[i]), Vector2(INFO_X0, 158.0 + float(i) * a_pitch), 8, UiKit.COLOR_TEXT, false, false)
	# Replay rewards: this hero's saved record for the mission (best rank and best time).
	if _mode != "tutorial" and _mission_id != "":
		var rec := Profile.hero_record(_mission_id, str(hero.get("id", "")))
		var a_end := 158.0 + float(mini(alines.size(), 5)) * a_pitch
		var rec_y := maxf(200.0, minf(a_end + 7.0, 209.0))
		if rec_y - 5.0 >= a_end + 2.0:
			UiKit.draw_divider(ci, INFO_X0, INFO_X1, rec_y - 5.0)
		if rec.is_empty() or int(rec.get("clears", 0)) <= 0:
			UiKit.draw_text(ci, "NO CLEAR WITH THIS HERO YET", Vector2(INFO_X0, rec_y), 8, UiKit.COLOR_MUTED, false, false)
		else:
			var best_s := float(rec.get("bestSeconds", 0.0))
			var rec_txt := "BEST: RANK %s (%s)  -  %s" % [str(rec.get("rank", "D")), str(rec.get("rankTitle", "")), MedalRules.format_time(best_s) if best_s > 0.0 else "-"]
			UiKit.draw_text(ci, rec_txt, Vector2(INFO_X0, rec_y), 8, UiKit.COLOR_GOLD_LIGHT, true, false)


# ---------------------------------------------------------------------------
# Debug state (browser tests)
# ---------------------------------------------------------------------------

func get_debug_state() -> Dictionary:
	var ids: Array = []
	var names: Array = []
	for entry in _heroes:
		ids.append(str(entry.get("id", "")))
		names.append(str(entry.get("name", "")))
	var hero := _preview_hero()
	var selected_hero: Dictionary = _selection.selected_hero(_selection.active_slot) if _selection != null else {}
	var primary := _slot_ability(hero, "primary") if not hero.is_empty() else {}
	var ability := _slot_ability(hero, "ability1") if not hero.is_empty() else {}
	var stats: Dictionary = hero.get("stats", {}) if not hero.is_empty() else {}
	var card_states: Array = []
	var card_rects: Array = []
	for i in _cards.size():
		card_states.append(_cards[i].get_state())
		card_rects.append(_rect_info(_cards[i]))
	var detail_title := "%s  //  %s" % [str(hero.get("name", "")).to_upper(), str(hero.get("role", "")).to_upper()] if not hero.is_empty() else ""
	var detail_text := ""
	if not hero.is_empty():
		detail_text = "%s %s %s %s %s" % [str(hero.get("description", "")), str(primary.get("name", "")), str(ability.get("name", "")), str(primary.get("description", "")), str(ability.get("description", ""))]
	return {
		"mode": _mode,
		"heroes": ids,
		"heroNames": names,
		"heroCount": _heroes.size(),
		"selected": _selection.preview_index if _selection != null else 0,
		"selectedId": str(selected_hero.get("id", "")),
		"selectedName": str(selected_hero.get("name", "")),
		"previewId": str(hero.get("id", "")),
		"previewName": str(hero.get("name", "")),
		"previewIndex": _selection.preview_index if _selection != null else 0,
		"hovered": _hovered,
		"hoveredId": str(_heroes[_hovered].get("id", "")) if _hovered >= 0 and _hovered < _heroes.size() else "",
		"detailTitle": detail_title,
		"detailText": detail_text,
		"role": str(hero.get("role", "")),
		"stats": {"hp": float(stats.get("maxHp", 0.0)), "damage": float(stats.get("damage", 0.0)), "mana": float(stats.get("maxMana", 0.0))},
		"primary": {"name": str(primary.get("name", "")), "description": str(primary.get("description", ""))},
		"ability": {"name": str(ability.get("name", "")), "description": str(ability.get("description", "")), "tag": _ability_tag(ability) if not ability.is_empty() else ""},
		"startLabel": _start_button.text if _start_button != null else "",
		"startEnabled": _start_button != null and not _start_button.disabled,
		"confirmation": _confirm_text if _confirm_t > 0.0 else "",
		"stage": _stage.get_state() if _stage != null else {},
		"cards": card_rects,
		"cardStates": card_states,
		"buttons": _button_rects({"back": _back_button, "start": _start_button}),
		"selection": _selection.get_debug_state() if _selection != null else {},
		"missionId": _mission_id,
		"missionName": _mission_name,
		"dataSource": HeroData.HEROES_PATH,
		"startPulse": _selection != null and _selection.all_ready(),
		"time": _time,
	}
