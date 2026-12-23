extends Control

const UiKit = preload("res://game/menus/ui_kit.gd")

var main: Node


func build(owner_main: Node) -> void:
	main = owner_main
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := UiKit.column(self)
	box.add_child(UiKit.icon(main.art.texture("ui", "title"), 1 if main.mobile.enabled else 2))
	box.add_child(UiKit.label("Keep the data hall online.", 22, UiKit.MUTED_COLOR))
	var start := UiKit.button("Start", main.art)
	start.pressed.connect(func() -> void: main.go_to("character_select"))
	box.add_child(start)
	var explore := UiKit.button("Explore", main.art)
	explore.name = "Explore"
	explore.pressed.connect(func() -> void: main.go_to("level_select", {"explore": true}))
	box.add_child(explore)
	var settings := UiKit.button("Settings", main.art)
	settings.name = "Settings"
	settings.pressed.connect(func() -> void: main.go_to("settings"))
	box.add_child(settings)
	var help := UiKit.button("How to Play", main.art)
	help.pressed.connect(main.open_help)
	box.add_child(help)
	var hint := "Tap Start to begin" if main.control_display() == "touch" else "Press any key or button"
	box.add_child(UiKit.label(hint, 18, UiKit.MUTED_COLOR))
	UiKit.link_focus([start, explore, settings, help])
