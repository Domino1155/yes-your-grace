extends Node2D

## Phase 5 - online mission stage renderer.
## Draws the forest-road environment (procedural pixel art) and world-space
## overlays driven by the latest server snapshot: loot containers, pickups,
## civilian rope bars / rescue indicators, enemy HP bars + attack telegraphs,
## player name tags, downed indicators and revive / interact progress bars.
## Actor sprites (heroes, enemies, civilians) are separate nodes managed by
## mp_mission.gd; this node only draws behind/above them.

const TerrainView := preload("res://src/mission/terrain_view.gd")
const ActorScale := preload("res://src/core/actor_scale.gd")
const MpBackdrop := preload("res://src/mission/mp_backdrop.gd")

var arena: Node = null
var terrain = null
# Layout copied from the mission (arena.width / arena.ground_y) when it starts.
var width := 2600.0
var ground_y := 320.0
## World rectangle visible through the camera this frame (set in _draw). Only
## the forest, props and world-space overlays inside it are drawn: the stage
## is 2600 px wide, about four screens.
var _view := Rect2(0.0, 0.0, 640.0, 360.0)
## Cached static backdrop strips, keyed by strip index (see _draw_backdrop).
var _soups := {}


func _ready() -> void:
	z_index = -10
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _view_rect() -> Rect2:
	var cam: Camera2D = null
	if arena != null:
		cam = arena.get("camera") as Camera2D
	if cam == null or not is_instance_valid(cam):
		return Rect2(0.0, 0.0, 640.0, 360.0)
	var center: Vector2 = cam.get_screen_center_position()
	var zoom: Vector2 = cam.zoom
	var half := Vector2(320.0 / maxf(0.01, zoom.x), 180.0 / maxf(0.01, zoom.y))
	return Rect2(center - half, half * 2.0).grow(24.0)


func _in_view(x: float, margin: float = 0.0) -> bool:
	return x >= _view.position.x - margin and x <= _view.end.x + margin


func _draw() -> void:
	if arena == null:
		return
	var w: float = float(arena.width)
	var gy: float = float(arena.ground_y)
	_view = _view_rect()
	_draw_backdrop()
	TerrainView.draw_all(self, terrain, gy, float(arena.clock), _view)
	_draw_containers()
	_draw_pickups()
	_draw_civilians()
	_draw_actor_overlays()
	_draw_local_prompts()


# ---------------------------------------------------------------------------
# Environment
# ---------------------------------------------------------------------------

## Draws the static forest backdrop for the strips near the camera. Each 512 px
## strip is one triangle array (one draw call), built once by MpBackdrop and
## kept here. Compared with the old per-frame backdrop drawing this removes
## about 80 draw calls per frame at 640 x 360.
func _draw_backdrop() -> void:
	var first := int(floorf(_view.position.x / MpBackdrop.STRIP_W))
	var last := int(floorf((_view.end.x - 0.001) / MpBackdrop.STRIP_W))
	var item := get_canvas_item()
	for idx in range(first, last + 1):
		if idx < 0 or float(idx) * MpBackdrop.STRIP_W >= width:
			continue
		var soup: Dictionary = _soups.get(idx, {})
		if soup.is_empty():
			soup = MpBackdrop.new().build(float(idx) * MpBackdrop.STRIP_W, float(idx + 1) * MpBackdrop.STRIP_W, width, ground_y)
			_soups[idx] = soup
		var indices: PackedInt32Array = soup["indices"]
		if not indices.is_empty():
			RenderingServer.canvas_item_add_triangle_array(item, indices, soup["points"], soup["colors"])


## Drops the cached backdrop strips (call when the stage width or terrain changes).
func reset_backdrop() -> void:
	_soups.clear()
	queue_redraw()



# ---------------------------------------------------------------------------
# World objects
# ---------------------------------------------------------------------------

func _draw_containers() -> void:
	var ground_y: float = float(arena.ground_y)
	for ct in arena.containers:
		if not ct is Dictionary:
			continue
		var c: Dictionary = ct
		var x := float(c.get("x", 0.0))
		if not _in_view(x, 60.0):
			continue
		var alive := bool(c.get("alive", true))
		var ctype := str(c.get("containerId", "container"))
		var w := float(c.get("width", 32.0))
		var h := float(c.get("height", 32.0))
		var top := ground_y - h
		if alive:
			if ctype == "barrel":
				draw_rect(Rect2(x - w * 0.5, top, w, h), Color("5a3d24"))
				draw_rect(Rect2(x - w * 0.5, top, w, 3), Color("8a6238"))
				draw_rect(Rect2(x - w * 0.5, top + h * 0.3, w, 3), Color("2e1f12"))
				draw_rect(Rect2(x - w * 0.5, top + h * 0.7, w, 3), Color("2e1f12"))
				draw_rect(Rect2(x - w * 0.5, top, 2, h), Color("7a5630"))
			elif ctype == "supply_box":
				draw_rect(Rect2(x - w * 0.5, top, w, h), Color("2f4a3a"))
				draw_rect(Rect2(x - w * 0.5, top, w, 3), Color("557a62"))
				draw_rect(Rect2(x - w * 0.5, top + h * 0.45, w, 3), Color("c9a54a"))
				draw_rect(Rect2(x - 3, top + h * 0.35, 6, 11), Color("e2c25b"))
			else:
				draw_rect(Rect2(x - w * 0.5, top, w, h), Color("6b4a2c"))
				draw_rect(Rect2(x - w * 0.5, top, w, 3), Color("9a7248"))
				draw_rect(Rect2(x - w * 0.5, top + h * 0.5, w, 2), Color("3a2616"))
				draw_rect(Rect2(x - 2, top, 4, h), Color("4a301c"))
			# Prompt marker.
			var local_dist := 9999.0
			if arena.local_pos_valid:
				local_dist = absf(float(arena.local_render.x) - x)
			if local_dist <= 110.0:
				var method := str(c.get("openMethod", "attack"))
				var label := "ATTACK TO OPEN" if method == "attack" else "HOLD INTERACT TO OPEN"
				UiKit.draw_text_centered(self, label, x, top - 18.0, 8, UiKit.COLOR_GOLD_LIGHT, true, true, 0, Color(0.02, 0.04, 0.07, 0.9))
			var hold := float(c.get("holdProgress", 0.0))
			if hold > 0.01:
				var dur := maxf(0.1, float(c.get("interactHoldSeconds", 0.6)))
				_draw_progress_bar(Vector2(x, top - 10.0), 44.0, clampf(hold / dur, 0.0, 1.0), Color("ffd76a"))
		else:
			# Opened container: draw the broken remains.
			draw_rect(Rect2(x - w * 0.5, ground_y - 10.0, w, 10.0), Color("2a1d14"))
			draw_rect(Rect2(x - w * 0.5 + 3.0, ground_y - 18.0, w * 0.4, 5.0), Color("4a3624"))


func _draw_pickups() -> void:
	for pk in arena.pickups:
		if not pk is Dictionary:
			continue
		var p: Dictionary = pk
		var id := str(p.get("id", ""))
		var x := float(p.get("x", 0.0))
		if not _in_view(x, 70.0):
			continue
		var y := float(p.get("y", 0.0))
		var ttl := float(p.get("ttl", 30.0))
		var birth: float = float(arena.pickup_birth.get(id, arena.clock))
		var bob := sin((arena.clock - birth) * 4.0) * 3.0
		var blink := 1.0
		if ttl < 5.0:
			blink = 0.45 + 0.55 * absf(sin(arena.clock * 12.0))
		var col := Color(str(p.get("color", "#ffffff")))
		col.a = blink
		var at := Vector2(x, y - 18.0 + bob)
		draw_circle(at, 12.0, Color(col.r, col.g, col.b, 0.16 * blink))
		UiKit.draw_pixel_diamond(self, at, col, 5)
		UiKit.draw_pixel_diamond(self, at, Color(1, 1, 1, 0.75 * blink), 2)
		UiKit.draw_text_centered(self, str(p.get("name", "")).to_upper(), x, y - 46.0 + bob, 8, Color(col.r, col.g, col.b, blink), true, true, 0, Color(0.02, 0.04, 0.07, 0.9))


func _draw_civilians() -> void:
	var ground_y: float = float(arena.ground_y)
	for id in arena.civilians:
		var view: Dictionary = arena.civilians[id]
		var pos: Vector2 = view.get("render_pos", Vector2(float(view.get("x", 0.0)), ground_y))
		if not _in_view(pos.x, 90.0):
			continue
		var state := str(view.get("state", ""))
		var role_name := str(view.get("name", "CIVILIAN")).to_upper()
		var feet := Vector2(pos.x, pos.y)
		var top_y := feet.y - ActorScale.CIVILIAN_VISUAL_HEIGHT - 12.0
		# Rope HP bar while the civilian is still tied up (rope alive).
		var rope_max := float(view.get("ropeMax", 0.0))
		var rope_hp := float(view.get("ropeHp", 0.0))
		if rope_max > 0.0 and rope_hp > 0.0 and state != "rescued":
			var ratio := clampf(rope_hp / rope_max, 0.0, 1.0)
			_draw_progress_bar(Vector2(feet.x, top_y), 52.0, ratio, Color("ffb347"), Color("ffd27a"))
			UiKit.draw_text_centered(self, "ROPE", feet.x, top_y - 12.0, 8, Color("ffd27a"), true, true, 0, Color(0.02, 0.04, 0.07, 0.9))
		# State text + indicator.
		var label := ""
		var lcol := UiKit.COLOR_CREAM
		match state:
			"tied":
				label = role_name
				lcol = Color("ffb347")
			"freed", "freed_waiting":
				label = role_name + " - WAITING"
				lcol = Color("9fe2ff")
			"claimed":
				label = "RESCUING..."
				lcol = Color("9fe2ff")
			"rescued":
				var reward: Variant = view.get("reward", null)
				label = role_name + " - RESCUED"
				lcol = Color("8de08a")
				if reward is Dictionary and str((reward as Dictionary).get("name", "")) != "":
					label += " (+%s)" % str((reward as Dictionary).get("name", "")).to_upper()
			_:
				label = role_name
		var near: bool = bool(arena.local_pos_valid) and absf(float(arena.local_render.x) - feet.x) <= 120.0
		UiKit.draw_text_centered(self, label, feet.x, top_y - (26.0 if rope_max > 0.0 and rope_hp > 0.0 and state != "rescued" else 12.0), 8, lcol, true, true, 0, Color(0.02, 0.04, 0.07, 0.9))
		if bool(view.get("indicator", false)) and state != "rescued":
			var bob := absf(sin(arena.clock * 5.0)) * 5.0
			UiKit.draw_pixel_diamond(self, Vector2(feet.x, top_y - 42.0 - bob), Color("ffe066"), 5)
			if near:
				UiKit.draw_text_centered(self, "PRESS INTERACT TO FREE", feet.x, top_y - 62.0 - bob, 8, Color("ffe066"), true, true, 0, Color(0.02, 0.04, 0.07, 0.9))


## Enemy and player overlays in three passes: arcs (attack telegraphs, buff
## auras, team rings, shield pools), then rects (health bars, status pips,
## downed cross, revive bars), then text (names and revive labels). The old
## per-actor order mixed arc, rect and text commands, so every actor broke the
## canvas batch about three times; the passes keep one command type together
## (2026-12-24 frame-rate pass). Shapes, positions and colours are unchanged.
func _draw_actor_overlays() -> void:
	var local_id := str(arena.local_id)
	var ground_y: float = float(arena.ground_y)
	var enemy_views: Array = []
	for id in arena.enemies:
		var ev: Dictionary = arena.enemies[id]
		if not bool(ev.get("alive", true)):
			continue
		var epos: Vector2 = ev.get("render_pos", Vector2(float(ev.get("x", 0.0)), ground_y))
		if not _in_view(epos.x, 90.0):
			continue
		enemy_views.append(ev)
	var player_views: Array = []
	for id in arena.players:
		var pv: Dictionary = arena.players[id]
		var ppos: Vector2 = pv.get("render_pos", Vector2(float(pv.get("x", 0.0)), ground_y))
		if not _in_view(ppos.x, 120.0):
			continue
		player_views.append({"view": pv, "local": str(id) == local_id, "feet": ppos})

	# Pass 1: lines (attack telegraphs, buff auras, team rings, shield pools).
	for view in enemy_views:
		var feet: Vector2 = _actor_feet(view, ground_y)
		# Attack telegraph: a growing ground ring in front of the enemy.
		if bool(view.get("pendingAttack", false)):
			var kind := str(view.get("pendingKind", "melee"))
			var radius := clampf(float(view.get("attackRadius", 46.0)), 18.0, 140.0)
			var prog := clampf(float(view.get("telegraph", 0.0)), 0.0, 1.0)
			var facing := int(view.get("facing", 1))
			var col := Color(1.0, 0.35, 0.25, 0.55)
			match kind:
				"ranged", "arrow", "projectile", "throw", "bomb":
					col = Color(1.0, 0.75, 0.3, 0.6)
				"slam", "cleave", "aoe":
					col = Color(1.0, 0.25, 0.25, 0.6)
			var center := Vector2(feet.x + facing * radius * 0.35, feet.y - 4.0)
			draw_arc(center, radius * (0.4 + 0.6 * prog), PI, TAU, 20, Color(col.r, col.g, col.b, 0.35), 2.0)
			draw_arc(center, radius, PI, PI + PI * prog, 20, col, 3.0)
		# Buff aura (rally).
		for buff in view.get("buffs", []):
			if buff is Dictionary:
				draw_arc(feet, 22.0, 0.0, TAU, 20, Color(1.0, 0.8, 0.35, 0.35), 2.0)
				break
	for entry in player_views:
		var view: Dictionary = entry["view"]
		if not bool(view.get("connected", true)):
			continue
		var feet: Vector2 = entry["feet"]
		# Shadow / team ring under the feet.
		var ring_col := Color(0.45, 0.85, 0.55, 0.5) if bool(entry["local"]) else Color(0.55, 0.75, 1.0, 0.35)
		draw_arc(Vector2(feet.x, feet.y + 2.0), 15.0, 0.0, TAU, 20, ring_col, 1.5)
		# Shield pool.
		if float(view.get("shield", 0.0)) > 0.01:
			draw_arc(Vector2(feet.x, feet.y - 33.0), 24.0, 0.0, TAU, 28, Color(0.62, 0.86, 1.0, 0.55), 2.0)

	# Pass 2: rects (health bars, status pips, downed cross, revive bars).
	for view in enemy_views:
		var feet: Vector2 = _actor_feet(view, ground_y)
		var top_y := _enemy_top_y(view, feet)
		var ratio := clampf(float(view.get("hp", 0.0)) / maxf(1.0, float(view.get("maxHp", 1.0))), 0.0, 1.0)
		_draw_progress_bar(Vector2(feet.x, top_y), 56.0, ratio, Color("e2574c") if ratio > 0.35 else Color("ff8a5c"))
		_draw_status_icons(Vector2(feet.x - 34.0, top_y), view)
	for entry in player_views:
		var view: Dictionary = entry["view"]
		if not bool(view.get("connected", true)):
			continue
		var feet: Vector2 = entry["feet"]
		var top_y := feet.y - ActorScale.HERO_VISUAL_HEIGHT - 10.0
		var downed := bool(view.get("downed", false))
		var ratio := clampf(float(view.get("hp", 0.0)) / maxf(1.0, float(view.get("maxHp", 1.0))), 0.0, 1.0)
		var fill := Color("6fd36f") if not downed else Color("9a9a9a")
		if bool(entry["local"]):
			fill = Color("8be88b")
		_draw_progress_bar(Vector2(feet.x, top_y), 58.0, ratio, fill)
		_draw_status_icons(Vector2(feet.x - 35.0, top_y), view)
		if downed:
			var pulse := 0.65 + 0.35 * absf(sin(arena.clock * 6.0))
			var c := Color(1.0, 0.35, 0.3, pulse)
			var dc := Vector2(feet.x, top_y + 22.0)
			draw_rect(Rect2(dc.x - 2.0, dc.y - 8.0, 4.0, 16.0), c)
			draw_rect(Rect2(dc.x - 8.0, dc.y - 2.0, 16.0, 4.0), c)
	_draw_revive_bars(local_id, ground_y)

	# Pass 3: text (enemy names, player names, downed and revive labels).
	for view in enemy_views:
		var feet: Vector2 = _actor_feet(view, ground_y)
		var top_y := _enemy_top_y(view, feet)
		var label := "%s" % str(view.get("name", "BANDIT")).to_upper()
		var tint := UiKit.COLOR_CREAM
		if bool(view.get("frozen", false)):
			tint = Color("9fe2ff")
			label += " [FROZEN]"
		elif bool(view.get("stunned", false)):
			tint = Color("ffe28a")
			label += " [STUNNED]"
		UiKit.draw_text_centered(self, label, feet.x, top_y - 12.0, 8, tint, true, true, 0, Color(0.02, 0.04, 0.07, 0.9))
	for entry in player_views:
		var view: Dictionary = entry["view"]
		var feet: Vector2 = entry["feet"]
		if not bool(view.get("connected", true)):
			# Disconnected player: dim marker above the spot.
			UiKit.draw_text_centered(self, "%s - RECONNECTING..." % str(view.get("name", "PLAYER")).to_upper(), feet.x, feet.y - ActorScale.HERO_VISUAL_HEIGHT - 10.0, 8, UiKit.COLOR_MUTED, true, true, 0, Color(0.02, 0.04, 0.07, 0.9))
			continue
		var is_local := bool(entry["local"])
		var top_y := feet.y - ActorScale.HERO_VISUAL_HEIGHT - 10.0
		var label := str(view.get("name", "PLAYER")).to_upper()
		if is_local:
			label += " (YOU)"
		if bool(view.get("frozen", false)):
			label += " [FROZEN]"
		elif bool(view.get("stunned", false)):
			label += " [STUNNED]"
		UiKit.draw_text_centered(self, label, feet.x, top_y - 12.0, 8, UiKit.COLOR_GOLD_LIGHT if is_local else UiKit.COLOR_CREAM, true, true, 0, Color(0.02, 0.04, 0.07, 0.9))
		# Downed indicator: "DOWNED" banner (the red cross is drawn in pass 2).
		if bool(view.get("downed", false)):
			var pulse := 0.65 + 0.35 * absf(sin(arena.clock * 6.0))
			UiKit.draw_text_centered(self, "DOWNED", feet.x, top_y + 40.0, 8, Color(1.0, 0.45, 0.4, pulse), true, true, 0, Color(0.02, 0.04, 0.07, 0.9))
	_draw_revive_labels(local_id, ground_y)


func _actor_feet(view: Dictionary, ground_y: float) -> Vector2:
	return view.get("render_pos", Vector2(float(view.get("x", 0.0)), ground_y))


func _enemy_top_y(view: Dictionary, feet: Vector2) -> float:
	return feet.y - float(view.get("visualHeight", ActorScale.HERO_VISUAL_HEIGHT)) - 10.0


## Revive progress bars in the world layer: over the teammate the local hero is
## reviving, and over the local hero while a teammate revives them.
func _draw_revive_bars(local_id: String, ground_y: float) -> void:
	var you2: Dictionary = arena.you
	var target_id := str(you2.get("reviveTarget", ""))
	if target_id != "" and arena.players.has(target_id):
		var tv: Dictionary = arena.players[target_id]
		var tpos: Vector2 = tv.get("render_pos", Vector2(float(tv.get("x", 0.0)), ground_y))
		if not _in_view(tpos.x, 130.0):
			target_id = ""
	if target_id != "" and arena.players.has(target_id):
		var tv: Dictionary = arena.players[target_id]
		var tpos: Vector2 = tv.get("render_pos", Vector2(float(tv.get("x", 0.0)), ground_y))
		var hold := maxf(0.01, float(you2.get("reviveHoldSeconds", 10.0)))
		var ratio2 := clampf(float(you2.get("reviveProgress", 0.0)) / hold, 0.0, 1.0)
		var by := tpos.y - ActorScale.HERO_VISUAL_HEIGHT - 22.0
		_draw_progress_bar(Vector2(tpos.x, by), 84.0, ratio2, Color("6fd36f"), Color("b9f7b9"))
	var helper_id := str(you2.get("beingRevivedBy", ""))
	if helper_id != "" and arena.players.has(local_id):
		var lv: Dictionary = arena.players[local_id]
		var lpos: Vector2 = lv.get("render_pos", Vector2(float(lv.get("x", 0.0)), ground_y))
		var by2 := lpos.y - ActorScale.HERO_VISUAL_HEIGHT - 22.0
		var ratio3 := clampf(float(arena.being_revived_progress), 0.0, 1.0)
		_draw_progress_bar(Vector2(lpos.x, by2), 84.0, ratio3, Color("6fd36f"), Color("b9f7b9"))


## Labels of the revive bars (same conditions as _draw_revive_bars).
func _draw_revive_labels(local_id: String, ground_y: float) -> void:
	var you2: Dictionary = arena.you
	var target_id := str(you2.get("reviveTarget", ""))
	if target_id != "" and arena.players.has(target_id):
		var tv: Dictionary = arena.players[target_id]
		var tpos: Vector2 = tv.get("render_pos", Vector2(float(tv.get("x", 0.0)), ground_y))
		if not _in_view(tpos.x, 130.0):
			target_id = ""
	if target_id != "" and arena.players.has(target_id):
		var tv: Dictionary = arena.players[target_id]
		var tpos: Vector2 = tv.get("render_pos", Vector2(float(tv.get("x", 0.0)), ground_y))
		var hold := maxf(0.01, float(you2.get("reviveHoldSeconds", 10.0)))
		var ratio2 := clampf(float(you2.get("reviveProgress", 0.0)) / hold, 0.0, 1.0)
		var by := tpos.y - ActorScale.HERO_VISUAL_HEIGHT - 22.0
		UiKit.draw_text_centered(self, "REVIVING %s  %d%%" % [str(tv.get("name", "")).to_upper(), int(floor(ratio2 * 100.0 + 0.001))], tpos.x, by - 12.0, 8, Color("b9f7b9"), true, true, 0, Color(0.02, 0.04, 0.07, 0.9))
	var helper_id := str(you2.get("beingRevivedBy", ""))
	if helper_id != "" and arena.players.has(local_id):
		var lv: Dictionary = arena.players[local_id]
		var lpos: Vector2 = lv.get("render_pos", Vector2(float(lv.get("x", 0.0)), ground_y))
		var by2 := lpos.y - ActorScale.HERO_VISUAL_HEIGHT - 22.0
		var helper_name := str((arena.players[helper_id] as Dictionary).get("name", "TEAMMATE")).to_upper() if arena.players.has(helper_id) else "TEAMMATE"
		var ratio3 := clampf(float(arena.being_revived_progress), 0.0, 1.0)
		UiKit.draw_text_centered(self, "%s IS REVIVING YOU  %d%%" % [helper_name, int(floor(ratio3 * 100.0 + 0.001))], lpos.x, by2 - 12.0, 8, Color("b9f7b9"), true, true, 0, Color(0.02, 0.04, 0.07, 0.9))


func _draw_local_prompts() -> void:
	# Interact hold progress over the local hero (freeing a civilian / opening a container).
	var you: Dictionary = arena.you
	var progress := float(you.get("interactProgress", 0.0))
	if progress > 0.01 and arena.local_pos_valid:
		var lp: Vector2 = arena.local_render
		var dur := 0.6
		for ct in arena.containers:
			if ct is Dictionary and float((ct as Dictionary).get("holdProgress", 0.0)) > 0.0:
				dur = maxf(0.1, float((ct as Dictionary).get("interactHoldSeconds", 0.6)))
				break
		var ratio := clampf(progress / dur, 0.0, 1.0)
		_draw_progress_bar(Vector2(lp.x, lp.y - ActorScale.HERO_VISUAL_HEIGHT - 16.0), 70.0, ratio, Color("ffd76a"), Color("fff0b8"))
		UiKit.draw_text_centered(self, "OPENING...", lp.x, lp.y - ActorScale.HERO_VISUAL_HEIGHT - 28.0, 8, Color("ffd76a"), true, true, 0, Color(0.02, 0.04, 0.07, 0.9))


func _draw_status_icons(at: Vector2, view: Dictionary) -> void:
	var x := at.x
	for buff in view.get("buffs", []):
		if buff is Dictionary:
			var col := Color(str((buff as Dictionary).get("color", "#ffd76a")))
			UiKit.draw_pixel_diamond(self, Vector2(x, at.y + 2.0), col, 3)
			x -= 9.0
	if bool(view.get("frozen", false)):
		UiKit.draw_pixel_diamond(self, Vector2(x, at.y + 2.0), Color("9fe2ff"), 3)
		x -= 9.0
	if bool(view.get("stunned", false)):
		UiKit.draw_pixel_diamond(self, Vector2(x, at.y + 2.0), Color("ffe28a"), 3)


func _draw_progress_bar(top_left: Vector2, width: float, ratio: float, fill: Color, fill_hi: Color = Color(1, 1, 1, 0.35)) -> void:
	var x := top_left.x - width * 0.5
	var y := top_left.y
	draw_rect(Rect2(x - 1.0, y - 1.0, width + 2.0, 6.0), Color(0.03, 0.05, 0.09, 0.85))
	draw_rect(Rect2(x, y, width, 4.0), Color("2a2a3a"))
	if ratio > 0.0:
		draw_rect(Rect2(x, y, width * clampf(ratio, 0.0, 1.0), 4.0), fill)
		draw_rect(Rect2(x, y, width * clampf(ratio, 0.0, 1.0), 1.0), fill_hi)
