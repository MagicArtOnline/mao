extends HBoxContainer
## The names of the sections along the top, between the two keys that turn them. The open one is larger and lit, with a flame of mana under it.
const Controls = preload("res://scripts/controls.gd")
const Icons = preload("res://ui/icons.gd")
const KeyCap = preload("res://ui/key_cap.gd")
const Text = preload("res://scripts/workbench_text.gd")
const ThemeBuilder = preload("res://ui/theme_builder.gd")

signal chosen(index: int)
var tokens
var tabs: Array[Button] = []
var _open := -1

func _init(ui_tokens, rows: Array) -> void:
	tokens = ui_tokens
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 10)
	add_child(KeyCap.new(tokens, Controls.label(Controls.SCREEN_PREVIOUS)))
	for i in rows.size(): add_child(_tab(rows[i], i))
	add_child(KeyCap.new(tokens, Controls.label(Controls.SCREEN_NEXT)))
	# a lone section needs no keys to turn it
	for cap in [get_child(0), get_child(-1)]: cap.visible = rows.size() > 1

func _tab(row: Dictionary, index: int) -> Button:
	var tab := Button.new()
	tab.name = row.id
	tab.text = Text.t("screen_" + row.id)
	tab.icon = Icons.get_icon(row.icon, 24, tokens.icon_stroke)
	tab.custom_minimum_size = Vector2(0, 52)
	tab.add_theme_constant_override("h_separation", 10)
	tab.add_theme_font_override("font", ThemeBuilder.display(1))
	tab.add_theme_font_size_override("font_size", 23)
	var bare := StyleBoxEmpty.new()
	bare.content_margin_left = 20
	bare.content_margin_right = 20
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]: tab.add_theme_stylebox_override(state, bare)
	# where the keyboard stands: a soft light behind the name, so the open section keeps the only line
	var lit := ThemeBuilder.plate(tokens, Color(tokens.accent, 0.12), Color(0, 0, 0, 0), 20, 0)
	lit.grain = 0.0
	tab.add_theme_stylebox_override("focus", lit)
	tab.pressed.connect(func() -> void: chosen.emit(index))
	tab.draw.connect(_draw_mark.bind(tab, index))
	tabs.append(tab)
	return tab

func open(index: int) -> void:
	_open = index
	for i in tabs.size():
		var lit: Color = tokens.paper_raised if i == index else tokens.text_dim
		for state in ["font_color", "font_focus_color", "icon_normal_color", "icon_focus_color"]: tabs[i].add_theme_color_override(state, lit)
		for state in ["font_hover_color", "icon_hover_color", "font_pressed_color", "icon_pressed_color"]: tabs[i].add_theme_color_override(state, tokens.accent.lightened(0.3))
		tabs[i].queue_redraw()

## A brass line that thins out to both sides, and the drop of mana that sits on it.
func _draw_mark(tab: Button, index: int) -> void:
	if index != _open: return
	var y := tab.size.y - 1.0
	var middle := tab.size.x * 0.5
	var clear := Color(tokens.accent, 0.0)
	for side in [-1.0, 1.0]:
		tab.draw_polyline_colors([Vector2(middle + 9 * side, y), Vector2(middle + tab.size.x * 0.5 * side, y)], [tokens.accent, clear], 1.5, true)
	tab.draw_colored_polygon([Vector2(middle, y - 6), Vector2(middle + 4, y + 1), Vector2(middle, y + 5), Vector2(middle - 4, y + 1)], tokens.mana.lightened(0.25))
