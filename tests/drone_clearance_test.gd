# godot_test_args: --fixed-fps 60
extends SceneTree

const LEVEL = preload("res://game/level.tscn")
const Drone = preload("res://game/hazards/drone.gd")
const FLOOR_Y := 224.0
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var drone := Drone.new()
	drone.position = Vector2(400, FLOOR_Y)
	root.add_child(drone)
	check(drone.has_method("beam_rect"), "The drone exposes one beam rectangle for drawing and damage.")
	if drone.has_method("beam_rect"):
		var beam: Rect2 = drone.beam_rect()
		check(drone.hit_rect() == beam, "The hit rectangle is the drawn beam rectangle.")
		check(is_equal_approx(beam.end.y, FLOOR_Y) and is_equal_approx(beam.position.y, FLOOR_Y - 44.0), "The beam spans the floor to 44 px above it: %s" % beam)
		drone.advance(0.37)
		check(drone.hit_rect() == drone.beam_rect() and is_equal_approx(drone.hit_rect().end.y, FLOOR_Y), "Bobbing does not move the beam.")
	drone.queue_free()
	for hero: String in ["man", "woman"]:
		await expect(hero, "jump", false)
		await expect(hero, "walk", true)
	print("DRONE_CLEARANCE_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func expect(hero: String, move: String, hit: bool) -> void:
	var level := LEVEL.instantiate()
	level.character = hero
	level.level_path = "res://tests/fixtures/drone.level"
	root.add_child(level)
	check(level.error_message.is_empty(), "The drone fixture loads: " + level.error_message)
	var drone: Node2D = level.entities["hazards"][0]
	drone.patrol.speed = 0.0
	var player: Node = level.player
	player.respawn(Vector2(drone.position.x + 140, FLOOR_Y))
	await physics_frame
	var passed := false
	for frame: int in range(150):
		var gap: float = player.position.x - drone.position.x
		player.use_override = true
		var input := {"direction": -1.0}
		if move == "jump" and gap <= 70.0 and gap > 60.0:
			input = {"direction": -1.0, "jump_pressed": true, "jump_held": true}
		elif move == "jump" and not player.is_on_floor():
			input["jump_held"] = true
		player.input_override = input
		await physics_frame
		passed = passed or player.position.x < drone.position.x - 40.0
		if level.health.hits_taken > 0 or (passed and frame > 60):
			break
	var took_hit: bool = level.health.hits_taken > 0
	if hit:
		check(took_hit, "%s: walking into the drone beam is hit." % hero)
	else:
		check(not took_hit and passed, "%s: a jump passes over the drone beam without a hit (x=%.0f)." % [hero, player.position.x])
	level.queue_free()
	await process_frame


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		print("FAIL: " + message)
