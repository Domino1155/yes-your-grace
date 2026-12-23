extends Control

## Base class for every menu screen hosted by App (scenes/app.tscn).
## Screens emit `navigate(screen_name, payload)`; App swaps the screen.

signal navigate(screen_name: String, payload: Dictionary)

const MenuStyle := preload("res://src/ui/menu_style.gd")


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func setup(_payload: Dictionary) -> void:
	pass


func go(screen_name: String, payload: Dictionary = {}) -> void:
	navigate.emit(screen_name, payload)


func get_debug_state() -> Dictionary:
	return {}


func _rect_info(ctrl: Control) -> Dictionary:
	var r := ctrl.get_global_rect()
	return {"x": r.position.x, "y": r.position.y, "w": r.size.x, "h": r.size.y}


func _button_rects(buttons: Dictionary) -> Dictionary:
	var out := {}
	for key in buttons:
		var ctrl: Control = buttons[key]
		if is_instance_valid(ctrl) and ctrl.is_visible_in_tree():
			out[key] = _rect_info(ctrl)
	return out


## Adds the main-menu storm-castle backdrop (MenuStyle) and an optional dark
## shade on top. Every menu screen uses it so all screens match the main menu.
func _add_backdrop(shade_alpha: float = 0.0) -> Control:
	return MenuStyle.add_backdrop(self, shade_alpha)


## Adds a transparent, mouse-ignoring draw layer above the backdrop.
## `draw_method` receives the layer as its only argument (bound here).
func _add_chrome(draw_method: Callable) -> Control:
	var chrome := Control.new()
	chrome.name = "Chrome"
	chrome.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chrome.draw.connect(draw_method.bind(chrome))
	add_child(chrome)
	chrome.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return chrome


func _place(control: Control, x: float, y: float, w: float, h: float) -> void:
	control.position = Vector2(x, y)
	control.size = Vector2(w, h)


## Makes a button follow the mouse hover with keyboard focus and plays the
## shared Phase 9 UI sounds: `ui_move` on focus and `click_sfx` on press
## (pass "" to silence the press, e.g. when the screen plays its own cue).
func _wire_hover_focus(button: BaseButton, click_sfx: String = "ui_confirm") -> void:
	button.mouse_entered.connect(func() -> void:
		if is_instance_valid(button) and button.is_visible_in_tree() and button.focus_mode != Control.FOCUS_NONE:
			button.grab_focus()
	)
	button.focus_entered.connect(func() -> void:
		if is_instance_valid(button) and button.is_visible_in_tree() and button.focus_mode != Control.FOCUS_NONE:
			Audio.play_sfx("ui_move")
	)
	if click_sfx != "":
		button.pressed.connect(func() -> void:
			Audio.play_sfx(click_sfx)
		)
