extends Control
## The in-game spell workbench: a thin view over the editor model (adapters/magic_editor_model.gd -> MAO.Core
## GraphEditor). It builds controls, forwards what the player does to the model and shows what the model and the
## magic model answer. It holds no rules and never touches the world: the only way anything changes is Cast, which
## goes through magic_model.cast_graph / advance (MagicBridge -> MagicModel), exactly like any other cast.
##
## Nothing here has been looked at on a screen (no display on the build box). Tests build this tree and drive it
## with the signals the controls emit (tests/test_spell_workbench.gd).
const Text = preload("res://scripts/workbench_text.gd")
const Controls = preload("res://scripts/controls.gd")
const EventLog = preload("res://scripts/event_log.gd")
const EditorModel = preload("res://adapters/magic_editor_model.gd")
## Version 2 also saves the configuration order (who is served first). Version 1, from before it, still loads: its node order
## becomes the explicit order (the migration D148 allows), and the next save is version 2.
const FORMAT := "mao.workbench/2"
const FORMAT_V1 := "mao.workbench/1"
const MAX_FILE := 65536
## Lab constant: wall-clock seconds per magic beat while "run beats automatically" is on.
const BEAT_SECONDS := 1.0

signal opened
signal closed

## The host (the lab) supplies: model (its current magic model, replaced on reset/load, so always read through
## the host), workbench_env(target_id) -> {contact, reaction_valid, direction}, workbench_apply_row(row, target, dir).
var host: Object
var editor: RefCounted
var save_path := "user://spell-workbench-v1.json"
var is_open := false
var auto_beat := true
var trace_lines: PackedStringArray = []
## The safe trace (the core's projection): one line per request, result, observation and decision, with its instance and sequence.
var safe_lines: PackedStringArray = []
var run := {"active": false, "target": "", "direction": Vector3.FORWARD}
var message_text := ""
var _beat_clock := 0.0
var _kinds: Array = []
var _cards: VBoxContainer
var _validation: Label
var _message: Label
var _trace: Label
var _safe_trace: Label
var _target: OptionButton
var _examples: OptionButton
var _undo: Button
var _redo: Button
var _first_focus: Control

func setup(owner_host: Object, editor_model: RefCounted = null) -> void:
	host = owner_host
	editor = editor_model if editor_model != null else EditorModel.new()
	_kinds = editor.kinds()
	_build()
	visible = false
	refresh()

func t(key: String, args: Array = []) -> String:
	return Text.t(key, args)

# ------------------------------------------------------------------ building the tree

func _button(label_key: String, node_name: String, parent: Node, handler: Callable) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = t(label_key)
	b.pressed.connect(handler)
	parent.add_child(b)
	return b

func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# An opaque backdrop: nothing of the lab (its HUD, hints or labels) may show through behind the overlay.
	var backdrop := ColorRect.new()
	backdrop.name = "backdrop"
	backdrop.color = BACKDROP
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	var panel := PanelContainer.new()
	panel.name = "panel"
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_theme_stylebox_override("panel", _box(Color(0, 0, 0, 0), 0, 0))
	add_child(panel)
	var margin := MarginContainer.new()
	margin.name = "margin"
	for side_name in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side_name, 20)
	panel.add_child(margin)
	var page := VBoxContainer.new()
	page.name = "page"
	page.add_theme_constant_override("separation", 10)
	margin.add_child(page)
	var title := Label.new()
	title.name = "title"
	title.text = t("title")
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", ACCENT)
	page.add_child(title)
	var hint := Label.new()
	hint.name = "hint"
	hint.text = t("hint")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", DIM)
	page.add_child(hint)
	var bar := HBoxContainer.new()
	bar.name = "bar"
	bar.add_theme_constant_override("separation", 8)
	page.add_child(bar)
	_undo = _button("undo", "undo", bar, _on_undo)
	_redo = _button("redo", "redo", bar, _on_redo)
	_button("new", "new", bar, _on_new)
	_examples = OptionButton.new()
	_examples.name = "example_option"
	for example_name in editor.example_names():
		_examples.add_item(example_name)
	bar.add_child(_examples)
	_button("example_load", "example_load", bar, _on_example)
	_button("save", "save", bar, save_graph)
	_button("load", "load", bar, load_graph_file)
	_button("close", "close", bar, close)
	var body := HBoxContainer.new()
	body.name = "body"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	page.add_child(body)
	# palette
	var palette_scroll := ScrollContainer.new()
	palette_scroll.name = "palette_scroll"
	palette_scroll.custom_minimum_size = Vector2(190, 0)
	palette_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(palette_scroll)
	var palette := VBoxContainer.new()
	palette.name = "palette"
	palette.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	palette.add_theme_constant_override("separation", 4)
	palette_scroll.add_child(palette)
	var palette_title := Label.new()
	palette_title.text = t("palette")
	_heading(palette_title)
	palette.add_child(palette_title)
	for k in _kinds:
		var b := _button("palette", "palette_" + _safe(k.kind), palette, _on_add.bind(k.kind))
		b.text = k.kind
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if _first_focus == null: _first_focus = b
	# cards
	var cards_scroll := ScrollContainer.new()
	cards_scroll.name = "cards_scroll"
	cards_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(cards_scroll)
	_cards = VBoxContainer.new()
	_cards.name = "cards"
	_cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards.add_theme_constant_override("separation", 10)
	cards_scroll.add_child(_cards)
	# side: validation, cast, trace
	var side := VBoxContainer.new()
	side.name = "side"
	side.custom_minimum_size = Vector2(400, 0)
	side.add_theme_constant_override("separation", 8)
	body.add_child(side)
	var vt := Label.new()
	vt.text = t("validation_title")
	_heading(vt)
	side.add_child(vt)
	_validation = Label.new()
	_validation.name = "validation"
	_validation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_validation.custom_minimum_size = Vector2(0, 44)
	side.add_child(_validation)
	var tl := Label.new()
	tl.text = t("target")
	_heading(tl)
	side.add_child(tl)
	_target = OptionButton.new()
	_target.name = "target_option"
	side.add_child(_target)
	_button("cast", "cast", side, cast)
	_button("step", "step", side, step_beat)
	var auto := CheckButton.new()
	auto.name = "auto_beat"
	auto.text = t("auto_beat")
	auto.button_pressed = auto_beat
	auto.toggled.connect(func(on: bool) -> void: auto_beat = on)
	side.add_child(auto)
	_message = Label.new()
	_message.name = "message"
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.add_theme_color_override("font_color", WARN)
	side.add_child(_message)
	var tt := Label.new()
	tt.text = t("trace_title")
	_heading(tt)
	side.add_child(tt)
	var trace_scroll := ScrollContainer.new()
	trace_scroll.name = "trace_scroll"
	trace_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(trace_scroll)
	_trace = Label.new()
	_trace.name = "trace"
	_trace.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_trace.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_trace.add_theme_font_size_override("font_size", 14)
	trace_scroll.add_child(_trace)
	var st := Label.new()
	st.text = t("safe_trace_title")
	_heading(st)
	side.add_child(st)
	var safe_scroll := ScrollContainer.new()
	safe_scroll.name = "safe_scroll"
	safe_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(safe_scroll)
	_safe_trace = Label.new()
	_safe_trace.name = "safe_trace"
	_safe_trace.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_safe_trace.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_safe_trace.add_theme_font_size_override("font_size", 13)
	_safe_trace.add_theme_color_override("font_color", DIM)
	_safe_trace.text = t("trace_empty")
	safe_scroll.add_child(_safe_trace)

## Look constants of the overlay (placeholder look, presentation only).
const BACKDROP := Color("#0d1820")
const CARD := Color("#16252f")
const ACCENT := Color("#9fe3c7")
const DIM := Color("#8fa6b0")
const WARN := Color("#ffd28a")

func _box(fill: Color, radius: int, pad: int) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = fill
	b.set_corner_radius_all(radius)
	b.set_content_margin_all(pad)
	return b

func _heading(label: Label) -> void:
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", ACCENT)

static func _safe(kind: String) -> String:
	return kind.replace("@", "_")

# ------------------------------------------------------------------ open / close / keys

func open() -> void:
	if is_open: return
	is_open = true
	visible = true
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_fill_targets()
	refresh()
	if _first_focus != null and is_inside_tree(): _first_focus.grab_focus()
	opened.emit()

func close() -> void:
	if not is_open: return
	is_open = false
	visible = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()

func toggle() -> void:
	if is_open: close()
	else: open()

## Keys are the actions in scripts/controls.gd: close (Esc), undo (Ctrl+Z), redo (Ctrl+Y or Ctrl+Shift+Z) and cast
## (Ctrl+Enter). Tab is NOT bound while open: it moves focus between controls. Returns true when the event was used.
func handle_key(event: InputEvent) -> bool:
	if not is_open: return false
	if Controls.pressed(event, Controls.WORKBENCH_CLOSE):
		close(); return true
	if Controls.pressed(event, Controls.WORKBENCH_UNDO):
		_on_undo(); return true
	if Controls.pressed(event, Controls.WORKBENCH_REDO) or Controls.pressed(event, Controls.WORKBENCH_REDO_ALT):
		_on_redo(); return true
	if Controls.pressed(event, Controls.WORKBENCH_CAST) or Controls.pressed(event, Controls.WORKBENCH_CAST_PAD):
		cast(); return true
	return false

func _unhandled_key_input(event: InputEvent) -> void:
	if handle_key(event): get_viewport().set_input_as_handled()

# ------------------------------------------------------------------ the document

func _say(text: String) -> void:
	message_text = text
	if _message != null: _message.text = text

func _report(result: Dictionary) -> bool:
	if not result.ok: _say(t("param_refused", [Text.reason(str(result.reason), str(result.get("where", "")))]))
	return result.ok

func _on_add(kind: String) -> void:
	var count: int = editor.state().nodes.size()
	if _report(editor.add_node(kind, (count % 5) * 220, (count / 5) * 140)):
		_say("")
		refresh()

func _on_undo() -> void:
	editor.undo()
	refresh()

func _on_redo() -> void:
	editor.redo()
	refresh()

func _on_new() -> void:
	editor.new_document()
	_say("")
	refresh()

func _on_example() -> void:
	var example_name: String = _examples.get_item_text(_examples.selected) if _examples.selected >= 0 else ""
	if _report(editor.example(example_name)):
		_say(t("example_loaded", [example_name]))
		refresh()

func _on_remove(id: String) -> void:
	if _report(editor.remove_node(id)):
		refresh()

func _on_input_selected(index: int, option: OptionButton, input: String) -> void:
	var source := str(option.get_item_metadata(index))
	if _report(editor.set_input(input, source)): _say("")
	refresh()

func _on_int_changed(value: float, id: String, key: String) -> void:
	if _report(editor.set_param(id, key, int(value))): _refresh_validation()

func _on_choice_selected(index: int, option: OptionButton, id: String, key: String) -> void:
	if _report(editor.set_param(id, key, option.get_item_text(index))): _refresh_validation()

func _on_text_committed(text: String, id: String, key: String, optional: bool) -> void:
	var value: Variant = null if (optional and text == "") else text
	if _report(editor.set_param(id, key, value)): _refresh_validation()

# ------------------------------------------------------------------ drawing the document

func refresh() -> void:
	if _cards == null: return
	var focused := ""
	if is_inside_tree() and get_viewport() != null:
		var owner_control := get_viewport().gui_get_focus_owner()
		if owner_control != null and _cards.is_ancestor_of(owner_control): focused = str(owner_control.name)
	for child in _cards.get_children():
		_cards.remove_child(child)
		child.queue_free()
	var state: Dictionary = editor.state()
	for node in state.nodes:
		_cards.add_child(_card(node, state))
	_undo.disabled = not state.can_undo
	_redo.disabled = not state.can_redo
	_refresh_validation(state)
	if focused != "":
		var again := _cards.find_child(focused, true, false)
		if again is Control: again.grab_focus()

func _refresh_validation(state: Dictionary = {}) -> void:
	if state.is_empty(): state = editor.state()
	var v: Dictionary = state.validation
	_validation.text = t("validation_ok") if v.ok else t("validation_bad", [Text.reason(str(v.reason), str(v.get("where", "")))])

func _kind_entry(kind: String) -> Dictionary:
	for k in _kinds:
		if k.kind == kind: return k
	return {}

func _card(node: Dictionary, state: Dictionary) -> Control:
	var card := PanelContainer.new()
	card.name = "card_" + node.id
	card.add_theme_stylebox_override("panel", _box(CARD, 6, 10))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	var label := Label.new()
	label.name = "head_" + node.id
	label.add_theme_color_override("font_color", ACCENT)
	label.text = "%s : %s" % [node.id, node.kind]
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(label)
	var remove := Button.new()
	remove.name = "remove_" + node.id
	remove.text = t("remove")
	remove.pressed.connect(_on_remove.bind(node.id))
	head.add_child(remove)
	if str(node.get("consumer", "")) != "":
		box.add_child(_order_row(node, state))
	for spec in _kind_entry(node.kind).get("params", []):
		box.add_child(_param_row(node, spec))
	for port in node.inputs:
		box.add_child(_input_row(node, port, state))
	if not node.outputs.is_empty():
		var outs := PackedStringArray()
		for port in node.outputs: outs.append("%s (%s)" % [port.name, port.type])
		var out_label := Label.new()
		out_label.name = "outputs_" + node.id
		out_label.text = "out: " + ", ".join(outs)
		out_label.add_theme_font_size_override("font_size", 13)
		out_label.add_theme_color_override("font_color", DIM)
		box.add_child(out_label)
	return card

## A consumer's place in the configuration order, which decides who is served first when mana is short. Moving it is a real
## edit of the spell (one undo step); moving a card on the canvas or sorting the cards never is.
func _order_row(node: Dictionary, state: Dictionary) -> Control:
	var row := HBoxContainer.new()
	var position := 0
	var total: int = state.order.size()
	for i in total:
		if state.order[i].consumer == node.consumer: position = i
	var label := Label.new()
	label.name = "order_" + node.id
	label.text = t("order_label", [node.consumer, position + 1, total])
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var up := Button.new()
	up.name = "order_up_" + node.id
	up.text = t("order_up")
	up.disabled = position == 0
	up.pressed.connect(_on_order_move.bind(str(node.consumer), position - 1))
	row.add_child(up)
	var down := Button.new()
	down.name = "order_down_" + node.id
	down.text = t("order_down")
	down.disabled = position == total - 1
	down.pressed.connect(_on_order_move.bind(str(node.consumer), position + 1))
	row.add_child(down)
	return row

func _on_order_move(consumer: String, index: int) -> void:
	if _report(editor.move_consumer(consumer, index)):
		_say(t("order_moved", [consumer, index + 1]))
		EventLog.shared().record("order_move", {"outcome": "ok"})
	refresh()

func _param_row(node: Dictionary, spec: Dictionary) -> Control:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = spec.key
	label.custom_minimum_size = Vector2(100, 0)
	row.add_child(label)
	var current: Variant = node.params.get(spec.key)
	var control_name: String = "param_%s_%s" % [node.id, spec.key]
	match spec.type:
		"int":
			var spin := SpinBox.new()
			spin.name = control_name
			spin.min_value = -99
			spin.max_value = 999
			spin.step = 1
			spin.set_value_no_signal(float(current) if current != null else 0.0)
			spin.value_changed.connect(_on_int_changed.bind(node.id, spec.key))
			row.add_child(spin)
		"choice":
			var opt := OptionButton.new()
			opt.name = control_name
			for c in spec.choices: opt.add_item(c)
			var at: int = spec.choices.find(current)
			if at >= 0: opt.select(at)
			opt.item_selected.connect(_on_choice_selected.bind(opt, node.id, spec.key))
			row.add_child(opt)
		_:
			var edit := LineEdit.new()
			edit.name = control_name
			edit.text = str(current) if current != null else ""
			var optional: bool = spec.default == null
			edit.text_submitted.connect(_on_text_committed.bind(node.id, spec.key, optional))
			edit.focus_exited.connect(func() -> void: _on_text_committed(edit.text, node.id, spec.key, optional))
			row.add_child(edit)
	return row

func _input_row(node: Dictionary, port: Dictionary, state: Dictionary) -> Control:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = "%s (%s)%s" % [port.name, port.type, "" if port.required else " optional"]
	label.custom_minimum_size = Vector2(190, 0)
	row.add_child(label)
	var opt := OptionButton.new()
	var input: String = "%s.%s" % [node.id, port.name]
	opt.name = "input_%s_%s" % [node.id, port.name]
	opt.add_item(t("none"))
	opt.set_item_metadata(0, "")
	var selected := 0
	for other in state.nodes:
		if other.id == node.id: continue
		for out in other.outputs:
			var endpoint: String = "%s.%s" % [other.id, out.name]
			opt.add_item("%s (%s)" % [endpoint, out.type])
			opt.set_item_metadata(opt.item_count - 1, endpoint)
			if endpoint == port.source: selected = opt.item_count - 1
	opt.select(selected)
	opt.item_selected.connect(_on_input_selected.bind(opt, input))
	row.add_child(opt)
	return row

func _fill_targets() -> void:
	var keep := _target.get_item_text(_target.selected) if _target.selected >= 0 else ""
	_target.clear()
	var ids: Array = host.model.targets.keys()
	ids.sort()
	for id in ids: _target.add_item(id)
	var at := ids.find(keep)
	if at >= 0: _target.select(at)
	elif _target.item_count > 0: _target.select(0)

func selected_target() -> String:
	if _target.item_count == 0: _fill_targets()
	return _target.get_item_text(_target.selected) if _target.selected >= 0 else ""

# ------------------------------------------------------------------ casting on the beat clock

func format_trace(beat: int, trace: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	for r in trace.get("reads", []):
		# A typed observation (D145) is shown exactly as the runtime produced it: zone, method, range or the reason it is unknown.
		if r.has("method"):
			var where: String = r.region if r.region != "" else r.target
			if r.absent: lines.append(t("read_typed_unknown", [beat, r.node, where, r.method, r.because, r.sampled_at]))
			else: lines.append(t("read_typed", [beat, r.node, where, r.method, r.band, r.lo, r.hi, r.sampled_at, r.valid_for]))
		elif r.absent: lines.append(t("read_absent", [beat, r.node, r.target]))
		else: lines.append(t("read_line", [beat, r.node, r.target, r.band, r.lo, r.hi]))
	for d in trace.get("decisions", []):
		lines.append(t("decision", [beat, d.node, d.decision]))
	for row in trace.get("rows", []):
		var extra := ""
		if row.has("energy"): extra += ", energy %d" % row.energy
		if row.has("impulse"): extra += ", impulse %s" % str(snappedf(row.impulse, 0.01))
		var node: String = row.node if row.node != "" else "graph"
		var action: String = row.get("action", "")
		if row.status == "ok":
			lines.append(t("row_ok", [beat, node, action, row.cost, extra]))
		else:
			var why: String = Text.reason(str(row.get("code", row.status)))
			if row.reason != "": why += ": " + Text.reason(str(row.reason))
			lines.append(t("row_refused", [beat, node, action, why, extra]))
	return lines

## The core's safe projection as text: instance, sequence, kind and state, then only the fields the viewer may see. Text from the one table.
func format_entries(entries: Array) -> PackedStringArray:
	var lines := PackedStringArray()
	for e in entries:
		var parts := PackedStringArray()
		for key in e.fields.keys(): parts.append("%s=%s" % [key, e.fields[key]])
		lines.append(t("entry_line", [e.beat, e.instance, e.sequence, e.node, e.kind, e.state, ", ".join(parts)]))
	return lines

func _log_entries(trace: Dictionary) -> void:
	safe_lines.append_array(format_entries(trace.get("entries", [])))
	if _safe_trace != null: _safe_trace.text = "\n".join(safe_lines) if not safe_lines.is_empty() else t("trace_empty")

func _log(lines: PackedStringArray) -> void:
	trace_lines.append_array(lines)
	if _trace != null: _trace.text = "\n".join(trace_lines) if not trace_lines.is_empty() else t("trace_empty")

## One event per refused row of a trace, with its stable code (an accepted cast can still have refused rows).
func _log_refused_rows(beat: int, trace: Dictionary) -> void:
	for row in trace.get("rows", []):
		if row.status != "ok":
			EventLog.shared().record("row", {"outcome": "refused", "code": str(row.reason) if str(row.reason) != "" else str(row.get("code", "")), "beat": beat})

func _apply(trace: Dictionary) -> void:
	for row in trace.get("rows", []):
		if row.status == "ok" and host.has_method("workbench_apply_row"):
			host.workbench_apply_row(row, run.target, run.direction)

## Casts the document through the magic model. A refusal (invalid graph, counter or instance limit) is shown with
## the core's reason and debits nothing, because the core refuses before it touches mana.
func cast() -> Dictionary:
	var model = host.model
	if model.active_instances() > 0:
		_say(t("busy"))
		EventLog.shared().record("cast", {"outcome": "refused", "code": "busy", "beat": model.beat()})
		return {"accepted": false, "reason": "busy"}
	var id := selected_target()
	var env: Dictionary = host.workbench_env(id)
	var graph: Dictionary = editor.to_graph()
	var result: Dictionary = model.cast_graph(graph, id, env.contact, env.reaction_valid)
	var beat: int = model.beat()
	if not result.accepted:
		var reason: String = str(result.reason)
		var shown := Text.reason(reason)
		_log(PackedStringArray([t("cast_refused", [shown])]))
		_say(t("cast_refused", [shown]))
		EventLog.shared().record("cast", {"outcome": "refused", "code": reason, "beat": beat, "source": "workbench"})
		return result
	EventLog.shared().record("cast", {"outcome": "ok", "beat": beat, "instance": int(result.instance), "nodes": editor.state().nodes.size(), "source": "workbench"})
	run = {"active": true, "target": id, "direction": env.get("direction", Vector3.FORWARD)}
	_beat_clock = 0.0
	_log(PackedStringArray([t("cast_accepted", [result.instance, beat])]))
	_log(format_trace(beat, result))
	_log_entries(result)
	_log_refused_rows(beat, result)
	_apply(result)
	_finish_if_done()
	return result

## One beat of the lab's clock: the world reaches the next beat, with contact judged now.
func step_beat() -> Dictionary:
	var model = host.model
	if not run.active and model.active_instances() == 0:
		return {}
	var beat: int = model.beat() + 1
	var env: Dictionary = host.workbench_env(run.target)
	var trace: Dictionary = model.advance(beat, env.contact, env.reaction_valid)
	_log(format_trace(beat, trace))
	_log_entries(trace)
	_log_refused_rows(beat, trace)
	_apply(trace)
	_finish_if_done()
	return trace

func _finish_if_done() -> void:
	if run.active and host.model.active_instances() == 0:
		run.active = false
		_log(PackedStringArray([t("finished", [host.model.beat()])]))

## Called by the host every physics frame, open or not: a running spell keeps its clock.
func tick(delta: float) -> void:
	if not run.active or not auto_beat: return
	_beat_clock += delta
	while _beat_clock >= BEAT_SECONDS and run.active:
		_beat_clock -= BEAT_SECONDS
		step_beat()

# ------------------------------------------------------------------ the world save (F5 / F9) and the running spell

## What the lab's save keeps of the workbench: only the facing the spell's push uses. The running spell itself is
## in the magic model's snapshot (instances, pending ticks, cells); the trace log is not saved.
func export_run() -> Dictionary:
	return {"direction": run.direction}

## Empty when the record is usable, else the reason (checked by the lab BEFORE it replaces anything).
static func run_record_problem(record: Variant) -> String:
	if not record is Dictionary: return "run_record_missing"
	var direction: Variant = record.get("direction")
	if not direction is Vector3 or not direction.is_finite() or direction.length_squared() > 1.5: return "run_record_bad"
	return ""

## The magic model was replaced (load or reset): follow it. A running instance becomes the run (the same
## target, a fresh clock, no catch-up for time that passed while saved), the old trace is dropped because it belongs
## to the old timeline, and with announce the overlay says in one place what the load did.
func sync_to_model(direction: Vector3, announce: bool) -> void:
	var active: Array = []
	var dormant: Array = []
	for item in host.model.instances():
		if item.status == "active": active.append(item)
		elif item.status == "dormant": dormant.append(item)
	run = {"active": not active.is_empty(), "target": str(active[0].target) if not active.is_empty() else "", "direction": direction}
	_beat_clock = 0.0
	trace_lines = PackedStringArray()
	safe_lines = PackedStringArray()
	if _trace != null: _trace.text = t("trace_empty")
	if _safe_trace != null: _safe_trace.text = t("trace_empty")
	_say("")
	if not announce: return
	var lines := PackedStringArray()
	if not active.is_empty(): lines.append(t("restored_running", [active[0].id, run.target, host.model.beat()]))
	if not dormant.is_empty():
		var reasons := PackedStringArray()
		for item in dormant: reasons.append(Text.reason(str(item.reason)))
		lines.append(t("restored_dormant", [dormant.size(), ", ".join(reasons)]))
	if lines.is_empty(): lines.append(t("restored_idle"))
	_log(lines)
	_say(" ".join(lines))

## A refused load: the state is as it was; say why, once, from the one text table.
func note_load_refused(reason: String, detail: String = "") -> void:
	_say(t("state_refused", [Text.reason_with(reason, detail)]))

# ------------------------------------------------------------------ save / load (its own file; the world save is untouched)

func save_graph() -> bool:
	var data := {"format": FORMAT, "graph": editor.to_graph(), "layout": editor.layout(), "order_version": editor.order_version(), "order": editor.order()}
	var file := FileAccess.open(save_path + ".tmp", FileAccess.WRITE)
	if file == null:
		_say(t("save_failed")); EventLog.shared().record("graph_save", {"outcome": "refused", "code": "save_open_failed"}); return false
	file.store_string(JSON.stringify(data, "\t"))
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK or DirAccess.rename_absolute(ProjectSettings.globalize_path(save_path + ".tmp"), ProjectSettings.globalize_path(save_path)) != OK:
		_say(t("save_failed")); EventLog.shared().record("graph_save", {"outcome": "refused", "code": "save_write_failed"}); return false
	_say(t("saved", [save_path]))
	EventLog.shared().record("graph_save", {"outcome": "ok"})
	return true

func load_graph_file() -> bool:
	var file := FileAccess.open(save_path, FileAccess.READ)
	if file == null or file.get_length() > MAX_FILE:
		_say(t("no_save")); EventLog.shared().record("graph_load", {"outcome": "refused", "code": "no_valid_save"}); return false
	var parser := JSON.new()
	var data: Variant = parser.data if parser.parse(file.get_as_text()) == OK else null
	file.close()
	var format := str(data.get("format", "")) if data is Dictionary else ""
	if not data is Dictionary or (format != FORMAT and format != FORMAT_V1) or not data.get("graph") is Dictionary:
		_say(t("bad_file", [str(data.get("format", "?")) if data is Dictionary else "not JSON"]))
		EventLog.shared().record("graph_load", {"outcome": "refused", "code": "save_malformed"}); return false
	var layout: Variant = data.get("layout", {})
	var layout_data: Dictionary = layout if layout is Dictionary else {}
	var result: Dictionary
	if format == FORMAT_V1:
		result = editor.load_graph(data.graph, layout_data)
	else:
		# A version 2 file must carry a readable order of a version this build knows; anything else is refused, not guessed.
		var order: Variant = data.get("order")
		if not order is Array or int(data.get("order_version", -1)) != editor.order_version():
			_say(t("load_refused", [Text.reason("BadOrder")]))
			EventLog.shared().record("graph_load", {"outcome": "refused", "code": "BadOrder"}); return false
		result = editor.load_graph_with_order(data.graph, layout_data, order)
	if not result.ok:
		_say(t("load_refused", [Text.reason(str(result.reason), str(result.get("where", "")))]))
		EventLog.shared().record("graph_load", {"outcome": "refused", "code": str(result.reason)}); return false
	_say(t("loaded"))
	EventLog.shared().record("graph_load", {"outcome": "ok"})
	refresh()
	return true
