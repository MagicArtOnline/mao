extends "res://ui/spell_slot.gd"
## A slot that holds a thing: the same round and key cap as an action's, with the picture of the thing and how many there are.
const Pictures = preload("res://ui/item_pictures.gd")
const PICTURE := 44.0
## Dark iron and bark have to be told apart on the dark glass.
const LIFT := 1.25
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

func _draw_icon(middle: Vector2, tint: Color) -> void:
	var picture := Pictures.of(kind) if kind != "" else null
	if picture == null:
		if _empty_icon != "": draw_texture_rect(Icons.get_icon(_empty_icon, ICON, tokens.icon_stroke), Rect2(middle - Vector2(ICON, ICON) * 0.5, Vector2(ICON, ICON)), false, Color(tint, tint.a * 0.5))
		return
	draw_texture_rect(picture, Rect2(middle - Vector2(PICTURE, PICTURE) * 0.5, Vector2(PICTURE, PICTURE)), false, Color(LIFT, LIFT, LIFT, 1.0 if count > 0 else 0.35))
	if count > 1:
		var text := str(count)
		var font := ThemeBuilder.font(0.5)
		var at := Vector2(SIDE - 1 - font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x, 13)
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 5, Color(tokens.ink, 0.95))
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, tokens.text)
