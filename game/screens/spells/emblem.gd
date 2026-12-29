extends Control
## The sign of a spell, large: the same round plate its slot has in play (ui/spell_slot.gd), with a thin outer ring.
const SIDE := 104.0
var tokens
var icon: Texture2D

func _init(ui_tokens, picture: Texture2D) -> void:
	tokens = ui_tokens
	icon = picture
	custom_minimum_size = Vector2(SIDE, SIDE)

func _draw() -> void:
	var middle := size * 0.5
	draw_circle(middle, 41, Color(0.05, 0.05, 0.08, 0.72), true, -1.0, true)
	draw_arc(middle, 41, 0, TAU, 64, tokens.accent, 2.0, true)
	draw_arc(middle, 49, 0, TAU, 64, Color(tokens.accent, 0.35), 1.0, true)
	for side in 4:
		var at := middle + Vector2.UP.rotated(side * PI * 0.5) * 49
		draw_colored_polygon([at + Vector2(0, -4), at + Vector2(4, 0), at + Vector2(0, 4), at + Vector2(-4, 0)], tokens.accent)
	draw_texture_rect(icon, Rect2(middle - icon.get_size() * 0.5, icon.get_size()), false, tokens.paper_raised)
