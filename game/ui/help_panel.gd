extends Control
## The controls page (F1): every key of the lab, grouped, read from the one table in scripts/controls.gd. The world dims behind it.
const Controls = preload("res://scripts/controls.gd")
const Text = preload("res://scripts/workbench_text.gd")
const KeyCap = preload("res://ui/key_cap.gd")
const ThemeBuilder = preload("res://ui/theme_builder.gd")
## Rows: a text key, then the actions (their keys are shown side by side) or a mouse icon name.
const COLUMNS := [
	[["help_group_move", [
		["help_move", [Controls.MOVE_FORWARD, Controls.MOVE_LEFT, Controls.MOVE_BACK, Controls.MOVE_RIGHT]],
		["help_run", [Controls.RUN]],
		["help_jump", [Controls.JUMP]],
		["help_gather", [Controls.GATHER]],
		["help_cultivate", [Controls.CULTIVATE]],
		["help_fly", [Controls.TOGGLE_FLY]],
		["help_fly_down", [Controls.FLY_DOWN]],
		["help_look", []],
		["help_view", [Controls.TOGGLE_VIEW]],
		["help_shoulder", [Controls.SWAP_SHOULDER]],
		["help_cast", ["mouse_left"]],
		["help_read", ["mouse_right"]],
		["help_cursor", [Controls.RELEASE_CURSOR]]]],
	["help_group_lab", [
		["help_save", [Controls.SAVE]],
		["help_load", [Controls.LOAD]],
		["help_reset", [Controls.RESET]],
		["help_time", [Controls.TIME_OF_DAY]]]]],
	[["help_group_actions", [
		["action_heat", [Controls.RECIPE_HEAT]],
		["action_push", [Controls.RECIPE_PUSH]],
		["action_both", [Controls.RECIPE_BOTH]],
		["help_toggle", [Controls.TOGGLE_HEAT, Controls.TOGGLE_PUSH]],
		["help_cut", [Controls.TOOL_CUT]],
		["help_fill", [Controls.TOOL_FILL]],
		["help_wheel", [Controls.TOOL_WHEEL]],
		["help_quick", [Controls.QUICK_1, Controls.QUICK_2]]]],
	["help_group_pages", [
		["screen_character", [Controls.SCREEN_CHARACTER]],
		["screen_bag", [Controls.SCREEN_BAG]],
		["screen_spells", [Controls.SCREEN_SPELLS]],
		["help_sections", [Controls.SCREEN_PREVIOUS, Controls.SCREEN_NEXT]],
		["workbench", [Controls.WORKBENCH_OPEN]],
		["help_title", [Controls.HELP]],
		["help_debug", [Controls.DEBUG]],
		["help_fullscreen", [Controls.FULLSCREEN]],
		["help_reduce_flashes", [Controls.REDUCE_FLASHES]]]]],
]

func _init(tokens) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.45)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	var frame := ThemeBuilder.framed(tokens, 30.0)
	frame.fill.a = 0.96
	panel.add_theme_stylebox_override("panel", frame)
	center.add_child(panel)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 14)
	panel.add_child(page)
	page.add_child(_label(Text.t("help_title"), "TitleLabel"))
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 56)
	page.add_child(columns)
	for groups in COLUMNS: columns.add_child(_column(tokens, groups))
	page.add_child(HSeparator.new())
	page.add_child(_label(Text.t("help_note"), "DimLabel"))
	var foot := HBoxContainer.new()
	foot.add_child(KeyCap.new(tokens, Controls.label(Controls.HELP)))
	foot.add_child(_label(Text.t("help_close"), "DimLabel"))
	page.add_child(foot)
	visible = false

static func actions() -> Array:
	var out: Array = []
	for groups in COLUMNS:
		for group in groups:
			for row in group[1]: out.append_array(row[1])
	return out

func _label(text: String, role: String) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = role
	return label

func _column(tokens, groups: Array) -> Control:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	for group in groups:
		if column.get_child_count() > 0:
			var gap := Control.new()
			gap.custom_minimum_size.y = 6
			column.add_child(gap)
		column.add_child(_label(Text.t(group[0]), "CapsLabel"))
		for row in group[1]:
			var line := HBoxContainer.new()
			line.add_theme_constant_override("separation", 5)
			var keys := HBoxContainer.new()
			keys.custom_minimum_size.x = 104
			keys.add_theme_constant_override("separation", 3)
			for action in row[1]:
				keys.add_child(KeyCap.new(tokens, Controls.label(action)) if Controls.BINDINGS.has(action) else KeyCap.new(tokens, "", action))
			if row[1].is_empty(): keys.add_child(_label(Text.t("help_mouse"), "DimLabel"))
			line.add_child(keys)
			line.add_child(_label(Text.t(row[0]), ""))
			column.add_child(line)
	return column
