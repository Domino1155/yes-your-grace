extends "res://src/ui/screen_base.gd"

## First screen ("ENTER THE HALL") in the main-menu style: the same storm-castle
## backdrop, pixel title logo block, left menu column and footer strip. The real
## start-up steps (fonts, roster data, audio buses) run behind a gold progress
## bar in the menu column; when loading finishes the progress is replaced by
## the ENTER THE HALL plain-text menu item. Enter / click / gamepad A (or the
## item itself) opens the main menu (or joins an invited room / resumes).

const STEP_SECONDS := 0.26
const STEPS := [
	["PREPARING DISPLAY", "display"],
	["LOADING PIXEL FONTS", "fonts"],
	["LOADING HERO ROSTER", "heroes"],
	["PREPARING AUDIO MIXER", "audio"],
	["OPENING THE HALL", "hall"],
]
const COLUMN_X := 36.0
const COLUMN_W := 220.0
const ENTER_Y := 152.0
const BAR_Y := 178.0
const AUDIO_NOTE := "SOUND: PRESS ANY KEY OR CLICK FIRST"
const ENTER_HINT := "PRESS ENTER, CLICK OR GAMEPAD A"
const FOOTER_HINT := "ENTER / CLICK: ENTER THE HALL   F11: FULLSCREEN"

var _backdrop: Control = null
var _chrome: Control = null
var _focus_layer: Control = null
var _timer := 0.0
var _progress := 0.0
var _step_index := -1
var _ready_to_enter := false
var _advancing := false
var _roster_count := 0
var _heroes: Array = []
var _enter_button: Button
var _last_drawn_percent := -1
var _twinkle := 0.0


func _ready() -> void:
	_backdrop = _add_backdrop(0.0)
	_chrome = _add_chrome(_draw_chrome)
	_enter_button = MenuStyle.make_menu_button("ENTER THE HALL", 16, true, COLUMN_W)
	_enter_button.visible = false
	_enter_button.disabled = true
	_place(_enter_button, COLUMN_X, ENTER_Y, COLUMN_W, 24)
	_enter_button.pressed.connect(_advance)
	add_child(_enter_button)
	_wire_hover_focus(_enter_button)
	_focus_layer = _add_chrome(_draw_focus_layer)
	set_process(true)


func _process(delta: float) -> void:
	_timer += delta
	_twinkle += delta
	var total := STEP_SECONDS * STEPS.size()
	_progress = clampf(_timer / total, 0.0, 1.0)
	var idx := mini(int(_timer / STEP_SECONDS), STEPS.size() - 1)
	while _step_index < idx:
		_step_index += 1
		_run_step(STEPS[_step_index][1])
	if not _ready_to_enter and _timer >= total + 0.12:
		_finish_loading()
	var percent := int(round(_progress * 100.0))
	if percent != _last_drawn_percent or fmod(_twinkle, 0.34) < delta:
		_last_drawn_percent = percent
		_repaint()
	# The menu-item highlight (band pulse, diamond, underline shimmer) animates.
	if _focus_layer != null and is_instance_valid(_focus_layer):
		_focus_layer.queue_redraw()


func _repaint() -> void:
	if _chrome != null and is_instance_valid(_chrome):
		_chrome.queue_redraw()


func _run_step(step: String) -> void:
	match step:
		"fonts":
			UiKit.font_regular()
			UiKit.font_bold()
		"heroes":
			_heroes = HeroData.load_heroes()
			_roster_count = _heroes.size()
		"audio":
			#print buses via Settings? The autoload already created "Music" and "SFX".
			Settings._ensure_audio_buses()
		_:
			pass
	_repaint()


func _finish_loading() -> void:
	_ready_to_enter = true
	_progress = 1.0
	_enter_button.visible = true
	_enter_button.disabled = false
	_enter_button.grab_focus()
	_repaint()


func _advance() -> void:
	if not _ready_to_enter or _advancing:
		return
	_advancing = true
	if not Net.invited_room_code().is_empty():
		# Invitation URL (?room=CODE): go straight to the multiplayer join flow.
		go("multiplayer")
	elif not Net.resume_token.is_empty():
		# Page refresh in a tab that was already online: resume the session
		# (welcome -> room.state -> lobby or mission, driven by the server).
		Net.ensure_connected(Net.display_name)
		go("multiplayer")
	else:
		go("main_menu")


func _unhandled_input(event: InputEvent) -> void:
	if not _ready_to_enter:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_advance()
	elif event.is_action_pressed("ui_accept"):
		_advance()


func _draw_chrome(ci: CanvasItem) -> void:
	# Left shade, accent line, pixel title logo and pulsing subtitle: the same
	# block as the main menu.
	MenuStyle.draw_logo_block(ci, _twinkle)
	if not _ready_to_enter:
		# Loading state: the current step and a segmented gold progress bar in
		# the menu column.
		var step_label: String = STEPS[_step_index][0] if _step_index >= 0 else "PREPARING"
		UiKit.draw_text(ci, step_label + "...", Vector2(COLUMN_X, ENTER_Y), 8, UiKit.COLOR_GOLD_LIGHT, true, true)
		var bar := Rect2(COLUMN_X, BAR_Y, COLUMN_W - 38.0, 8.0)
		ci.draw_rect(bar.grow(1.0), UiKit.COLOR_GOLD_DEEP)
		ci.draw_rect(bar, Color("060c17"))
		var fill_w := int(round((bar.size.x - 2.0) * _progress))
		if fill_w > 0:
			ci.draw_rect(Rect2(bar.position.x + 1.0, bar.position.y + 1.0, fill_w, bar.size.y - 2.0), UiKit.COLOR_GOLD)
			ci.draw_rect(Rect2(bar.position.x + 1.0, bar.position.y + 1.0, fill_w, 1.0), UiKit.COLOR_GOLD_LIGHT)
			ci.draw_rect(Rect2(bar.position.x + 1.0, bar.position.y + bar.size.y - 2.0, fill_w, 1.0), UiKit.COLOR_GOLD_DEEP)
			for i in range(1, 10):
				var nx := bar.position.x + 1.0 + int((bar.size.x - 2.0) * float(i) / 10.0)
				if nx < bar.position.x + 1.0 + fill_w:
					ci.draw_rect(Rect2(nx, bar.position.y + 1.0, 1.0, bar.size.y - 2.0), Color("060c17"))
		UiKit.draw_text_right(ci, "%d%%" % int(round(_progress * 100.0)), COLUMN_X + COLUMN_W, BAR_Y + 1.0, 8, UiKit.COLOR_GOLD_LIGHT, true)
		_draw_audio_note(ci, BAR_Y + 18.0)
		UiKit.draw_text(ci, "BUILDING THE HALL", Vector2(COLUMN_X, BAR_Y + 34.0), 8, UiKit.COLOR_MUTED, false, true)
	else:
		# Ready state: the ENTER THE HALL menu item sits where the main menu
		# column starts (the focus layer draws its highlight).
		UiKit.draw_text(ci, "TAP TO ENTER THE HALL" if Touch.controls_active else ENTER_HINT, Vector2(COLUMN_X, ENTER_Y + 28.0), 8, UiKit.COLOR_CREAM, false, true)
		_draw_audio_note(ci, ENTER_Y + 42.0)
	# Footer strip: version left, key hint right (same as the main menu).
	MenuStyle.draw_footer(ci, "TAP: ENTER THE HALL" if Touch.controls_active else FOOTER_HINT)


func _draw_audio_note(ci: CanvasItem, top_y: float) -> void:
	if Audio.is_unlocked():
		UiKit.draw_text(ci, "AUDIO READY", Vector2(COLUMN_X, top_y), 8, UiKit.COLOR_GOLD_LIGHT, false, true)
	elif Touch.controls_active:
		UiKit.draw_text(ci, "SOUND: TAP TO START THE SOUND", Vector2(COLUMN_X, top_y), 8, UiKit.COLOR_GOLD_DEEP, false, true)
	else:
		UiKit.draw_text(ci, AUDIO_NOTE, Vector2(COLUMN_X, top_y), 8, UiKit.COLOR_GOLD_DEEP, false, true)


func _draw_focus_layer(ci: CanvasItem) -> void:
	if _enter_button != null and _enter_button.visible:
		MenuStyle.draw_menu_focus(ci, _enter_button, _twinkle)


func get_debug_state() -> Dictionary:
	var step_label := "PREPARING"
	if _ready_to_enter:
		step_label = "READY"
	elif _step_index >= 0:
		step_label = STEPS[_step_index][0]
	return {
		"readyToEnter": _ready_to_enter,
		"progress": _progress,
		"step": step_label,
		"rosterCount": _roster_count,
		"enterButton": _rect_info(_enter_button),
		"audioUnlocked": Audio.is_unlocked(),
		"style": "main_menu",
	}
