extends Control
## The wheel of tools: a ring of parts round the middle of the view, one for each tool, with its picture; the chosen one stands out and is
## named in the middle. The mouse moves an unseen point, and its direction chooses. Drawn only; items/wheel_hold.gd opens it and asks what was chosen.
const Text = preload("res://scripts/workbench_text.gd")
const Icons = preload("res://ui/icons.gd")
const Pictures = preload("res://ui/item_pictures.gd")
const ThemeBuilder = preload("res://ui/theme_builder.gd")
const Belongings = preload("res://adapters/belongings.gd")
const INNER := 88.0
const OUTER := 208.0
const GAP := 0.030
const PICTURE := 104.0
## How far the unseen point must be from the middle to choose, and how far it can go.
const DEAD := 14.0
const REACH := 90.0
const COME := 0.13
var tokens
var _tools: Array = []
var _chosen := 0
var _point := Vector2.ZERO
var _moved := false
var _wanted := false
var _shown := 0.0
## Per part: how far it stands out, 0..1.
var _out: Array[float] = []
var _last := 0
var _name_font: Font
var _note_font: Font

func _init(ui_tokens) -> void:
	tokens = ui_tokens
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_name_font = ThemeBuilder.display(0)
	_note_font = ThemeBuilder.font(0.0)

## tools: [{kind, here}] clockwise from the top; now is the kind in the hand.
func open(tools: Array, now: String) -> void:
	_tools = tools
	_chosen = maxi(tools.find_custom(func(row: Dictionary) -> bool: return row.kind == now), 0)
	_point = Vector2.ZERO
	_moved = false
	_out.clear()
	for i in tools.size(): _out.append(1.0 if i == _chosen else 0.0)
	_wanted = true
	visible = true
	_last = Time.get_ticks_usec()

func close() -> void: _wanted = false
func chosen() -> String: return _tools[_chosen].kind
func was_moved() -> bool: return _moved

func point(by: Vector2) -> void:
	_point = (_point + by).limit_length(REACH)
	if _point.length() < DEAD: return
	_moved = true
	_chosen = posmod(roundi((_point.angle() + PI * 0.5) / (TAU / _tools.size())), _tools.size())

func _process(_delta: float) -> void:
	if not visible: return
	# real time: the world runs slower while this is open
	var now := Time.get_ticks_usec()
	var delta := minf((now - _last) / 1e6, 0.05)
	_last = now
	_shown = move_toward(_shown, float(_wanted), delta / COME)
	for i in _out.size(): _out[i] = move_toward(_out[i], float(i == _chosen), delta / 0.09)
	if _shown == 0.0 and not _wanted: visible = false
	queue_redraw()

func _draw() -> void:
	var middle := size * 0.5
	var eased := smoothstep(0.0, 1.0, _shown)
	draw_rect(Rect2(Vector2.ZERO, size), Color(tokens.desk.darkened(0.4), 0.42 * eased))
	var grow := lerpf(0.90, 1.0, eased)
	var part := TAU / _tools.size()
	for i in _tools.size():
		var at := -PI * 0.5 + part * i
		var out: float = _out[i]
		var inner := INNER * grow
		var outer := (OUTER + 10.0 * out) * grow
		var shape := _part(middle, inner, outer, at - part * 0.5 + GAP, at + part * 0.5 - GAP)
		var fill: Color = Color(tokens.ink, 0.80).lerp(Color(tokens.paper, 0.95), out)
		draw_colored_polygon(shape, Color(fill, fill.a * eased))
		shape.append(shape[0])
		draw_polyline(shape, Color(Color(tokens.line, 0.7).lerp(tokens.accent, out), eased), lerpf(1.2, 2.4, out), true)
		var center := middle + Vector2.from_angle(at) * lerpf(inner, outer, 0.52)
		var here: bool = _tools[i].here
		var fade := (1.0 if here else 0.3) * eased
		var kind: String = _tools[i].kind
		if kind == "": draw_texture_rect(Icons.get_icon("hand", 56, tokens.icon_stroke * 0.8), Rect2(center - Vector2.ONE * 28, Vector2.ONE * 56), false, Color(tokens.text.lerp(tokens.paper_text, out), fade))
		else: draw_texture_rect(Pictures.of(kind), Rect2(center - Vector2.ONE * PICTURE * 0.5, Vector2.ONE * PICTURE), false, Color(1, 1, 1, fade))
	_name(middle, eased)
	# where the point stands
	if _moved: draw_circle(middle + _point.normalized() * (INNER - 9.0) * grow, 3.5, Color(tokens.accent, eased), true, -1.0, true)

func _name(middle: Vector2, eased: float) -> void:
	var kind := chosen()
	var here: bool = _tools[_chosen].here
	var title := Text.t("tool_none") if kind == "" else Text.t(Belongings.kind(kind).name_key)
	var note := Text.t("tool_empty" if kind == "" else "tool_" + kind) if here else Text.t("tool_not_in_bag", [title])
	draw_circle(middle, INNER * 0.86, Color(tokens.ink, 0.88 * eased), true, -1.0, true)
	draw_string(_name_font, middle + Vector2(-INNER, -4), title, HORIZONTAL_ALIGNMENT_CENTER, INNER * 2.0, 21, Color(tokens.text, eased))
	draw_multiline_string(_note_font, middle + Vector2(-INNER * 0.68, 16), note, HORIZONTAL_ALIGNMENT_CENTER, INNER * 1.36, 12, 3, Color(tokens.text_dim, eased))

func _part(middle: Vector2, inner: float, outer: float, from: float, to: float) -> PackedVector2Array:
	const STEPS := 28
	var out := PackedVector2Array()
	for k in STEPS + 1: out.append(middle + Vector2.from_angle(lerpf(from, to, k / float(STEPS))) * outer)
	for k in STEPS + 1: out.append(middle + Vector2.from_angle(lerpf(to, from, k / float(STEPS))) * inner)
	return out
