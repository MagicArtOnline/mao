extends SceneTree
const World = preload("res://scenes/world.tscn")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func ray(scene: Node3D, from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [scene.player.get_rid()]
	return scene.get_world_3d().direct_space_state.intersect_ray(query)

func _run() -> void:
	# The plain look draws the cells as they are, so the exact faces can be measured; test_smooth_ground.gd holds the smooth ground.
	preload("res://look/look_registry.gd").forced = "voxel_placeholder"
	var scene = World.instantiate()
	# This suite checks the hand-made view's meshes and colliders; the other backends have their own suite.
	scene.requested_backend = "handmade"
	root.add_child(scene)
	await physics_frame
	await physics_frame
	check(scene.model.backend_name() == ProjectSettings.get_setting("mao/backend/name"), "requested backend actually loaded")
	check(scene.model.max_mana() == load("res://adapters/magic_model.gd").MAX_MANA, "wrapper MAX_MANA matches MAO.Core")
	check(scene.objects.size() == scene.LabObjects.ids().size() and scene.objects.has_all(["amber", "slate", "bench"]) and scene.terrain_view.meshes.size() == 4, "one scene contains magic targets and terrain")
	scene.recipe = []
	scene._toggle_action("push")
	scene._toggle_action("heat")
	check(scene.recipe == ["push", "heat"], "composer preserves player-chosen branch order")
	scene._toggle_action("push")
	scene._toggle_action("heat")
	check(scene.recipe.is_empty() and scene._apply_cast("amber", true, Vector3.FORWARD)[0].status == "invalid recipe" and scene.model.mana == 100,
		"empty custom recipe fails safely")
	scene._toggle_action("heat")
	scene._toggle_action("push")
	var stone: RigidBody3D = scene.objects.amber
	var old_pos := stone.position
	var result: Array = scene._apply_cast("amber", true, Vector3.FORWARD)
	check(result.size() == 2 and result[0].status == "ok" and result[1].status == "ok" and scene.model.mana == 97,
		"composed spell debits logic core once per branch")
	for i in range(20): await physics_frame
	check(stone.position.z < old_pos.z - 0.05, "composed spell moves actual body in integrated world")
	var cell := Vector3i(7, 2, 10)
	var origin: Vector3 = scene.TERRAIN_ORIGIN
	var before := ray(scene, origin + Vector3(7.5, 2.5, 12), origin + Vector3(7.5, 2.5, 5))
	check(not before.is_empty() and is_equal_approx(before.position.z - origin.z, 11), "terrain initially collides")
	check(scene._work(cell, false, false).status == "out_of_contact" and scene.model.mana == 97, "invalid terrain contact is free")
	var cut: Dictionary = scene._work(cell, false, true)
	check(cut.status == "ok" and scene.model.mana == 94 and scene.site_work.material == 1 and not scene.terrain.is_solid(cell),
		"excavation debits same source and retains material")
	await physics_frame
	await physics_frame
	var after := ray(scene, origin + Vector3(7.5, 2.5, 12), origin + Vector3(7.5, 2.5, 5))
	check(not after.is_empty() and is_equal_approx(after.position.z - origin.z, 10), "collider reflects carved cell")
	check(scene._work(cell, false, true).status == "no_change" and scene.model.mana == 94, "repeated excavation cannot generate free material")
	scene._work(Vector3i(7, 2, 9), false, true)
	scene._work(Vector3i(7, 2, 8), false, true)
	scene._work(Vector3i(7, 2, 7), false, true)
	await physics_frame
	await physics_frame
	var passage := ray(scene, origin + Vector3(7.5, 2.5, 12), origin + Vector3(7.5, 2.5, 5))
	check(not passage.is_empty() and is_equal_approx(passage.position.z - origin.z, 7) and scene.terrain.is_solid(Vector3i(7, 3, 8)),
		"cross-chunk tunnel retains roof and collision advances")
	check(scene.model.mana == 85 and scene.site_work.material == 4, "ledger after spell and four cuts")
	scene._toggle_action("heat")
	scene._toggle_action("heat")
	check(scene.recipe == ["push", "heat"], "composer can reorder recipe without executing it")
	scene._save()
	check(FileAccess.file_exists(scene.WORLD_SAVE), "integrated snapshot written to disk")
	var fill: Dictionary = scene._work(cell, true, true)
	check(fill.status == "ok" and scene.model.mana == 83 and scene.site_work.material == 3, "fill consumes retained material and same energy account")
	scene._load()
	await physics_frame
	await physics_frame
	check(scene.model.mana == 85 and scene.site_work.material == 4 and scene.terrain.edit_count() == 4 and scene.model.targets.amber.temperature == 30 and scene.recipe == ["push", "heat"],
		"world disk load restores spell state, terrain, and material without replay")
	var data: Dictionary = scene._capture_world()
	data.material = 999
	check(not scene._restore_world(data) and scene.site_work.material == 4 and scene.model.mana == 85, "forged material snapshot rejected without mutation")
	data = scene.model.snapshot()
	data.mana = 0
	check(scene.model.restore(data), "zero-mana test setup")
	var blocked := Vector3i(7, 2, 6)
	check(scene._work(blocked, false, true).status == "insufficient_mana" and scene.terrain.is_solid(blocked), "unfunded carve cannot change terrain")
	check(scene._work(cell, true, true).status == "insufficient_mana" and not scene.terrain.is_solid(cell), "unfunded fill cannot consume material")
	scene._reset()
	check(scene.model.mana == 100 and scene.site_work.material == 0 and scene.terrain.edit_count() == 0, "reset restores integrated baseline")
	check(scene._work(Vector3i(1, 2, 1), true, true).status == "no_retained_material" and scene.model.mana == 100, "cannot create terrain matter from nothing")
	scene.queue_free()
	await process_frame
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)
