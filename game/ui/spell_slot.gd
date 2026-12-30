extends Control
## One action slot: a round of dark glass with a pen-line icon and its key. The chosen one is a lit paper round, a little larger, with
## the action's name over it, so the choice shows by size, lightness and word. Unavailable (only when the lab's own data proves
## it) it fades, its rim breaks into dashes and a stroke crosses it.
const Icons = preload("res://ui/icons.gd")
const KeyCap = preload("res://ui/key_cap.gd")
const ThemeBuilder = preload("res://ui/theme_builder.gd")
const SIDE := 54.0
const ICON := 28.0
## The chosen round is this much larger.
const GROWN := 1.14
const CHANGE_SECONDS := 0.14
var tokens
var icon := ""
var title := ""
var selected := false
var available := true
## 0 at rest, 1 chosen.
var _chosen := 0.0
var _font: Font
var _tween: Tween
var _cap: KeyCap

func _init(ui_tokens, icon_name: String, key: String, slot_title: String) -> void:
	tokens = ui_tokens
	icon = icon_name
	title = slot_title
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	custom_minimum_size = Vector2(SIDE, SIDE)
	_font = ThemeBuilder.display()
	set_key(key)

## The key under the slot; the player can change it while the slot is on screen.
func set_key(key: String) -> void:
	if _cap != null: _cap.queue_free()
	_cap = KeyCap.new(tokens, key)
	add_child(_cap)
	_cap.position = Vector2((SIDE - _cap.size.x) / 2.0, SIDE - 6)

func set_state(is_selected: bool, is_available: bool) -> void:
	if is_available != available:
		available = is_available
		queue_redraw()
	if is_selected == selected: return
	selected = is_selected
	if _tween != null: _tween.kill()
	if not is_inside_tree():
		_choose(float(selected))
		return
	_tween = create_tween()
	_tween.tween_method(_choose, _chosen, float(selected), CHANGE_SECONDS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _choose(share: float) -> void:
	_chosen = share
	queue_redraw()

func _draw() -> void:
	var middle := Vector2(SIDE, SIDE) * 0.5
	var reach := (SIDE * 0.5 - 2.0) * lerpf(1.0, GROWN, _chosen)
	var fade := 1.0 if available else 0.5
	for i in 4: draw_circle(middle + Vector2(0, 1), reach + 4.0 - i, Color(0, 0, 0, 0.06), true, -1.0, true)
	draw_circle(middle, reach, Color(tokens.ink, 0.72 * fade).lerp(tokens.paper_raised if available else tokens.paper, _chosen), true, -1.0, true)
	if available: draw_circle(middle, reach - 1.0, Color(tokens.text, 0.28).lerp(tokens.accent, _chosen), false, lerpf(1.2, 2.5, _chosen), true)
	else:
		for i in 12: draw_arc(middle, reach - 1.0, TAU * i / 12.0, TAU * (i + 0.55) / 12.0, 6, Color(tokens.text_dim, 0.8), 1.2, true)
	var ink: Color = tokens.text.lerp(tokens.paper_text, _chosen)
	_draw_icon(middle, Color(ink, fade))
	if not available: draw_line(middle + Vector2(-13, 13), middle + Vector2(13, -13), tokens.refused_paper if selected else tokens.refused, 2.0, true)
	if _chosen > 0.0:
		var wide := _font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		var at := Vector2(middle.x - wide * 0.5, -12)
		draw_string_outline(_font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 6, Color(tokens.ink, 0.75 * _chosen))
		draw_string(_font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(tokens.paper_raised, _chosen))

func _draw_icon(middle: Vector2, tint: Color) -> void:
	draw_texture_rect(Icons.get_icon(icon, ICON, tokens.icon_stroke), Rect2(middle - Vector2(ICON, ICON) * 0.5, Vector2(ICON, ICON)), false, tint)
