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
	"feedback": "res://src/ui/feedback_screen.gd",
	"account": "res://src/ui/account_screen.gd",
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
## Gameplay screens that get the touch controls overlay (phone / tablet).
const TOUCH_SCREENS := ["mission", "mp_mission", "combat_arena", "test_level"]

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

# In-game overlay: the full settings screen or the feedback form opened on top
# of the running game (solo mission, combat arena or online mission). The game
# screen stays loaded but frozen (process_mode DISABLED) under it; BACK / ESC
# closes the overlay and returns to the game. _overlay_kind is "settings",
# "feedback" or "" (no overlay). The variable names stay *_settings_overlay for
# the single overlay slot (2026-12-23: the feedback form reuses it).
var _settings_overlay: Control = null
var _settings_layer: CanvasLayer = null
var _overlay_kind := ""

# Player feedback and automatic error reports (2026-12-23). The browser error
# capture (WebBridge) fills window.__rbErrors; App drains it twice a second,
# reports each unique error once (at most MAX_REPORTED_ERRORS per session) to
# POST /error-report and keeps the counters in the published state.
var _report_http: HTTPRequest = null
var _report_queue: Array = []
var _report_busy := false
var _report_seen: Dictionary = {}
var _report_poll := 0.0
var _reports_sent := 0
var _reports_failed := 0
var _reports_skipped := 0
var _recent_errors: Array = []

# Touch play (phone / tablet): the gate screens ("rotate" / "computer") and
# the on-screen stick and buttons laid over the gameplay screens.
var _touch_layer: CanvasLayer = null
var _touch_controls: Control = null
var _gate_layer: CanvasLayer = null
var _gate_canvas: Control = null
var _gate_kind := ""
var _gate_clock := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	WebBridge.install()
	_build_error_reporter()
	_build_transition()
	Net.room_state_changed.connect(_on_net_room_state)
	Net.room_closed.connect(_on_net_room_closed)
	Net.mission_started.connect(_on_net_mission_started)
	Net.mission_result_received.connect(_on_net_mission_result)
	Touch.changed.connect(_on_touch_changed)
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
	if _touch_controls != null and is_instance_valid(_touch_controls):
		_touch_controls.blocked = _touch_input_blocked()
	if _gate_layer != null:
		_gate_clock += delta
		if _gate_canvas != null and is_instance_valid(_gate_canvas):
			_gate_canvas.queue_redraw()
	_poll_error_reports(delta)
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
	_sync_gate()
	_sync_touch_controls()


func _on_screen_navigate(screen_name: String, payload: Dictionary) -> void:
	# In-game overlays: the game screen emits navigate("settings" / "feedback",
	# {overlay: true}). The full screen opens on top of the game instead of
	# replacing it. Requests to close come back as "__close_settings" (old
	# name, still used by the settings screen) or "__close_overlay".
	if (screen_name == "settings" or screen_name == "feedback") and bool(payload.get("overlay", false)):
		call_deferred("_open_overlay", screen_name)
		return
	if screen_name == "__close_settings" or screen_name == "__close_overlay":
		call_deferred("_close_overlay")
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


## Opens the settings menu over the running game screen (debug and old callers).
func _open_settings_overlay() -> void:
	_open_overlay("settings")


## Opens an overlay screen ("settings" or "feedback") over the running game
## screen. The game behind it is frozen (no simulation, no input) until the
## overlay closes. Asking for the other overlay swaps the open one.
func _open_overlay(screen_name: String) -> void:
	if screen_name != "settings" and screen_name != "feedback":
		return
	if _current_screen == null or not is_instance_valid(_current_screen):
		return
	if _current_name == "settings" or _current_name == "feedback" or _current_name == "loading":
		return
	var same_open := _settings_overlay != null and is_instance_valid(_settings_overlay) and _overlay_kind == screen_name
	if same_open:
		return
	_dismiss_settings_overlay(false)
	var script_res: Script = load(SCREENS[screen_name])
	if script_res == null:
		push_error("Missing screen script: " + str(SCREENS[screen_name]))
		return
	_current_screen.process_mode = Node.PROCESS_MODE_DISABLED
	_settings_layer = CanvasLayer.new()
	_settings_layer.name = "OverlayLayer"
	_settings_layer.layer = 26
	add_child(_settings_layer)
	var screen: Control = script_res.new()
	screen.name = "Overlay_" + screen_name
	if screen.has_signal("navigate"):
		screen.connect("navigate", _on_screen_navigate)
	if screen.has_method("setup"):
		screen.call("setup", {"overlay": true, "returnScreen": "__close_overlay"})
	_settings_layer.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Swallow clicks on empty parts of the menu so they never reach the game
	# buttons behind it.
	screen.mouse_filter = Control.MOUSE_FILTER_STOP
	_settings_overlay = screen
	_overlay_kind = screen_name
	_play_transition()
	_publish()


## Closes the open overlay (settings or feedback) and unfreezes the game screen.
func _close_overlay() -> void:
	_dismiss_settings_overlay(true)


## Old name kept for the settings debug command and any existing callers.
func _close_settings_overlay() -> void:
	_dismiss_settings_overlay(true)


func _dismiss_settings_overlay(restore_game: bool) -> void:
	if _settings_overlay != null and is_instance_valid(_settings_overlay):
		_settings_overlay.queue_free()
	_settings_overlay = null
	_overlay_kind = ""
	if _settings_layer != null and is_instance_valid(_settings_layer):
		_settings_layer.queue_free()
	_settings_layer = null
	if restore_game:
		_apply_screen_freeze(false)
		# Let the game screen take keyboard focus back (pause menu / in-game menu).
		if _current_screen != null and is_instance_valid(_current_screen) and _current_screen.has_method("on_overlay_closed"):
			_current_screen.call("on_overlay_closed")
		_play_transition()
		_publish()
		_sync_touch_controls()


## F11 fullscreen toggle (also reachable from Settings > Display).
## Settings.set_fullscreen applies it through DisplayServer (on the web this
## asks the browser for fullscreen; browsers need a real key or click gesture).
func _toggle_fullscreen() -> void:
	_fullscreen_toggles += 1
	Settings.set_fullscreen(not Settings.fullscreen)


## Browser verification helper (WebBridge debug target "app").
func debug_command(cmd: String, args: Dictionary = {}) -> void:
	match cmd:
		"fullscreen":
			_toggle_fullscreen()
		"transition":
			_play_transition()
		"skipCutscene":
			if _current_screen != null and is_instance_valid(_current_screen) and _current_screen.has_method("debug_skip"):
				_current_screen.call("debug_skip")
		"startMission":
			# Browser verification helper: enter a solo mission with one hero,
			# the same payload character select sends (skips the hero screen).
			var hero_id := str(args.get("heroId", "archer"))
			var mission_id := str(args.get("missionId", "mission_1_bandit_territory"))
			_show_screen("mission", {
				"mode": "solo",
				"heroId": hero_id,
				"heroName": str(args.get("heroName", "")),
				"players": [],
				"allowDuplicates": false,
				"missionId": mission_id,
			})
		"openSettings":
			_open_overlay("settings")
		"openFeedback":
			_open_overlay("feedback")
		"openAccount":
			_show_screen("account", {"from": "main_menu"})
		"closeSettings":
			_close_overlay()
		"closeOverlay":
			_close_overlay()
		"forceTouch":
			Touch.debug_force(str(args.get("device", "phone")), int(args.get("w", 844)), int(args.get("h", 390)), bool(args.get("touch", true)))
		"clearTouch":
			Touch.debug_clear()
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
	# A resumed session or a drop-in rejoin that lands directly in a running
	# mission (not through the lobby) joined the mission late: no cutscene for it.
	var resumed_into_mission := bool(Net.resumed) or _current_name != "lobby"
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
	var overlay_data := {}
	if _settings_overlay != null and is_instance_valid(_settings_overlay) and _settings_overlay.has_method("get_debug_state"):
		overlay_data = _settings_overlay.call("get_debug_state")
	var state := {
		"app": "realmbreakers",
		"version": VERSION,
		"phase": PHASE,
		"net": Net.get_debug_state(),
		"profile": Profile.to_debug(),
		"account": Account.to_debug(),
		"audio": audio_state,
		"screen": _current_name,
		"overlay": _overlay_kind if _settings_overlay != null and is_instance_valid(_settings_overlay) else "",
		"overlayData": overlay_data,
		"reports": {
			"sent": _reports_sent,
			"failed": _reports_failed,
			"skipped": _reports_skipped,
			"queued": _report_queue.size() + (1 if _report_busy else 0),
			"budget": FeedbackClient.MAX_REPORTED_ERRORS,
			"seen": _report_seen.size(),
			"lastErrors": _recent_errors.duplicate(true),
		},
		"gate": _gate_kind,
		"touch": Touch.get_debug_state(),
		"touchControls": _touch_controls.get_debug_state() if _touch_controls != null and is_instance_valid(_touch_controls) else {},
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


# ---------------------------------------------------------------------------
# Player feedback and automatic error reports (2026-12-23)
# ---------------------------------------------------------------------------

func _build_error_reporter() -> void:
	if _report_http != null and is_instance_valid(_report_http):
		return
	_report_http = HTTPRequest.new()
	_report_http.name = "ErrorReportHttp"
	_report_http.timeout = 6.0
	add_child(_report_http)
	_report_http.request_completed.connect(_on_report_request_completed)


## Drains the browser error queue twice a second (web only) and sends each new
## error once as POST /error-report until the session budget is used up. Old
## errors still reach a player feedback message through the context.
func _poll_error_reports(delta: float) -> void:
	_report_poll += delta
	if _report_poll < 0.5:
		return
	_report_poll = 0.0
	if not WebBridge.is_web():
		return
	var fresh: Array = WebBridge.drain_errors()
	if fresh.is_empty():
		return
	var in_flight := _report_queue.size() + (1 if _report_busy else 0)
	var remaining: int = maxi(0, FeedbackClient.MAX_REPORTED_ERRORS - _reports_sent - in_flight)
	var accepted: Array = FeedbackClient.new_errors(fresh, _report_seen, remaining)
	_reports_skipped += fresh.size() - accepted.size()
	for item in accepted:
		if item is Dictionary:
			var error: Dictionary = item
			_recent_errors.append({
				"kind": FeedbackClient.normalize_error_source(str(error.get("kind", ""))),
				"message": FeedbackClient.sanitize_text(str(error.get("message", "")), 200),
			})
	if _recent_errors.size() > FeedbackClient.RECENT_ERRORS_KEPT:
		_recent_errors = _recent_errors.slice(_recent_errors.size() - FeedbackClient.RECENT_ERRORS_KEPT)
	if accepted.is_empty():
		return
	var base := FeedbackClient.server_base_url()
	if base == "" or _report_http == null or not is_instance_valid(_report_http):
		_reports_skipped += accepted.size()
		return
	for item in accepted:
		if not (item is Dictionary):
			continue
		var payload := FeedbackClient.build_error_payload(item, feedback_context(), Profile.profile_key())
		if payload.is_empty():
			_reports_skipped += 1
			continue
		_report_queue.append({"url": base + "/error-report", "payload": payload})
	_pump_error_reports()


## Sends the next queued error report. One request at a time, no retry.
func _pump_error_reports() -> void:
	if _report_busy or _report_http == null or not is_instance_valid(_report_http) or _report_queue.is_empty():
		return
	var job: Dictionary = _report_queue.pop_front()
	_report_busy = true
	var body := JSON.stringify(job.get("payload", {}))
	var err := _report_http.request(str(job.get("url", "")), ["Content-Type: application/json"], HTTPClient.METHOD_POST, body)
	if err != OK:
		_report_busy = false
		_reports_failed += 1
		_pump_error_reports()


func _on_report_request_completed(result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_report_busy = false
	if result == HTTPRequest.RESULT_SUCCESS and response_code == 200:
		_reports_sent += 1
	else:
		_reports_failed += 1
	_pump_error_reports()


## The facts that go with every feedback message and automatic error report:
## game version, current screen, what the screen is doing, performance now
## (FPS, frame time, window size), network status, the device/browser facts
## and the latest errors seen this session.
func feedback_context() -> Dictionary:
	var screen_summary := {}
	if _current_screen != null and is_instance_valid(_current_screen) and _current_screen.has_method("feedback_state"):
		var from_screen: Variant = _current_screen.call("feedback_state")
		if from_screen is Dictionary:
			screen_summary = (from_screen as Dictionary).duplicate(true)
	var net_state: Dictionary = Net.get_debug_state()
	var room: Dictionary = {}
	if net_state.get("room") is Dictionary:
		room = net_state.get("room", {})
	var context := {
		"version": VERSION,
		"phase": PHASE,
		"screen": _current_name,
		"overlay": _overlay_kind,
		"heroId": _hero_id,
		"heroName": _hero_name,
		"fps": int(round(Engine.get_frames_per_second())),
		"processMs": snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.1),
		"physicsMs": snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.1),
		"window": [int(get_window().size.x), int(get_window().size.y)],
		"viewport": [int(get_viewport().get_visible_rect().size.x), int(get_viewport().get_visible_rect().size.y)],
		"netStatus": str(net_state.get("status", "")),
		"netRoom": str(room.get("code", "")),
		"netPlayers": (room.get("players", []) as Array).size() if room.get("players") is Array else 0,
		"netLatencyMs": int(net_state.get("latencyMs", 0)),
		"deviceClass": Touch.device_class,
		"touchControls": Touch.controls_active,
		"touchPoints": Touch.touch_points,
		"recentErrors": _recent_errors.duplicate(true),
		"device": FeedbackClient.device_info(),
	}
	for key in screen_summary:
		context[str(key)] = screen_summary[key]
	return context


# ---------------------------------------------------------------------------
# Touch play: device gate screens and the on-screen controls overlay
# ---------------------------------------------------------------------------

func _on_touch_changed() -> void:
	_sync_gate()
	_sync_touch_controls()
	_publish()


## True while something other than the game owns the input: a gate screen, the
## settings overlay, or a pause / result / story panel of the current screen.
func _touch_input_blocked() -> bool:
	if _gate_layer != null:
		return true
	if _settings_overlay != null and is_instance_valid(_settings_overlay):
		return true
	if _current_screen != null and is_instance_valid(_current_screen) and _current_screen.has_method("touch_controls_blocked"):
		return bool(_current_screen.call("touch_controls_blocked"))
	return false


## Shows, updates or removes the touch controls overlay for the current screen.
func _sync_touch_controls() -> void:
	var want := Touch.controls_active and TOUCH_SCREENS.has(_current_name)
	if want and (_touch_controls == null or not is_instance_valid(_touch_controls)):
		var script_res: Script = load("res://src/core/touch_controls.gd")
		if script_res != null:
			_touch_layer = CanvasLayer.new()
			_touch_layer.name = "TouchControlsLayer"
			_touch_layer.layer = 4
			add_child(_touch_layer)
			_touch_controls = script_res.new()
			_touch_controls.name = "TouchControls"
			_touch_layer.add_child(_touch_controls)
			_touch_controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _touch_controls == null or not is_instance_valid(_touch_controls):
		return
	_touch_controls.enabled = want
	_touch_controls.blocked = _touch_input_blocked()
	if not want:
		_touch_controls.release_all()
	if _touch_layer != null and is_instance_valid(_touch_layer):
		_touch_layer.visible = want


## Adds, updates or removes the gate screen ("rotate" / "computer"). While a
## gate is shown the current screen is frozen and the logical canvas matches
## the gate: portrait for "rotate" (so the text fills a turned phone),
## landscape for "computer".
func _sync_gate() -> void:
	var gate := Touch.gate_state()
	var win := get_window()
	if gate == "":
		if _gate_layer != null:
			if _gate_layer.get_parent() != null:
				remove_child(_gate_layer)
			_gate_layer.queue_free()
			_gate_layer = null
			_gate_canvas = null
		_gate_kind = ""
		if win.content_scale_size != Touch.DEFAULT_LANDSCAPE:
			win.content_scale_size = Touch.DEFAULT_LANDSCAPE
			win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
		_apply_screen_freeze(false)
		return
	if _gate_layer == null:
		_gate_layer = CanvasLayer.new()
		_gate_layer.name = "TouchGateLayer"
		_gate_layer.layer = 28
		add_child(_gate_layer)
		_gate_canvas = Control.new()
		_gate_canvas.name = "TouchGate"
		_gate_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
		_gate_layer.add_child(_gate_canvas)
		_gate_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_gate_canvas.draw.connect(_draw_gate.bind(_gate_canvas))
	if gate != _gate_kind:
		_gate_kind = gate
		win.content_scale_size = Touch.PORTRAIT_LOGICAL if gate == "rotate" else Touch.LANDSCAPE_LOGICAL
		win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
		if _gate_canvas != null and is_instance_valid(_gate_canvas):
			_gate_canvas.queue_redraw()
	_apply_screen_freeze(true)


## Freezes the current screen under a gate screen or the settings overlay, and
## wakes it when both are gone.
func _apply_screen_freeze(frozen: bool) -> void:
	if _current_screen == null or not is_instance_valid(_current_screen):
		return
	var settings_open := _settings_overlay != null and is_instance_valid(_settings_overlay)
	var disabled := frozen or _gate_layer != null or settings_open
	_current_screen.process_mode = Node.PROCESS_MODE_DISABLED if disabled else Node.PROCESS_MODE_INHERIT


func _draw_gate(ci: Control) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, ci.size), UiKit.COLOR_BG)
	if _gate_kind == "rotate":
		_draw_rotate_gate(ci)
	else:
		_draw_computer_gate(ci)


## Largest pixel font size (from start, then 24 / 16 / 8) that fits max_width.
func _fit_size(text: String, max_width: float, start: int, bold := true) -> int:
	for size in [start, 24, 16, 8]:
		if int(size) > start:
			continue
		if UiKit.text_size(text, int(size), bold).x <= max_width:
			return int(size)
	return 8


## Pixel-art rectangle outline with a dim inner screen (a phone or a monitor).
func _draw_outline_box(ci: CanvasItem, rect: Rect2, col: Color, width: float, horizontal_screen: bool) -> void:
	ci.draw_rect(rect, col, false, width)
	var inner := rect.grow(-width - 2.0)
	if horizontal_screen:
		inner = Rect2(inner.position.x + 7.0, inner.position.y, inner.size.x - 14.0, inner.size.y)
	else:
		inner = Rect2(inner.position.x, inner.position.y + 7.0, inner.size.x, inner.size.y - 14.0)
	if inner.size.x > 4.0 and inner.size.y > 4.0:
		ci.draw_rect(inner, Color(col.r, col.g, col.b, minf(1.0, col.a * 0.40)), false, 1.0)


## Portrait gate (360 x 640 logical canvas): turn the device sideways.
func _draw_rotate_gate(ci: Control) -> void:
	var w := ci.size.x
	var h := ci.size.y
	var cx := w * 0.5
	var y0 := (h - 640.0) * 0.5
	var pulse := 0.5 + 0.5 * sin(_gate_clock * 3.0)
	# An upright phone (dim) turns into the bright landscape phone along the arc.
	_draw_outline_box(ci, Rect2(cx - 86.0, y0 + 70.0, 40.0, 72.0), Color(0.45, 0.53, 0.68, 0.55), 2.0, false)
	var ac := Vector2(cx + 4.0, y0 + 150.0)
	var a_to := deg_to_rad(-128.0 + 150.0 * (0.30 + 0.70 * pulse))
	var arc_col := Color(0.98, 0.84, 0.50, 0.55 + 0.40 * pulse)
	ci.draw_arc(ac, 92.0, deg_to_rad(-128.0), a_to, 30, arc_col, 2.5, true)
	var tip := ac + Vector2(cos(a_to), sin(a_to)) * 92.0
	var tangent := Vector2(-sin(a_to), cos(a_to))
	var normal := Vector2(cos(a_to), sin(a_to))
	ci.draw_colored_polygon(PackedVector2Array([
		tip + tangent * 11.0, tip - normal * 6.0 - tangent * 1.0, tip + normal * 6.0 - tangent * 1.0,
	]), Color(1.0, 0.90, 0.58, 0.95))
	# Landscape phone (bright): home dot left, speaker line top left.
	_draw_outline_box(ci, Rect2(cx - 68.0, y0 + 190.0, 136.0, 72.0), UiKit.COLOR_GOLD_LIGHT, 3.0, true)
	ci.draw_circle(Vector2(cx - 57.0, y0 + 226.0), 2.5, Color(1.0, 0.90, 0.66, 0.95))
	ci.draw_rect(Rect2(cx - 42.0, y0 + 198.5, 14.0, 2.0), Color(1.0, 0.90, 0.66, 0.95))
	# --- Text ---
	var title := "ROTATE YOUR DEVICE"
	UiKit.draw_text_centered(ci, title, cx, y0 + 294.0, _fit_size(title, w - 28.0, 24), UiKit.COLOR_GOLD_LIGHT, true, true)
	UiKit.draw_text_centered(ci, "THIS GAME PLAYS IN LANDSCAPE.", cx, y0 + 334.0, 8, UiKit.COLOR_CREAM)
	UiKit.draw_text_centered(ci, "TURN YOUR PHONE OR TABLET SIDEWAYS TO CONTINUE.", cx, y0 + 350.0, 8, UiKit.COLOR_MUTED)
	UiKit.draw_pixel_diamond(ci, Vector2(cx - 126.0, y0 + 338.0), UiKit.COLOR_GOLD, 2)
	UiKit.draw_pixel_diamond(ci, Vector2(cx + 126.0, y0 + 338.0), UiKit.COLOR_GOLD, 2)
	# --- Computer panel ---
	UiKit.draw_panel(ci, Rect2(22.0, y0 + 412.0, w - 44.0, 152.0), UiKit.COLOR_PANEL, UiKit.COLOR_PANEL_BORDER, true, true)
	UiKit.draw_text_centered(ci, "PREFER A COMPUTER?", cx, y0 + 428.0, 16, UiKit.COLOR_GOLD, true)
	UiKit.draw_text_centered(ci, "OPEN THIS LINK ON A COMPUTER TO PLAY", cx, y0 + 458.0, 8, UiKit.COLOR_CREAM)
	UiKit.draw_text_centered(ci, "WITH A KEYBOARD AND A MOUSE.", cx, y0 + 472.0, 8, UiKit.COLOR_CREAM)
	var code := Net.invited_room_code()
	if code != "":
		var code_line := "ROOM CODE: " + code
		UiKit.draw_text_centered(ci, code_line, cx, y0 + 502.0, _fit_size(code_line, w - 84.0, 16), UiKit.COLOR_GOLD_LIGHT, true)
	else:
		UiKit.draw_text_centered(ci, "THIS INVITE LINK WORKS ON A COMPUTER TOO.", cx, y0 + 508.0, 8, UiKit.COLOR_MUTED)
	UiKit.draw_text(ci, "YES, YOUR GRACE! " + VERSION, Vector2(14.0, y0 + 612.0), 8, UiKit.COLOR_MUTED)


## Landscape gate (640 x 360 logical canvas): this device cannot play here.
func _draw_computer_gate(ci: Control) -> void:
	var w := ci.size.x
	var cx := w * 0.5
	var dim := Color(0.45, 0.53, 0.68, 0.70)
	# Small desktop monitor icon.
	_draw_outline_box(ci, Rect2(cx - 36.0, 26.0, 72.0, 44.0), dim, 2.0, true)
	ci.draw_rect(Rect2(cx - 4.0, 70.0, 8.0, 8.0), dim)
	ci.draw_rect(Rect2(cx - 20.0, 78.0, 40.0, 3.0), dim)
	var title := "USE A COMPUTER"
	UiKit.draw_text_centered(ci, title, cx, 96.0, _fit_size(title, w - 60.0, 24), UiKit.COLOR_GOLD_LIGHT, true, true)
	UiKit.draw_text_centered(ci, "THIS DEVICE CANNOT RUN THE TOUCH CONTROLS.", cx, 138.0, 8, UiKit.COLOR_CREAM)
	UiKit.draw_text_centered(ci, "OPEN THIS LINK ON A LAPTOP OR DESKTOP TO PLAY.", cx, 152.0, 8, UiKit.COLOR_MUTED)
	UiKit.draw_panel(ci, Rect2(cx - 176.0, 180.0, 352.0, 104.0), UiKit.COLOR_PANEL, UiKit.COLOR_PANEL_BORDER, true, true)
	UiKit.draw_text_centered(ci, "ON A COMPUTER YOU GET", cx, 194.0, 8, UiKit.COLOR_GOLD, true)
	UiKit.draw_text_centered(ci, "A KEYBOARD, A MOUSE AND A LANDSCAPE SCREEN.", cx, 210.0, 8, UiKit.COLOR_CREAM)
	var code := Net.invited_room_code()
	if code != "":
		var code_line := "ROOM CODE: " + code
		UiKit.draw_text_centered(ci, code_line, cx, 236.0, _fit_size(code_line, 310.0, 16), UiKit.COLOR_GOLD_LIGHT, true)
	else:
		UiKit.draw_text_centered(ci, "THIS INVITE LINK WORKS ON A COMPUTER TOO.", cx, 244.0, 8, UiKit.COLOR_MUTED)
	UiKit.draw_text(ci, "YES, YOUR GRACE! " + VERSION, Vector2(14.0, 340.0), 8, UiKit.COLOR_MUTED)
