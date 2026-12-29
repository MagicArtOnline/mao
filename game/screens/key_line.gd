extends HBoxContainer
## The line at the bottom of the game screen: what the keys do now, the way out always last and at the right.
const KeyCap = preload("res://ui/key_cap.gd")
var tokens

func _init(ui_tokens) -> void:
	tokens = ui_tokens
	custom_minimum_size.y = 28
	add_theme_constant_override("separation", 8)

func show_keys(own: Array, out: Array) -> void:
	for child in get_children(): child.free()
	for hint in own: _add(hint)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(gap)
	for hint in out: _add(hint)

func _add(hint: Dictionary) -> void:
	add_child(KeyCap.new(tokens, hint.get("key", ""), hint.get("icon", "")))
	var label := Label.new()
	label.text = hint.text + "    "
	label.theme_type_variation = "HintLabel"
	add_child(label)
