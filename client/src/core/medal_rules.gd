class_name MedalRules
extends RefCounted

## Replay rewards: medal and rank rules for a finished mission run.
##
## Every number comes from stats the mission already records: the clear time
## (`durationSeconds`), rescued civilians, opened containers and hero downs.
## The rules live in `missions.json` (`medals` block). This file mirrors
## `server/src/sim/medals.ts`, so solo and online profiles keep the same
## per-hero records.

const CATEGORIES: Array[String] = ["time", "civilians", "containers", "downs"]
const TIERS: Array[String] = ["gold", "silver", "bronze"]
const NO_MEDAL := "none"
const FALLBACK_RANK_ID := "D"
const FALLBACK_RANK_TITLE := "RECRUIT"
const MAX_SCORE_DEFAULT := 12
const MAX_SECONDS := 7200.0


static func _as_dict(value: Variant) -> Dictionary:
	if value is Dictionary:
		return value
	return {}


static func _num(value: Variant, fallback: float = 0.0) -> float:
	if value is int or value is float:
		return float(value)
	return fallback


static func _int_at_least(value: Variant, fallback: int = 0, minimum: int = 0) -> int:
	if value is int or value is float:
		return maxi(minimum, int(value))
	return maxi(minimum, fallback)


static func _round2(value: float) -> float:
	return snappedf(value, 0.01)


## True when the value is a well-formed `medals` block from missions.json.
static func has_rules(rules: Variant) -> bool:
	if not (rules is Dictionary):
		return false
	var r: Dictionary = rules
	if not (r.get("points", null) is Dictionary):
		return false
	var ranks: Variant = r.get("ranks", null)
	if not (ranks is Array) or (ranks as Array).is_empty():
		return false
	var cats: Variant = r.get("categories", null)
	if not (cats is Dictionary):
		return false
	for key in CATEGORIES:
		var cat: Variant = (cats as Dictionary).get(key, null)
		if not (cat is Dictionary):
			return false
		var direction := str((cat as Dictionary).get("direction", ""))
		if direction != "lower" and direction != "higher":
			return false
	return true


static func empty_medals() -> Dictionary:
	var medals: Dictionary = {}
	for key in CATEGORIES:
		medals[key] = NO_MEDAL
	return medals


## Lowest rank of the ladder (the last entry, minScore 0).
static func lowest_rank(rules: Variant) -> Dictionary:
	var r: Dictionary = _as_dict(rules)
	var ranks: Array = _as_array(r.get("ranks", []))
	if ranks.is_empty():
		return {"id": FALLBACK_RANK_ID, "title": FALLBACK_RANK_TITLE, "minScore": 0}
	var last: Variant = ranks[ranks.size() - 1]
	if last is Dictionary:
		return last
	return {"id": FALLBACK_RANK_ID, "title": FALLBACK_RANK_TITLE, "minScore": 0}


static func _as_array(value: Variant) -> Array:
	if value is Array:
		return value
	return []


## Rank for a medal score: the first rank whose minScore the score reaches.
static func rank_for_score(rules: Variant, score: int) -> Dictionary:
	var r: Dictionary = _as_dict(rules)
	for entry in _as_array(r.get("ranks", [])):
		if entry is Dictionary and score >= int((entry as Dictionary).get("minScore", 0)):
			return entry
	return lowest_rank(rules)


## Medal tier for one category: gold beats silver beats bronze; lower or higher is better.
static func tier_for(category: String, value: float, thresholds: Variant) -> String:
	var cat: Dictionary = _as_dict(thresholds)
	if cat.is_empty():
		return NO_MEDAL
	var lower := str(cat.get("direction", "lower")) == "lower"
	for tier in TIERS:
		var threshold := _num(cat.get(tier, 0.0), 0.0)
		var better := value <= threshold if lower else value >= threshold
		if better:
			return tier
	return NO_MEDAL


## Evaluates the four medals, the medal score and the rank for one successful
## run. `run` carries `seconds` (or `durationSeconds`), `civiliansRescued`,
## `containersOpened` and `downs` (or `deaths`). Returns {} without valid rules.
static func evaluate(rules: Variant, run: Dictionary) -> Dictionary:
	if not has_rules(rules):
		return {}
	var r: Dictionary = rules
	var cats: Dictionary = r.get("categories", {})
	var points: Dictionary = r.get("points", {})
	var raw_seconds: Variant = run.get("seconds", run.get("durationSeconds", 0.0))
	var seconds := clampf(_round2(maxf(0.0, _num(raw_seconds, 0.0))), 0.0, MAX_SECONDS)
	var raw_downs: Variant = run.get("downs", run.get("deaths", 0))
	var values := {
		"time": seconds,
		"civilians": float(_int_at_least(run.get("civiliansRescued", 0), 0)),
		"containers": float(_int_at_least(run.get("containersOpened", 0), 0)),
		"downs": float(_int_at_least(raw_downs, 0)),
	}
	var medals: Dictionary = {}
	var score := 0
	var max_score := 0
	for key in CATEGORIES:
		var cat: Dictionary = _as_dict(cats.get(key, {}))
		var tier := tier_for(key, float(values.get(key, 0.0)), cat)
		medals[key] = tier
		if tier != NO_MEDAL:
			score += int(_num(points.get(tier, 0), 0.0))
		max_score += int(_num(points.get("gold", 0), 0.0))
	if max_score <= 0:
		max_score = MAX_SCORE_DEFAULT
	var rank := rank_for_score(r, score)
	return {
		"medals": medals,
		"score": score,
		"maxScore": max_score,
		"rank": str(rank.get("id", FALLBACK_RANK_ID)),
		"rankTitle": str(rank.get("title", FALLBACK_RANK_TITLE)),
	}


## Normalizes any stored value into a valid per-hero record.
static func normalize_record(raw: Variant, rules: Variant = null) -> Dictionary:
	var floor_rank := lowest_rank(rules)
	var max_score := MAX_SCORE_DEFAULT
	if has_rules(rules):
		max_score = int(_num((_as_dict((rules as Dictionary).get("points", {}))).get("gold", 3), 3.0)) * CATEGORIES.size()
	var base := {
		"clears": 0,
		"bestSeconds": 0.0,
		"score": 0,
		"rank": str(floor_rank.get("id", FALLBACK_RANK_ID)),
		"rankTitle": str(floor_rank.get("title", FALLBACK_RANK_TITLE)),
		"medals": empty_medals(),
	}
	if not (raw is Dictionary):
		return base
	var source: Dictionary = raw
	var score := clampi(_int_at_least(source.get("score", 0), 0), 0, max_score)
	var medals := empty_medals()
	var raw_medals: Variant = source.get("medals", null)
	if raw_medals is Dictionary:
		for key in CATEGORIES:
			var tier := str((raw_medals as Dictionary).get(key, NO_MEDAL))
			if tier in TIERS or tier == NO_MEDAL:
				medals[key] = tier
	var rank_id := str(floor_rank.get("id", FALLBACK_RANK_ID))
	var rank_title := str(floor_rank.get("title", FALLBACK_RANK_TITLE))
	if has_rules(rules):
		var rank := rank_for_score(rules, score)
		rank_id = str(rank.get("id", rank_id))
		rank_title = str(rank.get("title", rank_title))
	else:
		var raw_rank := str(source.get("rank", ""))
		if _valid_rank_id(raw_rank):
			rank_id = raw_rank
			rank_title = str(source.get("rankTitle", rank_title))
	return {
		"clears": _int_at_least(source.get("clears", 0), 0),
		"bestSeconds": _round2(maxf(0.0, _num(source.get("bestSeconds", 0.0), 0.0))),
		"score": score,
		"rank": rank_id,
		"rankTitle": rank_title,
		"medals": medals,
	}


static func _valid_rank_id(value: String) -> bool:
	if value.length() < 1 or value.length() > 8:
		return false
	var re := RegEx.new()
	if re.compile("^[A-Z][A-Z0-9_-]{0,7}$") != OK:
		return false
	return re.search(value) != null


## Merges one successful run into a hero record: clears always count up, the
## best time keeps the lowest clear time and the medals keep the best score.
## Returns {record, newBestTime, newBestScore}.
static func merge_record(existing: Variant, seconds_in: float, result: Dictionary) -> Dictionary:
	var prev: Dictionary = normalize_record(existing, null) if existing is Dictionary and not (existing as Dictionary).is_empty() else {}
	var seconds := _round2(maxf(0.0, seconds_in))
	var prev_best := _num(prev.get("bestSeconds", 0.0), 0.0)
	var prev_score := _int_at_least(prev.get("score", 0), 0)
	var prev_clears := _int_at_least(prev.get("clears", 0), 0)
	var prev_has_rank := str(prev.get("rank", "")) != ""
	var new_best_time := prev_best <= 0.0 or seconds < prev_best
	var best := seconds if prev_best <= 0.0 else minf(prev_best, seconds)
	var result_score := _int_at_least(result.get("score", 0), 0)
	var new_best_score := not prev_has_rank or result_score > prev_score or prev_score <= 0
	var medals: Dictionary = {}
	if new_best_score:
		medals = (result.get("medals", empty_medals()) as Dictionary).duplicate()
	else:
		medals = (prev.get("medals", empty_medals()) as Dictionary).duplicate()
	var record := {
		"clears": prev_clears + 1,
		"bestSeconds": best,
		"score": result_score if new_best_score else prev_score,
		"rank": str(result.get("rank", FALLBACK_RANK_ID)) if new_best_score else str(prev.get("rank", FALLBACK_RANK_ID)),
		"rankTitle": str(result.get("rankTitle", FALLBACK_RANK_TITLE)) if new_best_score else str(prev.get("rankTitle", FALLBACK_RANK_TITLE)),
		"medals": medals,
	}
	return {"record": record, "newBestTime": new_best_time, "newBestScore": new_best_score}


## "GOLD" / "SILVER" / "BRONZE" / "" for a medal tier.
static func tier_label(tier: String) -> String:
	match tier:
		"gold":
			return "GOLD"
		"silver":
			return "SILVER"
		"bronze":
			return "BRONZE"
	return ""


## Medal colours for the results screen.
static func tier_color(tier: String) -> Color:
	match tier:
		"gold":
			return Color("ffd45e")
		"silver":
			return Color("c9d4e2")
		"bronze":
			return Color("e0955a")
	return Color("4b5a73")


## "MM:SS" for a clear time in seconds.
static func format_time(seconds: float) -> String:
	var total := int(maxf(0.0, seconds))
	return "%02d:%02d" % [total / 60, total % 60]
