class_name HeroPuppet
extends RefCounted

## Placeholder pixel-art hero puppets drawn procedurally on a unit grid.
## They stand in for the final Aseprite sprites (later phase) and are shared
## by the character-select cards, the main-menu hall and the test-level HUD.
## Each hero uses its roster accent colour and a recognisable silhouette:
## hood + bow, tower shield + sword, twin axes, hooded staff, pointed hat.
##
## Grid coordinates: x is measured from the centre line (positive = forward),
## y is measured from the feet (negative = up). One grid unit = `unit` pixels,
## so every rectangle lands on whole pixels and stays crisp.

static func draw(ci: CanvasItem, hero_id: String, feet: Vector2, unit: int, opts: Dictionary = {}) -> void:
	var facing := int(opts.get("facing", 1))
	var bob := int(opts.get("bob", 0))
	var silhouette := bool(opts.get("silhouette", false))
	var pulse := clampf(float(opts.get("pulse", 0.0)), 0.0, 1.0)
	var p := _palette(hero_id, silhouette)
	var origin := Vector2(roundf(feet.x), roundf(feet.y) + bob * unit)

	var r := func(x: float, y: float, w: float, h: float, col: Color) -> void:
		var sx: float = origin.x + (x * unit if facing > 0 else -(x + w) * unit)
		ci.draw_rect(Rect2(sx, origin.y + y * unit, w * unit, h * unit), col)

	var ol: Color = p["outline"]
	match hero_id:
		"templar":
			_draw_templar(r, p, ol, silhouette)
		"berserker":
			_draw_berserker(r, p, ol, silhouette)
		"healer":
			_draw_healer(r, p, ol, pulse, silhouette)
		"mage":
			_draw_mage(r, p, ol, pulse, silhouette)
		_:
			_draw_archer(r, p, ol)


static func _draw_archer(r: Callable, p: Dictionary, ol: Color) -> void:
	# Silhouette backing (one unit wider than the body = dark outline).
	r.call(-5, -3, 10, 3, ol)
	r.call(-5, -9, 10, 7, ol)
	r.call(-8, -18, 5, 11, ol)
	r.call(-7, -19, 14, 11, ol)
	r.call(-4, -25, 8, 7, ol)
	r.call(6, -21, 4, 13, ol)
	# Cloak behind the body.
	r.call(-7, -17, 3, 9, p["accent_dark"])
	r.call(-7, -17, 1, 9, p["accent"])
	r.call(-7, -10, 3, 2, p["accent_dark"])
	# Legs and boots.
	r.call(-4, -8, 3, 6, p["cloth_dark"])
	r.call(1, -8, 3, 6, p["cloth_dark"])
	r.call(-4, -8, 3, 1, p["cloth"])
	r.call(1, -8, 3, 1, p["cloth"])
	r.call(-4, -2, 3, 2, p["leather_dark"])
	r.call(1, -2, 3, 2, p["leather_dark"])
	r.call(-4, -2, 3, 1, p["leather"])
	r.call(1, -2, 3, 1, p["leather"])
	# Jerkin and strap.
	r.call(-4, -17, 8, 8, p["leather"])
	r.call(-4, -17, 8, 1, p["leather_hi"])
	r.call(-1, -17, 2, 8, p["accent_dark"])
	r.call(-4, -10, 8, 2, p["leather_dark"])
	r.call(-1, -10, 2, 2, p["gold"])
	# Arms and bracers.
	r.call(-6, -17, 2, 7, p["leather"])
	r.call(4, -17, 2, 7, p["leather"])
	r.call(-6, -11, 2, 2, p["accent"])
	r.call(4, -11, 2, 2, p["accent"])
	# Hooded mantle.
	r.call(-5, -18, 10, 2, p["accent"])
	r.call(-5, -18, 4, 1, p["accent_light"])
	# Hood and face.
	r.call(-3, -24, 6, 6, p["accent"])
	r.call(-3, -24, 6, 1, p["accent_light"])
	r.call(-3, -23, 1, 4, p["accent_dark"])
	r.call(-1, -22, 4, 3, p["skin"])
	r.call(1, -21, 1, 1, p["eye"])
	r.call(2, -20, 1, 1, p["skin_dark"])
	# Bow in the front hand: stave, curved tips and string.
	r.call(7, -17, 1, 5, p["wood"])
	r.call(8, -20, 1, 3, p["wood"])
	r.call(8, -9, 1, 3, p["wood"])
	r.call(9, -19, 1, 2, p["wood_dark"])
	r.call(9, -8, 1, 2, p["wood_dark"])
	r.call(6, -20, 1, 12, p["string"])


static func _draw_templar(r: Callable, p: Dictionary, ol: Color, silhouette: bool) -> void:
	r.call(-5, -3, 10, 3, ol)
	r.call(-5, -9, 10, 7, ol)
	r.call(-7, -19, 14, 11, ol)
	r.call(-4, -27, 8, 9, ol)
	r.call(4, -19, 7, 14, ol)
	r.call(7, -29, 3, 14, ol)
	# Greaves and boots.
	r.call(-4, -8, 3, 6, p["metal_dark"])
	r.call(1, -8, 3, 6, p["metal_dark"])
	r.call(-4, -8, 3, 1, p["metal"])
	r.call(1, -8, 3, 1, p["metal"])
	r.call(-4, -2, 3, 2, p["leather_dark"])
	r.call(1, -2, 3, 2, p["leather_dark"])
	# Crimson tabard skirt.
	r.call(-2, -10, 4, 5, p["cloth"])
	r.call(-2, -10, 4, 1, p["accent"])
	# Cuirass.
	r.call(-4, -17, 8, 7, p["metal"])
	r.call(-4, -17, 8, 1, p["metal_hi"])
	r.call(-4, -12, 8, 2, p["metal_dark"])
	r.call(-1, -16, 2, 7, p["cloth"])
	r.call(-1, -16, 2, 1, p["accent"])
	r.call(-4, -11, 8, 2, p["leather_dark"])
	r.call(-1, -11, 2, 2, p["gold"])
	# Arms with gold cuffs.
	r.call(-6, -17, 2, 7, p["metal_dark"])
	r.call(4, -17, 2, 7, p["metal_dark"])
	r.call(-6, -11, 2, 2, p["gold"])
	r.call(4, -11, 2, 2, p["gold"])
	# Broad pauldrons.
	r.call(-7, -19, 5, 4, p["metal"])
	r.call(-7, -19, 5, 1, p["metal_hi"])
	r.call(2, -19, 5, 4, p["metal"])
	r.call(2, -19, 5, 1, p["metal_hi"])
	# Helmet with gold crest and visor.
	r.call(-3, -25, 6, 7, p["metal"])
	r.call(-3, -25, 6, 2, p["metal_hi"])
	r.call(-3, -25, 6, 1, p["accent"])
	r.call(-2, -27, 2, 2, p["accent"])
	r.call(-2, -27, 1, 2, p["accent_light"])
	r.call(3, -24, 1, 5, p["metal_hi"])
	r.call(-1, -22, 4, 2, p["eye"])
	r.call(-1, -20, 4, 1, p["skin"])
	# Tower shield.
	r.call(5, -18, 5, 12, p["metal_dark"])
	r.call(5, -18, 5, 1, p["accent"])
	r.call(5, -17, 5, 1, p["metal"])
	r.call(6, -18, 1, 12, p["metal"])
	r.call(6, -15, 2, 2, p["accent"])
	r.call(6, -13, 2, 5, p["metal_dark"])
	r.call(9, -14, 1, 6, p["metal"])
	# Upright sword.
	r.call(8, -28, 2, 11, p["metal_hi"])
	r.call(8, -28, 1, 11, p["sword"])
	r.call(6, -18, 5, 1, p["gold"])
	r.call(8, -17, 2, 2, p["leather_dark"])
	if not silhouette:
		r.call(9, -27, 1, 2, p["sword"])


static func _draw_berserker(r: Callable, p: Dictionary, ol: Color, _silhouette: bool) -> void:
	# Twin axes behind the body.
	r.call(-12, -24, 1, 16, ol)
	r.call(-14, -27, 5, 7, ol)
	r.call(10, -26, 1, 18, ol)
	r.call(11, -28, 5, 7, ol)
	r.call(-6, -4, 12, 4, ol)
	r.call(-6, -10, 12, 7, ol)
	r.call(-8, -20, 16, 12, ol)
	r.call(-4, -28, 8, 9, ol)
	r.call(-10, -25, 1, 15, p["wood_dark"])
	r.call(-13, -25, 3, 5, p["metal"])
	r.call(-13, -25, 3, 1, p["metal_hi"])
	r.call(9, -25, 1, 16, p["wood"])
	r.call(10, -26, 4, 5, p["metal"])
	r.call(10, -26, 4, 1, p["metal_hi"])
	r.call(13, -25, 1, 3, p["metal_hi"])
	# Legs and fur boots.
	r.call(-5, -9, 4, 6, p["leather_dark"])
	r.call(1, -9, 4, 6, p["leather_dark"])
	r.call(-5, -3, 4, 3, p["leather"])
	r.call(1, -3, 4, 3, p["leather"])
	r.call(-5, -3, 4, 1, p["accent_dark"])
	r.call(1, -3, 4, 1, p["accent_dark"])
	# Bare torso with harness straps.
	r.call(-5, -18, 10, 9, p["skin_dark"])
	r.call(-5, -17, 10, 2, p["skin"])
	r.call(-5, -18, 10, 2, p["leather_dark"])
	r.call(-2, -16, 2, 5, p["leather_dark"])
	r.call(1, -14, 2, 4, p["leather_dark"])
	r.call(-5, -11, 10, 2, p["leather_dark"])
	r.call(-1, -11, 2, 2, p["gold"])
	# Thick arms with bracers.
	r.call(-7, -18, 2, 8, p["skin_dark"])
	r.call(5, -18, 2, 8, p["skin_dark"])
	r.call(-7, -12, 2, 2, p["accent_dark"])
	r.call(5, -12, 2, 2, p["accent_dark"])
	# Fur shoulders.
	r.call(-8, -20, 5, 4, p["accent_dark"])
	r.call(3, -20, 5, 4, p["accent_dark"])
	r.call(-8, -20, 5, 1, p["accent"])
	r.call(3, -20, 5, 1, p["accent"])
	# Head, beard, horned helm.
	r.call(-3, -25, 6, 6, p["skin"])
	r.call(-3, -21, 6, 3, p["accent"])
	r.call(-1, -18, 4, 1, p["accent_dark"])
	r.call(1, -23, 1, 1, p["eye"])
	r.call(2, -22, 1, 1, p["skin_dark"])
	r.call(-4, -27, 8, 3, p["metal_dark"])
	r.call(-4, -27, 8, 1, p["metal"])
	r.call(-6, -29, 2, 3, p["cloth"])
	r.call(4, -29, 2, 3, p["cloth"])
	r.call(-6, -29, 1, 1, p["cloth_light"])
	r.call(5, -29, 1, 1, p["cloth_light"])


static func _draw_healer(r: Callable, p: Dictionary, ol: Color, pulse: float, silhouette: bool) -> void:
	r.call(-6, -20, 12, 20, ol)
	r.call(-5, -27, 10, 9, ol)
	r.call(7, -32, 4, 32, ol)
	# Flowing ivory robe.
	r.call(-5, -14, 10, 14, p["cloth"])
	r.call(-5, -3, 10, 1, p["cloth_dark"])
	r.call(-5, -14, 2, 12, p["cloth_dark"])
	r.call(-3, -14, 1, 13, p["accent_dark"])
	r.call(2, -14, 1, 13, p["accent_dark"])
	r.call(-1, -14, 2, 12, p["cloth_light"])
	r.call(-5, -11, 10, 1, p["gold"])
	# Sleeves with teal cuffs.
	r.call(-7, -17, 2, 7, p["cloth"])
	r.call(5, -17, 2, 7, p["cloth"])
	r.call(-7, -11, 2, 2, p["accent"])
	r.call(5, -11, 2, 2, p["accent"])
	# Mantle and hood.
	r.call(-5, -19, 10, 3, p["cloth"])
	r.call(-5, -19, 10, 1, p["accent"])
	r.call(-4, -25, 8, 7, p["cloth"])
	r.call(-4, -25, 8, 1, p["cloth_light"])
	r.call(-4, -24, 1, 5, p["cloth_dark"])
	r.call(-2, -23, 4, 5, p["accent_dark"])
	r.call(-1, -22, 3, 4, p["skin"])
	r.call(1, -21, 1, 1, p["eye"])
	r.call(2, -20, 1, 1, p["skin_dark"])
	# Staff with a glowing teal orb.
	r.call(8, -26, 1, 26, p["wood"])
	r.call(8, -26, 1, 1, p["wood_dark"])
	if not silhouette:
		var halo := Color(p["accent"])
		halo.a = 0.16 + pulse * 0.14
		r.call(6, -32, 5, 7, halo)
	r.call(7, -30, 3, 4, p["accent"])
	r.call(8, -30, 1, 2, p["accent_light"])
	r.call(8, -32, 1, 2, p["accent"])


static func _draw_mage(r: Callable, p: Dictionary, ol: Color, pulse: float, silhouette: bool) -> void:
	r.call(-6, -17, 12, 17, ol)
	r.call(-4, -23, 8, 7, ol)
	r.call(-8, -25, 16, 4, ol)
	r.call(-5, -32, 10, 9, ol)
	r.call(7, -32, 4, 32, ol)
	# Long robe.
	r.call(-5, -14, 10, 14, p["cloth"])
	r.call(-5, -2, 10, 2, p["accent_dark"])
	r.call(-5, -2, 10, 1, p["gold"])
	r.call(-5, -14, 1, 13, p["accent_dark"])
	r.call(-1, -14, 2, 13, p["cloth_dark"])
	r.call(-5, -11, 10, 1, p["gold"])
	# Gold stars on the robe.
	r.call(-3, -9, 1, 1, p["gold"])
	r.call(-4, -5, 1, 1, p["gold"])
	r.call(2, -7, 1, 1, p["gold"])
	r.call(3, -12, 1, 1, p["gold"])
	# Wide sleeves with arcane cuffs.
	r.call(-7, -16, 2, 8, p["cloth"])
	r.call(5, -16, 2, 8, p["cloth"])
	r.call(-7, -10, 2, 2, p["accent"])
	r.call(5, -10, 2, 2, p["accent"])
	# Collar.
	r.call(-5, -17, 10, 2, p["accent_dark"])
	r.call(-5, -17, 10, 1, p["accent"])
	# Face in the shadow of the hat.
	r.call(-3, -22, 6, 5, p["skin"])
	r.call(-3, -22, 6, 1, p["cloth_dark"])
	r.call(1, -21, 1, 1, p["eye"])
	r.call(2, -20, 1, 1, p["skin_dark"])
	# Wide brim and pointed hat.
	r.call(-7, -24, 14, 2, p["accent_dark"])
	r.call(-7, -24, 14, 1, p["accent"])
	r.call(-4, -26, 8, 2, p["accent_dark"])
	r.call(-4, -25, 8, 1, p["gold"])
	r.call(-3, -28, 6, 2, p["accent"])
	r.call(-2, -30, 4, 2, p["accent"])
	r.call(-1, -31, 2, 1, p["accent_light"])
	r.call(-3, -28, 1, 2, p["accent_dark"])
	r.call(1, -28, 1, 1, p["gold"])
	# Staff with a flickering flame.
	r.call(8, -24, 1, 24, p["wood"])
	r.call(8, -24, 1, 1, p["wood_dark"])
	if not silhouette:
		var halo := Color(p["glow"])
		halo.a = 0.16 + pulse * 0.14
		r.call(6, -32, 5, 7, halo)
	r.call(7, -29, 3, 4, p["glow"])
	r.call(8, -28, 1, 2, p["glow_hi"])
	r.call(8, -30, 1, 1, p["glow"])


# ---------------------------------------------------------------------------
# Palettes
# ---------------------------------------------------------------------------

static func _palette(hero_id: String, silhouette: bool) -> Dictionary:
	var p := {
		"outline": Color("060b15"),
		"eye": Color("141c2c"),
		"skin": Color("e6b58a"),
		"skin_dark": Color("c48f66"),
		"gold": Color("e2b85b"),
		"leather": Color("7a5234"),
		"leather_hi": Color("9c6c46"),
		"leather_dark": Color("3b271d"),
		"wood": Color("8a5f3a"),
		"wood_dark": Color("4a3222"),
		"string": Color("e8dcc0"),
		"metal": Color("7a8ea8"),
		"metal_hi": Color("c2cfdd"),
		"metal_dark": Color("3d4e68"),
		"sword": Color("eef4fa"),
		"cloth": Color("e8dcc0"),
		"cloth_light": Color("f4ecd8"),
		"cloth_dark": Color("b9a988"),
		"accent": Color("e2b85b"),
		"accent_dark": Color("9a7a3e"),
		"accent_light": Color("f2dca8"),
		"glow": Color("ff9b3d"),
		"glow_hi": Color("fff1c2"),
	}
	match hero_id:
		"archer":
			p["accent"] = Color("6fae4b")
			p["accent_dark"] = Color("3d6a2f")
			p["accent_light"] = Color("a4d372")
			p["cloth"] = Color("4a5d38")
			p["cloth_dark"] = Color("2f3f26")
			p["leather"] = Color("6c4b30")
			p["leather_hi"] = Color("8a623e")
		"templar":
			p["accent"] = Color("d7b56d")
			p["accent_dark"] = Color("9a7a3e")
			p["accent_light"] = Color("f2dca8")
			p["cloth"] = Color("a12a38")
			p["cloth_light"] = Color("c8424f")
			p["cloth_dark"] = Color("6e1b28")
		"berserker":
			p["accent"] = Color("e2663a")
			p["accent_dark"] = Color("9c3f22")
			p["accent_light"] = Color("f59a6c")
			p["cloth"] = Color("6c4630")
			p["cloth_light"] = Color("8a5f42")
			p["cloth_dark"] = Color("3b271d")
		"healer":
			p["accent"] = Color("7fe0c4")
			p["accent_dark"] = Color("3f9e8a")
			p["accent_light"] = Color("c4f7e8")
			p["cloth"] = Color("e8dcc0")
			p["cloth_light"] = Color("f7f0e0")
			p["cloth_dark"] = Color("b9a988")
		"mage":
			p["accent"] = Color("6c8ef5")
			p["accent_dark"] = Color("3a54a8")
			p["accent_light"] = Color("a8bcff")
			p["cloth"] = Color("3a4a9e")
			p["cloth_light"] = Color("5668c4")
			p["cloth_dark"] = Color("232e66")
	if silhouette:
		var accent: Color = p["accent"]
		p["outline"] = Color("040912")
		p["eye"] = Color("040912")
		p["skin"] = Color("3d5480")
		p["skin_dark"] = Color("2c4068")
		p["gold"] = Color("b08644")
		p["leather"] = Color("32405f")
		p["leather_hi"] = Color("c98a4a")
		p["leather_dark"] = Color("1c2a45")
		p["wood"] = Color("5a4330")
		p["wood_dark"] = Color("35281f")
		p["string"] = Color("8fa0bd")
		p["metal"] = Color("3f5a86")
		p["metal_hi"] = Color("b6783f")
		p["metal_dark"] = Color("22375a")
		p["sword"] = Color("d29a55")
		p["cloth"] = Color("2a3f66")
		p["cloth_light"] = Color("c28a4a")
		p["cloth_dark"] = Color("192a47")
		p["accent"] = accent.lerp(Color("0c1627"), 0.45)
		p["accent_dark"] = accent.lerp(Color("0c1627"), 0.7)
		p["accent_light"] = accent.lerp(Color("e3a35c"), 0.35)
		p["glow"] = Color("c07a35")
		p["glow_hi"] = Color("efb265")
	return p
