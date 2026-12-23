extends RefCounted

## Level terrain: solid blocks to jump over, stairs (ramps) and one-way decks
## that can be dropped through with Crouch + Jump.
##
## The data lives in the encounter layout (shared/data/encounters.json,
## "terrain" block):
##   solids:    [{ "x0", "x1", "top" }]   solid blocks resting on the ground.
##              They block walking while the feet are below `top`; a jump can
##              land on `top`.
##   platforms: [{ "x0", "x1", "y" }]     one-way decks. Jump up through from
##              below, land on top, walk off the edge, or hold Crouch and press
##              Jump to drop to the floor below.
##   stairs:    [{ "x0", "y0", "x1", "y1" }] solid ramps (left end -> right
##              end). Walking follows the slope; the high end blocks walking
##              from the side like a wall.
##
## This class is pure logic shared by the solo combat engine and the
## multiplayer client prediction. server/src/sim/terrain.ts is the identical
## TypeScript port used by the authoritative server (keep both in sync).

const STEP_UP := 16.0       # highest rise a walking character climbs without jumping
const STEP_DOWN := 14.0     # deepest drop a walking character follows without falling
const EPS := 0.01
const NO_IGNORE := -1.0e9

var ground_y := 320.0
var solids: Array = []      # [{id, kind, x0, x1, top}]
var platforms: Array = []   # [{x0, x1, y}]
var stairs: Array = []      # [{x0, y0, x1, y1}]
var _scratch: Array = []


func load_from_encounter(encounter: Dictionary) -> void:
	ground_y = float(encounter.get("groundY", 320.0))
	solids.clear()
	platforms.clear()
	stairs.clear()
	var t: Variant = encounter.get("terrain", null)
	if not (t is Dictionary):
		return
	var td: Dictionary = t
	for s in td.get("solids", []):
		if s is Dictionary:
				solids.append({"id": str(s.get("id", "")), "kind": str(s.get("kind", "")), "x0": float(s.get("x0", 0.0)), "x1": float(s.get("x1", 0.0)), "top": float(s.get("top", ground_y))})
	for p in td.get("platforms", []):
		if p is Dictionary:
			platforms.append({"id": str(p.get("id", "")), "x0": float(p.get("x0", 0.0)), "x1": float(p.get("x1", 0.0)), "y": float(p.get("y", ground_y))})
	for r in td.get("stairs", []):
		if r is Dictionary:
			stairs.append({"id": str(r.get("id", "")), "x0": float(r.get("x0", 0.0)), "y0": float(r.get("y0", ground_y)), "x1": float(r.get("x1", 0.0)), "y1": float(r.get("y1", ground_y))})


func is_empty() -> bool:
	return solids.is_empty() and platforms.is_empty() and stairs.is_empty()


func stair_y(r: Dictionary, x: float) -> float:
	var x0: float = float(r["x0"])
	var x1: float = float(r["x1"])
	if absf(x1 - x0) <= 0.0001:
		return float(r["y1"])
	var k := clampf((x - x0) / (x1 - x0), 0.0, 1.0)
	return lerpf(float(r["y0"]), float(r["y1"]), k)


## All floor heights under the feet line at x (base ground included).
func surfaces_at(x: float) -> Array:
	_scratch.clear()
	_scratch.append(ground_y)
	for s in solids:
		if x >= float(s["x0"]) - EPS and x <= float(s["x1"]) + EPS:
			_scratch.append(float(s["top"]))
	for p in platforms:
		if x >= float(p["x0"]) - EPS and x <= float(p["x1"]) + EPS:
			_scratch.append(float(p["y"]))
	for r in stairs:
		var rx0: float = minf(float(r["x0"]), float(r["x1"]))
		var rx1: float = maxf(float(r["x0"]), float(r["x1"]))
		if x >= rx0 - EPS and x <= rx1 + EPS:
			_scratch.append(stair_y(r, x))
	return _scratch


## Floor height a walking character follows at x from height y (stairs and
## small steps snap, higher decks are ignored). NAN when no floor is reachable,
## i.e. the character walked off an edge and must start falling.
func walk_floor(x: float, y: float) -> float:
	var best := NAN
	for sy in surfaces_at(x):
		var f := float(sy)
		if f >= y - STEP_UP - EPS and f <= y + STEP_DOWN + EPS:
			if is_nan(best) or f < best:
				best = f
	return best


## Nearest floor strictly below y at x. NAN when y is at or below the base
## ground (nothing below).
func floor_below(x: float, y: float) -> float:
	var best := INF
	for sy in surfaces_at(x):
		var f := float(sy)
		if f > y + EPS and f < best:
			best = f
	return best if best < INF else NAN


## Floor the feet land on when falling from prev_y to new_y at x. Floors at or
## below `ignore_y` are skipped (used while dropping through a deck).
func land_floor(x: float, prev_y: float, new_y: float, ignore_y: float = NO_IGNORE) -> float:
	var best := INF
	for sy in surfaces_at(x):
		var f := float(sy)
		if f < prev_y - EPS:
			continue
		if f <= ignore_y + EPS:
			continue
		if f <= new_y + EPS and f < best:
			best = f
	return best if best < INF else NAN


## Landing on a stair ramp when an airborne actor sweeps low over its low end:
## the feet move from (prev_x, prev_y) to (x, new_y) and end below the ramp
## surface at x. Returns the ramp height at x when the actor was above the ramp
## (or beside it) before the step; NAN otherwise. Without this an actor that
## jumps far at a low height enters the wedge under the stairs and lands on
## the ground inside it.
func ramp_land(x: float, prev_x: float, prev_y: float, new_y: float, ignore_y: float = NO_IGNORE) -> float:
	var best := INF
	for r in stairs:
		var rx0: float = minf(float(r["x0"]), float(r["x1"]))
		var rx1: float = maxf(float(r["x0"]), float(r["x1"]))
		if x < rx0 - EPS or x > rx1 + EPS:
			continue
		var s := stair_y(r, x)
		if s <= ignore_y + EPS:
			continue
		if new_y <= s + EPS:
			continue
		if prev_x >= rx0 - EPS and prev_x <= rx1 + EPS and prev_y > stair_y(r, prev_x) + EPS:
			continue
		if s < best:
			best = s
	return best if best < INF else NAN


## When standing on a one-way platform at (x, y), returns the floor that a
## Crouch + Jump drop reaches. NAN when the current floor is not a platform or
## when there is no floor below it.
func drop_floor(x: float, y: float) -> float:
	var on_platform := false
	for p in platforms:
		if x >= float(p["x0"]) - EPS and x <= float(p["x1"]) + EPS and absf(float(p["y"]) - y) <= 0.5:
			on_platform = true
			break
	if not on_platform:
		return NAN
	return floor_below(x, y)


## Horizontal collision with solid blocks and the side of stairs. `old_x` is
## the position before the step, `new_x` the wanted one, `feet_y` the feet
## height and `half_w` half the body width. Returns the allowed x.
## `grounded` actors may step into a solid whose top is at most STEP_UP above
## the feet (that is how a ramp joins the terrace it leads to); airborne
## actors are blocked by the full face of every solid.
func block_x(old_x: float, new_x: float, feet_y: float, half_w: float, grounded: bool = true) -> float:
	var rise := STEP_UP if grounded else 0.0
	if new_x > old_x:
		for s in solids:
			# The leading edge of the body may not enter the solid while the feet
			# are below its top. `old_x < s.x0` also catches a body that only
			# grazes the face (half over the solid) after landing beside it.
			if feet_y > float(s["top"]) + rise + EPS and old_x < float(s["x0"]) and new_x + half_w > float(s["x0"]):
				new_x = minf(new_x, float(s["x0"]) - half_w)
		for r in stairs:
			var rx0: float = float(r["x0"])
			if old_x + half_w <= rx0 + EPS and new_x + half_w > rx0 and feet_y > stair_y(r, rx0) + rise + EPS:
				new_x = minf(new_x, rx0 - half_w)
	elif new_x < old_x:
		for s in solids:
			if feet_y > float(s["top"]) + rise + EPS and old_x > float(s["x1"]) and new_x - half_w < float(s["x1"]):
				new_x = maxf(new_x, float(s["x1"]) + half_w)
		for r in stairs:
			var rx1: float = float(r["x1"])
			if old_x - half_w >= rx1 - EPS and new_x - half_w < rx1 and feet_y > stair_y(r, rx1) + rise + EPS:
				new_x = maxf(new_x, rx1 + half_w)
	return new_x
