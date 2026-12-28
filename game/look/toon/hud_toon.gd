extends Control
## The toon look's HUD: soft rounded panels, a smooth mana bar and a hotbar of pale rounded slots. Same API as every look's
## HUD (set_labels, set_state); every word comes in from the text table.
var mana := 0
var max_mana := 100
var selected := -1
var mana_text := ""
var labels: PackedStringArray = []
const INK := Color("#3b3f66")

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func set_labels(slot_labels: PackedStringArray) -> void:
	labels = slot_labels
	queue_redraw()

func set_state(new_mana: int, new_max: int, slot: int, text: String) -> void:
	mana = new_mana
	max_mana = maxi(new_max, 1)
	selected = slot
	mana_text = text
	queue_redraw()

func _panel(rect: Rect2, fill: Color, radius: int, border: Color = Color(0, 0, 0, 0), border_width: int = 0) -> void:
	var b := StyleBoxFlat.new()
	b.bg_color = fill
	b.set_corner_radius_all(radius)
	b.border_color = border
	b.set_border_width_all(border_width)
	b.anti_aliasing = true
	draw_style_box(b, rect)

func _draw() -> void:
	var font := ThemeDB.fallback_font
	var bar := Rect2(24, 124, 260, 22)
	_panel(Rect2(bar.position - Vector2(6, 6), bar.size + Vector2(12, 12)), Color(1, 1, 1, 0.55), 18)
	_panel(bar, Color("#cfd3ef"), 11)
	var fraction := clampf(float(mana) / max_mana, 0.0, 1.0)
	if fraction > 0.0:
		var fill := Rect2(bar.position, Vector2(maxf(bar.size.x * fraction, 22.0), bar.size.y))
		_panel(fill, Color("#ff9d8a") if fraction < 0.2 else Color("#7fb2f5"), 11)
		_panel(Rect2(fill.position + Vector2(6, 3), Vector2(maxf(fill.size.x - 12, 4), 5)), Color(1, 1, 1, 0.45), 3)
	draw_string(font, bar.position + Vector2(1, 47), mana_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.9))
	draw_string(font, bar.position + Vector2(0, 46), mana_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, INK)
	var count := maxi(labels.size(), 1)
	var slot := 62.0
	var gap := 10.0
	var total := count * slot + (count - 1) * gap
	var start := Vector2((size.x - total) / 2.0, size.y - slot - 14)
	_panel(Rect2(start - Vector2(12, 10), Vector2(total + 24, slot + 20)), Color(1, 1, 1, 0.5), 22)
	for i in count:
		var at := start + Vector2(i * (slot + gap), 0)
		var on := i == selected
		if on: at.y -= 6
		_panel(Rect2(at, Vector2(slot, slot)), Color("#fff4de") if on else Color(1, 1, 1, 0.8), 16, Color("#f3b562") if on else Color("#d6d9f0"), 3)
		draw_string(font, at + Vector2(9, 19), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#d98a2b") if on else Color("#8a8fb8"))
		if i < labels.size():
			draw_string(font, at + Vector2(0, slot - 12), labels[i], HORIZONTAL_ALIGNMENT_CENTER, slot, 13, INK)
