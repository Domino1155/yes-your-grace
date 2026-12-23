class_name MissionProgression
extends RefCounted

## Phase 6 - reusable, data-driven mission progression manager.
##
## Mission order and the "next mission" link come from res://data/missions.json
## (missions[].nextMissionId, null when a mission is the current last one).
## Nothing here is hardcoded to Mission 1: adding a mission with an
## id/nextMissionId pair in the JSON is enough to make NEXT MISSION load it.
##
## Solo:  next_after(mission_id) -> the next mission id or "" (no further
##        mission -> the UI shows MORE MISSIONS COMING SOON).
## Multi: a confirm session. Every connected player must confirm NEXT MISSION
##        before the next mission loads. The session tracks who confirmed,
##        ignores duplicate confirms, sets allConfirmed only when every
##        connected player is in the list, and emits load_next exactly once
##        (duplicate load requests are refused with "already_requested").
##
## The multiplayer server mirrors this logic in RoomManager (protocol v2
## mission.next_confirm / mission.next_status); the client uses this class to
## show the confirmed list, the all-confirmed state and the coming-soon state.

const COMING_SOON_TITLE := "MORE MISSIONS COMING SOON"
const COMING_SOON_LINE := "MISSION 1 IS THE ONLY MISSION AVAILABLE IN THIS BUILD."

## Completion records shared by every instance in the running game:
## mission_id -> {"count": int, "firstCompletedAt": int, "lastCompletedAt": int}
static var completed: Dictionary = {}

var missions: Dictionary = {}      # id -> mission dictionary
var order: Array = []              # mission ids in data order
var start_mission_id := ""

# --- multiplayer confirm session -------------------------------------------
var session_active := false
var mission_id := ""
var next_mission_id := ""
var required: Array = []           # player ids that must confirm
var confirmed: Dictionary = {}     # player id -> display name
var confirmed_order: Array = []    # player ids in confirm order
var all_confirmed := false
var coming_soon := false
var load_emitted := false
var load_count := 0
var duplicate_confirms := 0
var last_event := ""


func _init() -> void:
	load_data()


## (Re)loads missions.json through HeroData.
func load_data() -> void:
	missions.clear()
	order.clear()
	var data: Dictionary = HeroData.load_missions()
	start_mission_id = str(data.get("startMissionId", ""))
	for entry in data.get("missions", []):
		if entry is Dictionary and str(entry.get("id", "")) != "":
			var id := str(entry["id"])
			missions[id] = entry
			order.append(id)


func has_mission(id: String) -> bool:
	return missions.has(id)


func mission(id: String) -> Dictionary:
	if missions.has(id):
		return missions[id]
	return {}


## Raw nextMissionId from mission data ("" when none is configured).
func next_mission_id_of(id: String) -> String:
	var m: Dictionary = mission(id)
	var nxt: Variant = m.get("nextMissionId", null)
	if nxt == null:
		return ""
	var text := str(nxt)
	if text == "" or text == "<null>":
		return ""
	return text


## Id of the mission that follows `id`, or "" when there is none
## (a nextMissionId that does not exist in missions.json counts as none).
func next_after(id: String) -> String:
	var nxt := next_mission_id_of(id)
	if nxt == "" or not missions.has(nxt):
		return ""
	return nxt


func next_mission_after(id: String) -> Dictionary:
	return mission(next_after(id))


func has_next_mission(id: String) -> bool:
	return next_after(id) != ""


## Pre-mission story cutscene of a mission: {id, video, durationSeconds,
## skippable} from missions.json. Empty when the mission has no cutscene video
## (missions without a cutscene entry start straight away).
func cutscene_of(id: String) -> Dictionary:
	var m: Dictionary = mission(id)
	var c: Variant = m.get("cutscene", null)
	if c is Dictionary and str((c as Dictionary).get("video", "")) != "":
		return c
	return {}


# ---------------------------------------------------------------------------
# Completion records
# ---------------------------------------------------------------------------

## Records a completed mission (solo victory or multiplayer mission_success).
func record_completion(id: String, now_unix: int = 0) -> Dictionary:
	var stamp := now_unix if now_unix > 0 else int(Time.get_unix_time_from_system())
	if not completed.has(id):
		completed[id] = {"count": 0, "firstCompletedAt": stamp, "lastCompletedAt": stamp}
	var rec: Dictionary = completed[id]
	rec["count"] = int(rec.get("count", 0)) + 1
	rec["lastCompletedAt"] = stamp
	return rec


func is_completed(id: String) -> bool:
	return completed.has(id) and int((completed[id] as Dictionary).get("count", 0)) > 0


func completion_count(id: String) -> int:
	if not completed.has(id):
		return 0
	return int((completed[id] as Dictionary).get("count", 0))


static func reset_completions() -> void:
	completed.clear()


# ---------------------------------------------------------------------------
# Multiplayer confirm session (every connected player must confirm)
# ---------------------------------------------------------------------------

## Starts a confirm session for a finished mission. `players` is a list of
## {id, name} dictionaries of the CONNECTED players at the result screen.
func begin_confirm(mid: String, players: Array) -> void:
	session_active = true
	mission_id = mid
	next_mission_id = next_after(mid)
	required.clear()
	confirmed.clear()
	confirmed_order.clear()
	all_confirmed = false
	coming_soon = false
	load_emitted = false
	load_count = 0
	duplicate_confirms = 0
	last_event = "begun"
	for entry in players:
		if entry is Dictionary and str(entry.get("id", "")) != "":
			var pid := str(entry["id"])
			if not required.has(pid):
				required.append(pid)


## One player confirms NEXT MISSION.
## Returns {ok, duplicate, already, allConfirmed, comingSoon, loadNext,
##          loadMissionId, error}.
func confirm(player_id: String, display_name: String = "") -> Dictionary:
	var out := {"ok": false, "duplicate": false, "already": false, "allConfirmed": all_confirmed, "comingSoon": coming_soon, "loadNext": false, "loadMissionId": "", "error": ""}
	if not session_active:
		out["error"] = "no_session"
		return out
	if not required.has(player_id):
		out["error"] = "not_a_player"
		return out
	if confirmed.has(player_id):
		# Duplicate confirm: ignored, never counts twice and never re-loads.
		duplicate_confirms += 1
		out["ok"] = true
		out["duplicate"] = true
		out["already"] = true
		last_event = "duplicate_confirm"
		return out
	confirmed[player_id] = display_name if display_name != "" else player_id
	confirmed_order.append(player_id)
	last_event = "confirmed"
	if confirmed.size() >= required.size():
		all_confirmed = true
		if next_mission_id == "":
			coming_soon = true
			last_event = "coming_soon"
		elif not load_emitted:
			# Exactly one load request for the whole session.
			load_emitted = true
			load_count += 1
			out["loadNext"] = true
			out["loadMissionId"] = next_mission_id
			last_event = "load_next"
		else:
			out["error"] = "already_requested"
	out["ok"] = true
	out["allConfirmed"] = all_confirmed
	out["comingSoon"] = coming_soon
	return out


## Server-authoritative state update for the multiplayer client (from
## mission.next_status): replaces the local confirmed list.
func apply_remote_status(msg: Dictionary) -> void:
	if not bool(msg.get("active", true)):
		session_active = false
		last_event = "closed"
		return
	session_active = true
	mission_id = str(msg.get("missionId", mission_id))
	var next_id := str(msg.get("nextMissionId", ""))
	if next_id == "<null>" or next_id == "null":
		next_id = ""
	next_mission_id = next_id
	confirmed.clear()
	confirmed_order.clear()
	var list: Array = msg.get("confirmedList", msg.get("confirmed", []))
	for entry in list:
		if entry is Dictionary:
			var pid := str(entry.get("playerId", entry.get("id", "")))
			if pid != "":
				confirmed[pid] = str(entry.get("name", pid))
				confirmed_order.append(pid)
	all_confirmed = bool(msg.get("allConfirmed", false))
	coming_soon = bool(msg.get("comingSoon", false))
	if all_confirmed and next_mission_id == "":
		coming_soon = true
	last_event = "status"


func confirmed_names() -> Array:
	var names: Array = []
	for pid in confirmed_order:
		names.append(str(confirmed[pid]))
	return names


func pending_players() -> Array:
	var out: Array = []
	for pid in required:
		if not confirmed.has(pid):
			out.append(pid)
	return out


func to_debug() -> Dictionary:
	var names: Array = confirmed_names()
	var pending: Array = []
	for pid in pending_players():
		pending.append(pid)
	return {
		"active": session_active,
		"missionId": mission_id,
		"nextMissionId": next_mission_id,
		"required": required.duplicate(),
		"confirmed": confirmed.duplicate(),
		"confirmedNames": names,
		"confirmedCount": confirmed.size(),
		"requiredCount": required.size(),
		"pending": pending,
		"allConfirmed": all_confirmed,
		"comingSoon": coming_soon,
		"loadEmitted": load_emitted,
		"loadCount": load_count,
		"duplicateConfirms": duplicate_confirms,
		"lastEvent": last_event,
		"comingSoonTitle": COMING_SOON_TITLE,
		"comingSoonLine": COMING_SOON_LINE,
	}
