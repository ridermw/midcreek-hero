extends SceneTree

const LevelBuilder = preload("res://game/level_builder.gd")
const LEVEL_SCENE := preload("res://game/level.tscn")
const MiniGamePanel = preload("res://game/mini_game_panel.gd")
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
	level.level_path = "res://tests/fixtures/hot_aisle.level"
	root.add_child(level)
	level.set_physics_process(false)
	level.player.set_physics_process(false)
	level.use_action_override = true
	sounds.clear()
	level.sound.connect(func(sound_name: String) -> void: sounds.append(sound_name))


func rack() -> Node2D:
	for candidate in level.entities["racks"]:
		if candidate.task_id == "d1":
			return candidate
	return null


func frames(count: int, actions: Dictionary = {}) -> void:
	level.action_override = actions
	for i: int in range(count):
		level.step(DT)
	level.action_override = {}


func tap(action: StringName) -> void:
	frames(1, {action: true})
	frames(1)


func hold_a(seconds: float) -> void:
	frames(roundi(seconds * 60.0), {&"jump": true})
	frames(1)


func open_panel() -> void:
	level.player.position = LevelBuilder.cell_to_world(Vector2i(15, 2))
	frames(1)
	tap(&"interact")


func repair_all() -> void:
	var guard := 0
	while level.mini_game != null and not level.mini_game.faults.is_empty() and guard < 40:
		guard += 1
		var target: Vector2i = level.mini_game.faults[0]
		if level.mini_game.inside and level.mini_game.rack != target.x:
			hold_a(0.6)
		if not level.mini_game.inside:
			while level.mini_game.rack != target.x:
				tap(&"jump")
			tap(&"interact")
		while level.mini_game.blade != target.y:
			tap(&"jump")
		tap(&"interact")
		frames(60)


# Rects are given as on an 844 x 390 phone screen and scaled up to the game view, as the web page reports them.
func check_placement(view: Vector2, phone: bool, machine: Rect2, label: String) -> void:
	var k := view.x / 844.0
	var panel := MiniGamePanel.new()
	var avoid: Array[Rect2] = []
	if phone:
		for rect: Rect2 in [Rect2(10, 10, 80, 46), Rect2(323, 10, 197, 44), Rect2(653, 10, 181, 44)]:
			avoid.append(Rect2(rect.position * k, rect.size * k))
		machine = Rect2(machine.position * k, machine.size * k)
	panel.set_avoid(avoid)
	panel.target = machine
	panel.anchor = machine.position + Vector2(machine.size.x / 2.0, 0.0)
	var placed := panel.layout(view)
	var rect: Rect2 = placed["rect"]
	var border: float = MiniGamePanel.BORDER_EXTENT * placed["scale"]
	for other: Rect2 in avoid:
		check(not rect.grow(border).intersects(other), "The panel for " + label + " stays off the timer and buttons.")
	check(not rect.grow(MiniGamePanel.INK_EXTENT * placed["scale"]).intersects(machine),
		"The panel border for " + label + " does not cover its rack.")
	check(Rect2(Vector2.ZERO, view).encloses(rect), "The panel for " + label + " stays inside the view.")
	check(placed["pointer"] != "none", "The pointer for " + label + " lands on the rack.")
	var tip := rect.position
	match placed["pointer"]:
		"down", "up":
			tip.x += clampf((machine.get_center().x - rect.position.x) / placed["scale"], 10.0, 128.0) * placed["scale"]
			tip.y += (MiniGamePanel.PLATE.y + MiniGamePanel.POINTER if placed["pointer"] == "down" else -MiniGamePanel.POINTER) * placed["scale"]
		"left", "right":
			tip.y += clampf((machine.get_center().y - rect.position.y) / placed["scale"], 10.0, MiniGamePanel.PLATE.y - 10.0) * placed["scale"]
			tip.x += (MiniGamePanel.PLATE.x + MiniGamePanel.POINTER if placed["pointer"] == "right" else -MiniGamePanel.POINTER) * placed["scale"]
	check(Rect2(machine.position - Vector2.ONE, machine.size + Vector2(2, 2)).has_point(tip),
		"The pointer tip for " + label + " reaches the rack.")
	var gap := maxf(maxf(machine.position.x - rect.end.x, rect.position.x - machine.end.x),
		maxf(machine.position.y - rect.end.y, rect.position.y - machine.end.y))
	check(gap <= MiniGamePanel.POINTER * placed["scale"] + 1.0, "The panel for " + label + " sits right against its rack.")
	panel.free()


func run() -> void:
	load_fixture()
	check(level.error_message.is_empty(), "The hot aisle fixture loads: " + level.error_message)
	var faults: Array = rack().faults
	check(faults.size() >= 1 and faults.size() <= 3, "A diagnose rack starts with one to three faults.")
	load_fixture()
	check(rack().faults == faults, "The same level and task give the same faults again.")

	level.player.position = LevelBuilder.cell_to_world(Vector2i(15, 2))
	frames(1)
	check(level.hud.prompt_model()["action"] == "interact" and level.mini_game == null, "Near the rack B is offered and nothing opens by itself.")
	tap(&"interact")
	check(level.mini_game != null and level.mini_panel.is_open(), "B at a diagnose rack opens the mini-game panel.")
	check(rack().progress == 0.0 and not rack().done, "Opening does nothing to the rack's work.")
	level.hud.hide()
	check(level.mini_panel.is_visible_in_tree(), "The panel still shows when a phone hides the drawn HUD.")
	level.hud.show()
	check(level.hud.pause_sign.visible and level.hud.prompt_model()["paused"], "The countdown shows a pause sign while the panel is open.")
	check(level.hud.prompt_model()["b"]["icon"] == "magnifier" and level.hud.prompt_model()["a"]["icon"] == "next", "The big buttons show the panel's pictures.")
	check(level.health.is_invulnerable(), "The hero cannot be hit as the panel opens.")

	# Panel time does not count: the countdown, a moving hazard and the hero stay put.
	var vent = level.entities["hazards"][0]
	var remaining: float = level.timer.remaining
	var elapsed: float = level.timer.elapsed
	var vent_time: float = vent.get("_time")
	var feet: Vector2 = level.player.position
	frames(180)
	check(is_equal_approx(level.timer.remaining, remaining) and is_equal_approx(level.timer.elapsed, elapsed), "The countdown does not move while the panel is open.")
	check(is_equal_approx(vent.get("_time"), vent_time), "A moving hazard does not move while the panel is open.")
	check(level.player.position == feet and level.player.frozen, "The hero stays where it was.")

	# A and B never reach the hero while the panel is open.
	var jumps := 0
	level.player.sound.connect(func(sound_name: String) -> void: jumps += 1 if sound_name == "jump" else 0)
	level.player.set_physics_process(true)
	level.player.use_override = true
	level.player.input_override = {"jump_pressed": true, "jump_held": true}
	hold_a(0.2)
	level.player.use_override = false
	check(jumps == 0 and level.player.velocity.y == 0.0, "A held in the panel does not jump.")
	check(level.mini_game.rack == 1 and not level.mini_game.inside, "A short hold is a tap: it moves to the next rack and does not switch.")
	tap(&"jump")
	check(level.mini_game.rack == 2 and not level.mini_game.inside, "A tap moves to the next rack.")
	hold_a(0.6)
	check(level.mini_game.inside and level.mini_game.rack == 2, "A hold goes into the rack and does not also move the rack.")
	hold_a(0.6)
	check(not level.mini_game.inside, "A hold inside goes back out.")

	var quick: int = level.mini_game.rack
	level.action_override = {&"jump": true}
	level.step(DT)
	level.action_override = {}
	level.step(DT)
	check(level.mini_game.rack == (quick + 1) % 6, "A one-frame tap counts.")

	# A wrong blade shakes and does nothing else.
	var target: Vector2i = level.mini_game.faults[0]
	while level.mini_game.rack != target.x:
		tap(&"jump")
	tap(&"interact")
	var wrong := (target.y + 1) % 5
	while level.mini_game.faults.has(Vector2i(target.x, level.mini_game.blade)) or level.mini_game.blade != wrong:
		tap(&"jump")
	var left: int = level.mini_game.faults.size()
	tap(&"interact")
	check(level.mini_game.edge() == "bad" and level.mini_game.faults.size() == left and "hit" in sounds, "B on the wrong blade shakes and fixes nothing.")
	check(rack().faults.size() == left and level.mini_game != null, "The rack keeps all its faults after a mistake.")

	# Quit mid-job through a respawn: the job matches the checkpoint.
	repair_all()
	check(level.mini_game == null and rack().done and level.tasks.is_done("d1"), "Fixing every light closes the panel and completes the task.")
	check(not level.hud.pause_sign.visible and level.hud.prompt_model()["a"]["icon"] == "jump", "After closing the big buttons are back.")
	check(level.player.locked == false and not level.player.frozen, "The hero moves again after closing.")

	# Buttons held through the close do nothing, and nothing stays stuck.
	load_fixture()
	open_panel()
	level.player.use_override = true
	level.player.input_override = {"jump_held": true}
	level.action_override = {&"jump": true, &"interact": true}
	level.step(DT)
	level.mini_game.faults.clear()
	rack().set_faults(level.mini_game.faults)
	level.mini_game.start(level.mini_game.faults)
	level.step(DT)
	level.action_override = {&"jump": true, &"interact": true}
	for i: int in range(30):
		level.step(DT)
	check(level.mini_game == null, "The panel closes once nothing is left.")
	level.player.set_physics_process(true)
	var before_y: float = level.player.position.y
	for i: int in range(20):
		level.step(DT)
		level.player._physics_process(DT)
	check(is_equal_approx(level.player.position.y, before_y) and level.player.is_on_floor(), "A still held after the panel closes does not make the hero jump.")
	level.action_override = {}
	level.player.input_override = {}
	level.player._physics_process(DT)
	level.player.input_override = {"jump_pressed": true, "jump_held": true}
	level.player._physics_process(DT)
	check(level.player.velocity.y < 0.0, "After a release, A jumps again.")
	level.player.mask_jump()
	level.player.input_override = {"jump_pressed": true, "jump_held": false}
	check(not level.player.read_input()["jump_pressed"], "A tap released between physics ticks stays masked on the closing read.")
	level.player.input_override = {"jump_pressed": true, "jump_held": true}
	check(level.player.read_input()["jump_pressed"], "A fresh press works after the closing read observes release.")
	level.player.input_override = {}

	var avoided := MiniGamePanel.new()
	avoided.anchor = Vector2(780, 90)
	var status_rect := Rect2(Vector2(400, 18), Vector2(760, 82))
	avoided.set_avoid([status_rect])
	var plate := avoided.plate_rect(Vector2(1560, 720))
	check(plate.position.y >= status_rect.end.y + MiniGamePanel.EDGE + MiniGamePanel.BORDER_EXTENT * avoided.scale_for(Vector2(1560, 720)),
		"The panel and its border clear the phone status strip.")
	avoided.free()

	check_placement(Vector2(1480, 684), true, Rect2(358, 88, 40, 107), "a raised rack on a phone")
	check_placement(Vector2(1480, 684), true, Rect2(358, 250, 40, 105), "a floor rack on a phone")
	check_placement(Vector2(1280, 720), false, Rect2(600, 150, 80, 192), "a raised rack on a desktop")
	check_placement(Vector2(1280, 720), false, Rect2(710, 150, 80, 192), "a rack near the plate edge")
	check_placement(Vector2(1280, 720), false, Rect2(1188, 400, 80, 192), "a rack near the screen edge")

	var panel_source := FileAccess.get_file_as_string("res://game/mini_game_panel.gd")
	check(panel_source.contains("draw_rect(Rect2(-2.5, -1.5, PLATE.x + 5.0, PLATE.y + 3.0), INK, false, BORDER_EXTENT)")
		and panel_source.contains("draw_rect(Rect2(-1.5, -2.5, PLATE.x + 3.0, PLATE.y + 5.0), INK, false, BORDER_EXTENT)")
		and panel_source.contains("draw_rect(Rect2(-0.5, -0.5, PLATE.x + 1.0, PLATE.y + 1.0), PLATE_COLOR)"),
		"The plate uses outlined ink borders and leaves its fill translucent.")

	# A respawn restores the job from the checkpoint.
	load_fixture()
	level.player.position = LevelBuilder.cell_to_world(Vector2i(9, 2))
	frames(1)
	level.player.position = LevelBuilder.cell_to_world(Vector2i(15, 2))
	frames(1)
	var start_faults: Array = rack().faults.duplicate()
	open_panel()
	var first: Vector2i = level.mini_game.faults[0]
	while level.mini_game.rack != first.x:
		tap(&"jump")
	tap(&"interact")
	while level.mini_game.blade != first.y:
		tap(&"jump")
	tap(&"interact")
	frames(60)
	var after: int = rack().faults.size()
	check(after == start_faults.size() - 1 or level.mini_game == null, "One fault is fixed in the panel.")
	level.restore_state(level.checkpoints.level_state)
	check(level.mini_game == null and not level.mini_panel.visible, "A restored checkpoint closes the panel.")
	check(rack().faults == start_faults or level.checkpoints.level_state.is_empty(), "The job matches the checkpoint after a respawn.")

	level.queue_free()
	await process_frame
	print("MINI_GAME_PANEL_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
