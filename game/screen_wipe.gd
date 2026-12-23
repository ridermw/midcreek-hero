extends CanvasLayer

signal closed

const CELL := 16.0
const STEPS := 10
const START_SECONDS := 0.6
const EXIT_SECONDS := 0.3
const RESPAWN_SECONDS := 0.25
const FADE_SECONDS := 0.15
const COLOR := Color(0.02, 0.03, 0.05)

var reduced_motion: bool = false
# Screen position of the hero; the wipe closes and opens around it.
var center_provider: Callable = Callable()
var cover: float = 0.0
var _duration: float = 0.0
var _elapsed: float = 0.0
var _from: float = 0.0
var _to: float = 0.0
var _running: bool = false
var _canvas: Control


func _init() -> void:
	layer = 5


func _ready() -> void:
	_canvas = Control.new()
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_wipe)
	add_child(_canvas)
	_canvas.hide()


func active() -> bool:
	return _running


func seconds_for(seconds: float) -> float:
	return minf(seconds, FADE_SECONDS) if reduced_motion else seconds


# Starts fully covered and opens around the hero.
func open(seconds: float) -> void:
	_begin(1.0, 0.0, seconds)


func close(seconds: float) -> void:
	_begin(0.0, 1.0, seconds)


func skip() -> void:
	if _running:
		_finish()


func advance(delta: float) -> void:
	if not _running:
		return
	_elapsed += delta
	if _elapsed >= _duration:
		_finish()
		return
	cover = lerpf(_from, _to, _elapsed / _duration)
	_refresh()


func _process(delta: float) -> void:
	advance(delta)


func _begin(from: float, to: float, seconds: float) -> void:
	_from = from
	_to = to
	_duration = maxf(seconds_for(seconds), 0.001)
	_elapsed = 0.0
	cover = from
	_running = true
	_refresh()


func _finish() -> void:
	_running = false
	cover = _to
	_refresh()
	if _to >= 1.0:
		closed.emit()


func _refresh() -> void:
	if _canvas == null:
		return
	_canvas.visible = cover > 0.0
	_canvas.queue_redraw()


func _draw_wipe() -> void:
	var size := _canvas.size
	if reduced_motion:
		_canvas.draw_rect(Rect2(Vector2.ZERO, size), Color(COLOR, cover))
		return
	var middle := size / 2.0
	if center_provider.is_valid():
		middle = center_provider.call()
	var far := maxf(maxf(middle.length(), (size - middle).length()), maxf(Vector2(middle.x, size.y - middle.y).length(), Vector2(size.x - middle.x, middle.y).length()))
	# Open radius moves in whole steps for a retro look.
	var radius := floorf((1.0 - cover) * STEPS) / STEPS * far
	if cover >= 1.0:
		_canvas.draw_rect(Rect2(Vector2.ZERO, size), COLOR)
		return
	var row := 0.0
	while row < size.y:
		var dy := row + CELL / 2.0 - middle.y
		if absf(dy) >= radius:
			_canvas.draw_rect(Rect2(0.0, row, size.x, CELL), COLOR)
		else:
			var dx := sqrt(radius * radius - dy * dy)
			var left := floorf((middle.x - dx) / CELL) * CELL
			var right := ceilf((middle.x + dx) / CELL) * CELL
			if left > 0.0:
				_canvas.draw_rect(Rect2(0.0, row, left, CELL), COLOR)
			if right < size.x:
				_canvas.draw_rect(Rect2(right, row, size.x - right, CELL), COLOR)
		row += CELL
