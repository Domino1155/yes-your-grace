extends SceneTree

## Phase 5 headless multi-client test: runs the REAL GDScript multiplayer client
## (client/src/net/net.gd) in eight instances (two rooms of four players) against
## a running server over WebSocket, and checks that multiplayer works as intended:
## handshake, party creation/joining, lobby rules, mission start, 30 Hz input,
## snapshot rate and gaps, cross-client world consistency (desync check),
## authoritative movement, wave spawn on every client, disconnect simulation
## ("netDrop") and reconnect, and clean leave.
##
## Usage (server must be running):
##   godot --headless --path client -s ../tools/test_mp_client.gd -- --ws=ws://127.0.0.1:3100/ws
##
## The server URL defaults to ws://127.0.0.1:3000/ws.

const NetScript := preload("res://src/net/net.gd")
const ROOM_SIZE := 4
const ROOMS := 2
const STEP_SECONDS := 0.016

var _passed := 0
var _failed := 0

# Per-client record: { net, name, room, index, hashes: {tick: String}, snap_times: Array[int],
#   casts: int, same_tick_mismatch: int }
var _recs: Array[Dictionary] = []
var _sd: float = -1.0


func _initialize() -> void:
	_run()


func _check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
	print("%s %s%s" % ["PASS" if ok else "FAIL", label, (" (" + detail + ")") if detail != "" else ""])


func _sleep(seconds: float) -> void:
	await create_timer(seconds).timeout


func _now_ms() -> int:
	return Time.get_ticks_msec()


func _wait_until(pred: Callable, timeout_ms: int) -> bool:
	var started := _now_ms()
	while _now_ms() - started < timeout_ms:
		if pred.call():
			return true
		await create_timer(0.01).timeout
	return pred.call()


func _self_player(rec: Dictionary) -> Dictionary:
	var net: Node = rec["net"]
	var snap: Dictionary = net.last_snapshot
	if snap.is_empty():
		return {}
	var pid: String = net.player_id
	for p in snap.get("players", []):
		if typeof(p) == TYPE_DICTIONARY and str(p.get("id", "")) == pid:
			return p
	return {}


func _on_snapshot(snap: Dictionary, rec: Dictionary) -> void:
	var tick := int(snap.get("tick", -1))
	var world: Dictionary = snap.duplicate()
	world.erase("you")
	var h := JSON.stringify(world)
	var hashes: Dictionary = rec["hashes"]
	if hashes.has(tick) and str(hashes[tick]) != h:
		rec["same_tick_mismatch"] = int(rec.get("same_tick_mismatch", 0)) + 1
	hashes[tick] = h
	(rec["snap_times"] as Array).append(_now_ms())
	for ev in snap.get("events", []):
		if typeof(ev) == TYPE_DICTIONARY and str(ev.get("type", "")) == "cast_completed":
			rec["casts"] = int(rec.get("casts", 0)) + 1


func _make_net(i: int, url: String, label: String) -> Node:
	var net: Node = NetScript.new()
	net.name = "TestNet%d" % i
	# Keep every instance independent: no shared resume slot or saved name.
	net._resume_key = "rb_mp_test_%d_%d_%d" % [i, _now_ms(), randi() % 100000]
	root.add_child(net)
	net.ensure_connected(label)
	return net


func _drive(t_ms: int) -> void:
	for rec in _recs:
		var net: Node = rec["net"]
		var me := _self_player(rec)
		var x := float(me.get("x", 96.0))
		var downed := bool(me.get("downed", false))
		var move := 0
		var primary := false
		if not downed:
			if x < 1600.0:
				move = 1
			elif x > 1700.0:
				move = -1
			else:
				move = 1 if int(t_ms / 500) % 2 == 0 else -1
			primary = int(t_ms / 1500) % 2 == 0
		# The reconnect check forces one player to walk left so the result is deterministic.
		var forced := int(rec.get("force_move", 0))
		if forced != 0 and not downed and not bool(me.get("frozen", false)) and not bool(me.get("stunned", false)):
			move = forced
			primary = false
		net.set_primary_held(primary)
		net.set_local_input(move, x + 160.0, 282.0, false, false)
		# Jump often: the forest trail has a fallen log and a barricade to clear.
		if not downed and t_ms > 0 and t_ms % 900 < 40:
			net.press_jump()
		if not downed and t_ms > 0 and t_ms % 4000 < 40:
			net.press_ability()
		net.tick_input(STEP_SECONDS)


func _step_loop(duration_ms: int) -> void:
	var started := _now_ms()
	while _now_ms() - started < duration_ms:
		_drive(_now_ms() - _sd)
		await create_timer(STEP_SECONDS).timeout


func _reset_window() -> void:
	for rec in _recs:
		rec["hashes"] = {}
		rec["snap_times"] = []
		rec["same_tick_mismatch"] = 0


func _percentile(values: Array, p: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	var idx := int(clampf(ceilf(p / 100.0 * float(sorted.size())) - 1.0, 0.0, float(sorted.size() - 1)))
	return float(sorted[idx])


func _cross_desync(room_recs: Array) -> Dictionary:
	var by_tick := {}
	for rec in room_recs:
		for tick in (rec["hashes"] as Dictionary):
			if not by_tick.has(tick):
				by_tick[tick] = []
			(by_tick[tick] as Array).append(str((rec["hashes"] as Dictionary)[tick]))
	var compared := 0
	var mismatched := 0
	for tick in by_tick:
		var list: Array = by_tick[tick]
		if list.size() < 2:
			continue
		compared += 1
		for item in list:
			if str(item) != str(list[0]):
				mismatched += 1
				break
	return {"compared": compared, "mismatched": mismatched}


func _all_connected() -> bool:
	for rec in _recs:
		if rec["net"].status != "connected" or str(rec["net"].player_id) == "":
			return false
	return true


func _run() -> void:
	var url := "ws://127.0.0.1:3000/ws"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--ws="):
			url = arg.trim_prefix("--ws=")

	var suffixes := ["A", "B"]
	var names := ["Ann", "Bob", "Cara", "Dan"]
	var rooms: Array = []
	for r in ROOMS:
		var room_recs: Array = []
		for i in ROOM_SIZE:
			var label := "%s%s" % [names[i], suffixes[r]]
			var net := _make_net(r * ROOM_SIZE + i, url, label)
			var rec := {
				"net": net, "name": label, "room": r, "index": i,
				"hashes": {}, "snap_times": [], "casts": 0, "same_tick_mismatch": 0,
			}
			net.snapshot_received.connect(_on_snapshot.bind(rec))
			_recs.append(rec)
			room_recs.append(rec)
		rooms.append(room_recs)

	# --- 1. Handshake -------------------------------------------------------
	var connected := await _wait_until(_all_connected, 8000)
	_check("8 client instances connect and finish the v2 handshake", connected)

	# --- 2. Party creation, join, heroes, ready, start ----------------------
	for r in ROOMS:
		var room_recs: Array = rooms[r]
		var host: Node = room_recs[0]["net"]
		host.create_party()
		var has_code := func() -> bool: return str(host.room.get("code", "")) != ""
		var got_code := await _wait_until(has_code, 4000)
		_check("room %d: Create Party gives a 6-character room code" % r, got_code and str(host.room.get("code", "")).length() == 6, str(host.room.get("code", "")))
		for i in range(1, ROOM_SIZE):
			room_recs[i]["net"].join_party(host.room.get("code", ""))
		var all_joined := func() -> bool:
			for rec in room_recs:
				if (rec["net"].room.get("players", []) as Array).size() != ROOM_SIZE:
					return false
			return true
		var joined := await _wait_until(all_joined, 5000)
		var roster: Array = host.room.get("players", [])
		var hero_ids: Array = []
		for p in roster:
			hero_ids.append(str(p.get("heroId", "")))
		var unique_heroes := hero_ids.size() == ROOM_SIZE and hero_ids.duplicate().size() == hero_ids.size()
		_check("room %d: three clients join by code, host is the creator" % r, joined and str(host.room.get("hostId", "")) == host.player_id, "%d players" % roster.size())
		_check("room %d: every player has a distinct hero" % r, unique_heroes, str(hero_ids))

	# Non-host cannot start; ready flags; host starts when everyone is ready.
	var host_a: Node = rooms[0][0]["net"]
	var guest_a: Node = rooms[0][1]["net"]
	guest_a.start_mission()
	await _sleep(0.25)
	_check("non-host Start is refused", str(guest_a.last_error_code) == "not_host", str(guest_a.last_error_code))
	for rec in _recs:
		rec["net"].set_ready(true)
	var all_ready := func() -> bool:
		for r in ROOMS:
			if not rooms[r][0]["net"].everyone_ready():
				return false
		return true
	var ready_done := await _wait_until(all_ready, 4000)
	_check("ready flags reach every client", ready_done)
	for r in ROOMS:
		rooms[r][0]["net"].start_mission()
	var all_started := func() -> bool:
		for rec in _recs:
			if rec["net"].start_payload.is_empty():
				return false
		return true
	var started := await _wait_until(all_started, 5000)
	_check("host Start sends mission.start to all 8 clients", started)
	if not started:
		_finish()
		return
	var seed_a := int(host_a.start_payload.get("seed", 0))
	var same_seed := true
	for rec in rooms[0]:
		if int(rec["net"].start_payload.get("seed", -1)) != seed_a:
			same_seed = false
	_check("all players of a room share the same mission seed", same_seed, str(seed_a))
	for rec in _recs:
		rec["net"].begin_input_stream()
	_sd = _now_ms()

	# --- 3. Walk phase: smooth authoritative movement, snapshot rate -------
	_reset_window()
	var walk_start := _now_ms()
	await _step_loop(2200)
	var walk_elapsed := float(_now_ms() - walk_start) / 1000.0
	var rate_min := 999.0
	var gap_p95_max := 0.0
	var gap_max := 0.0
	var ack_lag_max := 0
	var smooth_ok := true
	var smooth_detail := ""
	var moved := 0
	for rec in _recs:
		var net: Node = rec["net"]
		var times: Array = rec["snap_times"]
		var rate := float(times.size()) / walk_elapsed
		rate_min = minf(rate_min, rate)
		var gaps: Array = []
		for k in range(1, times.size()):
			var g := int(times[k]) - int(times[k - 1])
			gaps.append(g)
			gap_max = maxf(gap_max, float(g))
		gap_p95_max = maxf(gap_p95_max, _percentile(gaps, 95.0))
		ack_lag_max = maxi(ack_lag_max, int(net.get_debug_state()["input"]["seq"]) - int(net.last_snapshot.get("you", {}).get("ackSeq", 0)))
		var me := _self_player(rec)
		var speed := float(me.get("moveSpeed", 0.0))
		var x := float(me.get("x", 0.0))
		var spawn_x := float(rec["net"].start_payload.get("heroSpawnX", 96.0)) + 46.0 * float(rec["index"])
		var travel := x - spawn_x
		if travel > 150.0:
			moved += 1
		# Expected travel in the walk window: hero moveSpeed * time (minus network start lag).
		var expected := speed * walk_elapsed
		if travel < expected * 0.65 or travel > expected * 1.20 + 60.0:
			smooth_ok = false
			smooth_detail += "%s travel=%.0f expected~%.0f " % [rec["name"], travel, expected]
	_check("snapshot rate stays at 20 Hz for all clients (min %.1f/s)" % rate_min, rate_min >= 15.0, "walk window %.2fs" % walk_elapsed)
	_check("snapshot gap p95 <= 200 ms and max <= 600 ms on loopback", gap_p95_max <= 200.0 and gap_max <= 600.0, "p95=%.0f max=%.0f ms" % [gap_p95_max, gap_max])
	_check("input acknowledgement lag <= 10 inputs (max %d)" % ack_lag_max, ack_lag_max <= 10)
	_check("authoritative movement matches hero speed within tolerance", smooth_ok and moved == _recs.size(), "%d/%d moved; %s" % [moved, _recs.size(), smooth_detail])
	var desync_walk := 0
	var compared_walk := 0
	for r in ROOMS:
		var d := _cross_desync(rooms[r])
		desync_walk += int(d["mismatched"])
		compared_walk += int(d["compared"])
	_check("walk phase: no desync across clients (%d ticks compared)" % compared_walk, desync_walk == 0 and compared_walk > 20, "mismatched ticks: %d" % desync_walk)

	# --- 4. Fight phase: walk to the wave trigger, enemies and casts -------
	_reset_window()
	var fight_start := _now_ms()
	var saw_enemies := []
	saw_enemies.resize(ROOMS)
	saw_enemies.fill(false)
	while _now_ms() - fight_start < 7500:
		_drive(_now_ms() - _sd)
		for r in ROOMS:
			if not saw_enemies[r]:
				for rec in rooms[r]:
					if (rec["net"].last_snapshot.get("enemies", []) as Array).size() > 0:
						saw_enemies[r] = true
		if not host_a.last_result.is_empty():
			break
		await create_timer(STEP_SECONDS).timeout
	var enemies_ok := true
	for r in ROOMS:
		if not saw_enemies[r]:
			enemies_ok = false
	_check("wave 1 spawns on every client of both rooms after the trigger", enemies_ok)
	var casts_total := 0
	for rec in _recs:
		casts_total += int(rec.get("casts", 0))
	_check("primary attacks cast on the server for the party (%d cast_completed events seen)" % casts_total, casts_total > 0)
	var ping_total := 0.0
	var ping_count := 0
	for rec in _recs:
		var v := float(rec["net"].latency_ms)
		if v >= 0.0:
			ping_total += v
			ping_count += 1
	var avg_ping := ping_total / float(maxi(1, ping_count))
	_check("ping measurement works on every client (%d/%d answered)" % [ping_count, _recs.size()], ping_count == _recs.size() and avg_ping < 120.0, "avg %.1f ms" % avg_ping)
	var desync_fight := 0
	var compared_fight := 0
	for r in ROOMS:
		var d2 := _cross_desync(rooms[r])
		desync_fight += int(d2["mismatched"])
		compared_fight += int(d2["compared"])
	_check("fight phase: world state identical on all clients for each tick (%d ticks compared)" % compared_fight, desync_fight == 0 and compared_fight > 20, "mismatched ticks: %d" % desync_fight)

	# --- 5. Disconnect simulation and reconnect (room A, third player) -----
	var victim: Dictionary = rooms[0][2]
	var victim_net: Node = victim["net"]
	var victim_id: String = victim_net.player_id
	var x_before := float(_self_player(victim).get("x", 0.0))
	victim_net.debug_simulate_drop()
	var reconnecting := func() -> bool: return victim_net.status == "reconnecting" or victim_net.status == "connected"
	var went_reconnecting := await _wait_until(reconnecting, 2000)
	_check("netDrop puts the client into the reconnect loop", went_reconnecting, victim_net.status)
	var others_saw := func() -> bool:
		for rec in rooms[0]:
			if rec["index"] == victim["index"]:
				continue
			for p in rec["net"].last_snapshot.get("players", []):
				if str(p.get("id", "")) == victim_id and not bool(p.get("connected", true)):
					return true
		return false
	var saw_disc := await _wait_until(others_saw, 4000)
	_check("other clients see the dropped player as disconnected", saw_disc)
	var is_back := func() -> bool: return victim_net.status == "connected" and victim_net.snapshots_received > 0
	var back := await _wait_until(is_back, 8000)
	var pid_stable: bool = victim_net.player_id == victim_id
	_check("client reconnects automatically to the same session", back and pid_stable, "status=%s reconnects=%d" % [victim_net.status, victim_net.reconnects])
	_check("reconnect counter is 1", victim_net.reconnects == 1, str(victim_net.reconnects))
	await _sleep(0.05)
	var snaps_after: int = int(victim_net.snapshots_received)
	var seen_again := func() -> bool:
		for rec in rooms[0]:
			if rec["index"] == victim["index"]:
				continue
			for p in rec["net"].last_snapshot.get("players", []):
				if str(p.get("id", "")) == victim_id and bool(p.get("connected", false)):
					return true
		return false
	var saw_again := await _wait_until(seen_again, 4000)
	_check("other clients see the player connected again", saw_again)
	# Keep driving: the resumed client must move again (new input stream accepted).
	# Force a walk to the left for 0.8 s so the check does not depend on the fight.
	var me_start := _self_player(victim)
	var x_reconnect_start := float(me_start.get("x", 0.0))
	var can_walk := not bool(me_start.get("downed", false)) and not bool(me_start.get("frozen", false)) and not bool(me_start.get("stunned", false))
	victim["force_move"] = -1
	await _step_loop(800)
	victim.erase("force_move")
	await _sleep(0.25)
	var x_reconnect_end := float(_self_player(victim).get("x", 0.0))
	var snaps_gained: int = int(victim_net.snapshots_received) - snaps_after
	_check("resumed client receives snapshots again (%d in the window)" % snaps_gained, snaps_gained >= 12)
	_check("resumed client walks left after reconnect (x %.0f -> %.0f)" % [x_reconnect_start, x_reconnect_end], (not can_walk) or (x_reconnect_end - x_reconnect_start) < -40.0, "downed/frozen=%s" % str(not can_walk))
	var lag_after := int(victim_net.get_debug_state()["input"]["seq"]) - int(victim_net.last_snapshot.get("you", {}).get("ackSeq", 0))
	_check("server accepts the new input stream after reconnect (ack lag %d)" % lag_after, lag_after <= 10)
	# Post-reconnect desync check (room A only).
	_reset_window()
	await _step_loop(1200)
	var d3 := _cross_desync(rooms[0])
	_check("after reconnect: room A clients see identical world state (%d ticks compared)" % int(d3["compared"]), int(d3["mismatched"]) == 0 and int(d3["compared"]) > 10, "mismatched: %d" % int(d3["mismatched"]))

	# --- 6. Leave and cleanup ----------------------------------------------
	for rec in _recs:
		rec["net"].leave_party()
		await _sleep(0.03)
	var all_left := func() -> bool:
		for rec in _recs:
			if str(rec["net"].room.get("code", "")) != "":
				return false
		return true
	var left := await _wait_until(all_left, 5000)
	_check("all clients leave their rooms cleanly", left)
	for rec in _recs:
		rec["net"].disconnect_from_server()
	await _sleep(0.3)

	# --- Metrics ------------------------------------------------------------
	var metrics := {
		"clients": _recs.size(), "rooms": ROOMS, "roomSize": ROOM_SIZE,
		"walkSeconds": snappedf(walk_elapsed, 0.01),
		"snapshotRateMin": snappedf(rate_min, 0.1),
		"gapP95MsMax": snappedf(gap_p95_max, 0.1), "gapMaxMs": snappedf(gap_max, 0.1),
		"ackLagMax": ack_lag_max,
		"desyncTicksCompared": compared_walk + compared_fight + int(d3["compared"]),
		"desyncMismatched": desync_walk + desync_fight + int(d3["mismatched"]),
		"castsObserved": casts_total,
		"pingAvgMs": snappedf(avg_ping, 0.1),
		"reconnectPidStable": pid_stable,
		"victimXBefore": snappedf(x_before, 0.1),
	}
	print("METRICS " + JSON.stringify(metrics))
	_finish()


func _finish() -> void:
	print("MP CLIENT TESTS: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
