extends Control

## Application root (main scene). Swaps between the loading screen, menus and
## the mission screens, drains the browser test queue, plays the Phase 9
## screen transition fade, routes the music per screen, handles the F11
## fullscreen key and publishes the current state for the browser test
## harness (window.__realmbreakers).

const SCREENS := {
	"loading": "res://src/ui/loading_screen.gd",
	"main_menu": "res://src/ui/main_menu.gd",
	"character_select": "res://src/ui/character_select.gd",
	"multiplayer": "res://src/ui/multiplayer_menu.gd",
	"lobby": "res://src/ui/lobby_screen.gd",
	"settings": "res://src/ui/settings_menu.gd",
	"credits": "res://src/ui/credits_screen.gd",
	"test_level": "res://src/gameplay/test_level.gd",
	"combat_arena": "res://src/arena/arena.gd",
	"mission": "res://src/mission/mission.gd",
	"mp_mission": "res://src/mission/mp_mission.gd",
	"cutscene": "res://src/ui/cutscene_screen.gd",
}

const VERSION := "1.0.0"
const PHASE := 10
const PUBLISH_INTERVAL := 0.1
const FADE_SECONDS := 0.24

var _current_screen: Node
var _current_name := ""
var _publish_accum := 0.0
var _publish_ms := 0.0
var _publish_bytes := 0
var _hero_id := ""
var _hero_name := ""
var _players: Array = []
var _transitions := 0
# Pre-mission cutscene routing (online rooms): the key (room:mission) of the
# mission whose cutscene/start is already routed, and what the queued swap is.
var _progression: MissionProgression = null
var _cutscene_key := ""
var _mp_route := ""

# Phase 9: screen transition fade (fades in from the deep navy backdrop on
# every screen change; the screen itself swaps immediately so input and tests
# never wait for the animation).
var _fade_layer: CanvasLayer
var _fade_rect: ColorRect
var _fade_tween: Tween
var _fullscreen_toggles := 0

# In-game settings overlay: the full settings screen opened on top of the
# running game (solo mission, combat arena or online mission). The game screen
# stays loaded but frozen (process_mode DISABLED) under it; BACK / ESC closes
# the overlay and returns to the game.
var _settings_overlay: Control = null
var _settings_layer: CanvasLayer = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	WebBridge.install()
	_build_transition()
	Net.room_state_changed.connect(_on_net_room_state)
	Net.room_closed.connect(_on_net_room_closed)
	Net.mission_started.connect(_on_net_mission_started)
	Net.mission_result_received.connect(_on_net_mission_result)
	_show_screen("loading")


func _build_transition() -> void:
	_fade_layer = CanvasLayer.new()
	_fade_layer.name = "TransitionLayer"
	_fade_layer.layer = 30
	add_child(_fade_layer)
	_fade_rect = ColorRect.new()
	_fade_rect.name = "Fade"
	_fade_rect.color = Color(0.027, 0.047, 0.086, 0.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_layer.add_child(_fade_rect)


## Plays the short fade-in from the navy backdrop after a screen swap.
func _play_transition() -> void:
	if _fade_rect == null:
		return
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_rect.color = Color(0.027, 0.047, 0.086, 0.94)
	_fade_tween = create_tween()
	_fade_tween.tween_property(_fade_rect, "color:a", 0.0, FADE_SECONDS).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


func _process(delta: float) -> void:
	WebBridge.drain_test_queue()
	_publish_accum += delta
	if _publish_accum >= PUBLISH_INTERVAL:
		_publish_accum = 0.0
		_publish()


func _show_screen(screen_name: String, payload: Dictionary = {}) -> void:
	if not SCREENS.has(screen_name):
		push_error("Unknown screen: " + screen_name)
		return
	# Any real screen swap closes an open in-game settings overlay first.
	_dismiss_settings_overlay(false)
	if _current_screen != null and is_instance_valid(_current_screen):
		remove_child(_current_screen)
		_current_screen.queue_free()
		_current_screen = null

	var script_res: Script = load(SCREENS[screen_name])
	if script_res == null:
		push_error("Missing screen script: " + str(SCREENS[screen_name]))
		return
	var screen: Node = script_res.new()
	screen.name = "Screen_" + screen_name
	if screen.has_signal("navigate"):
		screen.connect("navigate", _on_screen_navigate)
	if screen.has_method("setup"):
		screen.call("setup", payload)
	add_child(screen)
	if screen is Control:
		(screen as Control).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_current_screen = screen
	_current_name = screen_name
	_transitions += 1
	if screen_name == "test_level" or screen_name == "combat_arena" or screen_name == "mission":
		_hero_id = str(payload.get("heroId", ""))
		_hero_name = str(payload.get("heroName", ""))
	else:
		_hero_id = ""
		_hero_name = ""
	_players = []
	if screen_name == "mission":
		var listed: Variant = payload.get("players", [])
		if listed is Array:
			_players = (listed as Array).duplicate(true)
	if screen_name != "loading":
		_play_transition()
	# The cutscene keeps the online route key while it plays; every other swap
	# clears it (the next room.state / mission.start then routes the next mission).
	if screen_name != "cutscene":
		_mp_route = ""
		if screen_name != "mp_mission":
			_cutscene_key = ""
	if has_node("/root/Audio"):
		Audio.on_screen(screen_name)
	_publish()


func _on_screen_navigate(screen_name: String, payload: Dictionary) -> void:
	# In-game settings: the game screen emits navigate("settings", {overlay: true}).
	# The full settings screen opens on top of it instead of replacing it.
	if screen_name == "settings" and bool(payload.get("overlay", false)):
		call_deferred("_open_settings_overlay")
		return
	if screen_name == "__close_settings":
		call_deferred("_close_settings_overlay")
		return
	# Safety net: a cutscene or mission that ends after the room closed must not
	# open the online mission screen with a dead session.
	if screen_name == "mp_mission" and (Net.room.is_empty() or Net.start_payload.is_empty()):
		call_deferred("_show_screen", "multiplayer", {})
		return
	call_deferred("_show_screen", screen_name, payload)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_F11:
			_toggle_fullscreen()
			get_viewport().set_input_as_handled()


## Opens the full settings menu over the running game screen. The game behind
## it is frozen (no simulation, no input) until the menu closes.
func _open_settings_overlay() -> void:
	if _settings_overlay != null and is_instance_valid(_settings_overlay):
		return
	if _current_screen == null or not is_instance_valid(_current_screen):
		return
	if _current_name == "settings" or _current_name == "loading":
		return
	var script_res: Script = load(SCREENS["settings"])
	if script_res == null:
		push_error("Missing screen script: " + str(SCREENS["settings"]))
		return
	_current_screen.process_mode = Node.PROCESS_MODE_DISABLED
	_settings_layer = CanvasLayer.new()
	_settings_layer.name = "SettingsOverlayLayer"
	_settings_layer.layer = 26
	add_child(_settings_layer)
	var screen: Control = script_res.new()
	screen.name = "SettingsOverlay"
	if screen.has_signal("navigate"):
		screen.connect("navigate", _on_screen_navigate)
	if screen.has_method("setup"):
		screen.call("setup", {"overlay": true, "returnScreen": "__close_settings"})
	_settings_layer.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Swallow clicks on empty parts of the menu so they never reach the game
	# buttons behind it.
	screen.mouse_filter = Control.MOUSE_FILTER_STOP
	_settings_overlay = screen
	_play_transition()
	_publish()


## Closes the in-game settings overlay and unfreezes the game screen under it.
func _close_settings_overlay() -> void:
	_dismiss_settings_overlay(true)


func _dismiss_settings_overlay(restore_game: bool) -> void:
	if _settings_overlay != null and is_instance_valid(_settings_overlay):
		_settings_overlay.queue_free()
	_settings_overlay = null
	if _settings_layer != null and is_instance_valid(_settings_layer):
		_settings_layer.queue_free()
	_settings_layer = null
	if restore_game and _current_screen != null and is_instance_valid(_current_screen):
		_current_screen.process_mode = Node.PROCESS_MODE_INHERIT
	if restore_game:
		_play_transition()
		_publish()


## F11 fullscreen toggle (also reachable from Settings > Display).
## Settings.set_fullscreen applies it through DisplayServer (on the web this
## asks the browser for fullscreen; browsers need a real key or click gesture).
func _toggle_fullscreen() -> void:
	_fullscreen_toggles += 1
	Settings.set_fullscreen(not Settings.fullscreen)


## Browser verification helper (WebBridge debug target "app").
func debug_command(cmd: String, _args: Dictionary = {}) -> void:
	match cmd:
		"fullscreen":
			_toggle_fullscreen()
		"transition":
			_play_transition()
		"skipCutscene":
			if _current_screen != null and is_instance_valid(_current_screen) and _current_screen.has_method("debug_skip"):
				_current_screen.call("debug_skip")
		"openSettings":
			_open_settings_overlay()
		"closeSettings":
			_close_settings_overlay()
		_:
			pass


# ---------------------------------------------------------------------------
# Phase 5: online party navigation (server-driven screens)
# ---------------------------------------------------------------------------

func _on_net_room_state(room: Dictionary) -> void:
	if room.is_empty():
		return
	var room_state := str(room.get("state", ""))
	if room_state == "lobby":
		if _current_name != "lobby":
			call_deferred("_show_screen", "lobby", {})
	elif room_state == "active" or room_state == "results":
		_route_mp_mission()


func _on_net_mission_started(_start: Dictionary) -> void:
	# A mission.start can arrive right after the room.state switch (or on reconnect).
	_route_mp_mission()


## Cutscene definition of a mission from missions.json ({} when none).
func _cutscene_for_mission(mission_id: String) -> Dictionary:
	if mission_id == "":
		return {}
	if _progression == null:
		_progression = MissionProgression.new()
	return _progression.cutscene_of(mission_id)


## Online: enter the mission, but play the mission's story cutscene first when
## it has one (missions.json -> cutscene). A page resume into a mission that is
## already running skips the cutscene. The cutscene screen then opens
## mp_mission with the same mission.start payload.
## Online: a resumed session in a finished room (page reload on the result
## screen). The server sends room.state and then the last result, but no
## mission.start, so route to the results screen (mp_mission reads
## Net.last_result when the start payload is empty).
func _on_net_mission_result(_result_msg: Dictionary) -> void:
	if _current_name == "mp_mission" or _current_name == "cutscene":
		return
	if str(Net.room.get("state", "")) != "results":
		return
	call_deferred("_route_mp_mission")


func _route_mp_mission() -> void:
	var start: Dictionary = Net.start_payload
	if _current_name == "mp_mission":
		return
	if start.is_empty():
		if str(Net.room.get("state", "")) != "results" or Net.last_result.is_empty():
			return
		Net.resumed = false
		_mp_route = ""
		_cutscene_key = ""
		call_deferred("_show_screen", "mp_mission", {})
		return
	var mission_id := str(start.get("missionId", ""))
	var key := "%s:%s" % [str(Net.room.get("code", "")), mission_id]
	if _mp_route != "" and _cutscene_key == key:
		return
	# A resumed session that lands directly in a running mission (not through
	# the lobby) joined the mission late: no cutscene for it.
	var resumed_into_mission := bool(Net.resumed) and _current_name != "lobby"
	Net.resumed = false
	var cut := _cutscene_for_mission(mission_id)
	_mp_route = "cutscene" if not cut.is_empty() and not resumed_into_mission else "mission"
	_cutscene_key = key
	if _mp_route == "cutscene":
		call_deferred("_show_screen", "cutscene", {
			"missionId": mission_id,
			"cutscene": cut,
			"next": "mp_mission",
			"nextPayload": {"start": start},
			"context": "coop",
		})
	else:
		call_deferred("_show_screen", "mp_mission", {"start": start})


func _on_net_room_closed(_reason: String, _message: String) -> void:
	if _current_name == "lobby" or _current_name == "mp_mission" or _current_name == "cutscene":
		call_deferred("_show_screen", "multiplayer", {})


func _publish() -> void:
	var started_usec := Time.get_ticks_usec()
	var screen_data := {}
	if _current_screen != null and is_instance_valid(_current_screen) and _current_screen.has_method("get_debug_state"):
		screen_data = _current_screen.call("get_debug_state")
	var audio_state := {}
	if has_node("/root/Audio"):
		audio_state = Audio.get_debug_state()
	var state := {
		"app": "realmbreakers",
		"version": VERSION,
		"phase": PHASE,
		"net": Net.get_debug_state(),
		"profile": Profile.to_debug(),
		"audio": audio_state,
		"screen": _current_name,
		"overlay": "settings" if _settings_overlay != null and is_instance_valid(_settings_overlay) else "",
		"transitions": _transitions,
		"platform": "web" if OS.has_feature("web") else OS.get_name(),
		"display": {
			"fullscreen": Settings.fullscreen,
			"fullscreenToggles": _fullscreen_toggles,
			"viewport": [int(get_viewport().get_visible_rect().size.x), int(get_viewport().get_visible_rect().size.y)],
			"window": [int(get_window().size.x), int(get_window().size.y)],
			"stretchMode": str(ProjectSettings.get_setting("display/window/stretch/mode", "")),
			"aspect": str(ProjectSettings.get_setting("display/window/stretch/aspect", "")),
			"contentScaleMode": int(get_window().content_scale_mode),
			"contentScaleFactor": get_window().content_scale_factor,
			"dsSize": [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y],
			"vpSize": [int(get_viewport().size.x), int(get_viewport().size.y)],
			"renderSize": [int(get_viewport().get_texture().get_size().x), int(get_viewport().get_texture().get_size().y)],
		},
		"perf": {
			"fps": Engine.get_frames_per_second(),
			"processMs": snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01),
			"physicsMs": snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.01),
			"drawCalls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
			"objects": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
			"publishMs": snappedf(_publish_ms, 0.01),
			"publishBytes": _publish_bytes,
			"frames": Engine.get_process_frames(),
			"physicsFrames": Engine.get_physics_frames(),
			"nowMs": Time.get_ticks_msec(),
		},
		"hero": {"id": _hero_id, "name": _hero_name},
		"players": _players,
		"data": screen_data,
	}
	var json_text := JSON.stringify(state)
	_publish_bytes = json_text.length()
	WebBridge.publish(json_text)
	_publish_ms = float(Time.get_ticks_usec() - started_usec) / 1000.0
