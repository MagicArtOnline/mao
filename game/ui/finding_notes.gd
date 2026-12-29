extends VBoxContainer
## Small notes at the side of the picture: something was done for the first time, and what it gave. Newest at the bottom, gone after a while.
## A note begins to show.
signal came
const Icons = preload("res://ui/icons.gd")
const ThemeBuilder = preload("res://ui/theme_builder.gd")
const Text = preload("res://scripts/workbench_text.gd")
const MOST := 3
const HOLD_SECONDS := 4.5
const COME_SECONDS := 0.18
const WIDTH := 200.0
var tokens

func _init(ui_tokens) -> void:
	tokens = ui_tokens
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_END
	add_theme_constant_override("separation", 4)

func push(icon: String, caption: String, title: String, experience: int) -> void:
	while get_child_count() >= MOST: _drop(get_child(0))
	var note := _make(icon, caption, title, experience)
	add_child(note)
	note.modulate.a = 0.0
	var tween := note.create_tween()
	tween.tween_property(note, "modulate:a", 1.0, COME_SECONDS)
	tween.tween_interval(HOLD_SECONDS)
	tween.tween_property(note, "modulate:a", 0.0, 0.6)
	tween.tween_callback(note.queue_free)
	came.emit()

func clear() -> void:
	for note in get_children(): _drop(note)

func _drop(note: Node) -> void:
	remove_child(note)
	note.queue_free()

func _make(icon: String, caption: String, title: String, experience: int) -> Control:
	var note := HBoxContainer.new()
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note.custom_minimum_size = Vector2(WIDTH, 46)
	note.add_theme_constant_override("separation", 12)
	note.draw.connect(_draw_ground.bind(note))
	var picture := TextureRect.new()
	picture.texture = Icons.get_icon(icon, 26, tokens.icon_stroke)
	picture.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	picture.custom_minimum_size.x = 46
	picture.modulate = tokens.accent
	note.add_child(picture)
	var words := VBoxContainer.new()
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", -2)
	note.add_child(words)
	# what it gave stands beside the small words, so the note stays short and clear of the figure
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	words.add_child(top)
	var small := Label.new()
	small.text = caption
	small.theme_type_variation = "SmallLabel"
	top.add_child(small)
	var large := Label.new()
	large.text = title
	large.add_theme_font_override("font", ThemeBuilder.display())
	large.add_theme_font_size_override("font_size", 19)
	words.add_child(large)
	var gain := Label.new()
	gain.text = Text.t("gain", [experience])
	gain.add_theme_font_override("font", ThemeBuilder.display())
	gain.add_theme_font_size_override("font_size", 17)
	gain.add_theme_color_override("font_color", tokens.accent)
	top.add_child(gain)
	return note

## A shadow that thins out to the right instead of a box, so the note lies on the picture and does not cover it.
func _draw_ground(note: Control) -> void:
	var dark := Color(tokens.ink, 0.78)
	var clear_ink := Color(tokens.ink, 0.0)
	var s := note.size
	note.draw_polygon([Vector2.ZERO, Vector2(s.x * 1.25, 0), Vector2(s.x * 1.25, s.y), Vector2(0, s.y)], [dark, clear_ink, clear_ink, dark])
	note.draw_rect(Rect2(0, 0, 2, s.y), tokens.accent)
