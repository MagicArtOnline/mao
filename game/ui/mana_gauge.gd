extends Control
## Mana as a measuring tube: a drop, a graduated tube and the number. A spend leaves a pale mark that drains after it, a
## refill rises, and a refused cast turns the frame rust and swaps the drop for a cross for a moment. Mana coming in from the world is
## a quiet light that runs up the tube, more often where more comes in. What training added lies beyond a small mark in the tube.
const Icons = preload("res://ui/icons.gd")
const ThemeBuilder = preload("res://ui/theme_builder.gd")
const TUBE := Rect2(34, 9, 246, 10)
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
var _plate: StyleBox
var _alarm: StyleBox
var _font: Font

func _init(ui_tokens) -> void:
	tokens = ui_tokens
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(356, 32)
	_plate = ThemeBuilder.plate(tokens, tokens.ink, Color(tokens.line, 0.7), 0, 0)
	_plate.shadow = 5
	_alarm = ThemeBuilder.plate(tokens, tokens.ink, tokens.refused, 0, 0)
	_alarm.line_width = 2.0
	_font = ThemeBuilder.font(0.45)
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
	draw_style_box(_alarm if alarm else _plate, Rect2(Vector2.ZERO, size))
	draw_texture_rect(Icons.get_icon("refused" if alarm else "mana", 20, 1.9), Rect2(8, 6, 20, 20), false, tokens.refused if alarm else tokens.mana.lightened(0.25))
	draw_rect(TUBE.grow(1.0), Color(tokens.line, 0.8), false, 1.0)
	draw_rect(TUBE, tokens.desk.darkened(0.4))
	var level := minf(_fill + _next / max_mana, 1.0)
	var lit := Rect2(TUBE.position, Vector2(TUBE.size.x * level, TUBE.size.y))
	if _trail > _fill:
		draw_rect(Rect2(TUBE.position + Vector2(lit.size.x, 0), Vector2(TUBE.size.x * (_trail - _fill), TUBE.size.y)), Color(tokens.text, 0.75))
	if lit.size.x > 0.0:
		draw_rect(lit, tokens.mana)
		draw_rect(Rect2(lit.position, Vector2(lit.size.x, 3)), tokens.mana.lightened(0.4))
		draw_rect(Rect2(lit.position + Vector2(0, lit.size.y - 2), Vector2(lit.size.x, 2)), tokens.mana.darkened(0.3))
		if _run > 0.0: _draw_run(lit)
		draw_rect(Rect2(lit.end.x - 1.5, TUBE.position.y - 1, 2, TUBE.size.y + 2), tokens.text)
	if max_mana > _first_max:
		var from := TUBE.size.x * _first_max / max_mana
		draw_rect(Rect2(TUBE.position + Vector2(from, 0), Vector2(TUBE.size.x - from, TUBE.size.y)), Color(tokens.accent, 0.16 + 0.5 * _grow / GROW_SECONDS))
		draw_rect(Rect2(TUBE.position.x + from - 0.5, TUBE.position.y - 2, 1, TUBE.size.y + 4), tokens.accent)
	if _grow > 0.0: draw_rect(TUBE.grow(2.0), Color(tokens.accent, _grow / GROW_SECONDS), false, 2.0)
	for i in range(0, 11):
		var x := roundf(TUBE.position.x + TUBE.size.x * i / 10.0) + 0.5
		draw_line(Vector2(x, TUBE.end.y + 3), Vector2(x, TUBE.end.y + (8 if i % 5 == 0 else 5)), Color(tokens.accent, 0.8 if i % 5 == 0 else 0.45), 1.0)
	draw_string(_font, Vector2(TUBE.end.x + 8, 22), str(maxi(mana, 0)), HORIZONTAL_ALIGNMENT_RIGHT, 32, 17, tokens.text)
	draw_string(_font, Vector2(TUBE.end.x + 42, 22), "/%d" % max_mana, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, tokens.text_dim)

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
