extends SceneTree
## The lab runs on the Terrain PORT, not on a private model. This suite checks the seam:
##  A  backend choice and the no-addon fallback (pure, no scene)
##  B  the port's rules with no view at all: bounds guard, foundation, atomic refusals, canonical text
##  C  the whole lab with each backend that is available here: dig across the chunk seam, refused edits never
##     debit mana, collider follows, save/load through the delta list, the view agrees with the list
##  D  saves: version 2 round trip, version 1 migration, versioned refusal, no mutation on any refusal
## Backends that need the Voxel Tools addon are SKIPPED (printed, not counted) when it is not installed.
const World = preload("res://scenes/world.tscn")
const Port = preload("res://adapters/terrain_port.gd")
var checks := 0
var failures := 0
var origin := Vector3(-8, -2, -18)
var exports := {}   # backend -> export text after the common edit sequence

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

## Poll by hand: this box's headless Chromium-style frame clock is irrelevant here, but a bounded loop is
## the honest way to wait for an asynchronous mesher/collider.
func until(cond: Callable, max_frames: int = 400) -> bool:
	for i in max_frames:
		if cond.call(): return true
		await physics_frame
	return cond.call()

func ray_z(scene: Node3D) -> Variant:
	var q := PhysicsRayQueryParameters3D.create(origin + Vector3(7.5, 2.5, 12), origin + Vector3(7.5, 2.5, 5))
	q.exclude = [scene.player.get_rid()]
	var hit: Dictionary = scene.get_world_3d().direct_space_state.intersect_ray(q)
	return null if hit.is_empty() else snappedf(hit.position.z - origin.z, 0.001)

func make_scene(backend: String) -> Node3D:
	var scene = World.instantiate()
	scene.requested_backend = backend
	root.add_child(scene)
	return scene

func free_scene(scene: Node3D) -> void:
	scene.queue_free()
	await process_frame
	await physics_frame

func _run() -> void:
	# The plain look draws the cells as they are, so every backend can be held to the same exact faces.
	preload("res://look/look_registry.gd").forced = "voxel_placeholder"
	var addon := Port.voxel_addon_present()
	print("Voxel Tools addon: ", "present" if addon else "absent")
	_selection()
	_port_rules()
	await _backend("handmade")
	for b in ["voxeltools", "hybrid"]:
		if addon: await _backend(b)
		else: print("SKIP backend %s: addon not installed (see game/README.md)" % b)
	if exports.has("voxeltools") and exports.has("handmade"):
		check(exports.voxeltools == exports.handmade, "voxeltools and handmade end with the same delta list")
	if exports.has("hybrid") and exports.has("handmade"):
		check(exports.hybrid == exports.handmade, "hybrid and handmade end with the same delta list")
	await _saves()
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)

# ---- A ----
func _selection() -> void:
	var r := Port.resolve("auto", true)
	check(r.backend == "voxeltools" and r.reason == "", "auto picks Voxel Tools when the addon loads")
	r = Port.resolve("auto", false)
	check(r.backend == "handmade" and r.reason != "", "auto falls back to hand-made without the addon, and says why")
	for b in ["voxeltools", "hybrid"]:
		r = Port.resolve(b, false)
		check(r.backend == "handmade" and r.reason.contains(b), "%s requested without the addon falls back to hand-made" % b)
		check(Port.resolve(b, true).backend == b, "%s is honoured when the addon loads" % b)
	check(Port.resolve("handmade", true).backend == "handmade", "hand-made can always be forced")
	check(Port.resolve("nonsense", true).backend == "handmade" and Port.resolve("nonsense", true).reason != "", "unknown backend name falls back, with a reason")
	var forced = Port.create("voxeltools", false)
	var view: Node3D = forced.make_view()
	check(forced.backend_name() == "handmade" and view.get_script().resource_path == "res://scripts/chunk_view.gd", "no-addon port builds the hand-made view and never loads a Voxel Tools script")
	view.free()
	OS.set_environment("MAO_TERRAIN_BACKEND", "hybrid")
	check(Port.requested_name() == "hybrid" and Port.requested_name("handmade") == "handmade", "environment variable chooses the backend; an explicit argument wins")
	OS.unset_environment("MAO_TERRAIN_BACKEND")
	check(Port.requested_name() == "auto", "default request is auto")

# ---- B ----
func _port_rules() -> void:
	var p = Port.create("handmade", false)
	check(p.is_solid(Vector3i(7, 3, 8)) and not p.is_solid(Vector3i(7, 6, 8)) and not p.is_solid(Vector3i(-1, 2, 2)) and not p.is_solid(Vector3i(16, 2, 2)), "solidity from the port; outside the site is never solid")
	var before: String = p.export_json()
	for case in [[Vector3i(16, 2, 5), "outside_site"], [Vector3i(-1, 2, 5), "outside_site"], [Vector3i(5, 8, 5), "outside_site"], [Vector3i(5, 0, 5), "foundation_locked"], [Vector3i(1, 6, 1), "no_change"]]:
		var res: Dictionary = p.edit(case[0], false)
		check(res.status == case[1] and res.changed.is_empty() and p.export_json() == before, "port refuses %s as %s and changes nothing" % [case[0], case[1]])
		check(p.probe(case[0], false) == case[1], "probe says the same for %s without editing" % case[0])
	var box: Dictionary = p.edit_box(Vector3i(4, 2, 4), Vector3i(20, 3, 6), false)
	check(box.status == "outside_site" and p.export_json() == before, "box that leaves the site is refused whole")
	box = p.edit_box(Vector3i(4, 0, 4), Vector3i(5, 1, 5), false)
	check(box.status == "foundation_locked" and p.export_json() == before, "box that reaches the foundation is refused whole")
	check(p.edit(Vector3i(7, 2, 8), false).status == "ok" and p.export_json() == "{\"version\":1,\"baseline\":\"field-lab-v1\",\"edits\":[[7,2,8,false]]}", "one dig exports the canonical delta list")
	var saved: String = p.export_json()
	for bad in ["{\"version\":2,\"baseline\":\"field-lab-v1\",\"edits\":[]}", "{\"version\":1,\"baseline\":\"other\",\"edits\":[]}", "{\"version\":1,\"baseline\":\"field-lab-v1\",\"edits\":[[0,0,0,false]]}", "{\"version\":1,\"baseline\":\"field-lab-v1\",\"edits\":[[40,2,2,false]]}", "not json"]:
		var res: Dictionary = p.import_json(bad)
		check(not res.accepted and res.reason != "ok" and p.export_json() == saved, "import refused (%s), list untouched" % res.reason)
	var q = Port.create("handmade", false)
	var imp: Dictionary = q.import_json(saved)
	check(imp.accepted and q.is_solid(Vector3i(7, 2, 8)) == false and imp.changed == [Vector3i(7, 2, 8)], "import reports exactly the cells that changed")
	check(imp.chunks == [Vector3i(0, 0, 1)], "import reports the chunks holding the changed cells (chunk size 8: z=8 is chunk 1)")
	# The changed set of a second import is the symmetric difference, not the whole site; the port's chunk view splits the saved edits.
	q.edit(Vector3i(7, 2, 7), false)
	var other: String = q.export_json()
	var swap: Dictionary = p.import_json(other)
	check(swap.accepted and swap.changed == [Vector3i(7, 2, 7)] and swap.chunks == [Vector3i(0, 0, 0)], "importing a state that differs in one cell reports that one cell and its chunk")
	var parts := 0
	for key in q.edited_chunks():
		var piece: Dictionary = JSON.parse_string(q.export_chunk_json(key))
		parts += piece.edits.size()
	check(parts == q.edit_count() and q.edited_chunks() == [Vector3i(0, 0, 0), Vector3i(0, 0, 1)], "per-chunk exports hold every saved edit once")

# ---- C ----
func _backend(name: String) -> void:
	var tag := "[%s] " % name
	var scene := make_scene(name)
	await physics_frame
	check(scene.terrain.backend_name() == name and scene.terrain.fallback_reason == "", tag + "lab runs on this backend, no fallback")
	check(await until(func(): return scene.terrain.idle() and ray_z(scene) != null), tag + "terrain collides after start")
	check(ray_z(scene) == 11.0, tag + "ridge face at z=11 (same as every backend)")
	check(scene.terrain.consistency() <= 0, tag + "view agrees with the baseline before any edit")
	if name != "handmade":
		var generator: GDScript = load("res://adapters/ridge_generator.gd")
		var drift := 0
		for x in 16: for z in 16:
			for y in 8:
				if (y < generator.initial_height(x, z)) != scene.terrain.baseline_solid(Vector3i(x, y, z)): drift += 1
		check(drift == 0, tag + "the generator's copy of the baseline equals MAO.Terrain's, cell for cell")
	check(scene.objects.size() == scene.LabObjects.ids().size() and scene.objects.has_all(["amber", "slate", "bench"]) and scene.model.mana == 100, tag + "magic targets and full mana alongside the terrain")
	# refused edits: no debit, no change, plugin untouched
	var base_export: String = scene.terrain.export_json()
	for case in [[Vector3i(7, 0, 7), "foundation_locked"], [Vector3i(16, 2, 5), "outside_site"], [Vector3i(7, 6, 7), "no_change"]]:
		var res: Dictionary = scene._work(case[0], false, true)
		check(res.status == case[1] and res.cost == 0 and scene.model.mana == 100 and scene.site_work.material == 0 and scene.terrain.export_json() == base_export,
			tag + "%s refused: no mana debited, no material, no edit" % case[1])
	var plugin_tool: Variant = scene.terrain.view.get("tool")
	if plugin_tool != null:
		check(plugin_tool.get_voxel(Vector3i(5, 2, 16 + 8)) == 0 and plugin_tool.get_voxel(Vector3i(7, 0, 7 + 8)) != 0, tag + "the plugin never saw the out-of-bounds or foundation edits")
	check(scene._work(Vector3i(7, 2, 10), false, false).status == "out_of_contact" and scene.model.mana == 100, tag + "out of contact is free")
	check(scene.terrain.consistency() <= 0, tag + "view still agrees after refusals (nothing leaked past the guard)")
	# dig across the chunk seam, rear to front
	for z in [10, 9, 8, 7]:
		var res: Dictionary = scene._work(Vector3i(7, 2, z), false, true)
		check(res.status == "ok" and res.cost == 3, tag + "dig z=%d" % z)
	check(scene.model.mana == 88 and scene.site_work.material == 4, tag + "ledger: 4 digs cost 12 mana, retain 4")
	check(await until(func(): return scene.terrain.idle() and ray_z(scene) == 7.0), tag + "collider follows: passage through the seam, ray at z=7")
	check(scene.terrain.is_solid(Vector3i(7, 3, 8)) and not scene.terrain.is_solid(Vector3i(7, 2, 8)), tag + "roof survives, floor of the tunnel is open")
	check(scene.terrain.consistency() <= 0, tag + "view agrees with the delta list after the digs")
	# the same transaction rules on fill
	var fill: Dictionary = scene._work(Vector3i(7, 2, 10), true, true)
	check(fill.status == "ok" and fill.cost == 2 and scene.model.mana == 86 and scene.site_work.material == 3, tag + "fill costs 2 and consumes one retained block")
	var again: Dictionary = scene._work(Vector3i(7, 2, 10), false, true)
	check(again.status == "ok" and scene.model.mana == 83 and scene.site_work.material == 4, tag + "re-dig of the filled cell")
	# unfunded edits are refused without touching the terrain
	var snap: Dictionary = scene.model.snapshot()
	snap.mana = 2
	check(scene.model.restore(snap), tag + "setup: 2 mana left")
	var list_now: String = scene.terrain.export_json()
	check(scene._work(Vector3i(7, 2, 6), false, true).status == "insufficient_mana" and scene.terrain.export_json() == list_now and scene.model.mana == 2, tag + "unfunded dig: terrain and mana unchanged")
	check(scene._work(Vector3i(7, 2, 10), true, true).status == "ok" and scene.model.mana == 0, tag + "exactly enough mana for a fill")
	check(scene._work(Vector3i(7, 2, 9), true, true).status == "insufficient_mana" and scene.site_work.material == 3, tag + "unfunded fill consumes no material")
	snap.mana = 100
	# a full store holds no part of the next mana
	if snap.has("absorption"): snap.absorption.remainder = 0
	check(scene.model.restore(snap), tag + "setup: the store is full again")
	# save, change, load
	await until(func(): return scene.terrain.idle())
	scene._save()
	var kept: String = scene.terrain.export_json()
	var kept_material: int = scene.site_work.material
	scene._work(Vector3i(7, 2, 10), false, true)
	scene._work(Vector3i(7, 2, 6), false, true)
	check(scene.terrain.export_json() != kept, tag + "setup: terrain changed after the save")
	scene._load()
	check(scene.terrain.export_json() == kept and scene.site_work.material == kept_material and scene.last_load_error == "", tag + "load restores exactly the saved delta list and material")
	check(await until(func(): return scene.terrain.idle() and scene.terrain.consistency() <= 0), tag + "after load the view agrees with the delta list again")
	var file := FileAccess.open(scene.WORLD_SAVE, FileAccess.READ)
	var stored: Variant = file.get_var(false)
	file = null
	check(stored is Dictionary and stored.version == 2 and stored.terrain is String and stored.terrain == kept, tag + "the save holds our delta list text (version 2), not plugin data")
	exports[name] = scene.terrain.export_json()
	scene._reset()
	check(scene.terrain.edit_count() == 0 and scene.model.mana == 100 and scene.site_work.material == 0, tag + "reset empties the delta list")
	check(await until(func(): return scene.terrain.idle() and scene.terrain.consistency() <= 0 and ray_z(scene) == 11.0), tag + "after reset the view and collider are the baseline again")
	await free_scene(scene)

# ---- D ----
func _saves() -> void:
	var scene := make_scene("handmade")
	await physics_frame
	await physics_frame
	scene._work(Vector3i(7, 2, 10), false, true)
	scene._work(Vector3i(7, 2, 9), false, true)
	var lab: Dictionary = scene._capture_world().lab
	var live: String = scene.terrain.export_json()
	# such an old save knows of no bag: the lab in it is version 3 at most
	lab.version = 3
	for key in ["belongings", "places"]: lab.erase(key)
	# a version 1 save as the lab wrote it before the port: a Vector3i-keyed dictionary
	var v1 := {"version": 1, "lab": lab, "material": 2,
		"terrain": {"version": 1, "site": "field-lab-v1", "edits": {Vector3i(7, 2, 10): false, Vector3i(7, 2, 9): false, Vector3i(8, 2, 8): false}}}
	scene._reset()
	check(scene._restore_world(v1.duplicate(true)) == false and scene.terrain.edit_count() == 0 and scene.last_load_error == "material_mismatch", "v1 with a wrong material count is refused, nothing mutated")
	v1.material = 3
	v1.lab = lab
	check(scene._restore_world(v1.duplicate(true)) and scene.terrain.edit_count() == 3 and not scene.terrain.is_solid(Vector3i(8, 2, 8)) and scene.site_work.material == 3, "v1 save is migrated into the delta list")
	check(scene.terrain.export_json() == "{\"version\":1,\"baseline\":\"field-lab-v1\",\"edits\":[[7,2,9,false],[7,2,10,false],[8,2,8,false]]}", "migrated list is the canonical text")
	check(scene._capture_world().version == 2 and scene._capture_world().terrain is String, "a migrated world is written back as version 2")
	var before: String = scene.terrain.export_json()
	var tamper := func(version: Variant, terrain: Variant, material: Variant) -> Dictionary:
		return {"version": version, "lab": lab, "terrain": terrain, "material": material}
	var bads := {
		"future version 3": tamper.call(3, "{}", 0),
		"version 0": tamper.call(0, {}, 0),
		"version as text": tamper.call("2", "{}", 0),
		"v1 other baseline": tamper.call(1, {"version": 1, "site": "other-site", "edits": {}}, 0),
		"v1 foundation edit": tamper.call(1, {"version": 1, "site": "field-lab-v1", "edits": {Vector3i(7, 0, 7): false}}, 1),
		"v1 redundant edit": tamper.call(1, {"version": 1, "site": "field-lab-v1", "edits": {Vector3i(7, 2, 7): true}}, 0),
		"v1 outside site": tamper.call(1, {"version": 1, "site": "field-lab-v1", "edits": {Vector3i(30, 2, 7): false}}, 1),
		"v1 terrain not a dictionary": tamper.call(1, "x", 0),
		"v2 terrain not text": tamper.call(2, {}, 0),
		"v2 text not a delta list": tamper.call(2, "hello", 0),
		"v2 list against another baseline": tamper.call(2, "{\"version\":1,\"baseline\":\"x\",\"edits\":[]}", 0),
		"v2 forged material": tamper.call(2, live, 999),
		"v2 negative material": tamper.call(2, "{\"version\":1,\"baseline\":\"field-lab-v1\",\"edits\":[]}", -1),
	}
	for label in bads:
		var ok: bool = scene._restore_world(bads[label])
		check(not ok and scene.last_load_error != "" and scene.terrain.export_json() == before and scene.site_work.material == 3, "refused with a reason, nothing mutated: " + label)
	check(bads["future version 3"] is Dictionary and (scene._restore_world(bads["future version 3"]) == false) and scene.last_load_error == "save_version_unsupported" and scene.last_load_detail == "3", "a newer save version is refused by name")
	# a lab snapshot that fails after the terrain was accepted rolls the terrain back
	var broken_lab := lab.duplicate(true)
	broken_lab.model = {"nonsense": true}
	var rolled: bool = scene._restore_world({"version": 2, "lab": broken_lab, "terrain": live, "material": 2})
	check(not rolled and scene.terrain.export_json() == before and scene.site_work.material == 3, "terrain accepted but lab state refused: terrain rolled back")
	# through the real file
	var file := FileAccess.open(scene.WORLD_SAVE, FileAccess.WRITE)
	file.store_var(v1, false)
	file = null
	scene._reset()
	scene._load()
	check(scene.terrain.edit_count() == 3 and scene.last_load_error == "", "a version 1 file on disk loads through _load()")
	await free_scene(scene)
