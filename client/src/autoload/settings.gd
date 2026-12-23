extends Node

## Global settings autoload ("Settings").
##
## Owns audio volume, fullscreen, camera zoom, controller options and the
## keyboard/mouse bindings. It rebuilds the runtime InputMap from those
## bindings so gameplay scripts only ever read logical actions.
##
## Persistence:
##   - Web: browser localStorage (synchronous, survives reloads).
##   - Desktop: user://settings.cfg (ConfigFile).
##
## Keyboard bindings are stored as physical key codes ("key:32"), mouse
## buttons as "mouse:1". Controller defaults are fixed in Phase 1 and can be
## switched off as a group (controller_enabled) with a shared deadzone.

signal settings_changed
signal bindings_changed

const STORAGE_KEY := "realmbreakers.settings.v1"
const CONFIG_PATH := "user://settings.cfg"
const BUS_MUSIC := "Music"
const BUS_SFX := "SFX"

const ZOOM_MIN := 1.0
const ZOOM_MAX := 2.0
const DEADZONE_MIN := 0.1
const DEADZONE_MAX := 0.8
const PARTICLES_MODES := ["full", "low", "off"]
const BASE_RENDER_SIZE := Vector2i(640, 360)

## Quality options (the QUALITY page of the settings screen).
##   low_res_render: render the game at 640 x 360 and scale it up. This is the
##     native size of the pixel art and costs about a quarter of the pixels of
##     a 1280 x 720 window; OFF renders at the full window resolution.
##   particles: "full" | "low" | "off" - hit sparks and burst particles.
##   screen_shake: camera shake on hits and big events.
##   fps_counter: show the frame rate in the corner of the game screen.

const ACTIONS := [
	{
		"id": "move_left", "label": "MOVE LEFT", "pad_label": "L-STICK LEFT",
		"keys": [KEY_A], "mouse": [], "pad_buttons": [], "pad_axes": [[JOY_AXIS_LEFT_X, -1.0]],
	},
	{
		"id": "move_right", "label": "MOVE RIGHT", "pad_label": "L-STICK RIGHT",
		"keys": [KEY_D], "mouse": [], "pad_buttons": [], "pad_axes": [[JOY_AXIS_LEFT_X, 1.0]],
	},
	{
		"id": "jump", "label": "JUMP", "pad_label": "A",
		"keys": [KEY_SPACE], "mouse": [], "pad_buttons": [JOY_BUTTON_A], "pad_axes": [],
	},
	{
		"id": "crouch", "label": "CROUCH", "pad_label": "L-STICK DOWN",
		"keys": [KEY_S], "mouse": [], "pad_buttons": [], "pad_axes": [[JOY_AXIS_LEFT_Y, 1.0]],
	},
	{
		"id": "aim_up", "label": "AIM UP", "pad_label": "L-STICK UP",
		"keys": [KEY_W], "mouse": [], "pad_buttons": [], "pad_axes": [[JOY_AXIS_LEFT_Y, -1.0]],
	},
	{
		"id": "primary_attack", "label": "ATTACK", "pad_label": "X",
		"keys": [], "mouse": [MOUSE_BUTTON_LEFT], "pad_buttons": [JOY_BUTTON_X], "pad_axes": [],
	},
	{
		"id": "use_ability", "label": "ABILITY", "pad_label": "Y",
		"keys": [KEY_R], "mouse": [], "pad_buttons": [JOY_BUTTON_Y], "pad_axes": [],
	},
	{
		"id": "block", "label": "BLOCK", "pad_label": "LT",
		"keys": [], "mouse": [MOUSE_BUTTON_RIGHT], "pad_buttons": [], "pad_axes": [[JOY_AXIS_TRIGGER_LEFT, 1.0]],
	},
	{
		"id": "dash", "label": "DASH", "pad_label": "B",
		"keys": [KEY_SHIFT], "mouse": [], "pad_buttons": [JOY_BUTTON_B], "pad_axes": [],
	},
	{
		"id": "use_potion", "label": "POTION", "pad_label": "LB",
		"keys": [KEY_Q], "mouse": [], "pad_buttons": [JOY_BUTTON_LEFT_SHOULDER], "pad_axes": [],
	},
	{
		"id": "revive", "label": "REVIVE", "pad_label": "RT",
		"keys": [KEY_E], "mouse": [], "pad_buttons": [], "pad_axes": [[JOY_AXIS_TRIGGER_RIGHT, 1.0]],
	},
	{
		"id": "interact", "label": "INTERACT", "pad_label": "RB",
		"keys": [KEY_F], "mouse": [], "pad_buttons": [JOY_BUTTON_RIGHT_SHOULDER], "pad_axes": [],
	},
	{
		"id": "pause", "label": "PAUSE", "pad_label": "START",
		"keys": [KEY_ESCAPE], "mouse": [], "pad_buttons": [JOY_BUTTON_START], "pad_axes": [],
	},
]

## Built-in UI actions that keep their default events but follow the controller
## enabled switch and deadzone setting.
const BUILTIN_UI_ACTIONS := [
	"ui_accept", "ui_cancel", "ui_left", "ui_right", "ui_up", "ui_down",
	"ui_focus_next", "ui_focus_prev", "ui_select",
]

## Extra joypad buttons for menu navigation. Godot's default UI actions have no
## confirm / cancel button for controllers, so menus get A (accept) and B
## (cancel) while controller input is enabled.
const BUILTIN_UI_PAD := {
	"ui_accept": [JOY_BUTTON_A],
	"ui_cancel": [JOY_BUTTON_B],
	"ui_focus_prev": [JOY_BUTTON_LEFT_SHOULDER],
	"ui_focus_next": [JOY_BUTTON_RIGHT_SHOULDER],
}

var master_volume := 1.0
var music_volume := 0.2
var sfx_volume := 0.8
# In-mission mute toggles. They silence the Music / SFX bus without changing
# the saved volume sliders, and they last for the session only (not saved).
var music_muted := false
var sfx_muted := false
var fullscreen := false
var camera_zoom := 1.0
var controller_enabled := true
var controller_deadzone := 0.35
var low_res_render := true
var particles := "full"
var screen_shake := true
var fps_counter := false
var bindings: Dictionary = {}

var loaded_from_storage := false
var storage_source := "defaults"

var _builtin_events: Dictionary = {}
var _needs_fullscreen_gesture := false
var _web_callbacks: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_audio_buses()
	_capture_builtin_ui()
	_load_storage()
	_sanitize()
	_apply_audio()
	apply_input_map()
	_apply_fullscreen_startup()
	_apply_render_mode()
	_install_web_listeners()


func _input(event: InputEvent) -> void:
	if not _needs_fullscreen_gesture:
		return
	var gesture := false
	if event is InputEventKey and event.pressed and not event.echo:
		gesture = true
	elif event is InputEventMouseButton and event.pressed:
		gesture = true
	elif event is InputEventJoypadButton and event.pressed:
		gesture = true
	if gesture:
		_needs_fullscreen_gesture = false
		if fullscreen:
			_apply_fullscreen()


# ---------------------------------------------------------------------------
# Action descriptor helpers
# ---------------------------------------------------------------------------

func action_spec(action_id: String) -> Dictionary:
	for spec in ACTIONS:
		if spec["id"] == action_id:
			return spec
	return {}


func default_binding(action_id: String) -> String:
	var spec := action_spec(action_id)
	if spec.is_empty():
		return ""
	if not spec["keys"].is_empty():
		return "key:%d" % int(spec["keys"][0])
	if not spec["mouse"].is_empty():
		return "mouse:%d" % int(spec["mouse"][0])
	return ""


func binding_label(action_id: String) -> String:
	return binding_text(str(bindings.get(action_id, default_binding(action_id))))


func pad_label(action_id: String) -> String:
	var spec := action_spec(action_id)
	if spec.is_empty():
		return ""
	return str(spec.get("pad_label", ""))


static func binding_text(binding: String) -> String:
	var parts := binding.split(":")
	if parts.size() != 2:
		return "?"
	var code := int(parts[1])
	if parts[0] == "key":
		var label := OS.get_keycode_string(code)
		if label.is_empty():
			label = "KEY %d" % code
		return label.to_upper()
	if parts[0] == "mouse":
		match code:
			1:
				return "LMB"
			2:
				return "RMB"
			3:
				return "MMB"
			4:
				return "WHEEL UP"
			5:
				return "WHEEL DOWN"
			_:
				return "MOUSE %d" % code
	return "?"


func _is_valid_binding(binding: String) -> bool:
	var parts := binding.split(":")
	if parts.size() != 2:
		return false
	if not parts[1].is_valid_int():
		return false
	var code := int(parts[1])
	if parts[0] == "key":
		return code > 0
	if parts[0] == "mouse":
		return code >= 1 and code <= 9
	return false


# ---------------------------------------------------------------------------
# InputMap building
# ---------------------------------------------------------------------------

func apply_input_map() -> void:
	for spec in ACTIONS:
		var action_id: String = spec["id"]
		if not InputMap.has_action(action_id):
			InputMap.add_action(action_id, controller_deadzone)
		InputMap.action_erase_events(action_id)
		InputMap.action_set_deadzone(action_id, controller_deadzone)
		var binding := str(bindings.get(action_id, default_binding(action_id)))
		var primary_event := _event_from_binding(binding)
		if primary_event != null:
			InputMap.action_add_event(action_id, primary_event)
		if controller_enabled:
			for button in spec["pad_buttons"]:
				var joy_button := InputEventJoypadButton.new()
				joy_button.device = -1
				joy_button.button_index = int(button)
				InputMap.action_add_event(action_id, joy_button)
			for pair in spec["pad_axes"]:
				var joy_motion := InputEventJoypadMotion.new()
				joy_motion.device = -1
				joy_motion.axis = int(pair[0])
				joy_motion.axis_value = float(pair[1])
				InputMap.action_add_event(action_id, joy_motion)
	_apply_builtin_ui()


func _event_from_binding(binding: String) -> InputEvent:
	if not _is_valid_binding(binding):
		return null
	var parts := binding.split(":")
	var code := int(parts[1])
	if parts[0] == "key":
		var key_event := InputEventKey.new()
		key_event.device = -1
		key_event.physical_keycode = code
		return key_event
	if parts[0] == "mouse":
		var mouse_event := InputEventMouseButton.new()
		mouse_event.device = -1
		mouse_event.button_index = code
		return mouse_event
	return null


func _capture_builtin_ui() -> void:
	for action_id in BUILTIN_UI_ACTIONS:
		if not InputMap.has_action(action_id):
			continue
		var saved_events: Array = []
		for event in InputMap.action_get_events(action_id):
			saved_events.append(event.duplicate())
		_builtin_events[action_id] = {
			"deadzone": InputMap.action_get_deadzone(action_id),
			"events": saved_events,
		}


func _apply_builtin_ui() -> void:
	for action_id in _builtin_events:
		var record: Dictionary = _builtin_events[action_id]
		InputMap.action_erase_events(action_id)
		InputMap.action_set_deadzone(action_id, controller_deadzone)
		var added_buttons := {}
		for event in record["events"]:
			var is_pad_button := event is InputEventJoypadButton
			var is_pad_motion := event is InputEventJoypadMotion
			if (is_pad_button or is_pad_motion) and not controller_enabled:
				continue
			var copy: InputEvent = event.duplicate()
			if copy is InputEventJoypadButton:
				# Device -1 = any connected controller.
				copy.device = -1
				added_buttons[copy.button_index] = true
			elif copy is InputEventJoypadMotion:
				copy.device = -1
			InputMap.action_add_event(action_id, copy)
		if controller_enabled and BUILTIN_UI_PAD.has(action_id):
			for button in BUILTIN_UI_PAD[action_id]:
				if added_buttons.has(int(button)):
					continue
				var joy_button := InputEventJoypadButton.new()
				joy_button.device = -1
				joy_button.button_index = int(button)
				InputMap.action_add_event(action_id, joy_button)


func set_binding(action_id: String, new_binding: String) -> bool:
	if action_spec(action_id).is_empty() or not _is_valid_binding(new_binding):
		return false
	var old_binding := str(bindings.get(action_id, default_binding(action_id)))
	if old_binding == new_binding:
		return false
	var swap_action := ""
	for spec in ACTIONS:
		var other_id: String = spec["id"]
		if other_id == action_id:
			continue
		if str(bindings.get(other_id, default_binding(other_id))) == new_binding:
			swap_action = other_id
			break
	bindings[action_id] = new_binding
	if swap_action != "":
		bindings[swap_action] = old_binding
	apply_input_map()
	_save_storage()
	bindings_changed.emit()
	settings_changed.emit()
	return true


func reset_bindings() -> void:
	bindings.clear()
	for spec in ACTIONS:
		bindings[spec["id"]] = default_binding(spec["id"])
	apply_input_map()
	_save_storage()
	bindings_changed.emit()
	settings_changed.emit()


# ---------------------------------------------------------------------------
# Audio, display, controller setters
# ---------------------------------------------------------------------------

func _ensure_audio_buses() -> void:
	for bus_name in [BUS_MUSIC, BUS_SFX]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus_name)
			AudioServer.set_bus_send(index, "Master")


func _apply_audio() -> void:
	_ensure_audio_buses()
	_set_bus_volume(0, master_volume)
	var music_index := AudioServer.get_bus_index(BUS_MUSIC)
	var sfx_index := AudioServer.get_bus_index(BUS_SFX)
	_set_bus_volume(music_index, music_volume)
	_set_bus_volume(sfx_index, sfx_volume)
	# Mute flags stay on top of the volume sliders.
	if music_index >= 0:
		AudioServer.set_bus_mute(music_index, music_muted or music_volume <= 0.001)
	if sfx_index >= 0:
		AudioServer.set_bus_mute(sfx_index, sfx_muted or sfx_volume <= 0.001)


func _set_bus_volume(bus_index: int, value: float) -> void:
	if bus_index < 0:
		return
	AudioServer.set_bus_mute(bus_index, value <= 0.001)
	AudioServer.set_bus_volume_db(bus_index, linear_to_db(maxf(value, 0.001)))


func set_volume(kind: String, value: float) -> void:
	value = clampf(value, 0.0, 1.0)
	match kind:
		"master":
			master_volume = value
		"music":
			music_volume = value
		"sfx":
			sfx_volume = value
		_:
			return
	_apply_audio()
	_save_storage()
	settings_changed.emit()


func is_muted(kind: String) -> bool:
	if kind == "music":
		return music_muted
	if kind == "sfx":
		return sfx_muted
	return false


func set_muted(kind: String, muted: bool) -> void:
	if kind == "music":
		music_muted = muted
	elif kind == "sfx":
		sfx_muted = muted
	else:
		return
	_apply_audio()
	settings_changed.emit()


## Flips the mute flag of "music" or "sfx" and returns the new state.
func toggle_muted(kind: String) -> bool:
	set_muted(kind, not is_muted(kind))
	return is_muted(kind)


func set_fullscreen(value: bool) -> void:
	if fullscreen == value:
		return
	fullscreen = value
	_apply_fullscreen()
	_save_storage()
	settings_changed.emit()


func _apply_fullscreen() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)


func _apply_fullscreen_startup() -> void:
	if not fullscreen:
		return
	if OS.has_feature("web"):
		# Browsers only allow fullscreen from a real user gesture.
		_needs_fullscreen_gesture = true
	else:
		_apply_fullscreen()


func set_camera_zoom(value: float) -> void:
	value = snappedf(clampf(value, ZOOM_MIN, ZOOM_MAX), 0.05)
	if is_equal_approx(camera_zoom, value):
		return
	camera_zoom = value
	_save_storage()
	settings_changed.emit()


func set_controller_enabled(value: bool) -> void:
	if controller_enabled == value:
		return
	controller_enabled = value
	apply_input_map()
	_save_storage()
	settings_changed.emit()


func set_controller_deadzone(value: float) -> void:
	value = snappedf(clampf(value, DEADZONE_MIN, DEADZONE_MAX), 0.01)
	if is_equal_approx(controller_deadzone, value):
		return
	controller_deadzone = value
	apply_input_map()
	_save_storage()
	settings_changed.emit()


# ---------------------------------------------------------------------------
# Quality options
# ---------------------------------------------------------------------------

## Applies the render resolution: ON renders the whole game at 640 x 360 (the
## native pixel-art size) into the root viewport and lets Godot scale the final
## image to the window; OFF renders at the full window resolution.
func _apply_render_mode() -> void:
	var win := get_window()
	if win == null:
		return
	if low_res_render:
		win.content_scale_size = BASE_RENDER_SIZE
		win.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_FRACTIONAL
		win.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	else:
		win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS


func set_low_res_render(value: bool) -> void:
	if low_res_render == value:
		return
	low_res_render = value
	_apply_render_mode()
	_save_storage()
	settings_changed.emit()


func set_particles(value: String) -> void:
	var mode := value if PARTICLES_MODES.has(value) else "full"
	if particles == mode:
		return
	particles = mode
	_save_storage()
	settings_changed.emit()


## Steps through FULL -> LOW -> OFF and returns the new mode.
func cycle_particles() -> String:
	var index := PARTICLES_MODES.find(particles)
	set_particles(str(PARTICLES_MODES[(index + 1) % PARTICLES_MODES.size()]))
	return particles


## Number of particles to spawn for a requested count under the current mode.
func particle_count(count: int) -> int:
	match particles:
		"off":
			return 0
		"low":
			return maxi(1, int(ceil(float(count) * 0.5)))
		_:
			return count


func set_screen_shake(value: bool) -> void:
	if screen_shake == value:
		return
	screen_shake = value
	_save_storage()
	settings_changed.emit()


func set_fps_counter(value: bool) -> void:
	if fps_counter == value:
		return
	fps_counter = value
	_save_storage()
	settings_changed.emit()



func get_snapshot() -> Dictionary:
	return {
		"version": 1,
		"master": master_volume,
		"music": music_volume,
		"sfx": sfx_volume,
		"fullscreen": fullscreen,
		"cameraZoom": camera_zoom,
		"controllerEnabled": controller_enabled,
		"controllerDeadzone": controller_deadzone,
		"lowResRender": low_res_render,
		"particles": particles,
		"screenShake": screen_shake,
		"fpsCounter": fps_counter,
		"bindings": bindings.duplicate(),
	}


func debug_state() -> Dictionary:
	var labels := {}
	var pads := {}
	for spec in ACTIONS:
		var action_id: String = spec["id"]
		labels[action_id] = binding_label(action_id)
		pads[action_id] = pad_label(action_id)
	var music_index := AudioServer.get_bus_index(BUS_MUSIC)
	var sfx_index := AudioServer.get_bus_index(BUS_SFX)
	var input_map := {}
	for spec in ACTIONS:
		input_map[spec["id"]] = _describe_action_events(spec["id"])
	var builtin_ui := {}
	for ui_id in BUILTIN_UI_ACTIONS:
		builtin_ui[ui_id] = _describe_action_events(ui_id)
	return {
		"inputMapEvents": input_map,
		"builtinUiEvents": builtin_ui,
		"master": master_volume,
		"music": music_volume,
		"sfx": sfx_volume,
		"fullscreen": fullscreen,
		"cameraZoom": camera_zoom,
		"controllerEnabled": controller_enabled,
		"controllerDeadzone": controller_deadzone,
		"lowResRender": low_res_render,
		"particles": particles,
		"particlesLabel": particles.to_upper(),
		"screenShake": screen_shake,
		"fpsCounter": fps_counter,
		"bindings": bindings.duplicate(),
		"bindingLabels": labels,
		"padLabels": pads,
		"storage": storage_source,
		"loadedFromStorage": loaded_from_storage,
		"buses": {
			"masterDb": AudioServer.get_bus_volume_db(0),
			"musicDb": AudioServer.get_bus_volume_db(music_index) if music_index >= 0 else 0.0,
			"sfxDb": AudioServer.get_bus_volume_db(sfx_index) if sfx_index >= 0 else 0.0,
			"masterMute": AudioServer.is_bus_mute(0),
			"musicMute": AudioServer.is_bus_mute(music_index) if music_index >= 0 else false,
			"sfxMute": AudioServer.is_bus_mute(sfx_index) if sfx_index >= 0 else false,
		},
		"connectedGamepads": Input.get_connected_joypads().size(),
	}


func _describe_action_events(action_id: String) -> Array:
	var described: Array = []
	if not InputMap.has_action(action_id):
		return described
	for event in InputMap.action_get_events(action_id):
		if event is InputEventKey:
			described.append("key:phys=%d,code=%d" % [event.physical_keycode, event.keycode])
		elif event is InputEventMouseButton:
			described.append("mouse:%d" % event.button_index)
		elif event is InputEventJoypadButton:
			described.append("pad_button:%d" % event.button_index)
		elif event is InputEventJoypadMotion:
			described.append("pad_axis:%d:%s" % [event.axis, str(event.axis_value)])
	return described


# ---------------------------------------------------------------------------
# Persistence
# ---------------------------------------------------------------------------

func _sanitize() -> void:
	master_volume = clampf(float(master_volume), 0.0, 1.0)
	music_volume = clampf(float(music_volume), 0.0, 1.0)
	sfx_volume = clampf(float(sfx_volume), 0.0, 1.0)
	camera_zoom = snappedf(clampf(float(camera_zoom), ZOOM_MIN, ZOOM_MAX), 0.05)
	controller_deadzone = snappedf(clampf(float(controller_deadzone), DEADZONE_MIN, DEADZONE_MAX), 0.01)
	if not PARTICLES_MODES.has(particles):
		particles = "full"
	for spec in ACTIONS:
		var action_id: String = spec["id"]
		var binding := str(bindings.get(action_id, ""))
		if not _is_valid_binding(binding):
			bindings[action_id] = default_binding(action_id)
	# Migration: Ability moved from right mouse to R; right mouse is now Block.
	# A saved mouse binding for Ability would collide with Block's default.
	if str(bindings.get("use_ability", "")).begins_with("mouse:"):
		bindings["use_ability"] = default_binding("use_ability")
	# Never keep the same key, mouse button or pad event on two actions.
	var seen := {}
	for spec in ACTIONS:
		var action_id: String = spec["id"]
		var binding := str(bindings.get(action_id, ""))
		if binding == "" or seen.has(binding):
			binding = default_binding(action_id)
			if binding == "" or seen.has(binding):
				binding = ""
		bindings[action_id] = binding
		if binding != "":
			seen[binding] = true


func _apply_snapshot(data: Dictionary) -> void:
	master_volume = float(data.get("master", master_volume))
	music_volume = float(data.get("music", music_volume))
	sfx_volume = float(data.get("sfx", sfx_volume))
	fullscreen = bool(data.get("fullscreen", fullscreen))
	camera_zoom = float(data.get("cameraZoom", camera_zoom))
	controller_enabled = bool(data.get("controllerEnabled", controller_enabled))
	controller_deadzone = float(data.get("controllerDeadzone", controller_deadzone))
	low_res_render = bool(data.get("lowResRender", low_res_render))
	particles = str(data.get("particles", particles))
	screen_shake = bool(data.get("screenShake", screen_shake))
	fps_counter = bool(data.get("fpsCounter", fps_counter))
	var saved_bindings: Variant = data.get("bindings", {})
	bindings.clear()
	for spec in ACTIONS:
		var action_id: String = spec["id"]
		var binding := ""
		if saved_bindings is Dictionary and saved_bindings.has(action_id):
			binding = str(saved_bindings[action_id])
		if not _is_valid_binding(binding):
			binding = default_binding(action_id)
		bindings[action_id] = binding


func _load_storage() -> void:
	for spec in ACTIONS:
		bindings[spec["id"]] = default_binding(spec["id"])
	if OS.has_feature("web"):
		storage_source = "localStorage"
		var key_literal := JSON.stringify(STORAGE_KEY)
		var raw: Variant = JavaScriptBridge.eval(
			"(function(){try{return window.localStorage.getItem(%s)||'';}catch(e){return '';}})()" % key_literal,
			true
		)
		if raw is String and not (raw as String).is_empty():
			var parsed: Variant = JSON.parse_string(raw)
			if parsed is Dictionary:
				_apply_snapshot(parsed)
				loaded_from_storage = true
		return
	storage_source = CONFIG_PATH
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) != OK:
		return
	var data := {
		"master": cfg.get_value("audio", "master", master_volume),
		"music": cfg.get_value("audio", "music", music_volume),
		"sfx": cfg.get_value("audio", "sfx", sfx_volume),
		"fullscreen": cfg.get_value("display", "fullscreen", fullscreen),
		"cameraZoom": cfg.get_value("display", "camera_zoom", camera_zoom),
		"controllerEnabled": cfg.get_value("controller", "enabled", controller_enabled),
		"controllerDeadzone": cfg.get_value("controller", "deadzone", controller_deadzone),
		"lowResRender": cfg.get_value("display", "low_res_render", low_res_render),
		"particles": cfg.get_value("display", "particles", particles),
		"screenShake": cfg.get_value("display", "screen_shake", screen_shake),
		"fpsCounter": cfg.get_value("display", "fps_counter", fps_counter),
		"bindings": cfg.get_value("bindings", "map", {}),
	}
	_apply_snapshot(data)
	loaded_from_storage = true


func _save_storage() -> void:
	var snapshot := get_snapshot()
	if OS.has_feature("web"):
		var payload := JSON.stringify(snapshot)
		JavaScriptBridge.eval(
			"(function(){try{window.localStorage.setItem(%s,%s);}catch(e){}})()" % [JSON.stringify(STORAGE_KEY), JSON.stringify(payload)],
			true
		)
		return
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("display", "camera_zoom", camera_zoom)
	cfg.set_value("controller", "enabled", controller_enabled)
	cfg.set_value("controller", "deadzone", controller_deadzone)
	cfg.set_value("display", "low_res_render", low_res_render)
	cfg.set_value("display", "particles", particles)
	cfg.set_value("display", "screen_shake", screen_shake)
	cfg.set_value("display", "fps_counter", fps_counter)
	cfg.set_value("bindings", "map", bindings)
	cfg.save(CONFIG_PATH)


# ---------------------------------------------------------------------------
# Web fullscreen synchronisation
# ---------------------------------------------------------------------------

func _install_web_listeners() -> void:
	if not OS.has_feature("web"):
		return
	var document := JavaScriptBridge.get_interface("document")
	if document == null:
		return
	var callback := JavaScriptBridge.create_callback(_on_web_fullscreen_change)
	_web_callbacks.append(callback)
	document.addEventListener("fullscreenchange", callback)


func _on_web_fullscreen_change(_args: Array) -> void:
	var is_fullscreen := bool(JavaScriptBridge.eval("!!document.fullscreenElement", true))
	if is_fullscreen != fullscreen:
		fullscreen = is_fullscreen
		_save_storage()
		settings_changed.emit()
