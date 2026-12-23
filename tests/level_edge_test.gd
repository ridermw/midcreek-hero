extends SceneTree
# godot_test_args: --fixed-fps 60

const LevelBuilder = preload("res://game/level_builder.gd")
const Player = preload("res://game/player.gd")
const HeroAnimations = preload("res://game/animation_library.gd")
const LEVEL_SCENE := preload("res://game/level.tscn")
const PLAYER_SCENE := preload("res://game/player.tscn")
const FRAMES := 80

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
	var animations := HeroAnimations.new()
	if animations.load_manifest():
		check_animation_bounds(animations)
	else:
		check(false, "Animation manifest loads: " + animations.error_message)
	for path: String in paths:
		for explore: bool in [false, true]:
			await check_level(path, explore)
	print("LEVEL_EDGE_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check_animation_bounds(animations: RefCounted) -> void:
	var max_extent := 0.0
	var player_scene := PLAYER_SCENE.instantiate()
	var sprite: AnimatedSprite2D = player_scene.get_node("Sprite")
	var sprite_scale := absf(sprite.scale.x)
	for frames: SpriteFrames in animations.variants.values():
		for animation: StringName in frames.get_animation_names():
			for frame: int in range(frames.get_frame_count(animation)):
				var image := frames.get_frame_texture(animation, frame).get_image()
				var bounds := image.get_used_rect()
				var origin_x := float(image.get_width()) / 2.0 if sprite.centered else 0.0
				var left := (float(bounds.position.x) - origin_x + sprite.offset.x) * sprite_scale
				var right := (float(bounds.end.x) - origin_x + sprite.offset.x) * sprite_scale
				max_extent = maxf(max_extent, maxf(absf(left), absf(right)))
	check(
		Player.EDGE_INSET >= maxf(max_extent, Player.BODY_SIZE.x / 2.0),
		"The map inset contains the body and every supported animation frame (%.1f px)." % max_extent,
	)
	player_scene.free()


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
		if feet != null:
			for variant: String in ["run", "jump", "slide"]:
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
					screen.player.input_override = input
					await physics_frame
					var x: float = screen.player.position.x
					inside = inside and x >= Player.EDGE_INSET - 0.01 and x <= width - Player.EDGE_INSET + 0.01
					wall_contact = wall_contact or screen.player.is_on_wall()
				var where := "%s %s end, %s" % [label, "left" if end < 0 else "right", variant]
				check(inside, where + ": the rendered hero stays on the map.")
				check(screen.respawns == start_respawns and screen.health.hits_taken == start_hits, where + ": no respawn or damage.")
				check(not wall_contact, where + ": the end is not a wall.")
		await check_climb_at_edge(screen, end, width, label)
	screen.queue_free()
	await process_frame


func check_climb_at_edge(screen: Node, end: int, width: float, label: String) -> void:
	var edge_x := Player.EDGE_INSET if end < 0 else width - Player.EDGE_INSET
	var column := floori(edge_x / LevelBuilder.TILE)
	var feet: Variant = ground_feet(screen.level, column)
	var where := "%s %s end, climb" % [label, "left" if end < 0 else "right"]
	if feet == null:
		check(false, where + ": boundary has a ground foothold.")
		return
	var start := Vector2(edge_x, feet.y)
	var ladder_row := floori((start.y - 1.0) / LevelBuilder.TILE)
	for row: int in range(ladder_row - 20, ladder_row + 1):
		screen.level["ladders"].append(Vector2i(column, row))
	screen.player.respawn(start)
	screen.player.use_override = true
	var start_hits: int = screen.health.hits_taken
	var start_respawns: int = screen.respawns
	var inside := true
	var held_at_edge := true
	var wall_contact := false
	var climbed := false
	for frame: int in range(FRAMES):
		screen.player.input_override = {"direction": float(end), "vertical": -1.0}
		await physics_frame
		var x: float = screen.player.position.x
		inside = inside and x >= Player.EDGE_INSET - 0.01 and x <= width - Player.EDGE_INSET + 0.01
		held_at_edge = held_at_edge and is_equal_approx(x, edge_x)
		wall_contact = wall_contact or screen.player.is_on_wall()
		climbed = climbed or screen.player.motor.climbing
	check(climbed, where + ": the player enters the climbing state.")
	check(inside and held_at_edge, where + ": climbing holds the full hero at the map edge.")
	check(screen.respawns == start_respawns and screen.health.hits_taken == start_hits, where + ": no respawn or damage.")
	check(not wall_contact, where + ": the end is not a wall.")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
		print("FAIL: ", message)
