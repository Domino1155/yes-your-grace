class_name WebBridge
extends RefCounted

## Thin wrapper around JavaScriptBridge for the Web export.
## All calls are no-ops on desktop/headless so scripts stay portable.
##
## Debug surface (browser only, used by the Phase 1 browser tests):
##   window.__realmbreakers            Last published JSON state (string).
##   window.__realmbreakersTestQueue   Array of commands drained by App:
##       {op: "padButton", button: 0, pressed: true}
##       {op: "padAxis", axis: 0, value: 1.0}
##     They are converted to InputEventJoypadButton / InputEventJoypadMotion
##     and parsed through Input.parse_input_event (device 0).

static var _last_json := "{}"

# Phase 5 test hooks (browser tests): a scripted aim point in viewport pixels
# and synthetic input generated from the test queue.
static var test_aim_active := false
static var test_aim_screen := Vector2(320.0, 180.0)


static func is_web() -> bool:
	return OS.has_feature("web")


static func last_json() -> String:
	return _last_json


static func install() -> void:
	if not is_web():
		return
	# Keep the game canvas clean: right mouse button is the Block action and
	# must not open the browser context menu.
	# Also start the error capture (2026-12-23): script errors, unhandled
	# promise rejections and console errors go into window.__rbErrors, which
	# App drains every 0.5 s and sends as automatic error reports.
	JavaScriptBridge.eval(
		"(function(){if(window.__rbGuard){return;}window.__rbGuard=true;" +
		"window.__realmbreakersTestQueue=window.__realmbreakersTestQueue||[];" +
		"window.addEventListener('contextmenu',function(e){if(e.target&&e.target.tagName==='CANVAS'){e.preventDefault();}});" +
		"window.__rbErrors=window.__rbErrors||[];" +
		"function rbPush(kind,message,extra){" +
		"try{var list=window.__rbErrors;if(list.length>=40)return;" +
		"var msg=String(message==null?'':message).split('\\n')[0].slice(0,500);" +
		"if(!msg||msg.indexOf('__rb')>=0)return;var ex=extra||{};" +
		"list.push({kind:kind,message:msg,source:String(ex.source==null?'':ex.source).slice(0,200)," +
		"line:Number(ex.line)||0,col:Number(ex.col)||0,stack:String(ex.stack==null?'':ex.stack).slice(0,1500),at:Date.now()});" +
		"}catch(e){}}" +
		"window.addEventListener('error',function(ev){" +
		"try{var t=ev&&ev.target;if(t&&t!==window&&t.tagName)return;" +
		"var err=ev&&ev.error;rbPush('script',(ev&&ev.message)||(err&&err.message)||'Unknown script error'," +
		"{source:ev&&ev.filename,line:ev&&ev.lineno,col:ev&&ev.colno,stack:err&&err.stack});}catch(e){}});" +
		"window.addEventListener('unhandledrejection',function(ev){" +
		"try{var r=ev&&ev.reason;var msg=(r&&r.message)||String(r==null?'Unhandled promise rejection':r);" +
		"rbPush('promise',msg,{stack:r&&r.stack});}catch(e){}});" +
		"try{var rbOrig=console.error?console.error.bind(console):null;" +
		"if(rbOrig){console.error=function(){try{var parts=[];for(var i=0;i<arguments.length;i++)parts.push(String(arguments[i]));" +
		"var text=parts.join(' ');" +
		"if(text.indexOf('SCRIPT ERROR')>=0||text.indexOf('Uncaught')>=0||text.indexOf('ERROR:')>=0)rbPush('console',text,{});" +
		"}catch(e){}return rbOrig.apply(null,arguments);};}}catch(e){}" +
		"})();",
		true
	)


## Automatic error reports (2026-12-23): returns the script errors, unhandled
## promise rejections and script/console errors collected in the browser since
## the last call, and clears the browser queue. Each item is a Dictionary:
## { kind, message, source, line, col, stack, at }. Desktop/headless: [].
static func drain_errors() -> Array:
	if not is_web():
		return []
	var raw: Variant = JavaScriptBridge.eval(
		"(function(){var q=window.__rbErrors||[];var out=JSON.stringify(q);window.__rbErrors=[];return out;})()",
		true
	)
	if not (raw is String) or (raw as String).is_empty() or raw == "[]":
		return []
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Array):
		return []
	var out: Array = []
	for item in parsed:
		if item is Dictionary:
			out.append(item)
	return out


static func publish(json_text: String) -> void:
	_last_json = json_text
	if not is_web():
		return
	JavaScriptBridge.eval("window.__realmbreakers = %s;" % json_text, true)


static func drain_test_queue() -> void:
	if not is_web():
		return
	var raw: Variant = JavaScriptBridge.eval(
		"(function(){var q=window.__realmbreakersTestQueue||[];var out=JSON.stringify(q);q.length=0;return out;})()",
		true
	)
	if not (raw is String) or (raw as String).is_empty() or raw == "[]":
		return
	var commands: Variant = JSON.parse_string(raw)
	if not (commands is Array):
		return
	for entry in commands:
		if not (entry is Dictionary):
			continue
		var cmd: Dictionary = entry
		match str(cmd.get("op", "")):
			"padButton":
				var button_event := InputEventJoypadButton.new()
				button_event.device = int(cmd.get("device", 0))
				button_event.button_index = int(cmd.get("button", 0))
				button_event.pressed = bool(cmd.get("pressed", true))
				Input.parse_input_event(button_event)
			"padAxis":
				var axis_event := InputEventJoypadMotion.new()
				axis_event.device = int(cmd.get("device", 0))
				axis_event.axis = int(cmd.get("axis", 0))
				axis_event.axis_value = float(cmd.get("value", 0.0))
				Input.parse_input_event(axis_event)
			"click":
				var mapped := _logical_to_window(Vector2(float(cmd.get("x", 0.0)), float(cmd.get("y", 0.0))))
				var cx := mapped.x
				var cy := mapped.y
				var motion := InputEventMouseMotion.new()
				motion.position = Vector2(cx, cy)
				motion.global_position = Vector2(cx, cy)
				Input.parse_input_event(motion)
				for is_down in [true, false]:
					var mb := InputEventMouseButton.new()
					mb.position = Vector2(cx, cy)
					mb.global_position = Vector2(cx, cy)
					mb.button_index = MOUSE_BUTTON_LEFT
					mb.pressed = is_down
					mb.button_mask = MOUSE_BUTTON_MASK_LEFT if is_down else 0
					Input.parse_input_event(mb)
			"motion":
				var mapped2 := _logical_to_window(Vector2(float(cmd.get("x", 0.0)), float(cmd.get("y", 0.0))))
				var mx := mapped2.x
				var my := mapped2.y
				var mm := InputEventMouseMotion.new()
				mm.position = Vector2(mx, my)
				mm.global_position = Vector2(mx, my)
				Input.parse_input_event(mm)
			"action":
				var ae := InputEventAction.new()
				ae.action = str(cmd.get("action", ""))
				ae.pressed = bool(cmd.get("pressed", true))
				ae.strength = 1.0 if ae.pressed else 0.0
				Input.parse_input_event(ae)
			"text":
				var text := str(cmd.get("text", ""))
				for i in text.length():
					var code := text.unicode_at(i)
					var kd := InputEventKey.new()
					kd.pressed = true
					kd.unicode = code
					kd.keycode = code
					kd.physical_keycode = code
					Input.parse_input_event(kd)
					var ku := InputEventKey.new()
					ku.pressed = false
					ku.unicode = code
					ku.keycode = code
					ku.physical_keycode = code
					Input.parse_input_event(ku)
			"key":
				var kc := int(cmd.get("keycode", 0))
				var kp := InputEventKey.new()
				kp.pressed = bool(cmd.get("pressed", true))
				kp.keycode = kc
				kp.physical_keycode = kc
				Input.parse_input_event(kp)
			"aim":
				test_aim_active = bool(cmd.get("active", true))
				test_aim_screen = Vector2(float(cmd.get("x", 320.0)), float(cmd.get("y", 180.0)))
			"netDrop":
				var tree_d := Engine.get_main_loop() as SceneTree
				var net_d: Node = tree_d.root.get_node_or_null("Net") if tree_d != null else null
				if net_d != null and net_d.has_method("debug_simulate_drop"):
					net_d.call("debug_simulate_drop")
			"debug":
				# Browser verification helpers. target "profile" forwards to
				# Profile.debug_command, "account" to Account.debug_command;
				# anything else forwards to Mission.web_debug
				# (teleport / god / hurtBoss / heroMana / setPotions / dropPickup).
				# Web build only; no effect on normal play.
				var tree_w := Engine.get_main_loop() as SceneTree
				if tree_w != null and tree_w.root != null:
					var target := str(cmd.get("target", ""))
					if target == "profile":
						var prof_node: Node = tree_w.root.get_node_or_null("Profile")
						if prof_node != null and prof_node.has_method("debug_command"):
							prof_node.call("debug_command", str(cmd.get("cmd", "")), cmd.get("args", {}))
					elif target == "audio":
						var audio_node: Node = tree_w.root.get_node_or_null("Audio")
						if audio_node != null and audio_node.has_method("debug_command"):
							audio_node.call("debug_command", str(cmd.get("cmd", "")), cmd.get("args", {}))
					elif target == "account":
						var acct_node: Node = tree_w.root.get_node_or_null("Account")
						if acct_node != null and acct_node.has_method("debug_command"):
							acct_node.call("debug_command", str(cmd.get("cmd", "")), cmd.get("args", {}))
					elif target == "app":
						var app_node: Node = tree_w.root.get_node_or_null("App")
						if app_node != null and app_node.has_method("debug_command"):
							app_node.call("debug_command", str(cmd.get("cmd", "")), cmd.get("args", {}))
					else:
						var scr: Node = tree_w.root.find_child("Screen_mission", true, false)
						if scr != null and scr.has_method("web_debug"):
							scr.call("web_debug", cmd)
			_:
				pass


## Maps 640 x 360 logical viewport coordinates to window pixels (the space that
## OS mouse events use before the stretch transform is applied).
static func _logical_to_window(logical_point: Vector2) -> Vector2:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return logical_point
	var root: Window = tree.root
	var logical := root.get_visible_rect().size
	if logical.x < 1.0 or logical.y < 1.0:
		return logical_point
	var win := Vector2(root.size)
	var scale_f := minf(win.x / logical.x, win.y / logical.y)
	if scale_f <= 0.0:
		return logical_point
	var offset := (win - logical * scale_f) * 0.5
	return offset + logical_point * scale_f
