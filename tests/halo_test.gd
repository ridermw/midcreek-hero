extends SceneTree

const LevelBuilder = preload("res://game/level_builder.gd")
const Halo = preload("res://game/halo.gd")
const LEVEL_SCENE := preload("res://game/level.tscn")
const SpriteLibrary = preload("res://game/sprite_library.gd")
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
	level.use_action_override = true


func at(cell: Vector2i) -> void:
	level.player.position = LevelBuilder.cell_to_world(cell)
	level.step(DT)


func press_b() -> void:
	level.use_action_override = true
	level.action_override = {&"interact": true}
	level.step(DT)
	level.action_override = {}


func strengths(node: Node) -> Array:
	var found := []
	for mark: Dictionary in Halo.collect(level):
		if mark["node"] == node:
			found.append(mark["strength"])
	return found


func targets() -> int:
	return Halo.collect(level).filter(func(mark: Dictionary) -> bool: return mark["strength"] == Halo.TARGET).size()


func visible_size(art: SpriteLibrary, group: String, asset: String) -> Vector2i:
	return art.texture(group, asset).get_image().get_used_rect().size


func run() -> void:
	var art := SpriteLibrary.new()
	check(art.load_all() and art.load_group("work"), "Art loads: " + art.error_message)
	# Visible sizes before this change, as (width, height).
	var before := {"props/psu": Vector2i(16, 6), "props/dimm": Vector2i(16, 10), "work/fuse": Vector2i(24, 6), "work/filter": Vector2i(20, 20), "work/seal": Vector2i(21, 20), "work/spool": Vector2i(27, 26), "work/extinguisher": Vector2i(20, 42)}
	for key: String in before:
		var parts := key.split("/")
		var size := visible_size(art, parts[0], parts[1])
		var ratio := float(maxi(size.x, size.y)) / maxi(before[key].x, before[key].y)
		var low := 1.2 if key == "work/extinguisher" else 1.5
		var high := 1.6 if key == "work/extinguisher" else 2.05
		check(ratio >= low and ratio <= high, "%s grows by the wanted amount: %s now, %s before, ratio %.2f" % [key, size, before[key], ratio])
	check(visible_size(art, "work", "chassis").y >= 89 and visible_size(art, "work", "chassis").y <= 96, "The chassis keeps its size.")

	for time: float in [0.0, 0.4, 1.1, 2.3]:
		check(Halo.alpha(Halo.TARGET, time, false) >= Halo.TARGET_ALPHA and Halo.alpha(Halo.TARGET, time, false) > Halo.alpha(Halo.USABLE, time, false) + 0.3, "The action target is brighter than a usable halo at %s." % time)
		check(Halo.alpha(Halo.USABLE, time, true) == Halo.alpha(Halo.USABLE, 0.0, true) and Halo.alpha(Halo.TARGET, time, true) == Halo.alpha(Halo.TARGET, 0.0, true), "Reduced motion holds both halos still.")
	check(Halo.alpha(Halo.TARGET, 0.0, true) > Halo.alpha(Halo.USABLE, 0.0, true) + 0.3, "Reduced motion still separates the target by brightness.")
	check(absf(Halo.alpha(Halo.USABLE, 0.75, false) - Halo.alpha(Halo.USABLE, 2.25, false)) > 0.05 and Halo.alpha(Halo.USABLE, 0.75, false) < Halo.TARGET_ALPHA, "A usable halo fades gently when motion is allowed.")
	check(Halo.pad_for(Halo.TARGET, 0.0, false) != Halo.pad_for(Halo.TARGET, 0.225, false) and Halo.pad_for(Halo.TARGET, 0.225, true) == Halo.pad_for(Halo.TARGET, 0.0, true), "The target halo breathes in size unless motion is reduced.")
	check(Halo.alpha(0, 1.0, false) == 0.0, "No strength means no halo.")

	load_level("res://tests/fixtures/hot_aisle.level")
	check(level.error_message.is_empty(), "Hot aisle loads: " + level.error_message)
	var part: Node2D = level.entities["parts"][0]
	var rack: Node2D
	var repair_rack: Node2D
	for candidate in level.entities["racks"]:
		if candidate.task_id == "f1":
			rack = candidate
		elif candidate.kind == "repair":
			repair_rack = candidate
	at(Vector2i(3, 6))
	check(strengths(part) == [Halo.USABLE], "A loose part has the usable halo.")
	check(strengths(rack).is_empty(), "A rack that needs a part nobody carries has no halo.")
	for mark: Dictionary in Halo.collect(level):
		check(not mark["node"] in level.entities["hazards"], "Hazards never get a halo.")
	at(Vector2i(12, 2))
	press_b()
	check(level.carried_part == "f1" and strengths(part).is_empty(), "A picked up part loses its halo.")
	check(strengths(rack) == [Halo.USABLE] and targets() == 0, "The rack gets the usable halo once its part is carried.")
	at(Vector2i(6, 2))
	check(strengths(rack) == [Halo.TARGET] and targets() == 1, "Only the rack the action button would use pulses.")
	level.carried_part = ""
	level.entities["parts"][0].taken = false
	check(strengths(part) == [Halo.USABLE], "A part is marked while the hero can still pick it up.")
	level.work_inventory.items["x"] = "fuse"
	level.work_inventory.carried = "x"
	check(strengths(part).is_empty(), "A part is not marked while the hands are full.")
	level.work_inventory.carried = ""
	rack.set_done(true)
	check(strengths(rack).is_empty(), "Finished work has no halo.")
	check(repair_rack == null or strengths(repair_rack) == [Halo.USABLE], "Another unfinished rack is marked the same way.")

	level.health.hits_taken = 0
	level.health.segments = level.Health.MAX_SEGMENTS
	level.explore = true
	check(Halo.collect(level).is_empty(), "Explore mode shows no halos.")
	level.explore = false

	load_level("res://levels/06-cooling-gallery.level")
	check(level.error_message.is_empty(), "Cooling gallery loads: " + level.error_message)
	var sources: Array = level.entities["work_resources"]
	var stations: Array = level.entities["work"]
	at(Vector2i(2, 18))
	for source in sources:
		check(strengths(source) == [Halo.USABLE], "Every collectable resource has the usable halo.")
	var sites_before := []
	for mark: Dictionary in Halo.collect(level):
		if mark["node"] in stations:
			sites_before.append(mark["strength"])
	check(sites_before.size() == 7 and sites_before.all(func(value: int) -> bool: return value == Halo.USABLE), "Every unfinished work site is marked the same way, so order stays hidden.")
	check(targets() == 0, "Nothing pulses away from every object.")
	for station in stations:
		for mark: Dictionary in Halo.collect(level):
			check(not (mark["node"] == station and mark["rect"].size.x == 0.0), "Work sites have a visible halo area.")
	at(Vector2i(6, 18))
	check(targets() == 1 and strengths(sources[0]) == [Halo.TARGET], "Standing at a resource makes it the one pulse.")
	level.action_override = {&"interact": true}
	level.step(DT)
	level.action_override = {}
	level.step(DT)
	check(level.work_inventory.carried == "cooling:0" and strengths(sources[0]).is_empty(), "A carried resource loses its halo.")
	var site_strengths := []
	for mark: Dictionary in Halo.collect(level):
		if mark["node"] == stations[0]:
			site_strengths.append(mark["strength"])
	check(site_strengths == [Halo.USABLE, Halo.USABLE], "Carrying does not single out the site the item belongs to.")
	level.player.position = stations[0].sites[0]
	level.step(DT)
	check(targets() == 1 and strengths(stations[0]).has(Halo.TARGET), "The work site the action button would use pulses.")
	level.player.position = stations[0].sites[1]
	level.step(DT)
	check(targets() == 0, "A site that refuses the action does not pulse.")
	var blocked_site: Vector2 = stations[0].sites[1]
	var other_site: Vector2 = stations[1].sites[0]
	stations[1].sites[0] = blocked_site + Vector2(8.0, 0.0)
	check(stations[0].order.prompt(1)["action"].is_empty() and not stations[1].order.prompt(0)["action"].is_empty(), "Overlapping stations include one blocked site and one actionable site.")
	level.player.position = blocked_site
	level.step(DT)
	check(targets() == 0, "The nearest blocked station prevents a farther overlapping station from pulsing.")
	stations[1].sites[0] = other_site
	check(level.entities["hazards"].all(func(hazard: Node2D) -> bool: return Halo.collect(level).all(func(mark: Dictionary) -> bool: return mark["node"] != hazard)), "Hazards in the gallery have no halo.")

	level.queue_free()
	await process_frame
	print("HALO_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		print("FAIL: " + message)
