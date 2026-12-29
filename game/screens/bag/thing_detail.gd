extends VBoxContainer
## The right side of the bag page: the chosen thing turning, what it is, weighs and feels like, and what can be done with it. It asks for
## things to be done through its signals and changes nothing itself.
const Text = preload("res://scripts/workbench_text.gd")
const Controls = preload("res://scripts/controls.gd")
const Icons = preload("res://ui/icons.gd")
const Belongings = preload("res://adapters/belongings.gd")
const WarmthScale = preload("res://ui/warmth_scale.gd")
const ThingView = preload("res://screens/bag/thing_view.gd")
const VIEW := Vector2i(300, 136)
const WIDTH := 392.0
const QUICK_KEYS := [Controls.QUICK_1, Controls.QUICK_2]

signal put_down(amount: int)
signal split_off(amount: int)
signal hold(kind: String)
signal draw_mana
signal set_quick(slot: int)
var tokens
var view: ThingView
var amount := 1
var _most := 1
var _kind := ""
var _title: Label
var _under: Label
var _facts := HFlowContainer.new()
var _about: Label
var _amount_row := HBoxContainer.new()
var _amount: Label
var _split: Button
var _quick_row := HBoxContainer.new()
var _quick: Array[Button] = []
var _main: Button
var _down: Button
var _why: Label

func _init(ui_tokens, still: bool) -> void:
	tokens = ui_tokens
	add_theme_constant_override("separation", 10)
	# what there is to read gives way in a small window, what can be done stays in sight
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	var reading := VBoxContainer.new()
	reading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reading.add_theme_constant_override("separation", 4)
	reading.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(reading)
	view = ThingView.new(VIEW, still)
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	reading.add_child(view)
	var head := HBoxContainer.new()
	reading.add_child(head)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 2)
	head.add_child(names)
	_title = _label(names, "HeadingLabel")
	_under = _label(names, "HintLabel")
	_build_quick(head)
	_space(reading, 4)
	_facts.add_theme_constant_override("h_separation", 26)
	reading.add_child(_facts)
	_space(reading, 2)
	_about = _label(reading, "BodyLabel", true)
	_why = _label(self, "HintLabel", true)
	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", 10)
	actions.add_theme_constant_override("v_separation", 8)
	add_child(actions)
	_main = _button(actions, "", "PrimaryButton", _do_main)
	_down = _button(actions, Text.t("bag_put_down"), "", func() -> void: put_down.emit(amount))
	_build_amount(actions)

func _build_amount(parent: Node) -> void:
	_amount_row.add_theme_constant_override("separation", 6)
	parent.add_child(_amount_row)
	var less := _button(_amount_row, "\u2212", "", func() -> void: set_amount(amount - 1))
	less.tooltip_text = Text.t("bag_less")
	_amount = _label(_amount_row, "ValueLabel")
	_amount.custom_minimum_size.x = 52
	_amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var more := _button(_amount_row, "+", "", func() -> void: set_amount(amount + 1))
	more.tooltip_text = Text.t("bag_more")
	for one: Button in [less, more]: one.custom_minimum_size.x = 38
	_split = _button(_amount_row, Text.t("bag_split"), "", func() -> void: split_off.emit(amount))

func _build_quick(parent: Node) -> void:
	_quick_row.add_theme_constant_override("separation", 6)
	_quick_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quick_row.alignment = BoxContainer.ALIGNMENT_END
	_quick_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(_quick_row)
	_label(_quick_row, "HintLabel").text = Text.t("bag_quick")
	for i in QUICK_KEYS.size():
		var one := _button(_quick_row, Controls.label(QUICK_KEYS[i]), "RowButton", func() -> void: set_quick.emit(i))
		one.toggle_mode = true
		one.tooltip_text = Text.t("bag_quick_hint", [i + 1])
		_quick.append(one)

## row: a place of the bag. state: {hand, quick, knows, band, splinter_mana, why_not_down}. room: a free place is left, so it can be split.
func show_row(row: Dictionary, look: RefCounted, state: Dictionary) -> void:
	visible = not row.is_empty()
	if row.is_empty(): return
	var fresh: bool = row.kind != _kind
	if fresh or view.stage.get_child_count() < 5: view.stage.show_thing(look, row.kind if row.kind != "" else "unknown", true)
	_kind = row.kind
	var known: Dictionary = Belongings.kind(row.kind)
	_title.text = Text.t(known.name_key) if not known.is_empty() else Text.t("item_unknown")
	_under.text = Text.t("bag_in_hand") if state.hand == row.kind and row.kind != "" else (Text.t("bag_pieces", [row.count]) if row.count > 1 else Text.t("bag_" + known.category.to_lower()) if not known.is_empty() else "")
	_show_facts(row, known, state)
	_about.text = _words(row.kind, state)
	_most = row.count
	set_amount(1 if fresh else amount)
	_amount_row.visible = row.count > 1 and not known.is_empty()
	_split.disabled = not state.room
	var quick_use: bool = Belongings.can(row.kind, "throw") or Belongings.can(row.kind, "draw")
	_quick_row.visible = quick_use
	for i in _quick.size(): _quick[i].set_pressed_no_signal(state.quick[i] == row.kind)
	var tool: bool = Belongings.can(row.kind, "dig") or Belongings.can(row.kind, "light")
	_main.visible = tool or Belongings.can(row.kind, "draw")
	if tool: _main.text = Text.t("bag_put_away" if state.hand == row.kind else "bag_take")
	else: _main.text = Text.t("bag_draw")
	_down.visible = not known.is_empty()
	_down.disabled = state.why_not_down != ""
	_why.text = state.why_not_down
	_why.visible = _why.text != "" and _down.visible

func _words(kind: String, state: Dictionary) -> String:
	if kind == "": return Text.t("bag_unknown")
	var about := Text.t("about_" + kind, [state.splinter_mana]) if kind == "splinter" else Text.t("about_" + kind)
	return about if state.knows else about + " " + Text.t("bag_read_it")

func _show_facts(row: Dictionary, known: Dictionary, state: Dictionary) -> void:
	for old in _facts.get_children():
		_facts.remove_child(old)
		old.queue_free()
	if known.is_empty(): return
	_fact("bag_weighs", weight(row.grams), Text.t("bag_each", [weight(known.grams)]) if row.count > 1 else "")
	_fact("bag_made_of", Text.t("material_" + known.material).capitalize() if state.knows else Text.t("bag_not_read"), "", not state.knows)
	var warmth := _column("bag_warmth")
	warmth.add_child(WarmthScale.new(tokens, state.band, 116.0))

func _fact(caption: String, value: String, more: String, faint := false) -> void:
	var column := _column(caption)
	var label := _label(column, "ValueLabel")
	label.text = value
	if faint: label.add_theme_color_override("font_color", tokens.text_dim)
	if more != "": _label(column, "HintLabel").text = more

func _column(caption: String) -> VBoxContainer:
	var out := VBoxContainer.new()
	out.add_theme_constant_override("separation", 3)
	_facts.add_child(out)
	_label(out, "CapsLabel").text = Text.t(caption)
	return out

static func weight(grams: int) -> String:
	return "%d g" % grams if grams < 1000 else ("%.1f kg" % (grams / 1000.0)).replace(".0 kg", " kg")

func set_amount(now: int) -> void:
	amount = clampi(now, 1, _most)
	_amount.text = "%d / %d" % [amount, _most]

func _do_main() -> void:
	if Belongings.can(_kind, "draw"): draw_mana.emit()
	else: hold.emit(_kind)

func _label(parent: Node, role: String, wrap := false) -> Label:
	var out := Label.new()
	out.theme_type_variation = role
	if wrap: out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(out)
	return out

func _button(parent: Node, text: String, role: String, pressed: Callable) -> Button:
	var out := Button.new()
	out.text = text
	out.theme_type_variation = role
	out.pressed.connect(pressed)
	parent.add_child(out)
	return out

func _space(parent: Node, height: float) -> void:
	var out := Control.new()
	out.custom_minimum_size.y = height
	parent.add_child(out)
