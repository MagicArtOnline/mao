extends SceneTree
const Terrain = preload("res://core/terrain_model.gd")
const Site = preload("res://game/site.tscn")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if ok: print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL " + label)

func ray(scene: Node3D, from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [scene.player.get_rid()]
	return scene.get_world_3d().direct_space_state.intersect_ray(query)

func _run() -> void:
	var m = Terrain.new()
	check(m.is_solid(Vector3i(7, 3, 8)) and not m.is_solid(Vector3i(7, 6, 8)), "initial bounded volumetric ridge")
	check(m.edit(Vector3i(-1, 2, 3), false).status == "outside site", "out-of-bounds rejected")
	check(m.edit(Vector3i(1, 0, 1), false).status == "foundation locked", "foundation protected in lab")
	check(m.edit(Vector3i(1, 6, 1), false).status == "no change", "no-op does not cause rebuild")
	var result: Dictionary = m.edit(Vector3i(7, 2, 8), false)
	check(result.status == "ok" and not m.is_solid(Vector3i(7, 2, 8)), "subsurface excavation changes occupancy")
	check(result.chunks.size() == 3 and Vector2i(0, 1) in result.chunks and Vector2i(1, 1) in result.chunks and Vector2i(0, 0) in result.chunks and not Vector2i(1, 0) in result.chunks, "seam edit invalidates face neighbors, not diagonal")
	check(m.is_solid(Vector3i(7, 3, 8)), "roof survives excavation")
	var copy = Terrain.new()
	check(copy.restore(m.snapshot()) and not copy.is_solid(Vector3i(7, 2, 8)), "delta snapshot restores excavated cell")
	var broken: Dictionary = m.snapshot()
	broken.edits[Vector3i(0, 0, 0)] = false
	check(not copy.restore(broken) and copy.edit_count() == 1, "malformed delta rejected without mutation")
	broken = m.snapshot()
	broken.site = "other-site"
	check(not copy.restore(broken), "different initial site rejected")
	m.edit(Vector3i(7, 2, 8), true)
	check(m.edit_count() == 0 and m.is_solid(Vector3i(7, 2, 8)), "returning to baseline removes delta")
	var scene = Site.instantiate()
	root.add_child(scene)
	await physics_frame
	await physics_frame
	check(scene.view.meshes.size() == 4 and scene.view.shapes.size() == 4, "four chunks have render meshes and collision shapes")
	var before := ray(scene, Vector3(7.5, 2.5, 12.0), Vector3(7.5, 2.5, 2.0))
	check(not before.is_empty() and is_equal_approx(before.position.z, 11.0), "real engine collision finds solid ridge")
	var counts: Dictionary = scene.view.rebuild_counts.duplicate()
	for z in range(10, 6, -1):
		scene._edit_cell(Vector3i(7, 2, z), false)
	await physics_frame
	await physics_frame
	var after := ray(scene, Vector3(7.5, 2.5, 12.0), Vector3(7.5, 2.5, 2.0))
	check(not after.is_empty() and is_equal_approx(after.position.z, 7.0), "real collision follows excavated passage across seam")
	check(scene.model.is_solid(Vector3i(7, 3, 8)), "actual tunnel retains roof")
	check(scene.view.rebuild_counts[Vector2i(0, 1)] > counts[Vector2i(0, 1)] and scene.view.rebuild_counts[Vector2i(1, 1)] > counts[Vector2i(1, 1)], "chunk neighbors really rebuilt")
	check(scene._save(), "terrain deltas written to disk")
	scene._edit_cell(Vector3i(7, 2, 10), true)
	await physics_frame
	await physics_frame
	var filled := ray(scene, Vector3(7.5, 2.5, 12.0), Vector3(7.5, 2.5, 2.0))
	check(not filled.is_empty() and is_equal_approx(filled.position.z, 11.0), "replaced block restores collision")
	check(scene._load(), "saved terrain reload succeeds")
	await physics_frame
	await physics_frame
	var loaded := ray(scene, Vector3(7.5, 2.5, 12.0), Vector3(7.5, 2.5, 2.0))
	check(scene.model.edit_count() == 4 and not loaded.is_empty() and is_equal_approx(loaded.position.z, 7.0), "load restores deltas and rebuilt collision")
	scene.player.position = Vector3(1.5, 2.5, 1.5)
	check(scene._edit_cell(Vector3i(1, 2, 1), true).status == "placement blocked by player", "placement cannot intersect player")
	check(scene.surface_cell(Vector3(8, 2.5, 8.5), Vector3.RIGHT, false) == Vector3i(7, 2, 8) and scene.surface_cell(Vector3(8, 2.5, 8.5), Vector3.RIGHT, true) == Vector3i(8, 2, 8), "ray face selects correct removal/placement across chunk boundary")
	scene.queue_free()
	await process_frame
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)
