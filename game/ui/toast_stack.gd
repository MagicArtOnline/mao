extends VBoxContainer
## Short messages that say what just happened and fade. The kind picks an icon beside the words ("ok", "refused", "info").
## A repeat of the newest message counts up instead of stacking; at most MAX_SHOWN stay on screen.
const Icons = preload("res://ui/icons.gd")
const ThemeBuilder = preload("res://ui/theme_builder.gd")
const MAX_SHOWN := 3
const HOLD_SECONDS := 2.6
const MAX_WIDTH := 520.0
var tokens
var last_text := ""
var last_kind := ""
var _repeats := 1

func _init(ui_tokens) -> void:
	tokens = ui_tokens
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 5)

func push(text: String, kind: String) -> void:
	var newest: Control = get_child(get_child_count() - 1) if get_child_count() > 0 else null
	if newest != null and text == last_text and kind == last_kind:
		_repeats += 1
		newest.find_child("count", true, false).text = "\u00d7%d" % _repeats
		_animate(newest, 1.0)
		return
	last_text = text
	last_kind = kind
	_repeats = 1
	while get_child_count() >= MAX_SHOWN:
		var oldest := get_child(0)
		remove_child(oldest)
		oldest.queue_free()
	var toast := _make(text, kind)
	add_child(toast)
	_animate(toast, 0.0)

func _make(text: String, kind: String) -> Control:
	var tint: Color = {"ok": tokens.good, "refused": tokens.refused}.get(kind, tokens.accent)
	var toast := PanelContainer.new()
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var plate := ThemeBuilder.plate(tokens, tokens.ink, Color(tint, 0.8 if kind == "refused" else 0.4), 12, 6)
	plate.shadow = 4
	toast.add_theme_stylebox_override("panel", plate)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	toast.add_child(row)
	var icon := TextureRect.new()
	icon.texture = Icons.get_icon(kind, 17, 2.2)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	icon.modulate = tint
	row.add_child(icon)
	var label := Label.new()
	label.text = text
	if get_theme_default_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x > MAX_WIDTH:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = MAX_WIDTH
	label.add_theme_font_size_override("font_size", 15)
	row.add_child(label)
	var count := Label.new()
	count.name = "count"
	count.theme_type_variation = "DimLabel"
	row.add_child(count)
	return toast

func _animate(toast: Control, from: float) -> void:
	if toast.has_meta("tween"): (toast.get_meta("tween") as Tween).kill()
	toast.modulate.a = from
	var tween := toast.create_tween()
	toast.set_meta("tween", tween)
	tween.tween_property(toast, "modulate:a", 1.0, 0.12)
	tween.tween_interval(HOLD_SECONDS)
	tween.tween_property(toast, "modulate:a", 0.0, 0.5)
	tween.tween_callback(toast.queue_free)
