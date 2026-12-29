extends Control
## The large quiet words of a great moment: a new level, a land entered, a strong place found. One at a time, in the upper part of the
## picture over the figure's head; the rest wait their turn. A line opens from the middle, the words come, and all of it goes by itself.
## A card begins to show; what is the word it was pushed with ("great", "level").
signal came(what: String)
const ThemeBuilder = preload("res://ui/theme_builder.gd")
const OPEN_SECONDS := 0.45
const HOLD_SECONDS := 2.6
const GO_SECONDS := 0.7
const TOP_SHARE := 0.15
const HALF_LINE := 190.0
var tokens
## Waiting cards: [caption, title, below, tint, what].
var waiting: Array = []
var _now: Array = []
var _age := 0.0
var _serif: Font
var _plain: Font

func _init(ui_tokens) -> void:
	tokens = ui_tokens
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_serif = ThemeBuilder.display(1)
	_plain = ThemeBuilder.font(0.2)
	set_process(false)

func push(caption: String, title: String, below: String, tint: Color, what: String) -> void:
	waiting.append([caption, title, below, tint, what])
	set_process(true)

func clear() -> void:
	waiting.clear()
	_now = []
	queue_redraw()

func title() -> String:
	return _now[1] if not _now.is_empty() else ""

func _process(delta: float) -> void:
	if _now.is_empty():
		if waiting.is_empty():
			set_process(false)
			return
		_now = waiting.pop_front()
		_age = 0.0
		came.emit(_now[4])
	_age += delta
	if _age >= OPEN_SECONDS + HOLD_SECONDS + GO_SECONDS: _now = []
	queue_redraw()

func _draw() -> void:
	if _now.is_empty(): return
	var open := 1.0 - pow(1.0 - clampf(_age / OPEN_SECONDS, 0.0, 1.0), 3.0)
	var going := clampf((_age - OPEN_SECONDS - HOLD_SECONDS) / GO_SECONDS, 0.0, 1.0)
	var seen := 1.0 - going
	var middle := Vector2(size.x * 0.5, maxf(size.y * TOP_SHARE, 84.0))
	var tint: Color = _now[3]
	_shade(middle, 0.5 * open * seen)
	var line := HALF_LINE * open
	for side in [-1.0, 1.0]:
		draw_polyline_colors([middle + Vector2(14 * side, 26), middle + Vector2(line * side, 26)], [Color(tint, 0.95 * seen), Color(tint, 0.0)], 1.5, true)
	var drop := middle + Vector2(0, 26)
	draw_colored_polygon([drop + Vector2(0, -6), drop + Vector2(4.5, 0), drop + Vector2(0, 6), drop + Vector2(-4.5, 0)], Color(tint.lightened(0.2), open * seen))
	var words := smoothstep(0.35, 1.0, open) * seen
	_centred(_plain, _now[0], middle + Vector2(0, -26), 14, Color(tint.lightened(0.25), words))
	_centred(_serif, _now[1], middle + Vector2(0, 12), 38, Color(tokens.paper_raised, words))
	_centred(_plain, _now[2], middle + Vector2(0, 52), 15, Color(tokens.text, 0.9 * words))

## Darker behind the words, without an edge.
func _shade(middle: Vector2, strength: float) -> void:
	for i in 7:
		var reach := Vector2(330.0, 74.0) * (1.0 - i * 0.12)
		draw_set_transform(middle + Vector2(0, 12), 0.0, Vector2(1.0, reach.y / reach.x))
		draw_circle(Vector2.ZERO, reach.x, Color(0.02, 0.025, 0.035, strength / 7.0), true, -1.0, true)
	draw_set_transform(Vector2.ZERO)

func _centred(font: Font, words: String, at: Vector2, height: int, tint: Color) -> void:
	var wide := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, height).x
	var from := at - Vector2(wide * 0.5, 0)
	draw_string_outline(font, from, words, HORIZONTAL_ALIGNMENT_LEFT, -1, height, 5, Color(0.02, 0.025, 0.035, 0.45 * tint.a))
	draw_string(font, from, words, HORIZONTAL_ALIGNMENT_LEFT, -1, height, tint)
