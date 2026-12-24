extends SceneTree

const Cable := preload("res://game/entities/draped_cable.gd")
const LevelParser := preload("res://game/level_parser.gd")
const LevelBuilder := preload("res://game/level_builder.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var floor_row := {}
	for x: int in range(0, 40):
		floor_row[Vector2i(x, 10)] = "floor"
	# A raised ledge: floor at row 6 up to column 9, open air beyond, floor at row 10.
	var ledge := floor_row.duplicate()
	for x: int in range(0, 10):
		ledge[Vector2i(x, 6)] = "floor"
	var a := Vector2(80, 6 * 32 - 40)
	var b := Vector2(800, 10 * 32 - 40)
	var drop := Cable.drape(a, b, ledge)
	var straight_hits := 0
	for i: int in range(0, 101):
		var point := a.lerp(b, i / 100.0)
		if Cable.blocked(ledge, Vector2i(roundi(point.x / 2.0), roundi(point.y / 2.0))):
			straight_hits += 1
	check(straight_hits > 0, "The old straight line cuts through the ledge floor.")
	check(not drop.any(func(block: Vector2i) -> bool: return Cable.blocked(ledge, block)), "The draped cable stays out of solid tiles over a ledge.")
	var ledge_x := 10 * 32 / 2
	var before := drop.filter(func(block: Vector2i) -> bool: return block.x == ledge_x - 4)
	var after := drop.filter(func(block: Vector2i) -> bool: return block.x == ledge_x + 4)
	check(before.size() > 0 and after.size() > 0 and before[0].y < 6 * 16 and after.map(func(block: Vector2i) -> int: return block.y).max() > before[0].y + 16, "The cable rides the upper floor, then hangs down past the ledge.")
	check(drop.any(func(block: Vector2i) -> bool: return block.x > ledge_x and block.x * 2 + 4 < 800 and block.y * 2 + 4 == 10 * 32), "The cable lands on the lower floor after the ledge.")
	var flat_a := Vector2(100, 10 * 32 - 40)
	var flat_b := Vector2(1000, 10 * 32 - 40)
	var slack := Cable.drape(flat_a, flat_b, {}, 1.0)
	var middle := slack[slack.size() / 2]
	check(middle.y * 2 > flat_a.y + 40, "A cable over open ground sags well below the straight line.")
	var resting := Cable.drape(flat_a, flat_b, floor_row, 1.0)
	Cable.blend_comparisons = 0
	var interpolated := Cable.blend_route(slack, resting, {}, 0.5)
	check(not interpolated.is_empty(), "Long cable interpolation produces a route.")
	check(Cable.blend_comparisons <= 24 * (slack.size() + resting.size()), "Long cable interpolation uses indexed route matching instead of quadratic scans (%d operations)." % Cable.blend_comparisons)
	var lowest := 0
	for block: Vector2i in resting:
		lowest = maxi(lowest, block.y)
		check(not Cable.blocked(floor_row, block), "Slack rests on the floor without entering it.")
	check(lowest * 2 + 4 == 10 * 32, "Slack lies on top of the floor.")
	check(Cable.drape(flat_a, flat_b, floor_row, 0.0)[100].y * 2 == roundi(flat_a.y), "A taut cable is straight before it drops.")
	check(Cable.sag_factor(0.0) == 0.0 and Cable.sag_factor(Cable.SETTLE_SECONDS) == 1.0, "The cable starts taut and ends settled.")
	var node := Cable.new()
	var taut := Cable.drape(a, b, ledge, 0.0)
	var before_searches := Cable.searches
	node.connect_points(a, b, ledge, false)
	check(node.cells == taut, "The cable starts on a collision-free taut route.")
	var frames := 0
	var moved_while_settling := false
	var previous_cells := node.cells
	var largest_jump := 0
	while not node.is_settled():
		node._process(1.0 / 60.0)
		frames += 1
		moved_while_settling = moved_while_settling or node.cells != taut
		check(not node.cells.any(func(block: Vector2i) -> bool: return Cable.blocked(ledge, block)), "The swinging cable stays out of solid tiles.")
		var disconnected := false
		for i: int in range(1, node.cells.size()):
			if absi(node.cells[i].x - node.cells[i - 1].x) + absi(node.cells[i].y - node.cells[i - 1].y) != 1:
				disconnected = true
		check(not disconnected, "The swinging cable stays connected.")
		for i: int in range(mini(previous_cells.size(), node.cells.size())):
			var jump := absi(node.cells[i].x - previous_cells[i].x) + absi(node.cells[i].y - previous_cells[i].y)
			if jump > largest_jump:
				largest_jump = jump
		previous_cells = node.cells
	check(frames > 60, "The settle runs over many frames.")
	check(moved_while_settling, "The cable moves while settling.")
	check(largest_jump <= 16, "Each cell settles without a large frame-to-frame jump.")
	check(Cable.searches - before_searches <= 2, "A connection searches for its path at most twice, not once per frame.")
	check(node.cells == drop, "The cable settles in the same place as a direct search.")
	node.free()
	var settled_node := Cable.new()
	before_searches = Cable.searches
	settled_node.connect_points(a, b, ledge, true)
	check(Cable.searches - before_searches == 1, "An already-settled cable searches only for its resting path.")
	check(settled_node.cells == drop, "An already-settled cable uses its resting route.")
	settled_node.free()
	var bridge_solids := {Vector2i(1, 1): "floor"}
	var bridge := Cable.bridge_cells(Vector2i(14, 13), Vector2i(15, 34), bridge_solids, false)
	var bridge_disconnected := bridge.is_empty()
	var previous := Vector2i(14, 13)
	for block: Vector2i in bridge:
		if absi(block.x - previous.x) + absi(block.y - previous.y) != 1:
			bridge_disconnected = true
		previous = block
	check(not bridge_disconnected and previous == Vector2i(15, 34), "The vertical-first bridge reaches its endpoint in adjacent cells.")
	var parser := LevelParser.new()
	var jobs := 0
	for path: String in DirAccess.get_files_at("res://levels"):
		if not path.ends_with(".level"):
			continue
		var level := parser.parse(FileAccess.get_file_as_string("res://levels/" + path), path)
		for task: Dictionary in level["header"]["tasks"]:
			if task["type"] != "run_cable":
				continue
			jobs += 1
			var sites: Array = task["sites"]
			for i: int in range(1, sites.size()):
				var from_site := LevelBuilder.cell_to_world(Vector2i(sites[i - 1][0], sites[i - 1][1])) + Vector2(0, -40)
				var to_site := LevelBuilder.cell_to_world(Vector2i(sites[i][0], sites[i][1])) + Vector2(0, -40)
				var run := Cable.drape(from_site, to_site, level["solids"])
				var inside := 0
				for k: int in range(1, run.size() - 1):
					if Cable.blocked(level["solids"], run[k]):
						inside += 1
				check(inside == 0, "%s %s stretch %d stays out of solid tiles." % [path, task["id"], i])
				var disconnected := false
				for k: int in range(1, run.size()):
					if absi(run[k].x - run[k - 1].x) + absi(run[k].y - run[k - 1].y) != 1:
						disconnected = true
				check(not disconnected, "%s %s stretch %d remains connected." % [path, task["id"], i])
	check(jobs == 7, "All seven cable jobs are covered.")
	print("DRAPED_CABLE_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
