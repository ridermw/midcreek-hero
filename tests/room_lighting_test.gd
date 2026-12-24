extends SceneTree

const Room = preload("res://game/room_lighting.gd")
const LEVEL_SCENE := preload("res://game/level.tscn")
const DT := 1.0 / 60.0

var checks := 0
var failures := 0
var level: Node2D


func _initialize() -> void:
	run.call_deferred()


func load_level(path: String, explore := false) -> void:
	if level != null:
		level.queue_free()
	level = LEVEL_SCENE.instantiate()
	level.level_path = path
	level.explore = explore
	root.add_child(level)
	level.set_physics_process(false)
	level.player.set_physics_process(false)


func settle(seconds: float) -> void:
	for i: int in range(int(seconds / DT)):
		level.room_lighting.refresh(level, DT)


# Puts out a bay's fire and finishes its job, as the level does when the order completes.
func finish_fire_job(id: String) -> void:
	for station in level.entities["work"]:
		if station.order.definition["id"] == id:
			station.order.restore_state({"equipped": false, "charge": 0.0, "intensity": 0.0})
			station.apply_effects()
	level.tasks.complete(id)


func run() -> void:
	check(Room.dim_alpha(0.0) > Room.dim_alpha(0.5) and Room.dim_alpha(0.5) > Room.dim_alpha(1.0), "More recovery means a lighter room.")
	check(Room.dim_alpha(1.0) == 0.0, "A finished room is not dimmed.")
	check(Room.dim_alpha(0.0) <= 0.4, "The dimmest room still lets the scene be seen.")
	check(Room.lit_lamps(0.0, 7) == 0 and Room.lit_lamps(1.0, 7) == 7 and Room.lit_lamps(0.34, 7) > 0, "Recovery turns lamps on and the last job turns on them all.")
	check(Room.recovery_target(1, 3) > Room.recovery_target(0, 3) and Room.recovery_target(3, 3) == 1.0, "Each job recovers part of the room.")
	check(Room.alarm_target(1) == 1.0 and Room.alarm_target(0) == 0.0, "Alarms run only while a fire burns.")
	check(Room.beam_angle(0.7, 0.3, true) == Room.beam_angle(5.1, 0.3, true), "Reduced motion holds the beam still.")
	check(absf(Room.beam_angle(1.0, 0.0, false) - Room.beam_angle(2.0, 0.0, false)) > 0.1, "Beams sweep.")
	check(Room.SWEEP_PERIOD >= 2.0, "A beam passes a spot less than once a second.")
	var steady := true
	for i: int in range(120):
		steady = steady and absf(Room.fire_flicker(i * 0.1, 0.2, true) - 1.0) < 0.0001
		check(absf(Room.fire_flicker(i * 0.1, 0.2, false) - 1.0) <= Room.FIRE_FLICKER, "Fire light varies by only a few percent.")
	check(steady, "Reduced motion holds fire light steady.")

	load_level("res://levels/10-fire-response-hall.level")
	await process_frame
	var room: Node2D = level.room_lighting
	check(room != null, "Level 10 sets up room lighting from its level file.")
	check(room.lamps.size() == 7, "The level file places the lamps.")
	room.refresh(level, DT)
	var emergency_dim: float = Room.dim_alpha(room.recovery)
	check(room.recovery == 0.0 and room.alarm == 1.0 and room.burning() == 2, "The hall starts in emergency with two fires and alarms on.")
	check(level.solids.modulate.r < 0.8 and level.player.modulate == Color.WHITE and level.entity_root.modulate == Color.WHITE, "The emergency room darkens the floor and backdrop but not the hero or entities.")
	finish_fire_job("bay-a")
	settle(4.0)
	check(room.recovery > 0.3 and Room.dim_alpha(room.recovery) < emergency_dim, "Finishing a job brightens the room.")
	check(room.lit_count() > 0, "Finishing a job brings back lamps.")
	check(room.burning() == 1 and room.alarm == 1.0, "One fire left keeps the alarms going.")
	var partial_lamps: int = room.lit_count()
	level.checkpoints.begin(level.player.position, level.timer, level.tasks, level.capture_state())
	finish_fire_job("bay-b")
	settle(4.0)
	check(room.burning() == 0 and room.alarm == 0.0, "Both fires out stops the alarms.")
	level._respawn()
	check(is_equal_approx(room.recovery, Room.recovery_target(1, 3)) and room.alarm == 1.0 and room.burning() == 1, "After a respawn the room matches the restored jobs at once, alarms included.")
	finish_fire_job("bay-b")
	settle(0.3)
	check(room.alarm > 0.0 and room.alarm < 1.0, "Alarms fade out rather than cut.")
	settle(3.0)
	check(room.burning() == 0 and room.alarm == 0.0, "Alarms stop when the fires are out.")
	check(room.recovery > 0.6 and room.recovery < 1.0 and room.lit_count() > partial_lamps, "Fires out with a job left is partly recovered.")
	level.tasks.complete("extract")
	settle(6.0)
	check(room.recovery == 1.0 and room.lit_count() == 7 and Room.dim_alpha(room.recovery) == 0.0, "A finished room is bright.")
	check(level.solids.modulate.is_equal_approx(Color.WHITE), "A finished room shows the floor and backdrop at full brightness.")

	load_level("res://levels/10-fire-response-hall.level", true)
	await process_frame
	check(level.room_lighting != null, "Explore mode has the same lighting.")
	level.room_lighting.refresh(level, DT)
	check(level.room_lighting.alarm == 1.0 and level.room_lighting.burning() == 2, "Explore mode starts in emergency too.")

	load_level("res://levels/01-cold-aisle.level")
	await process_frame
	check(level.room_lighting == null, "Levels without a lighting setting are unchanged.")
	print("ROOM_LIGHTING_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		print("FAIL: " + message)
