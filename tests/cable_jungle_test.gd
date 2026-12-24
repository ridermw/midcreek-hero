extends SceneTree

const LevelBuilder = preload("res://game/level_builder.gd")
const MobileInput = preload("res://game/mobile_input.gd")
const ReelIn = preload("res://game/mini_games/reel_in.gd")
const MovingSnag = preload("res://game/hazards/moving_snag.gd")
const PlayerMotor = preload("res://game/player_motor.gd")
const LEVEL_SCENE := preload("res://game/level.tscn")
const DT := 1.0 / 60.0

var checks: int = 0
var failures: int = 0
var level: Node2D
var sounds: Array[String] = []


func _initialize() -> void:
	run.call_deferred()


func load_fixture() -> void:
	if level != null:
		level.queue_free()
	level = LEVEL_SCENE.instantiate()
	level.level_path = "res://tests/fixtures/cable_jungle.level"
	root.add_child(level)
	level.set_physics_process(false)
	level.player.set_physics_process(false)
	level.use_action_override = true
	sounds.clear()
	level.sound.connect(func(sound_name: String) -> void: sounds.append(sound_name))


func at(cell: Vector2i) -> void:
	level.player.position = LevelBuilder.cell_to_world(cell)


func tap(action: StringName) -> void:
	level.action_override = {action: true}
	level.step(DT)
	level.action_override = {}
	level.step(DT)


func hold_until_snap() -> bool:
	var game: RefCounted = level.mini_game
	level.action_override = {&"interact": true}
	for i: int in range(600):
		level.step(DT)
		if game.snaps > 0:
			level.action_override = {}
			level.step(DT)
			return true
	level.action_override = {}
	return false


# Plays like a careful person: reels, and eases off before the cable gets tight or while it is caught.
func reel_in() -> void:
	var game: RefCounted = level.mini_game
	for i: int in range(1800):
		if level.mini_game != game:
			level.action_override = {}
			for frame: int in range(40):
				level.step(DT)
			return
		var reel: bool = game.tension < (0.35 if game.caught else 0.68)
		level.action_override = {&"interact": reel}
		level.step(DT)
	level.action_override = {}


func die() -> void:
	for i: int in range(5):
		level.health.damage()
		level.health.tick(1.0)
	level.step(DT)


func run() -> void:
	var snag := MovingSnag.new()
	snag.position = Vector2(200, 100)
	snag.setup()
	var low := 200.0
	var high := 200.0
	for i: int in range(600):
		snag.advance(DT)
		low = minf(low, snag.position.x)
		high = maxf(high, snag.position.x)
	check(absf(low - (200.0 - 96.0)) < 2.0 and absf(high - (200.0 + 96.0)) < 2.0, "A moving snag patrols 3 tiles each way.")
	snag.free()

	var climber := PlayerMotor.new()
	climber.step({"vertical": -1.0}, {"on_ladder": true}, DT)
	check(climber.step({"vertical": -1.0, "direction": 1.0}, {"on_ladder": true}, DT).x == PlayerMotor.CLIMB_SPEED, "A climber can step sideways off a ladder.")

	load_fixture()
	check(level.error_message.is_empty(), "The cable fixture loads: " + level.error_message)
	check(level.entities["ports"].size() == 1 and level.entities["hazards"][0] is MovingSnag, "Ports and moving snags are built.")
	check(level.get_node("World/Solids").find_children("Ladder*", "", true, false).size() == 4, "Ladder cells are drawn.")
	at(Vector2i(10, 4))
	level.step(DT)
	check(level.player.on_ladder, "Standing at a ladder sets on_ladder.")
	at(Vector2i(9, 4))
	level.step(DT)
	check(not level.player.on_ladder, "Leaving the ladder clears on_ladder.")
	at(Vector2i(15, 4))
	level.step(DT)
	check(level.hud.prompt_model()["description"].contains("reel"), "A cable port offers to reel the cable in.")
	tap(&"interact")
	check(level.mini_game is ReelIn and level.entities["ports"][0].state == "active" and level.player.locked, "B at a port opens the reel-in panel and locks the player.")
	check(level.hud.prompt_model()["a"]["icon"] == "slack" and level.hud.prompt_model()["b"]["icon"] == "reel", "A gives slack and B reels in.")
	var snapped := hold_until_snap()
	check(snapped and "hit" in sounds and level.mini_game != null and not level.tasks.is_done("c1"), "Holding B too long snaps the cable and the panel stays open.")
	check(level.mini_game.plug <= level.mini_game.tier["start"] and level.mini_game.tension == 0.0, "A snap sends the plug back to the start.")
	check(level.health.hits_taken == 0 and level.respawns == 0, "A snap never hurts the hero.")
	reel_in()
	check(level.tasks.is_done("c1") and "repair_done" in sounds and not level.player.locked and level.mini_game == null, "Reeling in carefully completes the reseat task and frees the hero.")
	check(level.entities["ports"][0].done and level.entities["ports"][0].state == "idle", "The port lights up and stops reeling.")
	load_fixture()
	at(Vector2i(15, 4))
	level.step(DT)
	tap(&"interact")
	level.mini_game.plug = 0.5
	level.restore_state(level.capture_state())
	check(level.mini_game == null and level.entities["ports"][0].state == "idle" and not level.tasks.is_done("c1"), "A restored checkpoint closes the panel and the port can start again.")
	load_fixture()
	at(Vector2i(3, 4))
	level.step(DT)
	at(Vector2i(15, 4))
	level.step(DT)
	tap(&"interact")
	reel_in()
	check(level.tasks.is_done("c1") and level.entities["ports"][0].done, "The reseat is complete after the first checkpoint.")
	die()
	check(not level.tasks.is_done("c1") and not level.entities["ports"][0].done and level.entities["ports"][0].state == "idle", "A respawn undoes a reseat completed after the checkpoint.")
	at(Vector2i(15, 4))
	level.step(DT)
	tap(&"interact")
	reel_in()
	at(Vector2i(18, 4))
	level.step(DT)
	check(level.checkpoints.index == 1 and level.tasks.is_done("c1"), "The next checkpoint records the completed reseat.")
	die()
	check(level.tasks.is_done("c1") and level.entities["ports"][0].done, "A reseat completed before the next checkpoint survives a respawn.")
	# A quick touch tap on A (down and up before the next step) still gives slack while B is held.
	var tensions: Array[float] = []
	for quick: bool in [false, true]:
		load_fixture()
		at(Vector2i(15, 4))
		level.step(DT)
		tap(&"interact")
		var touch := MobileInput.new()
		level.use_action_override = false
		level.mobile_input = touch
		level.mini_game.tension = 0.5
		touch.set_action(&"interact", true)
		touch.advance()
		level.step(DT)
		if quick:
			touch.set_action(&"jump", true)
			touch.set_action(&"jump", false)
		touch.advance()
		level.step(DT)
		tensions.append(level.mini_game.tension)
	check(tensions[1] < tensions[0], "A quick tap on A gives slack while B reels the cable.")
	level.queue_free()
	await process_frame
	print("CABLE_JUNGLE_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
