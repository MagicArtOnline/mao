extends Control
## The way from this level to the next as one thin line, with a mark where the player is.
var tokens
var share := 0.0

func _init(ui_tokens) -> void:
	tokens = ui_tokens
	custom_minimum_size.y = 12

func _draw() -> void:
	var y := size.y * 0.5
	var at := size.x * share
	draw_line(Vector2(0, y), Vector2(size.x, y), Color(tokens.text, 0.22), 2.0)
	draw_line(Vector2(0, y), Vector2(at, y), tokens.accent, 3.0)
	draw_colored_polygon([Vector2(at, y - 6), Vector2(at + 5, y), Vector2(at, y + 6), Vector2(at - 5, y)], tokens.accent.lightened(0.35))
