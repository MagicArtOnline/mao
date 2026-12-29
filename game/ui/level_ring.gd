extends Control
## The level as a number in a ring; the ring fills with experience on the way to the next. It lights up for a moment when something was
## learned, and goes once round on a new level.
const ThemeBuilder = preload("res://ui/theme_builder.gd")
const SIDE := 54.0
const WIDTH := 3.0
const GLOW_SECONDS := 1.6
## Shares of the ring per second it moves at, so that a small gain is seen.
const SPEED := 0.7
var tokens
var level := 1
var share := 0.0
var _seen := 0.0
var _seen_level := 1
var _glow := 0.0
var _font: Font

func _init(ui_tokens) -> void:
	tokens = ui_tokens
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(SIDE, SIDE)
	_font = ThemeBuilder.display()
	set_process(false)

## growth: {level, into, needed, ..} as the model says.
func set_growth(growth: Dictionary) -> void:
	level = growth.level
	share = clampf(float(growth.into) / growth.needed, 0.0, 1.0)
	_glow = GLOW_SECONDS
	set_process(true)

func show_at_once(growth: Dictionary) -> void:
	set_growth(growth)
	_seen = share
	_seen_level = level
	_glow = 0.0
	queue_redraw()

func _process(delta: float) -> void:
	if _seen_level < level:
		_seen += delta * SPEED * 1.6
		if _seen >= 1.0:
			_seen = 0.0
			_seen_level += 1
			_glow = GLOW_SECONDS
	else: _seen = move_toward(_seen, share, delta * SPEED)
	_glow = maxf(_glow - delta, 0.0)
	queue_redraw()
	if _seen_level == level and _seen == share and _glow == 0.0: set_process(false)

func _draw() -> void:
	var middle := size * 0.5
	var reach := SIDE * 0.5 - WIDTH
	var lit := smoothstep(0.0, 1.0, _glow / GLOW_SECONDS)
	for i in 4: draw_circle(middle, reach + 3.0 - i, Color(0, 0, 0, 0.07), true, -1.0, true)
	draw_circle(middle, reach, Color(tokens.ink, 0.72), true, -1.0, true)
	draw_arc(middle, reach, 0.0, TAU, 64, Color(tokens.text, 0.20), WIDTH, true)
	if _seen > 0.0:
		var to := -PI * 0.5 + TAU * _seen
		if lit > 0.0: draw_arc(middle, reach, -PI * 0.5, to, 64, Color(tokens.accent, 0.35 * lit), WIDTH + 5.0, true)
		draw_arc(middle, reach, -PI * 0.5, to, 64, tokens.accent.lerp(Color.WHITE, 0.5 * lit), WIDTH, true)
	var words := str(_seen_level)
	var height := 25 if words.length() < 3 else 19
	var wide := _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, height).x
	draw_string(_font, middle + Vector2(-wide * 0.5, height * 0.34), words, HORIZONTAL_ALIGNMENT_LEFT, -1, height, tokens.paper_raised)
