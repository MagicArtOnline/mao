extends Control
## One action slot. At rest it is an ink plate with a pen-line icon and its key cap. Selected, it opens into a paper label
## with the action's name, so the choice shows by shape, lightness and word. Unavailable (only when the lab's own data proves
## it) it fades, its frame breaks into dashes and a stroke crosses it.
const Icons = preload("res://ui/icons.gd")
const KeyCap = preload("res://ui/key_cap.gd")
const ThemeBuilder = preload("res://ui/theme_builder.gd")
const SIDE := 52.0
const ICON := 28.0
var tokens
var icon := ""
var title := ""
var selected := false
var available := true
var _ink: StyleBox
var _paper: StyleBox
var _broken: StyleBox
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
	_ink = ThemeBuilder.plate(tokens, tokens.ink, Color(tokens.line, 0.75), 0, 0)
	_ink.shadow = 5
	_broken = ThemeBuilder.plate(tokens, Color(tokens.ink, tokens.ink.a * 0.75), Color(0, 0, 0, 0), 0, 0)
	_paper = ThemeBuilder.plate(tokens, tokens.paper, tokens.accent, 0, 0)
	_paper.line_width = 2.0
	_paper.shadow = 7
	_paper.ticks = Color(tokens.paper_line, 0.9)
	_font = ThemeBuilder.font(0.5)
	set_key(key)

## The key under the slot; the player can change it while the slot is on screen.
func set_key(key: String) -> void:
	if _cap != null: _cap.queue_free()
	_cap = KeyCap.new(tokens, key)
	add_child(_cap)
	_cap.position = Vector2((SIDE - _cap.size.x) / 2.0, SIDE - 9)

func open_width() -> float:
	return SIDE + _font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 10

func set_state(is_selected: bool, is_available: bool) -> void:
	if is_available != available:
		available = is_available
		queue_redraw()
	if is_selected == selected: return
	selected = is_selected
	queue_redraw()
	var width := open_width() if selected else SIDE
	if _tween != null: _tween.kill()
	if not is_inside_tree():
		custom_minimum_size.x = width
		return
	_tween = create_tween()
	_tween.tween_property(self, "custom_minimum_size:x", width, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _draw_icon(tint: Color) -> void:
	draw_texture_rect(Icons.get_icon(icon, ICON, tokens.icon_stroke), Rect2((SIDE - ICON) / 2.0, 9, ICON, ICON), false, tint)

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var ink: Color = tokens.paper_text if selected else tokens.text
	draw_style_box(_paper if selected else (_ink if available else _broken), r)
	var fade := 1.0 if available else 0.45
	_draw_icon(Color(ink, fade))
	if selected and size.x > SIDE + 14:
		draw_string(_font, Vector2(SIDE - 4, 29), title, HORIZONTAL_ALIGNMENT_LEFT, size.x - SIDE + 2, 16, Color(ink, 1.0 if available else 0.7))
	if not available:
		if not selected:
			for side in [[Vector2(0, 0), Vector2(1, 0)], [Vector2(1, 0), Vector2(1, 1)], [Vector2(1, 1), Vector2(0, 1)], [Vector2(0, 1), Vector2(0, 0)]]:
				draw_dashed_line(side[0] * size, side[1] * size, Color(tokens.text_dim, 0.8), 1.0, 5.0)
		draw_line(Vector2(12, 40), Vector2(SIDE - 12, 8), tokens.refused_paper if selected else tokens.refused, 2.0, true)
