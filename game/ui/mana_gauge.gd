extends Control
## Mana as a measuring tube: a drop, a graduated tube and the number. A spend leaves a pale mark that drains after it, a
## refill rises, and a refused cast turns the frame rust and swaps the drop for a cross for a moment.
const Icons = preload("res://ui/icons.gd")
const ThemeBuilder = preload("res://ui/theme_builder.gd")
const TUBE := Rect2(34, 9, 246, 10)
const FLASH_SECONDS := 0.9
var tokens
var mana := -1
var max_mana := 100
var _fill := 0.0
var _trail := 0.0
var _hold := 0.0
var _flash := 0.0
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
	max_mana = maxi(maximum, 1)
	if value == mana: return
	var share := clampf(float(value) / max_mana, 0.0, 1.0)
	if mana < 0:
		_fill = share
		_trail = share
	elif value < mana: _hold = 0.35
	mana = value
	set_process(true)
	queue_redraw()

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
	queue_redraw()
	if _fill == share and _trail == _fill and _flash == 0.0: set_process(false)

func _draw() -> void:
	var alarm := _flash > 0.0
	draw_style_box(_alarm if alarm else _plate, Rect2(Vector2.ZERO, size))
	draw_texture_rect(Icons.get_icon("refused" if alarm else "mana", 20, 1.9), Rect2(8, 6, 20, 20), false, tokens.refused if alarm else tokens.mana.lightened(0.25))
	draw_rect(TUBE.grow(1.0), Color(tokens.line, 0.8), false, 1.0)
	draw_rect(TUBE, tokens.desk.darkened(0.4))
	var lit := Rect2(TUBE.position, Vector2(TUBE.size.x * _fill, TUBE.size.y))
	if _trail > _fill:
		draw_rect(Rect2(TUBE.position + Vector2(lit.size.x, 0), Vector2(TUBE.size.x * (_trail - _fill), TUBE.size.y)), Color(tokens.text, 0.75))
	if lit.size.x > 0.0:
		draw_rect(lit, tokens.mana)
		draw_rect(Rect2(lit.position, Vector2(lit.size.x, 3)), tokens.mana.lightened(0.4))
		draw_rect(Rect2(lit.position + Vector2(0, lit.size.y - 2), Vector2(lit.size.x, 2)), tokens.mana.darkened(0.3))
		draw_rect(Rect2(lit.end.x - 1.5, TUBE.position.y - 1, 2, TUBE.size.y + 2), tokens.text)
	for i in range(0, 11):
		var x := roundf(TUBE.position.x + TUBE.size.x * i / 10.0) + 0.5
		draw_line(Vector2(x, TUBE.end.y + 3), Vector2(x, TUBE.end.y + (8 if i % 5 == 0 else 5)), Color(tokens.accent, 0.8 if i % 5 == 0 else 0.45), 1.0)
	draw_string(_font, Vector2(TUBE.end.x + 8, 22), str(maxi(mana, 0)), HORIZONTAL_ALIGNMENT_RIGHT, 32, 17, tokens.text)
	draw_string(_font, Vector2(TUBE.end.x + 42, 22), "/%d" % max_mana, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, tokens.text_dim)
