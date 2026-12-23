extends "res://src/ui/screen_base.gd"

## Credits screen in the main-menu style: storm-castle backdrop, gold title
## with diamonds, framed credits panel, the plain-text BACK TO MAIN MENU item
## with the animated gold highlight and the main-menu footer strip. Lists only
## real credits.


var _back_button: Button
var _chrome: Control = null
var _focus_layer: Control = null
var _time := 0.0


func _ready() -> void:
	_add_backdrop(0.62)
	_chrome = _add_chrome(_draw_chrome)
	_back_button = MenuStyle.make_menu_button("BACK TO MAIN MENU", 16, false, 220)
	_place(_back_button, 210, 304, 220, 24)
	add_child(_back_button)
	_wire_hover_focus(_back_button, "ui_back")
	_back_button.pressed.connect(func() -> void: go("main_menu"))
	_back_button.grab_focus()
	_focus_layer = _add_chrome(_draw_focus_layer)
	set_process(true)


func _process(delta: float) -> void:
	_time += delta
	if _focus_layer != null and is_instance_valid(_focus_layer):
		_focus_layer.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		go("main_menu")


func _draw_chrome(ci: CanvasItem) -> void:
	MenuStyle.draw_title(ci, "CREDITS", "A CO-OP RUN-AND-GUN")
	var panel := Rect2(110, 64, 420, 232)
	UiKit.draw_panel(ci, panel, UiKit.COLOR_PANEL, UiKit.COLOR_PANEL_BORDER, true, true)
	UiKit.draw_text_centered(ci, "YES, YOUR GRACE!", 320, 74, 16, UiKit.COLOR_GOLD, true)
	UiKit.draw_text_centered(ci, "VERSION 1.0.0 - BROWSER RELEASE", 320, 98, 8, UiKit.COLOR_GOLD_LIGHT)
	UiKit.draw_divider(ci, 136, 504, 114, UiKit.COLOR_PANEL_BORDER)

	UiKit.draw_text_centered(ci, "DESIGN, CODE AND PIXEL ART", 320, 122, 8, UiKit.COLOR_TEXT)
	UiKit.draw_text_centered(ci, "FREEBUFF", 320, 134, 8, UiKit.COLOR_GOLD_LIGHT, true)

	UiKit.draw_text_centered(ci, "ENGINE", 320, 152, 8, UiKit.COLOR_MUTED)
	UiKit.draw_text_centered(ci, "GODOT 4.8 - MIT LICENSE", 320, 164, 8, UiKit.COLOR_TEXT)

	UiKit.draw_text_centered(ci, "FONTS", 320, 180, 8, UiKit.COLOR_MUTED)
	UiKit.draw_text_centered(ci, "SILKSCREEN (UI) AND ALICE (LOGO) - SIL OPEN FONT LICENSE 1.1", 320, 192, 8, UiKit.COLOR_TEXT)

	UiKit.draw_text_centered(ci, "ART: SPRITE SETS AND BACKDROPS ARE ORIGINAL ART MADE FOR THIS PROJECT.", 320, 212, 8, UiKit.COLOR_AMBER)
	UiKit.draw_text_centered(ci, "AUDIO: SYNTHESISED CHIPTUNE MUSIC, JINGLES AND SOUND EFFECTS.", 320, 224, 8, UiKit.COLOR_AMBER)
	UiKit.draw_text_centered(ci, "ONLINE CO-OP: ONE FLY.IO APP SERVES THE GAME PAGE AND THE CO-OP SERVER.", 320, 242, 8, UiKit.COLOR_TEXT)
	UiKit.draw_text_centered(ci, "STORY REFERENCE: DOCS/NARRATIVE_BIBLE.MD", 320, 258, 8, UiKit.COLOR_MUTED)
	UiKit.draw_text_centered(ci, "V%s" % ProjectSettings.get_setting("application/config/version", "1.0.0"), 320, 276, 8, UiKit.COLOR_GOLD_DEEP, true)
	MenuStyle.draw_footer(ci, "ESC: BACK   F11: FULLSCREEN")


func _draw_focus_layer(ci: CanvasItem) -> void:
	MenuStyle.draw_menu_focus(ci, _back_button, _time)


func get_debug_state() -> Dictionary:
	return {"buttons": _button_rects({"back": _back_button})}
