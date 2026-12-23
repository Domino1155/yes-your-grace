extends RefCounted

## Production VFX sprite kit (Phase 8). Loads res://assets/sprites/vfx/vfx.json
## and draws the pixel-art effect strips (authored by art_src/vfx/vfx_sheet.py,
## 1 texture pixel = 1 logical pixel, nearest filter). Purely visual: draw()
## never changes game state and returns false when an effect asset is missing,
## so callers keep their procedural fallback.
##
## Strip layout: dirs segments of `frames` cells each (cell = cell[0] x cell[1]).
## Direction order is E, SE, S, SW, W, NW, N, NE (screen angle = dir * 45 deg).

const DIR := "res://assets/sprites/vfx/"
const MANIFEST := DIR + "vfx.json"

static var _effects: Dictionary = {}
static var _textures: Dictionary = {}
static var _loaded := false


static func _ensure() -> void:
	if _loaded:
		return
	_loaded = true
	if not FileAccess.file_exists(MANIFEST):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	if parsed is Dictionary:
		var fx: Variant = (parsed as Dictionary).get("effects", {})
		if fx is Dictionary:
			_effects = fx


static func effect_names() -> Array:
	_ensure()
	return _effects.keys()


static func has(effect: String) -> bool:
	_ensure()
	return _effects.has(effect)


static func info(effect: String) -> Dictionary:
	_ensure()
	var entry: Variant = _effects.get(effect, {})
	return entry if entry is Dictionary else {}


## Length in seconds of one pass of the effect.
static func length(effect: String) -> float:
	var m := info(effect)
	if m.is_empty():
		return 0.0
	return float(int(m.get("frames", 1))) / maxf(0.01, float(m.get("fps", 12)))


static func dir_index(dir: Vector2) -> int:
	if dir.length_squared() < 0.0001:
		return 0
	return posmod(int(round(dir.angle() / (PI / 4.0))), 8)


static func texture(effect: String) -> Texture2D:
	if _textures.has(effect):
		return _textures[effect]
	var m := info(effect)
	var tex: Texture2D = null
	if not m.is_empty():
		var path := DIR + str(m.get("file", ""))
		if ResourceLoader.exists(path):
			tex = load(path) as Texture2D
	_textures[effect] = tex
	return tex


## Draws one frame of `effect` with its centre (anchor "center") or its bottom
## centre (anchor "feet") at `pos` in the CanvasItem's local space. `t` is the
## elapsed time in seconds since the effect started. opts: "dir" (0..7),
## "offset" (Vector2), "modulate" (Color), "anchor" ("center" / "feet").
static func draw(ci: CanvasItem, effect: String, pos: Vector2, t: float, opts: Dictionary = {}) -> bool:
	var tex := texture(effect)
	if tex == null or ci == null:
		return false
	var m := info(effect)
	var cell: Variant = m.get("cell", [16, 16])
	var cw := int(cell[0])
	var ch := int(cell[1])
	var n := maxi(1, int(m.get("frames", 1)))
	var dirs := maxi(1, int(m.get("dirs", 1)))
	var fps := maxf(0.01, float(m.get("fps", 12.0)))
	var loop := bool(m.get("loop", false))
	var step := int(floor(maxf(0.0, t) * fps))
	var frame := posmod(step, n) if loop else clampi(step, 0, n - 1)
	var di := clampi(int(opts.get("dir", 0)), 0, dirs - 1)
	var col := di * n + frame
	var anchor := str(opts.get("anchor", m.get("anchor", "center")))
	var p: Vector2 = pos + (opts.get("offset", Vector2.ZERO) as Vector2)
	var dst := Vector2.ZERO
	if anchor == "feet":
		dst = Vector2(roundf(p.x - cw * 0.5), roundf(p.y - ch))
	else:
		dst = Vector2(roundf(p.x - cw * 0.5), roundf(p.y - ch * 0.5))
	var modulate_col: Color = opts.get("modulate", Color(1, 1, 1, 1))
	ci.draw_texture_rect_region(tex, Rect2(dst.x, dst.y, cw, ch), Rect2(col * cw, 0, cw, ch), modulate_col)
	return true
