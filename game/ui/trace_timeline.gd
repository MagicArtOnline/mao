extends VBoxContainer
## The trace as a timeline: a heading per beat, then what happened in it, each line with an icon for its kind (applied,
## refused, read, decided, note). The lines come from the workbench ready-made; nothing is judged here.
const Text = preload("res://scripts/workbench_text.gd")
const Icons = preload("res://ui/icons.gd")
const ThemeBuilder = preload("res://ui/theme_builder.gd")
## The view keeps the newest lines only; the workbench's own trace_lines keep all of them.
const MAX_ROWS := 160
const ICONS := {"ok": "ok", "refused": "refused", "read": "read", "decision": "when", "info": "info"}
var tokens
var _beat := -1
var _lines := PackedStringArray()

func _init(ui_tokens) -> void:
	tokens = ui_tokens
	name = "trace"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 3)
	clear()

func clear() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_beat = -1
	_lines = PackedStringArray()
	var empty := Label.new()
	empty.text = Text.t("trace_empty")
	empty.theme_type_variation = "DimLabel"
	add_child(empty)

## items: [{beat, kind, node, body, line}] (spell_workbench.gd trace_items).
func append(items: Array) -> void:
	if items.is_empty(): return
	if _lines.is_empty(): get_child(0).queue_free()
	for item in items:
		_lines.append(item.line)
		if item.beat != _beat:
			_beat = item.beat
			add_child(_heading(_beat))
		add_child(_row(item))
	while get_child_count() > MAX_ROWS:
		var oldest := get_child(0)
		remove_child(oldest)
		oldest.queue_free()

func text() -> String:
	return "\n".join(_lines)

func _heading(beat: int) -> Control:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = Text.t("trace_beat", [beat])
	label.theme_type_variation = "CapsLabel"
	row.add_child(label)
	var rule := HSeparator.new()
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule.modulate = Color(tokens.accent, 0.35)
	row.add_child(rule)
	return row

func _row(item: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var icon := TextureRect.new()
	icon.texture = Icons.get_icon(ICONS.get(item.kind, "info"), 15, 2.2)
	icon.stretch_mode = TextureRect.STRETCH_KEEP
	icon.modulate = {"ok": tokens.good, "refused": tokens.refused}.get(item.kind, tokens.text_dim)
	row.add_child(icon)
	if item.node != "":
		var step := Label.new()
		step.text = item.node
		step.theme_type_variation = "DimLabel"
		step.custom_minimum_size.x = 38
		step.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(step)
	var label := Label.new()
	label.text = item.body
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", 13)
	row.add_child(label)
	return row
