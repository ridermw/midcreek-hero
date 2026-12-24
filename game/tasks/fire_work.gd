extends RefCounted

const CAPACITY := 2.0
const MAX_INTENSITY := 3.0

var equipped := false
var charge := 0.0
var intensity := MAX_INTENSITY


func refill() -> void:
	equipped = true
	charge = CAPACITY


# The sweep mini-game was won: the tank in it stands in for the extinguisher's charge.
func put_out() -> void:
	equipped = true
	intensity = 0.0


func suppress(delta: float) -> String:
	if not is_finite(delta) or delta < 0.0:
		return "invalid_delta"
	if intensity <= 0.0:
		return "already_done"
	if not equipped:
		return "missing_extinguisher"
	var used := minf(delta, minf(charge, intensity))
	charge -= used
	intensity -= used
	if intensity <= 0.0:
		return "done"
	return "empty" if charge <= 0.0 else "working"


func capture_state() -> Dictionary:
	return {"equipped": equipped, "charge": charge, "intensity": intensity}


func restore_state(state: Dictionary) -> void:
	equipped = state["equipped"]
	charge = state["charge"]
	intensity = state["intensity"]
