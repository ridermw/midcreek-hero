extends Node2D

# Room lighting for a level whose header has a "lighting" setting. The room
# starts dim, with fires throwing warm light and red alarm beams sweeping from
# the ceiling. Each finished job brings back part of the room's lights, the
# alarms stop once every fire is out, and a finished room is bright with a
# green exit. The dim layer sits behind the hero, pickups, hazards and lights,
# so they stay readable however dark it gets. Nothing here flashes: beams
# sweep, glows flicker a few percent, and reduced motion holds everything
# steady and fades slowly.

const TILE := 32.0
const DIM_COLOR := Color(0.02, 0.04, 0.13)
const DIM_ALPHA := 0.34
const FIRE_COLOR := Color(1.0, 0.52, 0.18)
const ALARM_COLOR := Color(1.0, 0.16, 0.12)
const LAMP_COLOR := Color(1.0, 0.93, 0.74)
const EXIT_WAITING := Color(1.0, 0.9, 0.6)
const EXIT_OPEN := Color(0.3, 1.0, 0.5)
const SHADOW_ALPHA := 0.32
const RECOVERY_SPEED := 0.5
const RECOVERY_SPEED_REDUCED := 0.2
const ALARM_FADE := 0.8
const ALARM_FADE_REDUCED := 0.3
const SWEEP_PERIOD := 4.0
const SWEEP_SWING := 1.1
const BEAM_LENGTH := 240.0
const BEAM_SPREAD := 0.17
const BEAM_ALPHA := 0.3
const STEADY_BEAM_ALPHA := 0.22
const FIRE_FLICKER := 0.08
const FIRE_NEAR := 200.0
const MARGIN := 24.0
const REACH := 260.0
const GLOW_SIZE := 64

var level: Node2D
var reduced_motion := false
var clock := 0.0
var recovery := 0.0
var alarm := 1.0
var lamps: Array[Vector2] = []
var view_override := Rect2()
var glow_layer: Node2D
var _snapped := false
var _glow: Texture2D
var _shade: Texture2D
var _fires: Array = []
var _exit: Node2D
var _door_open := false
var _shaded: Array[Dictionary] = []
var _applied_dim := -1.0


# How much of the room's light is back: the share of required jobs that are finished.
static func recovery_target(done: int, total: int) -> float:
	return clampf(float(done) / float(total), 0.0, 1.0) if total > 0 else 1.0


static func dim_alpha(recovered: float) -> float:
	return DIM_ALPHA * (1.0 - clampf(recovered, 0.0, 1.0))


# What the dim room multiplies the background by: the same as laying a dim color over it, without a second full screen draw.
static func shade_tint(dim: float) -> Color:
	return Color(1.0 - dim * (1.0 - DIM_COLOR.r), 1.0 - dim * (1.0 - DIM_COLOR.g), 1.0 - dim * (1.0 - DIM_COLOR.b))


# Backdrop and floor pieces that get darker with the room. Hero, pickups, hazards and lights are not among them.
func shade(nodes: Array) -> void:
	_shaded.clear()
	for node: CanvasItem in nodes:
		_shaded.append({"node": node, "base": node.modulate})
	_applied_dim = -1.0
	_apply_shade()


func _apply_shade() -> void:
	var dim := dim_alpha(recovery)
	if is_equal_approx(dim, _applied_dim):
		return
	_applied_dim = dim
	for entry: Dictionary in _shaded:
		entry["node"].modulate = entry["base"] * shade_tint(dim)


# Lamps that give room light again. A started recovery always lights at least one.
static func lit_lamps(recovered: float, count: int) -> int:
	if recovered <= 0.0:
		return 0
	return clampi(maxi(1, roundi(recovered * count)), 0, count)


static func alarm_target(fires_burning: int) -> float:
	return 1.0 if fires_burning > 0 else 0.0


# Direction of a lamp's beam, as an angle from straight down. Reduced motion holds it still.
static func beam_angle(time: float, phase: float, reduced: bool) -> float:
	if reduced:
		return 0.0
	return sin(TAU * (time / SWEEP_PERIOD + phase)) * SWEEP_SWING


static func beam_alpha(time: float, reduced: bool) -> float:
	return STEADY_BEAM_ALPHA * (0.75 + 0.25 * sin(TAU * time / 8.0)) if reduced else BEAM_ALPHA


static func fire_scale(intensity: float, max_intensity: float) -> float:
	return clampf(intensity / max_intensity, 0.0, 1.0)


static func fire_flicker(time: float, phase: float, reduced: bool) -> float:
	if reduced:
		return 1.0
	return 1.0 + FIRE_FLICKER * (0.6 * sin(TAU * (time * 2.1 + phase)) + 0.4 * sin(TAU * (time * 3.3 + phase * 2.0)))


static func lamp_phase(index: int) -> float:
	return fposmod(index * 0.37, 1.0)


static func lamp_positions(setting: Dictionary) -> Array[Vector2]:
	var found: Array[Vector2] = []
	var y := float(setting["lamp_row"]) * TILE
	for column: Variant in setting["lamps"]:
		found.append(Vector2((float(column) + 0.5) * TILE, y))
	return found


func _ready() -> void:
	_glow = _radial(GLOW_SIZE, 1.0)
	_shade = _radial(GLOW_SIZE, 1.6)
	glow_layer = Node2D.new()
	glow_layer.name = "Glow"
	glow_layer.z_index = 1
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow_layer.material = additive
	glow_layer.draw.connect(_draw_glow)
	add_child(glow_layer)


static func _radial(size: int, sharpness: float) -> ImageTexture:
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := size / 2.0
	for y: int in range(size):
		for x: int in range(size):
			var distance := Vector2(x + 0.5 - half, y + 0.5 - half).length() / half
			var falloff := clampf(1.0 - distance, 0.0, 1.0)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, pow(falloff, 1.0 + sharpness)))
	return ImageTexture.create_from_image(image)


# Called after a respawn or restore so the room matches the restored jobs at once.
func resync(source: Node2D) -> void:
	level = source
	_measure()
	recovery = recovery_target_now()
	alarm = alarm_target(_fires.size())
	_snapped = true
	_redraw()


func recovery_target_now() -> float:
	var required := 0
	var done := 0
	for task: Dictionary in level.tasks.entries():
		if task["required"]:
			required += 1
			done += int(task["done"])
	return recovery_target(done, required)


func refresh(source: Node2D, delta: float) -> void:
	level = source
	reduced_motion = level.hud.reduced_motion
	clock += delta
	_measure()
	if not _snapped:
		resync(source)
		return
	var speed := RECOVERY_SPEED_REDUCED if reduced_motion else RECOVERY_SPEED
	recovery = move_toward(recovery, recovery_target_now(), speed * delta)
	var fade := ALARM_FADE_REDUCED if reduced_motion else ALARM_FADE
	alarm = move_toward(alarm, alarm_target(_fires.size()), fade * delta)
	_redraw()


func _redraw() -> void:
	_apply_shade()
	queue_redraw()
	if glow_layer != null:
		glow_layer.queue_redraw()


# Burning fires and the exit, found again each frame because respawns rebuild effects.
func _measure() -> void:
	_fires.clear()
	_exit = null
	if level == null or level.entities.is_empty():
		return
	for hazard: Node2D in level.entities["hazards"]:
		if "intensity" in hazard and hazard.active:
			_fires.append(hazard)
	_exit = level.entities["exit"]
	_door_open = _exit != null and _exit.open


func burning() -> int:
	return _fires.size()


func lit_count() -> int:
	return lit_lamps(recovery, lamps.size())


func _view() -> Rect2:
	if view_override.has_area():
		return view_override
	return (get_canvas_transform().affine_inverse() * get_viewport_rect()).grow(MARGIN)


# Shadows and lamp housings, drawn behind everything the player must read.
func _draw() -> void:
	if level == null:
		return
	var view := _view()
	for lamp: Vector2 in lamps:
		if view.has_point(lamp):
			draw_rect(Rect2(lamp + Vector2(-7, -5), Vector2(14, 5)), Color(0.12, 0.13, 0.16))
			draw_rect(Rect2(lamp + Vector2(-5, 0), Vector2(10, 2)), Color(0.3, 0.32, 0.36))
	_draw_shadow(level.player.position, 38.0)
	for station in level.entities["work"]:
		for site: Vector2 in station.sites:
			if view.has_point(site):
				_draw_shadow(site, 44.0)
	for rack in level.entities["racks"]:
		if view.has_point(rack.position):
			_draw_shadow(rack.position, 40.0)
	if _exit != null and view.has_point(_exit.position):
		_draw_shadow(_exit.position, 56.0)


func _draw_shadow(feet: Vector2, width: float) -> void:
	var size := Vector2(width, width * 0.28)
	draw_texture_rect(_shade, Rect2(feet + Vector2(-size.x / 2.0, -size.y * 0.5), size), false, Color(0, 0, 0, SHADOW_ALPHA))


# The light layer: added on top, so fire, lamps and beams brighten the hero and room.
func _draw_glow() -> void:
	if level == null:
		return
	var view := _view().grow(REACH)
	var hero: Vector2 = level.player.position + Vector2(0, -28)
	for fire: Node2D in _fires:
		_draw_fire(fire, view, hero)
	for i: int in range(lamps.size()):
		var lamp := lamps[i]
		if not view.has_point(lamp):
			continue
		if alarm > 0.0:
			_draw_alarm(lamp, i)
		if i < lit_count():
			_glow_at(lamp + Vector2(0, 6), 16.0, LAMP_COLOR, 0.9)
			_glow_at(lamp + Vector2(0, 60), 110.0, LAMP_COLOR, 0.2 * minf(recovery * 2.0, 1.0) + 0.04)
	if _exit != null and view.has_point(_exit.position):
		_draw_exit_glow(_exit)


func _draw_fire(fire: Node2D, view: Rect2, hero: Vector2) -> void:
	var scale := fire_scale(fire.intensity, 3.0)
	var flicker := fire_flicker(clock, lamp_phase(int(fire.position.x)), reduced_motion)
	var radius := (34.0 + 96.0 * scale) * flicker
	var center: Vector2 = fire.position + Vector2(0, -22.0 - 26.0 * scale)
	if not view.has_point(center):
		return
	_glow_at(center, radius * 1.4, FIRE_COLOR, 0.3 + 0.25 * scale)
	_glow_at(fire.position + Vector2(0, -4), radius * 1.2, FIRE_COLOR, 0.35 * scale + 0.08, Vector2(2.2, 0.45))
	var near := 1.0 - clampf(hero.distance_to(center) / FIRE_NEAR, 0.0, 1.0)
	if near > 0.0:
		_glow_at(hero, 46.0, FIRE_COLOR, 0.36 * near * (0.3 + 0.7 * scale))


func _draw_alarm(lamp: Vector2, index: int) -> void:
	var angle := beam_angle(clock, lamp_phase(index), reduced_motion)
	var strength := beam_alpha(clock, reduced_motion) * alarm
	var aim := Vector2(sin(angle), cos(angle))
	var left := aim.rotated(-BEAM_SPREAD)
	var right := aim.rotated(BEAM_SPREAD)
	var far := Color(ALARM_COLOR.r, ALARM_COLOR.g, ALARM_COLOR.b, 0.0)
	var near := Color(ALARM_COLOR.r, ALARM_COLOR.g, ALARM_COLOR.b, strength)
	glow_layer.draw_polygon(
		PackedVector2Array([lamp + Vector2(0, 4), lamp + left * BEAM_LENGTH, lamp + right * BEAM_LENGTH]),
		PackedColorArray([near, far, far]),
	)
	_glow_at(lamp + Vector2(0, 5), 20.0, ALARM_COLOR, 0.8 * alarm)


func _draw_exit_glow(door: Node2D) -> void:
	var sign_at := door.position + Vector2(0, -86)
	if _door_open:
		_glow_at(sign_at, 70.0, EXIT_OPEN, 0.5)
		_glow_at(door.position + Vector2(0, -42), 100.0, EXIT_OPEN, 0.22, Vector2(0.7, 1.2))
	else:
		_glow_at(sign_at, 56.0, EXIT_WAITING, 0.4)


func _glow_at(center: Vector2, diameter: float, color: Color, alpha: float, stretch := Vector2.ONE) -> void:
	var size := Vector2(diameter, diameter) * stretch
	glow_layer.draw_texture_rect(_glow, Rect2(center - size / 2.0, size), false, Color(color.r, color.g, color.b, alpha))
