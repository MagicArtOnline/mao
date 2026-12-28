extends PanelContainer
## The developer read-out (F3): the rows the lab hands over, as two aligned columns. Off unless asked for.
const ThemeBuilder = preload("res://ui/theme_builder.gd")
var _names := Label.new()
var _values := Label.new()

func _init(tokens, title: String) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", ThemeBuilder.plate(tokens, Color(tokens.ink, 0.9), Color(tokens.line, 0.5), 14, 10))
	var page := VBoxContainer.new()
	add_child(page)
	var head := Label.new()
	head.text = title
	head.theme_type_variation = "CapsLabel"
	page.add_child(head)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 16)
	page.add_child(columns)
	_names.theme_type_variation = "DimLabel"
	_values.add_theme_font_size_override("font_size", 13)
	columns.add_child(_names)
	columns.add_child(_values)
	visible = false

## rows: [[name, value], ...]
func set_rows(rows: Array) -> void:
	_names.text = "\n".join(rows.map(func(r: Array) -> String: return str(r[0])))
	_values.text = "\n".join(rows.map(func(r: Array) -> String: return str(r[1])))

func text() -> String:
	return _names.text + "\n" + _values.text
