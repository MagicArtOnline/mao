extends "res://shell/menu_page.gd"
## Every key of the game, grouped as on the F1 page, and the place to change them. Choosing a key that is taken swaps the two.
const Controls = preload("res://scripts/controls.gd")
const HelpPanel = preload("res://ui/help_panel.gd")
const KeyCap = preload("res://ui/key_cap.gd")
const KEY_WIDTH := 132.0

signal keys_changed
## The buttons, by action.
var keys := {}
## The action that waits for its new key, "" when none does.
var waiting := ""
var _note: Label
## A modifier that went down alone: it becomes the key when it comes up alone.
var _held := 0

func _init(ui_tokens) -> void:
	super(ui_tokens)
	name = "controls"
	shade()
	var parts := sheet(Text.t("menu_controls"))
	for groups in HelpPanel.COLUMNS:
		for group in groups:
			label(parts[0], Text.t(group[0]), "CapsLabel")
			for row in group[1]: _row(parts[0], row[0], row[1])
	_note = label(parts[1].get_parent(), Text.t("keys_hint"), "HintLabel", true)
	_note.get_parent().move_child(_note, 2)
	button(parts[1], Text.t("menu_defaults"), _defaults)
	back_button(parts[1])

func _row(parent: Control, text_key: String, actions: Array) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	parent.add_child(line)
	label(line, Text.t(text_key)).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if actions.is_empty(): label(line, Text.t("help_mouse"), "DimLabel")
	for action in actions:
		if not Controls.BINDINGS.has(action): line.add_child(KeyCap.new(tokens, "", action))
		elif not Controls.can_rebind(action): line.add_child(KeyCap.new(tokens, Controls.label(action)))
		else:
			var change := button(line, Controls.label(action), wait_for.bind(action))
			change.custom_minimum_size.x = KEY_WIDTH / minf(actions.size(), 2.0)
			change.tooltip_text = Text.t("keys_change", [_what(action)])
			keys[action] = change
			if first == null: first = change

func wait_for(action: String) -> void:
	waiting = action
	_held = 0
	keys[action].text = Text.t("keys_press")
	_say(Text.t("keys_waiting", [_what(action)]))

func _input(event: InputEvent) -> void:
	if waiting == "" or not is_visible_in_tree(): return
	if event is InputEventMouseButton and event.pressed:
		_stop(Text.t("keys_kept"))
		get_viewport().set_input_as_handled()
	if not event is InputEventKey or event.is_echo(): return
	get_viewport().set_input_as_handled()
	var row := Controls.row_of(event)
	if event.pressed and row.key in Controls.MODIFIER_KEYS: _held = row.key
	elif event.pressed: _take(row)
	elif _held != 0 and row.key == _held: _take({"key": _held})

func _take(row: Dictionary) -> void:
	if row.key == KEY_ESCAPE: return _stop(Text.t("keys_kept"))
	if not Controls.allowed(row): return _say(Text.t("keys_reserved"))
	var action := waiting
	var other := Controls.rebind(action, row)
	_stop(Text.t("keys_done", [_what(action), Controls.label(action)]) if other == "" else Text.t("keys_swapped", [_what(action), Controls.label(action), _what(other), Controls.label(other)]))
	keys_changed.emit()

func _stop(note: String) -> void:
	waiting = ""
	_show_keys()
	_say(note)

func _defaults() -> void:
	Controls.reset_keys()
	_stop(Text.t("keys_defaults"))
	keys_changed.emit()

func _show_keys() -> void:
	for action in keys: keys[action].text = Controls.label(action)

func _say(text: String) -> void:
	_note.text = text

static func _what(action: String) -> String:
	return Controls.BINDINGS[action].what

func back() -> void:
	if waiting != "": _stop(Text.t("keys_kept"))
	else: super()
