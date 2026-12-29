extends Control
## The in-game spell workbench: a thin view over the editor model (adapters/magic_editor_model.gd -> MAO.Core
## GraphEditor). It builds controls, forwards what the player does to the model and shows what the model and the
## magic model answer. It holds no rules and never touches the world: the only way anything changes is Cast, which
## goes through magic_model.cast_graph / advance (MagicBridge -> MagicModel), exactly like any other cast.
##
## The page is drawn with the shared interface parts of ui/ (one Theme, the step cards, the board, the timeline) from the
## active look's tokens. Tests build this tree and drive it with the signals the controls emit
## (tests/test_spell_workbench.gd); tools/screenshot renders it.
const Text = preload("res://scripts/workbench_text.gd")
const Controls = preload("res://scripts/controls.gd")
const LabObjects = preload("res://scripts/lab_objects.gd")
const EventLog = preload("res://scripts/event_log.gd")
const EditorModel = preload("res://adapters/magic_editor_model.gd")
const UiTokens = preload("res://ui/ui_tokens.gd")
const Icons = preload("res://ui/icons.gd")
const KeyPrompts = preload("res://ui/key_prompts.gd")
const SpellBoard = preload("res://ui/spell_board.gd")
const SpellCard = preload("res://ui/spell_card.gd")
const StepBook = preload("res://ui/step_book.gd")
const ThemeBuilder = preload("res://ui/theme_builder.gd")
const TraceTimeline = preload("res://ui/trace_timeline.gd")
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
## the host), workbench_env(target_id) -> {contact, reaction_valid, direction}, workbench_apply_row(row, target, dir)
## and, optionally, workbench_show(trace, target, dir, node_targets) to draw a committed beat.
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
var tokens: UiTokens
var _paper: Theme
var _board: SpellBoard
var _validation: Label
var _verdict_icon: TextureRect
var _message: Label
var _trace: TraceTimeline
var _safe_trace: Label
var _target: OptionButton
var _examples: OptionButton
var _undo: Button
var _redo: Button
var _first_focus: Control

func setup(owner_host: Object, editor_model: RefCounted = null, ui_tokens: UiTokens = null) -> void:
	tokens = ui_tokens if ui_tokens != null else UiTokens.new()
	host = owner_host
	editor = editor_model if editor_model != null else EditorModel.new()
	_kinds = editor.kinds()
	_build()
	visible = false
	refresh()

func t(key: String, args: Array = []) -> String:
	return Text.t(key, args)

# ------------------------------------------------------------------ building the tree

func _build() -> void:
	theme = ThemeBuilder.build(tokens, ThemeBuilder.INK)
	_paper = ThemeBuilder.build(tokens, ThemeBuilder.PAPER)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# An opaque desk: nothing of the lab may show through behind the overlay.
	var desk := Panel.new()
	desk.name = "backdrop"
	var surface := ThemeBuilder.plate(tokens, tokens.desk, Color(0, 0, 0, 0))
	surface.radius = 0
	desk.add_theme_stylebox_override("panel", surface)
	desk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(desk)
	desk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	margin.name = "margin"
	for side in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 16)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var page := _column(margin, 10)
	page.name = "page"
	_build_bar(page)
	var body := HBoxContainer.new()
	body.name = "body"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	page.add_child(body)
	_build_palette(body)
	_build_board(body)
	_build_side(body)
	var keys := KeyPrompts.new(tokens)
	keys.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	page.add_child(keys)
	keys.show_prompts([{"key": "Tab", "text": t("key_next")}, {"key": Controls.label(Controls.WORKBENCH_UNDO), "text": t("undo")}, {"key": Controls.label(Controls.WORKBENCH_REDO), "text": t("redo")},
		{"key": Controls.label(Controls.WORKBENCH_CAST), "text": t("cast")}, {"key": Controls.label(Controls.WORKBENCH_CLOSE), "text": t("key_close")}])

func _column(parent: Node, separation: int) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", separation)
	parent.add_child(column)
	return column

func _label(parent: Node, text: String, role: String) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = role
	parent.add_child(label)
	return label

func _button(label_key: String, node_name: String, parent: Node, handler: Callable, icon: String = "") -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = t(label_key)
	if icon != "": b.icon = Icons.get_icon(icon, 17, 1.9)
	b.pressed.connect(handler)
	parent.add_child(b)
	return b

func _scroll(parent: Node, node_name: String) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.name = node_name
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	return scroll

func _build_bar(page: Control) -> void:
	var bar := HBoxContainer.new()
	bar.name = "bar"
	bar.add_theme_constant_override("separation", 7)
	page.add_child(bar)
	var mark := TextureRect.new()
	mark.texture = Icons.get_icon("journal", 28, tokens.icon_stroke)
	mark.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	mark.modulate = tokens.accent
	bar.add_child(mark)
	var title := _label(bar, t("workbench"), "TitleLabel")
	title.name = "title"
	_gap(bar, 14)
	_undo = _button("undo", "undo", bar, _on_undo, "undo")
	_redo = _button("redo", "redo", bar, _on_redo, "redo")
	_button("new", "new", bar, _on_new, "new")
	_gap(bar, 14)
	_examples = OptionButton.new()
	_examples.name = "example_option"
	for example_name in editor.example_names():
		_examples.add_item(Text.S.get("example_" + example_name, example_name))
		_examples.set_item_metadata(_examples.item_count - 1, example_name)
	bar.add_child(_examples)
	_button("example_load", "example_load", bar, _on_example)
	_gap(bar, 0).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button("save", "save", bar, save_graph, "save")
	_button("load", "load", bar, load_graph_file, "load")
	_button("close", "close", bar, close, "close")

func _gap(parent: Node, width: float) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size.x = width
	parent.add_child(gap)
	return gap

func _build_palette(body: Control) -> void:
	var scroll := _scroll(body, "palette_scroll")
	scroll.custom_minimum_size.x = 164
	var palette := _column(scroll, 3)
	palette.name = "palette"
	palette.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for group in StepBook.groups(_kinds.map(func(k: Dictionary) -> String: return k.kind)):
		if palette.get_child_count() > 0: _gap(palette, 0).custom_minimum_size.y = 5
		_label(palette, t("category_" + group.category), "CapsLabel")
		for kind in group.kinds:
			var b := _button("", "palette_" + _safe(kind), palette, _on_add.bind(kind), StepBook.icon(kind))
			b.text = StepBook.title(kind)
			b.tooltip_text = t("palette_hint", [kind])
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.add_theme_stylebox_override("normal", _palette_plate(group.category, tokens.raised))
			b.add_theme_stylebox_override("hover", _palette_plate(group.category, tokens.raised.lightened(0.1)))
			if _first_focus == null: _first_focus = b

## A palette button carries its category's colour as a spine on its left edge, like the band of the card it makes.
func _palette_plate(category: String, fill: Color) -> StyleBox:
	var plate := ThemeBuilder.plate(tokens, fill, Color(tokens.line, 0.45), 14, 4)
	plate.spine = tokens.categories[category].lightened(0.2)
	return plate

func _build_board(body: Control) -> void:
	var scroll := _scroll(body, "cards_scroll")
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_theme_stylebox_override("panel", ThemeBuilder.plate(tokens, Color(0, 0, 0, 0.28), Color(tokens.line, 0.35), 2, 2))
	_board = SpellBoard.new(tokens)
	_board.name = "cards"
	scroll.add_child(_board)

## Right side, top to bottom in the order of use: is it ready, on what, cast, then what happened.
func _build_side(body: Control) -> void:
	var side := _column(body, 8)
	side.name = "side"
	side.custom_minimum_size.x = 304
	var verdict := PanelContainer.new()
	verdict.add_theme_stylebox_override("panel", ThemeBuilder.plate(tokens, tokens.raised, Color(tokens.line, 0.5), 10, 8))
	side.add_child(verdict)
	var verdict_row := HBoxContainer.new()
	verdict_row.add_theme_constant_override("separation", 9)
	verdict.add_child(verdict_row)
	_verdict_icon = TextureRect.new()
	_verdict_icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	verdict_row.add_child(_verdict_icon)
	_validation = _label(verdict_row, "", "")
	_validation.name = "validation"
	_validation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_validation.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var aim := HBoxContainer.new()
	side.add_child(aim)
	_label(aim, t("target"), "DimLabel").custom_minimum_size.x = 58
	_target = OptionButton.new()
	_target.name = "target_option"
	_target.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	aim.add_child(_target)
	_button("cast", "cast", side, cast).theme_type_variation = "PrimaryButton"
	var clock := HBoxContainer.new()
	side.add_child(clock)
	var auto := CheckButton.new()
	auto.name = "auto_beat"
	auto.text = t("auto_beat")
	auto.tooltip_text = t("auto_beat_hint")
	auto.button_pressed = auto_beat
	auto.toggled.connect(func(on: bool) -> void: auto_beat = on)
	auto.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clock.add_child(auto)
	_button("step", "step", clock, step_beat, "step")
	_message = _label(side, "", "")
	_message.name = "message"
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.add_theme_color_override("font_color", tokens.accent)
	_message.visible = false
	var tabs := TabContainer.new()
	tabs.name = "traces"
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(tabs)
	_trace = TraceTimeline.new(tokens)
	_scroll(tabs, "trace_scroll").add_child(_trace)
	_safe_trace = _label(_scroll(tabs, "safe_scroll"), t("trace_empty"), "")
	_safe_trace.name = "safe_trace"
	_safe_trace.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_safe_trace.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_safe_trace.add_theme_font_size_override("font_size", 13)
	tabs.set_tab_title(0, t("trace_title"))
	tabs.set_tab_title(1, t("safe_trace_title"))
	tabs.set_tab_tooltip(1, t("safe_trace_hint"))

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
	_message.text = text
	_message.visible = text != ""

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
	var example_name: String = _examples.get_item_metadata(_examples.selected) if _examples.selected >= 0 else ""
	if _report(editor.example(example_name)):
		_say(t("example_loaded", [_examples.get_item_text(_examples.selected)]))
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
	if _report(editor.set_param(id, key, option.get_item_metadata(index))): _refresh_validation()

func _on_text_committed(text: String, id: String, key: String, optional: bool) -> void:
	var value: Variant = null if (optional and text == "") else text
	if _report(editor.set_param(id, key, value)): _refresh_validation()

# ------------------------------------------------------------------ drawing the document

func refresh() -> void:
	if _board == null: return
	var focused := ""
	if is_inside_tree() and get_viewport() != null:
		var owner_control := get_viewport().gui_get_focus_owner()
		if owner_control != null and _board.is_ancestor_of(owner_control): focused = str(owner_control.name)
	for child in _board.get_children():
		_board.remove_child(child)
		child.queue_free()
	var state: Dictionary = editor.state()
	for node in state.nodes:
		_board.add_child(SpellCard.new(self, _paper, node, _kind_params(node.kind), state))
	_board.arrange(state)
	_undo.disabled = not state.can_undo
	_redo.disabled = not state.can_redo
	_refresh_validation(state)
	if focused != "":
		var again := _board.find_child(focused, true, false)
		if again is Control: again.grab_focus()

## The validator's verdict in words with an icon, and a mark on the card it points at.
func _refresh_validation(state: Dictionary = {}) -> void:
	if state.is_empty(): state = editor.state()
	var v: Dictionary = state.validation
	var where := str(v.get("where", ""))
	_validation.text = t("validation_ok") if v.ok else t("validation_bad", [Text.reason(str(v.reason), where)])
	_verdict_icon.texture = Icons.get_icon("ok" if v.ok else "warning", 20, 2.4)
	_verdict_icon.modulate = tokens.good if v.ok else tokens.refused
	# "id", "id.port" or "from.port>to.port": the receiving end is the one that has the problem
	var culprit := where.get_slice(">", where.get_slice_count(">") - 1).get_slice(".", 0)
	for card in _board.get_children(): card.set_problem(_validation.text if not v.ok and card.node.id == culprit else "")

func _kind_params(kind: String) -> Array:
	for k in _kinds:
		if k.kind == kind: return k.params
	return []

func _on_order_move(consumer: String, index: int) -> void:
	if _report(editor.move_consumer(consumer, index)):
		_say(t("order_moved", [consumer, index + 1]))
		EventLog.shared().record("order_move", {"outcome": "ok"})
	refresh()

func _fill_targets() -> void:
	var keep: String = _target.get_selected_metadata() if _target.selected >= 0 else ""
	_target.clear()
	var ids: Array = LabObjects.ids()
	ids.sort()
	for id in ids:
		_target.add_item(LabObjects.title_in_list(id))
		_target.set_item_metadata(_target.item_count - 1, id)
	if _target.item_count > 0: _target.select(maxi(ids.find(keep), 0))

func selected_target() -> String:
	if _target.item_count == 0: _fill_targets()
	return _target.get_selected_metadata() if _target.selected >= 0 else ""

# ------------------------------------------------------------------ casting on the beat clock

## What one beat of a trace says, as [{beat, kind, node, body, line}]: kind is "ok", "refused", "read" or "decision", line the
## same content as one line of plain text.
func trace_items(beat: int, trace: Dictionary) -> Array:
	var items: Array = []
	for r in trace.get("reads", []):
		# A typed observation (D145) is shown exactly as the runtime produced it: zone, method, range or the reason it is unknown.
		var body: String
		if r.has("method"):
			var where: String = r.region if r.region != "" else r.target
			if r.absent: body = t("read_typed_unknown", [where, r.method, r.because, r.sampled_at])
			else: body = t("read_typed", [where, r.method, r.band, r.lo, r.hi, r.sampled_at, r.valid_for])
		elif r.absent: body = t("read_absent", [r.target])
		elif r.target == "": body = t("read_unnamed", [r.band, r.lo, r.hi])
		else: body = t("read_line", [r.target, r.band, r.lo, r.hi])
		items.append(_item(beat, "read", r.node, body))
	for d in trace.get("decisions", []):
		items.append(_item(beat, "decision", d.node, t("decision", [d.decision])))
	for row in trace.get("rows", []):
		var extra := ""
		if row.has("energy"): extra += ", energy %d" % row.energy
		if row.has("impulse"): extra += ", impulse %s" % str(snappedf(row.impulse, 0.01))
		var node: String = row.node if row.node != "" else "graph"
		var action: String = row.get("action", "")
		if row.status == "ok":
			items.append(_item(beat, "ok", node, t("row_ok", [action, row.cost, extra])))
		else:
			var why: String = Text.reason(str(row.get("code", row.status)))
			if row.reason != "": why += ": " + Text.reason(str(row.reason))
			items.append(_item(beat, "refused", node, t("row_refused", [action, why, extra])))
	return items

func _item(beat: int, kind: String, node: String, body: String) -> Dictionary:
	return {"beat": beat, "kind": kind, "node": node, "body": body, "line": t("trace_line", [beat, node, body])}

func format_trace(beat: int, trace: Dictionary) -> PackedStringArray:
	return PackedStringArray(trace_items(beat, trace).map(func(item: Dictionary) -> String: return item.line))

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
	_safe_trace.text = "\n".join(safe_lines) if not safe_lines.is_empty() else t("trace_empty")

func _log(items: Array) -> void:
	for item in items: trace_lines.append(item.line)
	_trace.append(items)

## A line about the spell as a whole.
func _log_note(text: String, kind: String = "info") -> void:
	_log([{"beat": host.model.beat(), "kind": kind, "node": "", "body": text, "line": text}])

## One event per refused row of a trace, with its stable code (an accepted cast can still have refused rows).
func _log_refused_rows(beat: int, trace: Dictionary) -> void:
	for row in trace.get("rows", []):
		if row.status != "ok":
			EventLog.shared().record("row", {"outcome": "refused", "code": str(row.reason) if str(row.reason) != "" else str(row.get("code", "")), "beat": beat})

func _apply(trace: Dictionary) -> void:
	for row in trace.get("rows", []):
		if row.status == "ok" and host.has_method("workbench_apply_row"):
			host.workbench_apply_row(row, run.target, run.direction)

## Hands the committed beat to the host for display. The instance comes from the trace itself (0 when it cannot say).
func _show(trace: Dictionary) -> void:
	if not host.has_method("workbench_show"): return
	var entries: Array = trace.get("entries", [])
	host.workbench_show(trace, run.target, run.direction, host.model.node_targets(entries[0].instance) if not entries.is_empty() else {})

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
		_log_note(t("cast_refused", [shown]), "refused")
		_say(t("cast_refused", [shown]))
		EventLog.shared().record("cast", {"outcome": "refused", "code": reason, "beat": beat, "source": "workbench"})
		return result
	EventLog.shared().record("cast", {"outcome": "ok", "beat": beat, "instance": int(result.instance), "nodes": editor.state().nodes.size(), "source": "workbench"})
	run = {"active": true, "target": id, "direction": env.get("direction", Vector3.FORWARD)}
	_beat_clock = 0.0
	_say("")
	_log_note(t("cast_accepted", [result.instance, beat]))
	_log(trace_items(beat, result))
	_log_entries(result)
	_log_refused_rows(beat, result)
	_apply(result)
	_show(result)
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
	_log(trace_items(beat, trace))
	_log_entries(trace)
	_log_refused_rows(beat, trace)
	_apply(trace)
	_show(trace)
	_finish_if_done()
	return trace

func _finish_if_done() -> void:
	if run.active and host.model.active_instances() == 0:
		run.active = false
		_log_note(t("finished", [host.model.beat()]))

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
	_trace.clear()
	_safe_trace.text = t("trace_empty")
	_say("")
	if not announce: return
	var lines := PackedStringArray()
	if not active.is_empty(): lines.append(t("restored_running", [active[0].id, run.target, host.model.beat()]))
	if not dormant.is_empty():
		var reasons := PackedStringArray()
		for item in dormant: reasons.append(Text.reason(str(item.reason)))
		lines.append(t("restored_dormant", [dormant.size(), ", ".join(reasons)]))
	if lines.is_empty(): lines.append(t("restored_idle"))
	for line in lines: _log_note(line)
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
	var read := _read_file(editor)
	_say(read.words)
	EventLog.shared().record("graph_load", {"outcome": "ok"} if read.code == "" else {"outcome": "refused", "code": read.code})
	if read.code == "": refresh()
	return read.code == ""

## Lays one of the worked examples on the table. What lay there is gone, as with the button of the bar.
func lay_example(example_name: String) -> void:
	for i in _examples.item_count:
		if _examples.get_item_metadata(i) == example_name: _examples.select(i)
	_on_example()

## The spell in the workbench's file as a document of its own, or null without a usable one. The spell on the table stays as it is.
func saved_document() -> RefCounted:
	var document := EditorModel.new()
	return document if _read_file(document).code == "" else null

## Reads the file into a document. {code, words}: code is empty when it worked, and then only did the document change.
func _read_file(document: RefCounted) -> Dictionary:
	var file := FileAccess.open(save_path, FileAccess.READ)
	if file == null or file.get_length() > MAX_FILE: return {"code": "no_valid_save", "words": t("no_save")}
	var parser := JSON.new()
	var data: Variant = parser.data if parser.parse(file.get_as_text()) == OK else null
	file.close()
	var format := str(data.get("format", "")) if data is Dictionary else ""
	if not data is Dictionary or (format != FORMAT and format != FORMAT_V1) or not data.get("graph") is Dictionary:
		return {"code": "save_malformed", "words": t("bad_file", [str(data.get("format", "?")) if data is Dictionary else "not JSON"])}
	var layout: Variant = data.get("layout", {})
	var layout_data: Dictionary = layout if layout is Dictionary else {}
	var result: Dictionary
	if format == FORMAT_V1:
		result = document.load_graph(data.graph, layout_data)
	else:
		# A version 2 file must carry a readable order of a version this build knows; anything else is refused, not guessed.
		var order: Variant = data.get("order")
		if not order is Array or int(data.get("order_version", -1)) != document.order_version():
			return {"code": "BadOrder", "words": t("load_refused", [Text.reason("BadOrder")])}
		result = document.load_graph_with_order(data.graph, layout_data, order)
	if not result.ok: return {"code": str(result.reason), "words": t("load_refused", [Text.reason(str(result.reason), str(result.get("where", "")))])}
	return {"code": "", "words": t("loaded")}
