class_name UiKit
extends RefCounted

## Shared pixel UI kit for the 640 x 360 logical viewport.
## Deep navy surfaces, antique gold accents, 1 px pixel borders, Silkscreen
## font and hard 2 px shadows. No rounded or glossy default controls.

const COLOR_BG := Color("070d18")
const COLOR_PANEL_DEEP := Color("0e1a2e")
const COLOR_PANEL := Color("0c1627")
const COLOR_PANEL_BORDER := Color("2b4264")
const COLOR_PANEL_TOP := Color("42608f")
const COLOR_SHADOW := Color("03060c")
const COLOR_GOLD := Color("e2b85b")
const COLOR_GOLD_LIGHT := Color("ffe6a8")
const COLOR_GOLD_DEEP := Color("9b6a2e")
const COLOR_CREAM := Color("f4e8cf")
const COLOR_TEXT := Color("cfd9e8")
const COLOR_MUTED := Color("7f94b2")
const COLOR_GREEN := Color("7de08f")
const COLOR_CYAN := Color("7ad9e6")
const COLOR_AMBER := Color("f0c05a")
const COLOR_RED := Color("ff7c78")
const COLOR_NAVY := Color("0a101c")

const COLOR_PARCHMENT := Color("e9d8b4")
const COLOR_PARCHMENT_LIGHT := Color("f4e8cf")
const COLOR_PARCHMENT_DARK := Color("c9b48a")
const COLOR_INK := Color("2a1c12")
const COLOR_INK_SOFT := Color("5a4630")
const COLOR_WOOD := Color("3b271d")
const COLOR_WOOD_LIGHT := Color("6c4630")
const COLOR_WOOD_HI := Color("8a5a3a")

const FONT_REGULAR_PATH := "res://assets/fonts/silkscreen/Silkscreen-Regular.ttf"
const FONT_BOLD_PATH := "res://assets/fonts/silkscreen/Silkscreen-Bold.ttf"

const FONT_SIZE_SMALL := 8
const FONT_SIZE_BODY := 16
const FONT_SIZE_TITLE := 24
const FONT_SIZE_LOGO := 32

static var _font_regular: Font
static var _font_bold: Font
static var _grabber_tex: ImageTexture
static var _grabber_tex_hi: ImageTexture


# ---------------------------------------------------------------------------
# Fonts
# ---------------------------------------------------------------------------

static func font_regular() -> Font:
	if _font_regular == null:
		_font_regular = _load_font(FONT_REGULAR_PATH)
	return _font_regular


static func font_bold() -> Font:
	if _font_bold == null:
		_font_bold = _load_font(FONT_BOLD_PATH)
	return _font_bold


static func _load_font(path: String) -> Font:
	var loaded := load(path)
	if loaded is FontFile:
		var file: FontFile = loaded
		file.antialiasing = TextServer.FONT_ANTIALIASING_NONE
		file.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
		file.allow_system_fallback = false
		return file
	return ThemeDB.fallback_font


static func font(bold: bool = false) -> Font:
	return font_bold() if bold else font_regular()


# ---------------------------------------------------------------------------
# Drawing helpers (CanvasItem must be inside the tree and drawing in _draw)
# ---------------------------------------------------------------------------

static func text_size(text: String, size: int = 8, bold: bool = false) -> Vector2:
	return font(bold).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)


static func draw_text(
	ci: CanvasItem,
	text: String,
	top_left: Vector2,
	size: int = 8,
	color: Color = COLOR_CREAM,
	bold: bool = false,
	shadow: bool = false,
	outline: int = 0,
	outline_color: Color = COLOR_SHADOW,
	shadow_offset: Vector2 = Vector2(1, 1)
) -> void:
	var f := font(bold)
	var pos := Vector2(roundf(top_left.x), roundf(top_left.y) + f.get_ascent(size))
	if shadow:
		ci.draw_string(f, pos + shadow_offset, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, COLOR_SHADOW)
	if outline > 0:
		ci.draw_string_outline(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, outline_color)
	ci.draw_string(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


static func draw_text_centered(
	ci: CanvasItem,
	text: String,
	center_x: float,
	top_y: float,
	size: int = 8,
	color: Color = COLOR_CREAM,
	bold: bool = false,
	shadow: bool = false,
	outline: int = 0,
	outline_color: Color = COLOR_SHADOW,
	shadow_offset: Vector2 = Vector2(1, 1)
) -> void:
	var width := text_size(text, size, bold).x
	draw_text(ci, text, Vector2(roundf(center_x - width * 0.5), top_y), size, color, bold, shadow, outline, outline_color, shadow_offset)


static func draw_text_right(
	ci: CanvasItem,
	text: String,
	right_x: float,
	top_y: float,
	size: int = 8,
	color: Color = COLOR_CREAM,
	bold: bool = false,
	shadow: bool = false
) -> void:
	var width := text_size(text, size, bold).x
	draw_text(ci, text, Vector2(roundf(right_x - width), top_y), size, color, bold, shadow)


## Breaks text at spaces so every line fits within max_width (pixels) at this
## font size. A word that is wider than one line on its own is cut into
## pieces that fit.
static func wrap_text(text: String, max_width: float, size: int = 8, bold: bool = false) -> Array:
	var lines: Array = []
	var current := ""
	for raw_word in text.split(" ", false):
		var word := str(raw_word)
		while word.length() > 1 and text_size(word, size, bold).x > max_width:
			var cut := word.length() - 1
			while cut > 1 and text_size(word.substr(0, cut), size, bold).x > max_width:
				cut -= 1
			if not current.is_empty():
				lines.append(current)
				current = ""
			lines.append(word.substr(0, cut))
			word = word.substr(cut)
		if current.is_empty():
			current = word
		elif text_size(current + " " + word, size, bold).x <= max_width:
			current += " " + word
		else:
			lines.append(current)
			current = word
	if not current.is_empty():
		lines.append(current)
	return lines


## Lays out text to fit a box: one line when it fits, otherwise it wraps at
## spaces (up to max_lines lines) and shrinks the font from size down to
## min_size until the lines fit max_width and max_height.
## Returns {lines, font_size, line_height, block_height, max_line_width, fits}.
static func fit_text(
	text: String,
	max_width: float,
	max_height: float,
	size: int = 8,
	bold: bool = false,
	max_lines: int = 2,
	min_size: int = 6
) -> Dictionary:
	var font_size := size
	while true:
		var lines := wrap_text(text, max_width, font_size, bold)
		var widest := 0.0
		for line in lines:
			widest = maxf(widest, text_size(str(line), font_size, bold).x)
		var line_height := font(bold).get_height(font_size)
		var block_height := float(lines.size()) * line_height
		var fits := lines.size() <= max_lines and widest <= max_width and block_height <= max_height
		if fits or font_size <= min_size:
			return {
				"lines": lines,
				"font_size": font_size,
				"line_height": line_height,
				"block_height": block_height,
				"max_line_width": widest,
				"fits": fits,
			}
		font_size -= 1
	return {}


## Draws text centred inside rect with fit_text: long text wraps onto more
## lines and shrinks when needed, so it stays inside the rectangle.
## `padding` is the empty space kept on each side. Returns the layout.
static func draw_text_fitted_centered(
	ci: CanvasItem,
	text: String,
	rect: Rect2,
	size: int = 8,
	color: Color = COLOR_CREAM,
	bold: bool = false,
	max_lines: int = 2,
	padding: Vector2 = Vector2(6, 2)
) -> Dictionary:
	var layout := fit_text(
		text,
		maxf(1.0, rect.size.x - padding.x * 2.0),
		maxf(1.0, rect.size.y - padding.y * 2.0),
		size,
		bold,
		max_lines
	)
	var lines: Array = layout.get("lines", [])
	var font_size := int(layout.get("font_size", size))
	var line_height := float(layout.get("line_height", 0.0))
	var block_height := float(layout.get("block_height", 0.0))
	var top := rect.position.y + roundf((rect.size.y - block_height) * 0.5)
	var center_x := rect.position.x + rect.size.x * 0.5
	for i in lines.size():
		draw_text_centered(ci, str(lines[i]), center_x, top + i * line_height, font_size, color, bold)
	return layout


## Settings > Quality > FPS COUNTER: frame rate in the bottom-right corner of
## the game screen (solo mission, combat arena and online mission HUDs).
static func draw_fps(ci: CanvasItem) -> void:
	if ci == null:
		return
	# The Settings autoload is read from the tree (not by name) so this global
	# class still compiles in `-s` test scripts, where autoload names are not
	# visible at compile time.
	var loop := Engine.get_main_loop()
	if not (loop is SceneTree):
		return
	var settings: Node = (loop as SceneTree).root.get_node_or_null("Settings")
	if settings == null or not bool(settings.get("fps_counter")):
		return
	draw_text_right(ci, "%d FPS" % int(round(Engine.get_frames_per_second())), 632.0, 346.0, 8, COLOR_MUTED, false, true)


static func draw_panel(
	ci: CanvasItem,
	rect: Rect2,
	fill: Color = COLOR_PANEL,
	border: Color = COLOR_PANEL_BORDER,
	shadow: bool = true,
	pins: bool = true,
	top_highlight: bool = true
) -> void:
	var r := Rect2(rect.position.floor(), rect.size.floor())
	if shadow:
		ci.draw_rect(Rect2(r.position + Vector2(2, 2), r.size), Color(0.012, 0.024, 0.047, 0.85))
	ci.draw_rect(r, fill)
	# 1 px border.
	ci.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 1), border)
	ci.draw_rect(Rect2(r.position.x, r.position.y + r.size.y - 1, r.size.x, 1), border)
	ci.draw_rect(Rect2(r.position.x, r.position.y, 1, r.size.y), border)
	ci.draw_rect(Rect2(r.position.x + r.size.x - 1, r.position.y, 1, r.size.y), border)
	if top_highlight and r.size.x > 4:
		ci.draw_rect(Rect2(r.position.x + 1, r.position.y + 1, r.size.x - 2, 1), COLOR_PANEL_TOP)
	if pins:
		ci.draw_rect(Rect2(r.position, Vector2(2, 2)), COLOR_GOLD)
		ci.draw_rect(Rect2(r.position.x + r.size.x - 2, r.position.y, 2, 2), COLOR_GOLD)
		ci.draw_rect(Rect2(r.position.x, r.position.y + r.size.y - 2, 2, 2), COLOR_GOLD)
		ci.draw_rect(Rect2(r.position.x + r.size.x - 2, r.position.y + r.size.y - 2, 2, 2), COLOR_GOLD)


static func draw_divider(ci: CanvasItem, x1: float, x2: float, y: float, color: Color = COLOR_PANEL_BORDER) -> void:
	ci.draw_rect(Rect2(roundf(x1), roundf(y), roundf(x2 - x1), 1), color)


static func draw_pixel_diamond(ci: CanvasItem, center: Vector2, color: Color, radius: int = 3) -> void:
	var cx := roundf(center.x)
	var cy := roundf(center.y)
	for dy in range(-radius, radius + 1):
		var half := radius - absi(dy)
		ci.draw_rect(Rect2(cx - half, cy + dy, half * 2 + 1, 1), color)


# ---------------------------------------------------------------------------
# Controls
# ---------------------------------------------------------------------------

static func make_label(text: String, size: int = 8, color: Color = COLOR_CREAM, bold: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", font(bold))
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


static func make_style(bg: Color, border: Color, border_width: int = 1, pad_h: float = 10.0, pad_v: float = 6.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(0)
	sb.anti_aliasing = false
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


static func _button_padding(font_size: int) -> Vector2:
	if font_size >= 24:
		return Vector2(14.0, 7.0)
	if font_size >= 16:
		return Vector2(12.0, 4.0)
	return Vector2(6.0, 2.0)


static func make_button(text: String, variant: String = "secondary", size: int = 16, min_height: float = 0.0, min_width: float = 0.0) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", font_bold())
	button.add_theme_font_size_override("font_size", size)
	button.set_meta("variant", variant)
	button.set_meta("font_size", size)
	button.custom_minimum_size = Vector2(min_width, min_height)
	style_button(button, variant)
	return button


static func style_button(button: Button, variant: String) -> void:
	button.set_meta("variant", variant)
	if variant == "menu":
		# Plain text menu item (main menu): no box, cream text, gold on hover / focus.
		var empty := StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			button.add_theme_stylebox_override(state, empty)
		button.add_theme_color_override("font_color", Color("f2ead8"))
		button.add_theme_color_override("font_hover_color", COLOR_GOLD_LIGHT)
		button.add_theme_color_override("font_focus_color", COLOR_GOLD_LIGHT)
		button.add_theme_color_override("font_pressed_color", Color("fff6d8"))
		button.add_theme_color_override("font_hover_pressed_color", Color("fff6d8"))
		button.add_theme_color_override("font_disabled_color", Color("52637d"))
		return
	var font_size: int = int(button.get_meta("font_size", 16))
	var padding := _button_padding(font_size)
	var normal_bg := COLOR_PANEL
	var normal_border := COLOR_PANEL_BORDER
	var normal_text := COLOR_CREAM
	var hover_bg := Color("14243f")
	var hover_border := COLOR_GOLD
	var hover_text := COLOR_GOLD_LIGHT
	var pressed_bg := Color("1d3658")
	var pressed_text := COLOR_CREAM
	var focus_border := COLOR_GOLD_LIGHT
	match variant:
		"primary":
			normal_bg = COLOR_GOLD
			normal_border = COLOR_GOLD_LIGHT
			normal_text = COLOR_NAVY
			hover_bg = Color("f0c96e")
			hover_border = Color("fff6d8")
			hover_text = COLOR_NAVY
			pressed_bg = Color("b98f3e")
			pressed_text = COLOR_NAVY
			focus_border = Color("fff6d8")
		"danger":
			normal_bg = Color("26111a")
			normal_border = Color("6e2b39")
			normal_text = Color("ffd9d2")
			hover_bg = Color("381823")
			hover_border = COLOR_RED
			hover_text = Color("ffe4df")
			pressed_bg = Color("4a1f2c")
			pressed_text = Color("ffe4df")
		"capture":
			normal_bg = Color("2a2110")
			normal_border = COLOR_GOLD
			normal_text = COLOR_GOLD_LIGHT
			hover_bg = Color("3a2d14")
			hover_border = Color("fff6d8")
			hover_text = Color("fff6d8")
			pressed_bg = Color("4a3a1a")
			pressed_text = Color("fff6d8")
		_:
			pass
	button.add_theme_stylebox_override("normal", make_style(normal_bg, normal_border, 1, padding.x, padding.y))
	button.add_theme_stylebox_override("hover", make_style(hover_bg, hover_border, 1, padding.x, padding.y))
	button.add_theme_stylebox_override("pressed", make_style(pressed_bg, COLOR_GOLD, 1, padding.x, padding.y))
	button.add_theme_stylebox_override("hover_pressed", make_style(pressed_bg, COLOR_GOLD, 1, padding.x, padding.y))
	button.add_theme_stylebox_override("disabled", make_style(Color("0a1220"), Color("1c2c44"), 1, padding.x, padding.y))
	button.add_theme_stylebox_override("focus", make_style(Color(0, 0, 0, 0), focus_border, 2, 0, 0))
	button.add_theme_color_override("font_color", normal_text)
	button.add_theme_color_override("font_hover_color", hover_text)
	button.add_theme_color_override("font_focus_color", normal_text)
	button.add_theme_color_override("font_pressed_color", pressed_text)
	button.add_theme_color_override("font_hover_pressed_color", pressed_text)
	button.add_theme_color_override("font_disabled_color", Color("52637d"))


static func link_vertical_focus(buttons: Array, wrap: bool = true) -> void:
	var count := buttons.size()
	for i in count:
		var button: Control = buttons[i] as Control
		if button == null:
			continue
		var prev_index := i - 1
		var next_index := i + 1
		if wrap:
			if prev_index < 0:
				prev_index = count - 1
			if next_index >= count:
				next_index = 0
		if prev_index >= 0:
			button.focus_neighbor_top = button.get_path_to(buttons[prev_index])
			button.focus_previous = button.get_path_to(buttons[prev_index])
		if next_index < count:
			button.focus_neighbor_bottom = button.get_path_to(buttons[next_index])
			button.focus_next = button.get_path_to(buttons[next_index])


static func link_horizontal_focus(buttons: Array, wrap: bool = true) -> void:
	var count := buttons.size()
	for i in count:
		var button: Control = buttons[i] as Control
		if button == null:
			continue
		var prev_index := i - 1
		var next_index := i + 1
		if wrap:
			if prev_index < 0:
				prev_index = count - 1
			if next_index >= count:
				next_index = 0
		if prev_index >= 0:
			button.focus_neighbor_left = button.get_path_to(buttons[prev_index])
		if next_index < count:
			button.focus_neighbor_right = button.get_path_to(buttons[next_index])


static func _make_grabber_texture(fill: Color, border: Color, highlight: Color) -> ImageTexture:
	var img := Image.create(8, 14, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in 14:
		for x in 8:
			var is_edge := x == 0 or x == 7 or y == 0 or y == 13
			var col := border if is_edge else fill
			if not is_edge and y == 2 and x >= 2 and x <= 5:
				col = highlight
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


static func style_slider(slider: HSlider) -> void:
	if _grabber_tex == null:
		_grabber_tex = _make_grabber_texture(COLOR_GOLD, COLOR_NAVY, COLOR_GOLD_LIGHT)
		_grabber_tex_hi = _make_grabber_texture(Color("fff0bf"), COLOR_NAVY, Color("fffdf2"))
	var track := make_style(Color("091221"), COLOR_PANEL_BORDER, 1, 0, 3)
	var filled := make_style(Color("9b6a2e"), COLOR_GOLD, 1, 0, 3)
	var filled_hi := make_style(COLOR_GOLD, COLOR_GOLD_LIGHT, 1, 0, 3)
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", filled)
	slider.add_theme_stylebox_override("grabber_area_highlight", filled_hi)
	slider.add_theme_icon_override("grabber", _grabber_tex)
	slider.add_theme_icon_override("grabber_highlight", _grabber_tex_hi)
	slider.add_theme_icon_override("grabber_disabled", _grabber_tex)
	slider.focus_mode = Control.FOCUS_ALL
	slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	slider.custom_minimum_size = Vector2(slider.custom_minimum_size.x, 18)


static func style_line_edit(edit: LineEdit) -> void:
	edit.add_theme_font_override("font", font_bold())
	edit.add_theme_font_size_override("font_size", FONT_SIZE_BODY)
	edit.add_theme_color_override("font_color", COLOR_CREAM)
	edit.add_theme_color_override("font_placeholder_color", Color("52637d"))
	edit.add_theme_color_override("font_selected_color", COLOR_NAVY)
	edit.add_theme_color_override("selection_color", COLOR_GOLD)
	edit.add_theme_color_override("caret_color", COLOR_GOLD_LIGHT)
	edit.add_theme_stylebox_override("normal", make_style(Color("091221"), COLOR_PANEL_BORDER, 1, 8, 5))
	edit.add_theme_stylebox_override("focus", make_style(Color("091221"), COLOR_GOLD, 2, 7, 4))
	edit.add_theme_stylebox_override("read_only", make_style(Color("0a1220"), COLOR_PANEL_BORDER, 1, 8, 5))
	edit.caret_blink = true
	edit.caret_blink_interval = 0.5
