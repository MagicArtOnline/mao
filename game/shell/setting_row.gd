extends HBoxContainer
## One setting: its name and what it does on the left, the control for it on the right. The name lights up while the control has the focus.
const Text = preload("res://scripts/workbench_text.gd")
const Book = preload("res://shell/settings_book.gd")
const CONTROL := Vector2(210, 34)
const VALUE_WIDTH := 58.0

var id: String
var book
## The CheckButton, OptionButton or HSlider.
var control: Control
var _title := Label.new()
var _value: Label
var _tokens

func _init(tokens, settings_book, setting: String) -> void:
	id = setting
	book = settings_book
	_tokens = tokens
	name = setting
	add_theme_constant_override("separation", 14)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(words)
	_title.text = Text.t("set_" + id)
	words.add_child(_title)
	var hint := Label.new()
	hint.text = Text.t("set_%s_hint" % id)
	hint.theme_type_variation = "HintLabel"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(hint)
	match Book.ROWS[id].kind:
		"toggle": _toggle()
		"choice": _choice()
		"range": _range()
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	control.focus_entered.connect(func() -> void: _title.add_theme_color_override("font_color", tokens.accent))
	control.focus_exited.connect(func() -> void: _title.remove_theme_color_override("font_color"))
	refresh()

func _place(what: Control) -> void:
	control = what
	control.custom_minimum_size = CONTROL
	add_child(control)

func _toggle() -> void:
	_place(CheckButton.new())
	control.toggled.connect(func(on: bool) -> void:
		book.set_value(id, on)
		refresh())

func _choice() -> void:
	_place(OptionButton.new())
	for option in Book.ROWS[id].options: control.add_item(Text.t(option[1], option[2] if option.size() > 2 else []))
	control.item_selected.connect(func(at: int) -> void: book.set_value(id, Book.ROWS[id].options[at][0]))

func _range() -> void:
	_value = Label.new()
	_value.custom_minimum_size.x = VALUE_WIDTH
	_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_value)
	_place(HSlider.new())
	control.custom_minimum_size.x -= VALUE_WIDTH + 14
	var ends := Book.limits(id)
	control.min_value = ends.x
	control.max_value = ends.y
	control.step = Book.ROWS[id].step
	control.value_changed.connect(func(to: float) -> void:
		book.set_value(id, to)
		refresh())

## Shows the value the book holds now.
func refresh() -> void:
	var value: Variant = book.value(id)
	var row: Dictionary = Book.ROWS[id]
	match row.kind:
		"toggle":
			control.set_pressed_no_signal(value)
			control.text = Text.t("set_on" if value else "set_off")
		"choice":
			for i in row.options.size():
				if row.options[i][0] == value: control.select(i)
		"range":
			control.set_value_no_signal(value)
			_value.text = row.show % (value * row.times if row.show.contains("f") else roundi(value * row.times))
