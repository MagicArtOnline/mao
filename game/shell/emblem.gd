extends Control
## The game's sign: a surveyor's dial with one flame of mana in its middle. Drawn, so it is sharp at every size; the boot picture and the
## window's icon are made from it (tools/screenshot/shell_art.gd).
const MARKS := 24
## One side of the flame, from the tip down, in units of the dial's radius.
const FLAME := [Vector2(0.02, -0.74), Vector2(0.10, -0.40), Vector2(0.36, -0.12), Vector2(0.40, 0.18), Vector2(0.28, 0.44), Vector2(0.0, 0.56)]
const FLAME_BACK := [Vector2(-0.30, 0.44), Vector2(-0.42, 0.16), Vector2(-0.33, -0.14), Vector2(-0.16, -0.30), Vector2(-0.10, -0.52)]
const HEART := 0.44
const SMOOTH := 8

var brass: Color
var mana: Color

func _init(tokens, side: float) -> void:
	brass = tokens.accent
	mana = tokens.mana
	custom_minimum_size = Vector2(side, side)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var middle := size / 2.0
	var r := minf(size.x, size.y) * 0.47
	draw_arc(middle, r, 0.0, TAU, 96, brass, r * 0.035, true)
	draw_arc(middle, r * 0.80, 0.0, TAU, 96, Color(brass, 0.45), r * 0.015, true)
	for i in MARKS:
		var way := Vector2.UP.rotated(TAU * i / MARKS)
		var strong := i % (MARKS / 4) == 0
		draw_line(middle + way * r, middle + way * r * (0.80 if strong else 0.90), brass if strong else Color(brass, 0.7), r * (0.05 if strong else 0.022), true)
	var flame := _curve(FLAME + FLAME_BACK)
	_fill(_placed(flame, middle, r), mana)
	_fill(_placed(flame, middle + Vector2(0, r * 0.22), r * HEART), mana.lightened(0.6))

## A polygon has hard edges; a fine smooth line around it takes them away.
func _fill(points: PackedVector2Array, tint: Color) -> void:
	draw_colored_polygon(points, tint)
	points.append(points[0])
	draw_polyline(points, tint, 1.5, true)

func _placed(points: PackedVector2Array, at: Vector2, r: float) -> PackedVector2Array:
	return Transform2D(0.0, Vector2(r, r), 0.0, at) * points

## A closed soft line through the points; the first one stays a sharp tip.
static func _curve(points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := points.size()
	for i in n:
		var before: Vector2 = points[i] if i == 0 else points[i - 1]
		var after: Vector2 = points[(i + 1) % n]
		var further: Vector2 = after if i == n - 1 else points[(i + 2) % n]
		for step in SMOOTH: out.append((points[i] as Vector2).cubic_interpolate(after, before, further, step / float(SMOOTH)))
	return out
