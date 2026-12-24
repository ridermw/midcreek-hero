extends CanvasLayer

const Health = preload("res://game/health.gd")
const SlaTimer = preload("res://game/sla_timer.gd")
const TaskSystem = preload("res://game/task_system.gd")
const Feel = preload("res://game/feel.gd")
const ControlPrompt = preload("res://game/control_prompt.gd")
const ControlGraphic = preload("res://game/control_graphic.gd")
const ControlButtons = preload("res://game/control_buttons.gd")
const TaskMark = preload("res://game/task_mark.gd")
const WorkOrder = preload("res://game/tasks/work_order.gd")
signal skip_requested

const WARNING_COLOR := Color(1.0, 0.35, 0.3)
const VIEW_WIDTH := 960.0
const STRIP_SIZE := Vector2(340, 68)
const TASK_COLUMN_WIDTH := 278.0

var segments: Array[TextureRect] = []
var star_icons: Array[TextureRect] = []
var star_row := HBoxContainer.new()
var art: RefCounted
var timer_label := Label.new()
var warning_label := Label.new()
var health_bar := HBoxContainer.new()
var reduced_motion := false
var task_list := VBoxContainer.new()
var task_column := VBoxContainer.new()
var prompt_label := Label.new()
var prompt_graphic := ControlGraphic.new()
var hold_label := Label.new()
var prompt_row := HBoxContainer.new()
var control_buttons := ControlButtons.new()
var jump_enabled := true
# While the mini-game panel is open the big A and B buttons mirror it; empty when closed.
var panel_buttons: Dictionary = {}
var panel_glow := false
var pause_sign := Control.new()
var prompt: Dictionary = ControlPrompt.make()
var control_display := "keyboard":
	set(value):
		control_display = value
		_refresh_prompt()
var _prompt_description := ""
var message_label := Label.new()
var carry_label := Label.new()
var _accessibility_description := ""
var training := false
# Pictures explain the level, so no hint words or key labels are drawn; the same words stay in the description for screen readers.
var visual_cues := false
var skip_button: Button
var _timer: SlaTimer
var _tasks: TaskSystem


func _ready() -> void:
	var panel := ColorRect.new()
	panel.name = "Panel"
	panel.color = Color(0.04, 0.07, 0.1, 0.72)
	panel.position = Vector2(8, 8)
	panel.size = Vector2(220, 50)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	var strip := ColorRect.new()
	strip.name = "StatusStrip"
	strip.color = Color(0.04, 0.07, 0.1, 0.8)
	strip.position = Vector2((VIEW_WIDTH - STRIP_SIZE.x) / 2.0, 8)
	strip.size = STRIP_SIZE
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(strip)
	health_bar.position = strip.position + Vector2(14, 16)
	add_child(health_bar)
	for i: int in range(Health.MAX_SEGMENTS):
		var segment := _icon("health-full", 3)
		health_bar.add_child(segment)
		segments.append(segment)
	timer_label.position = strip.position + Vector2(202, 2)
	timer_label.size = Vector2(124, 40)
	timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer_label.add_theme_font_size_override("font_size", 32)
	add_child(timer_label)
	warning_label.position = strip.position + Vector2(202, 42)
	warning_label.size = Vector2(124, 22)
	warning_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	warning_label.add_theme_font_size_override("font_size", 14)
	warning_label.add_theme_color_override("font_color", WARNING_COLOR)
	warning_label.hide()
	add_child(warning_label)
	pause_sign.position = strip.position + Vector2(STRIP_SIZE.x - 38, 14)
	pause_sign.size = Vector2(20, 24)
	pause_sign.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_sign.draw.connect(_draw_pause_sign)
	pause_sign.hide()
	add_child(pause_sign)
	if OS.has_feature("web"):
		reduced_motion = bool(JavaScriptBridge.eval("window.matchMedia('(prefers-reduced-motion: reduce)').matches"))
	task_column.position = Vector2(16, 16)
	task_column.add_theme_constant_override("separation", 8)
	task_column.resized.connect(func() -> void:
		panel.size = Vector2(
			maxf(0.0 if visual_cues else 220.0, task_column.position.x + task_column.size.x),
			maxf(50.0, task_column.position.y + task_column.size.y),
		)
	)
	add_child(task_column)
	task_column.add_child(task_list)
	prompt_row.position = Vector2(16, 660)
	prompt_row.add_theme_constant_override("separation", 12)
	add_child(prompt_row)
	prompt_row.add_child(prompt_graphic)
	hold_label.text = "Hold"
	prompt_row.add_child(hold_label)
	prompt_row.add_child(prompt_label)
	prompt_label.custom_minimum_size.x = 790
	prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(control_buttons)
	star_row.position = Vector2(400, 380)
	add_child(star_row)
	_refresh_prompt()
	# The held object is shown in the hero's hands; the text is kept for screen readers only.
	carry_label.visible = false
	task_column.add_child(carry_label)
	task_column.size.x = TASK_COLUMN_WIDTH
	message_label.position = Vector2(360, 340)
	message_label.hide()
	add_child(message_label)


func show_explore() -> void:
	health_bar.hide()
	$Panel.hide()
	timer_label.position = $StatusStrip.position + Vector2(8, 2)
	timer_label.size = Vector2(STRIP_SIZE.x - 16, 40)
	timer_label.text = "Explore"
	warning_label.position = $StatusStrip.position + Vector2(8, 42)
	warning_label.size = Vector2(STRIP_SIZE.x - 16, 22)
	warning_label.remove_theme_color_override("font_color")
	warning_label.text = "No timer or damage"
	warning_label.show()


# Training has no clock and no task list; the only control added is Skip, which stays on screen.
func show_training() -> void:
	training = true
	$Panel.hide()
	task_list.hide()
	timer_label.hide()
	warning_label.hide()
	skip_button = Button.new()
	skip_button.name = "SkipTraining"
	skip_button.text = "Skip"
	skip_button.focus_mode = Control.FOCUS_NONE
	skip_button.position = Vector2(VIEW_WIDTH - 148, 8)
	skip_button.size = Vector2(140, 48)
	skip_button.pressed.connect(skip_requested.emit)
	add_child(skip_button)


func bind(health: Health, timer: SlaTimer, tasks: TaskSystem) -> void:
	_timer = timer
	_tasks = tasks
	health.changed.connect(set_health)
	tasks.task_completed.connect(func(_id: String) -> void: refresh_tasks())
	set_health(health.segments)
	refresh_tasks()
	update_timer()


func _icon(icon_name: String, scale_factor: int) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.stretch_mode = TextureRect.STRETCH_SCALE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	if art != null:
		icon.texture = art.texture("ui", icon_name)
		icon.custom_minimum_size = icon.texture.get_size() * scale_factor
	else:
		icon.custom_minimum_size = Vector2(12, 12) * scale_factor
	return icon


func set_health(value: int) -> void:
	if art == null:
		return
	for i: int in range(segments.size()):
		segments[i].texture = art.texture("ui", "health-full" if i < value else "health-empty")


func health_shown() -> int:
	var count := 0
	for segment: TextureRect in segments:
		if art != null and segment.texture == art.texture("ui", "health-full"):
			count += 1
	return count


func update_timer() -> void:
	if _timer == null or training:
		return
	timer_label.text = format_time(_timer.remaining)
	var low := _timer.remaining <= SlaTimer.WARNING_SECONDS
	var color := WARNING_COLOR if low else Color.WHITE
	color.a = 1.0 if reduced_motion else Feel.timer_pulse(_timer.remaining, Time.get_ticks_msec() / 1000.0)
	timer_label.modulate = color
	warning_label.text = "TIME LOW"
	warning_label.visible = low


static func format_time(seconds: float) -> String:
	var total := int(ceilf(seconds))
	return "%02d:%02d" % [total / 60, total % 60]


func refresh_tasks() -> void:
	for child: Node in task_list.get_children():
		task_list.remove_child(child)
		child.free()
	var order_index := 0
	for entry: Dictionary in _tasks.entries():
		var work_order := -1
		if entry["type"] in WorkOrder.UNITS:
			work_order = order_index
			order_index += 1
		var row := HBoxContainer.new()
		row.add_child(_icon("task-done" if entry["done"] else "task-open", 2))
		var label := Label.new()
		label.text = "%s%s" % [entry["label"], "" if entry["required"] else " (optional)"]
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.visible = not visual_cues
		row.set_meta("done", entry["done"])
		row.add_child(label)
		if visual_cues:
			var mark := TaskMark.new()
			mark.show_type(entry["type"], entry["required"], work_order)
			row.add_child(mark)
		task_list.add_child(row)
	# Pictures need far less room than words, so the panel shrinks to fit them.
	task_column.size.x = 0.0 if visual_cues else TASK_COLUMN_WIDTH
	_refresh_accessibility_description()


func task_lines() -> Array[String]:
	var lines: Array[String] = []
	for row: Node in task_list.get_children():
		lines.append("%s %s" % ["[x]" if row.get_meta("done") else "[ ]", (row.get_child(1) as Label).text])
	return lines


func task_icon(index: int) -> Texture2D:
	return (task_list.get_child(index).get_child(0) as TextureRect).texture


func show_stars(count: int, hidden := false) -> void:
	if star_row.get_parent() == null:
		star_row.position = Vector2(400, 380)
		add_child(star_row)
	for icon: TextureRect in star_icons:
		star_row.remove_child(icon)
		icon.free()
	star_icons.clear()
	for i: int in range(3):
		var icon := _icon("star-on" if i < count else "star-off", 3)
		star_row.add_child(icon)
		star_icons.append(icon)
		icon.modulate.a = 0.0 if hidden else 1.0


# A star drops in at double size for one beat, then settles at its normal size.
func land_star(index: int) -> void:
	if index < 0 or index >= star_icons.size():
		return
	var icon := star_icons[index]
	icon.modulate.a = 1.0
	icon.pivot_offset = icon.size / 2.0
	icon.scale = Vector2.ONE if reduced_motion else Vector2(2, 2)
	if not reduced_motion:
		get_tree().create_timer(0.06).timeout.connect(icon.set_scale.bind(Vector2.ONE), CONNECT_ONE_SHOT)


func land_all_stars() -> void:
	for icon: TextureRect in star_icons:
		icon.modulate.a = 1.0
		icon.scale = Vector2.ONE


func set_carry(text: String) -> void:
	carry_label.text = text
	_refresh_accessibility_description()


func set_prompt(value: Dictionary) -> void:
	if prompt == value:
		return
	prompt = value.duplicate()
	_refresh_prompt()


func set_jump_enabled(value: bool) -> void:
	if value == jump_enabled:
		return
	jump_enabled = value
	_refresh_prompt()


func _draw_pause_sign() -> void:
	pause_sign.draw_rect(Rect2(2, 1, 6, 22), Color.WHITE)
	pause_sign.draw_rect(Rect2(12, 1, 6, 22), Color.WHITE)


func set_panel_buttons(buttons: Dictionary, glow: bool) -> void:
	if buttons == panel_buttons and glow == panel_glow:
		return
	panel_buttons = buttons.duplicate(true)
	panel_glow = glow
	pause_sign.visible = not buttons.is_empty()
	_refresh_prompt()


func prompt_model() -> Dictionary:
	var model := ControlPrompt.render(prompt, control_display)
	model["a"] = {"icon": "jump", "enabled": jump_enabled, "label": "Jump", "ring": "", "fill": 0.0}
	model["paused"] = not panel_buttons.is_empty()
	model["glow"] = panel_glow
	model["quiet"] = visual_cues
	if visual_cues:
		model["status"] = ""
		model["graphic"] = {}
	model["reduced_motion"] = reduced_motion
	if not panel_buttons.is_empty():
		model["a"] = panel_buttons["a"]
		var b: Dictionary = panel_buttons["b"]
		model["b"] = {"icon": b["icon"], "enabled": b["enabled"], "hold": b.get("hold", false), "ring": b["ring"], "fill": b["fill"], "label": b["label"]}
		model["status"] = ""
		model["description"] = "Mini-game. " + String(panel_buttons.get("summary", ""))
	return model


func _refresh_prompt() -> void:
	var model := prompt_model()
	prompt_graphic.show_model(model)
	control_buttons.show_model(model, control_display)
	hold_label.visible = not visual_cues and not model["action"].is_empty() and model["intent"] == "hold" and model["graphic"].get("shape") != "stick"
	if model["description"] != _prompt_description:
		_prompt_description = model["description"]
		prompt_label.text = model["status"]
	_refresh_accessibility_description()


func _refresh_accessibility_description() -> void:
	var parts := PackedStringArray()
	if not _prompt_description.is_empty():
		parts.append(_prompt_description)
	if not carry_label.text.is_empty():
		parts.append(carry_label.text)
	if visual_cues and task_list.get_child_count() > 0:
		parts.append("Tasks: " + "; ".join(task_lines()))
	var description := " | ".join(parts)
	if description == _accessibility_description:
		return
	_accessibility_description = description
	prompt_label.accessibility_description = description
	prompt_row.accessibility_description = description


func show_message(text: String) -> void:
	message_label.text = text
	message_label.show()
