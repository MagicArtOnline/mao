extends SceneTree
## The spell workbench, headless: the editor model through its bridge, the view tree driven by the signals the
## controls emit, and the lab wiring (Tab, mouse/key swallowing, old recipes, saves). No screenshot was taken or
## could be: nothing here says how it looks.
const World = preload("res://scenes/world.tscn")
const Workbench = preload("res://scripts/spell_workbench.gd")
const MagicModel = preload("res://adapters/magic_model.gd")
const EditorModel = preload("res://adapters/magic_editor_model.gd")
var checks := 0
var failures := 0

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func _initialize() -> void:
	call_deferred("_run")

## The stand-in lab: a model, a fixed environment, and a record of what the view asked the world to do.
class Host extends Node:
	var model
	var contact := true
	var applied: Array = []
	func workbench_env(_id: String) -> Dictionary:
		return {"contact": contact, "reaction_valid": true, "direction": Vector3.FORWARD}
	func workbench_apply_row(row: Dictionary, id: String, direction: Vector3) -> void:
		applied.append([row.get("action", ""), id, direction])

func make_view(tag: String) -> Array:
	var host := Host.new()
	host.model = MagicModel.new()
	root.add_child(host)
	var view = Workbench.new()
	view.save_path = "user://wb-test-%s.json" % tag
	root.add_child(view)
	view.setup(host)
	view.open()
	return [host, view]

func find(view: Node, node_name: String) -> Node:
	return view.find_child(node_name, true, false)

func press(view: Node, node_name: String) -> void:
	var b = find(view, node_name)
	if b == null:
		check(false, "control exists: " + node_name)
		return
	b.pressed.emit()

func pick(view: Node, node_name: String, endpoint: String) -> void:
	var opt: OptionButton = find(view, node_name)
	for i in opt.item_count:
		if str(opt.get_item_metadata(i)) == endpoint:
			opt.select(i)
			opt.item_selected.emit(i)
			return
	check(false, "option %s offers %s" % [node_name, endpoint])

func ev_key(code: Key, ctrl := false, shift := false) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	e.ctrl_pressed = ctrl
	e.shift_pressed = shift
	return e

func _run() -> void:
	_model_section()
	_view_section()
	await _lab_section()
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)

# ------------------------------------------------------------------ the model through its bridge

func _model_section() -> void:
	var m = EditorModel.new()
	var kinds: Array = m.kinds()
	check(kinds.size() == 14 and kinds[0].kind == "start@1", "the palette comes from the registry: 14 kinds")
	var s: Dictionary = m.state()
	check(s.nodes.size() == 1 and s.nodes[0].id == "start" and s.validation.ok, "a new document holds a start node and validates")
	check(m.add_node("heat@1").id == "heat" and m.add_node("find@1").id == "find", "nodes get ids from their kind")
	var bad: Dictionary = m.connect_ports("find.target", "start.out")
	check(not bad.ok and bad.reason == "UnknownPort", "an output used as a target is refused: " + bad.text)
	m.add_node("read@1")
	var mismatch: Dictionary = m.connect_ports("read.obs", "heat.target")
	check(not mismatch.ok and mismatch.text == "TypeMismatch at read.obs>heat.target", "type mismatch refused verbatim: " + mismatch.text)
	check(m.remove_node("read").ok, "an unwanted node is removed")
	check(m.connect_ports("find.target", "heat.target").ok and m.connect_ports("start.out", "heat.in").ok, "matching ports connect")
	check(m.state().validation.ok, "start + find + heat is valid")
	var graph: Dictionary = m.to_graph()
	var parsed: Variant = JSON.parse_string(JSON.stringify(graph))
	var twin = EditorModel.new()
	check(twin.load_graph(parsed, JSON.parse_string(JSON.stringify(m.layout()))).ok and JSON.stringify(twin.to_graph()) == JSON.stringify(graph),
		"JSON text round trip (ints come back as floats) loads to the same graph")
	var model = MagicModel.new()
	var cast: Dictionary = model.cast_graph(graph, "amber", true)
	check(cast.accepted and cast.rows.size() == 1 and cast.rows[0].action == "heat" and model.mana == 98, "the editor's graph casts through the bridge: heat applied, debited")
	check(m.undo() and m.undo() and m.state().edges.size() == 0 and m.redo() and m.state().edges.size() == 1, "undo and redo through the bridge")
	# the keep-warm controller (GS21's graph, built by editor operations) on a cold stone: 12 beats of heating
	var warm = EditorModel.new()
	check(warm.example("keep-warm").ok and warm.state().validation.ok, "keep-warm example built by editor operations validates")
	var slate = MagicModel.new()
	var cold: Dictionary = slate.cast_graph(warm.to_graph(), "slate", true)
	var heats := 0
	for b in range(1, 13):
		heats += slate.advance(b, true).rows.size()
	check(cold.accepted and heats == 12 and slate.mana == 76 and slate.targets.slate.temperature == 80, "keep-warm heats a cold stone on each of 12 beats (%d heats, mana %d)" % [heats, slate.mana])
	var refused: Dictionary = twin.load_graph({"schema": "mao.spellgraph/9", "nodes": [], "edges": []})
	check(not refused.ok and refused.reason == "UnknownSchema", "load of a newer schema is refused: " + refused.text)

# ------------------------------------------------------------------ the view

func _view_section() -> void:
	var made := make_view("a")
	var host = made[0]
	var view = made[1]
	check(view.visible and view.is_open and find(view, "palette_heat_1") != null and find(view, "palette_wait_2") != null, "view builds with a palette button per kind")
	check(find(view, "card_start") != null and "valid" in view._validation.text.to_lower(), "the start card and a validation line are shown: " + view._validation.text)
	# Build: start -> wait(2) -> heat, find -> heat.target, only through UI signals.
	for kind in ["find_1", "wait_1", "heat_1"]: press(view, "palette_" + kind)
	check(find(view, "card_find") != null and find(view, "card_wait") != null and find(view, "card_heat") != null, "pressing the palette adds cards")
	check(view._validation.text.begins_with("Invalid: MissingInput"), "validation shows the core's reason verbatim: " + view._validation.text)
	# a wrong pick is refused and shown with its place; the input falls back to (none)
	pick(view, "input_heat_target", "start.out")
	check(view.message_text == "Refused: TypeMismatch at start.out>heat.target" and view.editor.state().edges.size() == 0,
		"picking an incompatible source is refused, message verbatim: " + view.message_text)
	pick(view, "input_heat_target", "find.target")
	pick(view, "input_wait_in", "start.out")
	pick(view, "input_heat_in", "wait.out")
	check(view._validation.text == "Graph is valid." and view.editor.state().edges.size() == 3, "three selections connect the graph: " + view._validation.text)
	# parameters: beats 0 is the validator's BadParam, not the view's opinion
	var beats: SpinBox = find(view, "param_wait_beats")
	beats.value = 0
	check(view._validation.text == "Invalid: BadParam at wait", "a bad parameter shows the validator's verdict: " + view._validation.text)
	var mana_before: int = host.model.mana
	var counts_before: int = host.model.cast_count
	var refused: Dictionary = view.cast()
	check(not refused.accepted and refused.reason == "BadParam" and host.model.mana == mana_before and host.model.cast_count == counts_before
		and "Cast refused: BadParam" in view.message_text and host.applied.is_empty(), "casting an invalid graph is refused, nothing debited or counted")
	beats.value = 2
	check(view._validation.text == "Graph is valid.", "fixing the parameter validates again")
	# cast on the beat clock
	var target: OptionButton = find(view, "target_option")
	target.select(target.item_count - 1)
	var id: String = view.selected_target()
	var ok: Dictionary = view.cast()
	check(ok.accepted and view.run.active and host.model.mana == 100, "valid cast accepted at beat 0, the wait defers the heat: target " + id)
	check(view.cast().get("reason", "") == "busy" and host.model.cast_count == 1, "a second cast while one runs is refused as busy")
	view.step_beat()
	check(host.applied.is_empty() and host.model.mana == 100, "beat 1: nothing yet")
	view.tick(0.4)
	check(host.model.beat() == 1, "tick below a beat does not step")
	view.tick(0.7)
	check(host.model.beat() == 2 and host.model.mana == 98 and host.applied.size() == 1 and host.applied[0][0] == "heat" and host.applied[0][1] == id,
		"the clock reaches beat 2: heat applied once and debited, handed to the world")
	var text: String = "\n".join(view.trace_lines)
	check("beat 2  heat heat: applied, cost 2, energy" in text and "Cast accepted (instance 1)" in text and not view.run.active,
		"the trace shows the row; the run ends: " + text.replace("\n", " | "))
	# a refused row (no contact) appears in the trace with its status and costs nothing
	view.host.contact = false
	view.editor.new_document()
	view.refresh()
	view.editor.example("heat-after-wait")
	view.refresh()
	view.cast(); view.step_beat(); view.step_beat()
	var t2: String = "\n".join(view.trace_lines)
	check("refused (out of contact)" in t2 and host.model.mana == 98, "a rejected action shows in the trace as refused and costs nothing")
	view.host.contact = true
	# undo / redo by button and by key
	view.editor.new_document()
	view.refresh()
	press(view, "palette_anchor_1")
	check(find(view, "card_anchor") != null and not find(view, "undo").disabled, "undo is enabled after an edit")
	press(view, "undo")
	check(find(view, "card_anchor") == null and find(view, "redo") != null and not find(view, "redo").disabled, "undo button removes the node; redo enables")
	check(view.handle_key(ev_key(KEY_Y, true)) and find(view, "card_anchor") != null, "Ctrl+Y redoes")
	check(view.handle_key(ev_key(KEY_Z, true)) and find(view, "card_anchor") == null, "Ctrl+Z undoes")
	check(view.handle_key(ev_key(KEY_Z, true, true)) and find(view, "card_anchor") != null, "Ctrl+Shift+Z redoes")
	# examples
	view._examples.select(1)
	press(view, "example_load")
	check(view.editor.state().nodes.size() == 18 and view._validation.text == "Graph is valid." and find(view, "card_wlat") != null, "the keep-warm example loads and validates")
	# save / load: its own file, junk and newer files refused
	check(view.save_graph() and FileAccess.file_exists(view.save_path), "save writes the graph file")
	var saved_graph := JSON.stringify(view.editor.to_graph())
	press(view, "new")
	check(view.editor.state().nodes.size() == 1, "new document")
	press(view, "load")
	check(JSON.stringify(view.editor.to_graph()) == saved_graph and view.message_text == "Loaded the saved graph.", "load restores the saved graph exactly")
	for junk in ['{"format":"mao.workbench/9","graph":{}}', 'not json', '{"format":"mao.workbench/1","graph":{"schema":"mao.spellgraph/1","nodes":[{"id":"x","kind":"frob@1"}],"edges":[]}}']:
		var f := FileAccess.open(view.save_path, FileAccess.WRITE)
		f.store_string(junk)
		f.close()
		check(not view.load_graph_file() and JSON.stringify(view.editor.to_graph()) == saved_graph, "refused file leaves the graph unchanged: " + view.message_text)
	check(view.message_text == "Load refused: UnknownNodeKind at x. The graph is unchanged.", "an unloadable graph reports the core's reason verbatim")
	# keyboard: focus order and Esc
	var order: Array = []
	_collect_focusable(view, order)
	var idx_undo: int = order.find(find(view, "undo"))
	var idx_pal: int = order.find(find(view, "palette_heat_1"))
	var idx_card: int = order.find(find(view, "remove_wlat"))
	var idx_cast: int = order.find(find(view, "cast"))
	check(idx_undo >= 0 and idx_undo < idx_pal and idx_pal < idx_card and idx_card < idx_cast, "focus order: toolbar, palette, cards, cast")
	var all_focusable := true
	for c in order:
		if c.focus_mode == Control.FOCUS_NONE:
			all_focusable = false
			print("not focusable: ", c.get_path())
	check(order.size() > 40 and all_focusable, "every button, option and field takes keyboard focus (%d controls)" % order.size())
	var closed_signals := [0]
	view.closed.connect(func() -> void: closed_signals[0] += 1)
	check(view.handle_key(ev_key(KEY_ESCAPE)) and not view.visible and closed_signals[0] == 1, "Esc closes and signals")
	check(not view.handle_key(ev_key(KEY_ESCAPE)), "keys are ignored while closed")
	view.toggle()
	check(view.visible, "toggle reopens")
	host.queue_free()
	view.queue_free()

func _collect_focusable(node: Node, out: Array) -> void:
	for child in node.get_children():
		# A SpinBox is not itself focusable: its inner line edit is the keyboard target.
		if child is SpinBox: out.append(child.get_line_edit())
		elif child is BaseButton or child is LineEdit: out.append(child)
		_collect_focusable(child, out)

# ------------------------------------------------------------------ the lab

func _lab_section() -> void:
	var scene = World.instantiate()
	scene.requested_backend = "handmade"
	root.add_child(scene)
	await physics_frame
	await physics_frame
	var wb = scene.workbench
	check(wb != null and not wb.is_open and not wb.visible, "the lab builds the workbench closed")
	scene._input(ev_key(KEY_TAB))
	check(wb.is_open and wb.visible, "Tab opens it")
	var recipe_before: Array = scene.recipe.duplicate()
	scene._input(ev_key(KEY_2))
	check(scene.recipe == recipe_before, "while open the lab ignores the recipe keys")
	scene.model.try_spend(7)
	scene._input(ev_key(KEY_R))
	check(scene.model.mana == 93, "while open the lab ignores R (typing in a field cannot reset the world)")
	check(wb.handle_key(ev_key(KEY_ESCAPE)) and not wb.is_open, "Esc closes it")
	scene._input(ev_key(KEY_2))
	check(scene.recipe == ["push"], "the old recipe keys work again")
	scene._input(ev_key(KEY_1))
	var rows: Array = scene._apply_cast("amber", true, Vector3.FORWARD)
	check(rows[0].status == "ok" and scene.model.mana == 91, "the legacy recipe path still casts and debits")
	# a workbench cast through the real lab: mana via the same account, impulse path on push
	wb.open()
	wb.editor.example("heat-after-wait")
	wb.refresh()
	var before: int = scene.model.mana
	var cast: Dictionary = wb.cast()
	check(cast.accepted and scene.model.mana == before, "workbench cast through the lab's model accepted, deferred")
	wb.step_beat(); wb.step_beat()
	check(scene.model.mana == before - 2, "the heat debits the one shared mana account")
	# a refused workbench cast never debits
	wb.editor.new_document()
	wb.editor.add_node("heat@1")
	wb.refresh()
	var mana: int = scene.model.mana
	var count: int = scene.model.cast_count
	var bad: Dictionary = wb.cast()
	check(not bad.accepted and scene.model.mana == mana and scene.model.cast_count == count, "an invalid workbench cast leaves mana and the cast counter alone")
	wb.close()
	# the world save stays valid with the workbench in play
	scene._save()
	scene.model.try_spend(5)
	scene._load()
	check(scene.model.mana == mana, "F5/F9 world save and load still work (saved mana restored)")
	# a reset replaces the model; the workbench reads it through the host, not a stale reference
	scene._reset()
	check(wb.host.model == scene.model and scene.model.mana == 100, "reset: the workbench follows the lab's new model")
	scene.queue_free()
