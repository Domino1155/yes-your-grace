extends Control

## Phase 0 proof of concept.
## A Godot 4.8 Web export opens a WSS connection to the Node.js server,
## completes a versioned JSON handshake and confirms five ping/pong round trips.
## No gameplay code is part of this scene.

const WS_SUBPROTOCOL := "realmbreakers.v1"
const PROTOCOL_VERSION := 1
const PING_INTERVAL_SECONDS := 0.45
const LIVE_PING_INTERVAL_SECONDS := 2.0
const REQUIRED_PONGS := 5
const CONNECT_TIMEOUT_MSEC := 10_000
const HANDSHAKE_TIMEOUT_MSEC := 6_000
const MAX_EVENT_LINES := 8

const COLOR_BG := Color("#070d18")
const COLOR_TOP := Color("#0e1a2e")
const COLOR_GRID := Color("#101d33")
const COLOR_PANEL := Color("#0c1627")
const COLOR_PANEL_BORDER := Color("#2b4264")
const COLOR_PANEL_TOP := Color("#42608f")
const COLOR_SHADOW := Color("#03060c")
const COLOR_GOLD := Color("#e2b85b")
const COLOR_CREAM := Color("#f4e8cf")
const COLOR_TEXT := Color("#cfd9e8")
const COLOR_MUTED := Color("#7f94b2")
const COLOR_GREEN := Color("#7de08f")
const COLOR_CYAN := Color("#7ad9e6")
const COLOR_AMBER := Color("#f0c05a")
const COLOR_RED := Color("#ff7c78")

const FONT_REGULAR_PATH := "res://assets/fonts/silkscreen/Silkscreen-Regular.ttf"
const FONT_BOLD_PATH := "res://assets/fonts/silkscreen/Silkscreen-Bold.ttf"

var _font_regular: Font
var _font_bold: Font

var _socket: WebSocketPeer
var _ws_url := ""
var _phase := "connecting"
var _failure_detail := ""
var _last_error := ""

var _welcome_received := false
var _verified := false
var _hello_sent := false
var _close_handled := false
var _server_name := "-"
var _connection_id := "-"
var _display_name := "-"
var _tick_rate := 0
var _max_party_size := 0

var _pongs_received := 0
var _pings_sent := 0
var _next_seq := 0
var _last_rtt_ms := -1
var _ping_timer := 0.0
var _sent_times: Dictionary = {}
var _connect_started_msec := 0
var _opened_msec := 0
var _event_lines: Array[String] = []

var _status_bar: ColorRect
var _status_label: Label
var _status_sub_label: Label
var _endpoint_value: Label
var _transport_value: Label
var _subprotocol_value: Label
var _server_value: Label
var _connection_value: Label
var _protocol_value: Label
var _link_value: Label
var _rtt_value: Label
var _player_value: Label
var _log_labels: Array[Label] = []
var _metric_rtt: Label
var _metric_pongs: Label
var _metric_state: Label


func _ready() -> void:
	set_process(true)
	_load_fonts()
	_build_ui()
	_refresh_ui()
	_ws_url = _resolve_ws_url()
	_log("Preparing WebSocketPeer")
	_publish_state()
	_start_connection()


func _load_fonts() -> void:
	var regular := load(FONT_REGULAR_PATH) as FontFile
	var bold := load(FONT_BOLD_PATH) as FontFile
	if regular != null:
		regular.antialiasing = TextServer.FONT_ANTIALIASING_NONE
		_font_regular = regular
	else:
		_font_regular = ThemeDB.fallback_font
	if bold != null:
		bold.antialiasing = TextServer.FONT_ANTIALIASING_NONE
		_font_bold = bold
	else:
		_font_bold = _font_regular


func _build_ui() -> void:
	_status_bar = ColorRect.new()
	_status_bar.position = Vector2(20, 47)
	_status_bar.size = Vector2(600, 2)
	_status_bar.color = COLOR_AMBER
	_status_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_status_bar)

	# Header strip.
	_add_label("PHASE 0 // TECHNICAL PROOF", 18, 6, 360, 12, 8, COLOR_GOLD, true)
	_add_label("BROWSER // SERVER LINK TEST", 18, 20, 430, 18, 16, COLOR_CREAM, true)
	_add_label("GODOT 4.8  /  WEBGL 2.0", 410, 24, 212, 12, 8, COLOR_MUTED, false, HORIZONTAL_ALIGNMENT_RIGHT)

	# Status zone.
	_status_label = _add_label("CONNECTING...", 20, 55, 600, 26, 24, COLOR_AMBER, true, HORIZONTAL_ALIGNMENT_CENTER)
	_status_sub_label = _add_label("", 20, 83, 600, 12, 8, COLOR_MUTED, false, HORIZONTAL_ALIGNMENT_CENTER)

	# Left panel: connection details.
	_add_label("CONNECTION", 32, 105, 160, 12, 8, COLOR_GOLD, true)
	_add_label("ENDPOINT", 32, 122, 264, 10, 8, COLOR_MUTED)
	_endpoint_value = _add_label("", 32, 132, 264, 30, 8, COLOR_TEXT)
	_endpoint_value.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_endpoint_value.max_lines_visible = 3

	var row_y := 164
	const ROW_STEP := 15
	_transport_value = _add_field_row("TRANSPORT", "WebSocket / WSS", row_y)
	row_y += ROW_STEP
	_subprotocol_value = _add_field_row("SUBPROTOCOL", WS_SUBPROTOCOL, row_y)
	row_y += ROW_STEP
	_server_value = _add_field_row("SERVER", "-", row_y)
	row_y += ROW_STEP
	_connection_value = _add_field_row("CONNECTION", "-", row_y)
	row_y += ROW_STEP
	_protocol_value = _add_field_row("PROTOCOL", "-", row_y)
	row_y += ROW_STEP
	_link_value = _add_field_row("ROUND TRIPS", "0 / %d" % REQUIRED_PONGS, row_y)
	row_y += ROW_STEP
	_rtt_value = _add_field_row("LAST RTT", "-", row_y)
	row_y += ROW_STEP
	_player_value = _add_field_row("PLAYER", "-", row_y)

	# Right panel: event log.
	_add_label("EVENT LOG", 328, 105, 160, 12, 8, COLOR_GOLD, true)
	for index in MAX_EVENT_LINES:
		var line := _add_label("", 328, 124 + index * 19, 280, 14, 8, COLOR_TEXT)
		line.clip_text = true
		_log_labels.append(line)

	# Metric boxes.
	_add_label("ROUND-TRIP", 30, 297, 170, 10, 8, COLOR_MUTED)
	_metric_rtt = _add_label("-", 30, 311, 170, 16, 16, COLOR_CREAM, true)
	_add_label("PONGS RECEIVED", 235, 297, 170, 10, 8, COLOR_MUTED)
	_metric_pongs = _add_label("0", 235, 311, 170, 16, 16, COLOR_CREAM, true)
	_add_label("LINK STATUS", 440, 297, 170, 10, 8, COLOR_MUTED)
	_metric_state = _add_label("WAITING", 440, 311, 170, 16, 16, COLOR_AMBER, true)

	# Footer and retry button.
	_add_label("PRESS R OR USE RETRY TO RECONNECT", 20, 340, 420, 12, 8, COLOR_MUTED)
	_add_retry_button()


func _add_label(
	text: String,
	x: float,
	y: float,
	w: float,
	h: float,
	font_size: int,
	color: Color,
	bold: bool = false,
	alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
) -> Label:
	var label := Label.new()
	label.text = text
	label.position = Vector2(x, y)
	label.size = Vector2(w, h)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", _font_bold if bold else _font_regular)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.horizontal_alignment = alignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	add_child(label)
	return label


func _add_field_row(key: String, value: String, y: float) -> Label:
	_add_label(key, 32, y, 94, 12, 8, COLOR_MUTED)
	return _add_label(value, 128, y, 168, 12, 8, COLOR_TEXT)


func _add_retry_button() -> void:
	var button := Button.new()
	button.text = "RETRY"
	button.position = Vector2(514, 334)
	button.size = Vector2(106, 20)
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", _font_bold)
	button.add_theme_font_size_override("font_size", 8)
	button.add_theme_color_override("font_color", COLOR_CREAM)
	button.add_theme_color_override("font_hover_color", Color("#ffffff"))
	button.add_theme_color_override("font_pressed_color", COLOR_GOLD)
	button.add_theme_stylebox_override("normal", _button_style(Color("#1b2f4c"), COLOR_PANEL_BORDER))
	button.add_theme_stylebox_override("hover", _button_style(Color("#2a456d"), COLOR_GOLD))
	button.add_theme_stylebox_override("pressed", _button_style(Color("#0e1a2e"), COLOR_GOLD))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.pressed.connect(_on_retry_pressed)
	add_child(button)


func _button_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(1)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	style.anti_aliasing = false
	return style


func _draw() -> void:
	draw_rect(Rect2(0, 0, 640, 360), COLOR_BG)

	# Subtle pixel grid behind the panels.
	for x in range(8, 640, 16):
		for y in range(52, 360, 16):
			draw_rect(Rect2(x, y, 1, 1), COLOR_GRID)

	# Header strip.
	draw_rect(Rect2(0, 0, 640, 42), COLOR_TOP)
	draw_rect(Rect2(0, 42, 640, 2), COLOR_GOLD)
	draw_rect(Rect2(0, 44, 640, 1), Color("#1d2c47"))

	# Panels and metric boxes.
	_draw_panel(Rect2(20, 98, 288, 186))
	_draw_panel(Rect2(316, 98, 304, 186))
	_draw_panel(Rect2(20, 292, 190, 38))
	_draw_panel(Rect2(225, 292, 190, 38))
	_draw_panel(Rect2(430, 292, 190, 38))

	# Gold corner accents.
	for rect in [Rect2(20, 98, 288, 186), Rect2(316, 98, 304, 186)]:
		draw_rect(Rect2(rect.position.x, rect.position.y, 12, 2), COLOR_GOLD)


func _draw_panel(rect: Rect2) -> void:
	draw_rect(Rect2(rect.position + Vector2(2, 2), rect.size), COLOR_SHADOW)
	draw_rect(rect, COLOR_PANEL)
	draw_rect(Rect2(rect.position.x, rect.position.y, rect.size.x, 1), COLOR_PANEL_BORDER)
	draw_rect(Rect2(rect.position.x, rect.position.y + rect.size.y - 1, rect.size.x, 1), COLOR_PANEL_BORDER)
	draw_rect(Rect2(rect.position.x, rect.position.y, 1, rect.size.y), COLOR_PANEL_BORDER)
	draw_rect(Rect2(rect.position.x + rect.size.x - 1, rect.position.y, 1, rect.size.y), COLOR_PANEL_BORDER)
	draw_rect(Rect2(rect.position.x + 1, rect.position.y + 1, rect.size.x - 2, 1), COLOR_PANEL_TOP)


func _resolve_ws_url() -> String:
	if OS.has_feature("web"):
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


func _start_connection() -> void:
	if _socket != null and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_socket.close(1000, "reconnect")

	_reset_session()
	_ws_url = _resolve_ws_url()
	_connect_started_msec = Time.get_ticks_msec()
	_phase = "connecting"
	_log("Opening WebSocket")
	_refresh_ui()
	_publish_state()

	if _ws_url.is_empty():
		_fail("Could not resolve a WebSocket URL.")
		return

	_socket = WebSocketPeer.new()
	_socket.supported_protocols = PackedStringArray([WS_SUBPROTOCOL])
	var error := _socket.connect_to_url(_ws_url)
	if error != OK:
		_fail("connect_to_url failed: %s" % error_string(error))


func _reset_session() -> void:
	_phase = "connecting"
	_failure_detail = ""
	_last_error = ""
	_welcome_received = false
	_verified = false
	_hello_sent = false
	_close_handled = false
	_server_name = "-"
	_connection_id = "-"
	_display_name = "-"
	_tick_rate = 0
	_max_party_size = 0
	_pongs_received = 0
	_pings_sent = 0
	_next_seq = 0
	_last_rtt_ms = -1
	_ping_timer = 0.0
	_sent_times.clear()
	_connect_started_msec = 0
	_opened_msec = 0
	_event_lines.clear()


func _process(delta: float) -> void:
	if _socket == null:
		return

	_socket.poll()
	var state := _socket.get_ready_state()

	if _close_handled:
		return

	if _phase == "failed":
		if state == WebSocketPeer.STATE_CLOSED:
			_close_handled = true
		return

	match state:
		WebSocketPeer.STATE_CONNECTING:
			if Time.get_ticks_msec() - _connect_started_msec > CONNECT_TIMEOUT_MSEC:
				_fail("Connection attempt timed out.")
		WebSocketPeer.STATE_OPEN:
			if _opened_msec == 0:
				_opened_msec = Time.get_ticks_msec()
				_on_open()
			if _phase == "failed":
				return
			_drain_packets()
			if _phase == "failed":
				return
			_check_handshake_timeout()
			if _phase == "failed":
				return
			_tick_pings(delta)
		WebSocketPeer.STATE_CLOSING:
			pass
		WebSocketPeer.STATE_CLOSED:
			_on_closed()


func _on_open() -> void:
	var selected_protocol := _socket.get_selected_protocol()
	if selected_protocol != WS_SUBPROTOCOL:
		_fail("Server selected unexpected subprotocol '%s'." % selected_protocol)
		return
	_log("Transport open")
	_hello_sent = true
	_log("Handshake sent")
	var hello := {
		"type": "hello",
		"protocol": PROTOCOL_VERSION,
		"name": "Browser Proof",
		"client": "godot-4.8-web-poc",
	}
	if not _send_json(hello):
		_fail("Could not send hello message.")
		return
	_refresh_ui()
	_publish_state()


func _check_handshake_timeout() -> void:
	if not _welcome_received and Time.get_ticks_msec() - _opened_msec > HANDSHAKE_TIMEOUT_MSEC:
		_fail("Server did not complete the handshake in time.")


func _drain_packets() -> void:
	while _socket.get_available_packet_count() > 0:
		var packet := _socket.get_packet()
		var was_text := _socket.was_string_packet()
		if not was_text:
			_fail("Server sent a binary frame. Protocol v1 uses text frames only.")
			return
		var parsed: Variant = JSON.parse_string(packet.get_string_from_utf8())
		if typeof(parsed) != TYPE_DICTIONARY:
			_fail("Server message was not a JSON object.")
			return
		_handle_message(parsed as Dictionary)
		if _phase == "failed":
			return


func _handle_message(message: Dictionary) -> void:
	match str(message.get("type", "")):
		"welcome":
			_handle_welcome(message)
		"pong":
			_handle_pong(message)
		"error":
			_handle_server_error(message)
		_:
			_log("Ignored unknown message")


func _handle_welcome(message: Dictionary) -> void:
	if _welcome_received:
		return
	var protocol := int(message.get("protocol", -1))
	var subprotocol := str(message.get("subprotocol", ""))
	if protocol != PROTOCOL_VERSION or subprotocol != WS_SUBPROTOCOL:
		_fail("Server handshake version mismatch.")
		return

	_welcome_received = true
	_phase = "verifying"
	_connection_id = str(message.get("connectionId", "-"))
	_display_name = str(message.get("displayName", "-"))
	var server_info: Dictionary = message.get("server", {})
	_server_name = str(server_info.get("name", "unknown"))
	_tick_rate = int(server_info.get("tickRate", 0))
	_max_party_size = int(server_info.get("maxPartySize", 0))

	_log("Handshake accepted")
	_ping_timer = 0.0
	_send_ping()
	_refresh_ui()
	_publish_state()


func _handle_pong(message: Dictionary) -> void:
	var seq := int(message.get("seq", -1))
	if not _sent_times.has(seq):
		_log("Ignored unexpected pong")
		return

	var sent_at := int(_sent_times[seq])
	_sent_times.erase(seq)
	var echoed_client_time := int(message.get("clientTime", -1))
	if echoed_client_time != sent_at:
		_fail("Pong did not echo clientTime.")
		return

	_last_rtt_ms = maxi(0, Time.get_ticks_msec() - sent_at)
	_pongs_received += 1
	_log("Pong %02d / RTT %d ms" % [_pongs_received, _last_rtt_ms])

	if not _verified and _pongs_received >= REQUIRED_PONGS:
		_verified = true
		_phase = "connected"
		_log("Link verified: 5 round trips")

	_refresh_ui()
	_publish_state()


func _handle_server_error(message: Dictionary) -> void:
	var code := str(message.get("code", "error"))
	var detail := str(message.get("message", ""))
	_last_error = "%s: %s" % [code, detail]
	_log("Server error: %s" % code)
	if not _welcome_received:
		_fail("%s: %s" % [code, detail])
	else:
		_publish_state()


func _tick_pings(delta: float) -> void:
	if not _welcome_received:
		return
	_ping_timer += delta
	var interval := PING_INTERVAL_SECONDS if not _verified else LIVE_PING_INTERVAL_SECONDS
	if _ping_timer >= interval:
		_ping_timer = 0.0
		_send_ping()


func _send_ping() -> void:
	var seq := _next_seq
	_next_seq += 1
	var client_time := Time.get_ticks_msec()
	_sent_times[seq] = client_time
	_pings_sent += 1
	if not _send_json({"type": "ping", "seq": seq, "clientTime": client_time}):
		_log("Ping send failed")


func _send_json(payload: Dictionary) -> bool:
	if _socket == null or _socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return false
	var error := _socket.send_text(JSON.stringify(payload))
	if error != OK:
		_last_error = "send_text failed: %s" % error_string(error)
		return false
	return true


func _on_closed() -> void:
	if _close_handled:
		return
	_close_handled = true
	if _phase == "failed":
		return
	var code := _socket.get_close_code()
	var reason := _socket.get_close_reason()
	var detail := "Connection closed (code %d)" % code
	if not reason.is_empty():
		detail += ": %s" % reason
	_fail(detail)


func _fail(detail: String) -> void:
	if _phase == "failed":
		return
	_phase = "failed"
	_failure_detail = detail
	_last_error = detail
	_verified = false
	_event_lines.append("Error: %s" % detail)
	while _event_lines.size() > MAX_EVENT_LINES:
		_event_lines.pop_front()
	if _socket != null:
		var state := _socket.get_ready_state()
		if state == WebSocketPeer.STATE_OPEN or state == WebSocketPeer.STATE_CONNECTING:
			_socket.close(1000, "client_failure")
	_refresh_ui()
	_publish_state()


func _log(text: String) -> void:
	_event_lines.append(text)
	while _event_lines.size() > MAX_EVENT_LINES:
		_event_lines.pop_front()
	_refresh_log()
	_publish_state()


func _refresh_log() -> void:
	for index in _log_labels.size():
		if index < _event_lines.size():
			_log_labels[index].text = "> " + _event_lines[index]
		else:
			_log_labels[index].text = ""


func _refresh_ui() -> void:
	var status_text := "CONNECTING..."
	var status_color := COLOR_AMBER
	var status_detail := "Opening WSS connection from the browser"
	var metric_state_text := "WAITING"
	var metric_state_color := COLOR_AMBER

	match _phase:
		"verifying":
			status_text = "VERIFYING LINK..."
			status_color = COLOR_CYAN
			status_detail = "Handshake accepted. Confirming 5 round trips."
			metric_state_text = "CHECKING"
			metric_state_color = COLOR_CYAN
		"connected":
			status_text = "CONNECTED"
			status_color = COLOR_GREEN
			status_detail = "Browser client verified by the authoritative Node.js server."
			metric_state_text = "VERIFIED"
			metric_state_color = COLOR_GREEN
		"failed":
			status_text = "CONNECTION FAILED"
			status_color = COLOR_RED
			status_detail = _failure_detail
			metric_state_text = "FAILED"
			metric_state_color = COLOR_RED

	_status_label.text = status_text
	_status_label.add_theme_color_override("font_color", status_color)
	_status_bar.color = status_color
	_status_sub_label.text = status_detail
	_status_sub_label.add_theme_color_override(
		"font_color", COLOR_MUTED if _phase != "failed" else Color("#e6aaa7")
	)

	_endpoint_value.text = _ws_url if not _ws_url.is_empty() else "-"
	_transport_value.text = "WebSocket / WSS" if _ws_url.begins_with("wss://") else "WebSocket / WS"
	_subprotocol_value.text = WS_SUBPROTOCOL
	_server_value.text = _server_name
	_connection_value.text = _short_connection_id()
	_protocol_value.text = (
		"v1 / %d Hz / max %d" % [_tick_rate, _max_party_size] if _welcome_received else "-"
	)
	_link_value.text = "%d / %d" % [mini(_pongs_received, REQUIRED_PONGS), REQUIRED_PONGS]
	_rtt_value.text = "%d ms" % _last_rtt_ms if _last_rtt_ms >= 0 else "-"
	_player_value.text = _display_name

	_metric_rtt.text = "%d ms" % _last_rtt_ms if _last_rtt_ms >= 0 else "-"
	_metric_rtt.add_theme_color_override("font_color", COLOR_GREEN if _verified else COLOR_CREAM)
	_metric_pongs.text = "%d" % _pongs_received
	_metric_pongs.add_theme_color_override("font_color", COLOR_GREEN if _verified else COLOR_CREAM)
	_metric_state.text = metric_state_text
	_metric_state.add_theme_color_override("font_color", metric_state_color)

	_refresh_log()


func _short_connection_id() -> String:
	if _connection_id.begins_with("conn_") and _connection_id.length() > 13:
		return _connection_id.substr(0, 13)
	return _connection_id


func _publish_state() -> void:
	if not OS.has_feature("web"):
		return

	var selected_protocol := ""
	if _socket != null and _socket.get_ready_state() != WebSocketPeer.STATE_CLOSED:
		selected_protocol = _socket.get_selected_protocol()

	var payload := {
		"status": _phase,
		"connected": _verified,
		"verified": _verified,
		"protocolVersion": PROTOCOL_VERSION,
		"subprotocol": selected_protocol,
		"expectedSubprotocol": WS_SUBPROTOCOL,
		"wsUrl": _ws_url,
		"connectionId": _connection_id,
		"serverName": _server_name,
		"displayName": _display_name,
		"tickRate": _tick_rate,
		"maxPartySize": _max_party_size,
		"pongs": _pongs_received,
		"requiredPongs": REQUIRED_PONGS,
		"pingsSent": _pings_sent,
		"lastRttMs": _last_rtt_ms,
		"lastError": _last_error,
		"events": _event_lines.duplicate(),
		"userAgent": JavaScriptBridge.eval("navigator.userAgent", true),
	}

	JavaScriptBridge.eval("window.__connectionProof = " + JSON.stringify(payload) + ";", true)
	var title := "Connection failed · Yes, Your Grace! Phase 0 Proof"
	if _verified:
		title = "Connected · Yes, Your Grace! Phase 0 Proof"
	elif _phase == "verifying":
		title = "Verifying link · Yes, Your Grace! Phase 0 Proof"
	elif _phase == "connecting":
		title = "Connecting · Yes, Your Grace! Phase 0 Proof"
	JavaScriptBridge.eval("document.title = " + JSON.stringify(title) + ";", true)


func _on_retry_pressed() -> void:
	_start_connection()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R:
			_on_retry_pressed()
			get_viewport().set_input_as_handled()
