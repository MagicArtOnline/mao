extends SceneTree
## The things a spell can act on, headless: the scene's table (scripts/lab_objects.gd) and the core's catalogue (LabBodies.cs) name
## the same bodies; heat, push and read work on every one of them, aimed at with the lab's own ray; an equal push sends a light
## stone further than a heavy one; a fixed thing refuses a push without cost; save, load and reset keep every body; saves of the
## older lab versions load with the newer bodies at their places. It says nothing about how anything looks.
const ViewSettings = preload("res://view/view_settings.gd")
const World = preload("res://scenes/world.tscn")
const LabObjects = preload("res://scripts/lab_objects.gd")
const Model = preload("res://adapters/magic_model.gd")
const LookRegistry = preload("res://look/look_registry.gd")
const MATERIALS := ["stone", "wood", "metal", "clay", "cloth"]
var checks := 0
var failures := 0
var finished := 0

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func _initialize() -> void:
	ViewSettings.starts_in_third = false  # this suite places the camera at the eyes
	call_deferred("_run")

func ticks(n: int) -> void:
	for i in n: await physics_frame

func world() -> Node:
	var scene = World.instantiate()
	scene.requested_backend = "handmade"
	root.add_child(scene)
	return scene

## Ids of movable bodies that are not where they started.
func moved(scene, by: float) -> Array:
	return LabObjects.movable().filter(func(id: String) -> bool: return scene.objects[id].position.distance_to(scene.spawns[id].origin) > by)

## Stands the player in front of a body with the camera on it, clear of everything else; true when the lab's own ray finds it in reach.
func aim(scene, id: String) -> bool:
	var body: PhysicsBody3D = scene.objects[id]
	var centre: Vector3 = body.global_position if body is RigidBody3D or LabObjects.of(id).get("zone", false) else body.global_transform * (body.get_child(0) as Node3D).position
	scene.player.set_physics_process(false)
	for distance: float in [1.7, 1.2, 2.2]:
		for k in 16:
			var side := Vector3(cos(k * TAU / 16), 0, sin(k * TAU / 16))
			for lift: float in [0.5, 0.0, 1.0]:
				scene.camera.global_position = centre + side * distance + Vector3.UP * lift
				scene.camera.look_at(centre)
				scene._aim()
				if scene.last_target == id and scene.last_contact: return true
	return false

func _run() -> void:
	await _table_section()
	await _verbs_section()
	await _flight_section()
	await _save_section()
	await _looks_section()
	check(finished == 5, "every section of this suite ran to its end")
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)

func _table_section() -> void:
	var model := Model.new()
	var core: Dictionary = model.targets
	var zones: Array = LabObjects.ids().filter(func(id: String) -> bool: return LabObjects.of(id).get("zone", false))
	var bodies: Array = LabObjects.ids().filter(func(id: String) -> bool: return not id in zones)
	bodies.sort()
	var known := core.keys()
	known.sort()
	check(bodies == known, "the scene's table and the core's catalogue name the same bodies (%d)" % known.size())
	check(zones == ["potside"] and not core.has("potside") and not model.target("potside").is_empty() and model.target("ghost").is_empty(), "the one zone with a body here is the outside of the pot, which the core knows as a zone")
	check(LabObjects.ids().all(func(id: String) -> bool: return LabObjects.of(id).has("mass") == model.target(id).movable), "a body has a mass in the scene exactly when the core lets a push move it")
	check(LabObjects.ids().all(func(id: String) -> bool: return LabObjects.title(id) != id and LabObjects.of(id).material in MATERIALS), "every body has a name for the player and one of the five materials")
	var used := {}
	for id in LabObjects.ids(): used[LabObjects.of(id).material] = true
	check(used.size() == MATERIALS.size(), "all five materials are there")
	finished += 1

func _verbs_section() -> void:
	var scene = world()
	await ticks(3)
	check(LabObjects.ids().all(func(id: String) -> bool: return scene.objects[id].get_meta("target_id") == id and scene.objects[id].get_meta("material") == LabObjects.of(id).material), "every body carries its id and its material for the effects")
	await ticks(150)
	check(moved(scene, 0.25).is_empty(), "left alone, every body stays where it was put: " + str(moved(scene, 0.25)))
	var awake: Array = LabObjects.movable().filter(func(id: String) -> bool: return id != "lantern" and not scene.objects[id].sleeping)
	check(awake.is_empty(), "and comes to rest: " + str(awake))
	var rest := {}
	for id in LabObjects.movable(): rest[id] = scene.objects[id].transform
	await ticks(120)
	var restless: Array = LabObjects.movable().filter(func(id: String) -> bool: return scene.objects[id].position.distance_to(rest[id].origin) > 0.004 or scene.objects[id].quaternion.angle_to(rest[id].basis.get_rotation_quaternion()) > 0.02)
	check(restless.is_empty(), "nor does any creep: in two seconds none moves 4 mm or turns a degree: " + str(restless))
	check(LabObjects.movable().all(func(id: String) -> bool: return id == "lantern" or scene.objects[id].position.y > 0.0), "nothing has sunk into the ground")
	# the straight way from the start to the dig site
	var free := true
	for id in LabObjects.movable().filter(func(i: String) -> bool: return not i in ["amber", "slate"]) + ["post"]:
		if absf(scene.objects[id].position.x) < 2.5: free = false
	check(free, "nothing new stands between the start and the dig site")
	scene.set_physics_process(false)
	for id in LabObjects.ids():
		scene._reset()
		await ticks(2)
		var aimed := aim(scene, id)
		var before: Dictionary = scene.model.target(id)
		var forward: Vector3 = -scene.camera.global_basis.z
		scene.recipe = ["heat"]
		var heat: Array = scene._apply_cast(id, scene.last_contact, forward)
		var after: Dictionary = scene.model.target(id)
		check(aimed and heat[0].status == "ok" and after.temperature == before.temperature + 20 / before.capacity, "%s: can be aimed at from arm's length and heated (%d to %d)" % [id, before.temperature, after.temperature])
		var mana: int = scene.model.mana
		scene.recipe = ["push"]
		var push: Array = scene._apply_cast(id, scene.last_contact, forward)
		if before.movable:
			await ticks(1)
			check(push[0].status == "ok" and scene.model.mana < mana and scene.objects[id].linear_velocity.length() > 0.1, "%s: a push moves it" % id)
		else: check(push[0].status != "ok" and push[0].code == "InvalidMovementOrReaction" and scene.model.mana == mana, "%s: refuses a push, without cost" % id)
		var read: Dictionary = scene.model.cast_graph({"schema": "mao.spellgraph/1", "nodes": [{"id": "start", "kind": "start@1"}, {"id": "f", "kind": "find@1", "params": {"id": id}}, {"id": "r", "kind": "read@2", "params": {"property": "temperature"}},
			{"id": "k", "kind": "const@1", "params": {"type": "temperature", "value": 50}}, {"id": "c", "kind": "compare@1", "params": {"op": "lt"}}, {"id": "g", "kind": "when@1"}],
			"edges": [{"from": "f.target", "to": "r.target"}, {"from": "r.obs", "to": "c.lhs"}, {"from": "k.value", "to": "c.rhs"}, {"from": "c.result", "to": "g.cond"}, {"from": "start.out", "to": "g.in"}]}, id, scene.workbench_env(id).contact)
		check(read.accepted and read.reads.size() == 1 and not read.reads[0].absent and read.reads[0].target == id, "%s: a spell reads it when the workbench says it is in reach" % id)
	scene.queue_free()
	await ticks(2)
	finished += 1

func _flight_section() -> void:
	var scene = world()
	await ticks(90)
	var far := {}
	for id in ["pebble", "cobble", "boulder", "crate", "amber", "slate"]:
		var body: RigidBody3D = scene.objects[id]
		var from := body.position
		scene.workbench_apply_row({"action": "push", "impulse": 3.0}, id, Vector3(0, 0.15, 1))
		await ticks(120)
		far[id] = Vector2(body.position.x - from.x, body.position.z - from.z).length()
	check(far.pebble > far.cobble * 1.3 and far.cobble > far.boulder * 1.3, "the same push: the small stone flies %.2f m, the middle one %.2f, the heavy one %.2f" % [far.pebble, far.cobble, far.boulder])
	check(far.crate > far.slate, "and the empty crate further than the slate stone (%.2f m, %.2f)" % [far.crate, far.slate])
	check(LabObjects.movable().all(func(id: String) -> bool: return scene.objects[id].position.y > -0.5), "nothing fell through the world")
	var lantern: RigidBody3D = scene.objects.lantern
	var rest := lantern.position
	var swing := 0.0
	scene.workbench_apply_row({"action": "push", "impulse": 3.0}, "lantern", Vector3(0, 0, 1))
	for i in 60:
		await physics_frame
		swing = maxf(swing, lantern.position.distance_to(rest))
	await ticks(420)
	check(swing > 0.15 and LabObjects.within_reach("lantern", lantern.position, scene.spawns) and lantern.position.distance_to(rest) < 0.08, "the lantern swings (%.2f m) on its hook and hangs still again" % swing)
	scene._put("pebble", Transform3D(Basis.IDENTITY, Vector3(0, -30, 0)))
	await ticks(3)
	check(scene.objects.pebble.position.distance_to(scene.spawns.pebble.origin) < 0.2, "a body that has left the world comes back to its place")
	scene.queue_free()
	await ticks(2)
	finished += 1

func _save_section() -> void:
	var scene = world()
	await ticks(60)
	for id in ["crate", "lantern", "wall", "potside"]: scene.model.cast(["heat"], id, true)
	for id in LabObjects.movable(): scene.workbench_apply_row({"action": "push", "impulse": 2.0}, id, Vector3(0.3, 0.2, 1))
	await ticks(20)
	var data: Dictionary = scene._capture_state()
	var ids := LabObjects.movable()
	check(data.version == 3 and data.bodies.keys() == ids and data.model.version == 6 and data.model.bodies.size() == 3 and data.model.zones.size() == 1 and data.model.targets.size() == 3,
		"a save holds the place of all %d movable bodies, and a magic snapshot of version 6 (mana came in from the world meanwhile)" % ids.size())
	scene._reset()
	await ticks(1)
	check(moved(scene, 0.05).is_empty() and scene.model.target("crate").temperature == 20 and scene.model.target("potside").temperature == 20, "a reset puts every body back, cool")
	check(scene._restore_state(data), "the save loads: " + scene.last_load_error)
	check(ids.all(func(id: String) -> bool: return scene.objects[id].transform.is_equal_approx(data.bodies[id].transform) and scene.objects[id].linear_velocity.is_equal_approx(data.bodies[id].linear))
		and scene.model.target("crate").temperature == 25 and scene.model.target("wall").temperature == 22 and scene.model.snapshot() == data.model, "with every place, motion and temperature as saved")
	# older labs
	var old: Dictionary = data.duplicate(true)
	old.version = 2
	old.bodies = {"amber": data.bodies.amber, "slate": data.bodies.slate}
	old.model = Model.new().snapshot()
	old.model.targets.amber.temperature = 40
	check(scene._restore_state(old) and scene.model.target("amber").temperature == 40 and scene.model.target("crate").temperature == 20
		and ids.all(func(id: String) -> bool: return scene.objects[id].transform.is_equal_approx(data.bodies[id].transform if id in ["amber", "slate"] else scene.spawns[id])), "a version 2 save loads: its two stones as saved, the newer bodies at their places")
	var first: Dictionary = old.duplicate(true)
	first.version = 1
	first.erase("workbench")
	check(scene._restore_state(first) and scene.model.target("amber").temperature == 40, "and so does a version 1 save")
	var live: Dictionary = scene.model.snapshot()
	var bad := {}
	var d: Dictionary = data.duplicate(true); d.bodies.ghost = d.bodies.crate; bad["a body it does not know"] = d
	d = data.duplicate(true); d.bodies.wall = d.bodies.crate; bad["a place for a fixed thing"] = d
	d = data.duplicate(true); d.bodies.erase("slate"); bad["a missing stone"] = d
	d = data.duplicate(true); d.version = 2; bad["newer bodies in a version 2 save"] = d
	d = data.duplicate(true); d.bodies.lantern.transform.origin += Vector3(3, 0, 0); bad["a lantern off its hook"] = d
	d = data.duplicate(true); d.bodies.crate.linear = Vector3(NAN, 0, 0); bad["a speed that is not a number"] = d
	d = data.duplicate(true); d.model.version = 3; bad["heated newer bodies in an old magic snapshot"] = d
	for what in bad: check(not scene._restore_state(bad[what]) and scene.last_load_error != "" and scene.model.snapshot() == live, "refused, nothing changed: %s (%s %s)" % [what, scene.last_load_error, scene.last_load_detail])
	scene.queue_free()
	await ticks(2)
	finished += 1

func _looks_section() -> void:
	for look_name in LookRegistry.names():
		var look = LookRegistry.create(look_name)
		var host := Node3D.new()
		root.add_child(host)
		var drawn := 0
		for id in LabObjects.ids():
			var body: PhysicsBody3D = LabObjects.body(id)
			if body is RigidBody3D: body.freeze = true
			host.add_child(body)
			var handle = look.build_prop(body, id, LabObjects.of(id).size)
			for band in [["cool", 20], ["warm", 50], ["hot", 90], ["cool", 20]]: look.apply_heat(handle, body, band[1], band[0])
			var box := AABB()
			for mesh in body.find_children("*", "MeshInstance3D", true, false):
				if mesh.mesh != null and mesh.mesh.get_surface_count() > 0: box = box.merge(mesh.transform * mesh.mesh.get_aabb())
			var size: Vector3 = LabObjects.of(id).size
			if handle != null and box.size.length() > size.length() * 0.6: drawn += 1
			else: print("  not drawn: ", id, " ", box)
		check(drawn == LabObjects.ids().size(), "%s: draws every body at its size and shows its heat" % look_name)
		host.queue_free()
		await ticks(1)
	finished += 1
