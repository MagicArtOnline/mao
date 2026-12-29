extends Control
## Mana as a tube of light: the tube, a drop and the number above it. A spend leaves a pale mark that drains after it, a
## refill rises, and a refused cast turns the rim rust and swaps the drop for a cross for a moment. Mana coming in from the world is
## a quiet light that runs up the tube, more often where more comes in. What was added since the start lies beyond a small mark in the tube.
const Icons = preload("res://ui/icons.gd")
const ThemeBuilder = preload("res://ui/theme_builder.gd")
const TUBE := Rect2(3, 31, 230, 10)
const FLASH_SECONDS := 0.9
const GROW_SECONDS := 2.4
## Runs of light per second when hardly anything comes in and when the most does, and the rate (mana per second) of the most.
const RUNS := Vector2(0.14, 0.55)
const FULL_RATE := 3.4
## A run is this long, as a share of the tube.
const RUN_LENGTH := 0.30
var tokens
var mana := -1
var max_mana := 100
var _fill := 0.0
var _trail := 0.0
var _hold := 0.0
var _flash := 0.0
var _grow := 0.0
## The store before any training; the mark in the tube.
var _first_max := 0
## Mana per second coming in now, the part of the next one that is in already, and where the light is on its way (0..1).
var _rate := 0.0
var _next := 0.0
var _run := 0.0
var _round := StyleBoxFlat.new()
var _font: Font

func _init(ui_tokens) -> void:
	tokens = ui_tokens
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(236, 44)
	_font = ThemeBuilder.display()
	set_process(false)

func set_mana(value: int, maximum: int) -> void:
	if _first_max == 0: _first_max = maximum
	var same := value == mana and maximum == max_mana
	max_mana = maxi(maximum, 1)
	if same: return
	var share := clampf(float(value) / max_mana, 0.0, 1.0)
	if mana < 0:
		_fill = share
		_trail = share
	elif value < mana: _hold = 0.35
	mana = value
	set_process(true)
	queue_redraw()

## What comes in from the world: mana per second (0 when nothing does) and how much of the next one is there, 0 to 1.
func set_flow(rate: float, next: float) -> void:
	_rate = rate
	_next = next
	if rate > 0.0: set_process(true)

## The store has become larger.
func grow() -> void:
	_grow = GROW_SECONDS
	set_process(true)

func flash() -> void:
	_flash = FLASH_SECONDS
	set_process(true)
	queue_redraw()

func is_flashing() -> bool:
	return _flash > 0.0

func _process(delta: float) -> void:
	var share := clampf(float(mana) / max_mana, 0.0, 1.0)
	_fill = move_toward(_fill, share, delta * maxf(absf(share - _fill) * 9.0, 0.08))
	_hold = maxf(_hold - delta, 0.0)
	if _trail < _fill: _trail = _fill
	elif _hold == 0.0: _trail = move_toward(_trail, _fill, delta * 0.35)
	_flash = maxf(_flash - delta, 0.0)
	_grow = maxf(_grow - delta, 0.0)
	# a run that has begun is finished, so the light never stops half way
	if _rate > 0.0 or _run > 0.0: _run += delta * lerpf(RUNS.x, RUNS.y, sqrt(clampf(_rate / FULL_RATE, 0.0, 1.0)))
	if _run >= 1.0: _run = fmod(_run, 1.0) if _rate > 0.0 else 0.0
	queue_redraw()
	if _fill == share and _trail == _fill and _flash == 0.0 and _grow == 0.0 and _run == 0.0 and _rate == 0.0: set_process(false)

func _draw() -> void:
	var alarm := _flash > 0.0
	var rim: Color = tokens.refused if alarm else tokens.text
	_capsule(TUBE.grow(3.0), Color(tokens.ink, 0.72))
	_capsule(TUBE.grow(1.0), Color(rim, 1.0 if alarm else 0.26))
	_capsule(TUBE, tokens.desk.darkened(0.45))
	var level := minf(_fill + _next / max_mana, 1.0)
	var lit := Rect2(TUBE.position, Vector2(TUBE.size.x * level, TUBE.size.y))
	if _trail > _fill: _capsule(Rect2(TUBE.position, Vector2(TUBE.size.x * _trail, TUBE.size.y)), Color(tokens.text, 0.75))
	if lit.size.x > 0.5:
		_capsule(lit, tokens.mana)
		_capsule(Rect2(lit.position + Vector2(2, 1.5), Vector2(maxf(lit.size.x - 4, 0), 3)), tokens.mana.lightened(0.5))
		if _run > 0.0: _draw_run(lit)
	if max_mana > _first_max:
		var from := roundf(TUBE.position.x + TUBE.size.x * _first_max / max_mana)
		draw_rect(Rect2(from, TUBE.position.y, 1.5, TUBE.size.y), Color(tokens.accent, 0.9))
	if _grow > 0.0:
		_round.draw_center = false
		_round.set_border_width_all(2)
		_round.border_color = Color(tokens.accent, _grow / GROW_SECONDS)
		_capsule(TUBE.grow(5.0), tokens.accent)
		_round.draw_center = true
		_round.set_border_width_all(0)
	draw_texture_rect(Icons.get_icon("refused" if alarm else "mana", 18, 2.0), Rect2(1, 6, 18, 18), false, tokens.refused if alarm else tokens.mana.lightened(0.45))
	var now := str(maxi(mana, 0))
	_words(now, 23, 22, tokens.paper_raised)
	_words("/ %d" % max_mana, 29 + _font.get_string_size(now, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x, 15, tokens.text)

## Lettering straight on the world: a dark rim keeps it readable over sky and snow.
func _words(text: String, x: float, height: int, tint: Color) -> void:
	draw_string_outline(_font, Vector2(x, 22), text, HORIZONTAL_ALIGNMENT_LEFT, -1, height, 5, Color(tokens.ink, 0.7))
	draw_string(_font, Vector2(x, 22), text, HORIZONTAL_ALIGNMENT_LEFT, -1, height, tint)

func _capsule(rect: Rect2, tint: Color) -> void:
	_round.bg_color = tint
	_round.set_corner_radius_all(int(ceilf(minf(rect.size.x, rect.size.y) * 0.5)))
	draw_style_box(_round, rect)

## The light of incoming mana: soft at both ends, brightest as it meets the level it is filling.
func _draw_run(lit: Rect2) -> void:
	const STEPS := 14
	var head := _run * (1.0 + RUN_LENGTH)
	var piece := RUN_LENGTH / STEPS
	for i in STEPS:
		var at := head - RUN_LENGTH + i * piece
		if at < 0.0 or at + piece > 1.0: continue
		var strength := sin(PI * (i + 0.5) / STEPS) * lerpf(0.22, 0.6, at)
		draw_rect(Rect2(lit.position + Vector2(lit.size.x * at, 0), Vector2(lit.size.x * piece, lit.size.y)), Color(tokens.mana.lightened(0.65), strength))
