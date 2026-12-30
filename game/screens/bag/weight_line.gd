extends Control
## How heavy the bag is against what the character can carry: a line that fills, and the two weights in words.
const ThemeBuilder = preload("res://ui/theme_builder.gd")
var tokens
var share := 0.0

func _init(ui_tokens) -> void:
	tokens = ui_tokens
	custom_minimum_size = Vector2(150, 5)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func set_share(now: float) -> void:
	share = clampf(now, 0.0, 1.0)
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(tokens.text, 0.14))
	draw_rect(Rect2(Vector2.ZERO, Vector2(size.x * share, size.y)), tokens.refused if share > 0.95 else tokens.accent)
