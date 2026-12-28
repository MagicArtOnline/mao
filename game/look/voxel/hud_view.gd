extends Control
## PLACEHOLDER LOOK. The lab's HUD in the same pixel style as the blocks: a segmented mana bar and a hotbar-like strip
## for the action slots 1..5 with the selected slot highlighted. It draws numbers and shapes only; every word comes in
## from the text table (scripts/workbench_text.gd) through set_labels. It holds no state of the game.
const SEGMENTS := 20
const SLOT := 60
const GAP := 6
var mana := 0
var max_mana := 100
var selected := -1
var mana_text := ""
var labels: PackedStringArray = []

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

func _draw() -> void:
	var font := ThemeDB.fallback_font
	# Mana: 20 segments under the title line, top left.
	var origin := Vector2(24, 128)
	var seg := Vector2(12, 18)
	var lit := int(ceil(float(mana) / max_mana * SEGMENTS))
	draw_rect(Rect2(origin - Vector2(4, 4), Vector2(SEGMENTS * (seg.x + 2) + 6, seg.y + 8)), Color(0.05, 0.08, 0.1, 0.85))
	for i in SEGMENTS:
		var color := Color("#3aa6ff") if i < lit else Color(0.16, 0.2, 0.24)
		if i < lit and lit <= 4: color = Color("#ff6a4a")
		draw_rect(Rect2(origin + Vector2(i * (seg.x + 2), 0), seg), color)
		if i < lit: draw_rect(Rect2(origin + Vector2(i * (seg.x + 2), 0), Vector2(seg.x, 4)), color.lightened(0.35))
	draw_string(font, origin + Vector2(1, seg.y + 27), mana_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0, 0, 0, 0.8))
	draw_string(font, origin + Vector2(0, seg.y + 26), mana_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#d9f5ea"))
	# Hotbar: bottom centre.
	var count := maxi(labels.size(), 1)
	var total := count * SLOT + (count - 1) * GAP
	var start := Vector2((size.x - total) / 2.0, size.y - SLOT - 12)
	for i in count:
		var at := start + Vector2(i * (SLOT + GAP), 0)
		var on := i == selected
		draw_rect(Rect2(at - Vector2(3, 3), Vector2(SLOT + 6, SLOT + 6)), Color("#ffe29a") if on else Color(0.05, 0.08, 0.1, 0.9))
		draw_rect(Rect2(at, Vector2(SLOT, SLOT)), Color(0.22, 0.27, 0.3, 0.95) if on else Color(0.12, 0.16, 0.19, 0.9))
		draw_string(font, at + Vector2(6, 16), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#ffe29a") if on else Color(0.62, 0.72, 0.74))
		if i < labels.size():
			draw_string(font, at + Vector2(0, SLOT - 12), labels[i], HORIZONTAL_ALIGNMENT_CENTER, SLOT, 13, Color.WHITE if on else Color(0.75, 0.82, 0.84))
