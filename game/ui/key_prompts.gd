extends PanelContainer
## A short row of "key: what it does now" on one ink strip. The caller says what applies at this moment; an empty list hides it.
const KeyCap = preload("res://ui/key_cap.gd")
const Rules = preload("res://scripts/focus_rules.gd")
const ThemeBuilder = preload("res://ui/theme_builder.gd")
var tokens
var _row := HBoxContainer.new()
var _shown: Array = []
## Whether the strip is coming (true) or going; it fades only for offer().
var _wanted := true

func _init(ui_tokens) -> void:
	tokens = ui_tokens
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", ThemeBuilder.plate(tokens, Color(tokens.ink, 0.72), Color(tokens.line, 0.35), 10, 5))
	_row.add_theme_constant_override("separation", 7)
	add_child(_row)
	visible = false

## The same strip, coming and going softly: an empty list lets the last one fade out.
func offer(prompts: Array) -> void:
	if prompts.is_empty(): _wanted = false
	else:
		if not visible: self_modulate.a = 0.0
		_wanted = true
		show_prompts(prompts)

func _process(delta: float) -> void:
	self_modulate.a = move_toward(self_modulate.a, float(_wanted), delta / (Rules.FADE_IN if _wanted else Rules.FADE_OUT))
	_row.modulate.a = self_modulate.a
	if not _wanted and self_modulate.a == 0.0 and visible: show_prompts([])

## prompts: [{key?: String, icon?: String, text: String}]. A prompt with neither key nor icon is plain advice.
func show_prompts(prompts: Array) -> void:
	if prompts == _shown: return
	_shown = prompts.duplicate(true)
	visible = not prompts.is_empty()
	for child in _row.get_children():
		_row.remove_child(child)
		child.queue_free()
	for i in prompts.size():
		var p: Dictionary = prompts[i]
		if i > 0:
			var gap := Control.new()
			gap.custom_minimum_size.x = 8
			_row.add_child(gap)
		if p.has("key") or p.has("icon"): _row.add_child(KeyCap.new(tokens, p.get("key", ""), p.get("icon", "")))
		var label := Label.new()
		label.text = p.text
		_row.add_child(label)
	reset_size()

## What it offers right now; a strip that is fading out offers nothing.
func texts() -> Array:
	return [] if not _wanted else _shown.map(func(p: Dictionary) -> String: return p.text)
