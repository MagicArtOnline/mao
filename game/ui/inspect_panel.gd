extends Control
## What a close look tells about one thing, on an ink plate beside it and tied to it by a hairline. It prints the facts it is handed
## (scripts/inspect.gd) and nothing else: the warmth as one of three steps, how and when it was felt, and plainly what is not known.
const Icons = preload("res://ui/icons.gd")
const KeyPrompts = preload("res://ui/key_prompts.gd")
const Text = preload("res://scripts/workbench_text.gd")
const ThemeBuilder = preload("res://ui/theme_builder.gd")
const BANDS := ["cool", "warm", "hot"]
const BAND_COLORS := {"cool": Color("#8fb4c9"), "warm": Color("#e2a45c"), "hot": Color("#f0693a")}
const WIDTH := 264.0
const GAP := 46.0
const EDGE := 24.0

var tokens
var plate := PanelContainer.new()
var _rows := VBoxContainer.new()
var _when: Label
var _beat := 0
var _tie := Vector2.ZERO
var _right := true
var _shown := 0.0

func _init(ui_tokens) -> void:
	tokens = ui_tokens
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_theme_stylebox_override("panel", ThemeBuilder.framed(tokens, 18.0))
	plate.custom_minimum_size.x = WIDTH
	add_child(plate)
	_rows.add_theme_constant_override("separation", 6)
	plate.add_child(_rows)

## facts: {title, material, band ("" unknown), reason, beat, unknown: [text keys]}
func show_facts(facts: Dictionary) -> void:
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	_beat = facts.beat
	_say(facts.title, "TitleLabel")
	_pair(Text.t("inspect_material"), facts.material)
	_rule()
	_say(Text.t("inspect_warmth"), "CapsLabel")
	_rows.add_child(_Scale.new(tokens, facts.band))
	if facts.band == "":
		_say(facts.reason, "", tokens.refused)
		_when = null
	else:
		_pair(Text.t("inspect_sensed"), Text.t("inspect_by_touch"))
		_when = _pair(Text.t("inspect_when"), "")
		_tell_when(0.0)
	_rule()
	_say(Text.t("inspect_unknown"), "CapsLabel")
	_say(", ".join(PackedStringArray(facts.unknown.map(func(key: String) -> String: return Text.t(key)))), "DimLabel")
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
	elif node is _Scale: out.append(node.word())
	for child in node.get_children(): _collect(child, out)

func set_shown(amount: float) -> void:
	_shown = amount
	visible = amount > 0.0
	modulate.a = smoothstep(0.25, 1.0, amount)

## Puts the plate beside the outline of the thing (points on the screen); age is the seconds since the reading.
func place(outline: PackedVector2Array, age: float) -> void:
	_tell_when(age)
	if outline.is_empty(): return
	var box := Rect2(outline[0], Vector2.ZERO)
	for p in outline: box = box.expand(p)
	_right = box.end.x + GAP + plate.size.x + EDGE <= size.x or box.position.x < size.x - box.end.x
	var x := box.end.x + GAP if _right else box.position.x - GAP - plate.size.x
	# it slides the last few pixels into place as the view leans in
	x += (1.0 - _shown) * (18.0 if _right else -18.0)
	plate.position = Vector2(clampf(x, EDGE, maxf(size.x - plate.size.x - EDGE, EDGE)), clampf(box.get_center().y - plate.size.y * 0.5, EDGE, maxf(size.y - plate.size.y - EDGE, EDGE))).round()
	_tie = Vector2(lerpf(box.get_center().x, box.end.x if _right else box.position.x, 0.72), box.get_center().y - box.size.y * 0.12)
	queue_redraw()

func _draw() -> void:
	var from := plate.position + Vector2(0.0 if _right else plate.size.x, 34.0)
	var elbow := Vector2(from.x + (-16.0 if _right else 16.0), from.y)
	for pass_ in [[Color(0, 0, 0, 0.45), 3.5], [tokens.accent, 1.3]]:
		draw_polyline(PackedVector2Array([from, elbow, _tie]), pass_[0], pass_[1], true)
	draw_circle(_tie, 3.2, tokens.accent, true, -1.0, true)
	draw_arc(_tie, 7.0, 0.0, TAU, 32, Color(tokens.accent, 0.6), 1.2, true)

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
	label.custom_minimum_size.x = WIDTH - 36.0
	_rows.add_child(label)
	return label

func _pair(name_text: String, value: String) -> Label:
	var row := HBoxContainer.new()
	var left := Label.new()
	left.text = name_text
	left.theme_type_variation = "DimLabel"
	left.custom_minimum_size.x = 74
	row.add_child(left)
	var right := Label.new()
	right.text = value
	row.add_child(right)
	_rows.add_child(row)
	return right

func _rule() -> void:
	var line := ColorRect.new()
	line.color = Color(tokens.line, 0.45)
	line.custom_minimum_size.y = 1
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.add_child(line)

## Three steps from cool to hot; the one that was felt is filled and named. Unknown fills none of them.
class _Scale extends Control:
	var tokens
	var band := ""

	func _init(ui_tokens, felt: String) -> void:
		tokens = ui_tokens
		band = felt
		custom_minimum_size = Vector2(WIDTH - 36.0, 34)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func word() -> String:
		return Text.t("band_" + band) if band != "" else Text.t("inspect_not_felt")

	func _draw() -> void:
		var font := ThemeBuilder.font(0.45)
		if band == "":
			draw_string(font, Vector2(0, 14), word(), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, tokens.text)
		var step := (size.x - 8.0) / BANDS.size()
		for i in BANDS.size():
			var on: bool = BANDS[i] == band
			var at := Rect2(i * (step + 4.0), 20.0 if not on else 18.0, step, 6.0 if not on else 10.0)
			draw_rect(at, BAND_COLORS[BANDS[i]] if on else Color(tokens.text_dim, 0.22))
			if on: draw_string(font, Vector2(at.position.x, 13), word().capitalize(), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, tokens.text)
