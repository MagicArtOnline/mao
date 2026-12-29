extends "res://ui/spell_slot.gd"
## A slot that holds a thing: the same plate and key cap as an action's, with the picture of the thing and how many there are.
const Pictures = preload("res://ui/item_pictures.gd")
const PICTURE := 44.0
var kind := ""
var count := 0
## What an empty slot shows instead of a picture.
var _empty_icon := ""

func _init(ui_tokens, key: String, empty_icon: String) -> void:
	super(ui_tokens, empty_icon, key, "")
	_empty_icon = empty_icon

## count: how many are left; 1 or less is not written. A thing of which there is none stays, faded, until there is one again.
func hold(now: String, how_many: int) -> void:
	if now == kind and how_many == count: return
	kind = now
	count = how_many
	queue_redraw()

func _draw_icon(tint: Color) -> void:
	var picture := Pictures.of(kind) if kind != "" else null
	if picture == null:
		if _empty_icon != "": draw_texture_rect(Icons.get_icon(_empty_icon, ICON, tokens.icon_stroke), Rect2((SIDE - ICON) / 2.0, 9, ICON, ICON), false, Color(tint, tint.a * 0.55))
		return
	draw_texture_rect(picture, Rect2((SIDE - PICTURE) / 2.0, 1, PICTURE, PICTURE), false, Color(1, 1, 1, 1.0 if count > 0 else 0.35))
	if count > 1:
		var text := str(count)
		var at := Vector2(SIDE - 5 - _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x, 15)
		draw_string_outline(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 5, Color(tokens.ink, 0.95))
		draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, tokens.text)
