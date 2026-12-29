extends Control
## An object's name on a small paper tag, tied to it by a hairline, like a note pinned to a field sketch. The aimed object's
## tag also says whether it can be reached. The node sits at the object's point on screen; the tag hangs above it.
const ThemeBuilder = preload("res://ui/theme_builder.gd")
const Rules = preload("res://scripts/focus_rules.gd")
const LEADER := 22.0
var tokens
var title := ""
var note := ""
var _style: StyleBox
var _font: Font
var _wanted := false

func _init(ui_tokens, tag_title: String) -> void:
	tokens = ui_tokens
	title = tag_title
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.0
	_font = ThemeBuilder.font(0.45)
	_style = ThemeBuilder.plate(tokens, tokens.paper, tokens.paper_line, 0, 0)
	_style.shadow = 4

func show_at(at: Vector2, note_text: String) -> void:
	position = at.round()
	_wanted = true
	if note_text != note:
		note = note_text
		queue_redraw()

func fade_out() -> void:
	_wanted = false

func is_wanted() -> bool:
	return _wanted

func _process(delta: float) -> void:
	modulate.a = move_toward(modulate.a, float(_wanted), delta / (Rules.FADE_IN if _wanted else Rules.FADE_OUT))
	visible = modulate.a > 0.0 or _wanted

func _draw() -> void:
	var width := _font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	if note != "": width = maxf(width, _font.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x)
	var box := Vector2(ceilf(width) + 32, 40 if note != "" else 25)
	var rect := Rect2(Vector2(-box.x / 2.0, -LEADER - box.y).round(), box)
	draw_line(Vector2(0, -LEADER), Vector2.ZERO, Color(0, 0, 0, 0.4), 3.0, true)
	draw_line(Vector2(0, -LEADER), Vector2.ZERO, tokens.paper, 1.2, true)
	draw_circle(Vector2.ZERO, 2.6, tokens.paper, true, -1.0, true)
	draw_style_box(_style, rect)
	draw_circle(rect.position + Vector2(10, box.y / 2.0), 2.8, Color(tokens.ink, 0.85), true, -1.0, true)
	draw_arc(rect.position + Vector2(10, box.y / 2.0), 3.8, 0, TAU, 20, tokens.paper_line, 1.0, true)
	draw_string(_font, rect.position + Vector2(20, 17), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, tokens.paper_text)
	if note != "": draw_string(_font, rect.position + Vector2(20, 32), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, tokens.paper_dim)
