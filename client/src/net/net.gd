extends Node

## Phase 5 online multiplayer client (autoload "Net").
##
## One WebSocketPeer connection to the authoritative Node.js server speaking
## protocol v2 (`realmbreakers.v2`) on the same /ws endpoint as the Phase 0
## proof. This autoload only moves messages: screens (multiplayer menu, lobby,
## mp_mission) read state from here and call the request methods. It is
## headless-safe: no connection is opened until a screen asks for one.

signal connection_changed
signal welcome_received(info: Dictionary)
signal room_state_changed(room: Dictionary)
signal room_closed(reason: String, message: String)
signal room_list_received(rooms: Array)
signal mission_started(start: Dictionary)
signal snapshot_received(snap: Dictionary)
signal mission_result_received(result: Dictionary)
signal mission_next_status_received(status: Dictionary)
signal weekly_best_received(weekly: Dictionary)
signal server_error(code: String, message: String)

const WS_SUBPROTOCOL := "realmbreakers.v2"
const PROTOCOL_VERSION := 2
const CLIENT_LABEL := "realmbreakers-godot-0.6.0"
const CONNECT_TIMEOUT_MSEC := 10_000
const HANDSHAKE_TIMEOUT_MSEC := 6_000
const PING_INTERVAL_SECONDS := 2.0
const RECONNECT_INTERVAL_SECONDS := 0.8
## Covers the 45 s server reconnect grace (plus margin). After the grace the
## server drops the old session; the first reconnect after that rejoins the
## running mission as a drop-in player with the saved room code.
const RECONNECT_WINDOW_SECONDS := 55.0
const INPUT_RATE := 30.0
const RESUME_STORAGE_KEY := "rb_resume_v2"
## Per-tab room memory: { code, heroId } for a mid-mission rejoin.
const ROOM_STORAGE_KEY := "rb_room_v2"

# Connection state visible to the UI.
var status := "offline"          # offline | connecting | connected | reconnecting
var status_detail := ""
var player_id := ""
var resume_token := ""
var display_name := ""
var _resume_key := RESUME_STORAGE_KEY
## Resume token that was sent in the hello of this connection.
var _hello_resume_token := ""
## True while an automatic drop-in room.join (saved room code) is waiting for its answer.
var _rejoin_pending := false
## Short message for the next screen after a failed rejoin or a lost connection.
var last_notice := ""
var server_info: Dictionary = {}
var latency_ms := -1.0

# Room / mission state (authoritative copies of the last server messages).
var room: Dictionary = {}
## Phase 10: last "find a party" list (room.list answer) and the lobby CPU companions.
var room_list: Array = []
var start_payload: Dictionary = {}
var last_snapshot: Dictionary = {}
var last_result: Dictionary = {}
var last_next_status: Dictionary = {}
var weekly_best: Dictionary = {}  # last leaderboard.weekly answer (this week's best-time list)
var next_confirm_sent: bool = false
var last_error_code := ""
var last_error_message := ""
var snapshots_received := 0
var events_received := 0
var reconnects := 0
## True when the last welcome was a session resume (page reload / reconnect
## into a room). Cleared by App after the mission routing decision.
var resumed := false

var _socket: WebSocketPeer = null
var _want_connection := false
var _hello_sent := false
var _welcome_received := false
var _closing_by_user := false
var _connect_started_msec := 0
var _opened_msec := 0
var _reconnect_timer := 0.0
var _reconnect_started_msec := 0
var _ping_timer := 0.0
var _ping_seq := 0
var _ping_sent_ms: Dictionary = {}
var _is_web := false

# Local input stream for the running mission.
var _input_seq := 0
var _move := 0
var _aim_x := 0.0
var _aim_y := 0.0
var _revive := false
var _interact_held := false
var _interact_pending := false
var _crouch_held := false
var _block_held := false
var _input_sends := 0
var _primary_held := false
var _edge_jump := false
var _edge_primary := false
var _edge_ability := false
# Aim point that travels with the queued ability press edge (phone / tablet touch aim).
var _ability_aim := Vector2.ZERO
var _ability_aim_set := false
# Last input packet sent (debug state): aim and ability press edge it carried.
var _last_sent_aim_x := 0.0
var _last_sent_aim_y := 0.0
var _last_sent_ability := false
var _edge_potion := false
var _edge_dash := false
var _send_accum := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_is_web = OS.has_feature("web")
	display_name = _load_saved_name()
	# ?name=... pages (multiplayer test grid) keep separate resume slots per iframe.
	var url_name := _url_param("name").strip_edges().substr(0, 12)
	if not url_name.is_empty():
		var safe := ""
		for i in url_name.length():
			var ch := url_name[i].to_lower()
			if "abcdefghijklmnopqrstuvwxyz0123456789".contains(ch):
				safe += ch
		if not safe.is_empty():
			_resume_key = RESUME_STORAGE_KEY + "_" + safe
	# A page refresh in the same browser tab resumes the previous session (party / mission).
	resume_token = load_tab_resume_token()


func _process(delta: float) -> void:
	if _socket == null:
		if _want_connection and status == "reconnecting":
			_tick_reconnect(delta)
		return
	_socket.poll()
	var state := _socket.get_ready_state()
	match state:
		WebSocketPeer.STATE_CONNECTING:
			if Time.get_ticks_msec() - _connect_started_msec > CONNECT_TIMEOUT_MSEC:
				_handle_socket_failure("Connection attempt timed out.")
		WebSocketPeer.STATE_OPEN:
			if _opened_msec == 0:
				_opened_msec = Time.get_ticks_msec()
				_on_open()
			if _socket == null:
				return
			_drain_packets()
			if _socket == null:
				return
			if not _welcome_received and Time.get_ticks_msec() - _opened_msec > HANDSHAKE_TIMEOUT_MSEC:
				_handle_socket_failure("Server did not answer the handshake in time.")
				return
			_tick_pings(delta)
		WebSocketPeer.STATE_CLOSING:
			pass
		WebSocketPeer.STATE_CLOSED:
			_handle_socket_failure("Connection closed.")


# ---------------------------------------------------------------------------
# Connection lifecycle
# ---------------------------------------------------------------------------

func _resolve_ws_url() -> String:
	if _is_web:
		var resolved: Variant = JavaScriptBridge.eval(
			"(() => {" +
			"  const query = new URLSearchParams(window.location.search);" +
			"  const custom = query.get('ws');" +
			"  if (custom && (custom.startsWith('wss://') || custom.startsWith('ws://'))) return custom;" +
			"  return window.location.origin.replace(/^http/, 'ws') + '/ws';" +
			"})()",
			true
		)
		return str(resolved) if resolved != null else ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--ws="):
			return argument.trim_prefix("--ws=")
	return "ws://127.0.0.1:3000/ws"


## Opens the connection (idempotent). `player_name` is sent in the handshake.
func ensure_connected(player_name: String = "") -> void:
	if player_name.strip_edges() != "":
		display_name = player_name.strip_edges()
		_save_name(display_name)
	if status == "connected" or status == "connecting":
		connection_changed.emit()
		return
	_want_connection = true
	_closing_by_user = false
	reconnects = 0
	status = "connecting"
	status_detail = "Connecting to the game server..."
	_open_socket()
	connection_changed.emit()


func _open_socket() -> void:
	var url := _resolve_ws_url()
	if url.is_empty():
		_set_failure("Could not resolve the game server URL.")
		return
	if _socket != null:
		_socket.close(1000, "reconnect")
	_hello_resume_token = resume_token
	_socket = WebSocketPeer.new()
	_socket.supported_protocols = PackedStringArray([WS_SUBPROTOCOL])
	if not _is_web:
		# Browsers send the Origin header automatically. Native and headless builds
		# must set it so servers with an origin allow-list accept the upgrade.
		var origin := OS.get_environment("RB_WS_ORIGIN")
		if origin.is_empty():
			origin = "http://localhost:3000"
		_socket.handshake_headers = PackedStringArray(["Origin: " + origin])
	_hello_sent = false
	_welcome_received = false
	_opened_msec = 0
	_connect_started_msec = Time.get_ticks_msec()
	var err := _socket.connect_to_url(url)
	if err != OK:
		_set_failure("Could not open the connection (%s)." % error_string(err))


## Phase 7: the stable profile key from the `Profile` autoload. The autoload is
## looked up in the scene tree at runtime so this script can also be preloaded
## by headless tools scripts (which live outside res://).
func _profile_key() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return ""
	var profile_node: Node = tree.root.get_node_or_null("Profile")
	if profile_node != null and profile_node.has_method("profile_key"):
		return str(profile_node.call("profile_key"))
	return ""


func _on_open() -> void:
	var selected := _socket.get_selected_protocol()
	if selected != WS_SUBPROTOCOL:
		_handle_socket_failure("Server selected an unexpected protocol '%s'." % selected)
		return
	var hello := {
		"type": "hello",
		"protocol": PROTOCOL_VERSION,
		"name": display_name,
		"client": CLIENT_LABEL,
	}
	if not resume_token.is_empty():
		hello["resume"] = resume_token
	# Phase 7: stable key so the server loads and saves this player's profile.
	var profile_key := _profile_key()
	if not profile_key.is_empty():
		hello["profileKey"] = profile_key
	_hello_sent = _send_json(hello)
	if not _hello_sent:
		_handle_socket_failure("Could not send the handshake.")


func _set_failure(detail: String) -> void:
	_want_connection = false
	status = "offline"
	status_detail = detail
	if _socket != null:
		_socket.close(1000, "failed")
		_socket = null
	connection_changed.emit()


## Socket dropped or failed. Inside a party/mission we retry with the resume token;
## outside a party the connection simply closes.
func _handle_socket_failure(detail: String) -> void:
	if _socket != null:
		_socket.close(1000, "closed")
		_socket = null
	_opened_msec = 0
	if _closing_by_user or not _want_connection:
		status = "offline"
		status_detail = ""
		connection_changed.emit()
		return
	if not room.is_empty() or not start_payload.is_empty():
		# The retry window starts with the first failure; failed retries inside the
		# window must not push the deadline out again.
		if status != "reconnecting":
			_reconnect_started_msec = Time.get_ticks_msec()
			_reconnect_timer = 0.0
		status = "reconnecting"
		status_detail = "Connection lost. Reconnecting..."
		connection_changed.emit()
		return
	_want_connection = false
	status = "offline"
	status_detail = detail
	connection_changed.emit()


func _tick_reconnect(delta: float) -> void:
	if Time.get_ticks_msec() - _reconnect_started_msec > int(RECONNECT_WINDOW_SECONDS * 1000.0):
		var had_room := not room.is_empty() or not start_payload.is_empty()
		var failed_detail := "Could not reconnect to the game server."
		_set_failure(failed_detail)
		if had_room:
			# Back to the party menu. After the reconnect window the old session is
			# gone: forget the resume token and the saved room so the next connection
			# (menu entry, invite link or page reload) cannot rejoin the player into
			# the running mission without pressing JOIN PARTY.
			_rejoin_pending = false
			resume_token = ""
			_hello_resume_token = ""
			clear_tab_resume_token()
			_clear_room_meta()
			last_notice = "Connection lost. Press JOIN PARTY and enter the room code to rejoin."
			room = {}
			start_payload = {}
			last_result = {}
			last_next_status = {}
			room_closed.emit("connection_lost", last_notice)
		return
	_reconnect_timer -= delta
	if _reconnect_timer <= 0.0:
		_reconnect_timer = RECONNECT_INTERVAL_SECONDS
		reconnects += 1
		_open_socket()


## Test hook: simulates a network interruption. The socket closes without leaving
## the party, so the normal reconnect logic resumes the session with the token.
func debug_simulate_drop() -> void:
	if status != "connected":
		return
	_handle_socket_failure("simulated network drop")
	_reconnect_timer = 1.0


## Leaves the online session completely (back to the main menu).
func disconnect_from_server() -> void:
	_want_connection = false
	_closing_by_user = true
	if _socket != null:
		_socket.close(1000, "bye")
		_socket = null
	status = "offline"
	status_detail = ""
	player_id = ""
	resumed = false
	resume_token = ""
	_hello_resume_token = ""
	_rejoin_pending = false
	clear_tab_resume_token()
	_clear_room_meta()
	room = {}
	start_payload = {}
	last_snapshot = {}
	last_result = {}
	last_next_status = {}
	next_confirm_sent = false
	_opened_msec = 0
	connection_changed.emit()


func _tick_pings(delta: float) -> void:
	if not _welcome_received:
		return
	_ping_timer -= delta
	if _ping_timer <= 0.0:
		_ping_timer = PING_INTERVAL_SECONDS
		_ping_seq += 1
		_ping_sent_ms[_ping_seq] = Time.get_ticks_msec()
		_send_json({"type": "ping", "seq": _ping_seq, "clientTime": int(Time.get_unix_time_from_system() * 1000.0)})


func _send_json(message: Dictionary) -> bool:
	if _socket == null or _socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return false
	return _socket.send_text(JSON.stringify(message)) == OK


# ---------------------------------------------------------------------------
# Incoming messages
# ---------------------------------------------------------------------------

func _drain_packets() -> void:
	while _socket != null and _socket.get_available_packet_count() > 0:
		var packet := _socket.get_packet()
		var text := packet.get_string_from_utf8()
		var parsed: Variant = JSON.parse_string(text)
		if typeof(parsed) != TYPE_DICTIONARY:
			continue
		_handle_message(parsed as Dictionary)


func _handle_message(msg: Dictionary) -> void:
	match str(msg.get("type", "")):
		"welcome":
			var was_resuming := not _hello_resume_token.is_empty()
			var had_room := not room.is_empty() or not start_payload.is_empty()
			player_id = str(msg.get("playerId", ""))
			resumed = bool(msg.get("resumed", false))
			resume_token = str(msg.get("resumeToken", resume_token))
			server_info = msg.get("server", {})
			display_name = str(msg.get("displayName", display_name))
			_welcome_received = true
			status = "connected"
			status_detail = ""
			_ping_timer = 0.0
			if bool(server_info.get("multiplayer", true)):
				_save_resume_token(resume_token)
			connection_changed.emit()
			welcome_received.emit(msg)
			# Mid-mission rejoin: the old session is gone (grace ended or the page
			# was reloaded outside it). Join the running mission again with the
			# saved room code; the server places the hero next to the party.
			if not resumed and (was_resuming or had_room):
				_attempt_rejoin()
		"pong":
			var seq := int(msg.get("seq", -1))
			if _ping_sent_ms.has(seq):
				latency_ms = float(Time.get_ticks_msec() - int(_ping_sent_ms[seq]))
				_ping_sent_ms.erase(seq)
		"error":
			last_error_code = str(msg.get("code", ""))
			last_error_message = str(msg.get("message", ""))
			if _rejoin_pending:
				# The saved room cannot be rejoined (ended, full or finished).
				_rejoin_pending = false
				last_notice = last_error_message if last_error_message != "" else "Could not rejoin the party."
				room = {}
				start_payload = {}
				last_result = {}
				last_next_status = {}
				_clear_room_meta()
				room_closed.emit("rejoin_failed", last_notice)
			server_error.emit(last_error_code, last_error_message)
		"room.state":
			room = msg.get("room", {})
			_rejoin_pending = false
			_save_room_meta()
			room_state_changed.emit(room)
		"room.closed":
			_rejoin_pending = false
			_clear_room_meta()
			room = {}
			start_payload = {}
			last_result = {}
			last_next_status = {}
			weekly_best = {}
			next_confirm_sent = false
			room_closed.emit(str(msg.get("reason", "")), str(msg.get("message", "")))
		"room.list":
			room_list = msg.get("rooms", [])
			room_list_received.emit(room_list)
		"mission.start":
			start_payload = msg
			last_result = {}
			last_next_status = {}
			weekly_best = {}
			next_confirm_sent = false
			last_snapshot = {}
			snapshots_received = 0
			events_received = 0
			_input_seq = 0
			_clear_edges()
			mission_started.emit(msg)
		"snapshot":
			last_snapshot = msg
			snapshots_received += 1
			events_received += (msg.get("events", []) as Array).size()
			snapshot_received.emit(msg)
		"mission.result":
			last_result = msg
			next_confirm_sent = false
			mission_result_received.emit(msg)
		"mission.next_status":
			last_next_status = msg
			mission_next_status_received.emit(msg)
		"leaderboard.weekly":
			weekly_best = msg
			weekly_best_received.emit(msg)
		_:
			pass


# ---------------------------------------------------------------------------
# Requests
# ---------------------------------------------------------------------------

func create_party() -> void:
	last_error_code = ""
	last_error_message = ""
	_send_json({"type": "room.create"})


func join_party(code: String) -> void:
	last_error_code = ""
	last_error_message = ""
	_send_json({"type": "room.join", "code": code.strip_edges().to_upper()})


func leave_party() -> void:
	_send_json({"type": "room.leave"})


func select_hero(hero_id: String) -> void:
	_send_json({"type": "lobby.selectHero", "heroId": hero_id})


func set_ready(ready: bool) -> void:
	_send_json({"type": "lobby.ready", "ready": ready})


func start_mission() -> void:
	_send_json({"type": "lobby.start"})


## Phase 10: ask the server for the open lobby parties that have a free seat.
func request_room_list() -> void:
	if status != "connected":
		return
	_send_json({"type": "room.list"})


## Replay rewards: ask the server for this week's best-time list (best time
## first). An empty mission id asks for the default mission (Mission 1); an
## empty hero id lists all heroes. The answer arrives as `weekly_best_received`.
func request_weekly_best(mission_id: String = "", hero_id: String = "") -> void:
	if status != "connected":
		return
	var msg := {"type": "leaderboard.get"}
	if mission_id != "":
		msg["missionId"] = mission_id
	if hero_id != "":
		msg["heroId"] = hero_id
	_send_json(msg)


## Phase 10: the host adds a CPU companion to the next empty seat. An empty
## hero id lets the server pick the next free hero.
func add_cpu(hero_id: String = "") -> void:
	var msg := {"type": "lobby.addCpu"}
	if hero_id != "":
		msg["heroId"] = hero_id
	_send_json(msg)


## Phase 10: the host removes a CPU companion from the party.
func remove_cpu(cpu_id: String) -> void:
	if not is_in_room():
		return
	_send_json({"type": "lobby.removeCpu", "cpuId": cpu_id})


func retry_mission() -> void:
	_send_json({"type": "mission.retry"})


## Phase 6: confirm NEXT MISSION on the result screen (multiplayer). The server
## answers with mission.next_status; the next mission loads only when every
## connected player has confirmed. A repeated press is a no-op while a confirm
## is already pending/sent.
func confirm_next_mission() -> bool:
	if not is_in_room():
		return false
	if next_confirm_sent:
		return false
	next_confirm_sent = true
	_send_json({"type": "mission.next_confirm"})
	return true


## Boss arrival cutscene: tells the server this player is ready for the boss
## fight. The server holds the boss while the cutscene video plays and starts
## the fight when every connected player has confirmed (mission.boss_cutscene).
func send_boss_cutscene_done() -> void:
	if not is_in_room():
		return
	_send_json({"type": "mission.boss_cutscene"})


func allow_next_confirm() -> void:
	next_confirm_sent = false


func is_in_room() -> bool:
	return not room.is_empty()


func is_host() -> bool:
	return not room.is_empty() and str(room.get("hostId", "")) == player_id


func local_player() -> Dictionary:
	if room.is_empty():
		return {}
	for entry in room.get("players", []):
		if entry is Dictionary and str((entry as Dictionary).get("id", "")) == player_id:
			return entry
	return {}


func everyone_ready() -> bool:
	if room.is_empty():
		return false
	var players: Array = room.get("players", [])
	if players.is_empty():
		return false
	for entry in players:
		var p: Dictionary = entry
		if not bool(p.get("ready", false)) or not bool(p.get("connected", false)):
			return false
	return true


func invite_code() -> String:
	return str(room.get("code", ""))


func invite_url() -> String:
	var code := invite_code()
	if code.is_empty():
		return ""
	if _is_web:
		var resolved: Variant = JavaScriptBridge.eval(
			"window.location.origin + window.location.pathname + '?room=%s'" % code,
			true
		)
		if resolved != null:
			return str(resolved)
	return "http://localhost:3000/?room=%s" % code


func copy_to_clipboard(text: String) -> bool:
	if _is_web:
		JavaScriptBridge.eval(
			"(function(){try{if(navigator.clipboard&&navigator.clipboard.writeText){navigator.clipboard.writeText(%s);}else{var t=document.createElement('textarea');t.value=%s;document.body.appendChild(t);t.select();document.execCommand('copy');document.body.removeChild(t);}}catch(e){}})();"
			% [JSON.stringify(text), JSON.stringify(text)],
			true
		)
		return true
	DisplayServer.clipboard_set(text)
	return true


## Room code from an invitation URL (?room=CODE) or "" when absent.
static func invited_room_code() -> String:
	if OS.has_feature("web"):
		var resolved: Variant = JavaScriptBridge.eval(
			"(function(){try{var c=new URLSearchParams(window.location.search).get('room');return c?String(c).toUpperCase():'';}catch(e){return '';}})()",
			true
		)
		var code := str(resolved) if resolved != null else ""
		return code.strip_edges().to_upper().substr(0, 6)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--room="):
			return argument.trim_prefix("--room=").strip_edges().to_upper().substr(0, 6)
	return ""


# ---------------------------------------------------------------------------
# Input stream (local player -> server, 30 Hz)
# ---------------------------------------------------------------------------

func begin_input_stream() -> void:
	_input_seq = 0
	_send_accum = 0.0
	_interact_pending = false
	_primary_held = false
	_clear_edges()


func _clear_edges() -> void:
	_edge_jump = false
	_edge_primary = false
	_edge_ability = false
	_ability_aim_set = false
	_edge_dash = false
	_edge_potion = false


## Called every frame by the mission view. `interact_held` is the held state of
## the Interact input (rising edge latched via press_interact()).
func set_local_input(move: int, aim_x: float, aim_y: float, revive_held: bool, interact_held: bool, crouch_held: bool = false, block_held: bool = false) -> void:
	_move = clampi(move, -1, 1)
	_aim_x = aim_x
	_aim_y = aim_y
	_revive = revive_held
	_interact_held = interact_held
	_crouch_held = crouch_held
	_block_held = block_held


func press_jump() -> void:
	_edge_jump = true


func press_primary() -> void:
	_edge_primary = true


## Held state of the Primary Attack input. The server casts Primary on every tick it
## is set, gated by the weapon cooldown, so holding the button keeps attacking.
func set_primary_held(held: bool) -> void:
	_primary_held = held


func press_ability() -> void:
	_edge_ability = true
	_ability_aim_set = false


## Ability press with an explicit aim point: the next input packet carries this aim
## together with the ability press edge (phone / tablet touch aim, see Touch.aim_for).
func press_ability_at(aim: Vector2) -> void:
	_edge_ability = true
	_ability_aim = aim
	_ability_aim_set = true


## Shift: dash toward the cursor (press edge; spends stamina on the server).
func press_dash() -> void:
	_edge_dash = true


func press_potion() -> void:
	_edge_potion = true


func press_interact() -> void:
	_interact_pending = true


func tick_input(delta: float) -> void:
	_send_accum += delta
	var step := 1.0 / INPUT_RATE
	if _send_accum < step - 0.0001:
		return
	_send_accum = fmod(_send_accum, step)
	if status != "connected" or start_payload.is_empty():
		return
	_input_seq += 1
	var aim_x := _ability_aim.x if _edge_ability and _ability_aim_set else _aim_x
	var aim_y := _ability_aim.y if _edge_ability and _ability_aim_set else _aim_y
	var message := {
		"type": "input",
		"seq": _input_seq,
		"move": _move,
		"aimX": snappedf(aim_x, 0.1),
		"aimY": snappedf(aim_y, 0.1),
		"jump": _edge_jump,
		"primary": _edge_primary or _primary_held,
		"ability": _edge_ability,
		"potion": _edge_potion,
		"interact": _interact_pending or _interact_held,
		"revive": _revive,
		"crouch": _crouch_held,
		"block": _block_held,
		"dash": _edge_dash,
	}
	_last_sent_aim_x = snappedf(aim_x, 0.1)
	_last_sent_aim_y = snappedf(aim_y, 0.1)
	_last_sent_ability = _edge_ability
	_interact_pending = false
	_clear_edges()
	_input_sends += 1
	_send_json(message)


# ---------------------------------------------------------------------------
# Local persistence helpers (name + per-tab resume token)
# ---------------------------------------------------------------------------

func _url_param(param_name: String) -> String:
	if not _is_web:
		return ""
	var resolved: Variant = JavaScriptBridge.eval(
		"(function(){try{var p=new URLSearchParams(window.location.search).get('%s');return p?String(p):'';}catch(e){return '';}})()" % param_name,
		true
	)
	return str(resolved) if resolved != null else ""


func _load_saved_name() -> String:
	if _is_web:
		# ?name=... prefills the hero name for this page load (used by test pages).
		var url_name := _url_param("name").strip_edges().substr(0, 20)
		if not url_name.is_empty():
			return url_name
		var resolved: Variant = JavaScriptBridge.eval("(function(){try{return localStorage.getItem('rb_name')||'';}catch(e){return '';}})()", true)
		var saved := str(resolved) if resolved != null else ""
		if not saved.strip_edges().is_empty():
			return saved.strip_edges().substr(0, 20)
		var generated := "Hero%04d" % (randi() % 9000 + 1000)
		_save_name(generated)
		return generated
	return "Hero"


func _save_name(value: String) -> void:
	if not _is_web:
		return
	JavaScriptBridge.eval("(function(){try{localStorage.setItem('rb_name',%s);}catch(e){}})();" % JSON.stringify(value.substr(0, 20)), true)


## Stores the player name for the next visit (and for invitation URLs in this browser).
func set_display_name(value: String) -> void:
	var trimmed := value.strip_edges().substr(0, 20)
	display_name = trimmed
	if not trimmed.is_empty():
		_save_name(trimmed)


func _save_resume_token(token: String) -> void:
	if not _is_web or token.is_empty():
		return
	JavaScriptBridge.eval("(function(){try{sessionStorage.setItem('%s',%s);}catch(e){}})();" % [_resume_key, JSON.stringify(token)], true)


## Remembers the room code and local hero of this tab for a mid-mission rejoin.
func _save_room_meta() -> void:
	if not _is_web or room.is_empty():
		return
	var code := str(room.get("code", ""))
	if code.is_empty():
		return
	var hero_id := str(local_player().get("heroId", ""))
	var payload := JSON.stringify({"code": code, "heroId": hero_id})
	JavaScriptBridge.eval("(function(){try{sessionStorage.setItem('%s',%s);}catch(e){}})();" % [ROOM_STORAGE_KEY, JSON.stringify(payload)], true)


func load_room_meta() -> Dictionary:
	if not _is_web:
		return {}
	var resolved: Variant = JavaScriptBridge.eval("(function(){try{return sessionStorage.getItem('%s')||'';}catch(e){return '';}})()" % ROOM_STORAGE_KEY, true)
	var text := str(resolved) if resolved != null else ""
	if text.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}


func _clear_room_meta() -> void:
	if not _is_web:
		return
	JavaScriptBridge.eval("(function(){try{sessionStorage.removeItem('%s');}catch(e){}})();" % ROOM_STORAGE_KEY, true)


## Joins the saved room again after a reconnect found the old session gone.
func _attempt_rejoin() -> void:
	var meta := load_room_meta()
	var code := str(meta.get("code", ""))
	if code.is_empty():
		if not room.is_empty() or not start_payload.is_empty():
			# No room code to come back with: leave the dead mission view.
			_rejoin_pending = false
			last_notice = "Your old session ended. Join the party again with its room code."
			room = {}
			start_payload = {}
			last_result = {}
			last_next_status = {}
			room_closed.emit("session_expired", last_notice)
		return
	_rejoin_pending = true
	last_error_code = ""
	last_error_message = ""
	var join_msg := {"type": "room.join", "code": code}
	var hero_id := str(meta.get("heroId", ""))
	if hero_id != "":
		join_msg["heroId"] = hero_id
	_send_json(join_msg)


func load_tab_resume_token() -> String:
	if _is_web:
		var resolved: Variant = JavaScriptBridge.eval("(function(){try{return sessionStorage.getItem('%s')||'';}catch(e){return '';}})()" % _resume_key, true)
		var token := str(resolved) if resolved != null else ""
		if token.length() >= 8:
			return token
	return ""


func clear_tab_resume_token() -> void:
	if _is_web:
		JavaScriptBridge.eval("(function(){try{sessionStorage.removeItem('%s');}catch(e){}})();" % _resume_key, true)


func get_debug_state() -> Dictionary:
	var players := []
	for entry in room.get("players", []):
		if entry is Dictionary:
			var p: Dictionary = entry
			players.append({
				"id": p.get("id", ""), "name": p.get("name", ""), "heroId": p.get("heroId", ""),
				"ready": p.get("ready", false), "connected": p.get("connected", false), "isHost": p.get("isHost", false),
				"isCpu": p.get("isCpu", false),
			})
	var snap_info := {}
	if not last_snapshot.is_empty():
		snap_info = {
			"tick": last_snapshot.get("tick", 0),
			"snapshotSeq": last_snapshot.get("snapshotSeq", 0),
			"serverTime": last_snapshot.get("time", 0.0),
			"you": last_snapshot.get("you", {}),
			"mission": last_snapshot.get("mission", {}),
		}
	return {
		"status": status,
		"statusDetail": status_detail,
		"playerId": player_id,
		"displayName": display_name,
		"resumed": resumed,
		"rejoinPending": _rejoin_pending,
		"roomMeta": load_room_meta(),
		"latencyMs": latency_ms,
		"room": {"code": room.get("code", ""), "state": room.get("state", ""), "hostId": room.get("hostId", ""), "players": players},
		"inviteUrl": invite_url(),
		"roomList": room_list.duplicate(true),
		"snapshotsReceived": snapshots_received,
		"eventsReceived": events_received,
		"reconnects": reconnects,
		"lastSnapshot": snap_info,
		"lastResult": last_result,
		"lastNextStatus": last_next_status,
		"nextConfirmSent": next_confirm_sent,
		"lastError": {"code": last_error_code, "message": last_error_message},
		"startPayload": start_payload,
		"input": {
			"seq": _input_seq, "sends": _input_sends, "move": _move,
			"aimX": _aim_x, "aimY": _aim_y, "revive": _revive,
			"interact": _interact_pending or _interact_held,
			"crouch": _crouch_held, "block": _block_held, "edgeDash": _edge_dash,
			"edgePrimary": _edge_primary, "edgeAbility": _edge_ability,
			"edgeJump": _edge_jump, "edgePotion": _edge_potion,
			"lastSentAimX": _last_sent_aim_x, "lastSentAimY": _last_sent_aim_y, "lastSentAbility": _last_sent_ability,
		},
	}
