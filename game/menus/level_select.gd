extends Control

const UiKit = preload("res://game/menus/ui_kit.gd")

var main: Node
var explore := false
var buttons: Dictionary = {}
var final_button: Button


func build(owner_main: Node) -> void:
	main = owner_main
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := UiKit.column(self)
	box.add_child(UiKit.label("Explore" if explore else "Work orders", 30))
	var ordered: Array = []
	if explore and main.mobile.enabled:
		var grid := GridContainer.new()
		grid.columns = 5
		grid.add_theme_constant_override("h_separation", 14)
		grid.add_theme_constant_override("v_separation", 14)
		box.add_child(grid)
		for level_id: String in main.level_ids():
			var play := UiKit.button(level_id, main.art)
			play.custom_minimum_size = Vector2(120, 80)
			play.pressed.connect(main.start_level.bind(level_id, true))
			grid.add_child(play)
			buttons[level_id] = play
			ordered.append(play)
	else:
		_build_list(box, ordered)
	var back := UiKit.button("Back", main.art)
	back.pressed.connect(func() -> void: main.go_to("title" if explore else "character_select"))
	if not explore and main.save.finished_game():
		var footer := HBoxContainer.new()
		footer.alignment = BoxContainer.ALIGNMENT_CENTER
		footer.add_theme_constant_override("separation", 12)
		box.add_child(footer)
		final_button = UiKit.button("Final score", main.art)
		final_button.pressed.connect(main.go_to.bind("final"))
		footer.add_child(back)
		footer.add_child(final_button)
		ordered.append(back)
		ordered.append(final_button)
	else:
		box.add_child(back)
		ordered.append(back)
	UiKit.link_focus(ordered)


func _build_list(box: VBoxContainer, ordered: Array) -> void:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(460 if explore else 620, 350)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	box.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 14)
	scroll.add_child(rows)
	var ids: Array[String] = main.level_ids()
	if not explore and main.has_training():
		ids.push_front(main.TRAINING_ID)
	for level_id: String in ids:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var training: bool = level_id == main.TRAINING_ID
		var unlocked: bool = explore or training or main.save.is_unlocked(level_id)
		var title: String = main.level_name(level_id) if training else ("%s  %s" % [level_id, main.level_name(level_id)] if unlocked else "%s  Locked" % level_id)
		var play := UiKit.button(title, main.art)
		play.custom_minimum_size = Vector2(420, 56)
		play.disabled = not unlocked
		play.pressed.connect(main.start_level.bind(level_id, explore))
		row.add_child(play)
		for star: int in range(0 if explore or training else 3):
			var icon_name := "star-on" if star < main.save.stars(level_id) else "star-off"
			row.add_child(UiKit.icon(main.art.texture("ui", icon_name), 1))
		rows.add_child(row)
		play.focus_entered.connect(func() -> void: scroll.ensure_control_visible.call_deferred(play))
		buttons[level_id] = play
		ordered.append(play)
