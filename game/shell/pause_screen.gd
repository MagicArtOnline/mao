extends "res://shell/menu_list.gd"
## The game menu over the standing world.

var _status: Label

func _init(ui_tokens, has_save: bool, actions: Dictionary) -> void:
	super(ui_tokens)
	name = "pause"
	shade(0.38)
	edge(0.55, 0.80)
	start_column()
	label(column, Text.t("menu_paused"), "HeadLabel")
	label(column, Text.t("menu_paused_note"), "HintLabel")
	gap(14)
	entry("menu_resume", actions.resume)
	entry("screen_character", actions.screen)
	entry("menu_save", actions.save)
	entry("menu_load", actions.load)
	can_load(has_save)
	entry("menu_settings", actions.settings)
	entry("menu_controls", actions.controls)
	entry("menu_to_title", actions.to_title)
	entry("menu_quit", actions.quit)
	gap(8)
	_status = label(column, "", "", true)

func can_load(yes: bool) -> void:
	entries.menu_load.disabled = not yes
	entries.menu_load.focus_mode = Control.FOCUS_ALL if yes else Control.FOCUS_NONE

## What came of the last save or load.
func say(text: String, good: bool) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", tokens.good if good else tokens.refused)

func said() -> String:
	return _status.text
