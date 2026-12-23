extends SceneTree

## Headless Phase 8 tests: production art and animation pipeline.
## Run from the client folder:
##   godot --headless --path . -s ../tools/test_phase8.gd
##
## Checks the VFX sprite set and its manifest, the hero showcase animations and
## the full hero / bandit / boss / civilian animation sets, the Mission 1
## environment set, the VFX integration hooks (arena, mission world, MP FX),
## Godot import settings and the real character-select hover showcase.

const VfxKitScript := preload("res://src/core/vfx_kit.gd")
const HeroSpriteScript := preload("res://src/core/hero_sprite.gd")

const HERO_ORDER := ["archer", "templar", "berserker", "healer", "mage"]
const BANDITS := ["bandit_swordsman", "bandit_archer", "bandit_brute", "bandit_commander"]
const CIV_ROLES := ["woodcutter", "cook", "scout", "merchant"]
const HERO_REQUIRED := ["idle", "run", "jump", "fall", "land", "attack_primary", "attack_primary_up", "hurt", "knockdown", "downed", "revive", "heal", "victory", "block", "dash", "showcase"]
const BANDIT_REQUIRED := ["idle", "walk", "alert", "hurt", "die"]
const RUSK_REQUIRED := ["idle", "walk", "attack_cleave", "attack_slam", "attack_charge", "attack_rage", "attack_summon", "attack_throw", "attack_whirl", "hurt", "stagger", "die", "intro_emerge", "intro_taunt"]
const CIV_REQUIRED := ["tied_idle", "rope_hit", "rope_break", "rescue_stand", "freed_idle", "thank_you"]
const EXPECTED_VFX := [
	"arrow_player", "arrow_enemy", "knife_enemy", "fireball", "radiant_bolt", "ice_shard",
	"slash_sword", "slash_axe", "slash_bandit", "slash_boss", "slash_whirl",
	"impact_sword", "impact_block", "impact_arrow", "impact_arcane", "impact_ice",
	"explosion_small", "explosion", "ice_burst", "heal_ring", "shield_cast", "shield_pop", "shield_bubble", "rescue_burst",
	"boss_slam", "boss_charge_dust", "enrage_embers", "boss_enrage",
	"loot_glint", "pickup_potion", "pickup_buff", "pickup_mana", "pickup_future",
	"flame_campfire", "flame_brazier", "flame_torch", "flame_small",
]

var passed := 0
var failed := 0
var failures: Array = []
var section_name := ""

var heroes_data: Dictionary = {}
var enemies_data: Dictionary = {}


func _initialize() -> void:
	heroes_data = _read_json("res://data/heroes.json")
	enemies_data = _read_json("res://data/enemies.json")
	if heroes_data.is_empty() or enemies_data.is_empty():
		print("PHASE 8 TESTS: could not load data files")
		quit(1)
		return
	_run()


func _run() -> void:
	var sync_sections: Array = [
		["vfx_kit_assets", "_section_vfx_kit"],
		["vfx_pixels", "_section_vfx_pixels"],
		["hero_showcase", "_section_showcase"],
		["hero_sets", "_section_heroes"],
		["bandit_sets", "_section_bandits"],
		["boss_set", "_section_boss"],
		["civilian_sets", "_section_civilians"],
		["environment", "_section_environment"],
		["fx_integration", "_section_fx_integration"],
		["import_settings", "_section_imports"],
	]
	for entry in sync_sections:
		section_name = str(entry[0])
		var p0 := passed
		var f0 := failed
		call(str(entry[1]))
		print("  %-24s %3d passed, %d failed" % [section_name, passed - p0, failed - f0])
	for entry in [["selection_hover", "_section_hover"]]:
		section_name = str(entry[0])
		var p0b := passed
		var f0b := failed
		await call(str(entry[1]))
		print("  %-24s %3d passed, %d failed" % [section_name, passed - p0b, failed - f0b])
	print("")
	for line in failures:
		print("  FAILED: " + line)
	print("PHASE 8 TEST: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


# ---------------------------------------------------------------------------
# Harness
# ---------------------------------------------------------------------------
func _read_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	return parsed if parsed is Dictionary else {}


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		failures.append("[%s] %s" % [section_name, label])


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	if actual == expected:
		passed += 1
	else:
		failed += 1
		failures.append("[%s] %s (expected %s, got %s)" % [section_name, label, str(expected), str(actual)])


func _wait_frames(count: int) -> void:
	for i in count:
		await process_frame


func _frames_for(dir_path: String, id: String) -> SpriteFrames:
	var path := "%s/%s_frames.tres" % [dir_path, id]
	if not ResourceLoader.exists(path):
		return null
	return load(path) as SpriteFrames


## True when every frame of the animation keeps the given cell size.
func _anim_cell_ok(frames: SpriteFrames, anim: String, w: int, h: int) -> bool:
	var n := frames.get_frame_count(anim)
	if n <= 0:
		return false
	for i in n:
		var tex := frames.get_frame_texture(anim, i)
		if tex == null or int(tex.get_width()) != w or int(tex.get_height()) != h:
			return false
	return true


func _hero_def(id: String) -> Dictionary:
	for h in heroes_data.get("heroes", []):
		if h is Dictionary and str(h.get("id", "")) == id:
			return h
	return {}


func _enemy_def(id: String) -> Dictionary:
	for e in enemies_data.get("enemies", []):
		if e is Dictionary and str(e.get("id", "")) == id:
			return e
	return {}


# ---------------------------------------------------------------------------
# 1. VFX kit assets and manifest
# ---------------------------------------------------------------------------
func _section_vfx_kit() -> void:
	_check(FileAccess.file_exists("res://assets/sprites/vfx/vfx.json"), "vfx.json manifest exists")
	var names: Array = VfxKitScript.effect_names()
	_check(names.size() >= 30, "manifest lists at least 30 VFX effects (%d)" % names.size())
	for effect in EXPECTED_VFX:
		_check(VfxKitScript.has(effect), "VFX effect %s is in the manifest" % effect)
		var m: Dictionary = VfxKitScript.info(effect)
		_check(not m.is_empty(), "%s has manifest info" % effect)
		if m.is_empty():
			continue
		var tex: Texture2D = VfxKitScript.texture(effect)
		_check(tex != null, "%s texture loads" % effect)
		if tex == null:
			continue
		var cell: Array = m.get("cell", [0, 0])
		var frames := int(m.get("frames", 0))
		var dirs := int(m.get("dirs", 1))
		var fps := float(m.get("fps", 0.0))
		_check(frames >= 2, "%s has 2 or more frames (%d)" % [effect, frames])
		_check(fps >= 3.0 and fps <= 30.0, "%s fps in 3..30 (%.1f)" % [effect, fps])
		_eq(int(tex.get_width()), int(cell[0]) * frames * dirs, "%s strip width = cell x frames x dirs" % effect)
		_eq(int(tex.get_height()), int(cell[1]), "%s strip height = cell height" % effect)
		_check(VfxKitScript.length(effect) > 0.05, "%s length is positive" % effect)
		_check(int(cell[0]) <= 192 and int(cell[1]) <= 192, "%s cell within 192 px" % effect)
		_check(str(m.get("anchor", "")) in ["center", "feet"], "%s anchor is center or feet" % effect)
	# Direction order and lookup.
	_eq(VfxKitScript.dir_index(Vector2.RIGHT), 0, "dir_index right = E")
	_eq(VfxKitScript.dir_index(Vector2(1, 1)), 1, "dir_index down-right = SE")
	_eq(VfxKitScript.dir_index(Vector2.DOWN), 2, "dir_index down = S")
	_eq(VfxKitScript.dir_index(Vector2.LEFT), 4, "dir_index left = W")
	_eq(VfxKitScript.dir_index(Vector2.UP), 6, "dir_index up = N")
	for effect in ["arrow_player", "arrow_enemy", "knife_enemy", "fireball", "radiant_bolt", "ice_shard"]:
		_eq(int(VfxKitScript.info(effect).get("dirs", 0)), 8, "%s has 8 directions" % effect)
	for effect in ["slash_sword", "slash_axe", "slash_bandit", "slash_boss"]:
		_eq(int(VfxKitScript.info(effect).get("dirs", 0)), 2, "%s has right and left directions" % effect)
	_check(not VfxKitScript.has("no_such_effect"), "unknown effect is not in the manifest")
	_check(VfxKitScript.texture("no_such_effect") == null, "unknown effect has no texture")
	_eq(VfxKitScript.dir_index(Vector2.ZERO), 0, "zero direction falls back to E")


# ---------------------------------------------------------------------------
# 2. VFX pixel quality: hard pixels only, clean transparency, non-empty
# ---------------------------------------------------------------------------
func _section_vfx_pixels() -> void:
	var checked := 0
	var soft := 0
	var empty := 0
	var opaque_full := 0
	for effect in EXPECTED_VFX:
		var tex: Texture2D = VfxKitScript.texture(effect)
		if tex == null:
			continue
		checked += 1
		var img := tex.get_image()
		if img == null:
			continue
		var data := img.get_data()
		var bad_alpha := 0
		var opaque := 0
		for i in range(3, data.size(), 4):
			var a := data[i]
			if a != 0 and a != 255:
				bad_alpha += 1
			elif a == 255:
				opaque += 1
		if bad_alpha > 0:
			soft += 1
			failures.append("[%s] %s has %d partial-alpha pixels" % [section_name, effect, bad_alpha])
		if opaque == 0:
			empty += 1
		var total := img.get_width() * img.get_height()
		if float(opaque) / float(maxi(1, total)) > 0.85:
			opaque_full += 1
	_check(checked == EXPECTED_VFX.size(), "all %d expected VFX textures exist (%d)" % [EXPECTED_VFX.size(), checked])
	_eq(soft, 0, "no VFX frame has anti-aliased (partial alpha) pixels")
	_eq(empty, 0, "no VFX frame is empty")
	_eq(opaque_full, 0, "no VFX frame is an opaque block (transparency is kept)")
	# Cell edges stay transparent on centred radial effects (no clipped bleed).
	var clipped := 0
	for effect in ["fireball", "radiant_bolt", "heal_ring", "ice_burst", "explosion", "shield_bubble", "loot_glint"]:
		var img2: Image = VfxKitScript.texture(effect).get_image()
		var m: Dictionary = VfxKitScript.info(effect)
		var cw := int(m["cell"][0])
		var ch := int(m["cell"][1])
		var n := int(m["frames"])
		for f in n:
			var x0 := f * cw
			for y in ch:
				if img2.get_pixel(x0, y).a > 0.0 or img2.get_pixel(x0 + cw - 1, y).a > 0.0:
					clipped += 1
					break
			for x in cw:
				if img2.get_pixel(x0 + x, 0).a > 0.0 or img2.get_pixel(x0 + x, ch - 1).a > 0.0:
					clipped += 1
					break
	_eq(clipped, 0, "radial VFX frames keep a transparent 1 px border")


# ---------------------------------------------------------------------------
# 3. Hero showcase animations (signature loop for the selection screen)
# ---------------------------------------------------------------------------
func _section_showcase() -> void:
	for id in HERO_ORDER:
		var frames := _frames_for("res://assets/sprites/heroes/%s" % id, id)
		_check(frames != null, "%s frames load" % id)
		if frames == null:
			continue
		for side in ["right", "left"]:
			_check(frames.has_animation("showcase_" + side), "%s has showcase_%s" % [id, side])
		_check(_anim_cell_ok(frames, "showcase_right", 96, 96), "%s showcase_right frames are 96 x 96" % id)
		_check(_anim_cell_ok(frames, "showcase_left", 96, 96), "%s showcase_left frames are 96 x 96" % id)
		_check(frames.get_frame_count("showcase_right") >= 14, "%s showcase has 14+ frames (%d)" % [id, frames.get_frame_count("showcase_right")])
		_check(bool(frames.get_animation_loop("showcase_right")), "%s showcase loops" % id)
		var sprite: Node2D = HeroSpriteScript.new()
		_check(sprite.load_hero(id, 1.0), "%s HeroSprite loads" % id)
		var length := float(sprite.anim_length("showcase"))
		_check(length >= 1.5 and length <= 2.5, "%s showcase loop is 1.5-2.5 s (%.2f s)" % [id, length])
		var hero := _hero_def(id)
		var steps: Array = HeroSpriteScript.showcase_steps_for(hero, sprite)
		_eq(steps.size(), 1, "%s showcase uses the dedicated animation" % id)
		_eq(str(steps[0].get("anim", "")), "showcase", "%s showcase step anim" % id)
		_eq(str(steps[0].get("tag", "")), "ability", "%s showcase step drives the stage accent" % id)
		sprite.start_showcase(steps)
		_check(sprite.showcase_active, "%s showcase starts" % id)
		_eq(sprite.get_state()["anim"], "showcase", "%s is playing the showcase animation" % id)
		_eq(sprite.get_state()["animation"], "showcase_right", "%s shows the right-facing showcase strip" % id)
		sprite.free()
	# Each hero showcase must be distinct (no two heroes share the same frame pixels).
	var sigs := {}
	for id in HERO_ORDER:
		var frames2 := _frames_for("res://assets/sprites/heroes/%s" % id, id)
		if frames2 == null:
			continue
		var img := frames2.get_frame_texture("showcase_right", 0).get_image()
		sigs[img.get_data().hex_encode().sha256_text()] = id
	_eq(sigs.size(), HERO_ORDER.size(), "all five showcase animations are distinct")


# ---------------------------------------------------------------------------
# 4. Hero animation sets
# ---------------------------------------------------------------------------
func _section_heroes() -> void:
	for id in HERO_ORDER:
		var frames := _frames_for("res://assets/sprites/heroes/%s" % id, id)
		if frames == null:
			_check(false, "%s frames load" % id)
			continue
		var hero := _hero_def(id)
		var required := HERO_REQUIRED.duplicate()
		var ability_anim := ""
		for a in hero.get("abilities", []):
			if not (a is Dictionary):
				continue
			var slot := str(a.get("inputSlot", ""))
			var anim_name := str(a.get("animation", ""))
			if slot == "primary":
				if anim_name != "" and anim_name != "attack_primary" and not required.has(anim_name):
					required.append(anim_name)
			elif anim_name != "":
				ability_anim = anim_name
				required.append(anim_name)
		_check(ability_anim != "", "%s has a signature ability animation id" % id)
		for anim in required:
			for side in ["right", "left"]:
				_check(frames.has_animation(anim + "_" + side), "%s has %s_%s" % [id, anim, side])
			if frames.has_animation(anim + "_right"):
				_check(_anim_cell_ok(frames, anim + "_right", 96, 96), "%s %s_right frames are 96 x 96" % [id, anim])
		_check(frames.get_frame_count("idle_right") >= 4, "%s idle has 4+ frames" % id)
		_check(frames.get_frame_count("run_right") >= 8, "%s run has 8+ frames" % id)
		_check(frames.get_frame_count("attack_primary_right") >= 5, "%s primary attack has 5+ frames" % id)
		_check(frames.get_frame_count("hurt_right") >= 2, "%s damage reaction has 2+ frames" % id)
		_check(frames.get_frame_count("downed_right") >= 2, "%s death/downed has 2+ frames" % id)
		_check(frames.get_frame_count("victory_right") >= 3, "%s victory has 3+ frames" % id)
		_check(bool(frames.get_animation_loop("idle_right")), "%s idle loops" % id)
		_check(bool(frames.get_animation_loop("run_right")), "%s run loops" % id)
		_check(not bool(frames.get_animation_loop("attack_primary_right")), "%s primary attack is one-shot" % id)
	_check(_hero_def("archer").get("showcaseAnimation", "") == "showcase", "heroes.json asks for the showcase animation")
	# Archer keeps its aim strips (24 world directions).
	var archer := _frames_for("res://assets/sprites/heroes/archer", "archer")
	_check(archer != null and archer.has_animation("aim_attack_primary_right"), "archer keeps the aim strips")


# ---------------------------------------------------------------------------
# 5. Bandit animation sets
# ---------------------------------------------------------------------------
func _section_bandits() -> void:
	for id in BANDITS:
		var frames := _frames_for("res://assets/sprites/enemies/%s" % id, id)
		_check(frames != null, "%s frames load" % id)
		if frames == null:
			continue
		var e := _enemy_def(id)
		var spr: Dictionary = e.get("sprite", {})
		var cw := int(spr.get("cellWidth", 96))
		var ch := int(spr.get("cellHeight", 96))
		var required := BANDIT_REQUIRED.duplicate()
		for atk in e.get("attacks", []):
			if atk is Dictionary and str(atk.get("animation", "")) != "":
				required.append(str(atk["animation"]))
		for beh in e.get("behaviors", []):
			if beh is Dictionary and beh.has("animation") and str(beh.get("animation", "")) != "":
				required.append(str(beh["animation"]))
		for anim in required:
			for side in ["right", "left"]:
				_check(frames.has_animation(anim + "_" + side), "%s has %s_%s" % [id, anim, side])
			if frames.has_animation(anim + "_right"):
				_check(_anim_cell_ok(frames, anim + "_right", cw, ch), "%s %s frames are %d x %d" % [id, anim, cw, ch])
		_check(frames.get_frame_count("walk_right") >= 6, "%s walk has 6+ frames" % id)
		_check(frames.get_frame_count("alert_right") >= 2, "%s alert has 2+ frames" % id)
		_check(frames.get_frame_count("die_right") >= 4, "%s die has 4+ frames" % id)
	var archer := _frames_for("res://assets/sprites/enemies/bandit_archer", "bandit_archer")
	_check(archer != null and archer.has_animation("retreat_right"), "bandit archer has a retreat pose")
	var cmdr := _frames_for("res://assets/sprites/enemies/bandit_commander", "bandit_commander")
	_check(cmdr != null and cmdr.has_animation("behavior_rally_right"), "bandit commander has behavior_rally")


# ---------------------------------------------------------------------------
# 6. Rusk, the Bandit Captain (boss)
# ---------------------------------------------------------------------------
func _section_boss() -> void:
	var rusk := _frames_for("res://assets/sprites/enemies/rusk", "rusk")
	_check(rusk != null, "rusk frames load")
	if rusk == null:
		return
	var e := _enemy_def("rusk")
	var spr: Dictionary = e.get("sprite", {})
	_eq(int(spr.get("cellWidth", 0)), 224, "rusk data cell width 224")
	_eq(int(spr.get("cellHeight", 0)), 192, "rusk data cell height 192")
	for anim in RUSK_REQUIRED:
		for side in ["right", "left"]:
			_check(rusk.has_animation(anim + "_" + side), "rusk has %s_%s" % [anim, side])
		if rusk.has_animation(anim + "_right"):
			_check(_anim_cell_ok(rusk, anim + "_right", 224, 192), "rusk %s frames are 224 x 192" % anim)
	for atk in e.get("attacks", []):
		if atk is Dictionary:
			var anim_name := str(atk.get("animation", ""))
			_check(rusk.has_animation(anim_name + "_right"), "rusk attack animation %s exists for %s" % [anim_name, atk.get("id", "")])
	_check(rusk.get_frame_count("intro_emerge_right") >= 4, "rusk throne intro emerge has 4+ frames")
	_check(rusk.get_frame_count("intro_taunt_right") >= 4, "rusk throne intro taunt has 4+ frames")
	_check(rusk.get_frame_count("attack_whirl_right") >= 4, "rusk whirlwind has 4+ frames")
	# Boss scale: clearly larger than every regular bandit cell and than the 84 px brute.
	var brute := _frames_for("res://assets/sprites/enemies/bandit_brute", "bandit_brute")
	var brute_w := int(brute.get_frame_texture("idle_right", 0).get_width()) if brute != null else 0
	var rusk_w := int(rusk.get_frame_texture("idle_right", 0).get_width())
	_check(rusk_w >= int(brute_w * 1.5), "rusk cell is at least 1.5x the brute cell width (%d vs %d)" % [rusk_w, brute_w])
	_check(int(spr.get("visualHeight", 0)) >= 2 * int(_enemy_def("bandit_swordsman").get("sprite", {}).get("visualHeight", 64)), "rusk visible height is 2x a regular bandit")


# ---------------------------------------------------------------------------
# 7. Civilian sets
# ---------------------------------------------------------------------------
func _section_civilians() -> void:
	for role in CIV_ROLES:
		var id: String = "civilian_" + str(role)
		var frames := _frames_for("res://assets/sprites/civilians/%s" % id, id)
		_check(frames != null, "%s frames load" % id)
		if frames == null:
			continue
		for anim in CIV_REQUIRED:
			for side in ["right", "left"]:
				_check(frames.has_animation(anim + "_" + side), "%s has %s_%s" % [id, anim, side])
			if frames.has_animation(anim + "_right"):
				_check(_anim_cell_ok(frames, anim + "_right", 96, 96), "%s %s frames are 96 x 96" % [id, anim])
		_check(bool(frames.get_animation_loop("tied_idle_right")), "%s captured idle loops" % id)
		_check(bool(frames.get_animation_loop("freed_idle_right")), "%s freed idle loops" % id)
		_check(not bool(frames.get_animation_loop("rope_break_right")), "%s rope break is one-shot" % id)
		_check(not bool(frames.get_animation_loop("thank_you_right")), "%s reward animation is one-shot" % id)


# ---------------------------------------------------------------------------
# 8. Mission 1 environment set
# ---------------------------------------------------------------------------
func _section_environment() -> void:
	var dir := "res://assets/sprites/world/m1/"
	var scene := _read_json(dir + "m1_scene.json")
	_check(not scene.is_empty(), "m1_scene.json loads")
	var tiles := {"sky": 640, "far": 1024, "mid": 1024, "fg": 640}
	for layer in tiles:
		var path: String = dir + "m1_" + str(layer) + ".png"
		_check(ResourceLoader.exists(path), "parallax layer %s exists" % layer)
		var tex := load(path) as Texture2D
		if tex != null:
			_eq(int(tex.get_width()), int(tiles[layer]), "parallax layer %s tile width" % layer)
			_eq(int(tex.get_height()), 360, "parallax layer %s tile height 360" % layer)
	var parallax: Dictionary = scene.get("parallax", {})
	for layer in ["sky", "far", "mid", "fg"]:
		_check(parallax.has(layer), "parallax factor for %s" % layer)
	_check(float(parallax.get("sky", 1.0)) < 0.1 and float(parallax.get("fg", 0.0)) > 1.0, "parallax depth order sky < ... < foreground")
	var sections: Array = scene.get("sections", [])
	_eq(sections.size(), 12, "12 Mission 1 section backdrops")
	var expect_x := 0.0
	for i in sections.size():
		var s: Dictionary = sections[i]
		_check(str(s.get("texture", "")).begins_with("res://assets/sprites/world/m1/"), "section %d texture path is a Mission 1 asset" % i)
		_check(ResourceLoader.exists(str(s.get("texture", ""))), "section %d texture %s exists" % [i, str(s.get("texture", "")).get_file()])
		var tex2 := load(str(s.get("texture", ""))) as Texture2D if ResourceLoader.exists(str(s.get("texture", ""))) else null
		var w := float(int(s.get("x1", 0)) - int(s.get("x0", 0)))
		if tex2 != null:
			_eq(float(tex2.get_width()), w, "section %d backdrop width matches its layout width" % i)
			_eq(int(tex2.get_height()), 360, "section %d backdrop height 360" % i)
		_check(absf(float(s.get("x0", -1)) - expect_x) < 0.5, "section %d starts where section %d ends" % [i, i - 1])
		expect_x = float(s.get("x1", expect_x))
	_check(expect_x >= 14700.0, "section backdrops cover the full Mission 1 length (%.0f px)" % expect_x)
	# Fires (campfires, braziers, torches, lanterns) map to production flame sprites.
	var fires: Array = scene.get("fires", [])
	_check(fires.size() >= 15, "scene lists its fire lights (%d)" % fires.size())
	var mw: Variant = load("res://src/mission/mission_world.gd")
	var flame_kinds := {}
	for f in fires:
		if f is Dictionary:
			flame_kinds[str(f.get("kind", ""))] = true
	for kind in flame_kinds.keys():
		var sprite := str(mw.flame_sprite_for(kind))
		_check(VfxKitScript.has(sprite), "fire kind %s maps to a production flame sprite (%s)" % [kind, sprite])
	# Theme coverage: the 12 sections include forest, camp, bridge, ruins, keep and boss hall.
	var kinds := {}
	for s in sections:
		kinds[str(s.get("kind", ""))] = true
	for want in ["intro", "combat", "explore", "rescue", "elite_combat", "traversal", "boss"]:
		_check(kinds.has(want), "mission layout includes %s sections" % want)


# ---------------------------------------------------------------------------
# 9. VFX integration hooks (arena, mission world, multiplayer FX)
# ---------------------------------------------------------------------------
func _section_fx_integration() -> void:
	var fx_script: Variant = load("res://src/arena/arena_fx.gd")
	var mw: Variant = load("res://src/mission/mission_world.gd")
	var mp: Variant = load("res://src/mission/mp_fx.gd")
	# Slash sprite selection.
	_eq(str(fx_script.slash_sprite_for("sword_slash", Color.WHITE, 110.0, 60.0)), "slash_sword", "sword slash -> slash_sword")
	_eq(str(fx_script.slash_sprite_for("axe_slash", Color("ff9b3d"), 110.0, 60.0)), "slash_axe", "axe slash -> slash_axe")
	_eq(str(fx_script.slash_sprite_for("enemy_slash", Color("c9836c"), 90.0, 52.0)), "slash_bandit", "bandit slash -> slash_bandit")
	_eq(str(fx_script.slash_sprite_for("boss_cleave", Color("ffd0a0"), 120.0, 130.0)), "slash_boss", "boss cleave -> slash_boss")
	_eq(str(fx_script.slash_sprite_for("boss_whirlwind", Color("ff8a4a"), 360.0, 120.0)), "slash_whirl", "boss whirlwind -> slash_whirl")
	_eq(str(fx_script.slash_sprite_for("", Color("ff9b3d"), 100.0, 60.0)), "slash_axe", "orange colour falls back to slash_axe")
	_eq(str(fx_script.slash_sprite_for("", Color("c9836c"), 90.0, 52.0)), "slash_bandit", "dull red-grey colour falls back to slash_bandit")
	_eq(str(fx_script.slash_sprite_for("", Color("e6edf5"), 100.0, 60.0)), "slash_sword", "steel colour falls back to slash_sword")
	_eq(str(fx_script.slash_sprite_for("", Color("ff8a4a"), 360.0, 100.0)), "slash_whirl", "full-circle arc falls back to slash_whirl")
	# Pulse sprite families (healing, ice, explosions, shield cast).
	_eq(str(fx_script.pulse_sprite_for("heal")), "heal_ring", "heal pulse -> heal_ring")
	_eq(str(fx_script.pulse_sprite_for("freeze")), "ice_burst", "freeze pulse -> ice_burst")
	_eq(str(fx_script.pulse_sprite_for("splash")), "explosion_small", "splash pulse -> explosion_small")
	_eq(str(fx_script.pulse_sprite_for("damage")), "explosion", "damage pulse -> explosion")
	_eq(str(fx_script.pulse_sprite_for("shield")), "shield_cast", "shield pulse -> shield_cast")
	_eq(str(fx_script.pulse_sprite_for("rally")), "", "rally keeps its procedural ring")
	for name in ["heal_ring", "ice_burst", "explosion_small", "explosion", "shield_cast"]:
		_check(VfxKitScript.has(name), "pulse sprite %s exists" % name)
	# Projectile sprites: arena and multiplayer maps.
	_eq(str(mp.projectile_sprite_for("arrow_shot", "hero")), "arrow_player", "MP hero arrow -> arrow_player")
	_eq(str(mp.projectile_sprite_for("arrow_shot", "enemy")), "arrow_enemy", "MP enemy arrow -> arrow_enemy")
	_eq(str(mp.projectile_sprite_for("enemy_arrow", "enemy")), "arrow_enemy", "MP enemy_arrow -> arrow_enemy")
	_eq(str(mp.projectile_sprite_for("enemy_knife", "enemy")), "knife_enemy", "MP enemy_knife -> knife_enemy")
	_eq(str(mp.projectile_sprite_for("fireball", "hero")), "fireball", "MP fireball -> fireball")
	_eq(str(mp.projectile_sprite_for("radiant_bolt", "hero")), "radiant_bolt", "MP radiant_bolt -> radiant_bolt")
	_eq(str(mp.projectile_sprite_for("ice", "hero")), "ice_shard", "MP ice -> ice_shard")
	_eq(str(mp.projectile_sprite_for("", "enemy")), "", "MP unknown projectile keeps its procedural trail")
	# Mission world: pickups and fire sprites.
	_eq(str(mw.pickup_sprite_for("potion")), "pickup_potion", "potion pickup sprite")
	_eq(str(mw.pickup_sprite_for("mana")), "pickup_mana", "mana pickup sprite")
	_eq(str(mw.pickup_sprite_for("future")), "pickup_future", "future reward pickup sprite")
	_eq(str(mw.pickup_sprite_for("buff")), "pickup_buff", "buff pickup sprite")
	for name in ["pickup_potion", "pickup_mana", "pickup_future", "pickup_buff", "flame_campfire", "flame_brazier", "flame_torch", "flame_small"]:
		_check(VfxKitScript.has(name), "mission sprite %s exists" % name)
	# Arena FX events spawn the production sprite effects and they expire.
	var fx: Node2D = fx_script.new()
	fx.arena = Node.new()
	fx.on_event({"type": "damage", "position": Vector2(100, 100), "amount": 12, "hp_damage": 12.0, "damage_type": "physical", "absorbed": 0.0})
	_check(_fx_has(fx, "impact_sword"), "physical hit spawns impact_sword")
	fx.fx_sprites.clear()
	fx.on_event({"type": "damage", "position": Vector2(100, 100), "amount": 5, "hp_damage": 0.0, "damage_type": "physical", "absorbed": 5.0})
	_check(_fx_has(fx, "impact_block"), "blocked hit spawns impact_block")
	fx.fx_sprites.clear()
	fx.on_event({"type": "damage", "position": Vector2(100, 100), "amount": 9, "hp_damage": 9.0, "damage_type": "magic", "absorbed": 0.0})
	_check(_fx_has(fx, "impact_arcane"), "magic hit spawns impact_arcane")
	fx.fx_sprites.clear()
	fx.on_event({"type": "projectile_hit", "position": Vector2(120, 90), "damage": {"damage_type": "physical"}, "splash": true})
	_check(_fx_has(fx, "impact_arrow"), "projectile hit spawns impact_arrow")
	var has_splash := false
	for p in fx.pulses:
		if str(p.get("kind", "")) == "splash":
			has_splash = true
	_check(has_splash, "splash hit keeps the splash pulse (explosion_small)")
	fx.fx_sprites.clear()
	fx.on_event({"type": "shield_broken", "position": Vector2(100, 100)})
	_check(_fx_has(fx, "shield_pop"), "shield break spawns shield_pop")
	fx.fx_sprites.clear()
	fx.on_event({"type": "buff_applied", "position": Vector2(100, 100), "name": "Battle Fury", "color": "#ff9b3d"})
	_check(_fx_has(fx, "loot_glint"), "buff pickup spawns loot_glint")
	fx.fx_sprites.clear()
	fx.on_event({"type": "rope_broken", "position": Vector2(200, 300)})
	_check(_fx_has(fx, "rescue_burst"), "rope break spawns rescue_burst")
	fx.fx_sprites.clear()
	fx.on_event({"type": "reward_granted", "position": Vector2(200, 300), "reward": {"name": "Health Potion", "color": "#e05a5a"}})
	_check(_fx_has(fx, "loot_glint"), "civilian reward spawns loot_glint")
	_check(fx.fx_sprites.size() > 0, "sprite effects are queued")
	fx._update_effects(2.0)
	_eq(fx.fx_sprites.size(), 0, "one-shot sprite effects expire")
	fx.clear()
	_check(fx.fx_sprites.is_empty() and fx.pulses.is_empty(), "clear removes sprite effects")
	var stub: Node = fx.arena
	fx.arena = null
	stub.free()
	fx.free()


func _fx_has(fx: Node, name: String) -> bool:
	for e in fx.fx_sprites:
		if str(e.get("name", "")) == name:
			return true
	return false


# ---------------------------------------------------------------------------
# 10. Godot import settings for every sprite asset
# ---------------------------------------------------------------------------
func _section_imports() -> void:
	var project := FileAccess.get_file_as_string("res://project.godot")
	_check(project.contains("textures/canvas_textures/default_texture_filter=0"), "project default texture filter is nearest (0)")
	_check(project.contains("renderer/rendering_method=\"gl_compatibility\"") or project.contains("gl_compatibility"), "project uses the compatibility renderer")
	var counts := {"imports": 0, "lossless": 0, "no_mipmaps": 0, "no_premultiply": 0, "no_vram": 0, "sources": 0}
	for dir_path in ["res://assets/sprites/heroes", "res://assets/sprites/enemies", "res://assets/sprites/civilians", "res://assets/sprites/world", "res://assets/sprites/vfx", "res://assets/sprites/ui"]:
		_scan_imports(dir_path, counts, 0)
	_check(counts["imports"] >= 150, "sprite import files found (%d)" % counts["imports"])
	_eq(counts["lossless"], counts["imports"], "every sprite texture imports lossless (compress/mode=0)")
	_eq(counts["no_mipmaps"], counts["imports"], "every sprite texture has mipmaps off")
	_eq(counts["no_premultiply"], counts["imports"], "every sprite texture keeps premultiply alpha off")
	_eq(counts["no_vram"], counts["imports"], "every sprite texture avoids VRAM compression")
	# Every PNG has an import file and every frame strip referenced exists.
	var missing := 0
	for d in ["res://assets/sprites/vfx"]:
		var da := DirAccess.open(d)
		if da == null:
			continue
		for f in da.get_files():
			if f.ends_with(".png") and not FileAccess.file_exists(d + "/" + f + ".import"):
				missing += 1
	_eq(missing, 0, "every VFX PNG has a .import file")


func _scan_imports(dir_path: String, counts: Dictionary, depth: int) -> void:
	if depth > 4:
		return
	var da := DirAccess.open(dir_path)
	if da == null:
		return
	da.list_dir_begin()
	var name := da.get_next()
	while name != "":
		if da.current_is_dir():
			if not name.begins_with("."):
				_scan_imports(dir_path + "/" + name, counts, depth + 1)
		elif name.ends_with(".png.import"):
			counts["imports"] = int(counts["imports"]) + 1
			var txt := FileAccess.get_file_as_string(dir_path + "/" + name)
			if txt.contains("compress/mode=0"):
				counts["lossless"] = int(counts["lossless"]) + 1
			if txt.contains("mipmaps/generate=false"):
				counts["no_mipmaps"] = int(counts["no_mipmaps"]) + 1
			if txt.contains("process/premult_alpha=false"):
				counts["no_premultiply"] = int(counts["no_premultiply"]) + 1
			if txt.contains("\"vram_texture\": false"):
				counts["no_vram"] = int(counts["no_vram"]) + 1
			if FileAccess.file_exists(dir_path + "/" + name.trim_suffix(".import")):
				counts["sources"] = int(counts["sources"]) + 1
		name = da.get_next()
	da.list_dir_end()


# ---------------------------------------------------------------------------
# 11. Character selection: hover plays each hero's showcase animation
# ---------------------------------------------------------------------------
func _section_hover() -> void:
	var cs: Variant = load("res://src/ui/character_select.gd").new()
	cs.setup({"mode": "solo"})
	root.add_child(cs)
	await _wait_frames(4)
	var dbg: Dictionary = cs.get_debug_state()
	var st: Dictionary = dbg.get("stage", {}).get("sprite", {})
	_eq(str(st.get("anim", "")), "showcase", "stage plays the showcase animation at start")
	_eq(str(st.get("animation", "")), "showcase_right", "stage shows the showcase strip")
	_check(bool(st.get("showcase", false)), "stage showcase flag is active")
	_check(float(st.get("frame", -1.0)) >= 0.0, "stage showcase frame is valid")
	for i in HERO_ORDER.size():
		cs._on_card_hovered(i)
		await _wait_frames(3)
		dbg = cs.get_debug_state()
		var s: Dictionary = dbg.get("stage", {}).get("sprite", {})
		_eq(str(s.get("heroId", "")), HERO_ORDER[i], "hovering card %d previews %s" % [i, HERO_ORDER[i]])
		_eq(str(s.get("anim", "")), "showcase", "%s showcase plays on the stage on hover" % HERO_ORDER[i])
		_check(bool(s.get("showcase", false)), "%s stage showcase is active on hover" % HERO_ORDER[i])
		_eq(str(s.get("showcaseTag", "")), "ability", "%s showcase carries the accent tag" % HERO_ORDER[i])
		var cards: Array = dbg.get("cardStates", [])
		_eq(str(cards[i].get("sprite", {}).get("anim", "")), "showcase", "hovered %s card plays its showcase" % HERO_ORDER[i])
	# The showcase frames advance over time (the preview is animated, not static).
	cs._on_card_hovered(0)
	await _wait_frames(2)
	var f_a := float(cs.get_debug_state().get("stage", {}).get("sprite", {}).get("frame", -1.0))
	var moved := false
	for k in 40:
		await process_frame
		var f_b := float(cs.get_debug_state().get("stage", {}).get("sprite", {}).get("frame", -1.0))
		if not is_equal_approx(f_a, f_b):
			moved = true
			break
	_check(moved, "archer showcase frame advances over time")
	# Leaving the card list to select still works (selection unchanged by Phase 8).
	cs._on_card_chosen(1)
	await _wait_frames(2)
	dbg = cs.get_debug_state()
	_eq(str(dbg.get("selectedId", "")), "templar", "click still selects a hero")
	_check(bool(dbg.get("startEnabled", false)), "START still enables after selection")
	cs.queue_free()
	await _wait_frames(2)
