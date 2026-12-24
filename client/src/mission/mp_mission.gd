extends Node2D

## Phase 5 - online cooperative mission view.
##
## The authoritative Node server simulates the mission (movement, attacks,
## abilities, enemies, civilians, loot, revives, mission state) and sends 20 Hz
## snapshots. This view:
##   - sends local input intentions at 30 Hz through the Net autoload;
##   - predicts the local hero's movement / jump locally (mirrors the server
##     rules) and reconciles against the authoritative position when it drifts;
##   - interpolates remote players, enemies and civilians with a 100 ms delay
##     from the snapshot buffer, and extrapolates projectiles;
##   - renders sprites, the procedural stage, effects and the HUD;
##   - shows the mission result overlay (Mission Failed / Mission Complete)
##     with Retry Mission and Return to Main Menu.

signal navigate(screen_name: String, payload: Dictionary)

const MpWorld := preload("res://src/mission/mp_world.gd")
const MpFx := preload("res://src/mission/mp_fx.gd")
const HeroSpriteScript := preload("res://src/core/hero_sprite.gd")
const EnemySpriteScript := preload("res://src/core/enemy_sprite.gd")
const CivilianSpriteScript := preload("res://src/core/civilian_sprite.gd")
const CameraRigScript := preload("res://src/gameplay/camera_rig.gd")
const TerrainScript := preload("res://src/combat/terrain.gd")
const ActorScale := preload("res://src/core/actor_scale.gd")
const BossCutsceneOverlay := preload("res://src/ui/boss_cutscene_overlay.gd")

const JUMP_SPEED := 330.0
const GRAVITY := 1200.0
const HERO_HALF_WIDTH := 10.0
const BUFFER_KEEP := 0.7
const MAX_EXTRAPOLATION := 0.06
const VIEW_W := 640.0
const VIEW_H := 360.0
## The HUD canvas redraws at most this often, and only when something it
## shows has changed (see _hud_signature).
const HUD_REDRAW_HZ := 20.0

var _pending_start: Dictionary = {}
var start: Dictionary = {}
var active := false
var width := 2600.0
var ground_y := 320.0
var local_id := ""
var clock := 0.0
var render_delay := 0.1
var latest_snap_time := 0.0
var last_snapshot_clock := -10.0
var snapshot_count := 0
var events_seen := 0

var heroes_data := {}
var enemies_data := {}
var civilians_data := {}

var players := {}
var enemies := {}
var civilians := {}
var containers: Array = []
var pickups: Array = []
var pickup_birth := {}
var projectiles: Array = []
var areas: Array = []
var waves: Array = []
var you := {}
var mission_state := {}
# Co-op safety nets: checkpoint of the current section and the help active in this attempt.
var checkpoint_info := {}
var last_events: Array = []
# Full Mission 1 boss bar: true while the boss (tier "boss") is alive on screen.
var _boss_bar_visible := false

# Local prediction.
var local_render := Vector2.ZERO
var local_pos_valid := false
var local_pred := Vector2.ZERO
var local_server := Vector2.ZERO
var local_server_y := 0.0
var local_vy := 0.0
var local_on_ground := true
var local_ground_y := 320.0
var local_drop_ignore_y := -1.0e9
var local_move_speed := 250.0
var local_facing := 1
## Local aim point in world space (mouse cursor or scripted test aim); the
## local Archer points the bow at it.
var local_aim_world := Vector2.ZERO
var _jump_latch := false
var _dbg_crouching := false

# Ability aiming mode (R), dash prediction and block state.
var ability_armed := false
# Phone / tablet: seconds left to keep the armed touch aim on an ability cast that
# was just requested. The server merges the input packets of one tick (edges are
# OR-merged) and casts with the aim of the LAST packet of that tick, so the armed
# aim must be sent for a few packets after the ability press, not only with it.
var _touch_cast_aim := 0.0
var _dash_latch := false
var _dash_time := 0.0
var _dash_cd := 0.0
var _dash_dir_x := 1.0
var _dash_speed := 0.0
var _rules_cache := {}

# Level terrain (solids, stairs, one-way decks) from the encounter layout;
# mirrors the server's authoritative Terrain for local movement prediction.
var terrain = null

# Being revived (local player is downed and a teammate is helping).
var being_revived_progress := 0.0
var _being_revived_by := ""
var _being_revived_started := 0.0

# Scene nodes.
var world: Node2D = null
var actors: Node2D = null
var fx: Node2D = null
var camera: Camera2D = null
var hud_layer: CanvasLayer = null
var hud: Control = null
## The online HUD is drawn into an off-screen 640 x 360 viewport and shown as
## one cached texture (see _request_hud_redraw). `hud` stays the parent of the
## real HUD buttons so input is unchanged.
var _hud_viewport: SubViewport = null
var _hud_canvas: Control = null
var hud_cache: TextureRect = null
## Hurt vignette on its own layer (see _update_hurt_vignette).
var _hurt_layer: CanvasLayer = null
var _hurt_vignette: Control = null
var _hurt_shown := false
var local_node: Node2D = null

# Overlays / HUD state.
var results: Dictionary = {}
var result_overlay := false
## Phase 6: Next Mission confirm vote (multiplayer). `next_status` is the last
## server mission.next_status; `next_flow` is the client-side progression view
## (confirmed list, allConfirmed, coming soon) fed by those messages.
var next_status: Dictionary = {}
var next_flow: MissionProgression = null
var next_pending := false
var confirm_leave := false
## Boss arrival cutscene: the overlay while it plays, and whether this client
## already told the server (mission.boss_cutscene) that it is ready for the fight
## in the current hold (snapshot mission.bossIntro.active).
var _boss_cutscene_overlay: CanvasLayer = null
var _boss_cutscene_sent := false
## Which boss cutscene the overlay is showing: "arrival" or "defeat".
var _boss_cutscene_kind := ""
## True once the boss defeat cutscene has played in this mission.
var _defeat_cutscene_done := false
var _toasts: Array = []
var _hud_accum := 0.0
var _hud_sig := ""
var _hurt_flash := 0.0
var _local_hurt := 0.0
var _hint_text := ""
var _buttons := {}
var _dbg_move_axis := 0
var _dbg_holds_revive := false
var _dbg_blocked := false
var _dbg_frozen := false
var _dbg_downed := false
var _dbg_input_locked := false


func setup(payload: Dictionary) -> void:
	var pending: Variant = payload.get("start", {})
	if pending is Dictionary:
		_pending_start = pending


func _ready() -> void:
	_load_data()
	world = MpWorld.new()
	world.name = "World"
	add_child(world)
	world.arena = self
	world.width = width
	world.ground_y = ground_y

	actors = Node2D.new()
	actors.name = "Actors"
	add_child(actors)

	fx = MpFx.new()
	fx.name = "Fx"
	add_child(fx)
	fx.arena = self

	camera = CameraRigScript.new()
	camera.name = "CameraRig"
	add_child(camera)
	camera.configure(Rect2(0.0, 0.0, width, VIEW_H), Settings.camera_zoom)

	# Hurt vignette outside the cached HUD: it fades at frame rate without
	# forcing a HUD redraw. Layer 5 is above the world and below the HUD (10).
	_hurt_layer = CanvasLayer.new()
	_hurt_layer.name = "HurtLayer"
	_hurt_layer.layer = 5
	add_child(_hurt_layer)
	_hurt_vignette = Control.new()
	_hurt_vignette.name = "HurtVignette"
	_hurt_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hurt_vignette.position = Vector2.ZERO
	_hurt_vignette.size = Vector2(VIEW_W, VIEW_H)
	_hurt_vignette.visible = false
	_hurt_vignette.draw.connect(_draw_hurt_vignette)
	_hurt_layer.add_child(_hurt_vignette)

	hud_layer = CanvasLayer.new()
	hud_layer.name = "HudLayer"
	hud_layer.layer = 10
	add_child(hud_layer)
	_hud_viewport = SubViewport.new()
	_hud_viewport.name = "HudViewport"
	_hud_viewport.size = Vector2i(int(VIEW_W), int(VIEW_H))
	_hud_viewport.transparent_bg = true
	_hud_viewport.disable_3d = true
	_hud_viewport.gui_disable_input = true
	_hud_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_hud_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_hud_viewport)
	_hud_canvas = Control.new()
	_hud_canvas.name = "HudCanvas"
	_hud_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_canvas.draw.connect(_draw_hud.bind(_hud_canvas))
	_hud_viewport.add_child(_hud_canvas)
	_hud_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	hud_cache = TextureRect.new()
	hud_cache.name = "HudCache"
	hud_cache.texture = _hud_viewport.get_texture()
	hud_cache.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hud_cache.stretch_mode = TextureRect.STRETCH_SCALE
	hud_cache.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hud_cache.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(hud_cache)
	hud_cache.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	hud = Control.new()
	hud.name = "Hud"
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_hud_buttons()

	Net.mission_started.connect(_on_mission_started)
	Net.snapshot_received.connect(_on_snapshot)
	Net.mission_result_received.connect(_on_result)
	Net.mission_next_status_received.connect(_on_next_status)
	Net.weekly_best_received.connect(_on_weekly_best)
	Net.connection_changed.connect(_on_connection_changed)
	next_flow = MissionProgression.new()

	var initial := _pending_start
	if initial.is_empty() and not Net.start_payload.is_empty():
		initial = Net.start_payload
	if not initial.is_empty():
		_begin(initial)
	elif not Net.last_result.is_empty():
		# Resumed directly into the results screen (no mission.start needed).
		results = Net.last_result
		result_overlay = true
		if not Net.last_next_status.is_empty():
			next_status = Net.last_next_status
			next_flow.apply_remote_status(next_status)
		_refresh_buttons()


func _load_data() -> void:
	var hero_list: Variant = _read_json("res://data/heroes.json").get("heroes", [])
	if hero_list is Array:
		for entry in hero_list:
			if entry is Dictionary:
				heroes_data[str((entry as Dictionary).get("id", ""))] = entry
	var enemy_list: Variant = _read_json("res://data/enemies.json").get("enemies", [])
	if enemy_list is Array:
		for entry in enemy_list:
			if entry is Dictionary:
				enemies_data[str((entry as Dictionary).get("id", ""))] = entry
	var civ_list: Variant = _read_json("res://data/civilians.json").get("types", [])
	if civ_list is Array:
		for entry in civ_list:
			if entry is Dictionary:
				civilians_data[str((entry as Dictionary).get("id", ""))] = entry


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}


# ---------------------------------------------------------------------------
# HUD buttons (result overlay + leave confirm)
# ---------------------------------------------------------------------------

func _build_hud_buttons() -> void:
	var retry_btn := UiKit.make_button("RETRY MISSION", "primary", 16, 30, 260)
	_place_hud(retry_btn, 190, 226, 260, 30)
	retry_btn.pressed.connect(_on_retry_pressed)
	hud.add_child(retry_btn)
	_buttons["retry"] = retry_btn

	var menu_btn := UiKit.make_button("RETURN TO MAIN MENU", "secondary", 16, 30, 260)
	_place_hud(menu_btn, 190, 262, 260, 30)
	menu_btn.pressed.connect(_on_menu_pressed)
	hud.add_child(menu_btn)
	_buttons["menu"] = menu_btn

	# Phase 6: NEXT MISSION (every connected player must confirm).
	var next_btn := UiKit.make_button("NEXT MISSION", "primary", 16, 30, 260)
	_place_hud(next_btn, 190, 190, 260, 30)
	next_btn.pressed.connect(_on_next_mission_pressed)
	hud.add_child(next_btn)
	_buttons["next"] = next_btn

	# In-game menu (ESC / MENU button): RESUME GAME, SETTINGS, SEND FEEDBACK,
	# LEAVE MISSION. Online play has no pause: the party keeps playing while
	# the menu is open.
	var keep_btn := UiKit.make_button("RESUME GAME", "primary", 16, 29, 200)
	_place_hud(keep_btn, 220, 130, 200, 29)
	keep_btn.pressed.connect(_on_keep_playing_pressed)
	hud.add_child(keep_btn)
	_buttons["keep_playing"] = keep_btn

	var cfg_btn := UiKit.make_button("SETTINGS", "secondary", 16, 29, 200)
	_place_hud(cfg_btn, 220, 163, 200, 29)
	cfg_btn.pressed.connect(_on_settings_pressed)
	hud.add_child(cfg_btn)
	_buttons["settings"] = cfg_btn

	# SEND FEEDBACK (2026-12-23): opens the feedback form over the mission.
	var fb_btn := UiKit.make_button("SEND FEEDBACK", "secondary", 16, 29, 200)
	_place_hud(fb_btn, 220, 196, 200, 29)
	fb_btn.pressed.connect(_on_feedback_pressed)
	hud.add_child(fb_btn)
	_buttons["feedback"] = fb_btn

	var leave_btn := UiKit.make_button("LEAVE MISSION", "secondary", 16, 29, 200)
	_place_hud(leave_btn, 220, 229, 200, 29)
	leave_btn.pressed.connect(_on_leave_confirm_pressed)
	hud.add_child(leave_btn)
	_buttons["leave_mission"] = leave_btn

	# In-mission audio toggles under the net pill: MUSIC ON/OFF and SFX ON/OFF.
	# No keyboard focus (Space is Jump), so a click or tap is the only way to press them.
	for pair in [["music", 456.0], ["sfx", 548.0]]:
		var mute_btn := UiKit.make_button("", "secondary", 8, 17, 86)
		mute_btn.focus_mode = Control.FOCUS_NONE
		mute_btn.pressed.connect(_on_mute_pressed.bind(str(pair[0])))
		# Add to the tree first: a Button clamps its size to the theme minimum
		# when it is outside the tree, which would make it full size.
		hud.add_child(mute_btn)
		_place_hud(mute_btn, float(pair[1]), 30, 86, 17)
		_buttons["mute_" + str(pair[0])] = mute_btn

	# SETTINGS (full settings menu over the mission) and MENU (the in-game menu)
	# under the audio toggles. No keyboard focus here either.
	var hud_settings := UiKit.make_button("SETTINGS", "secondary", 8, 17, 86)
	hud_settings.focus_mode = Control.FOCUS_NONE
	hud_settings.pressed.connect(_on_settings_pressed)
	hud.add_child(hud_settings)
	_place_hud(hud_settings, 456, 50, 86, 17)
	_buttons["settings_hud"] = hud_settings
	var hud_menu := UiKit.make_button("MENU", "secondary", 8, 17, 86)
	hud_menu.focus_mode = Control.FOCUS_NONE
	hud_menu.pressed.connect(_on_menu_button_pressed)
	hud.add_child(hud_menu)
	_place_hud(hud_menu, 548, 50, 86, 17)
	_buttons["open_menu"] = hud_menu
	_refresh_mute_buttons()
	_refresh_buttons()


func _place_hud(control: Control, x: float, y: float, w: float, h: float) -> void:
	control.position = Vector2(x, y)
	control.size = Vector2(w, h)


func _next_success() -> bool:
	return result_overlay and str(results.get("result", "")) == "success"


func _coming_soon() -> bool:
	return _next_success() and bool(next_status.get("comingSoon", false))


func _refresh_mute_buttons() -> void:
	for kind in ["music", "sfx"]:
		var mute_btn: Button = _buttons.get("mute_" + kind, null)
		if mute_btn == null or not is_instance_valid(mute_btn):
			continue
		var muted: bool = Settings.is_muted(kind)
		mute_btn.text = "%s %s" % ["MUSIC" if kind == "music" else "SFX", "OFF" if muted else "ON"]
		UiKit.style_button(mute_btn, "capture" if muted else "secondary")


func _on_mute_pressed(kind: String) -> void:
	Settings.toggle_muted(kind)
	_refresh_mute_buttons()


func _refresh_buttons() -> void:
	for kind in ["music", "sfx"]:
		var mute_btn: Button = _buttons.get("mute_" + kind, null)
		if mute_btn != null and is_instance_valid(mute_btn):
			mute_btn.visible = not result_overlay and not confirm_leave
	for key in ["settings_hud", "open_menu"]:
		var hud_btn: Button = _buttons.get(key, null)
		if hud_btn != null and is_instance_valid(hud_btn):
			hud_btn.visible = active and not result_overlay and not confirm_leave
	var connected := Net.status == "connected"
	var retry_btn: Button = _buttons.get("retry", null)
	if retry_btn != null and is_instance_valid(retry_btn):
		retry_btn.visible = result_overlay
		retry_btn.disabled = not connected
		UiKit.style_button(retry_btn, "primary" if connected and (not _next_success() or _coming_soon()) else "secondary")
	var next_btn: Button = _buttons.get("next", null)
	if next_btn != null and is_instance_valid(next_btn):
		# NEXT MISSION is offered after a successful mission until the server
		# reports MORE MISSIONS COMING SOON (then only replay / menu remain).
		next_btn.visible = _next_success() and not _coming_soon()
		next_btn.disabled = not connected or next_pending or bool(next_status.get("allConfirmed", false))
		next_btn.text = "NEXT MISSION" if not next_pending else "NEXT MISSION..."
		UiKit.style_button(next_btn, "primary" if not next_btn.disabled else "secondary")
	var menu_btn: Button = _buttons.get("menu", null)
	if menu_btn != null and is_instance_valid(menu_btn):
		menu_btn.visible = result_overlay
	for key in ["leave_mission", "keep_playing", "settings", "feedback"]:
		var overlay_btn: Button = _buttons.get(key, null)
		if overlay_btn != null and is_instance_valid(overlay_btn):
			overlay_btn.visible = confirm_leave and not result_overlay


func _on_connection_changed() -> void:
	_refresh_buttons()


func _on_retry_pressed() -> void:
	if Net.status == "connected":
		next_status = {}
		next_pending = false
		Net.retry_mission()


## Phase 6: this player confirms NEXT MISSION. The button locks after the
## press (no duplicate requests from this client); the server answers with
## mission.next_status listing who has confirmed so far.
func _on_next_mission_pressed() -> void:
	if not _next_success() or _coming_soon():
		return
	if Net.status != "connected" or next_pending or bool(next_status.get("allConfirmed", false)):
		return
	Net.allow_next_confirm()
	if Net.confirm_next_mission():
		next_pending = true
		_refresh_buttons()
		_request_hud_redraw()


func _on_next_status(status: Dictionary) -> void:
	next_status = status
	if next_flow == null:
		next_flow = MissionProgression.new()
	next_flow.apply_remote_status(status)
	if str(status.get("requestedBy", "")) == Net.player_id or bool(status.get("duplicate", false)) or bool(status.get("allConfirmed", false)):
		next_pending = false
	if bool(status.get("comingSoon", false)):
		_toast(MissionProgression.COMING_SOON_TITLE, UiKit.COLOR_GOLD_LIGHT)
	_refresh_buttons()
	_request_hud_redraw()


func _on_menu_pressed() -> void:
	Net.disconnect_from_server()
	go("main_menu")


func _on_leave_confirm_pressed() -> void:
	_set_menu_open(false)
	Net.leave_party()


func _on_keep_playing_pressed() -> void:
	_set_menu_open(false)


## Opens or closes the in-game menu (RESUME GAME / SETTINGS / LEAVE MISSION).
func _set_menu_open(open: bool) -> void:
	if confirm_leave == open:
		return
	confirm_leave = open
	_refresh_buttons()
	var keep_btn: Button = _buttons.get("keep_playing", null)
	if keep_btn != null and is_instance_valid(keep_btn):
		if open:
			keep_btn.grab_focus()
		else:
			keep_btn.release_focus()
	_request_hud_redraw()


## MENU HUD button: same as ESC.
func _on_menu_button_pressed() -> void:
	if not active or result_overlay or confirm_leave or _boss_cutscene_active():
		return
	_set_menu_open(true)


## SETTINGS (HUD button or in-game menu): open the full settings menu over the
## running mission. Online play has no pause, so the mission keeps running
## behind the menu; BACK / ESC closes it and returns to the game.
func _on_settings_pressed() -> void:
	if not active or result_overlay:
		return
	navigate.emit("settings", {"overlay": true})


## SEND FEEDBACK (in-game menu, 2026-12-23): opens the feedback form over the
## running mission. Online play has no pause, so the party keeps playing while
## the form is open; BACK / ESC closes it.
func _on_feedback_pressed() -> void:
	if not active or result_overlay:
		return
	navigate.emit("feedback", {"overlay": true})


## App calls this when an overlay (settings / feedback) closes: if the in-game
## menu is still open, RESUME GAME takes keyboard focus back.
func on_overlay_closed() -> void:
	if confirm_leave and not result_overlay:
		var keep_btn: Button = _buttons.get("keep_playing", null)
		if keep_btn != null and is_instance_valid(keep_btn) and keep_btn.visible:
			keep_btn.grab_focus()


## Compact facts for feedback and automatic error reports (App.feedback_context).
func feedback_state() -> Dictionary:
	var enemy_alive := 0
	for key in enemies:
		var e: Variant = enemies[key]
		if e is Dictionary and bool((e as Dictionary).get("alive", true)):
			enemy_alive += 1
	return {
		"missionId": str(start.get("missionId", "")),
		"missionPhase": "online",
		"missionActive": active,
		"onlinePlayers": players.size(),
		"enemies": enemy_alive,
		"snapshots": snapshot_count,
		"missionClock": snappedf(clock, 0.1),
		"renderDelay": snappedf(render_delay, 0.001),
		"resultOverlay": result_overlay,
		"inOverlay": confirm_leave,
		"checkpoint": checkpoint_info,
	}


func go(screen_name: String, payload: Dictionary = {}) -> void:
	navigate.emit(screen_name, payload)


func _toast(text: String, color: Color = UiKit.COLOR_CREAM) -> void:
	_toasts.append({"text": text, "color": color, "t": 0.0, "ttl": 3.4})
	if _toasts.size() > 8:
		_toasts.pop_front()


# ---------------------------------------------------------------------------
# Mission start
# ---------------------------------------------------------------------------

func _on_mission_started(start_msg: Dictionary) -> void:
	var same_mission := str(start.get("missionId", "")) == str(start_msg.get("missionId", "")) and int(start.get("seed", 0)) == int(start_msg.get("seed", 0))
	# A drop-in rejoin comes back with a new player id: rebuild the view for the new hero.
	var new_player := local_id != "" and not str(Net.player_id).is_empty() and str(Net.player_id) != local_id
	if not active or not same_mission or new_player:
		_begin(start_msg)
	else:
		Net.begin_input_stream()


func _free_boss_cutscene() -> void:
	if _boss_cutscene_overlay != null and is_instance_valid(_boss_cutscene_overlay):
		_boss_cutscene_overlay.queue_free()
	_boss_cutscene_overlay = null


func _boss_cutscene_active() -> bool:
	return _boss_cutscene_overlay != null and is_instance_valid(_boss_cutscene_overlay) and _boss_cutscene_overlay.is_active()


## Boss arrival cutscene from encounters.json -> boss.cutscene ({} when none).
func _boss_cutscene() -> Dictionary:
	return _boss_cutscene_entry("cutscene")


## Boss defeat cutscene from encounters.json -> boss.defeatCutscene ({} when none).
func _boss_defeat_cutscene() -> Dictionary:
	return _boss_cutscene_entry("defeatCutscene")


func _boss_cutscene_entry(key: String) -> Dictionary:
	var enc: Dictionary = HeroData.encounter_for_mission(str(start.get("missionId", "")), str(start.get("encounterId", "")))
	var bcfg: Variant = enc.get("boss", {})
	if bcfg is Dictionary:
		var cut: Variant = (bcfg as Dictionary).get(key, {})
		if cut is Dictionary and str((cut as Dictionary).get("video", "")) != "":
			return cut
	return {}


func _start_boss_cutscene_overlay(cut: Dictionary, kind: String) -> void:
	_free_boss_cutscene()
	_boss_cutscene_kind = kind
	_boss_cutscene_overlay = BossCutsceneOverlay.new()
	_boss_cutscene_overlay.name = "BossCutscene"
	_boss_cutscene_overlay.setup(cut)
	_boss_cutscene_overlay.finished.connect(_on_boss_cutscene_finished)
	add_child(_boss_cutscene_overlay)


func _show_boss_cutscene() -> void:
	if _boss_cutscene_overlay != null or _boss_cutscene_sent:
		return
	var cut := _boss_cutscene()
	if cut.is_empty():
		# No cutscene data for this encounter: ready up at once.
		_boss_cutscene_sent = true
		Net.send_boss_cutscene_done()
		return
	_start_boss_cutscene_overlay(cut, "arrival")


func _on_boss_cutscene_finished(_state: String) -> void:
	var kind := _boss_cutscene_kind
	_boss_cutscene_kind = ""
	_free_boss_cutscene()
	if kind == "defeat":
		# The defeat video is over: show the Mission Complete / Failed screen.
		_show_result_overlay(str(results.get("result", "")) == "success")
		return
	_boss_cutscene_sent = true
	Net.send_boss_cutscene_done()


func _boss_cutscene_debug() -> Dictionary:
	var out := {}
	if _boss_cutscene_overlay != null and is_instance_valid(_boss_cutscene_overlay):
		out = _boss_cutscene_overlay.get_debug_state()
	out["sent"] = _boss_cutscene_sent
	out["kind"] = _boss_cutscene_kind
	out["defeatDone"] = _defeat_cutscene_done
	return out


func _clear_actors() -> void:
	if actors != null and is_instance_valid(actors):
		for child in actors.get_children():
			actors.remove_child(child)
			child.queue_free()
	players.clear()
	enemies.clear()
	civilians.clear()
	containers.clear()
	pickups.clear()
	pickup_birth.clear()
	projectiles.clear()
	areas.clear()
	waves.clear()
	last_events.clear()
	last_snapshot_clock = -10.0
	local_node = null


func _begin(start_msg: Dictionary) -> void:
	start = start_msg.duplicate(true)
	_clear_actors()
	if fx != null and is_instance_valid(fx):
		fx.clear_all()
	if camera != null and is_instance_valid(camera):
		camera.clear_shake()
	_hud_accum = 1.0
	width = float(start.get("width", 2600.0))
	ground_y = float(start.get("groundY", 320.0))
	render_delay = clampf(float(start.get("interpolationDelayMs", 100.0)) / 1000.0, 0.0, 0.5)
	local_id = str(Net.player_id)
	if local_id.is_empty():
		var plist: Array = start.get("players", [])
		if not plist.is_empty() and plist[0] is Dictionary:
			local_id = str((plist[0] as Dictionary).get("id", ""))
	world.width = width
	world.ground_y = ground_y
	you = {}
	mission_state = {"state": "active", "banditsAlive": 0, "wavesTotal": 0, "wavesCleared": 0, "rescued": 0, "totalCivilians": 0, "checkpoint": null}
	checkpoint_info = {}
	var cp_start: Variant = start.get("checkpoint", null)
	if cp_start is Dictionary:
		checkpoint_info = cp_start
	results = {}
	result_overlay = false
	_boss_bar_visible = false
	_free_boss_cutscene()
	_boss_cutscene_sent = false
	_boss_cutscene_kind = ""
	_defeat_cutscene_done = false
	next_status = {}
	next_pending = false
	confirm_leave = false
	_toasts.clear()
	_hurt_flash = 0.0
	_update_hurt_vignette()
	_local_hurt = 0.0
	_being_revived_by = ""
	_being_revived_started = 0.0
	being_revived_progress = 0.0
	snapshot_count = 0
	events_seen = 0
	latest_snap_time = 0.0
	_jump_latch = false
	local_vy = 0.0
	local_on_ground = true
	local_ground_y = ground_y
	local_drop_ignore_y = -1.0e9
	local_pos_valid = false
	_load_terrain(str(start.get("encounterId", "")))

	var plist2: Array = start.get("players", [])
	for entry in plist2:
		if not entry is Dictionary:
			continue
		var p: Dictionary = entry
		var pid := str(p.get("id", ""))
		var hero_id := str(p.get("heroId", "archer"))
		var spawn := Vector2(float(p.get("x", float(start.get("heroSpawnX", 120.0)))), ground_y)
		var node: Node2D = _spawn_hero_node(hero_id, spawn)
		var view := _new_hero_view(pid, str(p.get("name", "PLAYER")), hero_id, node)
		view["x"] = spawn.x
		view["y"] = spawn.y
		view["render_pos"] = spawn
		players[pid] = view
		if pid == local_id:
			local_node = node
			local_render = spawn
			local_pred = spawn
			local_server = spawn
			local_server_y = spawn.y
			local_pos_valid = true
			players[pid]["facing"] = 1
	if camera != null and is_instance_valid(camera):
		camera.configure(Rect2(0.0, 0.0, width, VIEW_H), Settings.camera_zoom)
	if local_node != null:
		# The camera follows the local hero only. Remote allies stay in the world draw.
		camera.set_targets([local_node], true)
	if local_node == null:
		# The welcome (with our player id) can arrive just after the mission.start on a
		# resumed session; the local hero is adopted as soon as the id is known.
		if not _resolve_local():
			local_id = ""
			local_node = null
			local_pos_valid = false
	if world != null and is_instance_valid(world):
		world.queue_redraw()
	active = true
	ability_armed = false
	_touch_cast_aim = 0.0
	_dash_latch = false
	_dash_time = 0.0
	_dash_cd = 0.0
	_refresh_buttons()
	Net.begin_input_stream()
	Audio.play_music("combat")
	Audio.play_ambience("forest")
	if bool(start.get("rejoined", false)):
		# Mid-mission rejoin (page reload, reconnect or drop-in): the hero is back beside the party.
		_toast("REJOINED THE MISSION - %s" % str(start.get("missionName", "FOREST ROAD")).to_upper(), UiKit.COLOR_GOLD_LIGHT)
	elif not checkpoint_info.is_empty():
		# Co-op safety net: this attempt restarted at the current section checkpoint.
		_toast("RESTARTED AT CHECKPOINT - %s" % str(checkpoint_info.get("sectionName", "SECTION")).to_upper(), UiKit.COLOR_GOLD_LIGHT)
		if int(checkpoint_info.get("enemyHpPercent", 100)) < 100 or int(checkpoint_info.get("bonusPotions", 0)) > 0:
			_toast("SOFT RETRY HELP: ENEMY HEALTH %d%%  +%d POTION" % [int(checkpoint_info.get("enemyHpPercent", 100)), int(checkpoint_info.get("bonusPotions", 0))], Color("8de08a"))
	else:
		_toast("MISSION STARTED - %s" % str(start.get("missionName", "FOREST ROAD")).to_upper(), UiKit.COLOR_GOLD)


## Balance rules (stamina, block, dash tuning) for local prediction.
func _balance_rules() -> Dictionary:
	if _rules_cache.is_empty():
		var rules: Variant = _read_json("res://data/balance.json").get("rules", {})
		if rules is Dictionary:
			_rules_cache = rules
	return _rules_cache


## Adopts the local hero once Net.player_id is known and present in the mission.
func _resolve_local() -> bool:
	var pid := str(Net.player_id)
	if pid == "" or not players.has(pid):
		return false
	local_id = pid
	var view: Dictionary = players[pid]
	local_node = view["node"]
	var sp: Vector2 = view.get("render_pos", Vector2.ZERO)
	local_render = sp
	local_server = sp
	local_server_y = sp.y
	if not local_pos_valid:
		local_pred = sp
		local_pos_valid = true
	if camera != null and is_instance_valid(camera):
		camera.set_targets([local_node], true)
	return true


## World point the local Archer aims at.
func aim_world_point() -> Vector2:
	return local_aim_world


func _spawn_hero_node(hero_id: String, at: Vector2) -> Node2D:
	var node: Node2D = HeroSpriteScript.new()
	actors.add_child(node)
	node.load_hero(hero_id, ActorScale.SCALE)
	node.position = at
	return node


func _new_hero_view(pid: String, pname: String, hero_id: String, node: Node2D) -> Dictionary:
	return {
		"id": pid, "name": pname, "heroId": hero_id, "node": node, "sprite": node,
		"x": node.position.x, "y": node.position.y, "render_pos": node.position,
		"facing": 1, "hp": 1.0, "maxHp": 1.0, "mana": 0.0, "maxMana": 1.0,
		"alive": true, "downed": false, "onGround": true, "connected": true,
		"shield": 0.0, "potions": 0, "moveSpeed": 250.0, "anim": "idle",
		"frozen": false, "stunned": false, "slowPercent": 0.0,
		"buffs": [], "cooldowns": {}, "buffer": [],
		"cast_ability": "", "oneshot": "", "oneshot_t": 0.0, "last_anim_played": "",
	}


func _new_enemy_view(e: Dictionary) -> Dictionary:
	var enemy_id := str(e.get("enemyId", ""))
	var def: Dictionary = enemies_data.get(enemy_id, {})
	var node: Node2D = EnemySpriteScript.new()
	actors.add_child(node)
	var sprite_def: Variant = def.get("sprite", {})
	if not sprite_def is Dictionary:
		sprite_def = {}
	node.load_enemy(enemy_id, sprite_def, ActorScale.SCALE)
	var pos := Vector2(float(e.get("x", 0.0)), float(e.get("y", ground_y)))
	node.position = pos
	return {
		"id": str(e.get("id", "")), "enemyId": enemy_id, "name": str(e.get("name", "BANDIT")),
		"visualHeight": float((sprite_def as Dictionary).get("visualHeight", 64.0)) * ActorScale.SCALE,
		"node": node, "sprite": node, "x": pos.x, "y": pos.y, "render_pos": pos,
		"facing": int(e.get("facing", -1)), "hp": float(e.get("hp", 1.0)), "maxHp": float(e.get("maxHp", 1.0)),
		"alive": bool(e.get("alive", true)), "state": str(e.get("state", "")), "anim": str(e.get("anim", "idle")),
		"telegraph": 0.0, "pendingAttack": false, "pendingKind": "", "attackRadius": 0.0,
		"frozen": false, "stunned": false, "buffs": [], "buffer": [],
		"dead_t": 0.0, "was_alive": true, "last_anim_played": "",
	}


func _new_civilian_view(c: Dictionary) -> Dictionary:
	var role_name := str(c.get("role", "villager"))
	var node: Node2D = CivilianSpriteScript.new()
	actors.add_child(node)
	node.load_role(role_name, ActorScale.SCALE)
	var pos := Vector2(float(c.get("x", 0.0)), float(c.get("y", ground_y)))
	node.position = pos
	return {
		"id": str(c.get("id", "")), "name": str(c.get("name", "CIVILIAN")), "role": role_name,
		"node": node, "sprite": node, "x": pos.x, "y": pos.y, "render_pos": pos,
		"state": str(c.get("state", "tied")), "phase": str(c.get("phase", "")),
		"ropeHp": float(c.get("ropeHp", 0.0)), "ropeMax": float(c.get("ropeMax", 0.0)),
		"indicator": bool(c.get("indicator", false)), "anim": str(c.get("anim", "")),
		"claims": c.get("claims", []), "claimedBy": str(c.get("claimedBy", "")),
		"reward": c.get("reward", null), "buffer": [], "last_anim_played": "",
	}


# ---------------------------------------------------------------------------
# Snapshots
# ---------------------------------------------------------------------------

func _push_buffer(view: Dictionary, t: float, x: float, y: float) -> void:
	var buffer: Array = view["buffer"]
	buffer.append({"t": t, "x": x, "y": y})
	while buffer.size() > 16:
		buffer.pop_front()
	while buffer.size() > 2 and float(buffer[1]["t"]) < t - BUFFER_KEEP:
		buffer.pop_front()


func _on_snapshot(snap: Dictionary) -> void:
	if not active:
		if start.is_empty() and not Net.start_payload.is_empty():
			_begin(Net.start_payload)
		else:
			return
	snapshot_count += 1
	latest_snap_time = float(snap.get("time", 0.0))
	last_snapshot_clock = clock
	var you_msg: Variant = snap.get("you", {})
	you = you_msg if you_msg is Dictionary else {}
	var mission_msg: Variant = snap.get("mission", {})
	if mission_msg is Dictionary:
		mission_state = mission_msg
		var cp_snap: Variant = mission_state.get("checkpoint", null)
		if cp_snap is Dictionary:
			checkpoint_info = cp_snap
		# Boss arrival: the server holds the fight while the cutscene video plays.
		var boss_intro: Variant = mission_state.get("bossIntro", {})
		var hold_active := boss_intro is Dictionary and bool((boss_intro as Dictionary).get("active", false))
		if hold_active:
			_show_boss_cutscene()
		elif not _boss_cutscene_active():
			# Hold over (or none): a later hold shows the cutscene again.
			_boss_cutscene_sent = false

	# Players.
	var players_snap: Variant = snap.get("players", [])
	var seen_players := {}
	if players_snap is Array:
		for entry in players_snap:
			if not entry is Dictionary:
				continue
			var p: Dictionary = entry
			var pid := str(p.get("id", ""))
			seen_players[pid] = true
			var px := float(p.get("x", 0.0))
			var py := float(p.get("y", ground_y))
			if not players.has(pid):
				var hero_id_new := str(p.get("heroId", "archer"))
				var node_new: Node2D = _spawn_hero_node(hero_id_new, Vector2(px, py))
				var created := _new_hero_view(pid, str(p.get("name", "PLAYER")), hero_id_new, node_new)
				created["x"] = px
				created["y"] = py
				created["render_pos"] = Vector2(px, py)
				players[pid] = created
			var view: Dictionary = players[pid]
			view["name"] = str(p.get("name", view.get("name", "PLAYER")))
			view["x"] = px
			view["y"] = py
			view["facing"] = int(p.get("facing", 1))
			view["hp"] = float(p.get("hp", 0.0))
			view["maxHp"] = float(p.get("maxHp", 1.0))
			view["mana"] = float(p.get("mana", 0.0))
			view["maxMana"] = float(p.get("maxMana", 1.0))
			view["alive"] = bool(p.get("alive", true))
			view["downed"] = bool(p.get("downed", false))
			view["onGround"] = bool(p.get("onGround", true))
			view["connected"] = bool(p.get("connected", true))
			view["shield"] = float(p.get("shield", 0.0))
			view["potions"] = int(p.get("potions", 0))
			view["moveSpeed"] = float(p.get("moveSpeed", 250.0))
			view["anim"] = str(p.get("anim", "idle"))
			view["frozen"] = bool(p.get("frozen", false))
			view["stunned"] = bool(p.get("stunned", false))
			view["slowPercent"] = float(p.get("slowPercent", 0.0))
			view["stamina"] = float(p.get("stamina", 0.0))
			view["maxStamina"] = float(p.get("maxStamina", 1.0))
			view["blocking"] = bool(p.get("blocking", false))
			view["dashing"] = bool(p.get("dashing", false))
			var buffs_val: Variant = p.get("buffs", [])
			view["buffs"] = buffs_val if buffs_val is Array else []
			var cds_val: Variant = p.get("cooldowns", {})
			view["cooldowns"] = cds_val if cds_val is Dictionary else {}
			_push_buffer(view, latest_snap_time, px, py)
	# Remove hero views of players who are no longer in the mission (left or grace ended).
	for old_pid in players.keys():
		if seen_players.has(old_pid):
			continue
		var old_view: Dictionary = players[old_pid]
		var old_node: Variant = old_view.get("node", null)
		if old_node != null and is_instance_valid(old_node):
			old_node.queue_free()
		if old_pid == local_id:
			local_node = null
			local_pos_valid = false
		players.erase(old_pid)
	# Local hero state (adopt the local id when it arrives after the mission start).
	if local_id == "" or local_node == null or not players.has(local_id):
		_resolve_local()
	if local_id != "" and players.has(local_id) and local_node != null:
		var lview: Dictionary = players[local_id]
		local_server = Vector2(float(lview["x"]), float(lview["y"]))
		local_server_y = float(lview["y"])
		local_move_speed = float(lview["moveSpeed"])
		local_facing = int(lview["facing"])
		_reconcile_local(lview)

	# Enemies.
	var enemies_snap: Variant = snap.get("enemies", [])
	if enemies_snap is Array:
		for entry in enemies_snap:
			if not entry is Dictionary:
				continue
			var e: Dictionary = entry
			var eid := str(e.get("id", ""))
			var ex := float(e.get("x", 0.0))
			var ey := float(e.get("y", ground_y))
			if not enemies.has(eid):
				enemies[eid] = _new_enemy_view(e)
			var ev: Dictionary = enemies[eid]
			var alive_now := bool(e.get("alive", true))
			if bool(ev["was_alive"]) and not alive_now:
				var enode: Node2D = ev["node"]
				if enode.has_method("hold_last"):
					enode.hold_last("die")
				else:
					enode.play("die", true)
				ev["dead_t"] = 0.0
			ev["was_alive"] = alive_now
			ev["alive"] = alive_now
			ev["name"] = str(e.get("name", ev.get("name", "BANDIT")))
			ev["x"] = ex
			ev["y"] = ey
			ev["facing"] = int(e.get("facing", -1))
			ev["hp"] = float(e.get("hp", 0.0))
			ev["maxHp"] = float(e.get("maxHp", 1.0))
			ev["state"] = str(e.get("state", ""))
			ev["anim"] = str(e.get("anim", "idle"))
			ev["telegraph"] = float(e.get("telegraph", 0.0))
			ev["pendingAttack"] = bool(e.get("pendingAttack", false))
			ev["pendingKind"] = str(e.get("pendingKind", ""))
			ev["attackRadius"] = float(e.get("attackRadius", 0.0))
			ev["frozen"] = bool(e.get("frozen", false))
			ev["stunned"] = bool(e.get("stunned", false))
			var eb: Variant = e.get("buffs", [])
			ev["buffs"] = eb if eb is Array else []
			ev["wave"] = int(e.get("wave", 0))
			ev["tier"] = str(e.get("tier", ""))
			_push_buffer(ev, latest_snap_time, ex, ey)

	# Civilians.
	var civilians_snap: Variant = snap.get("civilians", [])
	if civilians_snap is Array:
		for entry in civilians_snap:
			if not entry is Dictionary:
				continue
			var c: Dictionary = entry
			var cid := str(c.get("id", ""))
			var cx := float(c.get("x", 0.0))
			var cy := float(c.get("y", ground_y))
			if not civilians.has(cid):
				civilians[cid] = _new_civilian_view(c)
			var cv: Dictionary = civilians[cid]
			cv["name"] = str(c.get("name", cv.get("name", "CIVILIAN")))
			cv["x"] = cx
			cv["y"] = cy
			cv["state"] = str(c.get("state", "tied"))
			cv["phase"] = str(c.get("phase", ""))
			cv["ropeHp"] = float(c.get("ropeHp", 0.0))
			cv["ropeMax"] = float(c.get("ropeMax", 0.0))
			cv["indicator"] = bool(c.get("indicator", false))
			cv["anim"] = str(c.get("anim", ""))
			cv["claims"] = c.get("claims", [])
			cv["claimedBy"] = str(c.get("claimedBy", ""))
			cv["reward"] = c.get("reward", null)
			_push_buffer(cv, latest_snap_time, cx, cy)

	# Containers / pickups / projectiles / areas / waves.
	var ct_snap: Variant = snap.get("containers", [])
	containers = ct_snap if ct_snap is Array else []
	var pk_snap: Variant = snap.get("pickups", [])
	pickups = pk_snap if pk_snap is Array else []
	var live_ids := {}
	for pk in pickups:
		if pk is Dictionary:
			var pk_id := str((pk as Dictionary).get("id", ""))
			live_ids[pk_id] = true
			if not pickup_birth.has(pk_id):
				pickup_birth[pk_id] = clock
	for old_id in pickup_birth.keys():
		if not live_ids.has(old_id):
			pickup_birth.erase(old_id)
	var pr_snap: Variant = snap.get("projectiles", [])
	projectiles = pr_snap if pr_snap is Array else []
	var ar_snap: Variant = snap.get("areas", [])
	areas = ar_snap if ar_snap is Array else []
	var wv_snap: Variant = snap.get("waves", [])
	waves = wv_snap if wv_snap is Array else []

	# Revive mirror for the downed local player.
	var helper := str(you.get("beingRevivedBy", ""))
	if helper != _being_revived_by:
		_being_revived_by = helper
		_being_revived_started = clock
		being_revived_progress = 0.0

	# Events.
	var evs: Variant = snap.get("events", [])
	if evs is Array:
		for ev in evs:
			if ev is Dictionary:
				_handle_event(ev as Dictionary)


## Builds the prediction copy of the encounter terrain from the local data
## pack (same shared/data/encounters.json the server loads).
func _load_terrain(encounter_id: String) -> void:
	var data: Dictionary = _read_json("res://data/encounters.json")
	var chosen: Dictionary = {}
	for entry in data.get("encounters", []):
		if entry is Dictionary and (str(entry.get("id", "")) == encounter_id or chosen.is_empty()):
			chosen = entry
			if str(entry.get("id", "")) == encounter_id:
				break
	terrain = TerrainScript.new()
	terrain.ground_y = ground_y
	terrain.load_from_encounter(chosen)
	if terrain.is_empty():
		terrain = null
	if world != null and is_instance_valid(world):
		world.terrain = terrain
		world.width = width
		world.ground_y = ground_y
		world.reset_backdrop()


func _reconcile_local(view: Dictionary) -> void:
	if not local_pos_valid:
		local_pred = local_server
		local_ground_y = local_server.y
		local_pos_valid = true
		return
	if bool(view.get("downed", false)):
		# Downed: the server pins the body to the ground.
		local_pred = local_server
		local_vy = 0.0
		local_on_ground = true
		local_ground_y = local_server.y
		local_drop_ignore_y = -1.0e9
		return
	var dx := absf(local_pred.x - local_server.x)
	if dx > 64.0:
		# Big divergence (server correction, stun, respawn): snap to authority.
		local_pred.x = local_server.x
	if absf(local_pred.y - local_server.y) > 48.0:
		local_pred.y = local_server.y
		local_vy = 0.0
		local_on_ground = bool(view.get("onGround", true))
		local_drop_ignore_y = -1.0e9
		if local_on_ground:
			local_ground_y = local_server.y
		elif terrain != null:
			var below: float = terrain.floor_below(local_pred.x, local_pred.y)
			if not is_nan(below):
				local_ground_y = below


# ---------------------------------------------------------------------------
# Events -> FX / toasts
# ---------------------------------------------------------------------------

func _event_pos(ev: Dictionary) -> Vector2:
	var pos: Variant = ev.get("position", null)
	if pos is Dictionary:
		var d: Dictionary = pos
		return Vector2(float(d.get("x", 0.0)), float(d.get("y", 0.0)))
	return Vector2.ZERO


func _reason_text(reason: String) -> String:
	match reason:
		"cooldown":
			return "ABILITY ON COOLDOWN"
		"mana":
			return "NOT ENOUGH MANA"
		"downed":
			return "YOU ARE DOWNED"
		"casting":
			return "ALREADY CASTING"
		"blocking", "blocked":
			return "CANNOT CAST WHILE BLOCKING"
		"frozen":
			return "FROZEN"
		"stunned":
			return "STUNNED"
		"stamina":
			return "NOT ENOUGH STAMINA"
		"dashing":
			return "DASHING"
		"no_potions":
			return "NO POTIONS LEFT"
		"full_hp":
			return "ALREADY AT FULL HP"
		"already_claimed":
			return "SOMEONE ELSE IS RESCUING THIS CIVILIAN"
		"not_ready_freed":
			return "CIVILIAN IS NOT READY YET"
		"not_waiting":
			return "CUT THE ROPES FIRST"
		"out_of_range":
			return "TOO FAR AWAY"
		"no_player":
			return "NO TARGET"
		"released":
			return "REVIVE CANCELLED"
		"damaged":
			return "REVIVE INTERRUPTED BY DAMAGE"
		"target_revived":
			return "TARGET WAS REVIVED BY A TEAMMATE"
		"target_lost":
			return "REVIVE INTERRUPTED"
		"left":
			return "REVIVE INTERRUPTED - TARGET LEFT"
		"disconnected":
			return "REVIVE INTERRUPTED - TARGET DISCONNECTED"
		_:
			return ""


func _handle_event(ev: Dictionary) -> void:
	events_seen += 1
	var type := str(ev.get("type", ""))
	var pos := _event_pos(ev)
	if last_events.size() > 40:
		last_events.pop_front()
	var brief := {"type": type}
	for key in ["target_id", "source_id", "playerId", "caster_id", "owner_id", "ability_id", "amount", "reason", "name", "civilianId", "pickupId", "waveId", "targetName", "playerName", "hp_after", "slot", "tick", "healed_count", "affected", "position", "radius"]:
		if ev.has(key):
			brief[key] = ev[key]
	last_events.append(brief)
	var local_view: Dictionary = players.get(local_id, {})
	_audio_event(ev)
	if type == "damage" and bool(ev.get("blocked", false)):
		fx.add_number(pos + Vector2(0.0, -80.0), "BLOCKED", Color("8fe0ff"))
		return
	match type:
		"damage":
			var target_id := str(ev.get("target_id", ""))
			var amount := int(round(float(ev.get("amount", 0.0))))
			var crit := bool(ev.get("crit", false))
			var is_hero_target := players.has(target_id)
			var is_local_target := target_id == local_id
			if is_local_target:
				_local_hurt = 0.22
				_hurt_flash = 0.3
				if camera != null:
					camera.add_shake(0.4 if crit else 0.25)
			if players.has(target_id):
				fx.add_number(pos + Vector2(0.0, -80.0), "-%d" % amount, Color("ff6b5e"), crit)
				var pv: Dictionary = players[target_id]
				if not bool(pv.get("downed", false)):
					pv["oneshot"] = "hurt"
					pv["oneshot_t"] = 0.22
			elif enemies.has(target_id):
				fx.add_number(pos + Vector2(0.0, -86.0), "-%d" % amount, Color("ffe6a3"), crit)
				var ev2: Dictionary = enemies[target_id]
				var enode: Node2D = ev2["node"]
				if bool(ev2.get("alive", true)) and str(ev2.get("state", "")) != "attack":
					if ev2.get("sprite") != null and (ev2["sprite"] as Object).has_method("has_anim") and (ev2["sprite"] as Object).call("has_anim", "hurt"):
						(ev2["sprite"] as Object).call("play", "hurt", true)
			else:
				fx.add_number(pos + Vector2(0.0, -60.0), "-%d" % amount, Color("ffe6a3"), crit)
			if float(ev.get("absorbed", 0.0)) > 0.0:
				fx.add_number(pos + Vector2(10.0, -98.0), "SHIELD", Color("9fe2ff"))
		"heal":
			var amount_h := int(round(float(ev.get("amount", 0.0))))
			if amount_h > 0:
				fx.add_number(pos + Vector2(0.0, -84.0), "+%d" % amount_h, Color("8de08a"))
			fx.add_ring(pos, 30.0, Color(0.55, 0.9, 0.55, 0.8), 0.4, 2.0)
		"downed":
			var target_d := str(ev.get("target_id", ""))
			if players.has(target_d):
				var dv: Dictionary = players[target_d]
				dv["downed"] = true
				var dname := str(dv.get("name", "TEAMMATE")).to_upper()
				if target_d == local_id:
					_toast("YOU ARE DOWNED - WAIT FOR A REVIVE OR A POTION", UiKit.COLOR_RED)
					if camera != null:
						camera.add_shake(0.75)
				else:
					_toast("%s IS DOWN! HOLD REVIVE NEAR THEM TO HELP" % dname, UiKit.COLOR_RED)
				fx.add_ring(pos, 44.0, Color(1.0, 0.35, 0.3, 0.9), 0.45, 3.0)
		"death":
			var target_k := str(ev.get("target_id", ""))
			if enemies.has(target_k):
				var kv: Dictionary = enemies[target_k]
				kv["alive"] = false
				if str(kv.get("tier", "")) == "boss" and camera != null:
					camera.add_shake(0.8)
				fx.add_burst(pos, Color("ffd27a"), 8, 130.0)
				fx.add_ring(pos, 30.0, Color(1.0, 0.85, 0.5, 0.8), 0.3, 2.0)
			elif players.has(target_k):
				# Inactive / removed hero.
				pass
		"revived":
			fx.add_number(pos + Vector2(0.0, -90.0), "REVIVED", Color("8de08a"))
			fx.add_ring(pos, 40.0, Color(0.55, 0.95, 0.55, 0.9), 0.5, 3.0)
		"revive_started":
			var pname := str(ev.get("playerName", "TEAMMATE")).to_upper()
			var tname := str(ev.get("targetName", "TEAMMATE")).to_upper()
			if str(ev.get("playerId", "")) == local_id:
				_toast("REVIVING %s - HOLD REVIVE FOR 10 SECONDS" % tname, Color("b9f7b9"))
			elif str(ev.get("targetId", "")) == local_id:
				_toast("%s IS REVIVING YOU - STAY CLOSE" % pname, Color("b9f7b9"))
			else:
				_toast("%s IS REVIVING %s" % [pname, tname], Color("b9f7b9"))
			fx.add_ring(pos, 30.0, Color(0.55, 0.95, 0.55, 0.8), 0.5, 2.0)
		"revive_blocked":
			if str(ev.get("playerId", "")) == local_id:
				var by_id := str(ev.get("byPlayerId", ""))
				var by_name := str((players[by_id] as Dictionary).get("name", "A TEAMMATE")).to_upper() if players.has(by_id) else "A TEAMMATE"
				_toast("%s IS ALREADY REVIVING THIS PLAYER" % by_name, UiKit.COLOR_AMBER)
		"revive_interrupted":
			if str(ev.get("playerId", "")) == local_id:
				var txt := _reason_text(str(ev.get("reason", "")))
				if txt != "":
					_toast(txt, UiKit.COLOR_AMBER)
		"revive_completed":
			var rp := str(ev.get("playerName", "TEAMMATE")).to_upper()
			var rt := str(ev.get("targetName", "TEAMMATE")).to_upper()
			_toast("%s REVIVED %s (+%d HP)" % [rp, rt, int(round(float(ev.get("hp_after", 0.0))))], Color("8de08a"))
			fx.add_ring(pos, 44.0, Color(0.55, 0.95, 0.55, 0.9), 0.5, 3.0)
		"potion_revive":
			var pp := str(ev.get("playerId", ""))
			var tp := str(ev.get("targetName", "TEAMMATE")).to_upper()
			var rname := str((players[pp] as Dictionary).get("name", "TEAMMATE")).to_upper() if players.has(pp) else "TEAMMATE"
			if pp == local_id:
				_toast("POTION REVIVE: %s IS BACK UP" % tp, Color("8de08a"))
			elif str(ev.get("targetId", "")) == local_id:
				_toast("%s REVIVED YOU WITH A POTION" % rname, Color("8de08a"))
			else:
				_toast("%s REVIVED %s WITH A POTION" % [rname, tp], Color("8de08a"))
			fx.add_number(pos + Vector2(0.0, -90.0), "POTION REVIVE", Color("8de08a"))
			fx.add_ring(pos, 44.0, Color(0.55, 0.95, 0.55, 0.9), 0.5, 3.0)
		"potion_used":
			var amount_p := int(round(float(ev.get("amount", 0.0))))
			fx.add_number(pos + Vector2(0.0, -84.0), "+%d" % amount_p, Color("8de08a"))
			fx.add_ring(pos, 30.0, Color(0.55, 0.9, 0.55, 0.8), 0.4, 2.0)
			if str(ev.get("playerId", "")) == local_id:
				_toast("POTION USED (+%d HP)" % amount_p, Color("8de08a"))
		"potion_failed":
			if str(ev.get("playerId", "")) == local_id:
				_toast(_reason_text(str(ev.get("reason", ""))), UiKit.COLOR_AMBER)
		"interact_failed":
			if str(ev.get("playerId", "")) == local_id:
				var itxt := _reason_text(str(ev.get("reason", "")))
				if itxt != "" and itxt != "NO TARGET":
					_toast(itxt, UiKit.COLOR_AMBER)
		"cast_failed":
			if str(ev.get("caster_id", "")) == local_id:
				var ftxt := _reason_text(str(ev.get("reason", "")))
				var aname := str(ev.get("ability_name", "")).to_upper()
				if ftxt != "" and str(ev.get("reason", "")) != "no_ability":
					_toast(("%s: %s" % [aname, ftxt]) if aname != "" else ftxt, UiKit.COLOR_AMBER)
		"cast_started":
			var caster := str(ev.get("caster_id", ""))
			if players.has(caster):
				var csv: Dictionary = players[caster]
				csv["cast_ability"] = str(ev.get("ability_id", ""))
			var col_s := str(ev.get("color", "#ffffff"))
			fx.add_ring(pos, 26.0, Color(col_s) if col_s.begins_with("#") else Color("ffd76a"), 0.3, 2.0)
		"cast_completed":
			var caster2 := str(ev.get("caster_id", ""))
			var ability_id := str(ev.get("ability_id", ""))
			var slot := ""
			if players.has(caster2):
				var cv2: Dictionary = players[caster2]
				cv2["cast_ability"] = ""
				var hero_def: Dictionary = heroes_data.get(str(cv2.get("heroId", "")), {})
				for ab in hero_def.get("abilities", []):
					if ab is Dictionary and str((ab as Dictionary).get("id", "")) == ability_id:
						slot = str((ab as Dictionary).get("inputSlot", ""))
				# One-shot attack / cast animation for remote observers and the local hero.
				var anim_name := "attack_primary"
				if slot != "primary" and str(ev.get("ability_kind", "")) != "projectile":
					anim_name = _cast_anim_name(cv2["sprite"], ability_id, slot)
					if anim_name == "":
						anim_name = "attack_primary"
				cv2["oneshot"] = anim_name
				cv2["oneshot_t"] = 0.26 if slot == "primary" else 0.4
			var ab_color := str(ev.get("color", "#ffd76a"))
			var col_c := Color(ab_color) if _valid_color(ab_color) else Color("ffd76a")
			var kind := str(ev.get("ability_kind", ""))
			if kind == "aoe_self" or kind == "area_heal" or kind == "self_buff" or kind == "ally_buff":
				var r := 100.0 if kind == "area_heal" else 70.0
				fx.add_ring(pos + Vector2(0.0, -40.0), r, Color(col_c.r, col_c.g, col_c.b, 0.75), 0.4, 3.0)
			elif slot == "primary":
				var aim_p: Variant = ev.get("aim_point", null)
				if aim_p is Dictionary:
					var ap: Vector2 = Vector2(float((aim_p as Dictionary).get("x", pos.x)), float((aim_p as Dictionary).get("y", pos.y)))
					var dir := (ap - pos)
					if dir.length() > 2.0:
						var facing_s := 1 if dir.x >= 0.0 else -1
						fx.add_slash(Vector2(pos.x, pos.y + 30.0), facing_s, 34.0, Color(col_c.r, col_c.g, col_c.b, 0.8), 0.16)
		"shield_applied":
			fx.add_ring(pos, 34.0, Color(0.62, 0.86, 1.0, 0.85), 0.45, 2.0)
			fx.add_number(pos + Vector2(0.0, -92.0), "SHIELD", Color("9fe2ff"))
			if str(ev.get("target_id", "")) == local_id:
				_toast("SHIELD ACTIVE", Color("9fe2ff"))
		"shield_broken":
			fx.add_number(pos + Vector2(0.0, -92.0), "SHIELD BROKEN", Color("9fe2ff"))
			fx.add_burst(pos, Color("9fe2ff"), 8, 120.0)
		"status_frozen":
			fx.add_number(pos + Vector2(0.0, -96.0), "FROZEN", Color("9fe2ff"))
		"status_stunned":
			fx.add_number(pos + Vector2(0.0, -96.0), "STUNNED", Color("ffe28a"))
		"status_slowed":
			fx.add_number(pos + Vector2(0.0, -96.0), "SLOWED", Color("b7c4d6"))
		"freeze_immune":
			fx.add_number(pos + Vector2(0.0, -96.0), "IMMUNE", Color("9fe2ff"))
		"buff_applied", "buff_refreshed":
			var bname := str(ev.get("name", ev.get("buff_name", "BUFF"))).to_upper()
			if str(ev.get("target_id", "")) == local_id and bname != "":
				_toast("BUFF: %s" % bname, UiKit.COLOR_GOLD_LIGHT)
		"rope_broken":
			fx.add_number(pos + Vector2(0.0, -80.0), "ROPE CUT!", Color("ffd76a"))
			fx.add_burst(pos, Color("e2b85b"), 9, 120.0)
		"rope_hit":
			fx.add_number(pos + Vector2(6.0, -70.0), "-%d" % int(round(float(ev.get("amount", 0.0)))), Color("ffb347"))
		"civilian_waiting":
			_toast("CIVILIAN FREED - PRESS INTERACT NEAR THEM TO RESCUE", Color("9fe2ff"))
			fx.add_ring(pos, 26.0, Color(0.65, 0.9, 1.0, 0.8), 0.4, 2.0)
		"civilian_freed":
			fx.add_ring(pos, 30.0, Color(0.65, 0.9, 1.0, 0.8), 0.45, 2.0)
		"reward_granted":
			var rew: Variant = ev.get("reward", null)
			if rew is Dictionary:
				var rw: Dictionary = rew
				var rname2 := str(rw.get("name", "REWARD")).to_upper()
				var rcolor := Color(str(rw.get("color", "#ffd76a"))) if _valid_color(str(rw.get("color", "#ffd76a"))) else Color("ffd76a")
				fx.add_number(pos + Vector2(0.0, -70.0), rname2, rcolor)
				if str(ev.get("playerId", "")) == local_id:
					_toast("REWARD: %s" % rname2, rcolor)
				else:
					var who := str((players[str(ev.get("playerId", ""))] as Dictionary).get("name", "TEAMMATE")).to_upper() if players.has(str(ev.get("playerId", ""))) else "TEAMMATE"
					_toast("%s RECEIVED: %s" % [who, rname2], rcolor)
		"civilian_rescued":
			pass
		"container_opened":
			var cname := str(ev.get("name", "CONTAINER")).to_upper()
			var opener := str(ev.get("openedBy", ev.get("playerId", "")))
			var who2 := str((players[opener] as Dictionary).get("name", "TEAMMATE")).to_upper() if players.has(opener) else "TEAMMATE"
			_toast("%s OPENED BY %s (%s)" % [cname, who2, str(ev.get("method", "")).to_upper()], UiKit.COLOR_GOLD_LIGHT)
			fx.add_burst(pos + Vector2(0.0, -16.0), Color("ffd27a"), 10, 140.0)
		"pickup_spawned":
			fx.add_ring(pos + Vector2(0.0, -10.0), 16.0, Color(1.0, 0.9, 0.6, 0.7), 0.3, 2.0)
		"pickup_collected":
			var pcol := Color(str(ev.get("color", "#ffd76a"))) if _valid_color(str(ev.get("color", "#ffd76a"))) else Color("ffd76a")
			var pname2 := str(ev.get("name", "ITEM")).to_upper()
			fx.add_number(pos + Vector2(0.0, -30.0), pname2, pcol)
			if str(ev.get("playerId", "")) == local_id:
				_toast("PICKED UP: %s" % pname2, pcol)
			else:
				var who3 := str((players[str(ev.get("playerId", ""))] as Dictionary).get("name", "TEAMMATE")).to_upper() if players.has(str(ev.get("playerId", ""))) else "TEAMMATE"
				_toast("%s PICKED UP: %s" % [who3, pname2], pcol)
		"enemy_spawned":
			pass
		"wave_armed":
			pass
		"wave_spawned":
			var count_w := int(ev.get("count", 0))
			if count_w > 0:
				_toast("BANDITS INCOMING - %d ENEMIES" % count_w, UiKit.COLOR_AMBER)
		"wave_cleared":
			_toast("WAVE CLEARED!", Color("8de08a"))
		"checkpoint_reached":
			# Co-op safety net: the party entered a new section; a wipe now restarts here.
			_toast("CHECKPOINT - %s" % str(ev.get("sectionName", "NEW SECTION")).to_upper(), UiKit.COLOR_GOLD_LIGHT)
		"mission_failed":
			_toast("MISSION FAILED", UiKit.COLOR_RED)
		"mission_success", "mission_completed":
			_toast("MISSION COMPLETE!", Color("8de08a"))
		"player_disconnected":
			_toast("%s DISCONNECTED - RECONNECT WINDOW OPEN" % str(ev.get("name", "PLAYER")).to_upper(), UiKit.COLOR_AMBER)
		"player_reconnected":
			_toast("%s RECONNECTED" % str(ev.get("name", "PLAYER")).to_upper(), Color("8de08a"))
		"player_rejoined":
			_toast("%s REJOINED THE MISSION" % str(ev.get("name", "PLAYER")).to_upper(), Color("8de08a"))
		"player_joined":
			_toast("%s JOINED THE MISSION" % str(ev.get("name", "PLAYER")).to_upper(), Color("8de08a"))
		"player_left":
			_toast("%s LEFT THE MISSION" % str(ev.get("name", "PLAYER")).to_upper(), UiKit.COLOR_AMBER)
		"potion_failed_other":
			pass
		_:
			pass
	var _unused := local_view


func _valid_color(hex: String) -> bool:
	return hex.begins_with("#") and (hex.length() == 7 or hex.length() == 9)


func _cast_anim_name(sprite: Variant, ability_id: String, slot: String) -> String:
	if sprite == null or not (sprite as Object).has_method("has_anim"):
		return ""
	var candidates: Array = ["ability_" + ability_id, ability_id, "heal", "attack_primary"]
	if slot == "primary":
		candidates = ["attack_primary", "ability_" + ability_id, ability_id]
	for cand in candidates:
		if bool((sprite as Object).call("has_anim", str(cand))):
			return str(cand)
	return ""


## Phase 9: audio for online mission events. Server events are flat
## (target_id / caster_id / team / vfx); Audio.on_combat_event reads them and
## this adds the online-only cases (potion, revive, block, enemy death).
func _audio_event(ev: Dictionary) -> void:
	var type := str(ev.get("type", ""))
	var is_local := local_id != "" and str(ev.get("target_id", "")) == local_id
	Audio.on_combat_event(ev, is_local)
	match type:
		"death":
			var k := str(ev.get("target_id", ""))
			if enemies.has(k):
				var kv: Dictionary = enemies[k]
				var eid := (k + " " + str(kv.get("enemy_id", kv.get("id", ""))) + " " + str(kv.get("type", ""))).to_lower()
				Audio.play_sfx("boss_die" if (eid.find("rusk") >= 0 or eid.find("boss") >= 0) else "enemy_die", 0.0, 1.0, 0.08)
		"potion_used", "potion_revive":
			Audio.play_sfx("potion")
		"revive_completed":
			Audio.play_sfx("revive")
		"block_started":
			if is_local:
				Audio.play_sfx("shield_up", -5.0)
		"cast_failed", "potion_failed", "revive_blocked", "revive_interrupted":
			if local_id != "" and str(ev.get("playerId", ev.get("caster_id", ""))) == local_id:
				Audio.play_sfx("cast_fail", -4.0)


# ---------------------------------------------------------------------------
# Results
# ---------------------------------------------------------------------------

func _on_result(result_msg: Dictionary) -> void:
	results = result_msg
	confirm_leave = false
	next_status = {}
	next_pending = false
	var won := str(result_msg.get("result", "")) == "success"
	var dcut := _boss_defeat_cutscene() if won else {}
	if not dcut.is_empty() and not _defeat_cutscene_done and not _boss_cutscene_active():
		# Story cutscene: the boss defeat video plays first, then MISSION COMPLETE.
		_defeat_cutscene_done = true
		_start_boss_cutscene_overlay(dcut, "defeat")
		return
	_show_result_overlay(won)


func _show_result_overlay(won: bool) -> void:
	result_overlay = true
	_refresh_buttons()
	if won:
		_toast("MISSION COMPLETE!", Color("8de08a"))
		Audio.play_victory()
		# Replay rewards: ask the server for this week's best-time list (only
		# for missions that have medal rules; Mission 2 has none yet).
		if Net.status == "connected" and _weekly_applicable():
			Net.request_weekly_best(str(start.get("missionId", "")))
	else:
		_toast("MISSION FAILED", UiKit.COLOR_RED)
		Audio.play_defeat()


## Replay rewards: the server answered leaderboard.get with this week's list.
func _on_weekly_best(_weekly: Dictionary) -> void:
	_request_hud_redraw()


# ---------------------------------------------------------------------------
# Input + local prediction (physics)
# ---------------------------------------------------------------------------

## Phone / tablet aim (see Touch.aim_for): the nearest living enemy in front
## for normal attacks; with an ability armed the spot that makes the ability hit
## a real target: a heal covers the hero and the hurt allies, volley and ice
## blast land on the enemy group, shield goes to the most hurt ally in reach.
func _touch_aim_world() -> Vector2:
	var origin: Vector2 = local_pred + Vector2(0.0, -30.0)
	var points: Array = []
	for eid in enemies:
		var e: Dictionary = enemies[eid]
		if not bool(e.get("alive", false)):
			continue
		points.append(Vector2(float(e.get("x", 0.0)), float(e.get("y", 0.0)) - 22.0))
	var primary := _local_ability_def("primary")
	var primary_range := float(primary.get("range", 0.0)) if not primary.is_empty() else 0.0
	if not ability_armed and _touch_cast_aim <= 0.0:
		return Touch.aim_for(origin, local_facing, points, primary_range)
	var ability := _local_ability_def()
	if ability.is_empty():
		return Touch.aim_for(origin, local_facing, points, primary_range)
	var allies: Array = []
	var hero_hp := 1.0
	var hero_max := 1.0
	for pid in players:
		var v: Dictionary = players[pid]
		if str(pid) == local_id:
			hero_hp = float(v.get("hp", 1.0))
			hero_max = maxf(1.0, float(v.get("maxHp", 1.0)))
			continue
		if bool(v.get("downed", false)) or not bool(v.get("connected", true)):
			continue
		allies.append({
			"point": Vector2(float(v.get("x", 0.0)), float(v.get("y", 0.0)) - 30.0),
			"hp": float(v.get("hp", 0.0)),
			"maxHp": maxf(1.0, float(v.get("maxHp", 1.0))),
		})
	return Touch.aim_for(origin, local_facing, points, primary_range, ability, float(ability.get("radius", 0.0)), allies, hero_hp, hero_max)


## Touch overlay: hidden and ignored while the in-game menu, the result panel
## or a boss cutscene owns the input.
func touch_controls_blocked() -> bool:
	return _boss_cutscene_active() or not active or result_overlay or confirm_leave


func _unhandled_input(event: InputEvent) -> void:
	if _boss_cutscene_active():
		# The boss cutscene overlay handles its own skip input.
		return
	if not active or result_overlay or confirm_leave:
		if (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")) and confirm_leave and not result_overlay:
			_set_menu_open(false)
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		_set_menu_open(true)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("jump"):
		_jump_latch = true
		Net.press_jump()
	elif event.is_action_pressed("primary_attack"):
		if ability_armed:
			# Left click in ability aiming mode casts the ability at the cursor.
			# On a phone or tablet the armed touch aim (Touch.aim_for) is computed
			# here, sent with the ability press edge and kept for the next packets
			# (see _touch_cast_aim) so the server cast uses it.
			if Touch.controls_active:
				var cast_aim := _touch_aim_world()
				ability_armed = false
				_touch_cast_aim = 0.3
				Net.press_ability_at(cast_aim)
			else:
				ability_armed = false
				Net.press_ability()
		else:
			Net.press_primary()
	elif event.is_action_pressed("use_ability"):
		_toggle_ability_armed()
	elif event.is_action_pressed("dash"):
		_dash_latch = true
	elif event.is_action_pressed("use_potion"):
		Net.press_potion()
	elif event.is_action_pressed("interact"):
		Net.press_interact()


## R: arm or disarm the ability aiming mode (multiplayer is authoritative on
## cooldown and mana; this only picks whether the cursor aims the ability).
func _toggle_ability_armed() -> void:
	if not active or result_overlay or confirm_leave:
		return
	if ability_armed:
		ability_armed = false
		return
	if local_id == "" or not players.has(local_id):
		return
	var lv: Dictionary = players[local_id]
	if bool(lv.get("downed", false)):
		return
	if bool(lv.get("frozen", false)) or bool(lv.get("stunned", false)):
		_toast("CANNOT USE ABILITY NOW", UiKit.COLOR_AMBER)
		return
	if bool(lv.get("blocking", false)):
		_toast("CANNOT CAST WHILE BLOCKING", UiKit.COLOR_AMBER)
		return
	if str(lv.get("anim", "")) == "cast":
		_toast("ALREADY CASTING", UiKit.COLOR_MUTED)
		return
	var ability_ab := _local_ability_def()
	if ability_ab.is_empty():
		return
	var ab_id := str(ability_ab.get("id", ""))
	var cds: Dictionary = lv.get("cooldowns", {})
	if float(cds.get(ab_id, 0.0)) > 0.0:
		_toast("ABILITY ON COOLDOWN", UiKit.COLOR_AMBER)
		return
	var cost := float(ability_ab.get("manaCost", 0.0))
	if cost > 0.0 and float(lv.get("mana", 0.0)) < cost - 0.0001:
		_toast("NOT ENOUGH MANA", UiKit.COLOR_AMBER)
		return
	ability_armed = true


## Ability definition of the local hero in a slot (default ability1; empty if none).
func _local_ability_def(slot := "ability1") -> Dictionary:
	var lv: Dictionary = players.get(local_id, {})
	var hero_def: Dictionary = heroes_data.get(str(lv.get("heroId", "")), {})
	for ab in hero_def.get("abilities", []):
		if ab is Dictionary and str((ab as Dictionary).get("inputSlot", "")) == slot:
			return ab
	return {}


## Client-side dash prediction: mirrors CombatEngine.tryDash (fixed speed toward
## the cursor). The server stays authoritative for stamina and cooldown.
func _start_local_dash(aim: Vector2, downed: bool, frozen: bool, blocked: bool, holds_revive: bool, block_held: bool) -> void:
	if _dash_time > 0.0 or _dash_cd > 0.0:
		return
	if downed or frozen or blocked or holds_revive or block_held:
		return
	var lv: Dictionary = players.get(local_id, {})
	if bool(lv.get("downed", false)):
		return
	var bal: Dictionary = _balance_rules()
	var cost := float(bal.get("dash_stamina_cost", 20.0))
	if float(lv.get("stamina", 0.0)) < cost - 0.0001:
		_toast("NOT ENOUGH STAMINA", Color("ffe28a"))
		return
	var dist := float(bal.get("dash_distance", 110.0))
	var dur := maxf(0.02, float(bal.get("dash_duration_seconds", 0.14)))
	var dir_x := float(local_facing)
	if absf(aim.x - local_pred.x) > 4.0:
		dir_x = signf(aim.x - local_pred.x)
	_dash_dir_x = dir_x
	_dash_speed = dist / dur
	_dash_time = dur
	_dash_cd = float(bal.get("dash_cooldown_seconds", 0.5))
	ability_armed = false


func _near_downed_teammate() -> bool:
	var range_px := float(start.get("reviveRange", 100.0)) + 4.0
	for id in players:
		if str(id) == local_id:
			continue
		var v: Dictionary = players[id]
		if bool(v.get("downed", false)) and bool(v.get("connected", true)):
			if absf(float(v.get("x", 0.0)) - local_server.x) <= range_px:
				return true
	return false


func _physics_process(delta: float) -> void:
	clock += delta
	if not active:
		return
	_being_revived_tick(delta)
	_update_hurt_vignette()
	if result_overlay or confirm_leave:
		_jump_latch = false
		_dash_latch = false
		ability_armed = false
		Net.set_local_input(0, 0.0, 0.0, false, false, false, false)
		Net.tick_input(delta)
		return

	if _boss_cutscene_active():
		# Boss arrival cutscene: hands off the hero while the video plays.
		_jump_latch = false
		_dash_latch = false
		ability_armed = false
		_dbg_input_locked = true
		Net.set_local_input(0, 0.0, 0.0, false, false, false, false)
		Net.tick_input(delta)
		return

	if local_id == "" or not players.has(local_id):
		_jump_latch = false
		_dash_latch = false
		_dbg_input_locked = true
		Net.set_local_input(0, 0.0, 0.0, false, false, false, false)
		Net.tick_input(delta)
		return
	_dbg_input_locked = false
	var local_view: Dictionary = players.get(local_id, {})
	var downed := bool(local_view.get("downed", false))
	var frozen := bool(local_view.get("frozen", false)) or bool(local_view.get("stunned", false))
	var blocked := bool(local_view.get("blocking", false))
	var revive_target := str(you.get("reviveTarget", ""))
	var revive_held := Input.is_action_pressed("revive")
	var interact_held := Input.is_action_pressed("interact")
	var down_held := Input.is_action_pressed("crouch")
	var block_held := Input.is_action_pressed("block")
	var dash_edge := _dash_latch
	_dash_latch = false
	if block_held or downed:
		ability_armed = false
	if _dash_cd > 0.0:
		_dash_cd = maxf(0.0, _dash_cd - delta)
	var move_axis := 0
	if not downed and not frozen and not blocked and not block_held:
		move_axis = int(round(Input.get_axis("move_left", "move_right")))
	var holds_revive := revive_held and (revive_target != "" or _near_downed_teammate())
	if holds_revive:
		move_axis = 0
	# Crouch (hold S): the hero stands still, and Crouch + Jump drops through a
	# one-way deck. The solo mission applies the same rule in control_move().
	if down_held:
		move_axis = 0
	_dbg_crouching = down_held

	_dbg_move_axis = move_axis
	_dbg_holds_revive = holds_revive
	_dbg_blocked = blocked
	_dbg_frozen = frozen
	_dbg_downed = downed
	# Aim toward the cursor (world coordinates). On a phone or tablet the hero
	# aims at the nearest enemy in front. Browser tests can script the aim point.
	var aim_world := _touch_aim_world() if Touch.controls_active else get_global_mouse_position()
	if not Touch.controls_active and WebBridge.test_aim_active and camera != null and is_instance_valid(camera):
		var zoom_f := maxf(0.01, camera.zoom.x)
		aim_world = camera.get_screen_center_position() + (WebBridge.test_aim_screen - Vector2(VIEW_W, VIEW_H) * 0.5) / zoom_f
	if aim_world.distance_to(local_pred) < 4.0:
		aim_world = local_pred + Vector2(float(local_facing) * 40.0, -60.0)
	local_aim_world = aim_world
	Net.set_primary_held(Input.is_action_pressed("primary_attack") and not ability_armed)
	Net.set_local_input(move_axis, aim_world.x, aim_world.y, revive_held, interact_held, down_held, block_held)
	if dash_edge:
		Net.press_dash()
		_start_local_dash(aim_world, downed, frozen, blocked, holds_revive, block_held)

	# --- Local prediction (mirrors MissionSim / CombatEngine.applyMovement) ---
	if local_pos_valid and not downed:
		var prev_x_before_move := local_pred.x
		if _dash_time > 0.0:
			# Local dash prediction: fixed speed toward the cursor, no steering or gravity.
			var dash_step := minf(delta, _dash_time)
			_dash_time = maxf(0.0, _dash_time - delta)
			var dash_x := local_pred.x + _dash_dir_x * _dash_speed * dash_step
			if terrain != null:
				dash_x = terrain.block_x(local_pred.x, dash_x, local_pred.y, HERO_HALF_WIDTH, local_on_ground)
			local_pred.x = clampf(dash_x, HERO_HALF_WIDTH, width - HERO_HALF_WIDTH)
		else:
			if move_axis != 0 and not holds_revive:
				var old_x := local_pred.x
				var new_x := old_x + float(move_axis) * local_move_speed * delta
				if terrain != null:
					new_x = terrain.block_x(old_x, new_x, local_pred.y, HERO_HALF_WIDTH, local_on_ground)
				local_pred.x = new_x
			if _jump_latch and local_on_ground and not frozen and not blocked and not holds_revive:
				var dropped := false
				if down_held and terrain != null:
					var drop_y: float = terrain.drop_floor(local_pred.x, local_pred.y)
					if not is_nan(drop_y):
						local_on_ground = false
						local_vy = 0.0
						local_drop_ignore_y = local_ground_y
						local_ground_y = drop_y
						dropped = true
				if not dropped:
					local_vy = -JUMP_SPEED
					local_on_ground = false
					local_drop_ignore_y = -1.0e9
			_jump_latch = false
			if not local_on_ground:
				var prev_y := local_pred.y
				local_vy += GRAVITY * delta
				local_pred.y += local_vy * delta
				if terrain == null:
					if local_pred.y >= local_ground_y:
						local_pred.y = local_ground_y
						local_vy = 0.0
						local_on_ground = true
				elif local_vy > 0.0:
					var land: float = terrain.land_floor(local_pred.x, prev_y, local_pred.y, local_drop_ignore_y)
					if is_nan(land):
						land = terrain.ramp_land(local_pred.x, prev_x_before_move, prev_y, local_pred.y, local_drop_ignore_y)
					if not is_nan(land):
						local_pred.y = land
						local_vy = 0.0
						local_on_ground = true
						local_ground_y = land
						local_drop_ignore_y = -1.0e9
					else:
						var below: float = terrain.floor_below(local_pred.x, prev_y)
						if not is_nan(below):
							local_ground_y = below
				else:
					var below_up: float = terrain.floor_below(local_pred.x, prev_y)
					if not is_nan(below_up):
						local_ground_y = below_up
			elif terrain != null:
				# Walking: follow stairs and small steps, or start falling off an edge.
				var floor_y: float = terrain.walk_floor(local_pred.x, local_pred.y)
				if is_nan(floor_y):
					local_on_ground = false
					local_vy = 0.0
					local_drop_ignore_y = -1.0e9
					var below_edge: float = terrain.floor_below(local_pred.x, local_pred.y)
					if not is_nan(below_edge):
						local_ground_y = below_edge
				else:
					local_pred.y = floor_y
					local_ground_y = floor_y
					local_drop_ignore_y = -1.0e9
			if frozen or holds_revive:
				# Server keeps the hero still; drift back toward authority smoothly.
				local_pred.x = lerpf(local_pred.x, local_server.x, clampf(delta * 10.0, 0.0, 1.0))
			elif move_axis == 0:
				# Idle: input travel time makes the server walk a little further after the
				# key is released, so settle onto the authoritative position smoothly.
				local_pred.x = lerpf(local_pred.x, local_server.x, clampf(delta * 12.0, 0.0, 1.0))
			local_pred.x = clampf(local_pred.x, HERO_HALF_WIDTH, width - HERO_HALF_WIDTH)
	else:
		_jump_latch = false
		_dash_latch = false
		if downed:
			_dash_time = 0.0
			ability_armed = false
			local_pred = local_server
			local_vy = 0.0
			local_on_ground = true
			local_ground_y = local_server.y
			local_drop_ignore_y = -1.0e9

	Net.tick_input(delta)
	if _touch_cast_aim > 0.0:
		_touch_cast_aim = maxf(0.0, _touch_cast_aim - delta)


func _being_revived_tick(delta: float) -> void:
	if _being_revived_by != "":
		var hold := maxf(0.01, float(you.get("reviveHoldSeconds", 10.0)))
		being_revived_progress = clampf((clock - _being_revived_started) / hold, 0.0, 1.0)
	else:
		being_revived_progress = 0.0
	if _hurt_flash > 0.0:
		_hurt_flash = maxf(0.0, _hurt_flash - delta)
	if _local_hurt > 0.0:
		_local_hurt = maxf(0.0, _local_hurt - delta)


## Redrawn only while the hurt flash decays (every frame), outside the HUD cache.
func _draw_hurt_vignette() -> void:
	if _hurt_vignette == null or not is_instance_valid(_hurt_vignette):
		return
	var a := clampf(_hurt_flash / 0.3, 0.0, 1.0) * 0.35
	_hurt_vignette.draw_rect(Rect2(0, 0, VIEW_W, 26), Color(1.0, 0.15, 0.12, a))
	_hurt_vignette.draw_rect(Rect2(0, VIEW_H - 26, VIEW_W, 26), Color(1.0, 0.15, 0.12, a))
	_hurt_vignette.draw_rect(Rect2(0, 0, 22, VIEW_H), Color(1.0, 0.15, 0.12, a))
	_hurt_vignette.draw_rect(Rect2(VIEW_W - 22, 0, 22, VIEW_H), Color(1.0, 0.15, 0.12, a))


func _update_hurt_vignette() -> void:
	if _hurt_vignette == null or not is_instance_valid(_hurt_vignette):
		return
	var show := _hurt_flash > 0.0
	if not show and not _hurt_shown:
		return
	_hurt_shown = show
	_hurt_vignette.visible = show
	if show:
		_hurt_vignette.queue_redraw()


# ---------------------------------------------------------------------------
# Per-frame visual update
# ---------------------------------------------------------------------------

func _sample_buffer(buffer: Array, t: float) -> Vector2:
	var n := buffer.size()
	if n == 0:
		return Vector2.ZERO
	if n == 1 or t <= float(buffer[0]["t"]):
		return Vector2(float(buffer[0]["x"]), float(buffer[0]["y"]))
	for i in range(n - 1, 0, -1):
		var b: Dictionary = buffer[i]
		var a: Dictionary = buffer[i - 1]
		var ta := float(a["t"])
		var tb := float(b["t"])
		if t >= ta and t <= tb:
			var span := tb - ta
			var k := 0.0 if span < 0.0001 else clampf((t - ta) / span, 0.0, 1.0)
			return Vector2(float(a["x"]), float(a["y"])).lerp(Vector2(float(b["x"]), float(b["y"])), k)
	var last: Dictionary = buffer[n - 1]
	var prev: Dictionary = buffer[n - 2]
	var span2 := float(last["t"]) - float(prev["t"])
	if span2 > 0.0001 and t > float(last["t"]):
		var extra := clampf((t - float(last["t"])) / span2, 0.0, 1.0) * (MAX_EXTRAPOLATION / span2)
		return Vector2(float(prev["x"]), float(prev["y"])).lerp(Vector2(float(last["x"]), float(last["y"])), 1.0 + clampf(extra, 0.0, 1.0))
	return Vector2(float(last["x"]), float(last["y"]))


func _process(delta: float) -> void:
	if not active:
		_refresh_hud(delta)
		return
	var t := latest_snap_time - render_delay

	# --- Local hero ---
	if local_pos_valid and local_node != null and is_instance_valid(local_node):
		local_render = local_pred
		local_node.position = local_render
		var lv: Dictionary = players.get(local_id, {})
		if not lv.is_empty():
			lv["render_pos"] = local_render
			_apply_hero_visual(lv, true, delta)

	# --- Remote players ---
	for id in players:
		if str(id) == local_id:
			continue
		var v: Dictionary = players[id]
		var packed: Vector2 = _sample_buffer(v["buffer"], t)
		var node: Node2D = v["node"]
		v["render_pos"] = packed
		node.position = packed
		_apply_hero_visual(v, false, delta)

	# --- Enemies ---
	for id in enemies:
		var e: Dictionary = enemies[id]
		var enode: Node2D = e["node"]
		var epos: Vector2 = _sample_buffer(e["buffer"], t)
		e["render_pos"] = epos
		enode.position = epos
		var esprite: Variant = e["sprite"]
		if not bool(e["alive"]):
			e["dead_t"] = float(e["dead_t"]) + delta
			if float(e["dead_t"]) > 1.4 and enode.visible:
				enode.visible = false
			continue
		if not enode.visible:
			enode.visible = true
		if esprite != null and (esprite as Object).has_method("set_facing"):
			(esprite as Object).call("set_facing", int(e["facing"]))
		var eanim := str(e["anim"])
		if bool(e["frozen"]):
			eanim = "idle" if eanim == "idle" else eanim
		if esprite != null and (esprite as Object).has_method("play"):
			if str(e["last_anim_played"]) != eanim or eanim == "walk" or eanim == "idle":
				var ok := bool((esprite as Object).call("play", eanim, false))
				if ok:
					e["last_anim_played"] = eanim
		if eanim == "attack_slash" or eanim == "attack_cleave" or eanim == "attack_slam" or eanim == "attack_bow" or eanim == "attack_throw":
			enode.modulate = Color(1.0, 0.92, 0.8)
		elif bool(e["frozen"]):
			enode.modulate = Color(0.68, 0.88, 1.0)
		elif bool(e["stunned"]):
			enode.modulate = Color(1.0, 0.95, 0.7)
		else:
			enode.modulate = Color(1, 1, 1)

	# --- Civilians ---
	for id in civilians:
		var c: Dictionary = civilians[id]
		var cnode: Node2D = c["node"]
		var cpos: Vector2 = _sample_buffer(c["buffer"], t)
		c["render_pos"] = cpos
		cnode.position = cpos
		var csprite: Variant = c["sprite"]
		if csprite != null and (csprite as Object).has_method("play"):
			var canim := str(c["anim"])
			if canim == "":
				canim = "tied_idle"
			if str(c["last_anim_played"]) != canim:
				if bool((csprite as Object).call("play", canim, true)):
					c["last_anim_played"] = canim
		if csprite != null and (csprite as Object).has_method("set_facing"):
			(cesprite_facing(csprite, cpos))

	# --- Projectiles (extrapolate from the latest snapshot) ---
	var age := clampf(clock - last_snapshot_clock, 0.0, 0.12)
	for pr in projectiles:
		if not pr is Dictionary:
			continue
		var p: Dictionary = pr
		var dir := Vector2(float(p.get("dirX", 1.0)), float(p.get("dirY", 0.0)))
		if dir.length_squared() > 0.0001:
			dir = dir.normalized()
		p["render_pos"] = Vector2(float(p.get("x", 0.0)), float(p.get("y", 0.0))) + dir * float(p.get("speed", 400.0)) * age

	# Toast timers.
	if not _toasts.is_empty():
		var keep: Array = []
		for toast in _toasts:
			toast["t"] = float(toast["t"]) + delta
			if float(toast["t"]) < float(toast["ttl"]):
				keep.append(toast)
		_toasts = keep

	if world != null and is_instance_valid(world):
		world.queue_redraw()
	_refresh_hud(delta)


## Queues one HUD canvas redraw and one off-screen render of it. The HUD
## texture is one quad per frame; the viewport only renders again here.
func _request_hud_redraw() -> void:
	if _hud_canvas != null and is_instance_valid(_hud_canvas):
		_hud_canvas.queue_redraw()
	if _hud_viewport != null and is_instance_valid(_hud_viewport):
		_hud_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


## Redraws the online HUD at most 20 times per second and only when its
## visible state changed.
func _refresh_hud(delta: float) -> void:
	if _hud_canvas == null or not is_instance_valid(_hud_canvas):
		return
	_hud_accum += delta
	if _hud_accum < 1.0 / HUD_REDRAW_HZ:
		return
	_hud_accum = 0.0
	var sig := _hud_signature()
	if sig != _hud_sig:
		_hud_sig = sig
		_request_hud_redraw()


## Own panel + buff strip (see _draw_own_frame, _draw_buff_strip): only what is drawn.
func _own_hud_sig(v: Dictionary) -> String:
	if v.is_empty():
		return "-"
	var hero_def: Dictionary = heroes_data.get(str(v.get("heroId", "")), {})
	var parts: PackedStringArray = PackedStringArray()
	parts.append("%s,%s,%d,%d,%d,%d,%d,%d,%d,%s,%s,%s,%s,%s,%s" % [
		str(v.get("name", "")), str(v.get("heroId", "")),
		int(ceil(float(v.get("hp", 0.0)))), int(roundf(float(v.get("maxHp", 1.0)))),
		int(floor(float(v.get("mana", 0.0)))), int(roundf(float(v.get("maxMana", 1.0)))),
		int(floor(float(v.get("stamina", 0.0)))), int(roundf(float(v.get("maxStamina", 1.0)))),
		int(v.get("potions", 0)), str(v.get("connected", true)), str(v.get("downed", false)),
		str(v.get("frozen", false)), str(v.get("stunned", false)), str(v.get("blocking", false)),
		"1" if float(v.get("shield", 0.0)) > 0.0 else "0",
	])
	# Ability chip: only the ability1 cooldown is drawn ("VOLLEY 7.9S" or READY).
	var cds: Variant = v.get("cooldowns", {})
	if cds is Dictionary:
		var cd: Dictionary = cds
		for ab in hero_def.get("abilities", []):
			if ab is Dictionary and str((ab as Dictionary).get("inputSlot", "")) == "ability1":
				var ab_id := str((ab as Dictionary).get("id", ""))
				var rem := float(cd.get(ab_id, 0.0))
				parts.append("%s:%.1f:%s" % [ab_id, rem, "1" if rem > 0.05 else "0"])
	# Buff strip: up to 3 buffs with whole seconds.
	var buffs: Variant = v.get("buffs", [])
	if buffs is Array:
		var shown := 0
		for b in buffs:
			if not (b is Dictionary) or shown >= 3:
				continue
			var bd: Dictionary = b
			parts.append("%s:%s:%d" % [str(bd.get("name", bd.get("id", ""))), str(bd.get("color", "")), int(ceil(float(bd.get("remaining", 0.0))))])
			shown += 1
	return ",".join(parts)


## Teammate tab (see _draw_teammate_tab): name, state and health only.
func _mate_hud_sig(v: Dictionary) -> String:
	if v.is_empty():
		return "-"
	return "%s,%s,%s,%d,%d" % [str(v.get("name", "")), str(v.get("connected", true)), str(v.get("downed", false)), int(ceil(float(v.get("hp", 0.0)))), int(roundf(float(v.get("maxHp", 1.0))))]


## Fade step of a toast in its last 0.6 s: 0 = fully visible, 10 = gone.
func _toast_fade_step(toast: Dictionary) -> int:
	var t := float(toast["t"])
	var ttl := float(toast["ttl"])
	if t < ttl - 0.6:
		return 0
	return int(floor(clampf((ttl - t) / 0.6, 0.0, 1.0) * 10.0))


## The 4 toasts the HUD draws (see _draw_toasts): text, colour and fade step.
func _toasts_hud_sig() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for toast in _toasts.slice(maxi(0, _toasts.size() - 4)):
		parts.append("%s~%s~%d" % [str(toast["text"]), str(toast["color"]), _toast_fade_step(toast)])
	return "|".join(parts)


## Everything the online HUD canvas shows, rounded to what is visible.
## Timers that are not drawn at their full rate must not change the signature:
## toast timers, hurt flash, hidden mission fields and smooth revive counters
## each forced HUD redraws at 20 Hz for seconds (2026-12-24 frame-rate pass).
func _hud_signature() -> String:
	var parts: PackedStringArray = PackedStringArray()
	parts.append("act=%s|res=%s|leave=%s|armed=%s|next=%s|fps=%d" % [
		str(active), str(result_overlay), str(confirm_leave), str(ability_armed),
		str(next_pending),
		int(round(Engine.get_frames_per_second())) if Settings.fps_counter else 0,
	])
	parts.append("net=%s,%d" % [str(Net.status), int(roundf(Net.latency_ms))])
	parts.append("me=" + _own_hud_sig(players.get(local_id, {})))
	var order: Array = []
	for entry in start.get("players", []):
		if entry is Dictionary and players.has(str((entry as Dictionary).get("id", ""))):
			order.append(str((entry as Dictionary).get("id", "")))
	for id in players:
		if not order.has(str(id)):
			order.append(str(id))
	for pid_v in order:
		var pid := str(pid_v)
		if pid == local_id:
			continue
		parts.append("p=" + _mate_hud_sig(players[pid]))
	# Only what the HUD draws from `you`: the big revive bar (2% steps, see
	# _draw_progress_bars) and whether an interact hold shows its hint.
	var rt := str(you.get("reviveTarget", ""))
	var rb := str(you.get("beingRevivedBy", ""))
	var hold := maxf(0.01, float(you.get("reviveHoldSeconds", 10.0)))
	var rv_q := int(floor(clampf(float(you.get("reviveProgress", 0.0)) / hold, 0.0, 1.0) * 50.0 + 0.001)) if rt != "" else 0
	var br_q := int(floor(clampf(being_revived_progress, 0.0, 1.0) * 50.0 + 0.001)) if rb != "" else 0
	parts.append("you=%s,%s,%.1f,%d,%d,%s" % [rt, rb, hold, br_q, rv_q, "1" if float(you.get("interactProgress", 0.0)) > 0.01 else "0"])
	# Only the mission fields the HUD prints (bossIntro, soften and wipes are not drawn).
	parts.append("ms=%s,%d,%d,%d,%d,%d,%d,%d,%d,%s" % [
		str(mission_state.get("state", "")),
		int(mission_state.get("wavesCleared", 0)), int(mission_state.get("wavesTotal", 0)),
		int(mission_state.get("banditsAlive", 0)), int(mission_state.get("rescued", 0)),
		int(mission_state.get("totalCivilians", 0)),
		int(checkpoint_info.get("enemyHpPercent", 100)), int(checkpoint_info.get("bonusPotions", 0)),
		0 if checkpoint_info.is_empty() else 1, str(checkpoint_info.get("sectionName", "")),
	])
	var boss_sig := "-"
	for eid in enemies:
		var ev: Dictionary = enemies[eid]
		if str(ev.get("tier", "")) == "boss" and bool(ev.get("alive", false)):
			boss_sig = "%s,%d,%d" % [str(ev.get("name", "")), int(ceil(float(ev.get("hp", 0.0)))), int(roundf(float(ev.get("maxHp", 1.0))))]
			break
	parts.append("boss=" + boss_sig)
	parts.append("toasts=" + _toasts_hud_sig())
	parts.append("hint=" + _hint_text + "|m=" + str(start.get("missionName", "")))
	parts.append("res=" + str(results) + "|ns=" + str(next_status))
	return "|".join(parts)


func cesprite_facing(csprite: Variant, cpos: Vector2) -> void:
	if csprite == null or not (csprite as Object).has_method("set_facing"):
		return
	var dir := 1
	if local_pos_valid and local_render.x < cpos.x - 4.0:
		dir = -1
	(csprite as Object).call("set_facing", dir)


func _apply_hero_visual(v: Dictionary, is_local: bool, delta: float) -> void:
	var node: Node2D = v["node"]
	var sprite: Variant = v["sprite"]
	if sprite == null or not (sprite as Object).has_method("play"):
		return
	var connected := bool(v.get("connected", true))
	node.visible = connected
	if not connected:
		return
	(sprite as Object).call("set_facing", int(v.get("facing", 1)))
	if (sprite as Object).has_method("set_aim") and bool((sprite as Object).call("has_any_aim")):
		if is_local:
			var aim_off := local_aim_world - (local_render + Vector2(0.0, -21.0))
			if local_aim_world != Vector2.ZERO and aim_off.length_squared() > 4.0:
				(sprite as Object).call("set_aim", aim_off, true)
		else:
			(sprite as Object).call("set_aim", Vector2.ZERO, false)
	var target_anim := "idle"
	var downed := bool(v.get("downed", false))
	var oneshot := str(v.get("oneshot", ""))
	var oneshot_t := float(v.get("oneshot_t", 0.0))
	if oneshot_t > 0.0:
		oneshot_t = maxf(0.0, oneshot_t - delta)
		v["oneshot_t"] = oneshot_t
		if oneshot_t <= 0.0:
			v["oneshot"] = ""
			oneshot = ""
	if is_local and is_instance_valid(fx) and bool(fx.get("revive_fx_pending")):
		pass
	if downed:
		target_anim = "downed"
	elif is_local and Input.is_action_pressed("revive") and str(you.get("reviveTarget", "")) != "":
		target_anim = "revive"
	elif oneshot != "" and oneshot_t > 0.0:
		target_anim = oneshot
	else:
		var anim := str(v.get("anim", "idle"))
		match anim:
			"run":
				target_anim = "run"
			"jump":
				target_anim = "jump"
			"cast":
				var ca := _cast_anim_name(sprite, str(v.get("cast_ability", "")), "")
				target_anim = ca if ca != "" else "idle"
			"block":
				target_anim = "block"
			"dash":
				target_anim = "dash"
			_:
				target_anim = "idle"
	var restart := target_anim != str(v.get("last_anim_played", ""))
	if str(v.get("last_anim_played", "")) == "idle" and target_anim == "idle":
		restart = false
	var ok := bool((sprite as Object).call("play", target_anim, restart))
	if ok:
		v["last_anim_played"] = target_anim
	# Tints.
	if downed:
		node.modulate = Color(0.72, 0.72, 0.8, 0.95)
	elif is_local and _local_hurt > 0.0:
		node.modulate = Color(1.0, 0.62, 0.58)
	elif bool(v.get("frozen", false)):
		node.modulate = Color(0.68, 0.88, 1.0)
	elif bool(v.get("stunned", false)):
		node.modulate = Color(1.0, 0.95, 0.7)
	else:
		node.modulate = Color(1, 1, 1)


# ---------------------------------------------------------------------------
# HUD
# ---------------------------------------------------------------------------

func _draw_hud(ci: CanvasItem) -> void:
	if not active and not result_overlay:
		UiKit.draw_text_centered(ci, "LOADING MISSION...", 320, 170, 16, UiKit.COLOR_GOLD_LIGHT, true)
		return
	if active:
		_draw_party_frames(ci)
		_draw_mission_panel(ci)
		_draw_net_panel(ci)
		_draw_progress_bars(ci)
		_draw_boss_bar(ci)
		_draw_toasts(ci)
		_draw_prompts(ci)
		_draw_armed_overlay(ci)
	if confirm_leave and not result_overlay:
		_draw_leave_confirm(ci)
	if result_overlay:
		_draw_result_overlay(ci)
	UiKit.draw_fps(ci)


## Ability aiming overlay (R): range ring, AoE circle or buff-target highlight,
## and the ability cursor (double ring) at the aim point, in canvas coordinates.
func _draw_armed_overlay(ci: CanvasItem) -> void:
	if not ability_armed or local_id == "" or camera == null or not is_instance_valid(camera):
		return
	var lv: Dictionary = players.get(local_id, {})
	if lv.is_empty() or bool(lv.get("downed", false)):
		return
	var ability := _local_ability_def()
	if ability.is_empty():
		return
	var zoom_f := maxf(0.01, camera.zoom.x)
	var center := camera.get_screen_center_position()
	var to_screen := func(world_pos: Vector2) -> Vector2:
		return (world_pos - center) * zoom_f + Vector2(VIEW_W, VIEW_H) * 0.5
	var aim := get_global_mouse_position()
	if WebBridge.test_aim_active:
		aim = center + (WebBridge.test_aim_screen - Vector2(VIEW_W, VIEW_H) * 0.5) / zoom_f
	var col := Color("ffd76a")
	var hero_world := Vector2(float(lv.get("x", local_pred.x)), float(lv.get("y", local_pred.y)))
	var hero_s: Vector2 = to_screen.call(hero_world)
	var range_px := float(ability.get("range", 0.0))
	var radius := float(ability.get("radius", 0.0))
	var targeting := str(ability.get("targeting", ""))
	var aim_point := aim
	if range_px > 0.0:
		# Range ring around the hero (vertical squashed for the ground plane).
		var n := 44
		var prev := Vector2.ZERO
		for i in range(n + 1):
			var ang := TAU * float(i) / float(n)
			var p: Vector2 = hero_s + Vector2(cos(ang) * range_px * zoom_f, sin(ang) * range_px * 0.36 * zoom_f)
			if i > 0 and i % 2 == 1:
				ci.draw_line(prev, p, Color(0.89, 0.72, 0.36, 0.28), 1.0)
			prev = p
		if aim_point.distance_to(hero_world) > range_px:
			aim_point = hero_world + (aim_point - hero_world).normalized() * range_px
	var aim_s: Vector2 = to_screen.call(aim_point)
	if targeting == "aimed_point" or targeting == "cursor_area":
		if radius > 0.0:
			var ra := radius * zoom_f
			var rb := radius * 0.36 * zoom_f
			if absf(ra - rb) < 0.5:
				ci.draw_circle(aim_s + Vector2(0, -2.0 * zoom_f), ra, Color(col.r, col.g, col.b, 0.06))
			else:
				_draw_ellipse(ci, aim_s + Vector2(0, -2.0 * zoom_f), ra, rb, Color(col.r, col.g, col.b, 0.06), Color(col.r, col.g, col.b, 0.7), 1.5)
	elif targeting == "cursor_ally_or_self" or targeting == "cursor_ally":
		var pick := 70.0 if radius <= 0.0 else radius
		var best_id := local_id
		var best_d := pick + 1.0
		for pid in players:
			var cand: Dictionary = players[pid]
			if bool(cand.get("downed", false)) or not bool(cand.get("connected", true)):
				continue
			var d := Vector2(float(cand.get("x", 0.0)), float(cand.get("y", 0.0))).distance_to(aim_point)
			if d <= pick and d < best_d:
				best_d = d
				best_id = str(pid)
		var picked: Dictionary = players.get(best_id, lv)
		var ps: Vector2 = to_screen.call(Vector2(float(picked.get("x", local_pred.x)), float(picked.get("y", local_pred.y))))
		_dashed_ellipse(ci, ps + Vector2(0, -6.0 * zoom_f), 22.0 * zoom_f, 8.0 * zoom_f, Color(col.r, col.g, col.b, 0.9), 18)
		UiKit.draw_text_centered(ci, "SELF" if best_id == local_id else str(picked.get("name", "")).to_upper(), ps.x, ps.y - 40.0 * zoom_f, 8, col, true, true)
	# Ability cursor: double ring with orbiting pips at the aim point.
	var pulse := 0.5 + 0.5 * sin(clock * 6.0)
	ci.draw_arc(aim_s, (12.0 + pulse * 1.5) * zoom_f, 0.0, TAU, 24, Color(0.1, 0.07, 0.03, 0.75), 3.5)
	ci.draw_arc(aim_s, (12.0 + pulse * 1.5) * zoom_f, 0.0, TAU, 24, Color(col.r, col.g, col.b, 0.95), 1.75)
	for i in range(4):
		var ang := clock * 1.6 + float(i) * TAU * 0.25
		ci.draw_rect(Rect2(roundf(aim_s.x + cos(ang) * 17.0 * zoom_f) - 1, roundf(aim_s.y + sin(ang) * 17.0 * zoom_f) - 1, 3, 3), Color(col.r, col.g, col.b, 0.9))


func _draw_ellipse(ci: CanvasItem, c: Vector2, rx: float, ry: float, fill: Color, line: Color, width: float) -> void:
	var n := 36
	var pts := PackedVector2Array()
	for i in range(n):
		var a := TAU * float(i) / float(n)
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	if fill.a > 0.0:
		ci.draw_colored_polygon(pts, fill)
	pts.append(pts[0])
	ci.draw_polyline(pts, line, width)


func _dashed_ellipse(ci: CanvasItem, c: Vector2, rx: float, ry: float, color: Color, dashes: int) -> void:
	for i in range(dashes):
		if i % 2 == 1:
			continue
		var a0 := TAU * float(i) / float(dashes)
		var a1 := TAU * float(i + 1) / float(dashes)
		var steps := 3
		var prev := c + Vector2(cos(a0) * rx, sin(a0) * ry)
		for k in range(1, steps + 1):
			var a := a0 + (a1 - a0) * float(k) / float(steps)
			var p := c + Vector2(cos(a) * rx, sin(a) * ry)
			ci.draw_line(prev, p, color, 1.5)
			prev = p


func _draw_party_frames(ci: CanvasItem) -> void:
	var lv: Dictionary = players.get(local_id, {})
	if not lv.is_empty():
		_draw_own_frame(ci, lv)
	var order: Array = []
	for entry in start.get("players", []):
		if entry is Dictionary and players.has(str((entry as Dictionary).get("id", ""))):
			order.append(str((entry as Dictionary).get("id", "")))
	for id in players:
		if not order.has(str(id)):
			order.append(str(id))
	# Teammates: small name + health bar tabs under the own panel (max 3).
	var ty := 76.0
	var shown := 0
	for pid_v in order:
		var pid := str(pid_v)
		if pid == local_id or shown >= 3:
			continue
		_draw_teammate_tab(ci, 6.0, ty, players[pid])
		ty += 20.0
		shown += 1
	_draw_buff_strip(ci, lv, ty + 3.0)


func _hero_accent(hero_def: Dictionary) -> Color:
	var raw := str(hero_def.get("accentColor", "#c9a54a"))
	return Color(raw) if _valid_color(raw) else Color("c9a54a")


## Horizontal HUD bar with a dark frame, a top highlight and a bottom shade.
func _draw_hud_bar(ci: CanvasItem, rect: Rect2, ratio: float, fill: Color) -> void:
	ci.draw_rect(Rect2(rect.position.x - 1, rect.position.y - 1, rect.size.x + 2, rect.size.y + 2), Color(0.02, 0.03, 0.06, 0.92))
	ci.draw_rect(rect, Color("1c2233"))
	var w := roundf(rect.size.x * clampf(ratio, 0.0, 1.0))
	if w > 0.0:
		ci.draw_rect(Rect2(rect.position.x, rect.position.y, w, rect.size.y), fill)
		ci.draw_rect(Rect2(rect.position.x, rect.position.y, w, 1), fill.lightened(0.3))
		ci.draw_rect(Rect2(rect.position.x, rect.position.y + rect.size.y - 1, w, 1), fill.darkened(0.3))


## Own hero panel (top-left): the only place with HP, mana, stamina, potions and
## the ability cooldown (the old bottom-left hero panel is gone).
func _draw_own_frame(ci: CanvasItem, lv: Dictionary) -> void:
	var x := 6.0
	var y := 6.0
	var w := 208.0
	var h := 64.0
	UiKit.draw_panel(ci, Rect2(x, y, w, h), Color("101d30"), UiKit.COLOR_GOLD, true, true)
	var hero_def: Dictionary = heroes_data.get(str(lv.get("heroId", "")), {})
	var accent := _hero_accent(hero_def)
	ci.draw_rect(Rect2(x + 3, y + 3, 3, h - 6), accent)
	var connected := bool(lv.get("connected", true))
	var downed := bool(lv.get("downed", false))
	var name_text := str(lv.get("name", "YOU")).to_upper().substr(0, 12) + " (YOU)"
	UiKit.draw_text(ci, name_text, Vector2(x + 8, y + 4), 8, UiKit.COLOR_CREAM if connected else UiKit.COLOR_MUTED, true)
	UiKit.draw_text_right(ci, str(hero_def.get("name", "")).to_upper(), x + w - 6, y + 4, 8, accent, true)
	# HP bar.
	var hp := float(lv.get("hp", 0.0))
	var max_hp := maxf(1.0, float(lv.get("maxHp", 1.0)))
	var ratio := clampf(hp / max_hp, 0.0, 1.0)
	var hp_col := Color("6fd36f")
	if not connected or downed:
		hp_col = Color("7a7a88")
	elif ratio <= 0.3:
		hp_col = Color("e2574c")
	elif ratio <= 0.6:
		hp_col = Color("e2b04a")
	_draw_hud_bar(ci, Rect2(x + 8, y + 17, 120, 9), ratio, hp_col)
	UiKit.draw_text_right(ci, "%d / %d" % [int(ceil(hp)), int(round(max_hp))], x + w - 6, y + 17, 8, UiKit.COLOR_CREAM, true)
	# Mana bar.
	var mana := float(lv.get("mana", 0.0))
	var max_mana := maxf(1.0, float(lv.get("maxMana", 1.0)))
	_draw_hud_bar(ci, Rect2(x + 8, y + 30, 120, 5), clampf(mana / max_mana, 0.0, 1.0), Color("5aa7ff"))
	UiKit.draw_text_right(ci, "%d / %d" % [int(mana), int(round(max_mana))], x + w - 6, y + 28, 8, Color("9cc8ff"), true)
	# Stamina bar (block and dash spend it; it regenerates after a short delay).
	var stamina := float(lv.get("stamina", 0.0))
	var max_stamina := maxf(1.0, float(lv.get("maxStamina", 1.0)))
	var sratio := clampf(stamina / max_stamina, 0.0, 1.0)
	_draw_hud_bar(ci, Rect2(x + 8, y + 41, 120, 4), sratio, Color("f2c14e") if sratio > 0.2 else Color("e2574c"))
	UiKit.draw_text_right(ci, "%d / %d" % [int(floor(stamina)), int(round(max_stamina))], x + w - 6, y + 39, 8, Color("ffe28a"), true)
	# Bottom row: potions, status marks and the ability cooldown chip.
	var potions := int(lv.get("potions", 0))
	UiKit.draw_text(ci, "POT %d" % potions, Vector2(x + 8, y + 53), 8, UiKit.COLOR_GOLD_LIGHT if potions > 0 else UiKit.COLOR_MUTED, true)
	for i in 3:
		UiKit.draw_pixel_diamond(ci, Vector2(x + 50.0 + i * 9.0, y + 57.0), Color("e2574c") if i < potions else Color("2b3550"), 3)
	var dx := x + 86.0
	if bool(lv.get("frozen", false)):
		UiKit.draw_pixel_diamond(ci, Vector2(dx, y + 57.0), Color("9fe2ff"), 3)
		dx += 9.0
	if bool(lv.get("stunned", false)):
		UiKit.draw_pixel_diamond(ci, Vector2(dx, y + 57.0), Color("ffe28a"), 3)
		dx += 9.0
	if float(lv.get("shield", 0.0)) > 0.0:
		UiKit.draw_pixel_diamond(ci, Vector2(dx, y + 57.0), Color("9fe2ff"), 3)
	if bool(lv.get("blocking", false)):
		UiKit.draw_text_right(ci, "BLOCKING", x + w - 6, y + 53, 8, Color("ffe6a8"), true)
	else:
		var chip := _ability_chip(lv, hero_def)
		if not chip.is_empty():
			UiKit.draw_text_right(ci, str(chip["text"]), x + w - 6, y + 53, 8, chip["color"], true)


## Ability cooldown / armed chip for the own panel (primary attack has no cooldown).
func _ability_chip(lv: Dictionary, hero_def: Dictionary) -> Dictionary:
	var cds: Dictionary = lv.get("cooldowns", {})
	for ab in hero_def.get("abilities", []):
		if not ab is Dictionary:
			continue
		var ability: Dictionary = ab
		if str(ability.get("inputSlot", "")) != "ability1":
			continue
		var ab_id := str(ability.get("id", ""))
		if ability_armed:
			return {"text": "AIM: LMB CAST", "color": Color("ffe28a")}
		var cd := float(cds.get(ab_id, 0.0))
		var label := _short_name(str(ability.get("name", ab_id)))
		if cd > 0.05:
			return {"text": "%s %.1fS" % [label, cd], "color": UiKit.COLOR_AMBER}
		return {"text": "%s READY" % label, "color": UiKit.COLOR_GREEN}
	return {}


## Teammate tab: player name and a small health bar only.
func _draw_teammate_tab(ci: CanvasItem, x: float, y: float, v: Dictionary) -> void:
	var w := 168.0
	var h := 17.0
	UiKit.draw_panel(ci, Rect2(x, y, w, h), Color(0.05, 0.086, 0.156, 0.88), Color("24395a"), false, false, true)
	var hero_def: Dictionary = heroes_data.get(str(v.get("heroId", "")), {})
	ci.draw_rect(Rect2(x + 2, y + 2, 2, h - 4), _hero_accent(hero_def))
	var connected := bool(v.get("connected", true))
	var downed := bool(v.get("downed", false))
	UiKit.draw_text(ci, str(v.get("name", "PLAYER")).to_upper().substr(0, 10), Vector2(x + 7, y + 3), 8, UiKit.COLOR_CREAM if connected else UiKit.COLOR_MUTED, true)
	var bx := x + 76.0
	var by := y + 5.0
	var bw := 87.0
	var hp := float(v.get("hp", 0.0))
	var max_hp := maxf(1.0, float(v.get("maxHp", 1.0)))
	var ratio := clampf(hp / max_hp, 0.0, 1.0)
	var fill := Color("6fd36f")
	var label := "%d / %d" % [int(ceil(hp)), int(round(max_hp))]
	var label_col := Color(1, 1, 1, 0.95)
	if not connected:
		ratio = 0.0
		fill = Color("3a4254")
		label = "OFFLINE"
		label_col = UiKit.COLOR_AMBER
	elif downed:
		ratio = 0.0
		fill = Color("5a6072")
		label = "DOWNED"
		label_col = Color("ffb0a6")
	elif ratio <= 0.3:
		fill = Color("e2574c")
	elif ratio <= 0.6:
		fill = Color("e2b04a")
	_draw_hud_bar(ci, Rect2(bx, by, bw, 6), ratio, fill)
	UiKit.draw_text_centered(ci, label, bx + bw * 0.5, by - 1, 8, label_col, true)


## Active buffs of the own hero as one small line under the party tabs.
func _draw_buff_strip(ci: CanvasItem, lv: Dictionary, y: float) -> void:
	if lv.is_empty():
		return
	var buffs: Variant = lv.get("buffs", [])
	if not (buffs is Array) or (buffs as Array).is_empty():
		return
	var x := 12.0
	var shown := 0
	for buff in buffs:
		if not (buff is Dictionary) or shown >= 3:
			continue
		var b: Dictionary = buff
		var raw := str(b.get("color", "#ffd76a"))
		var bcol := Color(raw) if _valid_color(raw) else Color("ffd76a")
		var label := "%s %.0fs" % [str(b.get("name", "BUFF")).to_upper().substr(0, 12), ceil(float(b.get("remaining", 0.0)))]
		UiKit.draw_pixel_diamond(ci, Vector2(x + 3.0, y + 4.0), bcol, 3)
		UiKit.draw_text(ci, label, Vector2(x + 9.0, y), 8, bcol.lightened(0.25), true, true)
		x += 9.0 + UiKit.text_size(label, 8, true).x + 10.0
		shown += 1


func _draw_mission_panel(ci: CanvasItem) -> void:
	var x := 220.0
	var y := 6.0
	var w := 230.0
	var h := 47.0
	UiKit.draw_panel(ci, Rect2(x, y, w, h), Color("0c1728"), UiKit.COLOR_PANEL_BORDER, true, false)
	var cx := x + w * 0.5
	var mname := str(start.get("missionName", "FOREST ROAD")).to_upper()
	UiKit.draw_text_centered(ci, mname, cx, y + 4, 8, UiKit.COLOR_GOLD, true)
	var waves_total := int(mission_state.get("wavesTotal", 0))
	var waves_cleared := int(mission_state.get("wavesCleared", 0))
	var bandits := int(mission_state.get("banditsAlive", 0))
	var rescued := int(mission_state.get("rescued", 0))
	var total_civ := int(mission_state.get("totalCivilians", 0))
	UiKit.draw_text_centered(ci, "WAVES %d / %d   BANDITS %d   CIVILIANS %d / %d" % [waves_cleared, waves_total, bandits, rescued, total_civ], cx, y + 15, 8, UiKit.COLOR_CREAM)
	# One win rule for solo and co-op: every wave cleared (boss defeated) and all civilians rescued.
	var soft_help := int(checkpoint_info.get("enemyHpPercent", 100)) < 100 or int(checkpoint_info.get("bonusPotions", 0)) > 0
	if soft_help:
		UiKit.draw_text_centered(ci, "SOFT HELP: ENEMY HEALTH %d%%  +%d POTION" % [int(checkpoint_info.get("enemyHpPercent", 100)), int(checkpoint_info.get("bonusPotions", 0))], cx, y + 26, 8, Color("8de08a"))
	else:
		UiKit.draw_text_centered(ci, "CLEAR ALL WAVES AND RESCUE ALL CIVILIANS", cx, y + 26, 8, UiKit.COLOR_MUTED)
	if not checkpoint_info.is_empty():
		UiKit.draw_text_centered(ci, "CHECKPOINT: %s" % str(checkpoint_info.get("sectionName", "")).to_upper(), cx, y + 37, 8, UiKit.COLOR_GOLD_LIGHT)


func _draw_net_panel(ci: CanvasItem) -> void:
	# Connection pill (top-right): online state and ping only.
	var x := 456.0
	var y := 6.0
	var w := 178.0
	var h := 20.0
	UiKit.draw_panel(ci, Rect2(x, y, w, h), Color("0c1728"), UiKit.COLOR_PANEL_BORDER, true, false)
	var line := ""
	var col := UiKit.COLOR_MUTED
	match Net.status:
		"connected":
			line = "ONLINE - PING %d MS" % int(round(maxf(0.0, Net.latency_ms)))
			col = UiKit.COLOR_GREEN
		"reconnecting":
			line = "RECONNECTING..."
			col = UiKit.COLOR_AMBER
		"connecting":
			line = "CONNECTING..."
			col = UiKit.COLOR_AMBER
		_:
			line = "OFFLINE"
			col = UiKit.COLOR_RED
	UiKit.draw_text_centered(ci, line, x + w * 0.5, y + 6, 8, col, true)


func _short_name(text: String) -> String:
	var first := text.split(" ")[0]
	return first.substr(0, 7).to_upper()


func _draw_progress_bars(ci: CanvasItem) -> void:
	# Local helper revive progress.
	var target_id := str(you.get("reviveTarget", ""))
	if target_id != "" and players.has(target_id):
		var tv: Dictionary = players[target_id]
		var hold := maxf(0.01, float(you.get("reviveHoldSeconds", 10.0)))
		# 2% steps: the smooth bar is drawn in the world layer; the HUD copy only
		# redraws when a step is reached (2026-12-24 frame-rate pass).
		var prog := floorf(clampf(float(you.get("reviveProgress", 0.0)) / hold, 0.0, 1.0) * 50.0 + 0.001) / 50.0
		_draw_big_bar(ci, 446.0, 300.0, 200.0, prog, Color("6fd36f"), "REVIVING %s   %d%%   (HOLD REVIVE)" % [str(tv.get("name", "TEAMMATE")).to_upper(), int(roundf(prog * 100.0))], Color("b9f7b9"))
	# Local downed player being revived.
	var helper := str(you.get("beingRevivedBy", ""))
	if helper != "" and helper != target_id:
		var helper_name := str((players[helper] as Dictionary).get("name", "TEAMMATE")).to_upper() if players.has(helper) else "TEAMMATE"
		var br_prog := floorf(clampf(being_revived_progress, 0.0, 1.0) * 50.0 + 0.001) / 50.0
		_draw_big_bar(ci, 446.0, 300.0, 200.0, br_prog, Color("6fd36f"), "%s IS REVIVING YOU   %d%%" % [helper_name, int(roundf(br_prog * 100.0))], Color("b9f7b9"))


## Full Mission 1: named boss bar, built from the snapshot enemy state so every
## player in the party sees the same health. Same place and look as the solo
## boss bar (arena HUD): name, health, 50% phase tick.
func _draw_boss_bar(ci: CanvasItem) -> void:
	_boss_bar_visible = false
	if not active or result_overlay:
		return
	var boss: Dictionary = {}
	for eid in enemies:
		var ev: Dictionary = enemies[eid]
		if str(ev.get("tier", "")) == "boss" and bool(ev.get("alive", false)):
			boss = ev
			break
	if boss.is_empty():
		return
	_boss_bar_visible = true
	var max_hp := maxf(1.0, float(boss.get("maxHp", 1.0)))
	var ratio := clampf(float(boss.get("hp", 0.0)) / max_hp, 0.0, 1.0)
	var x := 240.0
	var w := 300.0
	var y := 76.0
	UiKit.draw_text_centered(ci, str(boss.get("name", "BOSS")).to_upper(), 390.0, 62.0, 8, Color("ffe2a8"), true, true, 2, Color("070d18"))
	ci.draw_rect(Rect2(x - 2.0, y - 2.0, w + 4.0, 15.0), Color(0.02, 0.03, 0.06, 0.92))
	ci.draw_rect(Rect2(x, y, w, 11.0), Color("1c2233"))
	var fill := Color("b03440")
	var fw := roundf(w * ratio)
	if fw > 0.0:
		ci.draw_rect(Rect2(x, y, fw, 11.0), fill)
		ci.draw_rect(Rect2(x, y, fw, 3.0), fill.lightened(0.3))
		ci.draw_rect(Rect2(x, y + 9.0, fw, 2.0), fill.darkened(0.35))
	# Phase 2 tick at 50% health.
	ci.draw_rect(Rect2(roundf(x + w * 0.5) - 1.0, y - 1.0, 2.0, 13.0), Color("ffd76a"))
	ci.draw_rect(Rect2(x - 2.0, y - 2.0, w + 4.0, 15.0), UiKit.COLOR_GOLD_DEEP, false, 1.0)


func _draw_big_bar(ci: CanvasItem, cx: float, y: float, w: float, ratio: float, fill: Color, label: String, label_col: Color) -> void:
	var x := cx - w * 0.5
	ci.draw_rect(Rect2(x - 2, y - 2, w + 4, 14), Color(0.02, 0.03, 0.06, 0.9))
	ci.draw_rect(Rect2(x, y, w, 10), Color("1c2540"))
	ci.draw_rect(Rect2(x, y, w * clampf(ratio, 0.0, 1.0), 10), fill)
	ci.draw_rect(Rect2(x, y, w * clampf(ratio, 0.0, 1.0), 2), Color(1, 1, 1, 0.35))
	UiKit.draw_text_centered(ci, label, cx, y - 13.0, 8, label_col, true, true, 0, Color(0.02, 0.04, 0.07, 0.9))


func _draw_toasts(ci: CanvasItem) -> void:
	var shown: Array = _toasts.slice(maxi(0, _toasts.size() - 4))
	# Keep the wave and event toasts clear of the boss bar.
	var y := 112.0 if _boss_bar_visible else 72.0
	for toast in shown:
		var fade := _toast_fade_step(toast)
		var alpha := 1.0 if fade <= 0 else float(fade) / 10.0
		var col: Color = toast["color"]
		UiKit.draw_text_centered(ci, str(toast["text"]), 321.0, y + 1.0, 8, Color(0.02, 0.03, 0.06, 0.9 * alpha), true)
		UiKit.draw_text_centered(ci, str(toast["text"]), 320.0, y, 8, Color(col.r, col.g, col.b, alpha), true)
		y += 15.0


func _draw_prompts(ci: CanvasItem) -> void:
	var lv: Dictionary = players.get(local_id, {})
	if lv.is_empty():
		return
	var downed := bool(lv.get("downed", false))
	var revive_target := str(you.get("reviveTarget", ""))
	var helper := str(you.get("beingRevivedBy", ""))
	_hint_text = ""
	var touch := Touch.controls_active
	var col := UiKit.COLOR_CREAM
	if downed and helper == "":
		_hint_text = "YOU ARE DOWNED - WAIT FOR A TEAMMATE TO HOLD REVIVE OR USE A POTION ON YOU" if touch else "YOU ARE DOWNED - WAIT FOR A TEAMMATE TO HOLD REVIVE, OR FOR THEM TO USE A POTION ON YOU"
		col = Color("ff8a7e")
	elif downed and helper != "":
		_hint_text = "STAY CLOSE - REVIVE IN PROGRESS"
		col = Color("b9f7b9")
	elif revive_target != "":
		_hint_text = "HOLD REVIVE - RELEASE TO CANCEL - NO MOVING OR ATTACKING" if touch else "HOLD [F] REVIVE - RELEASE TO CANCEL - YOU CANNOT MOVE OR ATTACK WHILE REVIVING"
		col = Color("b9f7b9")
	elif str(you.get("interactProgress", 0.0)) != "0.0" and float(you.get("interactProgress", 0.0)) > 0.01:
		_hint_text = "KEEP HOLDING USE TO OPEN" if touch else "KEEP HOLDING [E] TO OPEN"
		col = UiKit.COLOR_GOLD_LIGHT
	elif ability_armed and not downed:
		_hint_text = "ABILITY AIM - PRESS ATTACK TO CAST - PRESS ABILITY TO CANCEL" if touch else "ABILITY AIM - LEFT CLICK: CAST AT CURSOR - R: CANCEL"
		col = Color("ffe28a")
	if _hint_text != "":
		var shown_hint := _hint_text.substr(0, 74)
		UiKit.draw_text_centered(ci, shown_hint, 321.0, 335.0, 8, Color(0.02, 0.03, 0.06, 0.9), true)
		UiKit.draw_text_centered(ci, shown_hint, 320.0, 334.0, 8, col, true)
	elif not result_overlay and not touch:
		# Keyboard strip: hidden in touch play, where the on-screen buttons show the way.
		UiKit.draw_text_centered(ci, "A/D MOVE  SPACE JUMP  LMB ATTACK  R ABILITY  RMB BLOCK  SHIFT DASH  Q POTION  E INTERACT  F REVIVE", 320.0, 337.0, 8, UiKit.COLOR_MUTED, false, true)
		UiKit.draw_text_centered(ci, "ESC: MENU", 320.0, 347.0, 8, UiKit.COLOR_MUTED, false, true)


func _draw_leave_confirm(ci: CanvasItem) -> void:
	ci.draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), Color(0.02, 0.03, 0.06, 0.7))
	UiKit.draw_panel(ci, Rect2(160, 60, 320, 240), UiKit.COLOR_PANEL, UiKit.COLOR_PANEL_BORDER, true, true)
	UiKit.draw_text_centered(ci, "MENU", 320, 72, 16, UiKit.COLOR_GOLD, true)
	UiKit.draw_text_centered(ci, "ONLINE MISSION - THE MISSION KEEPS RUNNING.", 320, 100, 8, UiKit.COLOR_CREAM)
	UiKit.draw_text_centered(ci, "LEAVING ENDS YOUR RUN. THE OTHERS PLAY ON.", 320, 114, 8, UiKit.COLOR_CREAM)
	UiKit.draw_text_centered(ci, "UP/DOWN: NAVIGATE   ENTER: SELECT   ESC: RESUME", 320, 268, 8, UiKit.COLOR_MUTED)


func _format_duration(seconds: float) -> String:
	var total := int(round(maxf(0.0, seconds)))
	return "%d:%02d" % [total / 60, total % 60]


func _draw_result_overlay(ci: CanvasItem) -> void:
	ci.draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), Color(0.02, 0.03, 0.06, 0.8))
	var success := str(results.get("result", "")) == "success"
	var title := "MISSION COMPLETE" if success else "MISSION FAILED"
	var title_col := Color("8de08a") if success else Color("ff6b5e")
	var reason := str(results.get("reason", ""))
	var subtitle := ""
	if success:
		subtitle = "ALL WAVES CLEARED AND ALL CIVILIANS RESCUED"
	else:
		match reason:
			"all_down":
				subtitle = "ALL PLAYERS ARE DOWNED"
			_:
				subtitle = "ALL PLAYERS ARE DOWNED" if reason == "" else reason.to_upper().replace("_", " ")
	UiKit.draw_panel(ci, Rect2(150, 20, 340, 316), UiKit.COLOR_PANEL, UiKit.COLOR_PANEL_BORDER, true, true)
	UiKit.draw_text_centered(ci, title, 320.0, 28.0, 24, title_col, true, true, 3, Color("1a0f08"), Vector2(2, 2))
	UiKit.draw_text_centered(ci, subtitle, 320.0, 56.0, 8, UiKit.COLOR_GOLD_LIGHT, true)
	UiKit.draw_text_centered(ci, str(start.get("missionName", "FOREST ROAD")).to_upper(), 320.0, 68.0, 8, UiKit.COLOR_MUTED)
	var stats: Dictionary = results.get("stats", {}) if results.get("stats", {}) is Dictionary else {}
	var rows := [
		["TIME", _format_duration(float(stats.get("durationSeconds", 0.0)))],
		["BANDITS DEFEATED", str(int(stats.get("banditsDefeated", 0)))],
		["CIVILIANS RESCUED", str(int(stats.get("civiliansRescued", 0)))],
		["DOWNS", str(int(stats.get("downs", 0)))],
		["REVIVES", str(int(stats.get("revives", 0)))],
		["POTION REVIVES", str(int(stats.get("potionRevives", 0)))],
		["LOOT COLLECTED", str(int(stats.get("lootCollected", 0)))],
		["CONTAINERS OPENED", str(int(stats.get("containersOpened", 0)))],
	]
	for i in rows.size():
		var row: Array = rows[i]
		var col_x := 186.0 if i % 2 == 0 else 330.0
		var row_y := 80.0 + float(i / 2) * 15.0
		UiKit.draw_text(ci, str(row[0]), Vector2(col_x, row_y), 8, UiKit.COLOR_MUTED)
		UiKit.draw_text_right(ci, str(row[1]), col_x + 124.0, row_y, 8, UiKit.COLOR_CREAM, true)
	ci.draw_rect(Rect2(176, 140, 288, 1), UiKit.COLOR_PANEL_BORDER)
	if Net.status != "connected":
		UiKit.draw_text_centered(ci, "RECONNECTING TO THE SERVER...", 320.0, 146.0, 8, UiKit.COLOR_AMBER, true)
	elif not success:
		# Co-op safety net: retry restarts at the current section; two wipes soften it.
		UiKit.draw_text_centered(ci, "ANY PLAYER CAN RETRY OR RETURN TO THE MAIN MENU", 320.0, 146.0, 8, UiKit.COLOR_CREAM)
		var cp_res: Variant = results.get("checkpoint", null)
		if cp_res is Dictionary:
			var cp: Dictionary = cp_res
			UiKit.draw_text_centered(ci, "RETRY RESTARTS AT SECTION %d: %s" % [int(cp.get("sectionIndex", 0)) + 1, str(cp.get("sectionName", "")).to_upper()], 320.0, 158.0, 8, UiKit.COLOR_GOLD_LIGHT, true)
			if int(cp.get("soften", 0)) > 0:
				UiKit.draw_text_centered(ci, "SOFT RETRY: ENEMY HEALTH %d%% AND +%d POTION" % [int(cp.get("enemyHpPercent", 80)), int(cp.get("bonusPotions", 1))], 320.0, 170.0, 8, Color("8de08a"), true)
			else:
				UiKit.draw_text_centered(ci, "WIPES AT THIS CHECKPOINT: %d  -  TWO WIPES GIVE SOFT RETRY HELP" % int(cp.get("wipes", 1)), 320.0, 170.0, 8, UiKit.COLOR_MUTED)
		else:
			UiKit.draw_text_centered(ci, "RETRY STARTS A NEW MISSION FOR THE WHOLE PARTY", 320.0, 158.0, 8, UiKit.COLOR_MUTED)
			UiKit.draw_text_centered(ci, "EVERY CONNECTED PLAYER SEES THIS RESULT", 320.0, 170.0, 8, UiKit.COLOR_MUTED)
	elif _coming_soon():
		# No further mission is configured: MORE MISSIONS COMING SOON.
		UiKit.draw_text_centered(ci, MissionProgression.COMING_SOON_TITLE, 320.0, 146.0, 8, UiKit.COLOR_GOLD_LIGHT, true)
		UiKit.draw_text_centered(ci, MissionProgression.COMING_SOON_LINE, 320.0, 158.0, 8, UiKit.COLOR_CREAM)
		UiKit.draw_text_centered(ci, "REPLAY THE MISSION OR RETURN TO THE MAIN MENU", 320.0, 170.0, 8, UiKit.COLOR_MUTED)
	else:
		var active := bool(next_status.get("active", false))
		var confirmed_names: Array = next_flow.confirmed_names() if next_flow != null else []
		var req := int(next_status.get("requiredCount", 0))
		var conf_n := confirmed_names.size()
		if bool(next_status.get("allConfirmed", false)):
			UiKit.draw_text_centered(ci, "ALL PLAYERS CONFIRMED - LOADING %s..." % str(next_status.get("nextMissionName", "NEXT MISSION")).to_upper(), 320.0, 146.0, 8, UiKit.COLOR_GREEN, true)
		elif conf_n > 0 or active:
			UiKit.draw_text_centered(ci, "CONFIRMED %d/%d: %s" % [conf_n, req, "  ".join(confirmed_names).to_upper() if conf_n > 0 else "-"], 320.0, 146.0, 8, UiKit.COLOR_GOLD_LIGHT, true)
			var waiting := []
			for pid in next_flow.pending_players():
				waiting.append(str(pid).to_upper())
			var wait_txt := "WAITING FOR: %s" % "  ".join(waiting) if waiting.size() > 0 else "WAITING FOR THE OTHER PLAYERS"
			UiKit.draw_text_centered(ci, wait_txt, 320.0, 158.0, 8, UiKit.COLOR_CREAM)
		else:
			UiKit.draw_text_centered(ci, "ALL WAVES CLEARED AND ALL CIVILIANS ARE SAFE", 320.0, 146.0, 8, UiKit.COLOR_CREAM)
			UiKit.draw_text_centered(ci, "EVERY CONNECTED PLAYER MUST CONFIRM NEXT MISSION", 320.0, 158.0, 8, UiKit.COLOR_GOLD_LIGHT, true)
		UiKit.draw_text_centered(ci, "THE NEXT MISSION LOADS ONLY WHEN EVERYONE HAS CONFIRMED", 320.0, 170.0, 8, UiKit.COLOR_MUTED)
	# Phase 7: server-validated profile progress for this player (XP, level, potions kept).
	var mine := _my_progress()
	if not mine.is_empty():
		var p_line := "PROFILE: +%d XP  -  LEVEL %d  -  POTIONS %d/3 SAVED" % [int(mine.get("xpGained", 0)), int(mine.get("level", 1)), int(mine.get("potions", 0))]
		if bool(mine.get("levelUp", false)):
			p_line = "LEVEL UP!  " + p_line
		UiKit.draw_text_centered(ci, p_line, 320.0, 188.0, 8, UiKit.COLOR_GOLD_LIGHT, true)
	# Replay rewards: this hero's rank and best time for the finished mission.
	if success and not mine.is_empty() and str(mine.get("rank", "")) != "":
		var r_line := "HERO RANK %s (%s)  -  BEST TIME %s" % [str(mine.get("rank", "")), str(mine.get("rankTitle", "")), _format_duration(float(mine.get("bestSeconds", 0.0)))]
		if bool(mine.get("newBestTime", false)):
			r_line += "  -  NEW BEST!"
		UiKit.draw_text_centered(ci, r_line, 320.0, 199.0, 8, UiKit.COLOR_CREAM, true)
	if success:
		_draw_weekly_list(ci)


## Replay rewards: true when the finished mission has medal rules (and so a
## weekly best-time list). Mission 2 has no rules yet.
func _weekly_applicable() -> bool:
	var wanted := str(start.get("missionId", ""))
	var m := HeroData.mission_by_id(wanted)
	if wanted != "" and str(m.get("id", "")) != wanted:
		return false
	return MedalRules.has_rules(m.get("medals", null))


## Replay rewards: this week's online best-time list (from leaderboard.weekly).
func _draw_weekly_list(ci: CanvasItem) -> void:
	if not _weekly_applicable():
		return
	ci.draw_rect(Rect2(176, 211, 288, 1), UiKit.COLOR_PANEL_BORDER)
	var weekly := Net.weekly_best
	if weekly.is_empty():
		UiKit.draw_text_centered(ci, "WEEKLY BEST: LOADING THIS WEEK'S LIST...", 320.0, 218.0, 8, UiKit.COLOR_MUTED)
		return
	var entries: Array = weekly.get("entries", []) if weekly.get("entries", []) is Array else []
	var m_name := str(HeroData.mission_by_id(str(start.get("missionId", ""))).get("name", "MISSION 1")).to_upper()
	UiKit.draw_text(ci, "WEEKLY BEST  -  %s" % m_name, Vector2(186.0, 217.0), 8, UiKit.COLOR_GOLD, true)
	UiKit.draw_text_right(ci, "WEEK %s" % str(weekly.get("weekId", "")), 454.0, 217.0, 8, UiKit.COLOR_MUTED)
	if entries.is_empty():
		UiKit.draw_text_centered(ci, "NO TIMES YET THIS WEEK  -  BE THE FIRST", 320.0, 236.0, 8, UiKit.COLOR_CREAM)
		return
	for i in mini(entries.size(), 5):
		if not (entries[i] is Dictionary):
			continue
		var e: Dictionary = entries[i]
		var ry := 230.0 + float(i) * 11.0
		UiKit.draw_text(ci, "%d. %s (%s)" % [int(e.get("place", i + 1)), str(e.get("name", "HERO")).to_upper(), str(e.get("heroId", "")).to_upper()], Vector2(186.0, ry), 8, UiKit.COLOR_CREAM if i > 0 else UiKit.COLOR_GOLD_LIGHT, i == 0)
		UiKit.draw_text_right(ci, "%s  %s" % [_format_duration(float(e.get("seconds", 0.0))), str(e.get("rank", ""))], 454.0, ry, 8, UiKit.COLOR_GOLD_LIGHT, i == 0)
	var shown := float(mini(entries.size(), 5))
	var you: Variant = weekly.get("you", null)
	if you is Dictionary:
		UiKit.draw_text_centered(ci, "YOUR WEEKLY PLACE: #%d  -  %s" % [int((you as Dictionary).get("place", 0)), _format_duration(float((you as Dictionary).get("seconds", 0.0)))], 320.0, 230.0 + shown * 11.0 + 2.0, 8, Color("8de08a"), true)
	var total := int(weekly.get("total", entries.size()))
	UiKit.draw_text_centered(ci, "%d %s THIS WEEK  -  THE LIST STARTS AGAIN MONDAY" % [total, "PLAYER" if total == 1 else "PLAYERS"], 320.0, 230.0 + shown * 11.0 + 13.0, 8, UiKit.COLOR_MUTED)


## Phase 7: this player's entry of the mission.result `progress` list (if any).
func _my_progress() -> Dictionary:
	var list: Variant = results.get("progress", [])
	if not (list is Array):
		return {}
	var me := str(Net.player_id)
	for entry in list:
		if entry is Dictionary and str(entry.get("playerId", "")) == me:
			return entry
	return {}


# ---------------------------------------------------------------------------
# Debug state (browser tests)
# ---------------------------------------------------------------------------

func _rect_info(ctrl: Control) -> Dictionary:
	var r := ctrl.get_global_rect()
	return {"x": r.position.x, "y": r.position.y, "w": r.size.x, "h": r.size.y}


func get_debug_state() -> Dictionary:
	var debug_buttons := {}
	for key in _buttons:
		var ctrl: Control = _buttons[key]
		if is_instance_valid(ctrl) and ctrl.is_visible_in_tree():
			debug_buttons[key] = _rect_info(ctrl)
	var players_out := []
	for id in players:
		var v: Dictionary = players[id]
		var rp: Vector2 = v.get("render_pos", Vector2.ZERO)
		players_out.append({
			"id": id, "name": v.get("name", ""), "heroId": v.get("heroId", ""),
			"x": v.get("x", 0.0), "y": v.get("y", 0.0), "renderX": rp.x, "renderY": rp.y,
			"hp": v.get("hp", 0.0), "maxHp": v.get("maxHp", 1.0), "mana": v.get("mana", 0.0), "maxMana": v.get("maxMana", 1.0),
			"downed": v.get("downed", false), "connected": v.get("connected", true),
			"potions": v.get("potions", 0), "shield": v.get("shield", 0.0),
			"anim": v.get("anim", ""), "facing": v.get("facing", 1),
			"stamina": v.get("stamina", 0.0), "maxStamina": v.get("maxStamina", 0.0),
			"blocking": v.get("blocking", false), "dashing": v.get("dashing", false),
			"frozen": v.get("frozen", false), "stunned": v.get("stunned", false),
			"buffs": v.get("buffs", []), "cooldowns": v.get("cooldowns", {}),
		})
	var enemies_out := []
	for id in enemies:
		var e: Dictionary = enemies[id]
		var erp: Vector2 = e.get("render_pos", Vector2.ZERO)
		enemies_out.append({
			"id": id, "enemyId": e.get("enemyId", ""), "name": e.get("name", ""),
			"x": e.get("x", 0.0), "y": e.get("y", 0.0), "renderX": erp.x, "renderY": erp.y,
			"hp": e.get("hp", 0.0), "maxHp": e.get("maxHp", 1.0), "alive": e.get("alive", true),
			"state": e.get("state", ""), "anim": e.get("anim", ""), "telegraph": e.get("telegraph", 0.0),
			"pendingAttack": e.get("pendingAttack", false), "pendingKind": e.get("pendingKind", ""),
			"wave": e.get("wave", 0), "frozen": e.get("frozen", false), "stunned": e.get("stunned", false),
		})
	var civs_out := []
	for id in civilians:
		var c: Dictionary = civilians[id]
		var crp: Vector2 = c.get("render_pos", Vector2.ZERO)
		civs_out.append({
			"id": id, "name": c.get("name", ""), "role": c.get("role", ""),
			"x": c.get("x", 0.0), "y": c.get("y", 0.0), "renderX": crp.x, "renderY": crp.y,
			"state": c.get("state", ""), "phase": c.get("phase", ""),
			"ropeHp": c.get("ropeHp", 0.0), "ropeMax": c.get("ropeMax", 0.0),
			"indicator": c.get("indicator", false), "anim": c.get("anim", ""),
			"claimedBy": c.get("claimedBy", ""), "reward": c.get("reward", null),
		})
	var lv: Dictionary = players.get(local_id, {})
	var toasts_txt := []
	for toast in _toasts:
		toasts_txt.append(str(toast["text"]))
	return {
		"view": "mp_mission",
		"active": active,
		"missionId": str(start.get("missionId", "")),
		"missionName": str(start.get("missionName", "")),
		"seed": int(start.get("seed", 0)),
		"width": width,
		"groundY": ground_y,
		"localId": local_id,
		"snapshots": 		snapshot_count,
		"eventsSeen": events_seen,
		"lastEvents": last_events.slice(maxi(0, last_events.size() - 24)),
		"you": you,
		"mission": mission_state,
		"checkpoint": checkpoint_info,
		"bossCutscene": _boss_cutscene_debug(),
		"progress": _my_progress(),
		"beingRevivedProgress": being_revived_progress,
		"local": {
			"x": lv.get("x", 0.0), "y": lv.get("y", 0.0),
			"renderX": local_render.x, "renderY": local_render.y,
			"predX": local_pred.x, "predY": local_pred.y,
			"serverX": local_server.x, "onGround": local_on_ground,
			"floorY": local_ground_y, "crouching": _dbg_crouching,
			"aimX": local_aim_world.x, "aimY": local_aim_world.y,
			"abilityArmed": ability_armed, "dashTime": _dash_time, "dashCooldown": _dash_cd,
			"stamina": lv.get("stamina", 0.0), "maxStamina": lv.get("maxStamina", 0.0),
			"blocking": lv.get("blocking", false), "dashing": lv.get("dashing", false),
			"hp": lv.get("hp", 0.0), "maxHp": lv.get("maxHp", 1.0),
			"mana": lv.get("mana", 0.0), "maxMana": lv.get("maxMana", 1.0),
			"potions": lv.get("potions", 0), "downed": lv.get("downed", false),
			"facing": lv.get("facing", 1), "anim": lv.get("anim", ""),
			"buffs": lv.get("buffs", []), "cooldowns": lv.get("cooldowns", {}),
		},
		"players": players_out,
		"enemies": enemies_out,
		"civilians": civs_out,
		"containers": containers,
		"pickups": pickups,
		"waves": waves,
		"projectileCount": projectiles.size(),
		"areaCount": areas.size(),
		"toasts": toasts_txt,
		"hint": _hint_text,
		"result": results,
		"resultOverlay": result_overlay,
		"confirmLeave": confirm_leave,
		"nextStatus": next_status,
		"weekly": Net.weekly_best.duplicate(true),
		"nextConfirm": next_flow.to_debug() if next_flow != null else {},
		"nextPending": next_pending,
		"mute": {"music": Settings.is_muted("music"), "sfx": Settings.is_muted("sfx")},
		"buttons": debug_buttons,
		"camera": {"x": camera.get_screen_center_position().x if camera != null and is_instance_valid(camera) else 0.0},
		"inputDebug": {
			"locked": _dbg_input_locked, "moveAxis": _dbg_move_axis, "holdsRevive": _dbg_holds_revive,
			"blocked": _dbg_blocked, "frozen": _dbg_frozen, "downed": _dbg_downed,
			"abilityArmed": ability_armed, "dashTime": _dash_time, "dashCooldown": _dash_cd,
			"netInput": Net.get_debug_state().get("input", {}),
		},
	}
