extends "res://src/ui/screen_base.gd"

## Phase 5 multiplayer lobby.
## Shows the room code and invitation URL, every connected player (name, hero,
## ready state, host indicator, connection status), the hero picker (each
## player picks or changes their own hero), the Ready toggle and the host's
## Start Mission button (enabled once everyone is ready).
## Dressed in the main-menu style: storm-castle backdrop, plain-text menu
## actions with the animated gold highlight, a menu-style hero list and the
## main-menu footer strip (version left, status centre, hints right).

const HERO_ROWS := 5
const MAX_SLOTS := 4

var _buttons := {}
var _hero_buttons := {}
var _chrome: Control
var _focus_layer: Control = null
var _heroes: Array = []
var _hero_box: Control
# Phase 10: CPU companions for empty seats (host adds; REMOVE buttons on CPU rows).
var _cpu_box: Control
var _cpu_buttons := {}
var _hint_text := ""
var _hint_color := UiKit.COLOR_MUTED
var _error_text := ""
var _error_timer := 0.0
var _copied_text := ""
var _copied_timer := 0.0
var _status_text := ""
# Phase 9: animation clock for the pulsing ready / connection / room-code
# indicators, and the per-hero portrait cache (idle frame crop).
var _time := 0.0
var _anim_accum := 0.0
var _portraits := {}
const PORTRAIT_CROP := Rect2(32, 21, 32, 32)


func _ready() -> void:
	_add_backdrop(0.58)
	_chrome = _add_chrome(_draw_chrome)
	_load_heroes()
	_build_controls()
	_focus_layer = _add_chrome(_draw_focus_layer)
	set_process(true)

	Net.room_state_changed.connect(_on_room_state)
	Net.connection_changed.connect(_on_connection_changed)
	Net.server_error.connect(_on_server_error)

	if Net.room.is_empty():
		_hint_text = "NOT IN A PARTY"
		_hint_color = UiKit.COLOR_AMBER
	else:
		_refresh()
	_repaint()


func _process(delta: float) -> void:
	var dirty := false
	if _error_timer > 0.0:
		_error_timer -= delta
		if _error_timer <= 0.0:
			_error_text = ""
			dirty = true
	if _copied_timer > 0.0:
		_copied_timer -= delta
		if _copied_timer <= 0.0:
			_copied_text = ""
			dirty = true
	if dirty:
		_repaint()
	# Phase 9: light 10 Hz repaint so the ready / connection pulses animate.
	_time += delta
	_anim_accum += delta
	if _anim_accum >= 0.1 and _chrome != null and is_instance_valid(_chrome) and is_visible_in_tree():
		_anim_accum = 0.0
		_chrome.queue_redraw()
	# Main-menu style focus highlight: band pulse, diamond and underline shimmer.
	if _focus_layer != null and is_instance_valid(_focus_layer) and is_visible_in_tree():
		_focus_layer.queue_redraw()


## Phase 9: hero portrait for a lobby card. Crops the head and shoulders out of
## the hero's idle_right frame (1:1 pixels from <hero>_frames.tres). Cached.
func _portrait_for(hero_id: String) -> Dictionary:
	if _portraits.has(hero_id):
		return _portraits[hero_id]
	var out := {"heroId": hero_id, "texture": null, "region": PORTRAIT_CROP, "source": "none", "path": ""}
	if hero_id != "":
		var path := "res://assets/sprites/heroes/%s/%s_frames.tres" % [hero_id, hero_id]
		if ResourceLoader.exists(path):
			out["path"] = path
			var frames: Variant = load(path)
			if frames is SpriteFrames:
				var sf: SpriteFrames = frames
				var anim := "idle_right" if sf.has_animation("idle_right") else ("idle" if sf.has_animation("idle") else "")
				if anim != "" and sf.get_frame_count(anim) > 0:
					var tex: Texture2D = sf.get_frame_texture(anim, 0)
					if tex != null:
						var base: Texture2D = tex
						var origin := Vector2.ZERO
						if tex is AtlasTexture:
							var atlas: Texture2D = (tex as AtlasTexture).atlas
							origin = (tex as AtlasTexture).region.position
							if atlas != null:
								base = atlas
						out["texture"] = base
						out["region"] = Rect2(origin + PORTRAIT_CROP.position, PORTRAIT_CROP.size)
						out["source"] = "frames"
	_portraits[hero_id] = out
	return out


func _load_heroes() -> void:
	_heroes = []
	if not FileAccess.file_exists("res://data/heroes.json"):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/heroes.json"))
	if parsed is Dictionary and (parsed as Dictionary).get("heroes", null) is Array:
		_heroes = (parsed as Dictionary)["heroes"]


func _hero_info(hero_id: String) -> Dictionary:
	for entry in _heroes:
		if entry is Dictionary and str((entry as Dictionary).get("id", "")) == hero_id:
			return entry
	return {}


func _hero_label(hero: Dictionary) -> String:
	var names: Array = []
	for ability in hero.get("abilities", []):
		if ability is Dictionary:
			names.append(str((ability as Dictionary).get("name", "")).to_upper())
	return "%s - %s" % [str(hero.get("name", hero.get("id", "HERO"))).to_upper(), " + ".join(names)]


func _build_controls() -> void:
	var copy_code := UiKit.make_button("COPY", "secondary", 8, 22, 58)
	_place(copy_code, 558, 30, 58, 22)
	add_child(copy_code)
	_wire_hover_focus(copy_code)
	copy_code.pressed.connect(_on_copy_code)
	_buttons["copy_code"] = copy_code

	var copy_link := UiKit.make_button("COPY LINK", "secondary", 8, 22, 86)
	_place(copy_link, 532, 69, 86, 22)
	add_child(copy_link)
	_wire_hover_focus(copy_link)
	copy_link.pressed.connect(_on_copy_link)
	_buttons["copy_link"] = copy_link

	_hero_box = Control.new()
	_hero_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_hero_box, 0, 0, 10, 10)
	add_child(_hero_box)

	_cpu_box = Control.new()
	_cpu_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_cpu_box, 0, 0, 10, 10)
	add_child(_cpu_box)

	var add_cpu_btn := UiKit.make_button("ADD CPU", "secondary", 8, 16, 94)
	_place(add_cpu_btn, 212, 102, 94, 16)
	add_child(add_cpu_btn)
	_wire_hover_focus(add_cpu_btn)
	add_cpu_btn.pressed.connect(_on_add_cpu_pressed)
	_buttons["add_cpu"] = add_cpu_btn

	var ready_btn := MenuStyle.make_menu_button("READY UP", 16, true, 170)
	_place(ready_btn, 20, 313, 170, 24)
	add_child(ready_btn)
	_wire_hover_focus(ready_btn)
	ready_btn.pressed.connect(_on_ready_pressed)
	_buttons["ready"] = ready_btn

	var start_btn := MenuStyle.make_menu_button("START MISSION", 16, true, 180)
	_place(start_btn, 240, 313, 180, 24)
	add_child(start_btn)
	_wire_hover_focus(start_btn)
	start_btn.pressed.connect(_on_start_pressed)
	_buttons["start"] = start_btn

	var leave_btn := MenuStyle.make_menu_button("LEAVE PARTY", 16, true, 150)
	_place(leave_btn, 480, 313, 150, 24)
	add_child(leave_btn)
	_wire_hover_focus(leave_btn)
	leave_btn.pressed.connect(_on_leave_pressed)
	_buttons["leave"] = leave_btn


func _repaint() -> void:
	if _chrome != null and is_instance_valid(_chrome):
		_chrome.queue_redraw()


func _show_error(text: String) -> void:
	_error_text = text
	_error_timer = 3.0
	_repaint()


func _on_server_error(_code: String, message: String) -> void:
	_show_error(message.to_upper())


func _on_connection_changed() -> void:
	_refresh()
	_repaint()


func _on_room_state(_room: Dictionary) -> void:
	_refresh()
	_repaint()


func _on_copy_code() -> void:
	var code := Net.invite_code()
	if code.is_empty():
		return
	Net.copy_to_clipboard(code)
	_copied_text = "CODE COPIED"
	_copied_timer = 2.0
	_repaint()


func _on_copy_link() -> void:
	var url := Net.invite_url()
	if url.is_empty():
		return
	Net.copy_to_clipboard(url)
	_copied_text = "INVITE LINK COPIED"
	_copied_timer = 2.0
	_repaint()


func _on_ready_pressed() -> void:
	var local := Net.local_player()
	if local.is_empty():
		return
	Net.set_ready(not bool(local.get("ready", false)))


func _on_start_pressed() -> void:
	Net.start_mission()


func _on_add_cpu_pressed() -> void:
	Net.add_cpu("")


func _on_leave_pressed() -> void:
	Net.leave_party()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		Net.leave_party()
		get_viewport().set_input_as_handled()


func _hero_owner(hero_id: String) -> Dictionary:
	for entry in Net.room.get("players", []):
		if entry is Dictionary and str((entry as Dictionary).get("heroId", "")) == hero_id:
			return entry
	return {}


func _refresh() -> void:
	if Net.room.is_empty():
		if _hero_box != null and is_instance_valid(_hero_box):
			for child in _hero_box.get_children():
				child.queue_free()
			_hero_buttons = {}
		return
	_rebuild_hero_buttons()
	_rebuild_cpu_buttons()
	var local := Net.local_player()
	var ready := bool(local.get("ready", false))
	var ready_btn: Button = _buttons.get("ready", null)
	if ready_btn != null and is_instance_valid(ready_btn):
		ready_btn.text = "CANCEL READY" if ready else "READY UP"
		UiKit.style_button(ready_btn, "menu")
		# Ready is shown in the gold highlight colour, like a focused menu item.
		ready_btn.add_theme_color_override("font_color", UiKit.COLOR_GOLD_LIGHT if ready else Color("f2ead8"))
	var start_btn: Button = _buttons.get("start", null)
	var connected := Net.status == "connected"
	var is_host := Net.is_host()
	var all_ready := Net.everyone_ready()
	if start_btn != null and is_instance_valid(start_btn):
		start_btn.disabled = not (is_host and all_ready and connected)
		UiKit.style_button(start_btn, "menu")
	# Phase 10: the host can add a CPU companion while the lobby has a free seat.
	var add_btn: Button = _buttons.get("add_cpu", null)
	if add_btn != null and is_instance_valid(add_btn):
		var seats_used: int = (Net.room.get("players", []) as Array).size()
		add_btn.visible = str(Net.room.get("state", "")) == "lobby" and is_host and connected and seats_used < int(Net.room.get("maxPlayers", 4))
	# Hint line.
	if not connected:
		_hint_text = "RECONNECTING TO THE SERVER..."
		_hint_color = UiKit.COLOR_AMBER
	elif not is_host:
		_hint_text = "WAITING FOR THE HOST TO START..." if all_ready else "WAITING FOR ALL PLAYERS TO BE READY..."
		_hint_color = UiKit.COLOR_MUTED
	elif all_ready:
		_hint_text = "EVERYONE IS READY - START THE MISSION!"
		_hint_color = UiKit.COLOR_GREEN
	else:
		_hint_text = "WAITING FOR ALL PLAYERS TO BE READY..."
		_hint_color = UiKit.COLOR_AMBER


func _rebuild_hero_buttons() -> void:
	if _hero_box == null or not is_instance_valid(_hero_box):
		return
	for child in _hero_box.get_children():
		_hero_box.remove_child(child)
		child.queue_free()
	_hero_buttons = {}
	var local := Net.local_player()
	var my_hero := str(local.get("heroId", ""))
	var count := mini(_heroes.size(), HERO_ROWS)
	for i in count:
		var hero: Dictionary = _heroes[i]
		var hero_id := str(hero.get("id", ""))
		var owner := _hero_owner(hero_id)
		var is_mine := hero_id == my_hero
		var taken_by_other := not owner.is_empty() and not is_mine
		var label := _hero_label(hero)
		if is_mine:
			label += " (YOU)"
		elif taken_by_other:
			label += " (TAKEN)"
		var btn := MenuStyle.make_menu_button(label, 8, true, 264)
		_place(btn, 348, 122 + i * 34, 264, 28)
		btn.disabled = taken_by_other
		if is_mine:
			btn.add_theme_color_override("font_color", UiKit.COLOR_GOLD_LIGHT)
		_hero_box.add_child(btn)
		_wire_hover_focus(btn)
		btn.pressed.connect(func() -> void: Net.select_hero(hero_id))
		_hero_buttons[hero_id] = btn


## Phase 10: the host sees a REMOVE button in every CPU companion row.
func _rebuild_cpu_buttons() -> void:
	if _cpu_box == null or not is_instance_valid(_cpu_box):
		return
	for child in _cpu_box.get_children():
		_cpu_box.remove_child(child)
		child.queue_free()
	_cpu_buttons = {}
	if Net.room.is_empty() or not Net.is_host() or str(Net.room.get("state", "")) != "lobby":
		return
	var players: Array = Net.room.get("players", [])
	for slot in mini(players.size(), MAX_SLOTS):
		var p: Dictionary = players[slot]
		if not bool(p.get("isCpu", false)):
			continue
		var cpu_id := str(p.get("id", ""))
		var btn := UiKit.make_button("REMOVE", "secondary", 8, 16, 74)
		_place(btn, 232, 136.0 + slot * 44.0 + 5.0, 74, 16)
		btn.pressed.connect(func() -> void: Net.remove_cpu(cpu_id))
		_cpu_box.add_child(btn)
		_wire_hover_focus(btn)
		_cpu_buttons[cpu_id] = btn


## Co-op first-camp fix: a party with no healer and a free seat gets a tip
## under the hero list (the host's ADD CPU fills empty seats with a CPU hero).
func _party_needs_healer() -> bool:
	var players: Array = Net.room.get("players", [])
	if players.is_empty():
		return false
	if players.size() >= int(Net.room.get("maxPlayers", 4)):
		return false
	for entry in players:
		if entry is Dictionary and str((entry as Dictionary).get("heroId", "")) == "healer":
			return false
	return true


func _hero_tip_text() -> String:
	if not _party_needs_healer():
		return "PICK OR CHANGE YOUR HERO BEFORE THE START"
	if Net.is_host():
		return "NO HEALER YET - PICK HEALER OR ADD CPU"
	return "NO HEALER YET - HOST CAN PICK HEALER OR ADD CPU"


func _short_invite_url() -> String:
	var url := Net.invite_url()
	if url.length() > 68:
		return url.substr(0, 36) + "..." + url.substr(url.length() - 28)
	return url


func _draw_chrome(ci: CanvasItem) -> void:
	UiKit.draw_text(ci, "PARTY LOBBY", Vector2(16, 8), 24, UiKit.COLOR_GOLD, true, true, 3, Color("2a1608"), Vector2(2, 2))
	var net_line := ""
	var net_color := UiKit.COLOR_MUTED
	match Net.status:
		"connected":
			net_line = "ONLINE"
			net_color = UiKit.COLOR_GREEN
			if Net.latency_ms >= 0.0:
				net_line += " - PING %d MS" % int(round(Net.latency_ms))
			net_line += " - SERVER AUTHORITATIVE"
		"connecting":
			net_line = "CONNECTING..."
			net_color = UiKit.COLOR_AMBER
		"reconnecting":
			net_line = "RECONNECTING..."
			net_color = UiKit.COLOR_AMBER
		_:
			net_line = "OFFLINE"
			net_color = UiKit.COLOR_RED
	UiKit.draw_text(ci, net_line, Vector2(18, 38), 8, net_color, false, false, 0, Color.TRANSPARENT, Vector2.ZERO)

	# Room code panel.
	UiKit.draw_panel(ci, Rect2(404, 6, 220, 56), UiKit.COLOR_PANEL, UiKit.COLOR_PANEL_BORDER, true, true)
	var pulse := 0.5 + 0.5 * sin(_time * 3.6)
	UiKit.draw_text(ci, "ROOM CODE", Vector2(414, 13), 8, UiKit.COLOR_MUTED)
	UiKit.draw_text(ci, Net.invite_code() if not Net.invite_code().is_empty() else "------", Vector2(414, 27), 24, UiKit.COLOR_GOLD_LIGHT, true)
	ci.draw_rect(Rect2(606, 16, 6, 6), Color(1.0, 0.86, 0.45, 0.3 + 0.65 * pulse))

	# Invite link row.
	UiKit.draw_panel(ci, Rect2(16, 66, 608, 28), Color("0a1526"), UiKit.COLOR_PANEL_BORDER, false, false, false)
	UiKit.draw_text(ci, "INVITE LINK", Vector2(24, 76), 8, UiKit.COLOR_GOLD)
	UiKit.draw_text(ci, _short_invite_url(), Vector2(110, 76), 8, UiKit.COLOR_TEXT, false, false, 0, Color.TRANSPARENT, Vector2.ZERO)
	if not _copied_text.is_empty():
		UiKit.draw_text_right(ci, _copied_text, 528, 76, 8, UiKit.COLOR_GREEN, true)

	# Players panel.
	UiKit.draw_panel(ci, Rect2(16, 100, 300, 212), UiKit.COLOR_PANEL, UiKit.COLOR_PANEL_BORDER, true, true)
	var players: Array = Net.room.get("players", [])
	UiKit.draw_text(ci, "PLAYERS %d / %d" % [players.size(), int(Net.room.get("maxPlayers", 4))], Vector2(26, 108), 8, UiKit.COLOR_GOLD, true)
	for slot in MAX_SLOTS:
		var row_y := 136.0 + slot * 44.0
		var row_rect := Rect2(24, row_y, 284, 40)
		if slot >= players.size():
			ci.draw_rect(row_rect, Color("0a1526"))
			ci.draw_rect(row_rect, UiKit.COLOR_PANEL_BORDER, false, 1.0)
			ci.draw_rect(Rect2(29, row_y + 4, 34, 34), Color("22344f"), false, 1.0)
			UiKit.draw_text(ci, "EMPTY SLOT - WAITING FOR A PLAYER", Vector2(68, row_y + 15), 8, UiKit.COLOR_MUTED)
			continue
		var p: Dictionary = players[slot]
		var pid := str(p.get("id", ""))
		var is_me := pid == Net.player_id
		var is_cpu := bool(p.get("isCpu", false))
		var connected := bool(p.get("connected", false))
		var ready := bool(p.get("ready", false))
		var is_host := bool(p.get("isHost", false))
		var bg := Color("14243c") if is_me else (Color("0c1a2e") if is_cpu else Color("0a1526"))
		ci.draw_rect(row_rect, bg)
		ci.draw_rect(row_rect, UiKit.COLOR_GOLD if is_me else (Color("2c4a72") if is_cpu else UiKit.COLOR_PANEL_BORDER), false, 1.0)
		# Phase 9: hero portrait, cropped 1:1 from the idle frame.
		var portrait := _portrait_for(str(p.get("heroId", "")))
		var prect := Rect2(29.0, row_y + 4.0, 32.0, 32.0)
		ci.draw_rect(prect.grow(1.0), (UiKit.COLOR_GOLD if is_me else (Color("3a5f96") if is_cpu else Color("2b4468"))) if connected else Color("1a2a44"))
		ci.draw_rect(prect, Color("0a1526"))
		if portrait["texture"] != null:
			ci.draw_texture_rect_region(portrait["texture"], prect, portrait["region"], Color(1, 1, 1, 1.0 if connected else 0.45))
		else:
			UiKit.draw_text_centered(ci, "?", 45.0, row_y + 16.0, 12, UiKit.COLOR_MUTED, true)
		var name_text := str(p.get("name", "PLAYER"))
		if is_me:
			name_text += " (YOU)"
		UiKit.draw_text(ci, name_text.substr(0, 22).to_upper(), Vector2(68, row_y + 7), 8, UiKit.COLOR_CREAM if connected else UiKit.COLOR_MUTED, true)
		var hero := _hero_info(str(p.get("heroId", "")))
		var hero_text := str(hero.get("name", p.get("heroId", "-"))).to_upper()
		UiKit.draw_text(ci, "HERO: %s" % hero_text.substr(0, 22), Vector2(68, row_y + 23), 8, UiKit.COLOR_TEXT if connected else UiKit.COLOR_MUTED)
		# Badges on the right side of the row.
		var badge_x := 300.0
		if is_cpu:
			# The host sees the REMOVE button in this row instead of the CPU badge.
			if not (Net.is_host() and connected):
				var cw: float = UiKit.text_size("CPU", 8, true).x
				var crect := Rect2(badge_x - cw - 9.0, row_y + 3.0, cw + 9.0, 14.0)
				ci.draw_rect(crect, Color(0.12, 0.2, 0.32, 0.95))
				ci.draw_rect(crect, Color("5a8fd0"), false, 1.0)
				UiKit.draw_text_right(ci, "CPU", badge_x - 4.5, row_y + 6, 8, Color("b8d8ff"), true)
		elif is_host:
			var hw: float = UiKit.text_size("HOST", 8, true).x
			var hrect := Rect2(badge_x - hw - 9.0, row_y + 3.0, hw + 9.0, 14.0)
			ci.draw_rect(hrect, Color(0.35, 0.26, 0.08, 0.95))
			ci.draw_rect(hrect, UiKit.COLOR_GOLD, false, 1.0)
			UiKit.draw_text_right(ci, "HOST", badge_x - 4.5, row_y + 6, 8, UiKit.COLOR_GOLD_LIGHT, true)
		if is_cpu:
			# The host's REMOVE button sits in this corner; other players see READY.
			if not (Net.is_host() and connected):
				UiKit.draw_text_right(ci, "READY", badge_x, row_y + 23, 8, Color(0.45, 0.9, 0.55, 0.72 + 0.28 * pulse), true)
				ci.draw_rect(Rect2(badge_x - 46.0, row_y + 26.0, 4, 4), Color(0.45, 0.9, 0.55, 0.6 + 0.4 * pulse))
		elif not connected:
			UiKit.draw_text_right(ci, "RECONNECTING...", badge_x, row_y + 23, 8, Color(UiKit.COLOR_AMBER.r, UiKit.COLOR_AMBER.g, UiKit.COLOR_AMBER.b, 0.5 + 0.5 * pulse), true)
		elif ready:
			UiKit.draw_text_right(ci, "READY", badge_x, row_y + 23, 8, Color(0.45, 0.9, 0.55, 0.72 + 0.28 * pulse), true)
			ci.draw_rect(Rect2(badge_x - 46.0, row_y + 26.0, 4, 4), Color(0.45, 0.9, 0.55, 0.6 + 0.4 * pulse))
		else:
			UiKit.draw_text_right(ci, "NOT READY", badge_x, row_y + 23, 8, UiKit.COLOR_MUTED)
		# Connection status pip on the portrait corner.
		var dot_color := UiKit.COLOR_GREEN if connected else UiKit.COLOR_AMBER
		var dot_a := (0.55 + 0.45 * pulse) if connected else (0.35 + 0.65 * absf(sin(_time * 6.0)))
		ci.draw_rect(Rect2(55, row_y + 29, 8, 8), Color("0a1526"))
		ci.draw_rect(Rect2(57, row_y + 31, 4, 4), Color(dot_color.r, dot_color.g, dot_color.b, dot_a))

	# Hero picker panel.
	UiKit.draw_panel(ci, Rect2(324, 100, 300, 212), UiKit.COLOR_PANEL, UiKit.COLOR_PANEL_BORDER, true, true)
	UiKit.draw_text(ci, "SELECT YOUR HERO", Vector2(334, 108), 8, UiKit.COLOR_GOLD, true)
	UiKit.draw_text(ci, _hero_tip_text(), Vector2(334, 298), 8, UiKit.COLOR_AMBER if _party_needs_healer() else UiKit.COLOR_MUTED)
	# The selected hero row carries the main-menu highlight at rest.
	var local := Net.local_player()
	var mine_btn: Button = _hero_buttons.get(str(local.get("heroId", "")), null)
	if mine_btn != null and is_instance_valid(mine_btn):
		var mr := mine_btn.get_global_rect()
		ci.draw_rect(Rect2(mr.position.x - 12.0, mr.position.y + 4.0, mr.size.x + 18.0, mr.size.y - 10.0), Color(MenuStyle.BAND_COLOR.r, MenuStyle.BAND_COLOR.g, MenuStyle.BAND_COLOR.b, 0.10))
		ci.draw_rect(Rect2(mr.position.x - 12.0, mr.position.y + 4.0, 2.0, mr.size.y - 10.0), Color(UiKit.COLOR_GOLD_LIGHT.r, UiKit.COLOR_GOLD_LIGHT.g, UiKit.COLOR_GOLD_LIGHT.b, 0.8))
		UiKit.draw_pixel_diamond(ci, Vector2(mr.position.x - 17.0, mr.position.y + mr.size.y * 0.5), UiKit.COLOR_GOLD, 2)

	# Footer strip (same as the main menu): version left, status centre, hints right.
	MenuStyle.draw_footer(ci, "ESC: LEAVE   F11: FULLSCREEN")
	var hint := _hint_text
	var hint_col := _hint_color
	if not _error_text.is_empty():
		hint = _error_text
		hint_col = UiKit.COLOR_RED
	UiKit.draw_text_centered(ci, hint.substr(0, 52), 320, 345, 8, hint_col, true)


func _draw_focus_layer(ci: CanvasItem) -> void:
	var buttons: Array = [_buttons.get("ready", null), _buttons.get("start", null), _buttons.get("leave", null), _buttons.get("add_cpu", null)]
	buttons.append_array(_hero_buttons.values())
	buttons.append_array(_cpu_buttons.values())
	MenuStyle.draw_focus_for(ci, buttons, _time)


func get_debug_state() -> Dictionary:
	var local := Net.local_player()
	var players := []
	for entry in Net.room.get("players", []):
		if entry is Dictionary:
			var p: Dictionary = entry
			var hero := _hero_info(str(p.get("heroId", "")))
			players.append({
				"id": p.get("id", ""), "name": p.get("name", ""), "heroId": p.get("heroId", ""),
				"heroName": hero.get("name", ""), "ready": p.get("ready", false),
				"connected": p.get("connected", false), "isHost": p.get("isHost", false),
				"isCpu": p.get("isCpu", false),
			})
	var taken := {}
	for entry in Net.room.get("players", []):
		if entry is Dictionary and str((entry as Dictionary).get("id", "")) != Net.player_id:
			taken[str((entry as Dictionary).get("heroId", ""))] = true
	return {
		"view": "lobby",
		"roomCode": Net.invite_code(),
		"inviteUrl": Net.invite_url(),
		"inviteUrlShown": _short_invite_url(),
		"roomState": Net.room.get("state", ""),
		"hostId": Net.room.get("hostId", ""),
		"isHost": Net.is_host(),
		"you": {"playerId": Net.player_id, "heroId": local.get("heroId", ""), "ready": local.get("ready", false)},
		"players": players,
		"heroesTakenByOthers": taken.keys(),
		"hint": _hint_text,
		"heroTip": _hero_tip_text(),
		"error": _error_text,
		"copied": _copied_text,
		"buttons": _button_rects(_buttons),
		"heroButtons": _button_rects(_hero_buttons),
		"cpuButtons": _button_rects(_cpu_buttons),
		"seatsFree": maxi(0, int(Net.room.get("maxPlayers", 4)) - (Net.room.get("players", []) as Array).size()),
		"net": Net.get_debug_state(),
		"time": _time,
		"pulse": 0.5 + 0.5 * sin(_time * 3.6),
		"portraits": _portraits_debug(),
	}


func _portraits_debug() -> Dictionary:
	var out := {}
	for entry in _heroes:
		if entry is Dictionary:
			var hid := str((entry as Dictionary).get("id", ""))
			var pr := _portrait_for(hid)
			out[hid] = {
				"source": pr["source"], "path": pr["path"],
				"x": (pr["region"] as Rect2).position.x, "y": (pr["region"] as Rect2).position.y,
				"w": (pr["region"] as Rect2).size.x, "h": (pr["region"] as Rect2).size.y,
				"texture": (pr["texture"] != null),
			}
	return out
