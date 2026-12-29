extends Control
## The crosshair. A dot when nothing is aimed at; a small open ring when an object is out of reach; four corner brackets
## when it can be reached; a square when a terrain cell is chosen; a ring with a bar through it when the camera sees the thing but something stands
## between it and the character. A refusal turns it into a cross for a moment.
enum { IDLE, FAR, REACH, CELL, BLOCKED }
var tokens
var state := IDLE
## Where something is in the way, from the middle of the screen; Vector2.INF for nowhere.
var block := Vector2.INF
var _spread := 0.0
var _refused := 0.0

func _init(ui_tokens) -> void:
	tokens = ui_tokens
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)

func set_state(new_state: int) -> void:
	if new_state == state: return
	state = new_state
	_spread = 6.0
	set_process(true)
	queue_redraw()

func set_block(at: Vector2) -> void:
	if at == block: return
	block = at
	queue_redraw()

func refuse() -> void:
	_refused = 0.9
	set_process(true)
	queue_redraw()

func _process(delta: float) -> void:
	_spread = move_toward(_spread, 0.0, delta * 45.0)
	_refused = maxf(_refused - delta, 0.0)
	queue_redraw()
	if _spread == 0.0 and _refused == 0.0: set_process(false)

## Every stroke is drawn twice, dark under light, so it reads over snow and over night.
func _stroke(points: PackedVector2Array, color: Color) -> void:
	draw_polyline(points, Color(0, 0, 0, 0.55), 4.0, true)
	draw_polyline(points, color, 1.8, true)

func _brackets(half: float, arm: float, color: Color) -> void:
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var at: Vector2 = corner * half
		_stroke(PackedVector2Array([at - Vector2(corner.x * arm, 0), at, at - Vector2(0, corner.y * arm)]), color)

func _draw() -> void:
	var c: Color = tokens.paper_raised
	if block.is_finite():
		for way in [Vector2(5, 5), Vector2(5, -5)]: _stroke(PackedVector2Array([block - way, block + way]), tokens.refused)
	if _refused > 0.0:
		_stroke(PackedVector2Array([Vector2(-8, -8), Vector2(8, 8)]), tokens.refused)
		_stroke(PackedVector2Array([Vector2(8, -8), Vector2(-8, 8)]), tokens.refused)
		return
	match state:
		FAR:
			draw_arc(Vector2.ZERO, 6.0 + _spread * 0.5, 0, TAU, 32, Color(0, 0, 0, 0.5), 3.5, true)
			draw_arc(Vector2.ZERO, 6.0 + _spread * 0.5, 0, TAU, 32, c, 1.5, true)
		REACH: _brackets(13.0 + _spread, 6.0, tokens.accent)
		CELL: _brackets(9.0 + _spread, 9.0, tokens.accent)
		BLOCKED:
			var r := 7.0 + _spread * 0.5
			_stroke(PackedVector2Array(range(33).map(func(i: int) -> Vector2: return Vector2.from_angle(TAU * i / 32.0) * r)), c)
			_stroke(PackedVector2Array([Vector2(-r, r) * 0.707, Vector2(r, -r) * 0.707]), c)
			return
	if state != FAR:
		draw_circle(Vector2.ZERO, 3.0, Color(0, 0, 0, 0.55), true, -1.0, true)
		draw_circle(Vector2.ZERO, 1.7, c, true, -1.0, true)
