extends SceneTree

## Writes the Phase 1 default input actions into client/project.godot.
## Run from the repository root:
##   godot --headless --path client --script ../tools/apply_input_map.gd
##
## These are only the defaults saved in the project. At runtime the Settings
## autoload rebuilds the InputMap from user settings (see
## client/src/autoload/settings.gd), which uses the same action IDs.
##
## Note: ProjectSettings.save() drops a few explicit default-valued lines from
## project.godot (boot_splash/fullsize, window/stretch/aspect and
## renderer/rendering_method.web). Restore them after running this tool, or run
## tools/finish_input_map.mjs which restores and verifies them.

const ACTIONS := {
	# --- Gameplay and menu actions (13) ---
	"move_left": {
		"keys": [KEY_A],
		"mouse": [],
		"buttons": [],
		"axes": [[JOY_AXIS_LEFT_X, -1.0]],
	},
	"move_right": {
		"keys": [KEY_D],
		"mouse": [],
		"buttons": [],
		"axes": [[JOY_AXIS_LEFT_X, 1.0]],
	},
	"jump": {
		"keys": [KEY_SPACE],
		"mouse": [],
		"buttons": [JOY_BUTTON_A],
		"axes": [],
	},
	"crouch": {
		"keys": [KEY_S],
		"mouse": [],
		"buttons": [],
		"axes": [[JOY_AXIS_LEFT_Y, 1.0]],
	},
	"aim_up": {
		"keys": [KEY_W],
		"mouse": [],
		"buttons": [],
		"axes": [[JOY_AXIS_LEFT_Y, -1.0]],
	},
	"primary_attack": {
		"keys": [],
		"mouse": [MOUSE_BUTTON_LEFT],
		"buttons": [JOY_BUTTON_X],
		"axes": [],
	},
	"use_ability": {
		"keys": [KEY_R],
		"mouse": [],
		"buttons": [JOY_BUTTON_Y],
		"axes": [],
	},
	"block": {
		"keys": [],
		"mouse": [MOUSE_BUTTON_RIGHT],
		"buttons": [],
		"axes": [[JOY_AXIS_TRIGGER_LEFT, 1.0]],
	},
	"dash": {
		"keys": [KEY_SHIFT],
		"mouse": [],
		"buttons": [JOY_BUTTON_B],
		"axes": [],
	},
	"use_potion": {
		"keys": [KEY_Q],
		"mouse": [],
		"buttons": [JOY_BUTTON_LEFT_SHOULDER],
		"axes": [],
	},
	"revive": {
		"keys": [KEY_E],
		"mouse": [],
		"buttons": [],
		"axes": [[JOY_AXIS_TRIGGER_RIGHT, 1.0]],
	},
	"interact": {
		"keys": [KEY_F],
		"mouse": [],
		"buttons": [JOY_BUTTON_RIGHT_SHOULDER],
		"axes": [],
	},
	"pause": {
		"keys": [KEY_ESCAPE],
		"mouse": [],
		"buttons": [JOY_BUTTON_START],
		"axes": [],
	},
}

## Phase 0 actions that Phase 1 replaced. They are removed when present.
const OBSOLETE_ACTIONS := ["aim_down", "primary", "ability_1", "ability_2", "next_ally", "potion"]

func _init() -> void:
	for action in OBSOLETE_ACTIONS:
		if ProjectSettings.has_setting("input/" + action):
			ProjectSettings.set_setting("input/" + action, null)
	for action in ACTIONS:
		var spec: Dictionary = ACTIONS[action]
		var events: Array[InputEvent] = []
		for key in spec["keys"]:
			var key_event := InputEventKey.new()
			key_event.device = -1
			key_event.physical_keycode = key
			events.append(key_event)
		for button in spec["mouse"]:
			var mouse_event := InputEventMouseButton.new()
			mouse_event.device = -1
			mouse_event.button_index = button
			events.append(mouse_event)
		for button in spec["buttons"]:
			var joy_button := InputEventJoypadButton.new()
			joy_button.device = -1
			joy_button.button_index = button
			events.append(joy_button)
		for axis_pair in spec["axes"]:
			var joy_motion := InputEventJoypadMotion.new()
			joy_motion.device = -1
			joy_motion.axis = axis_pair[0]
			joy_motion.axis_value = axis_pair[1]
			events.append(joy_motion)
		ProjectSettings.set_setting("input/" + action, {
			"deadzone": 0.35,
			"events": events,
		})
	var saved := ProjectSettings.save()
	print("Input map saved: ", error_string(saved))
	quit()
