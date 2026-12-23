extends Control

const UiKit = preload("res://game/menus/ui_kit.gd")
const FinalScore = preload("res://game/final_score.gd")

var main: Node
var summary: Dictionary = {}


func build(owner_main: Node) -> void:
	main = owner_main
	summary = main.final_summary()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := UiKit.column(self)
	box.add_child(UiKit.label("Final score", 32))
	if summary["grade"].is_empty():
		box.add_child(UiKit.label("Finish every work order to earn a grade.", 20, UiKit.MUTED_COLOR))
		var names: Array[String] = []
		for level_id: String in summary["unfinished"]:
			names.append(level_id)
		box.add_child(UiKit.label("Unfinished: " + ", ".join(names), 22))
	else:
		box.add_child(UiKit.label("Grade " + String(summary["grade"]), 48))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	row.add_child(UiKit.icon(main.art.texture("ui", "star-on"), 3))
	box.add_child(UiKit.label("Stars %d of %d" % [summary["stars"], summary["max_stars"]], 24))
	box.add_child(UiKit.label("Best times total %s" % FinalScore.format_time(summary["seconds"]), 22))
	box.add_child(UiKit.label("Optional work: %d of %d" % [summary["optional_done"], summary["optional_total"]], 22))
	var back := UiKit.button("Level select", main.art)
	back.pressed.connect(func() -> void: main.go_to("level_select"))
	box.add_child(back)
	UiKit.link_focus([back])
