extends SceneTree

## Headless checks for the optional tutorial:
##   A. Data: training.json -> tutorial (seven data-driven steps, key placeholders).
##   B. Menu + hero select: TUTORIAL entry, mode "tutorial", START TUTORIAL -> arena.
##   C. Arena flow: the seven steps complete one by one with the real controls
##      (move, jump, attack, ability, block, dash, interact), then the end panel.
##   D. End panel: PLAY MISSION 1 / REPLAY TUTORIAL / RETURN TO MENU, SKIP
##      TUTORIAL, pause labels, frozen play, start offset at x 552.
##   E. A plain arena (no tutorial payload) has no tutorial card or buttons.
## Run from the client folder:
##   godot --headless --path . -s ../tools/test_tutorial.gd

const DT := 1.0 / 60.0
const GROUND := 320.0
const EXPECTED_GOALS := ["move", "jump", "attack", "ability", "block", "dash", "interact"]

var passed := 0
var failed := 0
var failures: Array = []
var keep_alive: Array = []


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


func _near(actual: float, expected: float, tolerance: float, label: String) -> void:
	if absf(actual - expected) <= tolerance:
		passed += 1
	else:
		failed += 1
		failures.append("%s (expected %.3f +/- %.3f, got %.3f)" % [label, expected, tolerance, actual])


func _wait_frames(count: int) -> void:
	for i in range(count):
		await process_frame


func _wait_physics(count: int) -> void:
	for i in range(count):
		await physics_frame


func _settings() -> Node:
	return root.get_node_or_null("Settings")


func _binding(action_id: String) -> String:
	var settings := _settings()
	return str(settings.call("binding_label", action_id)) if settings != null else ""


func _tut(arena_node: Node) -> Dictionary:
	var dbg: Dictionary = arena_node.get_debug_state()
	return dbg.get("tutorial", {})


## Fast-forwards the current step: marks the goal wait and advances the step.
func _settle(arena_node: Node) -> void:
	for i in range(4):
		arena_node._update_tutorial(1.0)
		await physics_frame


func _run() -> void:
	await _section_data()
	await _section_menu_and_select()
	await _section_tutorial_flow()
	await _section_plain_arena()
	print("")
	if not failures.is_empty():
		for line in failures:
			print("  FAILED: " + line)
	print("TUTORIAL TESTS: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


# ---------------------------------------------------------------------------
# A. Data
# ---------------------------------------------------------------------------

func _section_data() -> void:
	print("-- Data --")
	var raw := FileAccess.get_file_as_string("res://data/training.json")
	var parsed: Variant = JSON.parse_string(raw)
	_check(parsed is Dictionary, "training.json parses in the client data folder")
	if not (parsed is Dictionary):
		return
	var tutorial: Dictionary = (parsed as Dictionary).get("tutorial", {})
	_check(not tutorial.is_empty(), "training.json has a tutorial block")
	var steps: Array = tutorial.get("steps", [])
	_eq(steps.size(), 7, "tutorial has seven steps")
	var goals: Array = []
	for step in steps:
		goals.append(str((step as Dictionary).get("goal", "")))
	_eq(goals, EXPECTED_GOALS, "tutorial step goals are move, jump, attack, ability, block, dash, interact")
	_check(str(tutorial.get("title", "")) == "TUTORIAL", "tutorial title is TUTORIAL")
	_check(str(tutorial.get("subtitle", "")) == "TRAINING GROUNDS", "tutorial subtitle is TRAINING GROUNDS")
	_check(float(tutorial.get("stepDoneSeconds", 0.0)) > 0.0, "stepDoneSeconds is set")
	_eq(str(tutorial.get("completeTitle", "")), "TUTORIAL COMPLETE", "completion title is TUTORIAL COMPLETE")

	# Each step names the input it teaches through a {action} placeholder.
	var expected_actions := {
		"move": ["move_left", "move_right"], "jump": ["jump"], "attack": ["primary_attack"],
		"ability": ["use_ability", "primary_attack"], "block": ["block"], "dash": ["dash"],
		"interact": ["interact"],
	}
	for step in steps:
		var s: Dictionary = step
		var goal := str(s.get("goal", ""))
		var text := str(s.get("text", ""))
		_check(str(s.get("title", "")) != "" and text != "", "step %s has a title and text" % goal)
		for action_id in expected_actions.get(goal, []):
			_check(text.contains("{%s}" % action_id), "step %s text names {%s}" % [goal, action_id])
	var move: Dictionary = steps[0]
	_check(int(move.get("amount", 0)) == 100, "move step asks for 100 px")
	var block: Dictionary = steps[4]
	_check(is_equal_approx(float(block.get("seconds", 0.0)), 0.5), "block step asks for a 0.5 s hold")

	# The arena fills the placeholders with the live key bindings.
	var arena_node: Node = await _setup_arena({"mode": "tutorial", "heroId": "archer", "heroName": "Archer"})
	arena_node.hero_node.active = false
	var st: Dictionary = _tut(arena_node)
	var st_text := str(st.get("text", ""))
	_check(st_text.contains(_binding("move_left")) and st_text.contains(_binding("move_right")), "step 1 text shows the live move keys")
	_check(not st_text.contains("{"), "step 1 text has no leftover placeholder")
	arena_node.queue_free()
	keep_alive.erase(arena_node)
	await _wait_frames(2)


# ---------------------------------------------------------------------------
# B. Menu and hero select
# ---------------------------------------------------------------------------

func _section_menu_and_select() -> void:
	print("-- Menu and hero select --")
	var menu: Control = load("res://src/ui/main_menu.gd").new()
	var nav: Array = []
	menu.connect("navigate", func(screen: String, payload: Dictionary) -> void: nav.append([screen, payload]))
	root.add_child(menu)
	await _wait_frames(4)
	var dbg: Dictionary = menu.get_debug_state()
	var buttons: Dictionary = dbg.get("buttons", {})
	for key in ["play_solo", "tutorial", "combat_arena", "multiplayer", "settings", "credits"]:
		_check(buttons.has(key), "main menu has the %s button" % key)
	var play_y := float((buttons.get("play_solo", {}) as Dictionary).get("y", 0.0))
	var tut_y := float((buttons.get("tutorial", {}) as Dictionary).get("y", 0.0))
	var arena_y := float((buttons.get("combat_arena", {}) as Dictionary).get("y", 0.0))
	_check(play_y > 130.0 and play_y < tut_y and tut_y < arena_y, "TUTORIAL sits between PLAY SOLO and COMBAT ARENA")
	_eq(str(dbg.get("focused", "")), "PLAY SOLO", "PLAY SOLO still starts focused")
	var tut_btn: Button = menu._buttons.get("tutorial", null)
	_check(tut_btn != null and str(tut_btn.text) == "TUTORIAL", "tutorial button is labelled TUTORIAL")
	if tut_btn != null:
		tut_btn.pressed.emit()
	await _wait_frames(1)
	_eq(nav.size(), 1, "TUTORIAL emits one navigation")
	if nav.size() == 1:
		_eq(str(nav[0][0]), "character_select", "TUTORIAL opens the character select")
		_eq(str((nav[0][1] as Dictionary).get("mode", "")), "tutorial", "TUTORIAL passes mode tutorial")
	menu.queue_free()
	await _wait_frames(2)

	# Hero select in tutorial mode: START TUTORIAL -> combat_arena in tutorial mode.
	var cs: Control = load("res://src/ui/character_select.gd").new()
	cs.setup({"mode": "tutorial"})
	var cs_nav: Array = []
	cs.connect("navigate", func(screen: String, payload: Dictionary) -> void: cs_nav.append([screen, payload]))
	root.add_child(cs)
	await _wait_frames(5)
	var cdbg: Dictionary = cs.get_debug_state()
	_eq(str(cdbg.get("mode", "")), "tutorial", "character select keeps tutorial mode")
	_eq(str(cs._mode_label()), "TUTORIAL - PICK YOUR HERO", "mode label names the tutorial")
	_eq(str(cdbg.get("startLabel", "")), "SELECT A HERO", "start asks for a hero first")
	_check(not bool(cdbg.get("startEnabled", true)), "start is disabled before a hero is picked")
	cs._on_card_chosen(0)
	await _wait_frames(3)
	cdbg = cs.get_debug_state()
	_eq(str(cdbg.get("selectedId", "")), "archer", "picking card 1 selects the archer")
	_eq(str(cdbg.get("startLabel", "")), "START TUTORIAL", "start label becomes START TUTORIAL")
	_check(bool(cdbg.get("startEnabled", false)), "start enables after the pick")
	if cs._start_button != null:
		cs._start_button.pressed.emit()
	await _wait_frames(2)
	_eq(cs_nav.size(), 1, "START TUTORIAL emits one navigation")
	if cs_nav.size() == 1:
		_eq(str(cs_nav[0][0]), "combat_arena", "START TUTORIAL opens combat_arena")
		var payload: Dictionary = cs_nav[0][1]
		_eq(str(payload.get("mode", "")), "tutorial", "arena payload keeps mode tutorial")
		_eq(str(payload.get("heroId", "")), "archer", "arena payload carries the picked hero")
	cs.queue_free()
	await _wait_frames(2)


# ---------------------------------------------------------------------------
# C + D. Tutorial flow, end panel, skip, replay, buttons
# ---------------------------------------------------------------------------

func _section_tutorial_flow() -> void:
	print("-- Tutorial flow --")
	var arena_node: Node = await _setup_arena({"mode": "tutorial", "heroId": "archer", "heroName": "Archer"})
	arena_node.hero_node.active = false
	var hero: Combatant = arena_node.hero
	var dbg: Dictionary = arena_node.get_debug_state()
	_check(bool(dbg.get("tutorialMode", false)), "arena reports tutorial mode")
	var st: Dictionary = _tut(arena_node)
	_eq(str(st.get("id", "")), "move", "tutorial starts at the move step")
	_eq(int(st.get("step", 0)), 1, "step counter starts at 1")
	_eq(int(st.get("total", 0)), 7, "step total is 7")
	_eq(str(st.get("end", "")), "", "tutorial starts with no end state")
	_check(not bool(st.get("done", true)), "step 1 does not start done")

	# HUD: guide card, SKIP TUTORIAL at x 552, tutorial pause labels, title.
	var hud_dbg: Dictionary = dbg.get("hud", {})
	var hbuttons: Dictionary = hud_dbg.get("buttons", {})
	_check(hbuttons.has("tutorial_skip"), "tutorial HUD shows a SKIP button")
	var skip: Dictionary = hbuttons.get("tutorial_skip", {})
	_eq(str(skip.get("text", "")), "SKIP TUTORIAL", "skip button text")
	_eq(float(skip.get("x", 0.0)), 542.0, "SKIP button sits in the top-right column")
	_check(float(skip.get("x", 999.0)) + float(skip.get("w", 0.0)) <= 634.01, "SKIP button stays inside the right edge")
	_check(float(skip.get("y", 0.0)) + float(skip.get("h", 0.0)) <= 120.0, "SKIP button fits under SETTINGS")
	_check(not hbuttons.has("tutorial_play") and not hbuttons.has("tutorial_replay") and not hbuttons.has("tutorial_menu"), "end panel buttons are hidden during the tutorial")
	_eq(str(hud_dbg.get("pauseLabels", {}).get("reset", "")), "RESTART TUTORIAL", "pause reset label is RESTART TUTORIAL")
	_eq(str(hud_dbg.get("pauseLabels", {}).get("exit", "")), "LEAVE TUTORIAL", "pause exit label is LEAVE TUTORIAL")
	_check(not bool(hud_dbg.get("tutorialEndVisible", true)), "end panel starts hidden")
	_eq(str(arena_node.hud._top_title()), "TUTORIAL - TRAINING GROUNDS", "HUD top title names the tutorial")
	_eq(str(arena_node.hud._pause_title()), "TUTORIAL - TRAINING GROUNDS", "pause title names the tutorial")
	_eq(str(arena_node.hud._subtitle_text()), "TRAINING GROUNDS", "HUD subtitle is TRAINING GROUNDS")

	# Pause works normally during the tutorial.
	arena_node._open_pause()
	_check(bool(arena_node._paused), "pause opens during the tutorial")
	arena_node.hud.show_pause(false)
	arena_node._resume()
	_check(not bool(arena_node._paused), "resume closes the pause")
	arena_node.hero_node.active = false

	# Step 1 - MOVE 100 px.
	var start_x: float = hero.position.x
	for i in range(90):
		arena_node.control_move(DT, 1.0, false, false)
		await physics_frame
		if bool(_tut(arena_node).get("done", false)):
			break
	_check(absf(hero.position.x - start_x) >= 100.0, "hero walked 100 px to the right (%.1f)" % absf(hero.position.x - start_x))
	_check(bool(_tut(arena_node).get("done", false)), "move step is done after 100 px")
	await _settle(arena_node)
	st = _tut(arena_node)
	_eq(str(st.get("id", "")), "jump", "move step advances to jump")
	_eq(int(st.get("step", 0)), 2, "step counter is 2")

	# Step 2 - JUMP.
	arena_node.control_move(DT, 0.0, true, false)
	await _wait_physics(2)
	_check(bool(_tut(arena_node).get("done", false)), "jump step is done when the hero is airborne")
	await _settle(arena_node)
	st = _tut(arena_node)
	_eq(str(st.get("id", "")), "attack", "jump step advances to attack")
	_check(str(st.get("text", "")).contains(_binding("primary_attack")), "attack text shows the live attack key")

	# Step 3 - ATTACK: stand next to the sparring dummy and hit it.
	var dummy: Combatant = null
	for view in arena_node.dummy_views:
		if str(view.get("role", "")) == "sparring":
			dummy = view["c"]
			break
	if dummy == null and not arena_node.dummy_views.is_empty():
		dummy = arena_node.dummy_views[0]["c"]
	_check(dummy != null, "arena has a training dummy")
	if dummy != null:
		hero.position = Vector2(dummy.position.x - 70.0, GROUND)
		hero.ground_y = GROUND
		hero.jump_velocity = 0.0
		hero.knockback_velocity = Vector2.ZERO
		hero.on_ground = true
		arena_node.hero_node.snap_to(hero.position)
		arena_node.cursor_world = dummy.center()
		var hits_before: int = dummy.hits_taken
		arena_node.control_primary(true)
		for i in range(60):
			await physics_frame
			if dummy.hits_taken > hits_before:
				break
		_check(dummy.hits_taken > hits_before, "primary attack hits the training dummy")
		_check(bool(_tut(arena_node).get("done", false)), "attack step is done after a hit")
	await _settle(arena_node)
	st = _tut(arena_node)
	_eq(str(st.get("id", "")), "ability", "attack step advances to ability")
	_check(str(st.get("text", "")).contains(_binding("use_ability")) and str(st.get("text", "")).contains(_binding("primary_attack")), "ability text shows the live ability and attack keys")

	# Step 4 - ABILITY: arm with the ability key, cast with the attack key.
	arena_node.control_toggle_ability()
	_check(bool(arena_node.ability_armed), "ability key arms the hero ability")
	if dummy != null:
		arena_node.cursor_world = dummy.center()
	arena_node.control_primary(true)
	_check(not bool(arena_node.ability_armed), "attack key casts the armed ability and disarms")
	await _wait_physics(2)
	_check(bool(_tut(arena_node).get("done", false)), "ability step is done after the cast")
	await _settle(arena_node)
	st = _tut(arena_node)
	_eq(str(st.get("id", "")), "block", "ability step advances to block")

	# Step 5 - BLOCK: hold the block input for 0.5 s. Wait until the ability
	# cast has finished (a blocking hero cannot cast).
	for i in range(90):
		if not arena_node.engine.is_casting(hero.id) and hero.can_act():
			break
		await physics_frame
	arena_node.control_block(true)
	await _wait_physics(4)
	_check(hero.is_blocking(), "hero blocks while the block input is held")
	for i in range(60):
		await physics_frame
		if bool(_tut(arena_node).get("done", false)):
			break
	arena_node.control_block(false)
	await _wait_physics(2)
	_check(bool(_tut(arena_node).get("done", false)), "block step is done after holding the block")
	await _settle(arena_node)
	st = _tut(arena_node)
	_eq(str(st.get("id", "")), "dash", "block step advances to dash")

	# Step 6 - DASH.
	hero.stats.stamina = hero.stats.max_stamina()
	hero.stamina_regen_delay = 0.0
	hero.dash_cooldown = 0.0
	arena_node.cursor_world = Vector2(hero.position.x + 120.0, GROUND - 18.0)
	arena_node.control_dash()
	await _wait_physics(1)
	_check(bool(_tut(arena_node).get("done", false)), "dash step is done after a dash")
	await _settle(arena_node)
	st = _tut(arena_node)
	_eq(str(st.get("id", "")), "interact", "dash step advances to the pedestal step")
	_check(str(st.get("text", "")).contains(_binding("interact")), "pedestal text shows the live interact key")

	# Step 7 - INTERACT: stand at a pedestal and press the interact key.
	var pedestal: Dictionary = arena_node.pedestals[0]
	hero.position = Vector2(float(pedestal["x"]), GROUND)
	hero.ground_y = GROUND
	hero.jump_velocity = 0.0
	hero.knockback_velocity = Vector2.ZERO
	hero.on_ground = true
	arena_node.hero_node.snap_to(hero.position)
	await _wait_physics(2)
	_check(bool(pedestal.get("in_range", false)), "hero stands in range of a pedestal")
	arena_node.control_interact()
	await _wait_physics(1)
	_check(bool(_tut(arena_node).get("done", false)), "pedestal step is done after taking the buff")
	await _settle(arena_node)

	# End panel after the last step.
	st = _tut(arena_node)
	_eq(str(st.get("end", "")), "complete", "last step ends the tutorial as complete")
	_eq(str(st.get("endTitle", "")), "TUTORIAL COMPLETE", "end title is TUTORIAL COMPLETE")
	_check(str(st.get("endText", "")) != "", "end panel has a completion text")
	_check(bool(arena_node.get_debug_state().get("hud", {}).get("tutorialEndVisible", false)), "arena debug reports the visible end panel")
	var hdbg: Dictionary = arena_node.hud.get_debug_state()
	_check(bool(hdbg.get("tutorialEndVisible", false)), "HUD shows the tutorial end panel")
	var ebuttons: Dictionary = hdbg.get("buttons", {})
	_check(ebuttons.has("tutorial_play") and ebuttons.has("tutorial_replay") and ebuttons.has("tutorial_menu"), "end panel shows three buttons")
	_check(not ebuttons.has("tutorial_skip"), "SKIP button hides on the end panel")
	_eq(str(ebuttons.get("tutorial_play", {}).get("text", "")), "PLAY MISSION 1", "first end button is PLAY MISSION 1")
	_eq(str(ebuttons.get("tutorial_replay", {}).get("text", "")), "REPLAY TUTORIAL", "second end button is REPLAY TUTORIAL")
	_eq(str(ebuttons.get("tutorial_menu", {}).get("text", "")), "RETURN TO MENU", "third end button is RETURN TO MENU")
	_eq(str(hdbg.get("focused", "")), "PLAY MISSION 1", "PLAY MISSION 1 takes focus on the end panel")
	_check(not bool(arena_node.hero_node.active), "hero input is frozen on the end panel")
	arena_node._open_pause()
	_check(not bool(arena_node._paused), "pause stays closed on the end panel")

	# The simulation is frozen: held movement does not move the hero.
	arena_node.control_move(DT, 1.0, false, false)
	var frozen_x: float = hero.position.x
	await _wait_physics(6)
	_near(hero.position.x, frozen_x, 0.01, "hero does not move while the end panel is open")

	# End panel buttons: PLAY MISSION 1 -> solo hero select.
	var nav: Array = []
	arena_node.navigate.connect(func(screen: String, payload: Dictionary) -> void: nav.append([screen, payload]))
	var play_btn: Button = arena_node.hud._tut_play_button
	_check(play_btn != null, "PLAY MISSION 1 button exists")
	if play_btn != null:
		play_btn.pressed.emit()
	await _wait_frames(1)
	_eq(nav.size(), 1, "PLAY MISSION 1 emits one navigation")
	if nav.size() == 1:
		_eq(str(nav[0][0]), "character_select", "PLAY MISSION 1 opens hero select")
		_eq(str((nav[0][1] as Dictionary).get("mode", "")), "solo", "PLAY MISSION 1 picks solo mode")

	# REPLAY TUTORIAL -> fresh arena, step 1, end panel hidden.
	arena_node.hud._tut_replay_button.pressed.emit()
	await _wait_frames(3)
	st = _tut(arena_node)
	_eq(str(st.get("end", "")), "", "REPLAY TUTORIAL clears the end state")
	_eq(int(st.get("step", 0)), 1, "REPLAY TUTORIAL returns to step 1")
	_eq(str(st.get("id", "")), "move", "REPLAY TUTORIAL restarts at the move step")
	_check(not bool(arena_node.hud.get_debug_state().get("tutorialEndVisible", true)), "end panel hides after replay")
	hero = arena_node.hero
	arena_node.hero_node.active = false

	# SKIP TUTORIAL -> skipped end panel at once.
	var skip_btn: Button = arena_node.hud._skip_button
	_check(skip_btn != null and skip_btn.is_visible_in_tree(), "SKIP button is visible again after replay")
	if skip_btn != null:
		skip_btn.pressed.emit()
	await _wait_frames(2)
	st = _tut(arena_node)
	_eq(str(st.get("end", "")), "skipped", "SKIP TUTORIAL ends the tutorial as skipped")
	_eq(str(st.get("endTitle", "")), "TUTORIAL SKIPPED", "skipped end title is TUTORIAL SKIPPED")
	hdbg = arena_node.hud.get_debug_state()
	_eq(str(hdbg.get("focused", "")), "PLAY MISSION 1", "PLAY MISSION 1 takes focus on the skipped panel")
	_check(not (hdbg.get("buttons", {}) as Dictionary).has("tutorial_skip"), "SKIP button hides on the skipped panel")

	# RETURN TO MENU on the skipped end panel.
	arena_node.hud._tut_menu_button.pressed.emit()
	await _wait_frames(1)
	_eq(nav.size(), 2, "RETURN TO MENU emits one navigation")
	if nav.size() == 2:
		_eq(str(nav[1][0]), "main_menu", "RETURN TO MENU goes back to the main menu")

	keep_alive.erase(arena_node)
	arena_node.queue_free()
	await _wait_frames(2)


# ---------------------------------------------------------------------------
# E. Plain arena (no tutorial)
# ---------------------------------------------------------------------------

func _section_plain_arena() -> void:
	print("-- Plain arena --")
	var plain: Node = await _setup_arena({"heroId": "archer", "heroName": "Archer"})
	var dbg: Dictionary = plain.get_debug_state()
	_check(not bool(dbg.get("tutorialMode", true)), "plain arena is not in tutorial mode")
	_check((dbg.get("tutorial", {}) as Dictionary).is_empty(), "plain arena has no tutorial state")
	var hdbg: Dictionary = dbg.get("hud", {})
	_check((hdbg.get("tutorial", {}) as Dictionary).is_empty(), "plain arena HUD has no tutorial state")
	_check(not (hdbg.get("buttons", {}) as Dictionary).has("tutorial_skip"), "plain arena HUD has no SKIP button")
	_eq(str(hdbg.get("pauseLabels", {}).get("reset", "")), "RESET ARENA", "plain arena keeps the RESET ARENA label")
	_eq(str(hdbg.get("pauseLabels", {}).get("exit", "")), "RETURN TO MENU", "plain arena keeps the RETURN TO MENU label")
	_eq(str(plain.hud._top_title()), "ARENA FLOOR 1", "plain arena top title falls back to ARENA FLOOR 1")
	_eq(str(plain.hud._pause_title()), "COMBAT ARENA", "plain arena pause title falls back to COMBAT ARENA")
	var fdbg: Dictionary = plain.get_debug_state()
	var sdbg: Dictionary = fdbg.get("hud", {})
	_check(not bool(sdbg.get("tutorialEndVisible", true)), "plain arena never shows the tutorial end panel")
	keep_alive.erase(plain)
	plain.queue_free()
	await _wait_frames(2)


func _setup_arena(payload: Dictionary) -> Node:
	var arena_node: Variant = load("res://src/arena/arena.gd").new()
	arena_node.setup(payload)
	root.add_child(arena_node)
	keep_alive.append(arena_node)
	await _wait_frames(4)
	return arena_node
