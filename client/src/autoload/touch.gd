extends Node

## Phone / tablet support (autoload "Touch").
##
## Finds out what kind of device runs the game and how the window is shaped.
## Screens ask:
##   Touch.controls_active  - show the touch controls and aim without a cursor
##   Touch.gate_state()     - "" = play, "rotate" = turn the device sideways,
##                            "computer" = this device cannot play here
## The App draws the gate screens and adds the TouchControls overlay to the
## gameplay screens. On a computer the game plays exactly as before.

signal changed

const MIN_LANDSCAPE_WIDTH := 480
const MIN_LANDSCAPE_HEIGHT := 240
const POLL_SECONDS := 0.2
## Logical canvas sizes: landscape for play and the computer gate, portrait
## for the rotate gate (fills a turned phone screen so the text stays big).
const LANDSCAPE_LOGICAL := Vector2i(640, 360)
const PORTRAIT_LOGICAL := Vector2i(360, 640)
## Aim distance (world px) in front of the hero when there is no enemy in front.
const AIM_FORWARD := 260.0
## With an ability armed the point stays close: area abilities (heal, volley,
## ice blast) then land on the hero and the allies next to them.
const AIM_SHORT := 96.0
const DEFAULT_LANDSCAPE := Vector2i(640, 360)

## One JS call per poll: window size, pointer types and touch support.
const JS_DETECT := "(function(){try{var w=window.innerWidth||0,h=window.innerHeight||0;var ua=navigator.userAgent||'';var tp=navigator.maxTouchPoints||0;var mm=window.matchMedia?window.matchMedia.bind(window):null;var cc=mm?mm('(pointer: coarse)').matches:false;var cf=mm?mm('(pointer: fine)').matches:false;var te=('ontouchstart' in window)||tp>0||cc;var um=/Android|iPhone|iPad|iPod|Mobile|Silk|Kindle|PlayBook|BlackBerry|Opera Mini|IEMobile/i.test(ua);if(!um&&/Macintosh/.test(ua)&&tp>1){um=true;}var sc=window.screen||{};return JSON.stringify({w:w,h:h,sw:sc.width||w,sh:sc.height||h,touch:te,coarse:cc,fine:cf,ua_mobile:um,points:tp});}catch(e){return '';}})()"

var device_class := "computer"  # computer | phone | tablet
var is_touch_device := false
var portrait := false
var window_w := 0
var window_h := 0
var screen_w := 0
var screen_h := 0
var has_touch_events := false
var coarse := false
var fine := false
var touch_points := 0
var mobile_ua := false
var controls_active := false
var poll_count := 0

var _gate := ""
var _is_web := false
var _forced := false
var _poll_accum := 0.0
var _last_sig := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_is_web = OS.has_feature("web")
	_poll()


func _process(delta: float) -> void:
	if _forced:
		return
	_poll_accum += delta
	if _poll_accum < POLL_SECONDS:
		return
	_poll_accum = 0.0
	_poll()


func _poll() -> void:
	if _is_web and JavaScriptBridge != null:
		_poll_web()
	else:
		_poll_native()
	poll_count += 1
	_refresh()


## Reads the browser: window size, pointer types and touch points. A phone or
## tablet has a mobile user agent, or a coarse pointer with touch points; a
## laptop with a touch screen also has a fine pointer, so it stays "computer".
func _poll_web() -> void:
	var raw: Variant = JavaScriptBridge.eval(JS_DETECT, true)
	var d: Dictionary = {}
	if raw is Dictionary:
		d = raw
	elif raw is String and str(raw) != "":
		var parsed: Variant = JSON.parse_string(str(raw))
		if parsed is Dictionary:
			d = parsed
	if d.is_empty():
		_poll_native()
		return
	window_w = int(d.get("w", 0))
	window_h = int(d.get("h", 0))
	screen_w = int(d.get("sw", window_w))
	screen_h = int(d.get("sh", window_h))
	coarse = bool(d.get("coarse", false))
	fine = bool(d.get("fine", false))
	has_touch_events = bool(d.get("touch", false))
	touch_points = int(d.get("points", 0))
	mobile_ua = bool(d.get("ua_mobile", false))
	is_touch_device = mobile_ua or ((coarse or has_touch_events) and not fine and touch_points > 0)
	portrait = window_h > window_w
	if not is_touch_device:
		device_class = "computer"
	else:
		var long_side := maxi(maxi(screen_w, screen_h), maxi(window_w, window_h))
		device_class = "tablet" if long_side >= 1000 else "phone"


## Desktop builds and headless runs: always a computer (no gates, no overlay).
func _poll_native() -> void:
	var vis := Vector2i(DisplayServer.window_get_size())
	if vis.x <= 0 or vis.y <= 0:
		vis = LANDSCAPE_LOGICAL
	window_w = vis.x
	window_h = vis.y
	screen_w = window_w
	screen_h = window_h
	coarse = false
	fine = true
	has_touch_events = false
	touch_points = 0
	mobile_ua = false
	is_touch_device = false
	portrait = window_h > window_w
	device_class = "computer"


## "" when the game can be played, else the gate to show:
##   "rotate"   - phone or tablet held upright: turn it sideways
##   "computer" - a touch device without touch events, or a window too small
##                for the picture and the controls: use a computer
func gate_state() -> String:
	return _gate


func _refresh() -> void:
	_gate = ""
	if is_touch_device:
		if not has_touch_events:
			_gate = "computer"
		elif portrait:
			_gate = "rotate"
		elif window_h < MIN_LANDSCAPE_HEIGHT or window_w < MIN_LANDSCAPE_WIDTH:
			_gate = "computer"
	controls_active = is_touch_device and _gate == ""
	var sig := "%s|%s|%s|%d|%d|%s|%s" % [device_class, str(portrait), _gate, window_w, window_h, str(is_touch_device), str(_forced)]
	if sig != _last_sig:
		_last_sig = sig
		changed.emit()


## World point the hero aims at on touch. `origin` is the hero's body centre
## and `facing` is +1 (right) or -1 (left). With a `target` (an enemy) the
## hero aims at it. Without a target, or with `short` (an ability is armed),
## the point sits in front of the hero.
func aim_point(origin: Vector2, facing: int, target: Vector2 = Vector2.INF, short := false) -> Vector2:
	if not short and target.is_finite():
		return target
	var dist := AIM_SHORT if short else AIM_FORWARD
	return origin + Vector2(float(facing) * dist, 0.0)


## Scans enemy points and returns the nearest one in front of the hero (within
## max_dist), or Vector2.INF when there is none.
func nearest_in_front(origin: Vector2, facing: int, points: Array, max_dist := 480.0) -> Vector2:
	var best := max_dist
	var found := Vector2.INF
	var dir_x := float(facing)
	for p in points:
		var point: Vector2 = p
		if (point.x - origin.x) * dir_x < -12.0:
			continue
		var d := point.distance_to(origin)
		if d < best:
			best = d
			found = point
	return found


## Touch aim for the hero (solo mission, arena and online mission).
## `origin` is the hero's body centre, `facing` +1 (right) or -1 (left),
## `enemies` the world points of the living enemies and `primary_range` the
## reach of the normal attack (0 = the default 480).
## Without an armed ability the hero aims at the nearest enemy in front within
## that reach, else at a point in front.
## With an armed `ability` the point is chosen so the effect hits a real target:
##   area_heal                 the spot that covers the most (and most hurt)
##                             allies, the hero included; the hero's spot if none
##   shield / ally abilities   the most hurt ally within range, else the hero
##   self abilities            the hero's spot
##   area attacks (volley,     the enemy spot that covers the most enemies,
##   ice blast)                clamped to the ability range
##   other aimed abilities     the nearest enemy in front within the range
## `radius` is the ability area radius. `allies` holds {"point", "hp", "maxHp"}
## for the other living heroes. `hero_hp` / `hero_max_hp` are the caster's
## health. Without a target the point sits `AIM_SHORT` in front of the hero.
func aim_for(origin: Vector2, facing: int, enemies: Array, primary_range := 0.0, ability: Dictionary = {}, radius := 0.0, allies: Array = [], hero_hp := 1.0, hero_max_hp := 1.0) -> Vector2:
	var dir_x := float(facing)
	if ability.is_empty():
		var reach := primary_range if primary_range > 0.0 else 480.0
		var target := nearest_in_front(origin, facing, enemies, reach)
		if target.is_finite():
			return target
		return origin + Vector2(dir_x * AIM_FORWARD, 0.0)
	var kind := str(ability.get("kind", ""))
	var targeting := str(ability.get("targeting", ""))
	var range_max := float(ability.get("range", 0.0))
	if kind == "area_heal":
		return _heal_point(origin, radius, allies, hero_hp, hero_max_hp)
	if kind == "shield" or targeting == "cursor_ally" or targeting == "cursor_ally_or_self":
		return _ally_point(origin, range_max, allies)
	if targeting == "self" or kind == "self_buff" or kind == "block":
		return origin
	if kind == "area_barrage" or kind == "area_freeze" or targeting == "aimed_point":
		var cluster := _cluster_point(origin, facing, enemies, radius)
		if cluster.is_finite():
			return _clamp_to_range(origin, cluster, range_max)
		return origin + Vector2(dir_x * minf(AIM_SHORT, range_max if range_max > 0.0 else AIM_SHORT), 0.0)
	var reach_other := range_max if range_max > 0.0 else 480.0
	var target_other := nearest_in_front(origin, facing, enemies, reach_other)
	if target_other.is_finite():
		return target_other
	return origin + Vector2(dir_x * AIM_SHORT, 0.0)


## Best centre for the heal area: covers the most living allies (the hero and
## the other heroes), each hurt ally counts twice. Ties keep the hero's spot.
func _heal_point(origin: Vector2, radius: float, allies: Array, hero_hp: float, hero_max_hp: float) -> Vector2:
	var r := radius if radius > 0.0 else 100.0
	var points: Array = [{"point": origin, "hurt": hero_hp < hero_max_hp - 0.5}]
	for entry in allies:
		if entry is Dictionary:
			var a: Dictionary = entry
			var max_hp := maxf(1.0, float(a.get("maxHp", 1.0)))
			points.append({"point": a.get("point", origin), "hurt": float(a.get("hp", max_hp)) < max_hp - 0.5})
	var best := origin
	var best_score := -1.0
	for cand in points:
		var centre: Vector2 = cand["point"]
		var score := 0.0
		for other in points:
			var p: Vector2 = other["point"]
			if centre.distance_to(p) <= r + 10.0:
				score += 2.0 if bool(other["hurt"]) else 1.0
		if score > best_score + 0.0001:
			best_score = score
			best = centre
	return best


## Most hurt living ally in reach, else the hero's own spot (self target).
func _ally_point(origin: Vector2, range_max: float, allies: Array) -> Vector2:
	var best := origin
	var best_frac := 2.0
	var best_dist := INF
	for entry in allies:
		if not (entry is Dictionary):
			continue
		var a: Dictionary = entry
		var p: Vector2 = a.get("point", origin)
		var max_hp := maxf(1.0, float(a.get("maxHp", 1.0)))
		var frac := float(a.get("hp", max_hp)) / max_hp
		var d := p.distance_to(origin)
		if range_max > 0.0 and d > range_max:
			continue
		if frac < best_frac - 0.0001 or (absf(frac - best_frac) <= 0.0001 and d < best_dist):
			best_frac = frac
			best_dist = d
			best = p
	return best


## Enemy point in front whose area covers the most enemies (nearest on ties),
## or Vector2.INF when no enemy is in front.
func _cluster_point(origin: Vector2, facing: int, enemies: Array, radius: float) -> Vector2:
	var r := radius if radius > 0.0 else 100.0
	var dir_x := float(facing)
	var candidates: Array = []
	for entry in enemies:
		var p: Vector2 = entry
		if (p.x - origin.x) * dir_x >= -12.0:
			candidates.append(p)
	if candidates.is_empty():
		return Vector2.INF
	var best := Vector2.INF
	var best_score := -1
	var best_dist := INF
	for cand in candidates:
		var c: Vector2 = cand
		var score := 0
		for other in candidates:
			if c.distance_to(other) <= r + 10.0:
				score += 1
		var d := c.distance_to(origin)
		if score > best_score or (score == best_score and d < best_dist):
			best = c
			best_score = score
			best_dist = d
	return best


func _clamp_to_range(origin: Vector2, point: Vector2, range_max: float) -> Vector2:
	if range_max <= 0.0:
		return point
	var reach := point - origin
	if reach.length() > range_max:
		return origin + reach.normalized() * range_max
	return point


# --- Debug / browser verification -------------------------------------------

## Forces a device state (headless checks and the browser test queue). The
## real polling pauses until debug_clear().
func debug_force(cls: String, w: int, h: int, touch: bool = true) -> void:
	_forced = true
	device_class = cls
	is_touch_device = cls == "phone" or cls == "tablet"
	has_touch_events = touch
	coarse = is_touch_device
	fine = not is_touch_device
	touch_points = 5 if touch else 0
	mobile_ua = is_touch_device
	window_w = w
	window_h = h
	screen_w = w
	screen_h = h
	portrait = h > w
	_refresh()


func debug_clear() -> void:
	_forced = false
	_poll()


func get_debug_state() -> Dictionary:
	return {
		"device": device_class, "touch": is_touch_device, "portrait": portrait,
		"w": window_w, "h": window_h, "screen": [screen_w, screen_h],
		"coarse": coarse, "fine": fine, "touchEvents": has_touch_events,
		"touchPoints": touch_points, "mobileUA": mobile_ua,
		"gate": _gate, "controls": controls_active, "forced": _forced, "polls": poll_count,
	}
