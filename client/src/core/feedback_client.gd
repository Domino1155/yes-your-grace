class_name FeedbackClient
extends RefCounted

## Player feedback and automatic error reports, client side (2026-12-23).
##
## Pure helpers shared by the feedback screen and App:
##   - text cleaning and payload building (POST /feedback, POST /error-report)
##   - error deduplication for the per-session report budget
##   - server URL resolution (web: ?ws= / ?server= / page origin; desktop: --ws= / --server=)
##   - device and browser facts (screen, cores, memory, network, GPU) that help
##     find problems that only happen on some browsers or slow machines
##
## No nodes live here: the feedback screen and App own their HTTPRequest nodes.

## Longest feedback message the form accepts (the server clamps too).
const MAX_FEEDBACK_CHARS := 400
## Longest optional contact line.
const MAX_CONTACT_CHARS := 80
## Longest automatic error message sent to the server.
const MAX_ERROR_CHARS := 500
## Longest stack trace sent with an error report.
const MAX_STACK_CHARS := 1500
## Automatic error reports per session (first reports only, one per unique error).
const MAX_REPORTED_ERRORS := 5
## Feedback categories the form offers. Anything else becomes "other".
const FEEDBACK_CATEGORIES: Array[String] = ["bug", "idea", "other"]
## Error sources the server knows. Anything else becomes "other".
const ERROR_SOURCES: Array[String] = ["script", "promise", "console", "other"]
## Recent error messages kept for the context of a player feedback report.
const RECENT_ERRORS_KEPT := 5


## One line of text: control characters become spaces, runs of spaces become
## one space, edges are trimmed, the result is cut to max_length.
static func sanitize_text(text: String, max_length: int) -> String:
	var out := ""
	for i in text.length():
		var code := text.unicode_at(i)
		if code < 32 or code == 127:
			out += " "
		else:
			out += text[i]
	while out.contains("  "):
		out = out.replace("  ", " ")
	out = out.strip_edges()
	if max_length > 0 and out.length() > max_length:
		out = out.substr(0, max_length).strip_edges()
	return out


## Multi-line text (messages, stack traces): same cleaning as sanitize_text,
## but line breaks stay, blank runs shrink to one empty line, at most 6 lines.
static func clean_multiline(text: String, max_length: int) -> String:
	var normalized := text.replace("\r\n", "\n").replace("\r", "\n")
	var lines: PackedStringArray = normalized.split("\n")
	var kept: PackedStringArray = []
	var blank := false
	for raw_line in lines:
		var line := sanitize_text(raw_line, 0)
		if line == "":
			if not blank and kept.size() > 0:
				kept.append("")
			blank = true
			continue
		blank = false
		kept.append(line)
		if kept.size() >= 6:
			break
	while kept.size() > 0 and kept[kept.size() - 1] == "":
		kept.remove_at(kept.size() - 1)
	var out := "\n".join(kept)
	if max_length > 0 and out.length() > max_length:
		out = out.substr(0, max_length).strip_edges()
	return out


## "bug", "idea" or "other". Unknown values become "other".
static func normalize_category(category: String) -> String:
	var c := category.strip_edges().to_lower()
	return c if FEEDBACK_CATEGORIES.has(c) else "other"


## Error source: script, promise, console or other.
static func normalize_error_source(source: String) -> String:
	var s := source.strip_edges().to_lower()
	return s if ERROR_SOURCES.has(s) else "other"


## Turns ws:// into http://, wss:// into https://, drops trailing slashes.
## Anything that is not http(s) becomes "" (offline: nothing is sent).
static func normalize_base_url(raw: String) -> String:
	var url := raw.strip_edges()
	if url.begins_with("wss://"):
		url = "https://" + url.substr(6)
	elif url.begins_with("ws://"):
		url = "http://" + url.substr(5)
	while url.ends_with("/"):
		url = url.substr(0, url.length() - 1)
	if not (url.begins_with("http://") or url.begins_with("https://")):
		return ""
	return url


## Base URL of the game server for feedback, error reports and the weekly
## best-time list. Web: ?ws= / ?server= or the page origin. Desktop:
## --ws= / --server=. Without a server (desktop, static page) it returns "".
static func server_base_url() -> String:
	var raw := ""
	if OS.has_feature("web"):
		var resolved: Variant = JavaScriptBridge.eval(
			"(() => {" +
			"  const query = new URLSearchParams(window.location.search);" +
			"  const ws = query.get('ws');" +
			"  if (ws && (ws.startsWith('wss://') || ws.startsWith('ws://'))) return ws;" +
			"  const server = query.get('server');" +
			"  if (server && (server.startsWith('https://') || server.startsWith('http://'))) return server;" +
			"  return window.location.origin;" +
			"})()",
			true
		)
		raw = str(resolved) if resolved != null else ""
	else:
		for argument in OS.get_cmdline_user_args():
			if argument.begins_with("--ws="):
				raw = argument.trim_prefix("--ws=")
			elif argument.begins_with("--server="):
				raw = argument.trim_prefix("--server=")
	return normalize_base_url(raw)


## Builds the POST /feedback body. Returns {} when there is no message.
## `profile_key` is optional; the server uses it only to group reports.
static func build_feedback_payload(message: String, category: String, contact: String, context: Dictionary, profile_key: String = "") -> Dictionary:
	var text := clean_multiline(message, MAX_FEEDBACK_CHARS)
	if text == "":
		return {}
	var payload := {
		"message": text,
		"category": normalize_category(category),
		"contact": sanitize_text(contact, MAX_CONTACT_CHARS),
		"context": context.duplicate(true),
	}
	if profile_key != "":
		payload["profileKey"] = sanitize_text(profile_key, 64)
	return payload


## Builds the POST /error-report body from one WebBridge.drain_errors() item.
## Returns {} when the error has no message. The error location (line, column,
## file) is added to the context when the browser reported it.
static func build_error_payload(error: Dictionary, context: Dictionary, profile_key: String = "") -> Dictionary:
	var message := clean_multiline(str(error.get("message", "")), MAX_ERROR_CHARS)
	if message == "":
		return {}
	var source := normalize_error_source(str(error.get("kind", "script")))
	var stack := clean_multiline(str(error.get("stack", "")), MAX_STACK_CHARS)
	var merged: Dictionary = context.duplicate(true)
	var line := int(error.get("line", 0))
	if line > 0:
		merged["errorLine"] = line
	var col := int(error.get("col", 0))
	if col > 0:
		merged["errorCol"] = col
	var where := sanitize_text(str(error.get("source", "")), 160)
	if where != "":
		merged["errorFile"] = where
	var payload := {
		"message": message,
		"source": source,
		"context": merged,
	}
	if stack != "":
		payload["stack"] = stack
	if profile_key != "":
		payload["profileKey"] = sanitize_text(profile_key, 64)
	return payload


## Stable fingerprint of one error, used to report each unique error once per
## session. Kind, source file and the first 160 lower-case message characters.
static func error_signature(error: Dictionary) -> String:
	var kind := normalize_error_source(str(error.get("kind", "script")))
	var where := sanitize_text(str(error.get("source", "")), 80).to_lower()
	var message := sanitize_text(str(error.get("message", "")), 160).to_lower()
	return "%s|%s|%s" % [kind, where, message]


## Returns the errors not yet in `seen`, at most `max_new`, and marks each
## returned error as seen. Errors without a message are skipped.
static func new_errors(errors: Array, seen: Dictionary, max_new: int) -> Array:
	var out: Array = []
	if max_new <= 0:
		return out
	for item in errors:
		if out.size() >= max_new:
			break
		if not (item is Dictionary):
			continue
		var error: Dictionary = item
		if clean_multiline(str(error.get("message", "")), 32) == "":
			continue
		var signature := error_signature(error)
		if seen.has(signature):
			continue
		seen[signature] = true
		out.append(error)
	return out


## Browser and device facts. On the web these come from JavaScript (user agent,
## language, screen, pixels per point, cores, memory, connection type, GPU);
## on desktop from the OS. Keys are short and safe for the server's context.
static func device_info() -> Dictionary:
	var info := {"platform": "web" if OS.has_feature("web") else OS.get_name()}
	if not OS.has_feature("web"):
		info["os"] = OS.get_name()
		info["osVersion"] = OS.get_version()
		info["cores"] = OS.get_processor_count()
		var screen_size := DisplayServer.screen_get_size()
		info["screenWidth"] = screen_size.x
		info["screenHeight"] = screen_size.y
		return info
	var raw: Variant = JavaScriptBridge.eval(
		"(function(){try{" +
		"var out={};" +
		"out.userAgent=String(navigator.userAgent||'').slice(0,160);" +
		"out.language=String(navigator.language||'').slice(0,16);" +
		"out.platformName=String(navigator.platform||'').slice(0,40);" +
		"out.cores=Number(navigator.hardwareConcurrency)||0;" +
		"out.memoryGb=Number(navigator.deviceMemory)||0;" +
		"out.touchPoints=Number(navigator.maxTouchPoints)||0;" +
		"out.screenWidth=Number(window.screen&&window.screen.width)||0;" +
		"out.screenHeight=Number(window.screen&&window.screen.height)||0;" +
		"out.pixelRatio=Number(window.devicePixelRatio)||1;" +
		"var c=navigator.connection||navigator.mozConnection||navigator.webkitConnection||null;" +
		"if(c){out.netType=String(c.effectiveType||'').slice(0,16);out.netDownlink=Number(c.downlink)||0;out.netRtt=Number(c.rtt)||0;}" +
		"try{var cv=document.createElement('canvas');var gl=cv.getContext('webgl2')||cv.getContext('webgl');" +
		"if(gl){var ext=gl.getExtension('WEBGL_debug_renderer_info');" +
		"out.gpu=String(ext?gl.getParameter(ext.UNMASKED_RENDERER_WEBGL):gl.getParameter(gl.RENDERER)).slice(0,120);}}catch(e){}" +
		"return JSON.stringify(out);}catch(e){return '{}';}})()",
		true
	)
	if not (raw is String):
		return info
	var parsed: Variant = JSON.parse_string(raw as String)
	if not (parsed is Dictionary):
		return info
	for key in (parsed as Dictionary):
		var value: Variant = (parsed as Dictionary)[key]
		if value is String:
			var text := sanitize_text(str(value), 160)
			if text != "":
				info[str(key)] = text
		elif value is float or value is int:
			info[str(key)] = value
	return info


## The context sent with every feedback message and error report: the game
## version, the current screen and App state (via App.feedback_context()),
## the device facts and the most recent errors seen this session.
static func collect_context() -> Dictionary:
	var context: Dictionary = {}
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		var app: Node = tree.root.get_node_or_null("App")
		if app != null and app.has_method("feedback_context"):
			var from_app: Variant = app.call("feedback_context")
			if from_app is Dictionary:
				context = (from_app as Dictionary).duplicate(true)
	if not context.has("device"):
		context["device"] = device_info()
	return context
