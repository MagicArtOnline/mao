extends SceneTree
## The spell workbench, headless: the editor model through its bridge, the view tree driven by the signals the
## controls emit, and the lab wiring (Tab, mouse/key swallowing, old recipes, saves). How it looks
## is for tools/screenshot; nothing here says so.
const World = preload("res://scenes/world.tscn")
const Workbench = preload("res://scripts/spell_workbench.gd")
const Controls = preload("res://scripts/controls.gd")
const Text = preload("res://scripts/workbench_text.gd")
const EventLog = preload("res://scripts/event_log.gd")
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

## A press of an action by name: the tests drive the table in scripts/controls.gd, never a key code.
func act(action: String) -> InputEventAction:
	return Controls.action_event(action)

func _run() -> void:
	_model_section()
	_view_section()
	await _lab_section()
	_controls_section()
	_codes_section()
	_log_section()
	_order_section()
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)

# ------------------------------------------------------------------ the model through its bridge

func _model_section() -> void:
	var m = EditorModel.new()
	var kinds: Array = m.kinds()
	check(kinds.size() == 16 and kinds[0].kind == "start@1", "the palette comes from the registry: 16 kinds")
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
	# D141: each of the 12 ticks reads the stone and requests a heat that lands one beat later, so the first tick heats nothing
	# and the twelfth tick's heat lands at beat 13. Boundaries are passed one by one (D147).
	var heats := 0
	var first_beat_rows: int = slate.advance(1, true).rows.size()
	for b in range(2, 13):
		heats += slate.advance(b, true).rows.size()
	check(cold.accepted and first_beat_rows == 0 and heats == 11 and slate.mana == 78 and slate.targets.slate.temperature == 75,
		"keep-warm: no heat at beat 1, then one heat per beat to beat 12 (%d heats, mana %d)" % [heats, slate.mana])
	heats += slate.advance(13, true).rows.size()
	check(heats == 12 and slate.mana == 76 and slate.targets.slate.temperature == 80 and slate.active_instances() == 0,
		"keep-warm: the twelfth tick's heat lands at beat 13 and the loop is done: 12 heats, mana 76")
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
	var val: Dictionary = view.editor.state().validation
	check(val.reason == "MissingInput" and view._validation.text == Text.t("validation_bad", [Text.reason("MissingInput", str(val.where))]), "validation shows the reason from the text table, with its place: " + view._validation.text)
	# a wrong pick is refused and shown with its place; the input falls back to (none)
	pick(view, "input_heat_target", "start.out")
	check(view.message_text == Text.t("param_refused", [Text.reason("TypeMismatch", "start.out>heat.target")]) and view.editor.state().edges.size() == 0,
		"picking an incompatible source is refused by its code and place: " + view.message_text)
	pick(view, "input_heat_target", "find.target")
	pick(view, "input_wait_in", "start.out")
	pick(view, "input_heat_in", "wait.out")
	check(view._validation.text == "Graph is valid." and view.editor.state().edges.size() == 3, "three selections connect the graph: " + view._validation.text)
	# parameters: beats 0 is the validator's BadParam, not the view's opinion
	var beats: SpinBox = find(view, "param_wait_beats")
	beats.value = 0
	check(view.editor.state().validation.reason == "BadParam" and view._validation.text == Text.t("validation_bad", [Text.reason("BadParam", "wait")]), "a bad parameter shows the validator's verdict by code: " + view._validation.text)
	var mana_before: int = host.model.mana
	var counts_before: int = host.model.cast_count
	var refused: Dictionary = view.cast()
	check(not refused.accepted and refused.reason == "BadParam" and host.model.mana == mana_before and host.model.cast_count == counts_before
		and Text.t("cast_refused", [Text.reason("BadParam")]) in view.message_text and host.applied.is_empty(), "casting an invalid graph is refused, nothing debited or counted")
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
	check("refused (%s)" % Text.reason("OutOfContact") in t2 and host.model.mana == 98, "a rejected action shows in the trace as refused and costs nothing")
	view.host.contact = true
	# undo / redo by button and by key
	view.editor.new_document()
	view.refresh()
	press(view, "palette_anchor_1")
	check(find(view, "card_anchor") != null and not find(view, "undo").disabled, "undo is enabled after an edit")
	press(view, "undo")
	check(find(view, "card_anchor") == null and find(view, "redo") != null and not find(view, "redo").disabled, "undo button removes the node; redo enables")
	check(view.handle_key(act(Controls.WORKBENCH_REDO)) and find(view, "card_anchor") != null, "Ctrl+Y redoes")
	check(view.handle_key(act(Controls.WORKBENCH_UNDO)) and find(view, "card_anchor") == null, "Ctrl+Z undoes")
	check(view.handle_key(act(Controls.WORKBENCH_REDO_ALT)) and find(view, "card_anchor") != null, "Ctrl+Shift+Z redoes")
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
	check(view.message_text == Text.t("load_refused", [Text.reason("UnknownNodeKind", "x")]), "an unloadable graph reports the core's reason verbatim")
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
	check(view.handle_key(act(Controls.WORKBENCH_CLOSE)) and not view.visible and closed_signals[0] == 1, "Esc closes and signals")
	check(not view.handle_key(act(Controls.WORKBENCH_CLOSE)), "keys are ignored while closed")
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
	scene._input(act(Controls.WORKBENCH_OPEN))
	check(wb.is_open and wb.visible, "Tab opens it")
	var recipe_before: Array = scene.recipe.duplicate()
	scene._input(act(Controls.RECIPE_PUSH))
	check(scene.recipe == recipe_before, "while open the lab ignores the recipe keys")
	scene.model.try_spend(7)
	scene._input(act(Controls.RESET))
	check(scene.model.mana == 93, "while open the lab ignores R (typing in a field cannot reset the world)")
	check(wb.handle_key(act(Controls.WORKBENCH_CLOSE)) and not wb.is_open, "Esc closes it")
	scene._input(act(Controls.RECIPE_PUSH))
	check(scene.recipe == ["push"], "the old recipe keys work again")
	scene._input(act(Controls.RECIPE_HEAT))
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

# ------------------------------------------------------------------ controls (issue 40)

func _controls_section() -> void:
	Controls.install()
	var all_bound := true
	var all_match := true
	for action in Controls.BINDINGS:
		if not InputMap.has_action(action): all_bound = false
		elif not Controls.key_event_for(action).is_action(action, true): all_match = false
	check(all_bound and all_match, "every action in the table is in the InputMap and its own key matches it (%d actions)" % Controls.BINDINGS.size())
	# no two actions share a key unless the table says that is on purpose
	var seen := {}
	var clashes: Array = []
	for action in Controls.BINDINGS:
		for row in Controls.BINDINGS[action].keys:
			var id := "%s/%s/%s/%s" % [row.key, row.get("ctrl", false), row.get("shift", false), row.get("alt", false)]
			if seen.has(id) and not ([seen[id], action] in Controls.SHARED_KEYS or [action, seen[id]] in Controls.SHARED_KEYS):
				clashes.append([seen[id], action])
			seen[id] = action
	check(clashes.is_empty(), "no key is bound to two actions except the declared shared pairs: " + str(clashes))
	# real key events, as the keyboard sends them: Ctrl+Z is undo and only undo, Ctrl+Shift+Z the second redo and only that
	var ctrl_z := InputEventKey.new(); ctrl_z.physical_keycode = KEY_Z; ctrl_z.pressed = true; ctrl_z.ctrl_pressed = true
	var ctrl_shift_z := ctrl_z.duplicate(); ctrl_shift_z.shift_pressed = true
	check(Controls.pressed(ctrl_z, Controls.WORKBENCH_UNDO) and not Controls.pressed(ctrl_z, Controls.WORKBENCH_REDO_ALT)
		and Controls.pressed(ctrl_shift_z, Controls.WORKBENCH_REDO_ALT) and not Controls.pressed(ctrl_shift_z, Controls.WORKBENCH_UNDO),
		"real key events resolve through the table, modifiers exactly")
	var echo := ctrl_z.duplicate(); echo.echo = true
	check(not Controls.pressed(echo, Controls.WORKBENCH_UNDO), "a key repeat is not a press")
	# rebinding is one edit: move RESET to another key and the lab's check follows
	var old_events := InputMap.action_get_events(Controls.RESET)
	InputMap.action_erase_events(Controls.RESET)
	var p_key := InputEventKey.new(); p_key.physical_keycode = KEY_P; p_key.pressed = true
	InputMap.action_add_event(Controls.RESET, p_key)
	check(Controls.pressed(p_key.duplicate(), Controls.RESET), "after rebinding, the new key does the action")
	var r_key := InputEventKey.new(); r_key.physical_keycode = KEY_R; r_key.pressed = true
	check(not Controls.pressed(r_key, Controls.RESET), "and the old key no longer does")
	InputMap.action_erase_events(Controls.RESET)
	for e in old_events: InputMap.action_add_event(Controls.RESET, e)
	# no raw key constants outside the table
	var offenders: Array = []
	var dir := DirAccess.open("res://scripts")
	for f in dir.get_files():
		if f.ends_with(".gd") and f != "controls.gd" and FileAccess.get_file_as_string("res://scripts/" + f).contains("KEY_"):
			offenders.append(f)
	check(offenders.is_empty(), "no script outside controls.gd names a KEY_ constant: " + str(offenders))
	# the list in PLAY.md names every action
	var play := FileAccess.get_file_as_string("res://PLAY.md")
	var missing: Array = []
	for action in Controls.BINDINGS:
		if not play.contains("`%s`" % action): missing.append(action)
	check(not play.is_empty() and missing.is_empty(), "PLAY.md documents every action: missing " + str(missing))

# ------------------------------------------------------------------ codes (issue 39)

## The reason names declared by the core, read from its source so a new one cannot slip in without a text row.
func _core_names(file: String, enum_name: String) -> Array:
	var path := ProjectSettings.globalize_path("res://").path_join("../core/MAO.Core/" + file)
	if not FileAccess.file_exists(path): return []
	var src := FileAccess.get_file_as_string(path)
	var start := src.find("enum " + enum_name)
	if start < 0: return []
	var body := src.substr(src.find("{", start) + 1, src.find("}", start) - src.find("{", start) - 1)
	var names: Array = []
	for line in body.split("\n"):
		var name := line.strip_edges().trim_suffix(",").strip_edges()
		if name != "" and not name.begins_with("//") and name != "None" and name != "Applied": names.append(name)
	return names

func _codes_section() -> void:
	var graph_reasons := _core_names("Graph/GraphModel.cs", "GraphReason")
	var missing: Array = []
	for n in graph_reasons:
		if not Text.known(n): missing.append(n)
	check(graph_reasons.size() >= 20 and missing.is_empty(), "every core GraphReason has a text row (%d read from the core source): missing %s" % [graph_reasons.size(), str(missing)])
	var cast_statuses := _core_names("MagicModel.cs", "CastStatus")
	if cast_statuses.is_empty(): cast_statuses = ["InvalidRecipe", "UnknownAction", "NoTarget", "OutOfContact", "InvalidMovementOrReaction", "ThermalLimit", "InsufficientMana", "CounterLimit", "GraphInvalid", "TooManyInstances", "MemoryConflict", "ZoneNotAccessible"]
	missing = []
	for n in cast_statuses:
		if not Text.known(n): missing.append(n)
	check(missing.is_empty(), "every core CastStatus has a text row: missing " + str(missing))
	var unknown := Text.reason("SomethingNew")
	check(unknown != "" and "SomethingNew" in unknown and not Text.known("SomethingNew"), "an unknown code shows a visible generic text that contains the code: " + unknown)
	check(Text.reason("MissingInput", "h.target") == Text.reason("MissingInput") + " at h.target", "a place is appended to the text, not baked into it")
	# the codes a refused cast carries are the stable ones, not sentences
	var host := Host.new()
	host.model = MagicModel.new()
	root.add_child(host)
	var rows: Array = host.model.cast(["heat"], "amber", false)
	check(rows[0].code == "OutOfContact" and rows[0].status == "out of contact", "a legacy cast row carries the stable code next to its readable status")
	var bridged: Dictionary = host.model.cast_graph({"schema": "mao.spellgraph/1", "nodes": [], "edges": []}, "amber", true)
	check(not bridged.accepted and not Text.reason(str(bridged.reason)).is_empty() and Text.known(str(bridged.reason)), "a refused graph cast carries a code with a text row: " + str(bridged.reason))
	host.queue_free()

# ------------------------------------------------------------------ the local event log (issue 41)

func _read_lines(path: String) -> Array:
	var out: Array = []
	if not FileAccess.file_exists(path): return out
	for line in FileAccess.get_file_as_string(path).split("\n", false):
		out.append(JSON.parse_string(line))
	return out

func _log_section() -> void:
	var path := "user://wb-test-events.jsonl"
	for p in [path, path + ".1"]:
		if FileAccess.file_exists(p): DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	var log = EventLog.new()
	log.path = path
	check(not log.enabled, "a fresh log is off")
	log.record("cast", {"outcome": "ok"})
	check(not FileAccess.file_exists(path), "while off, nothing is written")
	check(not EventLog.shared().enabled or OS.get_environment("MAO_LAB_LOG") != "", "the shared log is off unless the environment or command line turns it on")
	log.enabled = true
	log.record("cast", {"outcome": "refused", "code": "BadParam", "beat": 3, "note": "free text with spaces", "where": "user://secret/file.json", "obj": {"a": 1}, "nan": NAN})
	var lines := _read_lines(path)
	check(lines.size() == 1 and lines[0].event == "cast" and lines[0].code == "BadParam" and lines[0].beat == 3 and lines[0].v == EventLog.FORMAT and lines[0].seq == 0,
		"an enabled log writes one JSON line with the fields given")
	check(not lines[0].has("note") and not lines[0].has("where") and not lines[0].has("obj") and not lines[0].has("nan") and log.dropped == 4,
		"free text, paths, containers and non-finite numbers are dropped and counted, never written")
	# size cap and rotation
	log.max_bytes = 1500
	for i in 200: log.record("beat", {"n": i})
	var size := FileAccess.open(path, FileAccess.READ).get_length()
	check(size <= 1500 and FileAccess.file_exists(path + ".1"), "the file stays under its cap and the old one is kept once as .1 (%d bytes)" % size)
	check(FileAccess.open(path + ".1", FileAccess.READ).get_length() <= 1500, "the rotated file is under the cap too")
	# the events the lab and workbench write, with codes and beats and no paths
	log = EventLog.new()
	log.path = path
	log.enabled = true
	for p in [path, path + ".1"]:
		if FileAccess.file_exists(p): DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	EventLog.use(log)
	var pair := make_view("log")
	var host = pair[0]; var view = pair[1]
	view.editor.new_document()
	view.editor.add_node("heat@1")
	view.refresh()
	var refused: Dictionary = view.cast()
	view.editor.example("heat-after-wait")
	view.refresh()
	var ok: Dictionary = view.cast()
	view.save_graph()
	view.load_graph_file()
	var events := _read_lines(path)
	var kinds: Array = []
	for e in events: kinds.append("%s:%s" % [e.event, e.get("outcome", "")])
	check("cast:refused" in kinds and "cast:ok" in kinds and "graph_save:ok" in kinds and "graph_load:ok" in kinds, "cast refused/ok and graph save/load are logged: " + str(kinds))
	var coded := false
	for e in events:
		if e.event == "cast" and e.get("outcome") == "refused" and e.get("code") == str(refused.reason): coded = true
	check(coded, "the refused cast is logged with its stable code (%s), not its English" % str(refused.reason))
	var text := FileAccess.get_file_as_string(path)
	check(not text.contains("user:") and not text.replace(EventLog.FORMAT, "").contains("/") and not text.contains("spell-workbench") and not text.contains("Cast refused"), "the log holds no path and no player-facing sentence")
	check(ok.accepted and events.back().seq == events.size() - 1, "lines are numbered in order")
	EventLog.use(null)
	host.queue_free()
	view.queue_free()
	for p in [path, path + ".1"]:
		if FileAccess.file_exists(p): DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

# ------------------------------------------------------------------ configuration order, semantic identity, safe trace (issue 50)

func _two_actions(m) -> void:
	m.add_node("find@1"); m.add_node("heat@1"); m.add_node("push@1")
	m.connect_ports("find.target", "heat.target"); m.connect_ports("find.target", "push.target")
	m.connect_ports("start.out", "heat.in"); m.connect_ports("start.out", "push.in")

func _node_ids(graph: Dictionary) -> Array:
	var ids: Array = []
	for n in graph.nodes: ids.append(n.id)
	return ids

func _order_section() -> void:
	# the model: stable consumer ids, an explicit order, geometry outside identity
	var m = EditorModel.new()
	_two_actions(m)
	var st: Dictionary = m.state()
	check(st.order.size() == 2 and st.order[0].consumer == "c1" and st.order[0].node == "heat" and st.order[1].node == "push", "the editor state lists the configuration order with consumer ids")
	var fp: String = st.fingerprint
	m.move_node("heat", 700, 300)
	check(m.state().fingerprint == fp and _node_ids(m.to_graph()) == ["start", "find", "heat", "push"], "dragging a card changes neither the fingerprint nor the graph")
	var moved: Dictionary = m.move_consumer("c2", 0)
	check(moved.ok and m.state().fingerprint != fp and _node_ids(m.to_graph()) == ["start", "find", "push", "heat"], "an authorized order edit changes the fingerprint and the graph the runtime reads")
	check(m.state().nodes[2].id == "heat", "the cards keep their own order; only the served order moved")
	var bad: Dictionary = m.move_consumer("c9", 0)
	check(not bad.ok and bad.reason == "BadOrder" and bad.where == "c9", "an unknown consumer is refused with its code and place: " + bad.text)
	check(m.undo() and m.state().fingerprint == fp and m.redo() and m.state().order[0].consumer == "c2", "undo and redo cover the order edit")

	# the view: the same signals the buttons emit
	var made := make_view("order")
	var host = made[0]
	var view = made[1]
	for kind in ["find_1", "heat_1", "push_1"]: press(view, "palette_" + kind)
	view.editor.connect_ports("find.target", "heat.target"); view.editor.connect_ports("find.target", "push.target")
	view.editor.connect_ports("start.out", "heat.in"); view.editor.connect_ports("start.out", "push.in")
	view.refresh()
	check("served 1 of 2" in find(view, "order_heat").text and "served 2 of 2" in find(view, "order_push").text, "each consumer card shows its place: " + find(view, "order_heat").text)
	check(find(view, "order_up_heat").disabled and find(view, "order_down_push").disabled, "the first cannot move earlier, the last cannot move later")
	check(find(view, "order_start") == null and find(view, "order_find") == null, "only action nodes carry an order control")
	var before_fp: String = view.editor.state().fingerprint
	press(view, "order_up_push")
	check(view.editor.state().order[0].node == "push" and "served 1 of 2" in find(view, "order_push").text and view.editor.state().fingerprint != before_fp,
		"pressing Earlier on push serves it first and is a semantic edit")
	check(view.message_text == Text.t("order_moved", ["c2", 1]), "the change is announced: " + view.message_text)
	press(view, "undo")
	check(view.editor.state().order[0].node == "heat" and view.editor.state().fingerprint == before_fp, "undo restores the order")
	view.editor.move_node("push", 5, 5)
	view.refresh()
	check(view.editor.state().fingerprint == before_fp and view.editor.state().order[0].node == "heat", "moving a card on the canvas is not a semantic edit")

	# persistence: version 2 keeps the order, version 1 migrates, a bad order is refused
	press(view, "order_up_push")
	check(view.save_graph(), "save with an edited order")
	var raw := FileAccess.get_file_as_string(view.save_path)
	var saved: Variant = JSON.parse_string(raw)
	check(saved is Dictionary and saved.format == "mao.workbench/2" and saved.order_version == 1 and saved.order[0].node == "push", "the file is version 2 and carries the order")
	press(view, "new")
	press(view, "load")
	check(view.editor.state().order[0].node == "push" and view.editor.state().order[0].consumer == "c2", "load restores the edited order and the consumer ids")
	var v1 := {"format": "mao.workbench/1", "graph": view.editor.to_graph(), "layout": view.editor.layout()}
	var f := FileAccess.open(view.save_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(v1)); f.close()
	press(view, "new")
	press(view, "load")
	check(view.message_text == "Loaded the saved graph." and view.editor.state().order[0].node == "push" and view.editor.state().order[0].consumer == "c1",
		"a version 1 file loads, its array order becomes the explicit order")
	for junk in [{"order": []}, {"order": [{"consumer": "c1", "node": "heat"}]}, {"order": "x"}, {"order": [{"consumer": "c1", "node": "heat"}, {"consumer": "c1", "node": "push"}]}]:
		var d: Dictionary = {"format": "mao.workbench/2", "graph": view.editor.to_graph(), "layout": {}, "order_version": 1}
		d.merge(junk)
		var g := FileAccess.open(view.save_path, FileAccess.WRITE)
		g.store_string(JSON.stringify(d)); g.close()
		var keep := JSON.stringify(view.editor.to_graph())
		check(not view.load_graph_file() and "order of the spell" in view.message_text and JSON.stringify(view.editor.to_graph()) == keep, "a hostile order is refused and the document is unchanged: " + JSON.stringify(junk))
	var future: Dictionary = {"format": "mao.workbench/2", "graph": view.editor.to_graph(), "layout": {}, "order_version": 2, "order": []}
	var h := FileAccess.open(view.save_path, FileAccess.WRITE)
	h.store_string(JSON.stringify(future)); h.close()
	check(not view.load_graph_file(), "an order version this build does not know is refused")

	# the safe trace beside the existing trace
	view.editor.new_document()
	view.refresh()
	view.editor.example("heat-after-wait")
	view.refresh()
	var cast: Dictionary = view.cast()
	check(cast.accepted and cast.entries is Array, "a cast result carries the safe projection")
	view.step_beat(); view.step_beat()
	var kinds: Array = []
	for line in view.safe_lines: kinds.append(line)
	var joined := "\n".join(view.safe_lines)
	check("h request requested" in joined and "h result committed" in joined and "committed.cost=2" in joined, "the safe trace shows the request and its result apart: " + joined.replace("\n", " | "))
	check(find(view, "safe_trace").text == joined and not ("ThermalLimit" in joined), "the safe trace is shown in the view, with no engine status name")
	# D145: the workbench shows exactly the observation the runtime produced, in the log and in the safe trace
	var tm = MagicModel.new()
	for zone in ["potside", "water"]:
		var tg := {"schema": "mao.spellgraph/1", "nodes": [{"id": "start", "kind": "start@1"}, {"id": "f", "kind": "find@1", "params": {"id": zone}},
			{"id": "r", "kind": "read@2", "params": {"property": "temperature"}}, {"id": "k", "kind": "const@1", "params": {"type": "temperature", "value": 50}},
			{"id": "c", "kind": "compare@1", "params": {"op": "lt"}}, {"id": "g", "kind": "when@1"}],
			"edges": [{"from": "f.target", "to": "r.target"}, {"from": "r.obs", "to": "c.lhs"}, {"from": "k.value", "to": "c.rhs"}, {"from": "c.result", "to": "g.cond"}, {"from": "start.out", "to": "g.in"}]}
		var tt: Dictionary = tm.cast_graph(tg, "amber", true)
		var line: String = view.format_trace(0, tt)[0]
		var safe: String = "\n".join(view.format_entries(tt.entries))
		var rd: Dictionary = tt.reads[0]
		if zone == "potside":
			check(line == "beat 0  r read potside by touch.band3: cold 0..49 (sampled at beat 0, valid for 3 beats)" and "observed.range=0..49" in safe and "observed.region=potside" in safe and "observed.band=cold" in safe,
				"a known typed read is the same text in the log and the safe trace: " + line)
		else:
			check(rd.absent and line == "beat 0  r read water by touch.band3: unknown, cannot be reached by touch (sampled at beat 0)" and "observed.unknownBecause=cannot be reached by touch" in safe and not ("observed.range" in safe),
				"an unknown typed read says why, in the log and in the safe trace: " + line)
	view.host.contact = false
	view.editor.new_document(); view.refresh(); view.editor.example("heat-after-wait"); view.refresh()
	view.safe_lines = PackedStringArray()
	view.sync_to_model(Vector3.FORWARD, false)
	check(view.safe_lines.is_empty() and find(view, "safe_trace").text == Text.t("trace_empty"), "a model replaced by load drops the safe trace with the other trace")
	var entry := {"beat": 3, "instance": 2, "sequence": 5, "node": "h", "kind": "result", "state": "rejected", "fields": {"knownReason": "condition not verified"}}
	check(view.format_entries([entry])[0] == "beat 3  instance 2  #5  h result rejected  knownReason=condition not verified", "an entry formats with its instance and sequence: " + view.format_entries([entry])[0])
