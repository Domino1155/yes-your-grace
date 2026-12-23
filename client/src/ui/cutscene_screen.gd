extends "res://src/ui/screen_base.gd"

## Pre-mission story cutscene: plays the mission's intro video (Ogg Theora in a
## VideoStreamPlayer) at the 640 x 360 canvas size. The video file comes from
## missions.json -> missions[].cutscene.video, so every mission with a cutscene
## entry gets its own video before the level starts.
##
## Skip: any key, mouse click or gamepad button (ESC too). The input is ignored
## for SKIP_GRACE seconds so the press that started the cutscene cannot skip it.
## When the video ends - or never starts to play (missing file, decoder not
## available) - the screen moves on to payload.next with payload.nextPayload
## (the solo mission screen or the online mission screen).
##
## Payload: {missionId, cutscene: {id, video, durationSeconds, skippable},
##           next: "mission" | "mp_mission", nextPayload: {...},
##           context: "solo" | "coop"}

const SKIP_GRACE := 0.35        # no skip input in the first moments
const START_WATCHDOG := 2.5     # finish when the video never starts to play
const END_WATCHDOG := 2.0       # extra time after the video length
const HINT_TEXT := "ANY KEY OR CLICK TO SKIP"

var _video: VideoStreamPlayer = null
var _hint_layer: Control = null
var _mission_id := ""
var _cutscene: Dictionary = {}
var _video_path := ""
var _next := "mission"
var _next_payload: Dictionary = {}
var _context := "solo"
var _skippable := true
var _time := 0.0
var _position := 0.0
var _started := false
var _state := "starting"        # starting | playing | ended | skipped | unavailable
var _duration := 0.0
var _done := false


func setup(payload: Dictionary) -> void:
	_mission_id = str(payload.get("missionId", ""))
	var cut: Variant = payload.get("cutscene", {})
	if cut is Dictionary:
		_cutscene = cut
	_video_path = str(_cutscene.get("video", ""))
	_skippable = bool(_cutscene.get("skippable", true))
	_next = str(payload.get("next", "mission"))
	var next_payload: Variant = payload.get("nextPayload", {})
	if next_payload is Dictionary:
		_next_payload = (next_payload as Dictionary).duplicate(true)
	_context = str(payload.get("context", "solo"))
	_duration = float(_cutscene.get("durationSeconds", 0.0))


func _ready() -> void:
	var bg := ColorRect.new()
	bg.name = "Backdrop"
	bg.color = UiKit.COLOR_BG
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(true)
	_play_video()
	# Added after the video so the skip hint draws on top of the picture.
	_hint_layer = _add_chrome(_draw_hint)


func _play_video() -> void:
	if _video_path == "" or not ResourceLoader.exists(_video_path):
		_finish("unavailable")
		return
	var stream: Resource = load(_video_path)
	if stream == null or not (stream is VideoStream):
		_finish("unavailable")
		return
	_video = VideoStreamPlayer.new()
	_video.name = "Video"
	_video.expand = false
	_video.loop = false
	_video.autoplay = false
	_video.position = Vector2.ZERO
	_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video.stream = stream
	add_child(_video)
	var length: float = 0.0
	if _video.has_method("get_stream_length"):
		length = float(_video.get_stream_length())
	if _duration <= 0.0 and length > 0.0:
		_duration = length
	_video.finished.connect(_on_video_finished)
	_video.play()


func _process(delta: float) -> void:
	if _done:
		return
	_time += delta
	if _video != null and is_instance_valid(_video):
		_position = _video.get_stream_position()
		if _video.is_playing() or _position > 0.01:
			_started = true
			_state = "playing"
	if not _started and _time >= START_WATCHDOG:
		# The decoder did not start (missing codec on this platform): do not
		# hold the player up; the mission screen follows right away.
		_finish("unavailable")
		return
	if _duration > 0.0 and _time >= _duration + END_WATCHDOG:
		_finish("ended")
		return
	if _hint_layer != null and is_instance_valid(_hint_layer):
		_hint_layer.queue_redraw()


func _on_video_finished() -> void:
	_finish("ended")


func _unhandled_input(event: InputEvent) -> void:
	if _done or not _skippable or _time < SKIP_GRACE:
		return
	var skip := false
	if event is InputEventKey:
		var key := event as InputEventKey
		skip = key.pressed and not key.echo
	elif event is InputEventMouseButton:
		skip = (event as InputEventMouseButton).pressed
	elif event is InputEventJoypadButton:
		skip = (event as InputEventJoypadButton).pressed
	if skip:
		get_viewport().set_input_as_handled()
		_finish("skipped")


## Stops the video and continues to the next screen (once).
func _finish(state: String) -> void:
	if _done:
		return
	_done = true
	_state = state
	if _video != null and is_instance_valid(_video):
		_video.stop()
	set_process(false)
	if _hint_layer != null and is_instance_valid(_hint_layer):
		_hint_layer.queue_redraw()
	if state == "skipped":
		Audio.play_sfx("ui_back")
	go(_next, _next_payload)


## Browser test helper: skips the cutscene (used by the test harness only).
func debug_skip() -> void:
	if not _done:
		_finish("skipped")


func _draw_hint(ci: CanvasItem) -> void:
	if _done or not _skippable or _time < SKIP_GRACE:
		return
	# Fade the hint in with the picture, sit it in the bottom-right corner.
	var al := clampf((_time - SKIP_GRACE) / 0.6, 0.0, 1.0)
	var w := ceilf(UiKit.text_size(HINT_TEXT, 8, true).x)
	var x := 632.0 - w
	var y := 342.0
	ci.draw_rect(Rect2(x - 6.0, y - 4.0, w + 12.0, 16.0), Color(0.027, 0.051, 0.094, 0.72 * al))
	UiKit.draw_text(ci, HINT_TEXT, Vector2(x, y), 8, Color(UiKit.COLOR_CREAM, al), true)


func get_debug_state() -> Dictionary:
	return {
		"missionId": _mission_id,
		"cutsceneId": str(_cutscene.get("id", "")),
		"video": _video_path,
		"context": _context,
		"state": _state,
		"started": _started,
		"time": snappedf(_time, 0.01),
		"position": snappedf(_position, 0.01),
		"duration": snappedf(_duration, 0.01),
		"skippable": _skippable,
		"next": _next,
		"done": _done,
	}
