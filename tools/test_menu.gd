extends SceneTree

## Headless checks for the "Yes, Your Grace!" main menu: title, menu column,
## animated storm-castle backdrop, the five hero sprites on the near bank and
## the navigation signals. Run from the client folder:
##   godot --headless --path . -s ../tools/test_menu.gd

const EXPECTED_TITLE := "YES, YOUR GRACE!"
const EXPECTED_HEROES := ["archer", "templar", "berserker", "healer", "mage"]

var passed := 0
var failed := 0
var failures: Array = []


func _initialize() -> void:
	_run()


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		failures.append(label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	if actual == expected:
		passed += 1
	else:
		failed += 1
		failures.append("%s (expected %s, got %s)" % [label, str(expected), str(actual)])


func _wait_frames(count: int) -> void:
	for i in range(count):
		await process_frame


func _run() -> void:
	var menu: Control = load("res://src/ui/main_menu.gd").new()
	var nav: Array = []
	menu.connect("navigate", func(screen: String, payload: Dictionary) -> void: nav.append([screen, payload]))
	root.add_child(menu)
	await _wait_frames(4)

	var dbg: Dictionary = menu.get_debug_state()
	_eq(str(dbg.get("title", "")), EXPECTED_TITLE, "menu title is YES, YOUR GRACE!")
	var buttons: Dictionary = dbg.get("buttons", {})
	for key in ["play_solo", "tutorial", "combat_arena", "multiplayer", "settings", "credits"]:
		_check(buttons.has(key), "menu has the %s button" % key)
		if buttons.has(key):
			var r: Dictionary = buttons[key]
			_check(float(r.get("x", 999)) < 120.0 and float(r.get("y", 0)) > 130.0 and float(r.get("y", 999)) < 300.0,
				"%s sits in the left column below the title logo" % key)
	_eq(str(dbg.get("focused", "")), "PLAY SOLO", "PLAY SOLO starts focused")

	# Animated backdrop: textures loaded, flags and lit windows present, time advances.
	var bd: Dictionary = dbg.get("backdrop", {})
	_check(bool(bd.get("sceneLoaded", false)), "backdrop scene texture loaded")
	_check(bool(bd.get("skyLoaded", false)), "backdrop sky texture loaded")
	_check(bool(bd.get("cloudsLoaded", false)), "cloud strip texture loaded")
	_eq(int(bd.get("flags", 0)), 4, "four tower flags are animated")
	_check(int(bd.get("litWindows", 0)) >= 8, "castle windows are lit by the runtime (%d)" % int(bd.get("litWindows", 0)))
	var t0 := float(bd.get("time", 0.0))
	var f0 := int(bd.get("frame", -1))
	var c0 := float(bd.get("cloudOffset", 0.0))
	await create_timer(0.35).timeout
	dbg = menu.get_debug_state()
	bd = dbg.get("backdrop", {})
	_check(float(bd.get("time", 0.0)) > t0, "backdrop clock advances (animated, not static)")
	_check(int(bd.get("frame", -1)) > f0, "backdrop redraws new animation frames")
	_check(absf(float(bd.get("cloudOffset", 0.0)) - c0) > 0.5, "storm clouds drift between frames")
	_check(bool(dbg.get("animated", false)), "menu reports an animated backdrop")

	# Lightning timeline: brief double flash at the start of each 6.4 s cycle.
	var bd_node: Variant = menu._backdrop
	if bd_node != null:
		var keep_time: float = bd_node._time
		bd_node._time = 0.03
		bd_node._update_lightning()
		_check(bool(bd_node.get_debug_state().get("lightning", false)), "lightning flashes early in the cycle")
		bd_node._time = 1.0
		bd_node._update_lightning()
		_check(not bool(bd_node.get_debug_state().get("lightning", true)), "lightning is off between flashes")
		bd_node._time = 6.43
		bd_node._update_lightning()
		_check(bool(bd_node.get_debug_state().get("lightning", false)), "lightning flashes again in the next cycle")
		bd_node._time = keep_time
		bd_node._update_lightning()

	# Five real hero sprites on the near bank, facing left, idle, then showcase loops.
	var heroes: Array = dbg.get("heroes", [])
	_eq(heroes.size(), 5, "five heroes stand in the menu")
	var ids: Array = []
	var all_loaded := true
	var all_left := true
	var all_idle := true
	var all_on_bank := true
	for h in heroes:
		ids.append(str(h.get("id", "")))
		if not bool(h.get("loaded", false)):
			all_loaded = false
		if int(h.get("facing", 1)) != -1:
			all_left = false
		if str(h.get("anim", "")) != "idle":
			all_idle = false
		if float(h.get("x", 0.0)) < 320.0 or float(h.get("x", 0.0)) > 620.0 or float(h.get("y", 0.0)) < 315.0 or float(h.get("y", 0.0)) > 356.0:
			all_on_bank = false
	_eq(str(ids), str(EXPECTED_HEROES), "menu heroes are the five playable heroes")
	_check(all_loaded, "all menu hero sprites are loaded")
	_check(all_left, "menu heroes face left toward the lake")
	_check(all_idle, "menu heroes start on their idle loop")
	_check(all_on_bank, "menu heroes stand on the foreground bank")

	# After the staggered delay the heroes start their showcase (attack / ability) loops.
	await create_timer(2.8).timeout
	dbg = menu.get_debug_state()
	heroes = dbg.get("heroes", [])
	_check(bool(heroes[0].get("showcase", false)), "first hero starts the showcase loop")
	var showing := 0
	for h in heroes:
		if bool(h.get("showcase", false)):
			showing += 1
	_check(showing >= 1 and showing < 5, "heroes start their showcase loops staggered (%d of 5 at 2.8 s)" % showing)
	await create_timer(2.2).timeout
	dbg = menu.get_debug_state()
	heroes = dbg.get("heroes", [])
	_check(bool(heroes[1].get("showcase", false)), "second hero starts the showcase loop later")

	# Focus ring follows the focused item.
	var arena_btn: Button = menu._buttons.get("combat_arena", null)
	if arena_btn != null:
		arena_btn.grab_focus()
		await _wait_frames(2)
		_eq(str(menu.get_debug_state().get("focused", "")), "COMBAT ARENA", "focus moves to COMBAT ARENA")

	# Navigation signals from the menu items.
	for key in ["play_solo", "tutorial", "combat_arena", "multiplayer", "settings", "credits"]:
		var button: Button = menu._buttons.get(key, null)
		if button != null:
			button.pressed.emit()
	await _wait_frames(2)
	_eq(nav.size(), 6, "every menu item emits a navigation")
	if nav.size() == 6:
		_eq(str(nav[0][0]), "character_select", "PLAY SOLO opens the character select")
		_eq(str((nav[0][1] as Dictionary).get("mode", "")), "", "PLAY SOLO keeps the default solo mode")
		_eq(str(nav[1][0]), "character_select", "TUTORIAL opens the character select")
		_eq(str((nav[1][1] as Dictionary).get("mode", "")), "tutorial", "TUTORIAL selects tutorial mode")
		_eq(str(nav[2][0]), "character_select", "COMBAT ARENA opens the character select")
		_eq(str((nav[2][1] as Dictionary).get("mode", "")), "arena", "COMBAT ARENA selects arena mode")
		_eq(str(nav[3][0]), "multiplayer", "MULTIPLAYER opens the party menu")
		_eq(str(nav[4][0]), "settings", "SETTINGS opens the settings screen")
		_eq(str(nav[5][0]), "credits", "CREDITS opens the credits screen")

	menu.queue_free()
	await _wait_frames(2)
	print("")
	if not failures.is_empty():
		for line in failures:
			print("  FAILED: " + line)
	print("MENU TESTS: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
