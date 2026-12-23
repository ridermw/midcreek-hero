extends RefCounted

const STARS_PER_LEVEL := 3
# Grade floors as a share of all stars; S needs every star.
const GRADE_FLOORS := [["A", 0.8], ["B", 0.6], ["C", 0.4]]


# Reads only saved results. optional_totals maps level id to its optional task count.
static func summarize(save: RefCounted, level_ids: Array[String], optional_totals: Dictionary) -> Dictionary:
	var summary := {
		"stars": 0,
		"max_stars": level_ids.size() * STARS_PER_LEVEL,
		"seconds": 0.0,
		"optional_done": 0,
		"optional_total": 0,
		"unfinished": [] as Array[String],
		"grade": "",
	}
	for level_id: String in level_ids:
		var total := int(optional_totals.get(level_id, 0))
		summary["optional_total"] += total
		if save.stars(level_id) <= 0:
			summary["unfinished"].append(level_id)
			continue
		summary["stars"] += save.stars(level_id)
		summary["seconds"] += save.best_seconds(level_id)
		summary["optional_done"] += mini(save.best_optional(level_id), total)
	if summary["unfinished"].is_empty():
		summary["grade"] = grade(summary["stars"], summary["max_stars"])
	return summary


static func grade(stars: int, max_stars: int) -> String:
	if stars >= max_stars:
		return "S"
	for entry: Array in GRADE_FLOORS:
		if float(stars) >= float(max_stars) * float(entry[1]):
			return entry[0]
	return "D"


static func format_time(seconds: float) -> String:
	var whole := int(ceilf(seconds))
	return "%d:%02d" % [whole / 60, whole % 60]
