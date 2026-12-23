extends SceneTree
# godot_test_args: --fixed-fps 60

const LevelBuilder = preload("res://game/level_builder.gd")
const Player = preload("res://game/player.gd")
const LEVEL_SCENE := preload("res://game/level.tscn")
const FRAMES := 80
const HALF_BODY := Player.BODY_SIZE.x / 2.0

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var paths: Array[String] = []
	for file: String in DirAccess.get_files_at("res://levels"):
		if file.ends_with(".level"):
			paths.append("res://levels/" + file)
	paths.sort()
	check(paths.size() == 16, "All 16 level files are covered.")
	for path: String in paths:
		for explore: bool in [false, true]:
			await check_level(path, explore)
	print("LEVEL_EDGE_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func ground_feet(level: Dictionary, column: int) -> Variant:
	var solids: Dictionary = level["solids"]
	for y: int in range(level["height"]):
		var kind: String = solids.get(Vector2i(column, y), "")
		if kind.is_empty() or kind == "tray":
			continue
		if solids.get(Vector2i(column, y - 1), "").is_empty():
			return Vector2(column * LevelBuilder.TILE + LevelBuilder.TILE / 2.0, y * LevelBuilder.TILE)
	return null


func check_level(path: String, explore: bool) -> void:
	var screen := LEVEL_SCENE.instantiate()
	screen.level_path = path
	screen.explore = explore
	root.add_child(screen)
	await physics_frame
	var width := float(screen.level["width"] * LevelBuilder.TILE)
	var label := "%s %s" % [path.get_file(), "explore" if explore else "normal"]
	for end: int in [-1, 1]:
		var column: int = 1 if end < 0 else screen.level["width"] - 2
		var feet: Variant = ground_feet(screen.level, column)
		if feet == null:
			continue
		for variant: String in ["run", "jump", "slide", "up"]:
			screen.player.respawn(feet)
			screen.player.use_override = true
			var start_hits: int = screen.health.hits_taken
			var start_respawns: int = screen.respawns
			var inside := true
			var wall_contact := false
			for frame: int in range(FRAMES):
				var input := {"direction": float(end), "jump_held": variant == "jump", "jump_pressed": variant == "jump"}
				if variant == "slide" and frame % 20 == 0:
					input["slide_pressed"] = true
				if variant == "up":
					input["vertical"] = -1.0
				screen.player.input_override = input
				await physics_frame
				var x: float = screen.player.position.x
				inside = inside and x >= HALF_BODY - 0.01 and x <= width - HALF_BODY + 0.01
				wall_contact = wall_contact or screen.player.is_on_wall()
			var where := "%s %s end, %s" % [label, "left" if end < 0 else "right", variant]
			check(inside, where + ": the whole body stays on the map.")
			check(screen.respawns == start_respawns and screen.health.hits_taken == start_hits, where + ": no respawn or damage.")
			check(not wall_contact, where + ": the end is not a wall.")
	screen.queue_free()
	await process_frame


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
		print("FAIL: ", message)
