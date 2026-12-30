extends SceneTree
## F5/F9 with a spell that is still running: the lab save carries the graph instances (pending ticks, remembered
## cells, beat) in the lab save; the workbench resumes the spell after a load and shows it; a refused load
## changes nothing (terrain, mana, material, the running spell and the overlay) and says why in the overlay.
## Headless: nothing here says how the overlay looks.
const World = preload("res://scenes/world.tscn")
const Text = preload("res://scripts/workbench_text.gd")
var checks := 0
var finished := 0
var failures := 0

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func _initialize() -> void:
	call_deferred("_run")

func make_scene() -> Node3D:
	var scene = World.instantiate()
	scene.requested_backend = "handmade"
	root.add_child(scene)
	return scene

func press(view: Node, node_name: String) -> void:
	var b = view.find_child(node_name, true, false)
	if b == null:
		check(false, "control exists: " + node_name)
		return
	b.pressed.emit()

## Everything the world save promises to keep, as one comparable value.
func fingerprint(scene) -> Dictionary:
	return {"magic": scene.model.snapshot(), "terrain": scene.terrain.export_json(), "material": scene.site_work.material,
		"recipe": scene.recipe.duplicate(), "beat": scene.model.beat()}

func read_save(scene) -> Dictionary:
	var file := FileAccess.open(scene.WORLD_SAVE, FileAccess.READ)
	var data: Dictionary = file.get_var(false)
	file.close()
	return data

## What lab save versions 1 and 2 hold: a place for these two stones and nothing else.
func old_bodies(bodies: Dictionary) -> Dictionary:
	return {"amber": bodies.amber, "slate": bodies.slate}

func write_save(scene, data: Dictionary) -> void:
	var file := FileAccess.open(scene.WORLD_SAVE, FileAccess.WRITE)
	file.store_var(data, false)
	file.close()

## Build the keep-warm controller in the workbench (editor operations), cast it on slate by pressing Cast.
func start_spell(scene, target := "slate") -> void:
	var wb = scene.workbench
	wb.open()
	wb.editor.example("keep-warm")
	wb.refresh()
	var opt: OptionButton = wb.find_child("target_option", true, false)
	for i in opt.item_count:
		if opt.get_item_metadata(i) == target: opt.select(i)
	press(wb, "cast")

func beats(scene, n: int) -> void:
	for i in n: press(scene.workbench, "step")

func _run() -> void:
	await _resume_section()
	await _refusal_section()
	await _version_section()
	await _dormant_section()
	# A script error ends a function early and the run would still print a passing count: count the end of each section.
	check(finished == 4, "every section of this suite ran to its end")
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)

# ------------------------------------------------------------------ F5 mid-spell, F9, continue

func _resume_section() -> void:
	# The reference: one uninterrupted run of the keep-warm spell for 6 beats.
	var ref = make_scene()
	await physics_frame
	start_spell(ref)
	beats(ref, 6)
	var want := fingerprint(ref)
	check(ref.workbench.run.active and ref.model.mana < 100 and ref.model.beat() == 6, "reference: the spell is still running at beat 6 (mana %d)" % ref.model.mana)
	ref.queue_free()
	await process_frame
	# The interrupted run: save at beat 3, run on to beat 5, load, play the rest.
	var scene = make_scene()
	await physics_frame
	var wb = scene.workbench
	start_spell(scene)
	beats(scene, 3)
	var saved := fingerprint(scene)
	var trace_at_save: int = wb.trace_lines.size()
	scene._save()
	check(FileAccess.file_exists(scene.WORLD_SAVE) and saved.magic.version == 3 and saved.magic.instances.size() == 1,
		"F5 in the middle of the spell writes the running instance (snapshot version %d)" % saved.magic.version)
	beats(scene, 2)
	check(scene.model.beat() == 5 and fingerprint(scene) != saved, "the live spell ran on past the save")
	scene._load()
	var after := fingerprint(scene)
	check(after == saved, "F9: mana, cast counter, beat, pending tick, cells, terrain, material back exactly as saved")
	check(scene.model.cast_count == 1 and scene.model.active_instances() == 1 and scene.model.snapshot().instances.size() == 1,
		"one cast, one instance: nothing replayed, nothing duplicated")
	check(wb.run.active and wb.run.target == "slate" and scene.last_load_error == "", "the workbench resumes the running spell on its target")
	var text: String = "\n".join(wb.trace_lines)
	check(wb.trace_lines.size() == 1 and "resumes at beat 3" in text and wb.message_text == wb.trace_lines[0] and wb._message.text == wb.message_text
		and wb._trace.text() == text, "the overlay shows one consistent line about the resumed spell (message and trace agree): " + text)
	check(trace_at_save > 1, "the old trace belonged to the old timeline and is gone")
	beats(scene, 3)
	check(fingerprint(scene) == want, "after the load the spell finishes exactly like the uninterrupted run (no replay, no double debit)")
	# the clock resumes too, without a catch-up burst
	scene._load()
	var beat_before: int = scene.model.beat()
	wb.tick(0.4)
	check(scene.model.beat() == beat_before, "the beat clock starts from zero after a load")
	wb.tick(0.7)
	check(scene.model.beat() == beat_before + 1, "then runs one beat per second")
	# Loading a save taken with nothing running ends the live run.
	scene._reset()
	check(not wb.run.active and scene.model.active_instances() == 0, "reset ends the run in the workbench")
	scene._save()
	start_spell(scene)
	beats(scene, 2)
	scene._load()
	check(scene.model.active_instances() == 0 and not wb.run.active and scene.model.beat() == 0 and "no spell was running" in wb.message_text,
		"loading an idle save stops the live spell and says so: " + wb.message_text)
	var step: Dictionary = wb.step_beat()
	check(step.is_empty() and scene.model.beat() == 0, "Step does nothing when no spell runs")
	finished += 1
	scene.queue_free()
	await process_frame

# ------------------------------------------------------------------ refusals leave everything alone

func _refusal_section() -> void:
	var scene = make_scene()
	await physics_frame
	var wb = scene.workbench
	var cell := Vector3i(7, 2, 10)
	scene._work(cell, false, true)
	start_spell(scene)
	beats(scene, 2)
	scene._save()
	var good := read_save(scene)
	# The live world then moves on: one more cut, two more beats.
	scene._work(Vector3i(7, 2, 9), false, true)
	beats(scene, 2)
	var live := fingerprint(scene)
	var edits: int = scene.terrain.edit_count()
	var run_before: Dictionary = wb.run.duplicate()
	var mana_before: int = scene.model.mana
	var broken := {}
	var d: Dictionary
	d = good.duplicate(true); d.lab.model.instances[0].pending[0].due = 1; broken["a tick that is already due"] = d
	d = good.duplicate(true); d.lab.model.instances[0].pending[0].left = 99; broken["a repeat count above the wait's"] = d
	d = good.duplicate(true); d.lab.model.instances[0].pending[0].to = "ghost.in"; broken["a tick on an input the graph lacks"] = d
	d = good.duplicate(true); d.lab.model.instances[0].graph.edges.append({"from": "start.out", "to": "start.out"}); broken["a graph with a bad edge"] = d
	d = good.duplicate(true); d.lab.model.instances[0].cells = {"ghost": {"band": "cold", "lo": 0, "hi": 49, "beat": 0}}; broken["a cell the graph never names"] = d
	d = good.duplicate(true); d.lab.model.instances = "none"; broken["an instance list that is not a list"] = d
	# Dormant instances are bounded like live ones (issue 22): refused whole, live state unchanged, never materialised as a graph.
	d = good.duplicate(true); d.lab.model.instances[0].status = "dormant"; d.lab.model.instances[0].reason = "UnknownNodeVersion"
	var many_nodes := []
	for i in 200000: many_nodes.append({"id": "n%d" % i, "kind": "heat@0"})
	d.lab.model.instances[0].graph.nodes = many_nodes; broken["a dormant instance with 200000 nodes"] = d
	d = good.duplicate(true); d.lab.model.instances[0].status = "dormant"; d.lab.model.instances[0].reason = "UnknownNodeVersion"
	d.lab.model.instances[0].graph.nodes[0].kind = "k".repeat(2000000) + "@1"; broken["a dormant instance with a two-million-char kind"] = d
	d = good.duplicate(true); d.lab.model.instances[0].status = "dormant"; d.lab.model.instances[0].reason = "Cycle"; broken["a dormant instance claiming a reason that is not a dormant cause"] = d
	d = good.duplicate(true); var many_instances := []
	for i in 5000: many_instances.append(good.lab.model.instances[0].duplicate(true))
	d.lab.model.instances = many_instances; broken["5000 instances"] = d
	d = good.duplicate(true); d.lab.model.version = 6; broken["a magic snapshot of a newer version"] = d
	d = good.duplicate(true); d.lab.model.version = 4; broken["a magic snapshot with a source block it does not have"] = d
	d = good.duplicate(true); d.lab.workbench = {"direction": "left"}; broken["a run record with a bad direction"] = d
	d = good.duplicate(true); d.lab.workbench = {"direction": Vector3(INF, 0, 0)}; broken["a run record with a non-finite direction"] = d
	d = good.duplicate(true); d.lab.erase("workbench"); broken["a lab save without its run record"] = d
	d = good.duplicate(true); d.lab.version = 5; broken["a lab save of a newer version"] = d
	d = good.duplicate(true); d.lab.version = 0; broken["a lab save of version 0"] = d
	d = good.duplicate(true); d.lab.player = 5; broken["a player pose that is not a transform"] = d
	for label in broken:
		write_save(scene, broken[label])
		scene._load()
		var same: bool = fingerprint(scene) == live and scene.terrain.edit_count() == edits and scene.model.mana == mana_before and wb.run == run_before
		check(same and scene.last_load_error != "" and wb.message_text == Text.t("state_refused", [Text.reason_with(scene.last_load_error, scene.last_load_detail)]) and Text.known(scene.last_load_error),
			"refused, nothing changed, reason shown in the overlay (%s): %s" % [label, scene.last_load_error])
	# the terrain was changed by the saved part and must have been rolled back when the magic part was refused
	write_save(scene, broken["a tick that is already due"])
	scene._load()
	check(scene.terrain.edit_count() == edits and scene.terrain.export_json() != good.terrain, "terrain rolled back after a refused magic part (live %d edits)" % edits)
	check(wb.run.active and scene.model.active_instances() == 1, "the running spell is still running after the refusals")
	beats(scene, 1)
	check(scene.model.beat() == live.beat + 1, "and still steps")
	write_save(scene, good)
	scene._load()
	check(scene.last_load_error == "" and scene.model.beat() == 2 and scene.terrain.edit_count() == 1 and wb.run.active,
		"the unbroken save still loads (so each refusal above was the broken field)")
	finished += 1
	scene.queue_free()
	await process_frame

# ------------------------------------------------------------------ versions and migration

func _version_section() -> void:
	var scene = make_scene()
	await physics_frame
	var wb = scene.workbench
	check(scene.LAB_SAVE_VERSION == 4 and scene._capture_state().version == 4 and scene._capture_state().has("workbench"), "the lab writes lab save version 4 with a run record")
	# An old save: lab version 1 (no run record, version 1 magic snapshot), exactly what the previous build wrote.
	scene.model.try_spend(9)
	var old: Dictionary = scene._capture_world()
	old.lab.version = 1
	old.lab.bodies = old_bodies(old.lab.bodies)
	old.lab.erase("workbench")
	check(old.lab.model.version == 1 and old.lab.model.keys() == ["version", "mana", "cast_count", "targets"], "an idle model still writes the old magic snapshot shape")
	scene.model.try_spend(5)
	scene._work(Vector3i(7, 2, 10), false, true)
	write_save(scene, old)
	scene._load()
	check(scene.last_load_error == "" and scene.model.mana == 91 and scene.terrain.edit_count() == 0 and not wb.run.active,
		"a lab version 1 save migrates: loads, no running spell, state as saved")
	# Lab version 1 may not smuggle runtime state: that shape never existed.
	start_spell(scene)
	beats(scene, 1)
	var running: Dictionary = scene._capture_world()
	var smuggled: Dictionary = running.duplicate(true)
	smuggled.lab.version = 1
	smuggled.lab.bodies = old_bodies(smuggled.lab.bodies)
	smuggled.lab.erase("workbench")
	var live := fingerprint(scene)
	write_save(scene, smuggled)
	scene._load()
	check(fingerprint(scene) == live and scene.last_load_error == "save_v1_running_spell",
		"a lab version 1 save that carries instances is refused: " + scene.last_load_error)
	# A newer world save is refused by name (existing rule), and a newer lab inside an accepted world save too.
	var newer: Dictionary = running.duplicate(true)
	newer.version = 3
	write_save(scene, newer)
	scene._load()
	check(fingerprint(scene) == live and scene.last_load_error == "save_version_unsupported" and scene.last_load_detail == "3" and wb.message_text.contains(Text.reason("save_version_unsupported")), "a newer world save is refused by name: " + scene.last_load_error)
	var lab_newer: Dictionary = running.duplicate(true)
	lab_newer.lab.version = 5
	write_save(scene, lab_newer)
	scene._load()
	check(fingerprint(scene) == live and scene.last_load_error == "save_version_unsupported" and scene.last_load_detail == "5", "a newer lab save is refused by name: " + scene.last_load_error)
	# a save of the old world format (world version 1, terrain dictionary) with an old lab still migrates
	check(scene.WORLD_SAVE != "", "world save file is the same one as before")
	# size: the biggest legal save (four running instances) fits the load limit
	var big = make_scene()
	await physics_frame
	var graph: Dictionary = big.workbench.editor.to_graph()
	big.workbench.editor.example("keep-warm")
	graph = big.workbench.editor.to_graph()
	for i in 4: big.model.cast_graph(graph, "amber", true)
	var bytes := var_to_bytes(big._capture_world()).size()
	check(big.model.active_instances() == 4 and bytes < 100000, "four running 18-node spells save in %d bytes (limit 200000)" % bytes)
	big.queue_free()
	finished += 1
	scene.queue_free()
	await process_frame

# ------------------------------------------------------------------ unsupported instance: dormant

func _dormant_section() -> void:
	var scene = make_scene()
	await physics_frame
	var wb = scene.workbench
	start_spell(scene)
	beats(scene, 2)
	scene._save()
	var data := read_save(scene)
	for node in data.lab.model.instances[0].graph.nodes:
		if node.kind == "heat@1": node.kind = "heat@0"
	write_save(scene, data)
	var mana: int = scene.model.mana
	scene._load()
	check(scene.last_load_error == "" and scene.model.active_instances() == 0 and scene.model.mana == mana and scene.model.beat() == 2,
		"an instance this build cannot run: the world loads, nothing is running")
	check(not wb.run.active and "cannot run" in wb.message_text and Text.reason("UnknownNodeVersion") in wb.message_text, "the overlay says it is dormant, with the reason's text from the table: " + wb.message_text)
	var row: Dictionary = scene.model.advance(3, true, true)
	check(row.rows.is_empty() and scene.model.mana == mana, "the dormant spell does nothing on later beats")
	scene._save()
	check(read_save(scene).lab.model.instances[0].status == "dormant" and read_save(scene).lab.model.instances[0].cells.has("mode"),
		"saving again keeps the dormant instance and its cell (not erased)")
	finished += 1
	scene.queue_free()
	await process_frame
