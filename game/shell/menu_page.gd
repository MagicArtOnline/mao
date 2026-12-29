extends Control
## What every page of the menus shares: it fills the window, darkens what is behind it, knows where the keyboard starts and says when the
## player wants to leave. shell.gd stacks pages and takes them down again.
const Text = preload("res://scripts/workbench_text.gd")
const ThemeBuilder = preload("res://ui/theme_builder.gd")
const MenuTheme = preload("res://shell/menu_theme.gd")
const WIDTH := 760.0
const MARGIN := 24
const SHADE := 0.55

signal closed
var tokens
## The control the keyboard starts on.
var first: Control

func _init(ui_tokens) -> void:
	tokens = ui_tokens
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func grab_first() -> void:
	if first != null and first.is_inside_tree(): first.grab_focus()

## Esc on this page. A page that has something of its own to end first overrides it.
func back() -> void:
	closed.emit()

func shade(strength: float = SHADE) -> void:
	var dark := ColorRect.new()
	dark.color = Color(tokens.desk.darkened(0.4), strength)
	fill(dark)

## Adds a control that covers the page and lets the mouse through.
func fill(control: Control) -> Control:
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(control)
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return control

## A framed sheet in the middle with a heading, a body that scrolls when the window is small, and a row of buttons. Returns [body, foot].
func sheet(heading: String, width: float = WIDTH, grow: bool = true) -> Array[Control]:
	var frame := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]: frame.add_theme_constant_override("margin_" + side, MARGIN)
	fill(frame)
	var panel := PanelContainer.new()
	var plate := ThemeBuilder.framed(tokens, 26.0)
	plate.fill.a = 0.95
	panel.add_theme_stylebox_override("panel", plate)
	panel.custom_minimum_size.x = width
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.size_flags_vertical = Control.SIZE_FILL if grow else Control.SIZE_SHRINK_CENTER
	frame.add_child(panel)
	var column := box(panel, 14)
	label(column, heading, "HeadLabel")
	var body: VBoxContainer
	if grow:
		var scroll := ScrollContainer.new()
		scroll.name = "scroll"
		scroll.follow_focus = true
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(scroll)
		var inset := MarginContainer.new()
		inset.add_theme_constant_override("margin_right", 14)
		inset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(inset)
		body = box(inset, 10)
	else: body = box(column, 10)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	column.add_child(foot)
	return [body, foot]

func box(parent: Node, separation: int) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", separation)
	parent.add_child(column)
	return column

func label(parent: Node, text: String, role: String = "", wrap: bool = false) -> Label:
	var out := Label.new()
	out.text = text
	out.theme_type_variation = role
	if wrap: out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(out)
	return out

func button(parent: Node, text: String, pressed: Callable, role: String = "") -> Button:
	var out := Button.new()
	out.text = text
	out.theme_type_variation = role
	out.pressed.connect(pressed)
	parent.add_child(out)
	return out

## The way out, at the end of a sheet's row of buttons.
func back_button(foot: Control) -> Button:
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(gap)
	return button(foot, Text.t("menu_back"), back)
