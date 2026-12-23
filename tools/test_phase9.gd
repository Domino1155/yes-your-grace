extends SceneTree

## Headless Phase 9 tests: UI, audio and presentation polish.
## Run from the client folder:
##   godot --headless --path . -s ../tools/test_phase9.gd
##
##   A. Audio assets: 51 generated WAVs (4 music loops, 2 jingles, 2 ambience
##      loops, 43 SFX), headers, durations, loop seams, Godot imports.
##   B. Audio director (autoload Audio): locked until a gesture, pending
##      request start, music switching + fades, ambience, jingles, music cues,
##      per-screen music, all 43 SFX, combat event -> SFX mapping, debug state.
##   C. UI sounds: screen_base hover/click wiring (ui_move / ui_confirm /
##      ui_back) on real buttons.
##   D. Main menu: music, focus effects, footer hint, time animation.
##   E. Character select: start button pulse, hover / select sounds.
##   F. Mission interface: objective strip state, pause labels, ABANDON ->
##      MISSION FAILED screen, RETRY MISSION, RETURN TO MAIN MENU, audio cues
##      and hooks (music, ambience, civilian event SFX).
##   G. Lobby: hero portraits (idle frame crop), pulse clock, debug state.
##   H. App shell: screen transitions + fade, audio per screen, F11 fullscreen,
##      published debug state, loading screen state.
##   I. Project config: stretch mode, input map (keyboard + gamepad).

const CombatantScript = preload("res://src/combat/combatant.gd")
const AudioScript = preload("res://src/audio/audio_director.gd")

## Autoload identifiers are not visible to a `-s` main script at compile time,
## so the autoloads are fetched from the tree and the audio constants from the
## script resource.
func _au() -> Node:
	return root.get_node_or_null("Audio")

func _settings() -> Node:
	return root.get_node_or_null("Settings")

const MUSIC_DUR := {
	"menu": [18.5, 20.0], "explore": [16.5, 18.0], "combat": [12.6, 14.0], "boss": [11.6, 13.0],
}
const JINGLE_DUR := {"victory": [3.0, 4.0], "defeat": [2.6, 3.6]}
const AMBIENCE_DUR := {"forest": [11.0, 13.0], "hall": [11.0, 13.0]}
const TOTAL_BYTES := 5009752

var passed := 0
var failed := 0
var failures: Array = []
var section_name := ""
var keep_alive: Array = []


func _initialize() -> void:
	_run()


func _run() -> void:
	var sync_sections: Array = [
		["audio_assets", "_section_audio_assets"],
	]
	var async_sections: Array = [
		["audio_director", "_section_audio_director"],
		["ui_sounds", "_section_ui_sounds"],
		["project_config", "_section_project_config"],
		["main_menu", "_section_main_menu"],
		["character_select", "_section_character_select"],
		["lobby", "_section_lobby"],
		["mission_interface", "_section_mission_interface"],
		["app_shell", "_section_app_shell"],
	]
	for entry in sync_sections:
		section_name = str(entry[0])
		var p0 := passed
		var f0 := failed
		call(str(entry[1]))
		print("  %-22s %3d passed, %d failed" % [section_name, passed - p0, failed - f0])
	for entry in async_sections:
		section_name = str(entry[0])
		var p1 := passed
		var f1 := failed
		await call(str(entry[1]))
		print("  %-22s %3d passed, %d failed" % [section_name, passed - p1, failed - f1])
	section_name = "cleanup"
	await _audio_cleanup()
	print("")
	for line in failures:
		print("  FAILED: " + line)
	print("PHASE 9 TEST: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _audio_cleanup() -> void:
	for node in keep_alive:
		if node != null and is_instance_valid(node):
			node.queue_free()
	keep_alive.clear()
	await _wait_frames(2)
	if root.has_node("Audio"):
		_au().stop_music(0.05)
		_au().stop_ambience(0.05)
		await create_timer(0.2).timeout


# ---------------------------------------------------------------------------
# Harness
# ---------------------------------------------------------------------------
func _read_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	return parsed if parsed is Dictionary else {}


func _read_text(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_as_text() if f != null else ""


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		failures.append("[%s] %s" % [section_name, label])


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	if actual == expected:
		passed += 1
	else:
		failed += 1
		failures.append("[%s] %s (expected %s, got %s)" % [section_name, label, str(expected), str(actual)])


func _wait_frames(count: int) -> void:
	for i in count:
		await process_frame


func _wait_physics(count: int) -> void:
	for i in count:
		await physics_frame


func _wait_secs(seconds: float) -> void:
	await create_timer(seconds).timeout


## Parses a RIFF/WAVE file: format, sample count and level information.
func _wav_info(path: String) -> Dictionary:
	var out := {"ok": false, "format": 0, "channels": 0, "rate": 0, "bits": 0, "samples": 0, "bytes": 0, "peak": 0.0, "first": 0.0, "last": 0.0, "rms": 0.0}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return out
	out["bytes"] = f.get_length()
	if f.get_buffer(4).get_string_from_ascii() != "RIFF":
		return out
	f.get_32()
	if f.get_buffer(4).get_string_from_ascii() != "WAVE":
		return out
	var data_off := -1
	var data_len := 0
	while f.get_position() + 8 <= f.get_length():
		var id := f.get_buffer(4).get_string_from_ascii()
		var len := f.get_32()
		if id == "fmt ":
			out["format"] = f.get_16()
			out["channels"] = f.get_16()
			out["rate"] = f.get_32()
			f.get_32()
			f.get_16()
			out["bits"] = f.get_16()
			if len > 16:
				f.seek(f.get_position() + (len - 16))
		elif id == "data":
			data_off = f.get_position()
			data_len = len
			break
		else:
			f.seek(f.get_position() + len + (len & 1))
	if data_off < 0 or data_len <= 0:
		return out
	var count := data_len / 2
	out["samples"] = count
	if count <= 0:
		return out
	# Peak and RMS over a spread of the file (first, middle and last windows).
	var win := mini(count, 12000)
	var offsets := [0, maxi(0, count / 2 - win / 2), maxi(0, count - win)]
	var peak := 0.0
	var sq := 0.0
	var n := 0
	for off in offsets:
		f.seek(data_off + int(off) * 2)
		for i in win:
			if f.get_position() + 2 > data_off + data_len:
				break
			var v := float(f.get_16()) / 32768.0
			peak = maxf(peak, absf(v))
			sq += v * v
			n += 1
	out["peak"] = peak
	out["rms"] = sqrt(sq / maxf(1.0, float(n)))
	f.seek(data_off)
	out["first"] = float(f.get_16()) / 32768.0
	f.seek(data_off + (count - 1) * 2)
	out["last"] = float(f.get_16()) / 32768.0
	out["ok"] = true
	return out


# ---------------------------------------------------------------------------
# A. Audio assets
# ---------------------------------------------------------------------------
func _section_audio_assets() -> void:
	var total_bytes := 0
	var file_count := 0
	var wav_dirs := ["music", "ambience", "sfx"]
	for d in wav_dirs:
		var da := DirAccess.open("res://assets/audio/" + str(d))
		_check(da != null, "folder res://assets/audio/%s exists" % str(d))
		if da == null:
			continue
		for fn in da.get_files():
			if fn.ends_with(".wav"):
				file_count += 1
				total_bytes += FileAccess.get_file_as_bytes("res://assets/audio/%s/%s" % [str(d), fn]).size()
	_eq(file_count, 51, "51 WAV files generated (4 music + 2 jingles + 2 ambience + 43 SFX)")
	_check(total_bytes >= 4500000 and total_bytes <= 6000000, "total audio size in range (%d bytes)" % total_bytes)

	for track in AudioScript.MUSIC_TRACKS.keys():
		var name := str(AudioScript.MUSIC_TRACKS[track])
		var path := "res://assets/audio/music/%s.wav" % name
		_check(FileAccess.file_exists(path), "music file %s.wav exists" % name)
		_check(FileAccess.file_exists(path + ".import"), "music import %s.wav.import exists" % name)
		var info := _wav_info(path)
		_check(bool(info["ok"]), "%s.wav is a valid RIFF/WAVE file" % name)
		_eq(int(info["format"]), 1, "%s.wav is PCM" % name)
		_eq(int(info["channels"]), 1, "%s.wav is mono" % name)
		_eq(int(info["rate"]), 22050, "%s.wav is 22050 Hz" % name)
		_eq(int(info["bits"]), 16, "%s.wav is 16-bit" % name)
		var dur := float(info["samples"]) / 22050.0
		var rng: Array = MUSIC_DUR.get(track, [8.0, 30.0])
		_check(dur >= float(rng[0]) and dur <= float(rng[1]), "%s.wav duration %.2f s inside %s" % [name, dur, str(rng)])
		_check(float(info["peak"]) > 0.05, "%s.wav is not silent (peak %.3f)" % [name, float(info["peak"])])
		_check(float(info["rms"]) > 0.01, "%s.wav has body (rms %.3f)" % [name, float(info["rms"])])
		# Loop seam: the last sample runs back into the first without a click.
		var jump := absf(float(info["last"]) - float(info["first"]))
		_check(jump < 0.02, "%s.wav loop seam is smooth (jump %.4f)" % [name, jump])

	for jingle in AudioScript.JINGLES.keys():
		var jname := str(AudioScript.JINGLES[jingle])
		var jpath := "res://assets/audio/music/%s.wav" % jname
		_check(FileAccess.file_exists(jpath), "jingle file %s.wav exists" % jname)
		_check(FileAccess.file_exists(jpath + ".import"), "jingle import %s.wav.import exists" % jname)
		var jinfo := _wav_info(jpath)
		_check(bool(jinfo["ok"]), "%s.wav is a valid RIFF/WAVE file" % jname)
		var jdur := float(jinfo["samples"]) / 22050.0
		var jrng: Array = JINGLE_DUR.get(jingle, [1.0, 6.0])
		_check(jdur >= float(jrng[0]) and jdur <= float(jrng[1]), "%s.wav duration %.2f s inside %s" % [jname, jdur, str(jrng)])
		_check(float(jinfo["peak"]) > 0.05, "%s.wav is not silent (peak %.3f)" % [jname, float(jinfo["peak"])])
		_eq(int(jinfo["rate"]), 22050, "%s.wav is 22050 Hz" % jname)

	for amb in AudioScript.AMBIENCE_TRACKS.keys():
		var aname := str(AudioScript.AMBIENCE_TRACKS[amb])
		var apath := "res://assets/audio/ambience/%s.wav" % aname
		_check(FileAccess.file_exists(apath), "ambience file %s.wav exists" % aname)
		_check(FileAccess.file_exists(apath + ".import"), "ambience import %s.wav.import exists" % aname)
		var ainfo := _wav_info(apath)
		_check(bool(ainfo["ok"]), "%s.wav is a valid RIFF/WAVE file" % aname)
		var adur := float(ainfo["samples"]) / 22050.0
		var arng: Array = AMBIENCE_DUR.get(amb, [8.0, 16.0])
		_check(adur >= float(arng[0]) and adur <= float(arng[1]), "%s.wav duration %.2f s inside %s" % [aname, adur, str(arng)])
		_check(float(ainfo["peak"]) > 0.02 and float(ainfo["rms"]) > 0.004, "%s.wav is audible (peak %.3f rms %.4f)" % [aname, float(ainfo["peak"]), float(ainfo["rms"])])
		var ajump := absf(float(ainfo["last"]) - float(ainfo["first"]))
		_check(ajump < 0.02, "%s.wav loop seam is smooth (jump %.4f)" % [aname, ajump])

	_eq(AudioScript.SFX_IDS.size(), 43, "43 SFX ids registered")
	var seen := {}
	var sfx_ok := 0
	for id in AudioScript.SFX_IDS:
		var sid := str(id)
		var spath := "res://assets/audio/sfx/sfx_%s.wav" % sid
		if seen.has(sid):
			_check(false, "duplicate SFX id %s" % sid)
			continue
		seen[sid] = true
		if not FileAccess.file_exists(spath) or not FileAccess.file_exists(spath + ".import"):
			_check(false, "SFX file and import exist for %s" % sid)
			continue
		var sinfo := _wav_info(spath)
		var sdur := float(sinfo["samples"]) / 22050.0
		if bool(sinfo["ok"]) and sdur >= 0.02 and sdur <= 3.0 and float(sinfo["peak"]) > 0.0:
			sfx_ok += 1
		else:
			_check(false, "SFX %s valid (dur %.3f peak %.3f)" % [sid, sdur, float(sinfo["peak"])])
		_eq(int(sinfo["rate"]), 22050, "SFX %s is 22050 Hz" % sid)
		_eq(int(sinfo["bits"]), 16, "SFX %s is 16-bit" % sid)
	_eq(sfx_ok, 43, "all 43 SFX files are valid, non-silent and short")
	# Coverage of the requested sound groups.
	var required := [
		"ui_move", "ui_confirm", "ui_back", "ui_deny",
		"swing_sword", "swing_axe", "bow_shot", "fireball_cast", "radiant_cast", "ice_blast",
		"enemy_slash", "knife_throw", "boss_swing", "boss_whirl", "boss_slam", "boss_roar", "boss_die",
		"hit", "hit_crit", "arrow_hit", "magic_hit", "player_hurt", "enemy_die",
		"heal", "potion", "shield_up", "shield_break", "buff", "enrage", "rally", "summon_horn",
		"pickup", "chest_open", "crate_break", "reward",
		"rope_hit", "rope_break", "rescue", "hero_downed", "revive", "cast_fail",
	]
	for rid in required:
		_check(AudioScript.SFX_IDS.has(str(rid)), "SFX '%s' exists" % str(rid))
	# The generator script is kept in art_src.
	var gen_path := ProjectSettings.globalize_path("res://").path_join("../art_src/audio/audio_sheet.py").simplify_path()
	_check(FileAccess.file_exists(gen_path), "audio generator art_src/audio/audio_sheet.py exists")


# ---------------------------------------------------------------------------
# B. Audio director
# ---------------------------------------------------------------------------
func _last_sfx() -> String:
	return str(_au().get_debug_state().get("lastSfx", ""))


func _section_audio_director() -> void:
	await _wait_frames(2)
	_check(root.has_node("Audio"), "autoload Audio is present")
	if not root.has_node("Audio"):
		return
	# Force the locked state: no gesture has been sent to the director yet.
	_au().set("_unlocked", false)
	_au().stop_music(0.02)
	_au().stop_ambience(0.02)
	await _wait_secs(0.15)
	_au().reset_debug()

	# --- locked until a player gesture ---
	_eq(_au().is_unlocked(), false, "audio starts locked before any player gesture")
	_au().play_music("menu")
	var locked_dbg: Dictionary = _au().get_debug_state()
	_eq(str(locked_dbg.get("musicRequested", "")), "menu", "request made before the gesture is remembered")
	if not _au().is_unlocked():
		_eq(bool(locked_dbg.get("musicPlaying", true)), false, "no music plays while locked")
		_eq(bool(_au().play_sfx("ui_confirm")), false, "SFX is refused while locked")
		_eq(int(locked_dbg.get("sfxCount", -1)), 0, "no SFX voice started while locked")
	_au().play_ambience("forest")

	# Gesture: a key press unlocks and starts the pending request.
	var gesture_ev := InputEventKey.new()
	gesture_ev.keycode = KEY_SPACE
	gesture_ev.pressed = true
	_au()._input(gesture_ev)
	_check(_au().is_unlocked(), "a key press unlocks audio")
	_check(int(_au().get_debug_state().get("gestures", 0)) >= 1, "gesture counted (%d)" % int(_au().get_debug_state().get("gestures", 0)))
	await _wait_secs(0.9)
	var dbg: Dictionary = _au().get_debug_state()
	_eq(str(dbg.get("playingTrack", "")), "menu", "pending menu music starts after the gesture")
	_check(bool(dbg.get("musicPlaying", false)), "menu music is playing")
	_eq(str(_au().current_music()), "menu", "current_music() reports menu")
	_eq(str(dbg.get("ambience", "")), "forest", "pending forest ambience starts after the gesture")
	_check(bool(dbg.get("ambiencePlaying", false)), "forest ambience is playing")
	_eq(str(_au().current_ambience()), "forest", "current_ambience() reports forest")

	# Second gesture does nothing (unlocked already).
	var gestures_before := int(dbg.get("gestures", 0))
	_au()._input(gesture_ev)
	_eq(int(_au().get_debug_state().get("gestures", -1)), gestures_before, "later gestures are not counted")

	# --- music switching with crossfade ---
	_au().reset_debug()
	_au().play_music("explore")
	_eq(str(_au().current_music()), "explore", "play_music('explore') requests explore")
	await _wait_secs(0.9)
	dbg = _au().get_debug_state()
	_eq(str(dbg.get("playingTrack", "")), "explore", "explore track plays after the fade")
	_eq(str(dbg.get("musicLog", [])[-1]), "explore", "music log records the switch")
	for track in ["combat", "boss"]:
		_au().play_music(str(track))
		await _wait_secs(0.9)
		_eq(str(_au().get_debug_state().get("playingTrack", "")), str(track), "%s track plays after the fade" % str(track))
	_au().play_music("boss")
	await _wait_secs(0.2)
	var same_log: Array = _au().get_debug_state().get("musicLog", [])
	_eq(str(same_log[-1]), "boss", "re-requesting the same track is a no-op")
	_eq(int(same_log.size()), 3, "no duplicate log entry for the same track")
	_au().play_music("nope_missing")
	_check(_au().get_debug_state().get("missing", []).has("music:nope_missing"), "unknown music is recorded as missing")
	_eq(str(_au().current_music()), "", "unknown music request falls back to silence")

	# --- ambience switching + stop ---
	_au().play_ambience("hall")
	await _wait_secs(1.0)
	dbg = _au().get_debug_state()
	_eq(str(dbg.get("ambience", "")), "hall", "ambience switches to hall")
	_check(bool(dbg.get("ambiencePlaying", false)), "hall ambience plays")
	_au().play_ambience("nope")
	_check(_au().get_debug_state().get("missing", []).has("ambience:nope"), "unknown ambience is recorded as missing")
	_eq(str(_au().current_ambience()), "", "unknown ambience falls back to silence")
	_au().play_ambience("forest")
	await _wait_secs(1.0)
	_au().stop_ambience(0.1)
	await _wait_secs(0.45)
	dbg = _au().get_debug_state()
	_eq(str(dbg.get("ambience", "")), "", "stop_ambience clears the ambience")
	_eq(bool(dbg.get("ambiencePlaying", true)), false, "ambience voice stops")

	# --- cues (missions.json) ---
	_au().reset_debug()
	_au().play_music("menu")
	await _wait_secs(0.8)
	_au().play_cue("mission_1_explore")
	_eq(str(_au().current_music()), "explore", "cue mission_1_explore -> explore")
	_au().play_cue("mission_1_combat")
	_eq(str(_au().current_music()), "combat", "cue mission_1_combat -> combat")
	_au().play_cue("boss_rusk")
	_eq(str(_au().current_music()), "boss", "cue boss_rusk -> boss")
	await _wait_secs(0.8)
	_eq(str(_au().get_debug_state().get("playingTrack", "")), "boss", "boss cue reaches the audio output")
	_au().play_cue("")
	_eq(str(_au().current_music()), "" , "empty cue stops the music request")
	await _wait_secs(0.8)
	_eq(bool(_au().get_debug_state().get("musicPlaying", true)), false, "empty cue stops the music voice")
	_au().play_cue("unknown_cue")
	_eq(str(_au().current_music()), "", "unknown cue does not start music")

	# --- victory / defeat jingles ---
	_au().play_music("combat")
	await _wait_secs(0.8)
	_au().reset_debug()
	_au().play_cue("mission_1_victory")
	dbg = _au().get_debug_state()
	_eq(str(dbg.get("jingle", "")), "victory", "cue mission_1_victory plays the victory jingle")
	_eq(str(_au().current_music()), "", "victory jingle stops the music request")
	_eq(str(dbg.get("jingleLog", [])[-1]), "victory", "victory logged")
	await _wait_secs(0.8)
	_eq(bool(_au().get_debug_state().get("musicPlaying", true)), false, "music is silent under the victory jingle")
	_au().play_music("explore")
	await _wait_secs(0.8)
	_au().play_victory()
	_eq(str(_au().get_debug_state().get("jingleLog", [])[-1]), "victory", "play_victory logs victory")
	await _wait_secs(0.7)
	_eq(bool(_au().get_debug_state().get("musicPlaying", true)), false, "play_victory fades the music out")
	_au().play_defeat()
	dbg = _au().get_debug_state()
	_eq(str(dbg.get("jingle", "")), "defeat", "play_defeat plays the defeat jingle")
	_eq(str(dbg.get("jingleLog", [])[-1]), "defeat", "defeat logged")
	_check(AudioScript.JINGLES.has("victory") and AudioScript.JINGLES.has("defeat"), "both jingles registered")

	# --- per-screen music ---
	_au().on_screen("main_menu")
	_eq(str(_au().current_music()), "menu", "screen main_menu -> menu music")
	_eq(str(_au().get_debug_state().get("screen", "")), "main_menu", "on_screen records the screen")
	_au().play_ambience("forest")
	_au().on_screen("character_select")
	_eq(str(_au().current_music()), "menu", "screen character_select -> menu music")
	_eq(str(_au().current_ambience()), "", "menu screens stop the ambience")
	for screen_name in ["multiplayer", "lobby", "settings", "credits"]:
		_au().play_music("boss")
		_au().on_screen(str(screen_name))
		_eq(str(_au().current_music()), "menu", "screen %s -> menu music" % str(screen_name))
	_au().play_music("menu")
	await _wait_secs(0.7)
	_au().on_screen("combat_arena")
	_eq(str(_au().current_music()), "combat", "screen combat_arena -> combat music")
	await _wait_secs(0.8)
	_eq(str(_au().get_debug_state().get("playingTrack", "")), "combat", "arena music reaches the audio output")
	_eq(str(_au().current_ambience()), "", "combat arena has no ambience")
	_au().on_screen("mission")
	_eq(str(_au().current_music()), "combat", "screen mission leaves the mission cue alone")
	_eq(str(_au().current_ambience()), "", "screen mission does not force an ambience")

	# --- SFX: every id plays once ---
	_au().play_music("")
	await _wait_secs(0.1)
	_au().reset_debug()
	var played := 0
	for id in AudioScript.SFX_IDS:
		if _au().play_sfx(str(id)):
			played += 1
	_eq(played, 43, "all 43 SFX ids start a voice")
	dbg = _au().get_debug_state()
	_eq(int(dbg.get("sfxCount", 0)), 43, "sfxCount counts 43 voices")
	_eq(dbg.get("missing", []).size(), 0, "no missing audio while playing the whole SFX set")
	_eq(str(dbg.get("lastSfx", "")), "step", "lastSfx reports the last id")
	_check((dbg.get("recentSfx", []) as Array).size() > 0, "recentSfx log filled")
	_eq(bool(_au().play_sfx("bogus_sfx")), false, "unknown SFX id returns false")
	_check(_au().get_debug_state().get("missing", []).has("sfx:bogus_sfx"), "unknown SFX id is recorded as missing")
	# Minimum interval throttle.
	_au().reset_debug()
	_check(_au().play_sfx("hit"), "first 'hit' plays")
	_eq(bool(_au().play_sfx("hit")), false, "second 'hit' within 50 ms is throttled")
	# Volume / pitch arguments are accepted.
	_au().reset_debug()
	_check(_au().play_sfx("ui_confirm", -6.0, 1.2, 0.05), "play_sfx accepts volume, pitch and jitter")

	# --- combat event -> SFX mapping ---
	var cases: Array = [
		[{"type": "cast_completed", "vfx": "sword_slash", "team": "hero"}, "swing_sword", "hero sword slash"],
		[{"type": "cast_completed", "vfx": "axe_slash", "team": "hero"}, "swing_axe", "hero axe slash"],
		[{"type": "cast_completed", "vfx": "enemy_slash", "team": "enemy"}, "enemy_slash", "enemy slash"],
		[{"type": "cast_completed", "vfx": "boss_cleave", "team": "enemy"}, "boss_swing", "boss cleave"],
		[{"type": "cast_completed", "vfx": "boss_whirlwind", "team": "enemy"}, "boss_whirl", "boss whirlwind"],
		[{"type": "cast_completed", "vfx": "boss_ground_slam", "team": "enemy"}, "boss_slam", "boss ground slam"],
		[{"type": "cast_completed", "vfx": "arrow_shot", "team": "hero"}, "bow_shot", "archer arrow shot"],
		[{"type": "cast_completed", "vfx": "volley", "team": "hero"}, "bow_shot", "archer volley"],
		[{"type": "cast_completed", "vfx": "enemy_knife", "team": "enemy"}, "knife_throw", "bandit knife"],
		[{"type": "cast_completed", "vfx": "fireball", "team": "hero"}, "fireball_cast", "mage fireball"],
		[{"type": "cast_completed", "vfx": "radiant_bolt", "team": "hero"}, "radiant_cast", "templar radiant bolt"],
		[{"type": "cast_completed", "vfx": "ice_blast", "team": "hero"}, "ice_blast", "mage ice blast"],
		[{"type": "cast_completed", "vfx": "heal_aoe", "team": "hero"}, "heal", "healer heal burst"],
		[{"type": "cast_completed", "vfx": "shield", "team": "hero"}, "shield_up", "templar shield"],
		[{"type": "cast_completed", "vfx": "enrage_aura", "team": "enemy"}, "enrage", "berserker enrage"],
		[{"type": "cast_completed", "vfx": "bandit_rally", "team": "enemy"}, "rally", "commander rally"],
		[{"type": "cast_completed", "vfx": "boss_reinforcements", "team": "enemy"}, "summon_horn", "boss reinforcements"],
		[{"type": "cast_completed", "vfx": "", "ability_kind": "melee_arc", "team": "hero"}, "swing_sword", "melee arc by kind"],
		[{"type": "cast_completed", "vfx": "", "ability_kind": "melee_arc", "team": "enemy"}, "enemy_slash", "enemy melee arc by kind"],
		[{"type": "cast_completed", "vfx": "", "ability_kind": "projectile", "team": "enemy"}, "bow_shot", "enemy projectile by kind"],
		[{"type": "cast_completed", "vfx": "", "ability_kind": "self_buff", "team": "hero"}, "buff", "self buff by kind"],
		[{"type": "projectile_hit", "damage": {"damage_type": "physical"}}, "arrow_hit", "arrow impact"],
		[{"type": "projectile_hit", "damage": {"damage_type": "magic"}}, "magic_hit", "magic impact"],
		[{"type": "damage", "amount": 10.0, "target": null}, "hit", "enemy takes a hit"],
		[{"type": "damage", "amount": 10.0, "crit": true, "target": null}, "hit_crit", "critical hit"],
		[{"type": "heal", "amount": 12.0}, "heal", "heal event"],
		[{"type": "shield_applied", "pool": 30.0}, "shield_up", "shield applied"],
		[{"type": "shield_broken", "pool": 0.0}, "shield_break", "shield broken"],
		[{"type": "buff_applied", "name": "battle_fury"}, "buff", "buff applied"],
		[{"type": "area_pulse", "kind": "heal", "radius": 60.0}, "heal", "healing pulse"],
		[{"type": "area_pulse", "kind": "freeze", "radius": 60.0}, "ice_blast", "freeze pulse"],
		[{"type": "area_pulse", "kind": "damage", "radius": 100.0}, "boss_slam", "wide damage pulse"],
		[{"type": "rope_hit"}, "rope_hit", "rope hit"],
		[{"type": "rope_broken"}, "rope_break", "rope broken"],
		[{"type": "reward_granted"}, "reward", "civilian reward"],
		[{"type": "civilian_rescued"}, "rescue", "civilian rescued"],
	]
	for entry in cases:
		_au().reset_debug()
		_au().on_combat_event(entry[0] as Dictionary, false)
		_eq(_last_sfx(), str(entry[1]), "event %s -> %s" % [str(entry[2]), str(entry[1])])

	# Hero-targeted events.
	_au().reset_debug()
	_au().on_combat_event({"type": "damage", "amount": 9.0, "target": null}, true)
	_eq(_last_sfx(), "player_hurt", "hero takes damage -> player_hurt")
	_au().reset_debug()
	_au().on_combat_event({"type": "downed"}, true)
	_eq(_last_sfx(), "hero_downed", "hero downed -> hero_downed")
	_au().reset_debug()
	_au().on_combat_event({"type": "revived"}, true)
	_eq(_last_sfx(), "revive", "hero revived -> revive (targeted)")
	_au().reset_debug()
	_au().on_combat_event({"type": "revived"}, false)
	_eq(_last_sfx(), "", "teammate revived does not play the hero revive sound")
	_au().reset_debug()
	_au().on_combat_event({"type": "damage", "amount": 0.0, "is_dot": true, "target": null}, false)
	_eq(_last_sfx(), "", "damage over time ticks on enemies are silent")
	_au().reset_debug()
	_au().on_combat_event({"type": "damage", "amount": 4.0, "is_dot": true, "target": null}, true)
	_eq(_last_sfx(), "player_hurt", "hero damage over time still warns the player")

	# Deaths: boss vs regular enemy.
	var boss_c: Combatant = CombatantScript.new()
	boss_c.id = "boss_rusk"
	boss_c.team = "enemy"
	_au().reset_debug()
	_au().on_combat_event({"type": "death", "target": boss_c}, false)
	_eq(_last_sfx(), "boss_die", "boss death -> boss_die")
	var bandit_c: Combatant = CombatantScript.new()
	bandit_c.id = "bandit_swordsman_1"
	bandit_c.team = "enemy"
	_au().reset_debug()
	_au().on_combat_event({"type": "death", "target": bandit_c}, false)
	_eq(_last_sfx(), "enemy_die", "bandit death -> enemy_die")

	# --- debug state surface ---
	_au().reset_debug()
	_au().play_sfx("ui_move")
	dbg = _au().get_debug_state()
	for key in ["unlocked", "gestures", "screen", "musicRequested", "music", "musicPlaying", "playingTrack", "ambience", "ambiencePlaying", "jingle", "sfxCount", "lastSfx", "recentSfx", "musicLog", "jingleLog", "missing", "tracks", "ambienceTracks", "jingles", "sfxIds", "busMusic", "busSfx", "musicVolumeDb", "sfxVolumeDb"]:
		_check(dbg.has(str(key)), "debug state has '%s'" % str(key))
	_check(int(dbg.get("busMusic", -1)) >= 0, "Music bus exists (index %d)" % int(dbg.get("busMusic", -1)))
	_check(int(dbg.get("busSfx", -1)) >= 0, "SFX bus exists (index %d)" % int(dbg.get("busSfx", -1)))
	_eq((dbg.get("tracks", []) as Array).size(), 4, "four music tracks registered")
	_eq((dbg.get("ambienceTracks", []) as Array).size(), 2, "two ambience loops registered")
	_eq((dbg.get("jingles", []) as Array).size(), 2, "two jingles registered")
	_eq((dbg.get("sfxIds", []) as Array).size(), 43, "43 SFX ids in the debug state")
	# debug_command hooks used by the browser checks.
	_au().reset_debug()
	_au().debug_command("sfx", {"id": "reward"})
	_eq(_last_sfx(), "reward", "debug_command sfx plays a sound")
	_au().debug_command("music", {"track": "boss"})
	_eq(str(_au().current_music()), "boss", "debug_command music selects a track")
	_au().debug_command("cue", {"cue": "mission_1_combat"})
	_eq(str(_au().current_music()), "combat", "debug_command cue applies a mission cue")
	_au().debug_command("reset", {})
	_eq(int(_au().get_debug_state().get("sfxCount", -1)), 0, "debug_command reset clears counters")
	_au().stop_music(0.05)
	_au().stop_ambience(0.05)
	await _wait_secs(0.3)


# ---------------------------------------------------------------------------
# C. UI sounds
# ---------------------------------------------------------------------------
func _section_ui_sounds() -> void:
	await _wait_frames(2)
	if not _au().is_unlocked():
		_au().debug_command("unlock", {})
	_au().reset_debug()
	var base = load("res://src/ui/screen_base.gd").new()
	root.add_child(base)
	keep_alive.append(base)
	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_ALL
	root.add_child(btn)
	base._wire_hover_focus(btn)
	btn.focus_entered.emit()
	_eq(_last_sfx(), "ui_move", "focusing a wired button plays ui_move")
	_au().reset_debug()
	btn.pressed.emit()
	_eq(_last_sfx(), "ui_confirm", "pressing a wired button plays ui_confirm")
	_au().reset_debug()
	var back := Button.new()
	root.add_child(back)
	base._wire_hover_focus(back, "ui_back")
	back.pressed.emit()
	_eq(_last_sfx(), "ui_back", "custom click sound (ui_back) is used when given")
	_au().reset_debug()
	var quiet := Button.new()
	root.add_child(quiet)
	base._wire_hover_focus(quiet, "")
	quiet.pressed.emit()
	_eq(_last_sfx(), "", "empty click sound keeps the button silent")
	_au().reset_debug()
	btn.mouse_entered.emit()
	_check(btn.has_focus(), "hovering a wired button grabs focus")
	_eq(_last_sfx(), "ui_move", "hover focus plays ui_move")
	for n in [btn, back, quiet]:
		n.queue_free()


# ---------------------------------------------------------------------------
# I. Project config
# ---------------------------------------------------------------------------
func _section_project_config() -> void:
	# Settings._ready() applies the input map (including the controller menu
	# buttons), so wait for the autoloads before reading InputMap.
	await _wait_frames(2)
	var project := _read_text("res://project.godot")
	_check(project.contains("Audio=\"*res://src/audio/audio_director.gd\""), "Audio autoload registered in project.godot")
	_check(project.contains("config/version=\"1.0.0\""), "project version is 1.0.0 (Phase 10 release)")
	_eq(int(ProjectSettings.get_setting("display/window/size/viewport_width", 0)), 640, "logical viewport width 640")
	_eq(int(ProjectSettings.get_setting("display/window/size/viewport_height", 0)), 360, "logical viewport height 360")
	_eq(str(ProjectSettings.get_setting("display/window/stretch/mode", "")), "canvas_items", "stretch mode canvas_items (scales to the window)")
	_eq(str(ProjectSettings.get_setting("display/window/stretch/aspect", "")), "keep", "stretch aspect keep (no distortion)")
	_check(project.contains("textures/canvas_textures/default_texture_filter=0"), "nearest neighbour filtering for pixel art")
	# Input map: every gameplay action has a key binding and a controller binding.
	var actions := ["move_left", "move_right", "jump", "interact", "revive", "pause", "crouch", "primary_attack", "use_ability", "block", "dash", "use_potion", "aim_up"]
	# Mouse-bound actions: primary attack and block are the left / right mouse
	# buttons on keyboard + mouse (and also have keyboard / pad bindings where
	# the action map provides them).
	var mouse_actions := ["primary_attack", "block"]
	var key_ok := 0
	var mouse_ok := 0
	var pad_ok := 0
	var pad_events := 0
	for a in actions:
		var an := str(a)
		if not InputMap.has_action(an):
			_check(false, "action %s exists" % an)
			continue
		var has_key := false
		var has_mouse := false
		var has_pad := false
		for ev in InputMap.action_get_events(an):
			if ev is InputEventKey:
				has_key = true
			elif ev is InputEventMouseButton:
				has_mouse = true
			elif ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
				has_pad = true
				pad_events += 1
		if mouse_actions.has(an):
			if has_mouse:
				mouse_ok += 1
			else:
				_check(false, "action %s has a mouse binding" % an)
		elif has_key:
			key_ok += 1
		else:
			_check(false, "action %s has a keyboard binding" % an)
		if has_pad:
			pad_ok += 1
	_check(key_ok == actions.size() - mouse_actions.size(), "all keyboard gameplay actions have key bindings (%d/%d)" % [key_ok, actions.size() - mouse_actions.size()])
	_eq(mouse_ok, mouse_actions.size(), "primary attack and block are bound to the mouse buttons")
	_check(pad_ok >= actions.size() - 2, "controller bindings present on the gameplay actions (%d/%d)" % [pad_ok, actions.size()])
	_check(InputMap.has_action("ui_accept") and InputMap.has_action("ui_cancel"), "UI accept/cancel actions exist for keyboard + pad menu navigation")
	_check(pad_events >= 10, "gamepad events in the input map (%d)" % pad_events)
	# Menu navigation with a controller: ui_accept / ui_cancel carry pad buttons.
	var ui_pad := 0
	for ui_action in ["ui_accept", "ui_cancel"]:
		for ev in InputMap.action_get_events(str(ui_action)):
			if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
				ui_pad += 1
	_check(ui_pad >= 2, "ui_accept / ui_cancel accept gamepad input (%d pad events)" % ui_pad)
	var ui_dpad := 0
	for ui_action in ["ui_up", "ui_down", "ui_left", "ui_right"]:
		for ev in InputMap.action_get_events(str(ui_action)):
			if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
				ui_dpad += 1
	_check(ui_dpad >= 4, "ui_up / ui_down / ui_left / ui_right accept the d-pad and stick (%d pad events)" % ui_dpad)


# ---------------------------------------------------------------------------
# D. Main menu
# ---------------------------------------------------------------------------
func _section_main_menu() -> void:
	await _wait_frames(2)
	if not _au().is_unlocked():
		_au().debug_command("unlock", {})
	_au().reset_debug()
	var menu = load("res://src/ui/main_menu.gd").new()
	menu.setup({})
	root.add_child(menu)
	keep_alive.append(menu)
	await _wait_frames(5)
	var dbg: Dictionary = menu.get_debug_state()
	_eq(str(dbg.get("music", "")), "menu", "main menu requests menu music")
	_eq(str(_au().current_music()), "menu", "Audio plays the menu track on the main menu")
	_eq(str(_au().current_ambience()), "", "main menu has no ambience")
	var fx: Dictionary = dbg.get("focusFx", {})
	for key in ["highlight", "pulse", "glintSweep"]:
		_check(fx.has(str(key)), "main menu focus effects expose '%s'" % str(key))
	var t0 := float(dbg.get("time", -1.0))
	await _wait_secs(0.25)
	var dbg2: Dictionary = menu.get_debug_state()
	var t1 := float(dbg2.get("time", -1.0))
	_check(t1 > t0, "main menu animation clock advances (%.2f -> %.2f)" % [t0, t1])
	_check(float((dbg2.get("focusFx", {}) as Dictionary).get("pulse", -1.0)) >= 0.0, "focus pulse value is valid")
	_check(str(dbg2.get("footerHint", "")).find("F11: FULLSCREEN") >= 0, "footer hint lists F11 fullscreen")
	_exp_screens_present("main menu", menu, ["PLAY SOLO", "COMBAT ARENA"])
	# Buttons carry the hover / click sounds.
	var btns: Array = menu.find_children("*", "Button", true, false)
	_check(btns.size() >= 4, "main menu has at least 4 buttons (%d)" % btns.size())
	if not btns.is_empty():
		_au().reset_debug()
		(btns[0] as Button).focus_entered.emit()
		_eq(_last_sfx(), "ui_move", "main menu button focus plays ui_move")
		_au().reset_debug()
		(btns[0] as Button).pressed.emit()
		_check(["ui_confirm", "ui_back"].has(_last_sfx()), "main menu button click plays a UI sound (%s)" % _last_sfx())
	await _wait_secs(0.1)
	menu.queue_free()
	keep_alive.erase(menu)
	await _wait_frames(2)


func _exp_screens_present(label: String, screen: Node, texts: Array) -> void:
	var found := []
	for b in screen.find_children("*", "Button", true, false):
		found.append(str((b as Button).text))
	for t in texts:
		_check(found.has(str(t)), "%s shows button '%s'" % [label, str(t)])


# ---------------------------------------------------------------------------
# E. Character select
# ---------------------------------------------------------------------------
func _section_character_select() -> void:
	_au().reset_debug()
	var cs = load("res://src/ui/character_select.gd").new()
	cs.setup({"mode": "solo"})
	root.add_child(cs)
	keep_alive.append(cs)
	await _wait_frames(5)
	var dbg: Dictionary = cs.get_debug_state()
	_check(dbg.has("startPulse"), "character select exposes startPulse")
	_check(dbg.has("time"), "character select exposes its animation clock")
	var pulse_locked := bool(dbg.get("startPulse", true))
	_eq(pulse_locked, false, "START pulse is off before a hero is picked")
	_au().reset_debug()
	cs._on_card_hovered(2)
	_eq(_last_sfx(), "ui_move", "hovering a hero card plays ui_move")
	await _wait_frames(2)
	_au().reset_debug()
	cs._on_card_chosen(2)
	await _wait_frames(2)
	dbg = cs.get_debug_state()
	_eq(str(dbg.get("selectedId", "")), "berserker", "choosing card 3 selects the berserker")
	_eq(_last_sfx(), "ui_confirm", "selecting a hero plays ui_confirm")
	_check(bool(dbg.get("startEnabled", false)), "START enables after the pick")
	_check(bool(dbg.get("startPulse", false)), "START pulse turns on once the selection is ready")
	var t0 := float(dbg.get("time", -1.0))
	await _wait_secs(0.2)
	_check(float(cs.get_debug_state().get("time", -1.0)) > t0, "character select animation clock advances")
	# Hovering the already hovered card is silent; another card plays ui_move.
	_au().reset_debug()
	cs._on_card_hovered(2)
	_eq(_last_sfx(), "", "re-hovering the same card stays silent")
	_au().reset_debug()
	cs._on_card_hovered(1)
	_eq(_last_sfx(), "ui_move", "moving to another card plays ui_move")
	_au().reset_debug()
	var back_btn: Button = null
	for b in cs.find_children("*", "Button", true, false):
		if str((b as Button).text) == "BACK":
			back_btn = b as Button
	_check(back_btn != null, "BACK button exists")
	if back_btn != null:
		back_btn.pressed.emit()
		_eq(_last_sfx(), "ui_back", "BACK button plays ui_back")
	cs.queue_free()
	keep_alive.erase(cs)
	await _wait_frames(2)


# ---------------------------------------------------------------------------
# G. Lobby
# ---------------------------------------------------------------------------
func _section_lobby() -> void:
	var lobby = load("res://src/ui/lobby_screen.gd").new()
	root.add_child(lobby)
	keep_alive.append(lobby)
	await _wait_frames(5)
	var dbg: Dictionary = lobby.get_debug_state()
	var portraits: Dictionary = dbg.get("portraits", {})
	_eq(portraits.size(), 5, "lobby builds portraits for all 5 heroes")
	for hid in ["archer", "templar", "berserker", "healer", "mage"]:
		var pr: Dictionary = portraits.get(str(hid), {})
		_eq(str(pr.get("source", "")), "frames", "%s portrait comes from its SpriteFrames" % str(hid))
		_check(bool(pr.get("texture", false)), "%s portrait has a texture" % str(hid))
		_eq(int(pr.get("x", -1)), 32, "%s portrait crop x" % str(hid))
		_eq(int(pr.get("y", -1)), 21, "%s portrait crop y" % str(hid))
		_eq(int(pr.get("w", -1)), 32, "%s portrait crop width" % str(hid))
		_eq(int(pr.get("h", -1)), 32, "%s portrait crop height" % str(hid))
		_check(str(pr.get("path", "")).ends_with("%s/%s_frames.tres" % [str(hid), str(hid)]), "%s portrait uses the hero frame set" % str(hid))
	var t0 := float(dbg.get("time", -1.0))
	var p0 := float(dbg.get("pulse", -1.0))
	await _wait_secs(0.45)
	dbg = lobby.get_debug_state()
	var t1 := float(dbg.get("time", -1.0))
	_check(t1 > t0, "lobby pulse clock advances (%.2f -> %.2f)" % [t0, t1])
	var p1 := float(dbg.get("pulse", -1.0))
	_check(p0 >= 0.0 and p1 <= 1.0 and not is_equal_approx(p0, p1), "ready / connection pulse animates (%.2f -> %.2f)" % [p0, p1])
	_check(str(dbg.get("view", "")) == "lobby", "lobby debug view id")
	_check(dbg.has("roomCode") and dbg.has("hostId") and dbg.has("players") and dbg.has("you"), "lobby debug state lists room code, host, players and local player")
	# Every lobby button carries a UI sound.
	var btns: Array = lobby.find_children("*", "Button", true, false)
	_check(btns.size() >= 4, "lobby has its control buttons (%d)" % btns.size())
	var wired := 0
	for b in btns:
		var button := b as Button
		if button != null and button.pressed.get_connections().size() > 0:
			wired += 1
	_eq(wired, btns.size(), "every lobby button is wired (focus / click handlers)")
	# Phase 9: player cards with hero portraits, host badge, ready / connection
	# states. A fake room is injected; the chrome draw callback runs in headless
	# mode too, so this exercises the real card drawing code.
	var net_node: Node = root.get_node_or_null("Net")
	if net_node != null:
		var old_room: Variant = net_node.get("room")
		var old_pid := str(net_node.get("player_id"))
		net_node.set("player_id", "p_local")
		net_node.set("room", {
			"code": "TEST99", "state": "lobby", "hostId": "p_local", "maxPlayers": 4,
			"players": [
				{"id": "p_local", "name": "ALICE", "heroId": "archer", "ready": true, "connected": true, "isHost": true},
				{"id": "p_2", "name": "BOB", "heroId": "templar", "ready": false, "connected": true, "isHost": false},
				{"id": "p_3", "name": "CAROL", "heroId": "berserker", "ready": true, "connected": false, "isHost": false},
				{"id": "p_4", "name": "DAVE", "heroId": "mage", "ready": false, "connected": true, "isHost": false},
			],
		})
		lobby._chrome.queue_redraw()
		await _wait_frames(4)
		var rdbg: Dictionary = lobby.get_debug_state()
		_eq((rdbg.get("players", []) as Array).size(), 4, "lobby lists the 4 players of the room")
		_eq(str(rdbg.get("roomCode", "")), "TEST99", "lobby exposes the room code")
		_eq(str(rdbg.get("hostId", "")), "p_local", "lobby exposes the host id")
		_eq(str((rdbg.get("you", {}) as Dictionary).get("playerId", "")), "p_local", "lobby knows the local player")
		_eq(bool(rdbg.get("isHost", false)), true, "local player is the host")
		_eq((rdbg.get("portraits", {}) as Dictionary).size(), 5, "portraits remain available for the cards")
		_check(is_instance_valid(lobby) and lobby.is_inside_tree(), "lobby survives drawing full player cards, host badge, ready and reconnect states")
		net_node.set("room", old_room)
		net_node.set("player_id", old_pid)
	lobby.queue_free()
	keep_alive.erase(lobby)
	await _wait_frames(2)


# ---------------------------------------------------------------------------
# F. Mission interface
# ---------------------------------------------------------------------------
func _section_mission_interface() -> void:
	if not _au().is_unlocked():
		_au().debug_command("unlock", {})
	_au().stop_music(0.05)
	_au().stop_ambience(0.05)
	await _wait_secs(0.2)
	_au().reset_debug()
	var prof: Node = root.get_node_or_null("Profile")
	if prof != null:
		prof.call("set_storage_path", "user://test_phase9_profile.json")
		prof.call("reset_profile")
	var hero_def: Dictionary = {}
	for entry in _read_json("res://data/heroes.json").get("heroes", []):
		if entry is Dictionary and str((entry as Dictionary).get("id", "")) == "archer":
			hero_def = entry
			break
	var hero_name := str(hero_def.get("name", "Archer"))
	var m = load("res://src/mission/mission.gd").new()
	m.setup({
		"mode": "solo", "heroId": "archer", "heroName": hero_name,
		"missionId": "mission_1_bandit_territory", "missionName": "Bandit Territory",
		"players": [{"slot": 0, "name": "PLAYER 1", "heroId": "archer", "heroName": hero_name}],
	})
	root.add_child(m)
	keep_alive.append(m)
	await _wait_frames(4)

	# Before BEGIN the briefing is up: abandoning is ignored.
	m._on_abandon_pressed()
	await _wait_frames(2)
	_eq(str(m.get_debug_state().get("overlay", "")), "none", "abandon is ignored during the briefing")
	_eq(bool(m.hud_objective_state().get("visible", true)), false, "objective strip is hidden during the briefing")

	# --- BEGIN MISSION -> the pre-mission cutscene (Mission 1 has an intro video) ---
	var cut_nav: Array = []
	m.navigate.connect(func(screen: String, payload: Dictionary) -> void: cut_nav.append([screen, payload]))
	m._begin_mission()
	await _wait_frames(2)
	var dbg: Dictionary = m.get_debug_state()
	_eq(cut_nav.size(), 1, "BEGIN MISSION asks for the pre-mission cutscene (one navigation)")
	if cut_nav.size() == 1:
		_eq(str(cut_nav[0][0]), "cutscene", "BEGIN MISSION opens the cutscene screen")
		var cpay: Dictionary = cut_nav[0][1]
		_eq(str((cpay.get("cutscene", {}) as Dictionary).get("id", "")), "mission_1_intro", "cutscene payload carries the Mission 1 intro video from data")
		_eq(str(cpay.get("next", "")), "mission", "cutscene returns to the mission screen")
		var npay: Dictionary = cpay.get("nextPayload", {})
		_check(bool(npay.get("cutsceneDone", false)), "cutscene nextPayload carries cutsceneDone: true")
		_eq(str(npay.get("missionId", "")), "mission_1_bandit_territory", "cutscene nextPayload keeps the mission id")
	_check(not bool((dbg.get("story", {}) as Dictionary).get("active", true)), "no story card before the cutscene plays")
	_eq(bool(m.hud_objective_state().get("visible", true)), false, "objective strip stays hidden while the mission waits for the cutscene")
	_eq(str(dbg.get("musicCue", "")), "", "mission music does not start before the cutscene")

	# --- back from the cutscene: cutsceneDone: true starts the mission at once ---
	m._payload["cutsceneDone"] = true
	m._begin_mission()
	await _wait_frames(2)
	dbg = m.get_debug_state()
	_check(not bool((dbg.get("story", {}) as Dictionary).get("active", true)), "no section 1 story card after the pre-mission cutscene (cutsceneDone)")
	_eq(str(dbg.get("musicCue", "")), "mission_1_explore", "exploration cue set after the cutscene")
	_eq(str(_au().current_music()), "explore", "exploration music starts with the mission")
	_eq(str(_au().current_ambience()), "forest", "forest ambience starts with the mission")
	_eq(bool(m.hero_node.active), true, "hero control is active at the mission start")
	_eq(bool(m._player_locked()), false, "mission input is not locked at the mission start")
	await _wait_secs(1.0)
	_check(bool(_au().get_debug_state().get("musicPlaying", false)), "exploration music is audible")
	_check(bool(_au().get_debug_state().get("ambiencePlaying", false)), "forest ambience is audible")
	await _wait_physics(3)
	var obj: Dictionary = m.hud_objective_state()
	_eq(bool(obj.get("visible", false)), true, "objective strip is visible in play")
	_eq(str(obj.get("title", "")), "OBJECTIVE", "objective strip title")
	_eq(str(obj.get("goal", "")), "ADVANCE ALONG THE BANDIT ROAD", "first objective: advance along the road")
	_eq(str(obj.get("counters", "")), "SEC 01/12  -  CIVILIANS 0/4", "objective strip shows the section and civilian counter")
	_check(UiKit.text_size(str(m.hud.get_debug_state().get("hints", "")), 8, false).x <= 306.0, "controls hint fits the top strip between the status panel and MENU (%s)" % str(m.hud.get_debug_state().get("hints", "")))
	_check(UiKit.text_size(str(m.hud_title()), 8, true).x <= 306.0, "mission top title fits the top strip (%s)" % str(m.hud_title()))
	var hdbg: Dictionary = m.hud.get_debug_state()
	_eq(str((hdbg.get("objective", {}) as Dictionary).get("goal", "")), "ADVANCE ALONG THE BANDIT ROAD", "HUD debug exposes the objective strip state")
	var pl: Dictionary = hdbg.get("pauseLabels", {})
	_eq(str(pl.get("reset", "")), "RESTART MISSION", "pause menu reset label")
	_eq(str(pl.get("exit", "")), "ABANDON MISSION", "pause menu exit label is ABANDON MISSION")
	_eq(str(pl.get("resume", "")), "RESUME", "pause menu resume label")
	_check(hdbg.has("teammates"), "HUD debug exposes teammate rows (solo: empty)")
	_eq((hdbg.get("teammates", []) as Array).size(), 0, "solo mission has no teammates (online mission draws party frames)")
	# HUD keeps the classic readouts.
	for key in ["paused", "inventory", "potionText", "showsHp", "showsMana", "showsAbilitySlots", "showsCooldowns", "bossBar", "buffRows"]:
		if key == "showsAbilitySlots":
			_check(hdbg.has("showsAbilityIcons"), "HUD debug still exposes ability icons")
		else:
			_check(hdbg.has(str(key)), "HUD debug still exposes '%s'" % str(key))

	# --- audio hooks on mission events ---
	_au().reset_debug()
	m._on_combat_event({"type": "rope_hit"})
	_eq(_last_sfx(), "rope_hit", "mission combat event hook plays rope_hit")
	_au().reset_debug()
	m._on_civilian_event({"type": "rope_broken"})
	_eq(_last_sfx(), "rope_break", "civilian rope break plays rope_break")
	_au().reset_debug()
	m._on_civilian_event({"type": "reward_granted"})
	_eq(_last_sfx(), "reward", "reward pickup plays the reward sound")
	_au().reset_debug()
	m._on_civilian_event({"type": "civilian_rescued"})
	_eq(_last_sfx(), "rescue", "civilian freed plays the rescue sound")
	# Music cue changes reach the audio director.
	m._set_music(m._music_cue("combat", "mission_1_combat"))
	_eq(str(_au().current_music()), "combat", "combat cue switches the music to combat")
	await _wait_secs(0.8)
	_eq(str(_au().get_debug_state().get("playingTrack", "")), "combat", "combat music reaches the audio output")
	m._set_music(m._music_cue("exploration", "mission_1_explore"))
	await _wait_secs(0.8)
	_eq(str(_au().get_debug_state().get("playingTrack", "")), "explore", "exploration cue switches back to explore")

	# --- ABANDON MISSION -> MISSION FAILED ---
	_au().reset_debug()
	m._open_pause()
	await _wait_frames(2)
	_eq(bool(m._paused), true, "pause menu opens")
	m._on_abandon_pressed()
	await _wait_frames(3)
	dbg = m.get_debug_state()
	_eq(str(dbg.get("overlay", "")), "failed", "ABANDON MISSION opens the MISSION FAILED screen")
	_eq(bool(m._paused), false, "the pause menu closes on the failed screen")
	_eq(bool(m.hud.get_debug_state().get("paused", true)), false, "HUD pause panel is closed")
	_eq(bool(m.hud_objective_state().get("visible", true)), false, "objective strip hidden behind MISSION FAILED")
	var ob: Dictionary = dbg.get("overlayButtons", {})
	_check(ob.has("fail_retry"), "MISSION FAILED shows the Retry Mission button")
	_check(ob.has("fail_menu"), "MISSION FAILED shows the Return to Main Menu button")
	_check(not ob.has("next") and not ob.has("replay") and not ob.has("menu") and not ob.has("soon_replay") and not ob.has("soon_menu"), "success / coming-soon buttons hidden on the failed screen")
	_eq(str((ob.get("fail_retry", {}) as Dictionary).get("text", "")), "RETRY MISSION", "Retry Mission button label")
	_eq(str((ob.get("fail_menu", {}) as Dictionary).get("text", "")), "RETURN TO MAIN MENU", "Return to Main Menu button label")
	_eq((dbg.get("progressionEvents", []) as Array).filter(func(e: Variant) -> bool: return e is Dictionary and str((e as Dictionary).get("type", "")) == "mission_abandoned").size(), 1, "mission_abandoned progression event logged once")
	_check(float(m._result_time) > 0.0, "failed screen records the time in the mission (%.1fs)" % float(m._result_time))
	_check(not m.progression.is_completed("mission_1_bandit_territory"), "abandoned mission is not marked complete")
	_eq(str(_au().get_debug_state().get("jingle", "")), "defeat", "defeat jingle plays on MISSION FAILED")
	_check(_au().get_debug_state().get("jingleLog", []).has("defeat"), "defeat jingle logged")
	# The hero cannot move on the failed screen.
	var x_before: float = m.hero.position.x
	m.control_move(0.02, 1.0, false, false)
	_check(is_equal_approx(m.hero.position.x, x_before), "hero is locked on the MISSION FAILED screen")
	# A second abandon request is ignored.
	m._on_abandon_pressed()
	await _wait_frames(2)
	_eq((m.get_debug_state().get("progressionEvents", []) as Array).filter(func(e: Variant) -> bool: return e is Dictionary and str((e as Dictionary).get("type", "")) == "mission_abandoned").size(), 1, "second abandon request ignored")

	# --- RETRY MISSION ---
	_au().reset_debug()
	var retry_btn: Button = m._over_buttons.get("fail_retry", null) as Button
	_check(retry_btn != null, "retry button node exists")
	if retry_btn != null:
		retry_btn.pressed.emit()
	await _wait_frames(4)
	dbg = m.get_debug_state()
	_eq(str(dbg.get("overlay", "")), "none", "RETRY MISSION closes the failed screen")
	_eq((dbg.get("overlayButtons", {}) as Dictionary).size(), 0, "no overlay buttons after retry")
	_eq(str(dbg.get("musicCue", "")), "mission_1_explore", "retry restarts the exploration cue")
	_eq(str(_au().current_ambience()), "forest", "retry restores the forest ambience")
	_check(bool(m.hero_node.active) or bool((dbg.get("story", {}) as Dictionary).get("active", false)), "retry resumes play (or shows the intro card)")
	if bool((dbg.get("story", {}) as Dictionary).get("active", false)):
		m._dismiss_story()
		await _wait_physics(3)
	dbg = m.get_debug_state()
	_eq(bool(m.hud_objective_state().get("visible", false)), true, "objective strip returns after retry")
	_check(int(dbg.get("stats", {}).get("sectionsEntered", 0)) >= 1, "mission state was rebuilt on retry")
	_eq(str(retry_btn.text if retry_btn != null else ""), "RETRY MISSION", "retry button keeps its label")

	# --- RETURN TO MAIN MENU from the failed screen ---
	var nav: Array = []
	m.navigate.connect(func(screen: String, payload: Dictionary) -> void: nav.append([screen, payload]))
	m._open_pause()
	await _wait_frames(2)
	m._on_abandon_pressed()
	await _wait_frames(3)
	_eq(str(m.get_debug_state().get("overlay", "")), "failed", "second abandon opens MISSION FAILED again")
	var menu_btn: Button = m._over_buttons.get("fail_menu", null) as Button
	if menu_btn != null:
		menu_btn.pressed.emit()
	await _wait_frames(2)
	_check(nav.size() == 1 and str(nav[0][0]) == "main_menu", "RETURN TO MAIN MENU emits navigate('main_menu')")
	m.queue_free()
	keep_alive.erase(m)
	await _wait_frames(2)
	_au().stop_music(0.05)
	_au().stop_ambience(0.05)
	await _wait_secs(0.25)


# ---------------------------------------------------------------------------
# H. App shell
# ---------------------------------------------------------------------------
func _state() -> Dictionary:
	var parsed: Variant = JSON.parse_string(WebBridge.last_json())
	return parsed if parsed is Dictionary else {}


func _section_app_shell() -> void:
	if not _au().is_unlocked():
		_au().debug_command("unlock", {})
	_au().stop_music(0.05)
	_au().stop_ambience(0.05)
	var fs_before: bool = _settings().fullscreen
	var app = load("res://src/app.gd").new()
	root.add_child(app)
	keep_alive.append(app)
	await _wait_frames(4)
	_eq(str(app.get("_current_name")), "loading", "app starts on the loading screen")
	var dbg: Dictionary = {}
	var scr0: Variant = app.get("_current_screen")
	if scr0 != null:
		dbg = scr0.call("get_debug_state")
	_check(dbg.has("audioUnlocked"), "loading screen debug exposes audioUnlocked")
	_check(dbg.has("readyToEnter") and dbg.has("step") and dbg.has("enterButton"), "loading screen debug state intact")
	var st := _state()
	_eq(str(st.get("app", "")), "realmbreakers", "published state identifies the app")
	_eq(str(st.get("version", "")), "1.0.0", "published version is 1.0.0")
	_eq(int(st.get("phase", 0)), 10, "published phase is 10")
	_check(st.has("audio") and st.has("display") and st.has("net") and st.has("profile"), "published state carries audio, display, net and profile blocks")
	var audio_pub: Dictionary = st.get("audio", {})
	_check(audio_pub.has("musicRequested") and audio_pub.has("sfxIds") and audio_pub.has("unlocked"), "published audio block mirrors the audio director")
	var disp: Dictionary = st.get("display", {})
	_eq(int((disp.get("viewport", []) as Array)[0]) if (disp.get("viewport", []) as Array).size() == 2 else 0, 640, "published viewport width 640")
	_eq(str(disp.get("stretchMode", "")), "canvas_items", "published stretch mode canvas_items")
	_eq(str(disp.get("aspect", "")), "keep", "published stretch aspect keep")

	# --- screen changes: transitions + per-screen audio ---
	var trans0 := int(app.get("_transitions"))
	app._show_screen("main_menu")
	var fade_rect: ColorRect = app.get("_fade_rect")
	_check(fade_rect != null and fade_rect.color.a > 0.5, "screen fade starts visible (alpha %.2f)" % (fade_rect.color.a if fade_rect != null else -1.0))
	await _wait_frames(2)
	_eq(str(app.get("_current_name")), "main_menu", "app shows the main menu")
	_check(int(app.get("_transitions")) == trans0 + 1, "transition counter increments on screen change")
	_eq(str(_au().current_music()), "menu", "main menu requests the menu track")
	_eq(str(_au().get_debug_state().get("screen", "")), "main_menu", "audio director follows the screen")
	st = _state()
	_eq(str(st.get("screen", "")), "main_menu", "published screen is main_menu")
	await _wait_secs(0.5)
	_check(fade_rect != null and fade_rect.color.a < 0.05, "screen fade finishes (alpha %.2f)" % (fade_rect.color.a if fade_rect != null else -1.0))
	# All menu screens instantiate and request menu music.
	for entry in [["character_select", {"mode": "solo"}, "menu"], ["settings", {}, "menu"], ["credits", {}, "menu"], ["lobby", {}, "menu"], ["multiplayer", {}, "menu"], ["test_level", {}, ""]]:
		app._show_screen(str(entry[0]), entry[1] as Dictionary)
		await _wait_frames(3)
		_eq(str(app.get("_current_name")), str(entry[0]), "app shows %s" % str(entry[0]))
		_eq(str(_au().current_music()), str(entry[2]), "screen %s music request" % str(entry[0]))
		_eq(str(_au().current_ambience()), "", "screen %s has no ambience" % str(entry[0]))
	# Combat arena screen: combat music, no ambience, objective-free HUD.
	app._show_screen("combat_arena", {"heroId": "archer", "heroName": "Archer"})
	await _wait_frames(4)
	_eq(str(app.get("_current_name")), "combat_arena", "app shows the combat arena")
	_eq(str(_au().current_music()), "combat", "combat arena requests combat music")
	_eq(str(_au().current_ambience()), "", "combat arena stops the ambience")
	await _wait_secs(0.8)
	_check(bool(_au().get_debug_state().get("musicPlaying", false)), "combat arena music plays")
	var arena_scr: Node = app.get("_current_screen")
	if arena_scr != null and arena_scr.has_method("get_debug_state"):
		var adbg: Dictionary = arena_scr.call("get_debug_state")
		var hdbg: Dictionary = adbg.get("hud", adbg)
		var pl: Dictionary = hdbg.get("pauseLabels", {}) if hdbg.has("pauseLabels") else {}
		if not pl.is_empty():
			_eq(str(pl.get("exit", "")), "RETURN TO MENU", "combat arena pause exit label stays RETURN TO MENU")
			_eq(str(pl.get("reset", "")), "RESET ARENA", "combat arena pause reset label stays RESET ARENA")

	# --- F11 fullscreen toggle ---
	app._show_screen("main_menu")
	await _wait_frames(3)
	var toggles0 := int(app.get("_fullscreen_toggles"))
	var f11 := InputEventKey.new()
	f11.keycode = KEY_F11
	f11.pressed = true
	app._unhandled_input(f11)
	_eq(int(app.get("_fullscreen_toggles")), toggles0 + 1, "F11 counts a fullscreen toggle")
	_check(bool(_settings().fullscreen) != fs_before, "F11 flips the fullscreen setting (%s -> %s)" % [str(fs_before), str(_settings().fullscreen)])
	app._unhandled_input(f11)
	_eq(bool(_settings().fullscreen), fs_before, "second F11 restores the windowed setting")
	# Other keys are ignored by the app shell.
	var key_a := InputEventKey.new()
	key_a.keycode = KEY_A
	key_a.pressed = true
	app._unhandled_input(key_a)
	_eq(int(app.get("_fullscreen_toggles")), toggles0 + 2, "other keys do not toggle fullscreen")
	app.debug_command("fullscreen")
	_eq(int(app.get("_fullscreen_toggles")), toggles0 + 3, "debug_command fullscreen toggles too")
	app.debug_command("fullscreen")
	_check(bool(_settings().fullscreen) == fs_before, "fullscreen setting restored")
	# Published display block reflects the toggles.
	app._publish()
	st = _state()
	_eq(int((st.get("display", {}) as Dictionary).get("fullscreenToggles", 0)), toggles0 + 4, "published fullscreenToggles counts every toggle")
	_eq(str((st.get("display", {}) as Dictionary).get("stretchMode", "")), "canvas_items", "published display block keeps the stretch settings")
	# Transition command replays the fade.
	app.debug_command("transition")
	_check(fade_rect != null and fade_rect.color.a > 0.5, "debug transition replays the screen fade")
	await _wait_secs(0.35)
	app.queue_free()
	keep_alive.erase(app)
	await _wait_frames(3)
	_au().stop_music(0.05)
	_au().stop_ambience(0.05)
	await _wait_secs(0.25)
