extends Control
## The mana store and what it is made of: from the start, from the levels, from training. The parts lie in one bar, told apart by
## colour and lightness; the words beside it (character_page.gd) carry the same marks.
const BAR := 12.0
var tokens
## Amounts of mana, in the order of the marks.
var parts: Array = []

func _init(ui_tokens) -> void:
	tokens = ui_tokens
	custom_minimum_size.y = BAR

func show_parts(rows: Array) -> void:
	parts = rows
	queue_redraw()

static func tint(tokens_in, index: int) -> Color:
	return [tokens_in.mana.darkened(0.12), tokens_in.mana.lightened(0.38), tokens_in.accent][index]

func _draw() -> void:
	var whole := 0.0
	for part in parts: whole += part
	var x := 0.0
	var box := StyleBoxFlat.new()
	for i in parts.size():
		if parts[i] <= 0: continue
		var last: bool = parts.slice(i + 1).all(func(n: int) -> bool: return n <= 0)
		var wide: float = size.x * parts[i] / whole
		box.bg_color = tint(tokens, i)
		box.corner_radius_top_left = int(BAR / 2) if x == 0.0 else 0
		box.corner_radius_bottom_left = box.corner_radius_top_left
		box.corner_radius_top_right = int(BAR / 2) if last else 0
		box.corner_radius_bottom_right = box.corner_radius_top_right
		draw_style_box(box, Rect2(x, 0, maxf(wide - (0.0 if last else 2.0), 2.0), BAR))
		x += wide
