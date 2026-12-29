extends SceneTree
## The HUD and the shared interface parts (ui/), headless: the lab's own keys and casts drive them, and what they show must be
## what the model says. How they LOOK is for tools/screenshot.
const ViewSettings = preload("res://view/view_settings.gd")
const Rules = preload("res://scripts/focus_rules.gd")
const World = preload("res://scenes/world.tscn")
const Controls = preload("res://scripts/controls.gd")
const Text = preload("res://scripts/workbench_text.gd")
const EditorModel = preload("res://adapters/magic_editor_model.gd")
const HelpPanel = preload("res://ui/help_panel.gd")
const Hud = preload("res://ui/hud.gd")
const Icons = preload("res://ui/icons.gd")
const Reticle = preload("res://ui/reticle.gd")
const StepBook = preload("res://ui/step_book.gd")
const ToastStack = preload("res://ui/toast_stack.gd")
var checks := 0
var failures := 0

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func _initialize() -> void:
	ViewSettings.starts_in_third = false  # this suite places the camera at the eyes
	call_deferred("_run")

func _run() -> void:
	_tables_section()
	var scene = World.instantiate()
	scene.requested_backend = "handmade"
	root.add_child(scene)
	await physics_frame
	await physics_frame
	_pages_section(scene)
	await _play_section(scene)
	_board_section(scene)
	scene.queue_free()
	await process_frame
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)

# ------------------------------------------------------------------ the tables behind the pictures

func _tables_section() -> void:
	var missing: Array = []
	for action in Controls.BINDINGS:
		if Controls.BINDINGS[action].scope != "workbench" and not action in HelpPanel.actions(): missing.append(action)
	check(missing.is_empty(), "the controls page lists every lab and world action: missing " + str(missing))
	missing = []
	for groups in HelpPanel.COLUMNS:
		for group in groups:
			for key in [group[0]] + group[1].map(func(row: Array) -> String: return row[0]):
				if not Text.S.has(key): missing.append(key)
	for slot in Hud.SLOTS:
		if not Text.S.has(slot[1]) or not Icons.has(slot[0]): missing.append(slot[0])
	check(missing.is_empty(), "every help row and slot has words, every slot an icon: missing " + str(missing))
	missing = []
	var listed: Array = []
	for group in StepBook.groups(EditorModel.new().kinds().map(func(k: Dictionary) -> String: return k.kind)): listed.append_array(group.kinds)
	for k in EditorModel.new().kinds():
		if StepBook.title(k.kind) == k.kind or StepBook.icon(k.kind) == "node" or listed.count(k.kind) != 1: missing.append(k.kind)
	check(missing.is_empty() and listed.size() == 16, "every step kind of the core has a name, an icon and one place in the palette: missing " + str(missing))
	check(StepBook.title("frob@7") == "frob@7" and StepBook.groups(["frob@7"])[0].kinds == ["frob@7"], "a kind the table does not know still shows, under its raw id")

# ------------------------------------------------------------------ F1, F3 and the workbench

func _pages_section(scene) -> void:
	var hud = scene.hud
	check(not hud.debug.visible and not hud.help.visible, "normal play shows neither the debug overlay nor the controls page")
	scene._input(Controls.action_event(Controls.DEBUG))
	hud.debug.set_rows(scene._debug_rows())
	check(hud.debug.visible and scene.model.backend_name() in hud.debug.text() and scene.terrain.backend_name() in hud.debug.text(), "F3 shows the debug overlay with both backends")
	scene._input(Controls.action_event(Controls.DEBUG))
	check(not hud.debug.visible, "F3 hides it again")
	scene._input(Controls.action_event(Controls.HELP))
	scene._input(Controls.action_event(Controls.RECIPE_PUSH))
	scene.model.try_spend(5)
	scene._input(Controls.action_event(Controls.RESET))
	check(hud.help.visible and scene.recipe == ["heat"] and scene.model.mana == 95, "F1 opens the controls page and the lab ignores its keys behind it")
	scene._input(Controls.action_event(Controls.RELEASE_CURSOR))
	check(not hud.help.visible, "Esc closes the controls page")
	scene._input(Controls.action_event(Controls.HELP))
	scene._input(Controls.action_event(Controls.WORKBENCH_OPEN))
	check(scene.workbench.is_open and not hud.visible and not hud.help.visible, "Tab opens the workbench over it; the HUD and the page are hidden")
	scene.workbench.close()
	check(hud.visible, "closing the workbench brings the HUD back")
	scene._reset()

# ------------------------------------------------------------------ what the HUD says while playing

func _play_section(scene) -> void:
	var hud = scene.hud
	check(hud.gauge.mana == 100 and hud.slots[0].selected and not hud.material_chip.visible, "at the start: full gauge, heat selected, no material count")
	check(hud.slots[3].available and not hud.slots[4].available, "fill is dimmed while no material is held, dig is not")
	scene._apply_cast("amber", true, Vector3.FORWARD)
	check(hud.gauge.mana == scene.model.mana and scene.model.mana == 98 and not hud.gauge.is_flashing(), "the gauge follows the model after a cast")
	check(hud.toasts.last_kind == "ok" and hud.toasts.last_text == Text.t("action_done", ["Heat", 2]), "the cast is announced: " + hud.toasts.last_text)
	scene._apply_cast("amber", false, Vector3.FORWARD)
	check(hud.gauge.mana == 98 and hud.gauge.is_flashing() and hud.toasts.last_kind == "refused" and Text.reason("OutOfContact") in hud.toasts.last_text,
		"a refused cast flashes the gauge, spends nothing and says why: " + hud.toasts.last_text)
	scene._input(Controls.action_event(Controls.TOOL_CUT))
	check(hud.slots[3].selected and not hud.slots[0].selected and hud.material_chip.visible, "a terrain tool shows its slot and the material count")
	scene._work(Vector3i(7, 2, 10), false, true)
	scene._update_hud()
	check(hud.slots[4].available, "with one block held, fill is available")
	scene.model.try_spend(scene.model.mana - 2)
	scene._update_hud()
	check(not hud.slots[3].available and hud.slots[4].available and hud.slots[0].available, "at 2 mana dig is dimmed, fill is not, and heat (whose price the lab does not know) never is")
	scene._reset()
	var stack := ToastStack.new(hud.tokens)
	root.add_child(stack)
	for i in 3: stack.push("same", "info")
	check(stack.get_child_count() == 1, "a repeated message counts up instead of stacking")
	for i in 5: stack.push("message %d" % i, "info")
	check(stack.get_child_count() == ToastStack.MAX_SHOWN, "at most %d messages are shown" % ToastStack.MAX_SHOWN)
	stack.queue_free()
	# aim at amber as the mouse would, and let the lab's own ray decide
	scene.camera.look_at(scene.objects.amber.global_position)
	for i in ceili(Rules.DWELL * Engine.physics_ticks_per_second) + 2: await physics_frame
	check(scene.last_target == "amber" and hud.reticle.state == (Reticle.REACH if scene.last_contact else Reticle.FAR) and "amber" in hud.visible_tags(), "the stone that is looked at gets its name tag and the crosshair answers")
	scene.camera.look_at(scene.camera.global_position + Vector3(0.1, 5, 0.1))
	for i in ceili(Rules.LINGER * Engine.physics_ticks_per_second) + 2: await physics_frame
	check(hud.reticle.state == Reticle.IDLE and hud.visible_tags().is_empty(), "looking at the sky: plain crosshair, no tags")

# ------------------------------------------------------------------ the workbench board

func _board_section(scene) -> void:
	var wb = scene.workbench
	wb.open()
	wb.editor.example("keep-warm")
	wb.refresh()
	var board = wb._board
	var column := {}
	for i in board._columns.size():
		for c in board._columns[i]: column[c.node.id] = i
	var left_to_right: bool = board._edges.all(func(e: Dictionary) -> bool: return column[e.from[0]] < column[e.to[0]])
	check(board._columns.size() > 2 and left_to_right and board.get_child_count() == 18, "the board lays the 18 cards out in columns that follow the connections")
	wb.editor.new_document()
	for kind in ["heat@1", "push@1"]: wb.editor.add_node(kind)
	wb.editor.connect_ports("heat.done", "push.in")
	wb.editor.connect_ports("push.done", "heat.in")
	wb.refresh()
	check(board.get_child_count() == 3 and board._columns.size() <= 4, "a graph that loops still gets a finite layout")
	var where := str(wb.editor.state().validation.where)
	var marked: Array = board.get_children().filter(func(c) -> bool: return c._problem.visible).map(func(c) -> String: return c.node.id)
	check(marked.size() <= 1 and (marked.is_empty() or marked[0] in where), "the validator's complaint marks the card it names (%s): %s" % [where, str(marked)])
	wb.editor.new_document()
	wb.editor.add_node("heat@1")
	wb.refresh()
	check(board.card("heat")._problem.visible and not board.card("start")._problem.visible, "an unwired heat step is marked, the start is not")
	wb.close()
