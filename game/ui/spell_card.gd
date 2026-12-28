extends PanelContainer
## One spell step as a paper card: a band in its category's colour with icon and name, its id and place in the serving order,
## its settings, then its inputs (joints on the left edge) and outputs (joints on the right). It edits nothing itself: every
## change goes to the workbench (spell_workbench.gd), which asks the model. Control names carry the node id, so tests and
## the focus restore can find them.
const Text = preload("res://scripts/workbench_text.gd")
const Icons = preload("res://ui/icons.gd")
const StepBook = preload("res://ui/step_book.gd")
const ThemeBuilder = preload("res://ui/theme_builder.gd")
const WIDTH := 206.0
const LABEL_WIDTH := 54.0
const JOINT := 4.0
var tokens
var bench
var node: Dictionary
var _joints := {}  # "in.<port>" or "out.<port>" -> [row, connected, needed]
var _paper: StyleBox
var _alarm: StyleBox
var _problem: TextureRect

func _init(workbench, paper_theme: Theme, data: Dictionary, params: Array, state: Dictionary) -> void:
	bench = workbench
	tokens = workbench.tokens
	node = data
	name = "card_" + node.id
	theme = paper_theme
	custom_minimum_size.x = WIDTH
	_paper = ThemeBuilder.plate(tokens, tokens.paper, tokens.paper_line, 0, 0)
	_paper.shadow = 5
	_alarm = ThemeBuilder.plate(tokens, tokens.paper, tokens.refused_paper, 0, 0)
	_alarm.line_width = 2.0
	_alarm.shadow = 5
	add_theme_stylebox_override("panel", _paper)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 0)
	add_child(page)
	page.add_child(_band())
	var margin := MarginContainer.new()
	for side in ["left", "right"]: margin.add_theme_constant_override("margin_" + side, 11)
	margin.add_theme_constant_override("margin_top", 5)
	margin.add_theme_constant_override("margin_bottom", 9)
	page.add_child(margin)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 5)
	margin.add_child(rows)
	rows.add_child(_identity(state))
	for spec in params: rows.add_child(_param_row(spec))
	for port in node.inputs: rows.add_child(_input_row(port, state))
	for port in node.outputs: rows.add_child(_output_row(port, state))

## Where the wire of a port meets the card, in the parent's coordinates.
func joint(side: String, port: String) -> Vector2:
	var entry: Array = _joints.get(side + "." + port, [])
	if entry.is_empty(): return position
	var row: Control = entry[0]
	var y: float = row.get_global_rect().get_center().y - get_global_rect().position.y
	return position + Vector2(0.0 if side == "in" else size.x, y)

## Marks the card as the place of the validator's complaint ("" clears it): thick rust frame, a warning sign and the words.
func set_problem(text: String) -> void:
	add_theme_stylebox_override("panel", _alarm if text != "" else _paper)
	_problem.visible = text != ""
	_problem.tooltip_text = text

func _draw() -> void:
	for key in _joints:
		var at: Vector2 = joint(key.get_slice(".", 0), key.get_slice(".", 1)) - position
		var missing: bool = _joints[key][2] and not _joints[key][1]
		draw_circle(at, JOINT + 1.5, tokens.refused_paper if missing else tokens.paper_line, true, -1.0, true)
		draw_circle(at, JOINT, tokens.accent if _joints[key][1] else tokens.paper, true, -1.0, true)

func _label(text: String, role: String = "") -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = role
	return label

func _icon_button(node_name: String, icon: String, hint: String, handler: Callable) -> Button:
	var b := Button.new()
	b.name = node_name
	b.theme_type_variation = "FlatButton"
	b.icon = Icons.get_icon(icon, 15, 2.2)
	b.tooltip_text = hint
	b.pressed.connect(handler)
	return b

func _band() -> Control:
	var band := PanelContainer.new()
	var plate := ThemeBuilder.plate(tokens, tokens.categories[StepBook.category(node.kind)], Color(0, 0, 0, 0), 9, 3)
	plate.lip = 0.3
	band.add_theme_stylebox_override("panel", plate)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	band.add_child(row)
	var icon := TextureRect.new()
	icon.texture = Icons.get_icon(StepBook.icon(node.kind), 20, tokens.icon_stroke)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	icon.modulate = tokens.paper_raised
	row.add_child(icon)
	var title := _label(StepBook.title(node.kind), "StrongLabel")
	title.name = "head_" + node.id
	title.add_theme_color_override("font_color", tokens.paper_raised)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	row.add_child(title)
	_problem = TextureRect.new()
	_problem.texture = Icons.get_icon("warning", 18, 2.0)
	_problem.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	_problem.modulate = tokens.paper_raised
	_problem.visible = false
	row.add_child(_problem)
	var remove := _icon_button("remove_" + node.id, "close", Text.t("remove"), bench._on_remove.bind(node.id))
	for state in ["normal", "hover", "focus", "pressed"]: remove.add_theme_color_override("icon_%s_color" % state, tokens.paper_raised)
	row.add_child(remove)
	return band

## The step's own id and kind, and for a consumer its place in the configuration order, which decides who is served first when
## mana is short. Moving it is a real edit of the spell (one undo step); where a card lies on the board never is.
func _identity(state: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	var id := _label("%s  %s" % [node.id, node.kind], "SmallLabel")
	id.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	id.clip_text = true
	id.tooltip_text = id.text
	id.mouse_filter = Control.MOUSE_FILTER_PASS
	var consumer := str(node.get("consumer", ""))
	if consumer == "":
		row.add_child(id)
		return row
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	column.add_child(id)
	column.add_child(row)
	var at := 0
	var total: int = state.order.size()
	for i in total:
		if state.order[i].consumer == consumer: at = i
	var place := _label(Text.t("order_label", [at + 1, total]))
	place.name = "order_" + node.id
	place.tooltip_text = Text.t("order_hint", [consumer])
	place.mouse_filter = Control.MOUSE_FILTER_PASS
	place.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(place)
	var up := _icon_button("order_up_" + node.id, "up", Text.t("order_up"), bench._on_order_move.bind(consumer, at - 1))
	up.disabled = at == 0
	row.add_child(up)
	var down := _icon_button("order_down_" + node.id, "down", Text.t("order_down"), bench._on_order_move.bind(consumer, at + 1))
	down.disabled = at == total - 1
	row.add_child(down)
	return column

func _row(text: String, hint: String, field: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := _label(text, "DimLabel")
	label.custom_minimum_size.x = LABEL_WIDTH
	label.clip_text = true
	label.tooltip_text = hint
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(label)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(field)
	return row

func _dropdown(node_name: String) -> OptionButton:
	var option := OptionButton.new()
	option.name = node_name
	option.fit_to_longest_item = false
	option.clip_text = true
	option.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return option

func _param_row(spec: Dictionary) -> Control:
	var current: Variant = node.params.get(spec.key)
	var control_name := "param_%s_%s" % [node.id, spec.key]
	var field: Control
	match spec.type:
		"int":
			var spin := SpinBox.new()
			spin.min_value = -99
			spin.max_value = 999
			spin.step = 1
			spin.set_value_no_signal(float(current) if current != null else 0.0)
			spin.value_changed.connect(bench._on_int_changed.bind(node.id, spec.key))
			field = spin
		"choice":
			var option := _dropdown(control_name)
			for value in spec.choices:
				option.add_item(StepBook.choice(value))
				option.set_item_metadata(option.item_count - 1, value)
			var at: int = spec.choices.find(current)
			if at >= 0: option.select(at)
			option.item_selected.connect(bench._on_choice_selected.bind(option, node.id, spec.key))
			field = option
		_:
			var edit := LineEdit.new()
			var optional: bool = spec.default == null
			edit.text = str(current) if current != null else ""
			if optional: edit.placeholder_text = Text.t("param_empty")
			edit.text_submitted.connect(bench._on_text_committed.bind(node.id, spec.key, optional))
			edit.focus_exited.connect(func() -> void: bench._on_text_committed(edit.text, node.id, spec.key, optional))
			field = edit
	field.name = control_name
	return _row(StepBook.param(spec.key), spec.key, field)

func _input_row(port: Dictionary, state: Dictionary) -> Control:
	var option := _dropdown("input_%s_%s" % [node.id, port.name])
	option.add_item(Text.t("none" if port.required else "none_optional"))
	option.set_item_metadata(0, "")
	var selected := 0
	for other in state.nodes:
		if other.id == node.id: continue
		for out in other.outputs:
			var endpoint: String = "%s.%s" % [other.id, out.name]
			option.add_item(other.id if other.outputs.size() == 1 else "%s: %s" % [other.id, StepBook.port(out.name)])
			option.set_item_metadata(option.item_count - 1, endpoint)
			option.set_item_icon(option.item_count - 1, Icons.get_icon(StepBook.icon(other.kind), 15, 1.8))
			option.set_item_tooltip(option.item_count - 1, "%s, %s (%s)" % [StepBook.title(other.kind), endpoint, out.type])
			if endpoint == port.source: selected = option.item_count - 1
	option.select(selected)
	option.item_selected.connect(bench._on_input_selected.bind(option, "%s.%s" % [node.id, port.name]))
	var row := _row(StepBook.port(port.name), "%s (%s)" % [port.name, port.type], option)
	_joints["in." + port.name] = [row, selected > 0, port.required]
	return row

func _output_row(port: Dictionary, state: Dictionary) -> Control:
	var label := _label(StepBook.port(port.name), "DimLabel")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.tooltip_text = "%s (%s)" % [port.name, port.type]
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	var endpoint := "%s.%s" % [node.id, port.name]
	var used: bool = state.edges.any(func(e: Dictionary) -> bool: return e.from == endpoint)
	_joints["out." + port.name] = [label, used, false]
	return label
