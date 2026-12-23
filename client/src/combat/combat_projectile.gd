class_name CombatProjectile
extends RefCounted

## One flying projectile produced by a "projectile" ability. Pure data; the
## CombatEngine moves it, tests hitboxes and applies damage.

var id := 0
var owner_id := ""
var team := "hero"
var ability: Dictionary = {}
var owner_stats: CombatStats
var position := Vector2.ZERO
var direction := Vector2.RIGHT
var speed := 400.0
var radius := 6.0
var max_range := 500.0
var traveled := 0.0
var splash_radius := 0.0
var splash_scale := 0.0
var life := 0.0
var alive := true
var vfx := ""
var color := Color("ffe6a8")
