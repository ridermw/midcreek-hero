extends SceneTree

const CameraRig = preload("res://game/camera_rig.gd")
const ScreenWipe = preload("res://game/screen_wipe.gd")
const Player = preload("res://game/player.gd")
const MobileInput = preload("res://game/mobile_input.gd")
const Feel = preload("res://game/feel.gd")
const LEVEL_SCENE := preload("res://game/level.tscn")
const DT := 1.0 / 60.0

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	test_rig()
	await test_level()
	print("POLISH_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func test_rig() -> void:
	var rig := CameraRig.new()
	var feet := Vector2(400, 300)
	var cam := rig.snap(feet)
	check(cam == feet, "A snap centres on the hero.")
	for i: int in range(120):
		feet.x += 3.0
		cam = rig.follow(feet, 180.0, 1.0, true, DT)
	check(cam.x - feet.x >= CameraRig.LOOK_AHEAD - 1.0, "Running right shows more of the right.")
	var before := cam.x - feet.x
	feet.x -= 3.0
	cam = rig.follow(feet, -180.0, -1.0, true, DT)
	check(absf((cam.x - feet.x) - before) < 8.0, "Turning eases instead of jumping across.")
	for i: int in range(120):
		feet.x -= 3.0
		cam = rig.follow(feet, -180.0, -1.0, true, DT)
	check(cam.x - feet.x <= -CameraRig.LOOK_AHEAD + 1.0, "Running left shows more of the left.")
	check(cam == cam.round(), "The camera sits on whole pixels.")
	rig.snap(Vector2(400, 300))
	for height: float in [0.0, 20.0, 40.0, 60.0, 40.0, 20.0, 0.0]:
		cam = rig.follow(Vector2(400, 300.0 - height), 0.0, 1.0, height == 0.0, DT)
	check(cam.y == 300.0, "A small hop does not move the camera.")
	rig.snap(Vector2(400, 300))
	cam = rig.follow(Vector2(400, 700), 0.0, 1.0, false, DT)
	check(cam.y >= 700.0 - CameraRig.BAND_BELOW - 1.0, "A fall is followed at once.")
	rig.snap(Vector2(400, 300))
	cam = rig.follow(Vector2(400, 100), 0.0, 1.0, false, DT)
	check(cam.y <= 100.0 + CameraRig.BAND_ABOVE + 1.0, "A climb is followed at once.")


func make_level() -> Node:
	var level := LEVEL_SCENE.instantiate()
	level.level_path = "res://tests/fixtures/controller.level"
	root.add_child(level)
	level.set_physics_process(false)
	level.player.set_physics_process(false)
	level.player.use_override = true
	level.use_action_override = true
	return level


func test_level() -> void:
	var level := make_level()
	check(level.wipe.active() and level.wipe.cover == 1.0, "A level starts closed and opens.")
	check(ScreenWipe.START_SECONDS < 1.0 and ScreenWipe.RESPAWN_SECONDS < 0.5 and ScreenWipe.EXIT_SECONDS < 1.0, "Wipe lengths stay inside the limits.")
	level.wipe.advance(ScreenWipe.START_SECONDS + 0.01)
	check(level.wipe.cover == 0.0 and not level.wipe.active(), "The start wipe ends.")
	level.wipe.open(ScreenWipe.START_SECONDS)
	level.wipe.skip()
	check(level.wipe.cover == 0.0, "A press skips the wipe.")

	var player: Player = level.player
	var touch_input := MobileInput.new()
	level.mobile_input = touch_input
	player.mobile_input = touch_input
	level.wipe.open(ScreenWipe.START_SECONDS)
	touch_input.set_action(&"jump", true)
	touch_input.advance()
	level._physics_process(DT)
	check(not level.wipe.active(), "A mobile tap skips a wipe on the physics clock.")
	check(touch_input.pressed(&"jump"), "A mobile tap remains available to the player after skipping.")
	touch_input.clear()

	var effects: Array[StringName] = []
	player.effect.connect(func(kind: StringName, _at: Vector2, _strength: float, _direction: float) -> void: effects.append(kind))
	for i: int in range(40):
		player._physics_process(DT)
	check(player.is_on_floor(), "The hero settles on the floor.")
	var shape_before: Vector2 = player.collision.shape.size
	player.input_override = {"direction": 1.0, "jump_pressed": true, "jump_held": true}
	player._physics_process(DT)
	check(player.velocity.y < 0.0 and &"takeoff" in effects, "A jump is immediate and emits its effect signal.")
	player.input_override = {"direction": 1.0, "jump_held": true}
	for i: int in range(200):
		player._physics_process(DT)
		if &"land" in effects:
			break
	check(&"land" in effects and &"start" in effects, "Landing and starting to run emit effect signals.")
	check(player.sprite.scale.y < 0.5, "A landing squashes the sprite.")
	check(player.collision.shape.size == shape_before, "Squash never changes the collision shape.")
	player.reduced_motion = true
	player._start_squash(500.0)
	player._update_squash(DT)
	check(player.sprite.scale == Vector2(0.5, 0.5), "Reduced motion has no squash.")
	player.reduced_motion = false
	player.input_override = {"direction": -1.0}
	for i: int in range(30):
		player._physics_process(DT)
	check(&"turn" in effects, "Turning emits its effect signal.")
	player.input_override = {}
	for i: int in range(30):
		player._physics_process(DT)
	check(&"stop" in effects, "Stopping emits its effect signal.")

	level.wipe.skip()
	level.player.position.y = 100000.0
	level.step(DT)
	check(level.respawns == 1 and level.wipe.cover == 1.0, "A respawn covers and reopens the screen.")
	touch_input.set_action(&"move_right", true)
	touch_input.set_action(&"jump", true)
	touch_input.advance()
	level.player.dead = true
	level._respawn()
	check(touch_input.held(&"move_right") and not touch_input.pressed(&"jump"), "A thumb held through a fatal respawn keeps working without a stray jump.")
	touch_input.clear()
	var seconds := 0.0
	while level.wipe.active():
		level.wipe.advance(DT)
		seconds += DT
	check(seconds < 0.5, "The respawn wipe takes under half a second.")
	level.wipe.open(ScreenWipe.RESPAWN_SECONDS)
	player.input_override = {"jump_pressed": true, "jump_held": true}
	for i: int in range(40):
		player._physics_process(DT)
	player.input_override = {}
	level.player.position.y = 100000.0
	level.step(DT)
	player.input_override = {"jump_pressed": true, "jump_held": true}
	var rose := false
	for i: int in range(6):
		player._physics_process(DT)
		player.input_override = {"jump_held": true}
		rose = rose or player.velocity.y < 0.0
	check(rose, "A jump pressed right after a respawn works.")
	check(not FileAccess.file_exists("res://game/dust.gd") and not level.get_node("World").find_children("*", "Node2D", true, false).any(func(n: Node) -> bool: return n.get_script() != null and str(n.get_script().resource_path).contains("dust")), "No white dust specks are drawn under the hero.")

	var played: Array[String] = []
	level.sound.connect(func(name: String) -> void: played.append(name))
	level.hud.hide()
	level.hud.show_stars(3, true)
	level.hud.land_star(0)
	check(level.hud.star_row.is_visible_in_tree() and level.hud.star_icons[0].modulate.a > 0.0, "Completion stars stay visible with the mobile HUD hidden.")
	level.hud.show()
	level.hud.show_stars(3, true)
	level._begin_exit(3, true)
	var done := [false]
	level.exit_done.connect(func() -> void: done[0] = true)
	var total := 0.0
	while not done[0] and total < 2.0:
		level.advance_exit(DT)
		level.wipe.advance(DT)
		total += DT
	check(done[0] and total < 1.0, "Finishing takes under a second.")
	check(played.count("pickup") == 3, "Each star lands with a sound.")
	var skipped := make_level()
	skipped.hud.show_stars(2, true)
	skipped._begin_exit(2, true)
	skipped.skip_exit()
	check(not skipped.exit_active, "A press skips the finish.")
	skipped.queue_free()

	level.hud.reduced_motion = true
	level._apply_reduced_motion()
	level.shake_remaining = Feel.SHAKE_SECONDS
	level.camera.offset = Vector2(8, 8)
	level._update_shake(DT)
	check(level.shake_remaining == 0.0 and level.camera.offset == Vector2.ZERO, "Reduced motion suppresses an active hit shake.")
	level.wipe.open(ScreenWipe.START_SECONDS)
	total = 0.0
	while level.wipe.active():
		level.wipe.advance(DT)
		total += DT
	check(total <= ScreenWipe.FADE_SECONDS + 0.02, "Reduced motion makes the wipe a quick fade.")
	level.queue_free()
	await process_frame


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
