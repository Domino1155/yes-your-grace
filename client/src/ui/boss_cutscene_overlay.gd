extends CanvasLayer

## Boss arrival cutscene overlay.
##
## Shown on top of the running mission when a boss arrives (solo: mission.gd,
## online: mp_mission.gd). It plays the encounter's boss.cutscene video
## (encounters.json -> boss.cutscene.video, Ogg Theora) full screen over the
## frozen arena. The video is silent; the game music keeps playing.
##
## Skip: any key, mouse click or gamepad button, ignored for SKIP_GRACE
## seconds so the press that started the cutscene cannot skip it. When the
## video ends - or never starts to play (missing file, decoder not available) -
## the overlay emits finished(state) with state = "ended" | "skipped" |
## "unavailable" and hides itself. The owner frees the node and resumes the
## fight (solo) or tells the server it is ready (online).
##
## Cutscene data: {id, video, durationSeconds, skippable}

signal finished(state: String)

const SKIP_GRACE := 0.35        # no skip input in the first moments
const START_WATCHDOG := 2.5     # finish when the video never starts to play
const END_WATCHDOG := 2.0       # extra time after the video length
const HINT_TEXT := "ANY KEY OR CLICK TO SKIP"
const OVERLAY_LAYER := 20       # above the mission HUD layers (7 .. 10)

var _cutscene: Dictionary = {}
var _video_path := ""
var _skippable := true
var _duration := 0.0
var _video: VideoStreamPlayer = null
var _hint_layer: Control = null
var _time := 0.0
var _position := 0.0
var _started := false
var _state := "starting"        # starting | playing | ended | skipped | unavailable
var _done := false

## True while the overlay is up and waiting for the video to end or be skipped.
var active := false


func setup(cutscene: Dictionary) -> void:
	_cutscene = cutscene.duplicate(true)
	_video_path = str(_cutscene.get("video", ""))
	_skippable = bool(_cutscene.get("skippable", true))
	_duration = float(_cutscene.get("durationSeconds", 0.0))


func _ready() -> void:
	layer = OVERLAY_LAYER
	var bg := ColorRect.new()
	bg.name = "Backdrop"
	bg.color = UiKit.COLOR_BG
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_play_video()
	# Added after the video so the skip hint draws on top of the picture.
	_hint_layer = Control.new()
	_hint_layer.name = "Hint"
	_hint_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_layer.draw.connect(_draw_hint.bind(_hint_layer))
	add_child(_hint_layer)
	_hint_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not _done:
		active = true
	set_process(true)


func _play_video() -> void:
	if DisplayServer.get_name() == "headless":
		# Headless run (checks, tools): there is no screen to show the video on.
		# Close at once ("unavailable") so the owner does not wait for a video
		# that cannot be seen: the solo mission starts the boss fight / opens the
		# result screen and the online client tells the server it is ready.
		_finish("unavailable")
		return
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
		# hold the fight up; the battle follows right away.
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


## Stops the video, hides the overlay and reports how it ended (once).
func _finish(state: String) -> void:
	if _done:
		return
	_done = true
	_state = state
	active = false
	if _video != null and is_instance_valid(_video):
		_video.stop()
	set_process(false)
	visible = false
	if state == "skipped":
		Audio.play_sfx("ui_back")
	finished.emit(state)


## True while the overlay is up and waiting for the video to end or be skipped.
func is_active() -> bool:
	return active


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
		"cutsceneId": str(_cutscene.get("id", "")),
		"video": _video_path,
		"state": _state,
		"started": _started,
		"time": snappedf(_time, 0.01),
		"position": snappedf(_position, 0.01),
		"duration": snappedf(_duration, 0.01),
		"skippable": _skippable,
		"done": _done,
		"active": active,
	}
