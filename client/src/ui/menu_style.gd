extends RefCounted

## Shared look of the main menu ("Yes, Your Grace!"): the animated storm-castle
## backdrop, the pixel title logo block, the gold title + subtitle ornaments,
## plain-text menu items with the animated gold highlight and the footer strip.
## screen_base.gd loads this file as its `MenuStyle` constant, so the loading
## screen, main menu, party menu, lobby, settings, credits and hero select all
## share it (they extend screen_base.gd) and match the main menu.

const BackdropScript := preload("res://src/ui/menu_castle_backdrop.gd")
const UI_DIR := "res://assets/sprites/ui/"
const LOGO_PATH := UI_DIR + "menu_logo.png"
const SUBTITLE := "A CO-OP RUN-AND-GUN"
const FOOTER_Y := 341.0
const FOOTER_H := 19.0
const FOOTER_HINT_DEFAULT := "UP/DOWN: NAVIGATE   ENTER: SELECT   F11: FULLSCREEN"
const TITLE_SHADOW := Color("2a1608")
const FOOT_COLOR := Color(0.82, 0.86, 0.92, 0.92)
const BAND_COLOR := Color(0.89, 0.72, 0.36)

static var _logo_tex: Texture2D = null


## Adds the main-menu storm-castle backdrop (drifting clouds, rain, lightning,
## flickering castle windows, waving flags, lake) behind the screen content and
## an optional dark navy shade on top so panels stay readable.
static func add_backdrop(screen: Control, shade_alpha: float = 0.0) -> Control:
	var backdrop: Control = BackdropScript.new()
	backdrop.name = "CastleBackdrop"
	screen.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if shade_alpha > 0.0:
		var shade := ColorRect.new()
		shade.name = "BackdropShade"
		shade.color = Color(0.027, 0.051, 0.094, shade_alpha)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		screen.add_child(shade)
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return backdrop


static func logo_texture() -> Texture2D:
	if _logo_tex == null:
		_logo_tex = load(LOGO_PATH) as Texture2D
	return _logo_tex


## The left menu column of the main menu: soft dark bands over the stormy sky,
## the thin gold accent line, the pixel title logo and the pulsing subtitle.
static func draw_logo_block(ci: CanvasItem, time: float) -> void:
	for i in range(12):
		var band_x := float(i) * 21.0
		var band_a := 0.46 * (1.0 - float(i) / 12.0) * (1.0 - float(i) / 12.0)
		ci.draw_rect(Rect2(band_x, 0, 21.0, 360.0), Color(0.02, 0.035, 0.07, band_a))
	ci.draw_rect(Rect2(251, 146, 1, 190), Color(0.89, 0.72, 0.36, 0.24))
	ci.draw_rect(Rect2(252, 146, 1, 190), Color(0.02, 0.035, 0.07, 0.28))
	var tex := logo_texture()
	if tex != null:
		ci.draw_texture(tex, Vector2(20, 16))
	var sub_pulse := 0.75 + 0.25 * sin(time * 2.2)
	UiKit.draw_text(ci, SUBTITLE, Vector2(32, 133), 8, Color(UiKit.COLOR_GOLD_LIGHT.r, UiKit.COLOR_GOLD_LIGHT.g, UiKit.COLOR_GOLD_LIGHT.b, sub_pulse), false, true)
	UiKit.draw_pixel_diamond(ci, Vector2(26, 137), UiKit.COLOR_GOLD, 2)


## Gold screen title (bold gold, dark outline, hard shadow - the logo look)
## with an optional gold subtitle between two pixel diamonds and short rules.
static func draw_title(ci: CanvasItem, title: String, subtitle: String = "", center_x: float = 320.0, top_y: float = 8.0) -> void:
	UiKit.draw_text_centered(ci, title, center_x, top_y, 24, UiKit.COLOR_GOLD, true, true, 3, TITLE_SHADOW, Vector2(2, 2))
	if subtitle.is_empty():
		return
	var sub_y := top_y + 32.0
	UiKit.draw_text_centered(ci, subtitle, center_x, sub_y, 8, UiKit.COLOR_GOLD_LIGHT, false, true)
	var w: float = UiKit.text_size(subtitle, 8).x
	var dy := sub_y + 5.0
	var left_x := roundf(center_x - w * 0.5)
	var right_x := roundf(center_x + w * 0.5)
	UiKit.draw_pixel_diamond(ci, Vector2(left_x - 14.0, dy), UiKit.COLOR_GOLD, 2)
	ci.draw_rect(Rect2(left_x - 8.0, dy, 6.0, 1.0), UiKit.COLOR_GOLD_DEEP)
	ci.draw_rect(Rect2(right_x + 2.0, dy, 6.0, 1.0), UiKit.COLOR_GOLD_DEEP)
	UiKit.draw_pixel_diamond(ci, Vector2(right_x + 14.0, dy), UiKit.COLOR_GOLD, 2)


## Bottom strip identical to the main menu: version at the left, key hints at
## the right. Screens can draw a status line in the middle of the strip.
static func draw_footer(ci: CanvasItem, hint: String = FOOTER_HINT_DEFAULT) -> void:
	ci.draw_rect(Rect2(0, FOOTER_Y, 640, FOOTER_H), Color(0.02, 0.035, 0.07, 0.62))
	UiKit.draw_text(ci, "V%s" % ProjectSettings.get_setting("application/config/version", "1.0.0"), Vector2(16, 345), 8, FOOT_COLOR, false, true)
	UiKit.draw_text_right(ci, hint, 624, 345, 8, FOOT_COLOR, false, true)


## Main-menu highlight for the focused plain-text ("menu") item: soft gold
## band, left accent bar, pulsing diamond, underline and travelling shimmer.
static func draw_menu_focus(ci: CanvasItem, button: Button, time: float, band_width: float = -1.0) -> void:
	if button == null or not is_instance_valid(button) or not button.has_focus():
		return
	var pulse := 0.5 + 0.5 * sin(time * 4.2)
	var r := button.get_global_rect()
	var bw := band_width if band_width > 0.0 else r.size.x + 24.0
	ci.draw_rect(Rect2(r.position.x - 16.0, r.position.y + 3.0, bw, r.size.y - 8.0), Color(BAND_COLOR.r, BAND_COLOR.g, BAND_COLOR.b, 0.11 + 0.05 * pulse))
	ci.draw_rect(Rect2(r.position.x - 16.0, r.position.y + 3.0, 2.0, r.size.y - 8.0), Color(UiKit.COLOR_GOLD_LIGHT.r, UiKit.COLOR_GOLD_LIGHT.g, UiKit.COLOR_GOLD_LIGHT.b, 0.7 + 0.3 * pulse))
	var dx := r.position.x - 14.0 + 2.0 * pulse
	var cy := r.position.y + r.size.y * 0.5 + 2.0
	UiKit.draw_pixel_diamond(ci, Vector2(dx, cy), UiKit.COLOR_GOLD_LIGHT, 3)
	UiKit.draw_pixel_diamond(ci, Vector2(dx, cy), UiKit.COLOR_GOLD, 2)
	var font_size: int = int(button.get_meta("font_size", 16))
	var text_w: float = UiKit.text_size(button.text, font_size, true).x
	var text_x := r.position.x
	if button.alignment == HORIZONTAL_ALIGNMENT_CENTER:
		text_x = r.position.x + (r.size.x - text_w) * 0.5
	elif button.alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		text_x = r.position.x + r.size.x - text_w
	ci.draw_rect(Rect2(text_x, r.position.y + r.size.y - 4.0, text_w, 1.0), Color(BAND_COLOR.r, BAND_COLOR.g, BAND_COLOR.b, 0.8))
	ci.draw_rect(Rect2(text_x + 2.0, r.position.y + r.size.y - 3.0, maxf(0.0, text_w - 4.0), 1.0), Color(BAND_COLOR.r, BAND_COLOR.g, BAND_COLOR.b, 0.28))
	var shim_x := text_x + fmod(time * 70.0, maxf(1.0, text_w))
	ci.draw_rect(Rect2(shim_x, r.position.y + r.size.y - 5.0, 10.0, 1.0), Color(1.0, 0.95, 0.78, 0.85))


## Draws the highlight for whichever button in `buttons` has focus.
static func draw_focus_for(ci: CanvasItem, buttons: Array, time: float, band_width: float = -1.0) -> void:
	for entry in buttons:
		if entry is Button and is_instance_valid(entry) and (entry as Button).has_focus():
			draw_menu_focus(ci, entry as Button, time, band_width)
			return


## Plain-text menu item like the main menu entries (no box; cream text, gold
## on hover / focus; draw_menu_focus adds the animated highlight).
static func make_menu_button(text: String, size: int = 16, left_aligned: bool = true, min_width: float = 0.0) -> Button:
	var button := UiKit.make_button(text, "menu", size, 24.0 if size >= 16 else 22.0, min_width)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT if left_aligned else HORIZONTAL_ALIGNMENT_CENTER
	return button
