extends Node2D

var mobile_input: RefCounted
var explore := false
var training := false

signal finished(result: Dictionary)
signal sound(sound_name: String)
signal exit_done

const REPAIR_TICK_SECONDS := 0.4
const MINI_GAME_PROTECT_SECONDS := 0.5
const FATAL_REACTION_SECONDS := 0.5
const PART_LABELS := {"psu": "PSU", "dimm": "DIMM"}
const DARK_COLOR := Color(0.3, 0.32, 0.4)
const FLICKER_COLOR := Color(0.12, 0.12, 0.18)
const FLICKER_SECONDS := 1.2
const ControlPrompt = preload("res://game/control_prompt.gd")
const WorkInventory = preload("res://game/tasks/work_inventory.gd")
const WorkSchema = preload("res://game/tasks/work_schema.gd")

const Rack = preload("res://game/entities/rack.gd")
const BalanceLoad = preload("res://game/mini_games/balance_load.gd")
const Lift = preload("res://game/entities/lift.gd")
const CleanTip = preload("res://game/mini_games/clean_tip.gd")
const FindBreak = preload("res://game/mini_games/find_break.gd")
const FindRedLights = preload("res://game/mini_games/find_red_lights.gd")
const HoldPressure = preload("res://game/mini_games/hold_pressure.gd")
const LockDown = preload("res://game/mini_games/lock_down.gd")
const MatchSignal = preload("res://game/mini_games/match_signal.gd")
const ReelIn = preload("res://game/mini_games/reel_in.gd")
const SweepFlames = preload("res://game/mini_games/sweep_flames.gd")
const MiniGamePanel = preload("res://game/mini_game_panel.gd")
const Health = preload("res://game/health.gd")
const SlaTimer = preload("res://game/sla_timer.gd")
const TaskSystem = preload("res://game/task_system.gd")
const CheckpointManager = preload("res://game/checkpoint_manager.gd")
const LevelParser = preload("res://game/level_parser.gd")
const LevelValidator = preload("res://game/level_validator.gd")
const LevelBuilder = preload("res://game/level_builder.gd")
const InputSetup = preload("res://game/input_setup.gd")
const Score = preload("res://game/score.gd")
const Player = preload("res://game/player.gd")
const Hud = preload("res://game/hud.gd")
const Halo = preload("res://game/halo.gd")
const EquipmentLights = preload("res://game/equipment_lights.gd")
const RoomLighting = preload("res://game/room_lighting.gd")
const CablePort = preload("res://game/entities/cable_port.gd")
const Feel = preload("res://game/feel.gd")
const SparkArc = preload("res://game/hazards/spark_arc.gd")
const SpriteLibrary = preload("res://game/sprite_library.gd")
const HeroAnimations = preload("res://game/animation_library.gd")
const BackgroundSet = preload("res://game/background_set.gd")
const CameraRig = preload("res://game/camera_rig.gd")
const Dust = preload("res://game/dust.gd")
const ScreenWipe = preload("res://game/screen_wipe.gd")
const EXIT_HOLD_SECONDS := 0.25
const STAR_SECONDS := 0.12
# B keeps its target until another one is this much closer, so two things at the same distance do not flicker.
const FOCUS_STICKY := 8.0

@export_file("*.level") var level_path: String = "res://levels/00-graybox.level"
@export_enum("man", "woman") var character: String = "man"

var health := Health.new()
var timer := SlaTimer.new()
var tasks := TaskSystem.new()
var checkpoints := CheckpointManager.new()
var art := SpriteLibrary.new()
var animations := HeroAnimations.new()
var level: Dictionary = {}
var entities: Dictionary = {}
var error_message: String = ""
var completed: bool = false
var respawns: int = 0
var use_action_override: bool = false
var action_override: Dictionary = {}
var _respawn_pending: bool = false
var _fatal_remaining := 0.0
var _repair_tick: float = 0.0
var carried_part: String = ""
var work_inventory := WorkInventory.new()
var _held_id := ""
var _held_kind := ""
var _held_from := Vector2.ZERO
var _held_to := Vector2.ZERO
var _switch_error_remaining: float = 0.0
var _focus: Node2D = null
var _work_pick := {}
var _work_key := ""
var _repair_armed := true
var _previous_actions: Dictionary = {}
var _pressed_actions: Dictionary = {}
var _released_actions: Dictionary = {}
var mini_game: RefCounted = null
var mini_game_rack: Rack = null
var mini_game_station: Node2D = null
var mini_game_site := -1
var mini_game_port: CablePort = null
var mini_panel: Node2D
var avoid_rects_provider: Callable
var darkness: CanvasModulate
var hit_stop_remaining: float = 0.0
var pending_presses: Dictionary = {}
var _replayed_presses: Dictionary = {}
var shake_remaining: float = 0.0
var _shake_rng := RandomNumberGenerator.new()
var _flicker_times: Array = []
var _flicker_rng := RandomNumberGenerator.new()
var _clock: float = 0.0
var halo: Halo
var lights: EquipmentLights
var room_lighting: RoomLighting
var camera_rig := CameraRig.new()
var wipe: ScreenWipe
var completion_star_layer: CanvasLayer
var exit_active: bool = false
var _exit_clock: float = 0.0
var _exit_stars: int = 0
var _exit_closing: bool = false

@onready var solids: Node2D = $World/Solids
@onready var entity_root: Node2D = $World/Entities
@onready var player: Player = $Player
@onready var camera: Camera2D = $Camera
@onready var hud: Hud = $HUD


func _ready() -> void:
	player.mobile_input = mobile_input
	player.effect.connect(_on_player_effect)
	wipe = ScreenWipe.new()
	wipe.name = "Wipe"
	wipe.center_provider = _hero_screen_position
	wipe.closed.connect(_on_wipe_closed)
	add_child(wipe)
	completion_star_layer = CanvasLayer.new()
	completion_star_layer.layer = hud.layer + 1
	add_child(completion_star_layer)
	hud.star_row.reparent(completion_star_layer)
	InputSetup.install()
	if not load_level(level_path):
		hud.show_message(error_message)
		player.set_physics_process(false)
		set_physics_process(false)
		return
	mini_panel = MiniGamePanel.new()
	mini_panel.name = "MiniGamePanel"
	mini_panel.visible = false
	# The HUD is hidden on a phone, so the panel keeps a layer of its own.
	var panel_layer := CanvasLayer.new()
	panel_layer.layer = hud.layer
	add_child(panel_layer)
	panel_layer.add_child(mini_panel)
	_apply_reduced_motion()
	wipe.open(ScreenWipe.START_SECONDS)


func load_level(path: String) -> bool:
	if not FileAccess.file_exists(path):
		error_message = "Level file not found: " + path
		return false
	var parser := LevelParser.new()
	level = parser.parse(FileAccess.get_file_as_string(path), path)
	if level.is_empty():
		error_message = parser.error_message
		return false
	var problems := LevelValidator.new().validate(level)
	if not problems.is_empty():
		error_message = "%s: %s" % [path, "\n".join(PackedStringArray(problems))]
		return false
	if not art.load_all():
		error_message = art.error_message
		return false
	if level["header"]["tasks"].any(func(task: Dictionary) -> bool: return task["type"] in WorkSchema.TYPES) or level["hazards"].any(func(hazard: Dictionary) -> bool: return hazard["kind"] == "fire"):
		if not art.load_group("work"):
			error_message = art.error_message
			return false
	if not animations.load_manifest():
		error_message = animations.error_message
		return false
	if not _build_background(String(level["header"]["background"])):
		return false
	player.character = character
	player.configure(animations)
	player.carried.art = art
	if level["header"].get("darkness", false):
		_build_darkness()
	var builder := LevelBuilder.new()
	builder.art = art
	builder.inventory = work_inventory
	builder.build_solids(level, solids)
	entities = builder.build_entities(level, entity_root)
	if entities.is_empty():
		error_message = "%s: %s" % [path, builder.error_message]
		return false
	if level["header"].has("lighting"):
		room_lighting = RoomLighting.new()
		room_lighting.name = "RoomLighting"
		room_lighting.lamps = RoomLighting.lamp_positions(level["header"]["lighting"])
		$World.add_child(room_lighting)
		$World.move_child(room_lighting, entity_root.get_index())
		room_lighting.shade($World.get_children().filter(func(node: Node) -> bool: return node is Parallax2D) + [solids])
	halo = Halo.new()
	$World.add_child(halo)
	$World.move_child(halo, entity_root.get_index())
	lights = EquipmentLights.new()
	$World.add_child(lights)
	$World.move_child(lights, entity_root.get_index() + 1)
	for hazard in entities["hazards"]:
		if hazard is SparkArc:
			hazard.sparked.connect(sound.emit.bind("spark"))
	for task: Dictionary in level["header"]["tasks"]:
		tasks.add_task(task["id"], task["type"], task["required"], task.get("label", ""))
	health.died.connect(_request_respawn)
	timer.expired.connect(_request_respawn)
	timer.warning.connect(sound.emit.bind("timer_warning"))
	player.sound.connect(sound.emit)
	player.x_limits = Vector2(0.0, float(level["width"] * LevelBuilder.TILE))
	player.respawn(LevelBuilder.cell_to_world(level["player_start"]))
	training = bool(level["header"].get("training", false)) and not explore
	if explore:
		entities["exit"].set_open(true)
	elif not training:
		timer.start(float(level["header"]["sla_seconds"]))
	checkpoints.begin(player.position, timer, tasks, capture_state())
	hud.art = art
	hud.visual_cues = bool(level["header"].get("visual_cues", false))
	for segment: TextureRect in hud.segments:
		segment.texture = art.texture("ui", "health-full")
		segment.custom_minimum_size = segment.texture.get_size() * 3
	if explore:
		hud.show_explore()
	elif training:
		hud.bind(health, timer, tasks)
		hud.show_training()
		hud.skip_requested.connect(leave_training)
	else:
		hud.bind(health, timer, tasks)
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = level["width"] * LevelBuilder.TILE
	camera.limit_bottom = level["height"] * LevelBuilder.TILE
	camera.position = camera_rig.snap(player.position)
	return true


func flicker_schedule(count: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(level["header"]["name"]))
	var times: Array = []
	var at := 0.0
	for i: int in range(count):
		at += rng.randf_range(6.0, 9.0)
		times.append(at)
	return times


func _build_darkness() -> void:
	darkness = CanvasModulate.new()
	darkness.name = "Darkness"
	darkness.color = DARK_COLOR
	add_child(darkness)
	var light := PointLight2D.new()
	light.name = "Flashlight"
	var gradient := GradientTexture2D.new()
	gradient.width = 320
	gradient.height = 320
	gradient.fill = GradientTexture2D.FILL_RADIAL
	gradient.fill_from = Vector2(0.5, 0.5)
	gradient.fill_to = Vector2(1.0, 0.5)
	var colors := Gradient.new()
	colors.set_color(0, Color(1, 1, 1, 1))
	colors.set_color(1, Color(1, 1, 1, 0))
	gradient.gradient = colors
	light.texture = gradient
	light.energy = 1.1
	light.position = Vector2(0, -40)
	player.add_child(light)
	_flicker_times.clear()


func flicker_active_at(time: float) -> bool:
	if _flicker_times.is_empty() or (_flicker_times.size() == 2 and time < _flicker_times[0]):
		# Earlier queries replay the seed rather than retaining the full history.
		_flicker_rng.seed = hash(String(level["header"]["name"]))
		_flicker_times = [_flicker_rng.randf_range(6.0, 9.0)]
	while _flicker_times.back() <= time:
		var next: float = _flicker_times.back() + _flicker_rng.randf_range(6.0, 9.0)
		if _flicker_times.size() == 2:
			_flicker_times.pop_front()
		_flicker_times.append(next)
	var start: float = _flicker_times[0]
	return time >= start and time < start + FLICKER_SECONDS


func _update_darkness(delta: float) -> void:
	if darkness == null:
		return
	_clock += delta
	darkness.color = FLICKER_COLOR if flicker_active_at(_clock) else DARK_COLOR


func _update_shake(delta: float) -> void:
	if hud.reduced_motion:
		shake_remaining = 0.0
		camera.offset = Vector2.ZERO
		return
	if shake_remaining <= 0.0:
		camera.offset = Vector2.ZERO
		return
	shake_remaining = maxf(shake_remaining - delta, 0.0)
	camera.offset = Feel.shake_offset(Feel.SHAKE_SECONDS - shake_remaining, _shake_rng) if shake_remaining > 0.0 else Vector2.ZERO


func _sparks(at: Vector2) -> void:
	$World.add_child(Feel.spark_burst(at + Vector2(0, -60)))


func _build_background(background: String) -> bool:
	var definition := BackgroundSet.new()
	if not definition.load_set(background):
		error_message = definition.error_message
		return false
	var floor_y := float(level["height"] * LevelBuilder.TILE)
	if level.get("validate_background_size", false) and not definition.validate_level_height(floor_y):
		error_message = definition.error_message
		return false
	var z := -10 * (definition.layers.size() + 1)
	for layer: Dictionary in definition.layers:
		var texture: Texture2D = layer["texture"]
		var background_scale: float = layer["scale"]
		var parallax := Parallax2D.new()
		parallax.name = layer["name"]
		parallax.scroll_scale = Vector2(layer["scroll"], 1.0)
		parallax.repeat_size = Vector2(texture.get_width() * background_scale, 0)
		parallax.repeat_times = _repeat_times(parallax.repeat_size.x)
		parallax.z_index = z
		parallax.modulate = layer["tint"]
		var sprite := Sprite2D.new()
		sprite.texture = texture
		sprite.centered = false
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.scale = Vector2.ONE * background_scale
		sprite.position = Vector2(0, floor_y - texture.get_height() * background_scale)
		if layer["floor_row"] >= 0.0:
			var feet_y := floor_y - LevelBuilder.TILE
			sprite.position.y = feet_y - layer["floor_above_feet"] - layer["floor_row"] * background_scale
			sprite.set_meta("floor_y", feet_y - layer["floor_above_feet"])
		parallax.add_child(sprite)
		if layer["floor_row"] >= 0.0 and String(layer["name"]).to_lower() in ["far", "shell"] and sprite.position.y > 0.0:
			parallax.add_child(_fill_above(texture, sprite, parallax.repeat_size.x))
		$World.add_child(parallax)
		$World.move_child(parallax, 0)
		z += 10
	get_viewport().size_changed.connect(_fit_background_repeats)
	return true


# Copies are spread around the source, so a layer must repeat enough to cover
# the widest view; a wide phone shows more than a narrow texture repeats three times.
func _repeat_times(repeat_width: float) -> int:
	var view_width := get_viewport_rect().size.x / minf(camera.zoom.x, 2.0)
	return 2 * ceili(view_width / repeat_width) + 3


func _fit_background_repeats() -> void:
	for parallax in $World.get_children():
		if parallax is Parallax2D and parallax.repeat_size.x > 0.0:
			parallax.repeat_times = _repeat_times(parallax.repeat_size.x)


# Extends the far image's top edge above itself to avoid a hard color seam.
func _fill_above(texture: Texture2D, sprite: Sprite2D, width: float) -> Sprite2D:
	var image := texture.get_image()
	var edge := Image.create_empty(image.get_width(), 1, false, Image.FORMAT_RGBA8)
	for x in image.get_width():
		edge.set_pixel(x, 0, image.get_pixel(x, 0))
	var fill := Sprite2D.new()
	fill.name = "Fill"
	fill.texture = ImageTexture.create_from_image(edge)
	fill.centered = false
	fill.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	fill.position = Vector2(0, -2000)
	fill.scale = Vector2(width / image.get_width(), sprite.position.y + 2000)
	return fill


func _physics_process(delta: float) -> void:
	if mobile_input != null and (exit_active or wipe.active()) and _touch_pressed():
		skip_screen_change()
	step(delta)


func _process(delta: float) -> void:
	if halo != null:
		halo.refresh(self, delta)
	if lights != null:
		lights.refresh(self, delta)
	if room_lighting != null:
		room_lighting.refresh(self, delta)
	advance_exit(delta)


func step(delta: float) -> void:
	if completed:
		return
	if explore:
		_update_darkness(delta)
		for hazard in entities["hazards"]:
			hazard.advance(delta)
		if _out_of_bounds():
			_respawn()
		_update_traversal(player.position)
		_follow_camera(delta)
		var at_exit: bool = entities["exit"].in_range(player.position)
		hud.set_prompt(ControlPrompt.make("interact", "press", "exit", "Exit", false, "door") if at_exit else ControlPrompt.make())
		if at_exit and (_action_pressed(&"interact") or _action_pressed(&"move_up")):
			completed = true
			sound.emit("win")
			_begin_exit(0, false)
			finished.emit({})
		return
	if _fatal_remaining > 0.0:
		_fatal_remaining = maxf(0.0, _fatal_remaining - delta)
		if is_zero_approx(_fatal_remaining):
			_fatal_remaining = 0.0
			_respawn()
			hud.update_timer()
			_snap_camera()
		return
	var body := player.hit_rect()
	for hazard in entities["hazards"]:
		if "fatal" in hazard and hazard.fatal and hazard.active and hazard.hit_rect().intersects(body):
			_begin_fatal_death()
			return
	_sample_actions()
	if mini_game != null:
		_step_mini_game(delta)
		return
	_update_darkness(delta)
	_update_shake(delta)
	if hit_stop_remaining > 0.0:
		hit_stop_remaining -= delta
		for action: StringName in [&"interact", &"jump"]:
			if _action_pressed(action):
				pending_presses[action] = true
		if hit_stop_remaining <= 0.0:
			freeze_world(false)
		return
	# Presses kept during hit stop count for one step only, so a stale press cannot fire later.
	_replayed_presses = pending_presses
	pending_presses = {}
	_switch_error_remaining = maxf(0.0, _switch_error_remaining - delta)
	timer.tick(delta)
	health.tick(delta)
	for hazard in entities["hazards"]:
		hazard.advance(delta)
		if hazard.active and hazard.hit_rect().intersects(body) and health.damage():
			player.hurt()
			sound.emit("hit")
			if training:
				_request_respawn()
				continue
			hit_stop_remaining = Feel.HIT_STOP_SECONDS
			shake_remaining = Feel.SHAKE_SECONDS
			freeze_world(true)
	if _out_of_bounds():
		_request_respawn()
	if _respawn_pending:
		_respawn()
		hud.update_timer()
		_snap_camera()
		return
	for pickup in entities["coolant"]:
		var can_heal := health.segments > 0 and (training or health.segments < Health.MAX_SEGMENTS)
		if not pickup.taken and can_heal and pickup.hit_rect().intersects(body):
			pickup.take()
			health.heal()
			sound.emit("heal")
	var feet := player.position
	_update_traversal(feet)
	hud.set_jump_enabled(not player.locked)
	var focus := _pick_focus(feet, body)
	if entities["work"].is_empty():
		if not _update_switches(feet, focus) and not _update_ports(delta, feet, focus):
			_update_repair(delta, feet, focus)
		_show_switch_prompt(feet, focus)
		_update_part(focus)
	else:
		_update_work_interaction(delta, feet, focus)
	for gate in entities["gates"]:
		gate.set_open(tasks.is_done(gate.task_id))
	for rack in entities["racks"]:
		rack.set_lit(rack.kind == "fetch" and not rack.done and carried_part == rack.task_id)
	var door = entities["exit"]
	if tasks.required_done() and not door.open:
		sound.emit("door_open")
	door.set_open(tasks.required_done())
	if door.open and door.in_range(feet):
		if training:
			leave_training()
			return
		_finish()
		return
	hud.update_timer()
	_follow_camera(delta)


# The one thing B would act on: the nearest switch, cable port, rack or part in reach, or an active cable.
func _pick_focus(feet: Vector2, body: Rect2) -> Node2D:
	var best: Node2D = null
	var best_distance := INF
	var kept_distance := INF
	for port in entities["ports"]:
		if not port.done and port.state == "active":
			_focus = port
			return port
	var candidates: Array = []
	for panel in entities["switches"]:
		if not tasks.is_done(panel.task_id) and not panel.on and panel.in_range(feet):
			candidates.append(panel)
	for port in entities["ports"]:
		if not port.done and port.in_range(feet):
			candidates.append(port)
	for rack in entities["racks"]:
		if not rack.done and rack.in_range(feet):
			candidates.append(rack)
	if carried_part.is_empty() and work_inventory.carried.is_empty():
		for part in entities["parts"]:
			if not part.taken and part.hit_rect().grow(8.0).intersects(body):
				candidates.append(part)
	for candidate: Node2D in candidates:
		var distance := feet.distance_to(candidate.position)
		if candidate == _focus:
			kept_distance = distance
		if distance < best_distance:
			best = candidate
			best_distance = distance
	var legacy_score := best_distance
	if kept_distance < INF and kept_distance <= best_distance + FOCUS_STICKY:
		best = _focus
		legacy_score = kept_distance - FOCUS_STICKY
	_work_pick = _best_work(feet)
	if _work_pick["distance"] < INF and _work_pick["distance"] - (FOCUS_STICKY if _work_pick["kept"] else 0.0) < legacy_score:
		best = null
	_work_key = _work_pick["key"] if best == null and _work_pick["distance"] < INF else ""
	_focus = best
	return best


# The nearest work site or resource, which keeps its place against a rival that is only slightly nearer.
func _best_work(feet: Vector2) -> Dictionary:
	var result := {"station": null, "site": -1, "source": null, "distance": INF, "key": "", "kept": false}
	var best_score := INF
	for station in entities["work"]:
		if station.order.done:
			continue
		var site: int = station.site_in_range(feet)
		if site < 0:
			continue
		var distance := feet.distance_to(station.sites[site])
		var key := "s%d:%d" % [station.get_instance_id(), site]
		var score := distance - (FOCUS_STICKY if key == _work_key else 0.0)
		if score < best_score:
			best_score = score
			result = {"station": station, "site": site, "source": null, "distance": distance, "key": key, "kept": key == _work_key}
	for source in entities["work_resources"]:
		if not (source.available() and source.in_range(feet)):
			continue
		var distance := feet.distance_to(source.position)
		var key := "r%d" % source.get_instance_id()
		var score := distance - (FOCUS_STICKY if key == _work_key else 0.0)
		if score < best_score:
			best_score = score
			result = {"station": null, "site": -1, "source": source, "distance": distance, "key": key, "kept": key == _work_key}
	return result


func _focus_is(focus: Node2D, group: String) -> bool:
	return focus != null and entities[group].has(focus)


func _update_part(focus: Node2D) -> void:
	if not _focus_is(focus, "parts"):
		return
	hud.set_prompt(ControlPrompt.make("interact", "press", "pick up the %s" % PART_LABELS.get(focus.kind, "part"), "", false, "hand"))
	if _action_pressed(&"interact"):
		focus.take()
		carried_part = focus.task_id
		_held_from = focus.position + Vector2(0, -14)
		_sync_held()
		sound.emit("pickup")
		hud.set_prompt(ControlPrompt.make())


func _update_traversal(feet: Vector2) -> void:
	for i: int in range(entities["checkpoints"].size()):
		var node = entities["checkpoints"][i]
		var entered_training_station: bool = training and absf(feet.x - node.position.x) <= 16.0
		if (node.in_range(feet) or entered_training_station) and checkpoints.activate(i, node.position, timer, tasks, capture_state()):
			node.set_reached()
			sound.emit("checkpoint")
	var cell := Vector2i(floori(feet.x / LevelBuilder.TILE), floori((feet.y - 1.0) / LevelBuilder.TILE))
	player.on_ladder = cell in level["ladders"]


func _out_of_bounds() -> bool:
	var width := float(level["width"] * LevelBuilder.TILE)
	var height := float(level["height"] * LevelBuilder.TILE)
	var feet := player.position
	return feet.y > height + 64.0 or feet.x < -64.0 or feet.x > width + 64.0


func capture_state() -> Dictionary:
	var state := {"carried_part": carried_part, "work_inventory": work_inventory.capture_state()}
	for group: String in ["racks", "parts", "ports", "switches", "coolant", "work", "work_resources", "liquids"]:
		var states: Array = []
		for node in entities[group]:
			states.append(node.capture_state())
		state[group] = states
	return state


func restore_state(state: Dictionary) -> void:
	if state.is_empty():
		return
	carried_part = String(state["carried_part"])
	work_inventory.restore_state(state["work_inventory"])
	_close_mini_game(false)
	_switch_error_remaining = 0.0
	hud.set_prompt(ControlPrompt.make())
	for group: String in ["racks", "parts", "ports", "switches", "coolant", "work", "work_resources", "liquids"]:
		for i: int in range(entities[group].size()):
			entities[group][i].restore_state(state[group][i])
	for station in entities["work"]:
		station.apply_effects()
	_refresh_work_sources(false)
	if lights != null:
		lights.resync(self)
	if room_lighting != null:
		room_lighting.resync(self)


func _refresh_work_sources(animate := true) -> void:
	for source in entities["work_resources"]:
		source.queue_redraw()
	_sync_held(animate)


func _held_now() -> Array[String]:
	if not work_inventory.carried.is_empty():
		return [work_inventory.carried, work_inventory.items[work_inventory.carried], "Carrying %s (%s)" % [work_inventory.items[work_inventory.carried], work_inventory.carried]]
	for part in entities["parts"]:
		if part.task_id == carried_part and not carried_part.is_empty():
			return ["part:" + carried_part, part.kind, "Carrying " + PART_LABELS[part.kind]]
	return ["", "", ""]


# Keeps the hands, the screen reader text and the carried state in step; animates only real changes.
func _sync_held(animate := true) -> void:
	var now := _held_now()
	hud.set_carry(now[2])
	if now[0] == _held_id:
		if animate:
			return
	var previous_id := _held_id
	var previous_kind := _held_kind
	_held_id = now[0]
	_held_kind = now[1]
	var origin := Vector2.ZERO
	if animate:
		origin = _held_from
	if not previous_id.is_empty() and animate:
		var destination := _held_to
		if not _held_id.is_empty():
			destination = _source_position(previous_id, destination)
		player.carried.release(previous_kind, destination)
	if _held_id.is_empty():
		player.carried.clear()
	elif animate:
		player.carried.hold(_held_kind, origin)
	else:
		player.carried.hold(_held_kind)
	_held_from = player.position
	_held_to = player.position


func _source_position(item_id: String, fallback: Vector2) -> Vector2:
	for source in entities["work_resources"]:
		if source.order.resource_id(source.index) == item_id:
			return source.position + Vector2(0, -16)
	return fallback


func _update_work_interaction(delta: float, feet: Vector2, focus: Node2D) -> void:
	for station in entities["work"]:
		station.queue_redraw()
		station.follow(feet, player.motor.facing, delta)
	# Legacy targets keep their priority, but a selected target never falls through.
	if _focus_is(focus, "switches"):
		_cancel_work()
		_update_switches(feet, focus)
		_show_switch_prompt(feet, focus)
		return
	if _focus_is(focus, "ports"):
		_cancel_work()
		_update_ports(delta, feet, focus)
		return
	if _focus_is(focus, "racks"):
		_cancel_work()
		_update_repair(delta, feet, focus)
		return
	if _focus_is(focus, "parts"):
		_cancel_work()
		_update_part(focus)
		return
	var target = _work_pick.get("station")
	var site: int = _work_pick.get("site", -1)
	var source_target = _work_pick.get("source")
	player.locked = false
	player.action = &""
	for rack in entities["racks"]:
		rack.cancel()
	for station in entities["work"]:
		if station != target or source_target != null:
			station.order.cancel()
	if source_target != null:
		if not carried_part.is_empty():
			hud.set_prompt(ControlPrompt.make("", "", "", "Deliver the carried part first"))
			return
		var kind: String = source_target.order.definition["resources"][source_target.index]["kind"]
		var verb := "Refill extinguisher" if source_target.is_refill() else "Collect " + kind
		if not work_inventory.carried.is_empty() and not source_target.is_refill():
			verb = "Return carried item and collect " + kind
		hud.set_prompt(ControlPrompt.make("repair", "press", verb, "", false, "hand"))
		if _action_pressed(&"interact"):
			source_target.order.collect(source_target.index)
			_held_from = source_target.position + Vector2(0, -16)
			_refresh_work_sources()
			sound.emit("pickup")
		return
	if target == null:
		hud.set_prompt(_level_prompt(feet))
		return
	_held_to = target.sites[site] + Vector2(0, -24)
	var kind: String = target.order.game_kind(site)
	if not kind.is_empty():
		hud.set_prompt(target.order.prompt(site))
		if (player.is_on_floor() or is_zero_approx(player.velocity.y)) and _action_pressed(&"interact"):
			_open_station_game(target, site, kind)
		return
	var site_game: String = target.order.site_game(site)
	if not site_game.is_empty():
		hud.set_prompt(target.order.prompt(site))
		if (player.is_on_floor() or is_zero_approx(player.velocity.y)) and _action_pressed(&"interact"):
			_open_site_game(target, site, site_game)
		return
	var result: Dictionary = target.order.step(site, _action_held(&"interact"), _action_pressed(&"interact"), _action_held(&"interact"), _action_pressed(&"interact"), delta)
	player.locked = result["locked"]
	player.action = result["action"]
	hud.set_prompt(result["prompt"])
	target.apply_effects()
	_refresh_work_sources()
	if result["completed"] and tasks.complete(target.order.definition["id"]):
		sound.emit("repair_done")


func _cancel_work() -> void:
	for station in entities["work"]:
		station.order.cancel()


func _action_held(action: StringName) -> bool:
	if use_action_override:
		return bool(action_override.get(action, false))
	return Input.is_action_pressed(action) or (mobile_input != null and mobile_input.held(action))


func _sample_actions() -> void:
	for action: StringName in [&"interact", &"jump"]:
		var held := _action_held(action)
		_pressed_actions[action] = held and not _previous_actions.get(action, false)
		_released_actions[action] = _previous_actions.get(action, false) and not held
		if not use_action_override:
			_released_actions[action] = _released_actions[action] or Input.is_action_just_released(action) or (mobile_input != null and mobile_input.released(action))
		_previous_actions[action] = held


func freeze_world(value: bool) -> void:
	player.frozen = value
	player.sprite.speed_scale = 0.0 if value else 1.0
	for lift in entities.get("lifts", []):
		lift.set_physics_process(not value)


func _action_pressed(action: StringName) -> bool:
	if _replayed_presses.has(action):
		return true
	if use_action_override:
		return _pressed_actions.get(action, false)
	return Input.is_action_just_pressed(action) or (mobile_input != null and mobile_input.pressed(action))


func _update_switches(feet: Vector2, focus: Node2D) -> bool:
	var panel = focus if _focus_is(focus, "switches") else null
	if panel == null:
		return false
	player.locked = false
	player.action = &""
	var group: Array = entities["switches"].filter(func(p) -> bool: return p.task_id == panel.task_id)
	var next := 1
	for other in group:
		if other.on:
			next = maxi(next, other.order + 1)
	if not _action_pressed(&"interact") or panel.on:
		return false
	if panel.order != next:
		for other in group:
			other.set_on(false)
		sound.emit("timer_warning")
		_switch_error_remaining = 1.0
		return true
	_switch_error_remaining = 0.0
	panel.set_on(true)
	hud.set_prompt(ControlPrompt.make())
	sound.emit("switch")
	if next == group.size():
		tasks.complete(panel.task_id)
		sound.emit("repair_done")
	return true


func _show_switch_prompt(_feet: Vector2, focus: Node2D) -> void:
	if player.locked:
		return
	if _switch_error_remaining > 0.0:
		hud.set_prompt(ControlPrompt.make("", "", "", "Wrong order. Start again at switch 1"))
		return
	if _focus_is(focus, "switches"):
		hud.set_prompt(ControlPrompt.make("interact", "press", "Throw switch %d" % focus.order, "", false, "switch"))


func _update_ports(_delta: float, _feet: Vector2, focus: Node2D) -> bool:
	var port = focus if _focus_is(focus, "ports") else null
	if port == null:
		return false
	player.locked = false
	player.action = &""
	if (player.is_on_floor() or is_zero_approx(player.velocity.y)) and _action_pressed(&"interact"):
		_open_reel_in(port)
		return true
	hud.set_prompt(ControlPrompt.make("interact", "press", "reel in the cable", "", false, "plug"))
	return true


func _part_label(rack) -> String:
	return PART_LABELS.get(rack.part_kind, "part")


func _update_repair(delta: float, feet: Vector2, focus: Node2D) -> void:
	var target = focus if _focus_is(focus, "racks") else null
	for rack in entities["racks"]:
		if rack != target:
			rack.cancel()
	if not _action_held(&"interact"):
		_repair_armed = true
	if target != null and target.kind == "diagnose_repair" and not target.done:
		player.locked = false
		player.action = &""
		if (player.is_on_floor() or is_zero_approx(player.velocity.y)) and _action_pressed(&"interact"):
			_open_mini_game(target)
			return
		hud.set_prompt(ControlPrompt.make("diagnose", "press", "check the rack"))
		return
	var blocked := ""
	if target != null and target.kind == "fetch" and carried_part != target.task_id:
		blocked = "Bring the %s to this rack" % _part_label(target)
	var holding: bool = target != null and blocked.is_empty() and _repair_armed and _action_held(&"interact")
	player.locked = holding
	player.action = &"primary" if holding else &""
	if target == null:
		hud.set_prompt(_level_prompt(feet))
	elif not blocked.is_empty():
		target.cancel()
		hud.set_prompt(ControlPrompt.make("", "", "", blocked))
	elif not holding:
		target.cancel()
		var verb := "install the %s" % _part_label(target) if target.kind == "fetch" else "repair"
		hud.set_prompt(ControlPrompt.make("repair", "hold", verb, "", false, "hand" if target.kind == "fetch" else ""))
	else:
		var verb := "install the %s" % _part_label(target) if target.kind == "fetch" else "repair"
		hud.set_prompt(ControlPrompt.make("repair", "hold", verb, "Working...", true, "hand" if target.kind == "fetch" else ""))
		_repair_tick -= delta
		if _repair_tick <= 0.0:
			_repair_tick = REPAIR_TICK_SECONDS
			sound.emit("repair_tick")
		if target.work(delta):
			if target.kind == "fetch":
				carried_part = ""
				_held_to = target.position + Vector2(0, -24)
				_sync_held()
				sound.emit("deliver")
			else:
				sound.emit("repair_done")
			_sparks(target.position)
			_complete_if_all_racks_done(target.task_id)
			hud.set_prompt(ControlPrompt.make())


func _open_mini_game(rack: Rack) -> void:
	var game := FindRedLights.new()
	game.start(rack.faults)
	mini_game_rack = rack
	rack.diagnosed = true
	rack.queue_redraw()
	_open_panel(game, rack.position + Vector2(0, -Rack.SIZE.y), Rect2(rack.position + Vector2(-Rack.SIZE.x / 2.0, -Rack.SIZE.y), Rack.SIZE))
	sound.emit("diagnose")


func _open_station_game(station: Node2D, site: int, kind: String) -> void:
	var id := String(station.order.definition["id"])
	var seed_value := ReelIn.seed_for(level_path.get_file(), id + "/" + kind)
	var game: RefCounted
	match kind:
		"lock":
			game = LockDown.new()
			game.start(seed_value)
		"pressure":
			game = HoldPressure.new()
			game.start(seed_value)
		"sweep":
			game = SweepFlames.new()
			game.start(seed_value)
		_:
			game = BalanceLoad.new()
			game.start(id.hash())
	mini_game_station = station
	mini_game_site = site
	_open_panel(game, station.sites[site] + Vector2(0, -48))
	sound.emit("diagnose")


func _open_site_game(station: Node2D, site: int, kind: String) -> void:
	var game: RefCounted = {"clean_tip": CleanTip, "find_break": FindBreak, "match_signal": MatchSignal}[kind].new()
	game.start(ReelIn.seed_for(level_path.get_file(), "%s/%d" % [station.order.definition["id"], site]))
	mini_game_station = station
	mini_game_site = site
	_open_panel(game, station.sites[site] + Vector2(0, -48))
	sound.emit("diagnose")


func _open_reel_in(port: CablePort) -> void:
	var game := ReelIn.new()
	game.start(level_path.get_file().substr(0, 2), ReelIn.seed_for(level_path.get_file(), port.task_id))
	mini_game_port = port
	port.set_reeling(game.plug)
	_open_panel(game, port.position + Vector2(0, -72))
	sound.emit("repair_tick")


func _open_panel(game: RefCounted, at: Vector2, machine := Rect2()) -> void:
	mini_game = game
	player.velocity = Vector2.ZERO
	player.locked = true
	player.action = &""
	freeze_world(true)
	pending_presses.clear()
	_replayed_presses.clear()
	health.protect(MINI_GAME_PROTECT_SECONDS)
	hud.set_prompt(ControlPrompt.make())
	var to_screen := get_viewport().get_canvas_transform()
	mini_panel.anchor = to_screen * at
	mini_panel.target = to_screen * machine if machine.has_area() else Rect2()
	var keep_clear: Array[Rect2] = []
	for lift in entities.get("lifts", []):
		keep_clear.append(to_screen * Rect2(lift.position + Vector2(-Lift.SIZE.x / 2.0, 0.0), Lift.SIZE))
	mini_panel.set_keep_clear(keep_clear)
	var avoid: Array[Rect2] = []
	if avoid_rects_provider.is_valid():
		for rect: Rect2 in avoid_rects_provider.call():
			if rect.has_area():
				avoid.append(rect)
	mini_panel.set_avoid(avoid)
	mini_panel.open(mini_game)
	_refresh_panel_buttons()


func _refresh_panel_buttons() -> void:
	var model: Dictionary = mini_game.buttons()
	model["summary"] = mini_game.summary()
	hud.set_panel_buttons(model, not mini_panel.used)


func _step_mini_game(delta: float) -> void:
	if mini_game_port != null:
		_step_reel_in(delta)
		return
	var a_pressed := _action_pressed(&"jump")
	var b_pressed := _action_pressed(&"interact")
	var events: Array[String] = mini_game.step(delta, {
		"a_down": _action_held(&"jump") or _action_pressed(&"jump"),
		"b_down": _action_held(&"interact") or b_pressed,
		"a_pressed": a_pressed,
		"a_released": _released_actions.get(&"jump", false),
		"b_pressed": b_pressed,
	})
	if mini_game_rack != null:
		mini_game_rack.set_faults(mini_game.faults)
	for event: String in events:
		match event:
			"place", "flip":
				sound.emit("menu_move")
			"trip", "slip", "miss":
				sound.emit("hit")
			"bolt":
				sound.emit("repair_tick")
			"move", "tick":
				sound.emit("menu_move")
			"near":
				sound.emit("diagnose")
			"enter", "exit":
				sound.emit("menu_select")
			"repair":
				sound.emit("repair_tick")
			"fixed":
				sound.emit("repair_done")
			"bad":
				sound.emit("hit")
	if mini_game.done and mini_game_station != null and not mini_game_station.order.site_game(mini_game_site).is_empty():
		var station := mini_game_station
		var site := mini_game_site
		_close_mini_game(true)
		station.order.finish_site(site)
		station.apply_effects()
		_refresh_work_sources()
		_sparks(station.sites[site])
		if station.order.done and tasks.complete(station.order.definition["id"]):
			sound.emit("repair_done")
		return
	if mini_game.done and mini_game_station != null and not mini_game_station.order.game_kind(mini_game_site).is_empty():
		var station := mini_game_station
		var site := mini_game_site
		_close_mini_game(true)
		station.order.finish_game(site)
		station.apply_effects()
		_refresh_work_sources()
		_sparks(station.sites[site])
		if station.order.done:
			if tasks.complete(station.order.definition["id"]):
				sound.emit("repair_done")
		else:
			sound.emit("repair_done")
		return
	if mini_game.done:
		var rack := mini_game_rack
		_close_mini_game(true)
		rack.set_done(true)
		_sparks(rack.position)
		_complete_if_all_racks_done(rack.task_id)
		return
	_refresh_panel_buttons()


func _step_reel_in(delta: float) -> void:
	var events: Array[String] = mini_game.step(delta, {
		"a_down": _action_held(&"jump") or _action_pressed(&"jump"),
		"b_down": _action_held(&"interact") or _action_pressed(&"interact"),
	})
	mini_game_port.set_reeling(mini_game.plug)
	for event: String in events:
		match event:
			"reel":
				sound.emit("repair_tick")
			"snap":
				sound.emit("hit")
			"done":
				sound.emit("repair_done")
	if mini_game.done:
		var port := mini_game_port
		_close_mini_game(true)
		port.finish()
		tasks.complete(port.task_id)
		return
	_refresh_panel_buttons()


# Opening and closing never let A or B through: what is still held waits for a release.
func _close_mini_game(animate: bool) -> void:
	if mini_game == null:
		return
	if mini_game_port != null:
		mini_game_port.cancel()
	mini_game = null
	mini_game_rack = null
	mini_game_station = null
	mini_game_site = -1
	mini_game_port = null
	hud.set_panel_buttons({}, false)
	if animate:
		mini_panel.close()
	else:
		mini_panel.dismiss()
	player.locked = false
	player.mask_jump()
	_repair_armed = false
	freeze_world(false)
	health.protect(MINI_GAME_PROTECT_SECONDS)
	hud.set_prompt(ControlPrompt.make())


func _level_prompt(feet: Vector2) -> Dictionary:
	var column := int(floorf(feet.x / LevelBuilder.TILE))
	for prompt: Dictionary in level["header"].get("prompts", []):
		if absi(column - int(prompt["x"])) <= 3:
			var task_id: String = prompt.get("task", "")
			if not task_id.is_empty():
				if tasks.is_done(task_id):
					continue
				if prompt["action"] == "diagnose":
					var diagnosed := false
					for rack in entities["racks"]:
						if rack.task_id == task_id and rack.diagnosed:
							diagnosed = true
					if diagnosed:
						continue
				var switched := false
				for panel in entities["switches"]:
					if panel.task_id == task_id and panel.on:
						switched = true
				if switched:
					continue
			var hint := ControlPrompt.make(prompt["action"], prompt["intent"], prompt["text"], prompt["status"], _action_held(&"interact" if ControlPrompt.LEGACY.has(prompt["action"]) else StringName(prompt["action"])) if not prompt["action"].is_empty() else false)
			# Tutorial columns extend beyond interaction range.
			if prompt["action"] in ["repair", "diagnose"]:
				hint["approach"] = true
			return hint
	return ControlPrompt.make()


func _complete_if_all_racks_done(task_id: String) -> void:
	for rack in entities["racks"]:
		if rack.task_id == task_id and not rack.done:
			return
	tasks.complete(task_id)


func _request_respawn() -> void:
	if _fatal_remaining <= 0.0:
		_respawn_pending = true


func _begin_fatal_death() -> void:
	if player.dead:
		return
	_fatal_remaining = FATAL_REACTION_SECONDS
	_respawn_pending = false
	hit_stop_remaining = 0.0
	shake_remaining = 0.0
	camera.offset = Vector2.ZERO
	freeze_world(true)
	player.dead = true
	player.locked = true
	player.velocity = Vector2.ZERO
	player.motor.reset()
	player.hurt_remaining = FATAL_REACTION_SECONDS
	player.sprite.speed_scale = 1.0
	player.update_animation()
	player.sprite.play(&"reaction")
	player.sprite.set_frame_and_progress(0, 0.0)
	health.fatal_damage()
	sound.emit("hit")
	hud.set_prompt(ControlPrompt.make("", "", "", "Electrified liquid"))


func _respawn() -> void:
	# Respawn order:
	#   checkpoints.restore()  -> timer, completed tasks, spawn point
	#   restore_state()        -> task progress and effects (fire, liquid, power)
	#   reset_motion()         -> hazards and lifts return to authored safe states;
	#                             a hazard disabled by restored progress stays disabled
	#   player.respawn()       -> health refill, transient input cleared
	var fatal := player.dead
	_respawn_pending = false
	_close_mini_game(false)
	sound.emit("fail")
	respawns += 1
	var spawn := checkpoints.spawn_position
	if not explore:
		if training:
			timer.stop()
		else:
			spawn = checkpoints.restore(timer, tasks)
			restore_state(checkpoints.level_state)
	for node in entities["hazards"] + entities["lifts"]:
		node.reset_motion()
	player.respawn(spawn)
	if not training or health.segments == 0:
		health.refill()
	wipe.open(ScreenWipe.RESPAWN_SECONDS)
	if fatal:
		pending_presses.clear()
		_replayed_presses.clear()
		_previous_actions.clear()
		_pressed_actions.clear()
		action_override.clear()
		_repair_tick = 0.0
		if mobile_input != null:
			mobile_input.forget_presses()
		player.locked = false
		player.action = &""
		freeze_world(false)
		player.update_animation()
	if not explore:
		hud.refresh_tasks()


func _finish() -> void:
	completed = true
	hud.set_prompt(ControlPrompt.make())
	timer.stop()
	player.locked = true
	var par := float(level["header"]["par_seconds"])
	var result := {
		"elapsed": timer.elapsed,
		"sla_seconds": float(level["header"]["sla_seconds"]),
		"hits": health.hits_taken,
		"respawns": respawns,
		"stars": Score.stars(timer.elapsed, par, health.hits_taken),
		"optional_done": 0,
		"optional_total": 0,
	}
	for entry: Dictionary in tasks.entries():
		if not entry["required"]:
			result["optional_total"] += 1
			if entry["done"]:
				result["optional_done"] += 1
	sound.emit("win")
	hud.show_message("Level complete. Stars: %d" % result["stars"])
	hud.show_stars(result["stars"], true)
	_begin_exit(int(result["stars"]), true)
	finished.emit(result)


# Training gives no stars and saves nothing: finishing or skipping only leaves the level.
func leave_training() -> void:
	if completed or not training:
		return
	completed = true
	_close_mini_game(false)
	hud.set_prompt(ControlPrompt.make())
	player.locked = true
	sound.emit("win")
	_begin_exit(0, false)
	finished.emit({"training": true})


func _apply_reduced_motion() -> void:
	player.carried.reduced_motion = hud.reduced_motion
	player.reduced_motion = hud.reduced_motion
	wipe.reduced_motion = hud.reduced_motion
	if mini_panel != null:
		mini_panel.reduced_motion = hud.reduced_motion


func _hero_screen_position() -> Vector2:
	return get_viewport().get_canvas_transform() * (player.position + Vector2(0, -Player.BODY_SIZE.y / 2.0))


func _follow_camera(delta: float) -> void:
	var grounded := player.is_on_floor() or player.motor.climbing
	camera.position = camera_rig.follow(player.position, player.velocity.x, player.motor.facing, grounded, delta)


func _snap_camera() -> void:
	camera.position = camera_rig.snap(player.position)


func _on_player_effect(kind: StringName, at: Vector2, strength: float, direction: float) -> void:
	$World.add_child(Dust.make(kind, at, strength, direction))


# A short hold on the finished room, stars one at a time, then the wipe closes.
func _begin_exit(stars: int, show_stars: bool) -> void:
	exit_active = true
	_exit_clock = 0.0
	_exit_stars = stars if show_stars else 0
	_exit_closing = false


func advance_exit(delta: float) -> void:
	if not exit_active or _exit_closing:
		return
	var before := _exit_clock
	_exit_clock += delta
	for i: int in range(3):
		var at := EXIT_HOLD_SECONDS + STAR_SECONDS * float(i)
		if before < at and _exit_clock >= at:
			hud.land_star(i)
			if i < _exit_stars:
				sound.emit("pickup")
	if _exit_clock >= EXIT_HOLD_SECONDS + STAR_SECONDS * 3.0:
		_start_exit_wipe()


func skip_exit() -> void:
	if not exit_active:
		return
	hud.land_all_stars()
	if _exit_closing:
		wipe.skip()
	else:
		_exit_closing = true
		wipe.close(0.0)
		wipe.skip()


func _start_exit_wipe() -> void:
	_exit_closing = true
	wipe.close(ScreenWipe.EXIT_SECONDS)


func _on_wipe_closed() -> void:
	if exit_active:
		exit_active = false
		exit_done.emit()


func _touch_pressed() -> bool:
	for action: StringName in mobile_input.ACTIONS:
		if mobile_input.pressed(action):
			return true
	return false


# Any tap, key or button skips a wipe or the finish hold.
func skip_screen_change() -> bool:
	if exit_active:
		skip_exit()
		return true
	wipe.skip()
	return false


func _input(event: InputEvent) -> void:
	var pressed: bool = (event is InputEventKey and event.pressed and not event.echo) \
		or (event is InputEventMouseButton and event.pressed) \
		or (event is InputEventScreenTouch and event.pressed) \
		or (event is InputEventJoypadButton and event.pressed)
	if not pressed or not (exit_active or wipe.active()):
		return
	if skip_screen_change():
		get_viewport().set_input_as_handled()
