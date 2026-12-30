extends Button
## One place of the bag: the picture of the thing, how many there are, the key of its quick slot and whether it is in the hand. An empty
## place is a faint corner mark. It can be dragged onto another place.
const Pictures = preload("res://ui/item_pictures.gd")
const ThemeBuilder = preload("res://ui/theme_builder.gd")
const SIDE := 84.0
const PICTURE := 68.0
## A place was dropped on this one.
signal dropped(from: int, onto: int)
var tokens
var place := -1
var kind := ""
var count := 0
## The key of the quick slot it is on, or "".
var quick_key := ""
var in_hand := false

func _init(ui_tokens, at: int, row: Dictionary = {}) -> void:
	tokens = ui_tokens
	place = at
	custom_minimum_size = Vector2(SIDE, SIDE)
	flat = true
	toggle_mode = true
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]: add_theme_stylebox_override(state, StyleBoxEmpty.new())
	if row.is_empty():
		disabled = true
		focus_mode = Control.FOCUS_NONE
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		return
	kind = row.kind
	count = row.count
	for changed in [focus_entered, focus_exited, mouse_entered, mouse_exited]: changed.connect(queue_redraw)

func _draw() -> void:
	var r := Rect2(Vector2.ONE, size - Vector2.ONE * 2.0)
	if disabled:
		draw_rect(r, Color(tokens.text, 0.022))
		return
	draw_rect(r, Color(tokens.accent, 0.15) if button_pressed else Color(tokens.text, 0.10 if is_hovered() else 0.05))
	if button_pressed: draw_rect(Rect2(r.position + Vector2(0, r.size.y - 3), Vector2(r.size.x, 3)), tokens.accent)
	if has_focus(): draw_rect(r, Color(tokens.accent, 0.95), false, 2.0)
	var grown := PICTURE + (4.0 if is_hovered() or has_focus() else 0.0)
	draw_texture_rect(Pictures.of(kind), Rect2((size - Vector2.ONE * grown) * 0.5 - Vector2(0, 2), Vector2.ONE * grown), false)
	var font := ThemeBuilder.font(0.5)
	if count > 1: _write(font, str(count), Vector2(size.x - 7, size.y - 9), true)
	if quick_key != "": _write(font, quick_key, Vector2(8, 18), false, tokens.accent)
	if in_hand: draw_texture_rect(preload("res://ui/icons.gd").get_icon("hand", 16, tokens.icon_stroke), Rect2(size.x - 22, 6, 16, 16), false, tokens.accent)

func _write(font: Font, text: String, at: Vector2, from_right: bool, color: Color = tokens.text) -> void:
	if from_right: at.x -= font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 6, Color(tokens.desk, 0.9))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, color)

func _get_drag_data(_at: Vector2) -> Variant:
	var picture := TextureRect.new()
	picture.texture = Pictures.of(kind)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.size = Vector2.ONE * PICTURE
	picture.position = -picture.size * 0.5
	var holder := Control.new()
	holder.add_child(picture)
	set_drag_preview(holder)
	return {"bag_place": place}

func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has("bag_place") and data.bag_place != place

func _drop_data(_at: Vector2, data: Variant) -> void:
	dropped.emit(data.bag_place, place)
