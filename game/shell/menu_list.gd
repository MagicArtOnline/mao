extends "res://shell/menu_page.gd"
## A page that is a column of entries on the left of a picture: the title and the pause menu.
const COLUMN := 300.0
const LEFT := 72

var column: VBoxContainer
## Entries by their text key.
var entries := {}

## A soft dark edge behind the column, so the words read over any picture.
func edge(share: float, strength: float) -> void:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(tokens.desk.darkened(0.4), strength))
	gradient.set_color(1, Color(tokens.desk.darkened(0.4), 0.0))
	var picture := GradientTexture2D.new()
	picture.gradient = gradient
	picture.fill_to = Vector2(share, 0)
	var rect := TextureRect.new()
	rect.texture = picture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fill(rect)

func start_column() -> void:
	var frame := MarginContainer.new()
	frame.add_theme_constant_override("margin_left", LEFT)
	for side in ["top", "bottom"]: frame.add_theme_constant_override("margin_" + side, MARGIN)
	fill(frame)
	column = box(frame, 2)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.custom_minimum_size.x = COLUMN

func entry(key: String, pressed: Callable, note: String = "") -> Button:
	var out := button(column, Text.t(key), pressed, MenuTheme.ENTRY)
	out.alignment = HORIZONTAL_ALIGNMENT_LEFT
	out.tooltip_text = note
	entries[key] = out
	if first == null: first = out
	return out

func gap(height: float) -> void:
	var space := Control.new()
	space.custom_minimum_size.y = height
	column.add_child(space)
