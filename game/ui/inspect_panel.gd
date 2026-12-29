extends Control
## What a close look tells about one thing, on an ink plate beside it. Thin lines run from what it says to the part it speaks of: from the
## material to the surface, from the warmth to the place that was touched. It prints the facts it is handed (scripts/inspect.gd) and nothing
## else: the warmth as one of three steps, how and when it was felt, and plainly what is not known.
const KeyPrompts = preload("res://ui/key_prompts.gd")
const Text = preload("res://scripts/workbench_text.gd")
const ThemeBuilder = preload("res://ui/theme_builder.gd")
const WarmthScale = preload("res://ui/warmth_scale.gd")
const WIDTH := 272.0
const MARGIN := 18.0
const INNER := WIDTH - MARGIN * 2.0
const GAP := 58.0
const EDGE := 24.0
## How far the plate slides into place, how far a line runs level before it turns, and its weight.
const SLIDE := 18.0
const ELBOW := 20.0
const LINE := 1.3
const SHADE := Color(0, 0, 0, 0.5)

var tokens
var plate := PanelContainer.new()
var _rows := VBoxContainer.new()
var _when: Label
var _material_row: Control
var _warmth_row: Control
var _band := ""
var _beat := 0
var _touched := Vector2.INF
var _surface := Vector2.INF
var _right := true
var _shown := 0.0

func _init(ui_tokens) -> void:
	tokens = ui_tokens
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_theme_stylebox_override("panel", ThemeBuilder.framed(tokens, MARGIN))
	plate.custom_minimum_size.x = WIDTH
	add_child(plate)
	_rows.add_theme_constant_override("separation", 7)
	plate.add_child(_rows)

## facts: {title, material, band ("" unknown), reason, beat, unknown: [text keys]}
func show_facts(facts: Dictionary) -> void:
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	_beat = facts.beat
	_band = facts.band
	_say(facts.title, "TitleLabel")
	_material_row = _pair(Text.t("inspect_material"), facts.material).get_parent()
	_rule()
	_say(Text.t("inspect_warmth"), "CapsLabel")
	_warmth_row = WarmthScale.new(tokens, facts.band, INNER)
	_rows.add_child(_warmth_row)
	_when = null
	if facts.band == "": _say(facts.reason, "", tokens.refused)
	else:
		_pair(Text.t("inspect_sensed"), Text.t("inspect_by_touch"))
		_when = _pair(Text.t("inspect_when"), "")
		_tell_when(0.0)
	_rule()
	_say(Text.t("inspect_unknown"), "CapsLabel")
	for key: String in facts.unknown: _rows.add_child(_Open.new(tokens, Text.t(key)))
	var done := KeyPrompts.new(tokens)
	done.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	done.show_prompts([{"icon": "mouse_right", "text": Text.t("prompt_read_end")}])
	done.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_rows.add_child(done)
	plate.reset_size()

## Every word on the panel, for the tests and for anything that reads the screen aloud.
func words() -> String:
	var out: PackedStringArray = []
	_collect(_rows, out)
	return "\n".join(out)

func _collect(node: Node, out: PackedStringArray) -> void:
	if node is Label: out.append(node.text)
	elif node is WarmthScale: out.append(node.word())
	for child in node.get_children(): _collect(child, out)

func set_shown(amount: float) -> void:
	_shown = amount
	visible = amount > 0.0
	modulate.a = smoothstep(0.25, 1.0, amount)

## Puts the plate beside the outline of the thing; age is the seconds since the reading. touched and surface are the places on the screen the
## lines run to, Vector2.INF for none.
func place(outline: PackedVector2Array, age: float, touched: Vector2, surface: Vector2) -> void:
	_tell_when(age)
	_touched = touched
	_surface = surface
	if outline.is_empty(): return
	var box := around(outline)
	_right = stands_right(box)
	var x := box.end.x + GAP if _right else box.position.x - GAP - plate.size.x
	x += (1.0 - _shown) * (SLIDE if _right else -SLIDE)
	plate.position = Vector2(clampf(x, EDGE, maxf(size.x - plate.size.x - EDGE, EDGE)), clampf(box.get_center().y - plate.size.y * 0.5, EDGE, maxf(size.y - plate.size.y - EDGE, EDGE))).round()
	queue_redraw()

static func around(outline: PackedVector2Array) -> Rect2:
	var box := Rect2(outline[0], Vector2.ZERO)
	for p in outline: box = box.expand(p)
	return box

## Whether the plate finds its place to the right of a thing that takes this part of the screen.
func stands_right(box: Rect2) -> bool:
	return box.end.x + GAP + plate.size.x + EDGE <= size.x or box.position.x < size.x - box.end.x

func _draw() -> void:
	if _material_row != null: _line(_material_row, _surface, tokens.accent, false)
	if _warmth_row != null: _line(_warmth_row, _touched, WarmthScale.color(_band, tokens), _band == "")

## From the plate's edge at the height of a row, level first and then straight to a place on the thing. It grows as the panel comes.
func _line(row: Control, to: Vector2, tint: Color, broken: bool) -> void:
	if not to.is_finite() or plate.get_rect().has_point(to): return
	var y: float = plate.position.y + _rows.position.y + row.position.y + row.size.y * 0.5
	var from := Vector2(plate.position.x + (0.0 if _right else plate.size.x), y)
	var elbow := from + Vector2(-ELBOW if _right else ELBOW, 0)
	var end := elbow.lerp(to, _shown)
	for pass_ in [[SHADE, LINE + 2.2], [tint, LINE]]:
		draw_line(from, elbow, pass_[0], pass_[1], true)
		if broken: draw_dashed_line(elbow, end, pass_[0], pass_[1], 7.0, true, true)
		else: draw_line(elbow, end, pass_[0], pass_[1], true)
	draw_circle(end, 4.2, SHADE, true, -1.0, true)
	draw_circle(end, 2.8, tint, true, -1.0, true)

func _tell_when(age: float) -> void:
	if _when == null: return
	var text: String = Text.t("inspect_now", [_beat]) if age < 2.0 else Text.t("inspect_ago", [int(age), _beat])
	if _when.text != text: _when.text = text

func _say(text: String, role: String, tint: Color = Color(0, 0, 0, 0)) -> Label:
	var label := Label.new()
	label.text = text
	if role != "": label.theme_type_variation = role
	if tint.a > 0.0: label.add_theme_color_override("font_color", tint)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = INNER
	_rows.add_child(label)
	return label

func _pair(name_text: String, value: String) -> Label:
	var row := HBoxContainer.new()
	var left := Label.new()
	left.text = name_text
	left.theme_type_variation = "DimLabel"
	left.custom_minimum_size.x = 82
	row.add_child(left)
	var right := Label.new()
	right.text = value
	right.theme_type_variation = "StrongLabel"
	row.add_child(right)
	_rows.add_child(row)
	return right

func _rule() -> void:
	var line := ColorRect.new()
	line.color = Color(tokens.line, 0.45)
	line.custom_minimum_size.y = 1
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.add_child(line)

## One thing that is not known: its name after an empty, broken circle.
class _Open extends HBoxContainer:
	var tokens

	func _init(ui_tokens, text: String) -> void:
		tokens = ui_tokens
		add_theme_constant_override("separation", 0)
		var label := Label.new()
		label.text = text
		label.theme_type_variation = "DimLabel"
		var room := Control.new()
		room.custom_minimum_size.x = 18
		add_child(room)
		add_child(label)

	func _draw() -> void:
		for i in 4: draw_arc(Vector2(5, size.y * 0.5), 4.0, TAU * i / 4 + 0.3, TAU * (i + 1) / 4 - 0.3, 6, tokens.text_dim, 1.2, true)
