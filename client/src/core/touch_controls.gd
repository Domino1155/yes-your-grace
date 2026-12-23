extends Control

## On-screen touch controls for phones and tablets (landscape): a floating
## movement stick on the left and action buttons on the right.
##
## Every touch is turned into the normal game actions (InputEventAction), so
## the solo mission, the combat arena and the online mission use the same
## input path as the keyboard and the gamepad. Multi-touch: the stick and each
## button track their own finger, so you can walk and attack at the same time.
##
## Stick: left / right walks, mostly down crouches (stick down + JUMP drops
## through a deck), mostly up aims up (ladders). Buttons: ATTACK, JUMP,
## ABILITY, DASH, BLOCK, REVIVE, USE, POTION.

const UiKit = preload("res://src/core/ui_kit.gd")

const STICK_ZONE := Rect2(0.0, 140.0, 336.0, 220.0)
const STICK_HOME := Vector2(84.0, 262.0)
const STICK_RADIUS := 50.0
const KNOB_RADIUS := 21.0
const STICK_DEAD := 12.0
const STICK_VERTICAL := 34.0
const STICK_VERTICAL_SIDE := 20.0
const HIT_EXTRA := 6.0
const VIEW_HEIGHT := 360.0

## `center` and `radius` are in the 640 x 360 logical canvas.
const BUTTONS := [
	{"id": "attack", "action": "primary_attack", "label": "ATTACK", "center": Vector2(592.0, 296.0), "radius": 32.0},
	{"id": "jump", "action": "jump", "label": "JUMP", "center": Vector2(516.0, 306.0), "radius": 26.0},
	{"id": "ability", "action": "use_ability", "label": "ABILITY", "center": Vector2(592.0, 226.0), "radius": 24.0},
	{"id": "dash", "action": "dash", "label": "DASH", "center": Vector2(532.0, 244.0), "radius": 21.0},
	{"id": "block", "action": "block", "label": "BLOCK", "center": Vector2(532.0, 196.0), "radius": 21.0},
	{"id": "revive", "action": "revive", "label": "REVIVE", "center": Vector2(486.0, 246.0), "radius": 21.0},
	{"id": "interact", "action": "interact", "label": "USE", "center": Vector2(612.0, 136.0), "radius": 21.0},
	{"id": "potion", "action": "use_potion", "label": "POTION", "center": Vector2(612.0, 180.0), "radius": 21.0},
]

## Set by the App: true while the current screen is a gameplay screen and the
## device is in touch play.
var enabled := false
## Set by the App every frame: true while a menu, pause screen, result panel
## or cutscene owns the input. The overlay then hides and lets go of every
## held action.
var blocked := false

var _active := false
var _emulate_default := true
var _time := 0.0
var _stick_index := -1
var _stick_origin := STICK_HOME
var _stick_delta := Vector2.ZERO
var _button_touch := {}   # touch index -> button dictionary
var _held := {}           # action -> bool
var _pressed := {}        # button id -> bool
var touches_in := 0
var actions_sent := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	_emulate_default = Input.emulate_mouse_from_touch
	set_process(true)
	visible = false


func _exit_tree() -> void:
	if _active:
		_set_emulation(_emulate_default)


## Turns Godot's mouse-from-touch emulation on or off. A finger that went down
## while Godot was still emulating mouse clicks (for example the tap that
## skipped the cutscene or started the mission) never sends its emulated mouse
## release once emulation stops, so let the left button go here: the hero must
## not keep attacking on its own.
func _set_emulation(emulate: bool) -> void:
	if Input.emulate_mouse_from_touch == emulate:
		return
	Input.emulate_mouse_from_touch = emulate
	if not emulate and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		var mb := InputEventMouseButton.new()
		mb.device = InputEvent.DEVICE_ID_EMULATION
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.pressed = false
		mb.position = get_viewport().get_mouse_position()
		mb.global_position = mb.position
		Input.parse_input_event(mb)


func _active_now() -> bool:
	return _active and not blocked and Touch.controls_active and is_visible_in_tree()


func _process(delta: float) -> void:
	_time += delta
	var want := enabled and not blocked and Touch.controls_active
	if want != _active:
		_active = want
		visible = want
		# The overlay owns every touch on the gameplay screen, so Godot must not
		# also turn the first finger into a mouse click: that click would press
		# ATTACK while you walk and click HUD buttons under the stick. Menus,
		# pause, results and cutscenes get mouse emulation back, so a tap
		# works everywhere outside the touch controls.
		_set_emulation(false if _active else _emulate_default)
		if not want:
			release_all()
	if _active:
		queue_redraw()
	elif not _held.is_empty() or _stick_index >= 0 or not _button_touch.is_empty():
		release_all()


func _input(event: InputEvent) -> void:
	if not _active_now():
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		var used := _touch_down(t.index, t.position) if t.pressed else _touch_up(t.index)
		if used:
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if _touch_drag(d.index, d.position):
			get_viewport().set_input_as_handled()


func _touch_down(index: int, pos: Vector2) -> bool:
	if _stick_index == -1 and STICK_ZONE.has_point(pos):
		_stick_index = index
		_stick_origin = _clamp_stick_origin(pos)
		_stick_delta = Vector2.ZERO
		touches_in += 1
		_update_stick()
		return true
	for entry in BUTTONS:
		var btn: Dictionary = entry
		if pos.distance_to(btn["center"]) <= float(btn["radius"]) + HIT_EXTRA:
			_button_touch[index] = btn
			_pressed[btn["id"]] = true
			touches_in += 1
			_send(str(btn["action"]), true)
			queue_redraw()
			return true
	return false


func _touch_drag(index: int, pos: Vector2) -> bool:
	if index == _stick_index:
		_stick_delta = (pos - _stick_origin).limit_length(STICK_RADIUS)
		_update_stick()
		return true
	return _button_touch.has(index)


func _touch_up(index: int) -> bool:
	if index == _stick_index:
		_stick_index = -1
		_stick_origin = STICK_HOME
		_stick_delta = Vector2.ZERO
		_update_stick()
		return true
	if _button_touch.has(index):
		var btn: Dictionary = _button_touch[index]
		_button_touch.erase(index)
		# The action stays held while any finger still rests on the same button.
		if not _button_touch.values().has(btn):
			_pressed[btn["id"]] = false
			_send(str(btn["action"]), false)
		queue_redraw()
		return true
	return false


func _clamp_stick_origin(pos: Vector2) -> Vector2:
	var margin := STICK_RADIUS + 6.0
	var x := clampf(pos.x, margin, STICK_ZONE.end.x - margin)
	var y := clampf(pos.y, STICK_ZONE.position.y + STICK_RADIUS + 4.0, VIEW_HEIGHT - margin)
	return Vector2(x, y)


func _update_stick() -> void:
	var x := _stick_delta.x
	var y := _stick_delta.y
	var side := absf(x) < STICK_VERTICAL_SIDE
	_stick_actions({
		"move_left": _stick_index >= 0 and x <= -STICK_DEAD,
		"move_right": _stick_index >= 0 and x >= STICK_DEAD,
		"crouch": _stick_index >= 0 and y >= STICK_VERTICAL and side,
		"aim_up": _stick_index >= 0 and y <= -STICK_VERTICAL and side,
	})
	queue_redraw()


func _stick_actions(want: Dictionary) -> void:
	for action in want.keys():
		_send(str(action), bool(want[action]))


func _send(action: String, pressed: bool) -> void:
	if bool(_held.get(action, false)) == pressed:
		return
	_held[action] = pressed
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	ev.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(ev)
	actions_sent += 1


## Lets go of every held action (pause, result panel, cutscene, menu, screen
## change, device gate or loss of touch).
func release_all() -> void:
	for action in _held.keys():
		if bool(_held[action]):
			_send(str(action), false)
	_held.clear()
	_button_touch.clear()
	_pressed.clear()
	_stick_index = -1
	_stick_origin = STICK_HOME
	_stick_delta = Vector2.ZERO
	if is_inside_tree():
		queue_redraw()


# --- Drawing -----------------------------------------------------------------

func _draw() -> void:
	if not _active:
		return
	_draw_stick()
	for entry in BUTTONS:
		_draw_button(entry)


func _draw_stick() -> void:
	var held := _stick_index >= 0
	var base := _stick_origin if held else STICK_HOME
	var a := 1.0 if held else 0.7
	draw_circle(base, STICK_RADIUS, Color(0.03, 0.05, 0.10, 0.40 * a + 0.08))
	draw_arc(base, STICK_RADIUS, 0.0, TAU, 40, Color(0.89, 0.72, 0.36, 0.80 * a + 0.1), 1.6, true)
	draw_arc(base, STICK_RADIUS - 4.0, 0.0, TAU, 40, Color(0.89, 0.72, 0.36, 0.22), 1.0, true)
	# Left / right arrows on the ring show that the stick walks.
	var tri := Color(0.85, 0.92, 1.0, 0.75 * a + 0.1)
	_draw_tri(base + Vector2(-STICK_RADIUS + 11.0, 0.0), -1.0, tri)
	_draw_tri(base + Vector2(STICK_RADIUS - 11.0, 0.0), 1.0, tri)
	# Down notch: push the stick down to crouch.
	draw_rect(Rect2(base.x - 5.0, base.y + STICK_RADIUS - 11.0, 10.0, 2.0), Color(0.85, 0.92, 1.0, 0.45 * a))
	var knob := base + _stick_delta
	draw_circle(knob, KNOB_RADIUS, Color(0.10, 0.16, 0.27, 0.88))
	draw_arc(knob, KNOB_RADIUS, 0.0, TAU, 28, Color(0.98, 0.86, 0.56, 0.95), 1.8, true)
	draw_circle(knob, 4.5, Color(0.89, 0.72, 0.36, 0.95))


func _draw_tri(tip: Vector2, dir: float, col: Color) -> void:
	var back := tip - Vector2(dir * 7.0, 0.0)
	draw_colored_polygon(PackedVector2Array([tip, back + Vector2(0.0, -5.0), back + Vector2(0.0, 5.0)]), col)


func _draw_button(btn: Dictionary) -> void:
	var c: Vector2 = btn["center"]
	var r := float(btn["radius"])
	var down := bool(_pressed.get(btn["id"], false))
	var primary := str(btn["id"]) == "attack"
	var fill := Color(0.86, 0.70, 0.32, 0.92) if down else Color(0.04, 0.07, 0.13, 0.62)
	if not down and primary:
		fill = Color(0.22, 0.17, 0.09, 0.72)
	var ring := Color(1.0, 0.94, 0.78, 1.0) if down else Color(0.89, 0.72, 0.36, 0.88)
	if not down and primary:
		ring = Color(0.98, 0.84, 0.50, 0.95)
	draw_circle(c, r, fill)
	draw_arc(c, r, 0.0, TAU, 32, ring, 1.8, true)
	var label := str(btn["label"])
	var txt := Color(0.05, 0.07, 0.12) if down else Color(0.97, 0.92, 0.82)
	UiKit.draw_text_centered(self, label, c.x, c.y - 4.5, 8, txt, true)


func get_debug_state() -> Dictionary:
	return {
		"active": _active, "enabled": enabled, "blocked": blocked, "visible": visible,
		"stickIndex": _stick_index,
		"stick": [snappedf(_stick_delta.x, 0.1), snappedf(_stick_delta.y, 0.1)],
		"stickOrigin": [snappedf(_stick_origin.x, 0.1), snappedf(_stick_origin.y, 0.1)],
		"pressed": _pressed.duplicate(),
		"held": _held.duplicate(),
		"touches": touches_in, "actionsSent": actions_sent,
	}
