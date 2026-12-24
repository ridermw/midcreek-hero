extends SceneTree

const Lights = preload("res://game/equipment_lights.gd")
const LEVEL_SCENE := preload("res://game/level.tscn")
const DT := 1.0 / 60.0

var checks := 0
var failures := 0
var level: Node2D


func _initialize() -> void:
	run.call_deferred()


func load_level(path: String) -> void:
	if level != null:
		level.queue_free()
	level = LEVEL_SCENE.instantiate()
	level.level_path = path
	root.add_child(level)
	level.set_physics_process(false)
	level.player.set_physics_process(false)


# How many lights are lit enough to see at one moment.
func lit(kind: String, state: int, progress: float, time: float, phase: float, reduced: bool) -> int:
	return Lights.lights(kind, state, progress, time, phase, reduced).filter(func(light: Dictionary) -> bool: return light["alpha"] > 0.5).size()


# A signature of each moment over two seconds, so two states can be compared.
func signature(kind: String, state: int, progress: float, phase: float, reduced: bool) -> String:
	var parts := []
	for i: int in range(40):
		var time := i * 0.05
		var found := Lights.lights(kind, state, progress, time, phase, reduced)
		parts.append(",".join(found.map(func(light: Dictionary) -> String: return "%d%s%d" % [light["slot"], light["color"].to_html(false), roundi(light["alpha"] * 10)])))
	return "|".join(parts)


func run() -> void:
	for kind: String in ["rack", "port", "switch", "station"]:
		var broken := signature(kind, Lights.State.BROKEN, 0.0, 0.0, false)
		var working := signature(kind, Lights.State.WORKING, 1.0, 0.0, false)
		check(broken != working, "%s broken and working show different lights." % kind)
		check(lit(kind, Lights.State.BROKEN, 0.0, 0.1, 0.0, false) == 1, "%s broken shows one light." % kind)
		check(lit(kind, Lights.State.WORKING, 1.0, 0.1, 0.0, false) >= Lights.slot_count(kind) - Lights.FLICKERING, "%s working shows nearly every light." % kind)
		check(Lights.lights(kind, Lights.State.BROKEN, 0.0, 0.1, 0.0, false)[0]["color"] == Lights.RED, "%s broken light is red." % kind)
	var rack_dark := lit("rack", Lights.State.BROKEN, 0.0, 0.1, 0.0, false)
	var rack_lit := lit("rack", Lights.State.WORKING, 1.0, 0.1, 0.0, false)
	check(rack_lit >= 8 * rack_dark, "A working rack shows many more lights than a broken one, which a grayscale view keeps.")

	var diagnose := signature("rack", Lights.State.DIAGNOSE, 0.0, 0.0, false)
	check(diagnose != signature("rack", Lights.State.BROKEN, 0.0, 0.0, false), "A rack that needs diagnosing differs from a broken one.")
	check(Lights.lights("rack", Lights.State.DIAGNOSE, 0.0, 0.0, 0.0, false)[0]["color"] == Lights.AMBER, "Needing diagnosis is amber.")
	var diagnose_on := []
	for i: int in range(40):
		diagnose_on.append(Lights.lights("rack", Lights.State.DIAGNOSE, 0.0, i * 0.05, 0.0, false)[0]["alpha"] > 0.5)
	var blinks := 0
	for i: int in range(1, 40):
		if diagnose_on[i] and not diagnose_on[i - 1]:
			blinks += 1
	check(blinks == 1 and diagnose_on[0] and diagnose_on[9], "Diagnose blinks twice (two windows in the first two seconds, then pauses).")
	check(diagnose_on.slice(14).all(func(on: bool) -> bool: return not on), "Diagnose then pauses dark.")

	var slots_by_progress := []
	for progress: float in [0.2, 0.5, 0.9]:
		var found := Lights.lights("rack", Lights.State.REPAIRING, progress, 0.0, 0.0, false)
		slots_by_progress.append(found.size())
		var highest := -1
		for light: Dictionary in found:
			highest = maxi(highest, light["slot"] / 2)
		check(highest == ceili(progress * 8.0) - 1, "Repair at %.1f lights rows from the bottom up to row %d." % [progress, highest])
	check(slots_by_progress[0] < slots_by_progress[1] and slots_by_progress[1] < slots_by_progress[2], "More lights come on as the repair progresses.")
	check(Lights.lights("rack", Lights.State.REPAIRING, 0.5, 0.0, 0.0, false).all(func(light: Dictionary) -> bool: return light["slot"] < 10), "A half repaired rack stays dark at the top.")

	var working_alphas := {}
	for i: int in range(200):
		for light: Dictionary in Lights.lights("rack", Lights.State.WORKING, 1.0, i * 0.05, 0.3, false):
			working_alphas[light["slot"]] = working_alphas.get(light["slot"], []) + [light["alpha"]]
	var flickering := working_alphas.keys().filter(func(slot: int) -> bool: return working_alphas[slot].any(func(alpha: float) -> bool: return alpha < 0.5))
	check(flickering.size() == Lights.FLICKERING, "Only a few working lights flicker like network activity.")
	var colors := Lights.lights("rack", Lights.State.WORKING, 1.0, 0.0, 0.0, false).map(func(light: Dictionary) -> Color: return light["color"])
	check(colors.has(Lights.GREEN) and colors.has(Lights.BLUE), "Working lights are green and blue.")

	for state: int in [Lights.State.BROKEN, Lights.State.DIAGNOSE, Lights.State.WORKING]:
		var steady := Array(signature("rack", state, 0.5, 0.2, true).split("|"))
		check(steady.all(func(part: String) -> bool: return part == steady[0]), "Reduced motion holds state %d steady." % state)
	check(signature("rack", Lights.State.BROKEN, 0.0, 0.0, true) != signature("rack", Lights.State.DIAGNOSE, 0.0, 0.0, true) and signature("rack", Lights.State.BROKEN, 0.0, 0.0, true) != signature("rack", Lights.State.WORKING, 1.0, 0.0, true), "Reduced motion keeps every state distinct.")

	# Nothing flashes more than three times a second.
	for state: int in [Lights.State.BROKEN, Lights.State.DIAGNOSE, Lights.State.WORKING]:
		for slot: int in range(16):
			var previous := false
			var risings := 0
			for i: int in range(400):
				var on := false
				for light: Dictionary in Lights.lights("rack", state, 1.0, i * 0.005, 0.4, false):
					if light["slot"] == slot and light["alpha"] > 0.5:
						on = true
				if i > 0 and on != previous:
					risings += 1
				previous = on
			check(risings <= 2 * 3 * 2, "State %d slot %d changes at most six times a second (%d in two seconds)." % [state, slot, risings])

	check(Lights.pulse_alpha(0.0, false) > 0.6 and Lights.pulse_alpha(Lights.PULSE_SECONDS, false) == 0.0, "A finish pulse starts bright and fades out.")
	check(Lights.pulse_alpha(0.1, false) > Lights.pulse_alpha(0.3, false), "The pulse fades.")
	check(Lights.pulse_alpha(0.0, true) < Lights.pulse_alpha(0.0, false) and Lights.pulse_alpha(0.5, true) > 0.0, "With reduced motion the pulse is gentler and slower.")

	load_level("res://levels/02-hot-aisle.level")
	check(level.error_message.is_empty(), "Hot aisle loads: " + level.error_message)
	check(level.lights != null and level.lights.get_index() == level.entity_root.get_index() + 1, "The lights draw just above the equipment.")
	var racks: Array = level.entities["racks"]
	check(racks.size() >= 2, "The level has several racks.")
	var phases := []
	for rack in racks:
		phases.append(Lights.phase_for(rack.position))
	var sorted := phases.duplicate()
	sorted.sort()
	var spread := true
	for i: int in range(1, sorted.size()):
		if sorted[i] - sorted[i - 1] < 0.02:
			spread = false
	check(spread, "Neighbouring racks use different blink phases.")
	var first := signature("rack", Lights.State.BROKEN, 0.0, phases[0], false)
	check(first != signature("rack", Lights.State.BROKEN, 0.0, phases[1], false), "Two broken racks do not blink in step.")
	var diag: Node2D
	for rack in racks:
		if rack.kind == "diagnose_repair":
			diag = rack
	var plain: Node2D = racks[0] if racks[0] != diag else racks[1]
	check(Lights.rack_state(plain)["state"] == Lights.State.BROKEN, "An untouched rack is broken.")
	if diag != null:
		check(Lights.rack_state(diag)["state"] == Lights.State.DIAGNOSE, "An undiagnosed rack needs diagnosing.")
		diag.diagnosed = true
		check(Lights.rack_state(diag)["state"] == Lights.State.BROKEN, "A diagnosed rack goes back to broken until it is repaired.")
	plain.progress = 0.5
	check(Lights.rack_state(plain)["state"] == Lights.State.REPAIRING, "A rack under repair shows progress.")
	plain.progress = 0.0

	level.lights.view_override = Rect2(-10000, -10000, 40000, 40000)
	level.lights.refresh(level, DT)
	plain.set_done(true)
	level.lights.refresh(level, DT)
	check(Lights.rack_state(plain)["state"] == Lights.State.WORKING, "A finished rack is working.")
	check(level.lights._finished_at.has(plain.get_instance_id()), "Finishing a repair starts the pulse.")
	level.lights.refresh(level, 1.0)
	check(not level.lights._finished_at.has(plain.get_instance_id()), "The pulse is gone a second later.")

	var saved: Dictionary = level.capture_state()
	plain.set_done(false)
	level.lights.refresh(level, DT)
	level.lights._finished_at.clear()
	level.restore_state(saved)
	check(Lights.rack_state(plain)["state"] == Lights.State.WORKING, "After a respawn the restored rack shows working lights.")
	check(level.lights._finished_at.is_empty(), "A restore does not replay the finish pulse.")
	plain.set_done(false)
	plain.diagnosed = false
	var empty_saved: Dictionary = level.capture_state()
	plain.set_done(true)
	level.restore_state(empty_saved)
	check(Lights.rack_state(plain)["state"] != Lights.State.WORKING, "After a respawn an unrepaired rack goes dark again.")

	load_level("res://levels/15-expansion-site.level")
	check(level.error_message.is_empty(), "Expansion site loads: " + level.error_message)
	for port in level.entities["ports"]:
		check(Lights.port_state(port)["state"] == Lights.State.BROKEN, "A cable port starts broken.")
		port.set_reeling(0.1)
		check(Lights.port_state(port)["state"] == Lights.State.REPAIRING, "A port being worked shows progress.")
		port.set_reeling(0.5)
		check(is_equal_approx(Lights.port_state(port)["progress"], 0.5), "Port progress follows the plug.")
		port.done = true
		check(Lights.port_state(port)["state"] == Lights.State.WORKING, "A finished port is working.")
	check(not level.entities["work"].is_empty(), "Expansion site contains work-order stations to test.")
	var fire_station = null
	var leak_station = null
	for station in level.entities["work"]:
		var state: int = Lights.station_state(station)["state"]
		check(state == Lights.State.BROKEN, "A work order machine starts broken.")
		station.order.done = true
		check(Lights.station_state(station)["state"] == Lights.State.WORKING, "A finished work order machine is working.")
		station.order.done = false
		match station.order.definition["type"]:
			"extinguish_fire": fire_station = station
			"contain_leak": leak_station = station
	check(fire_station != null and leak_station != null, "Expansion site provides fire and leak work orders.")
	if fire_station != null:
		fire_station.order.unit.refill()
		fire_station.order.unit.suppress(0.5)
		var fire_progress := Lights.station_progress(fire_station.order)
		check(is_equal_approx(fire_progress, 1.0 / 6.0), "Fire lights track partial suppression rather than the equipped flag.")
	if leak_station != null:
		leak_station.order.unit.close_valve()
		leak_station.order.unit.install_seal()
		check(is_equal_approx(Lights.station_progress(leak_station.order), 2.0 / 3.0), "Leak lights reserve progress for draining after the seal is installed.")
		leak_station.order.unit.drain(0.5)
		var drain_progress := Lights.station_progress(leak_station.order)
		check(drain_progress > 2.0 / 3.0 and drain_progress < 1.0, "Leak lights track drainage without showing complete early.")

	load_level("res://levels/04-power-room.level")
	check(level.error_message.is_empty(), "Power room loads: " + level.error_message)
	for panel in level.entities["switches"]:
		check(Lights.switch_state(panel)["state"] == Lights.State.BROKEN, "A switch that is off is broken.")
		panel.on = true
		check(Lights.switch_state(panel)["state"] == Lights.State.WORKING, "A switch that is on is working.")
	check(level.entities["exit"] != null, "Every level has an exit for the lamp.")
	level.lights.view_override = Rect2(-10000, -10000, 40000, 40000)
	level.lights.refresh(level, DT)
	check(level.lights._visible.size() >= level.entities["switches"].size(), "Equipment in view is described for drawing.")
	level.lights.view_override = Rect2(-100000, -100000, 10, 10)
	level.lights.refresh(level, DT)
	check(level.lights._visible.is_empty(), "Equipment far from the screen is skipped.")

	level.queue_free()
	await process_frame
	print("EQUIPMENT_LIGHTS_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		print("FAIL: " + message)
