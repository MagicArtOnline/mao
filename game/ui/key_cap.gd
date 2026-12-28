extends Control
## A key as a small paper cap ("1", "Tab"), or a mouse button as an icon. Draws only; what the key does is said beside it.
const Icons = preload("res://ui/icons.gd")
const ThemeBuilder = preload("res://ui/theme_builder.gd")
const HEIGHT := 20.0
const FONT_SIZE := 12
var tokens
var text := ""
var icon := ""
var _style: StyleBox
var _font: Font

func _init(ui_tokens, key_text: String, icon_name: String = "") -> void:
	tokens = ui_tokens
	text = key_text
	icon = icon_name
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_font = ThemeBuilder.font(0.45)
	_style = ThemeBuilder.plate(tokens, tokens.paper, tokens.paper_line, 0, 0)
	_style.lip = 0.28
	var width := HEIGHT if icon != "" else maxf(HEIGHT, _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x + 11)
	custom_minimum_size = Vector2(ceilf(width), HEIGHT)
	size = custom_minimum_size

func _draw() -> void:
	if icon != "":
		draw_texture_rect(Icons.get_icon(icon, HEIGHT, tokens.icon_stroke), Rect2(Vector2.ZERO, size), false, tokens.text)
		return
	draw_style_box(_style, Rect2(Vector2.ZERO, size))
	draw_string(_font, Vector2(0, 14.5), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, FONT_SIZE, tokens.paper_text)
