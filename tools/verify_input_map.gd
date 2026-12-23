extends SceneTree

## Phase 1 check: confirms the configured logical input actions exist and that
## their default keyboard, mouse and controller events match the Phase 1
## specification. Run from the repository root:
##   godot --headless --path client --script ../tools/verify_input_map.gd

const REQUIRED_ACTIONS := [
	"move_left",
	"move_right",
	"jump",
	"crouch",
	"aim_up",
	"primary_attack",
	"use_ability",
	"block",
	"dash",
	"use_potion",
	"revive",
	"interact",
	"pause",
]

# action -> [keys (physical keycodes), mouse buttons, joypad buttons, joypad axes [axis, value]]
const EXPECTED := {
	"move_left": [[KEY_A], [], [], [[JOY_AXIS_LEFT_X, -1.0]]],
	"move_right": [[KEY_D], [], [], [[JOY_AXIS_LEFT_X, 1.0]]],
	"jump": [[KEY_SPACE], [], [JOY_BUTTON_A], []],
	"crouch": [[KEY_S], [], [], [[JOY_AXIS_LEFT_Y, 1.0]]],
	"aim_up": [[KEY_W], [], [], [[JOY_AXIS_LEFT_Y, -1.0]]],
	"primary_attack": [[], [MOUSE_BUTTON_LEFT], [JOY_BUTTON_X], []],
	"use_ability": [[KEY_R], [], [JOY_BUTTON_Y], []],
	"block": [[], [MOUSE_BUTTON_RIGHT], [], [[JOY_AXIS_TRIGGER_LEFT, 1.0]]],
	"dash": [[KEY_SHIFT], [], [JOY_BUTTON_B], []],
	"use_potion": [[KEY_Q], [], [JOY_BUTTON_LEFT_SHOULDER], []],
	"revive": [[KEY_E], [], [], [[JOY_AXIS_TRIGGER_RIGHT, 1.0]]],
	"interact": [[KEY_F], [], [JOY_BUTTON_RIGHT_SHOULDER], []],
	"pause": [[KEY_ESCAPE], [], [JOY_BUTTON_START], []],
}

func _init() -> void:
	var failed := false
	var total_events := 0
	for action in REQUIRED_ACTIONS:
		if not InputMap.has_action(action):
			push_error("Missing input action: " + action)
			failed = true
			continue
		var events := InputMap.action_get_events(action)
		if events.is_empty():
			push_error("Input action has no events: " + action)
			failed = true
			continue
		total_events += events.size()
		var keys: Array = []
		var mouse: Array = []
		var buttons: Array = []
		var axes: Array = []
		for event in events:
			if event is InputEventKey:
				keys.append(event.physical_keycode)
			elif event is InputEventMouseButton:
				mouse.append(event.button_index)
			elif event is InputEventJoypadButton:
				buttons.append(event.button_index)
			elif event is InputEventJoypadMotion:
				axes.append([event.axis, event.axis_value])
		var expected: Array = EXPECTED[action]
		if keys != expected[0]:
			push_error("%s keyboard mismatch: got %s expected %s" % [action, str(keys), str(expected[0])])
			failed = true
		if mouse != expected[1]:
			push_error("%s mouse mismatch: got %s expected %s" % [action, str(mouse), str(expected[1])])
			failed = true
		if buttons != expected[2]:
			push_error("%s joypad button mismatch: got %s expected %s" % [action, str(buttons), str(expected[2])])
			failed = true
		if axes != expected[3]:
			push_error("%s joypad axis mismatch: got %s expected %s" % [action, str(axes), str(expected[3])])
			failed = true
	if failed:
		quit(1)
		return
	print("Input map OK: %d actions, %d events, defaults match the action table" % [REQUIRED_ACTIONS.size(), total_events])
	quit(0)
