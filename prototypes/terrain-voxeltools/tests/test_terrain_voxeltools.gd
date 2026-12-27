extends SceneTree
## Repeats the terrain-sandbox acceptance scenarios against the real Voxel Tools
## plugin (VoxelTerrain + VoxelMesherBlocky + VoxelTool + VoxelStreamSQLite).
## Run (headless, no GPU):
##   XDG_DATA_HOME="$(mktemp -d)" godot --headless --path . --script res://tests/test_terrain_voxeltools.gd
const Site = preload("res://game/site.gd")
const Z_OFF := 8
var checks := 0
var failures := 0
var db_path := ""

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if ok: print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL " + label)
		print("FAIL ", label)

func ray_z(site: Node3D) -> Variant:
	# Real physics ray (same query shape as the sandbox test), site-space z of the hit.
	var q := PhysicsRayQueryParameters3D.create(Vector3(7.5, 2.5, 12.0 + Z_OFF), Vector3(7.5, 2.5, 2.0 + Z_OFF))
	var hit := site.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty(): return null
	return hit.position.z - Z_OFF

func settle(site: Node3D, frames: int = 4) -> void:
	for i in frames: await physics_frame

func wait_meshed(site: Node3D, timeout_s: float = 30.0) -> bool:
	var t0 := Time.get_ticks_msec()
	var area := AABB(Vector3(0, 0, Z_OFF), Vector3(Site.SIZE))
	while not site.terrain.is_area_meshed(area):
		if (Time.get_ticks_msec() - t0) > timeout_s * 1000.0: return false
		await physics_frame
	await settle(site)
	return true

# Poll until the ray hit reaches `want` (edits are applied to meshes/colliders asynchronously).
func wait_ray(site: Node3D, want: float, timeout_s: float = 30.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while true:
		var z: Variant = ray_z(site)
		if z != null and is_equal_approx(z, want): return true
		if (Time.get_ticks_msec() - t0) > timeout_s * 1000.0: return false
		await physics_frame
	return false

func make_site(path: String) -> Node3D:
	var site := Site.new()
	root.add_child(site)
	site.build(path)
	return site

func _run() -> void:
	var info := Engine.get_version_info()
	print("Godot ", info.string, " mono=", ClassDB.class_exists("CSharpScript"))
	db_path = OS.get_user_data_dir().path_join("terrain_test.sqlite")
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir())
	var site := make_site(db_path)
	var meshed := await wait_meshed(site)
	check(meshed, "terrain blocks meshed with collision (headless, is_area_meshed)")
	check(site.is_solid(Vector3i(7, 3, 8)) and not site.is_solid(Vector3i(7, 6, 8)), "initial bounded volumetric ridge (generator via VoxelTool.get_voxel)")
	check(site.edit(Vector3i(-1, 2, 3), false) == "outside site", "out-of-bounds rejected (app policy)")
	check(site.edit(Vector3i(1, 0, 1), false) == "foundation locked", "foundation protected in lab (app policy)")
	check(site.edit(Vector3i(1, 6, 1), false) == "no change", "no-op detected before touching plugin (app policy)")
	# Observation, not a pass/fail claim: on 1.7x/Godot 4.8, is_area_editable() reported true even far outside `bounds`,
	# and set_voxel() inside an already-loaded block but outside `bounds` is applied. The app must keep its own bounds guard.
	print("INFO is_area_editable far outside bounds = ", site.tool.is_area_editable(AABB(Vector3(100, 100, 100), Vector3.ONE)))
	var before: Variant = ray_z(site)
	check(before != null and is_equal_approx(before, 11.0), "real engine collision finds solid ridge at z=11")
	# Dig four cells across the 16-voxel block seam (site z=8 is the seam; cells z=10..7).
	var t0 := Time.get_ticks_usec()
	for z in range(10, 6, -1):
		check(site.edit(Vector3i(7, 2, z), false) == "ok", "dig cell (7,2,%d)" % z)
	var call_us := Time.get_ticks_usec() - t0
	check(await wait_ray(site, 7.0), "real collision follows excavated passage across block seam (ray reaches z=7)")
	print("INFO four set_voxel calls took %d us; collision visible after wait" % call_us)
	check(site.is_solid(Vector3i(7, 3, 8)), "actual tunnel retains roof")
	check(not site.is_solid(Vector3i(7, 2, 6)) == false and not site.is_solid(Vector3i(7, 2, 7)) and not site.is_solid(Vector3i(7, 2, 8)), "tunnel cells on both sides of the seam are empty")
	# Voxel raycast faces (the plugin's analogue of surface_cell removal/placement selection)
	var r = site.tool.raycast(Vector3(7.5, 2.5, 8.5 + Z_OFF), Vector3.RIGHT, 5.0)
	check(r != null and r.position == site.wpos(Vector3i(8, 2, 8)) and r.previous_position == site.wpos(Vector3i(7, 2, 8)), "VoxelTool.raycast selects removal/placement cells inside tunnel at the seam")
	# Save: modified blocks to SQLite
	var tracker = site.terrain.save_modified_blocks()
	var t1 := Time.get_ticks_msec()
	while not tracker.is_complete() and Time.get_ticks_msec() - t1 < 30000: await physics_frame
	check(tracker.is_complete(), "modified blocks saved to VoxelStreamSQLite")
	# Fill (7,2,10) again
	check(site.edit(Vector3i(7, 2, 10), true) == "ok", "fill cell (7,2,10)")
	check(await wait_ray(site, 11.0), "replaced block restores collision (ray back to z=11)")
	# Reload: new terrain from the same database file. (Fill was never saved.)
	site.free_terrain()
	await physics_frame
	await physics_frame
	site.queue_free()
	await physics_frame
	var site2 := make_site(db_path)
	check(await wait_meshed(site2), "reloaded terrain meshed")
	check(await wait_ray(site2, 7.0), "saved edits reload from stream: ray reaches z=7")
	var dug := 0
	for z in range(7, 11): if not site2.is_solid(Vector3i(7, 2, z)): dug += 1
	check(dug == 4 and site2.is_solid(Vector3i(7, 3, 8)), "reloaded voxels: 4 dug cells empty, roof intact")
	site2.free_terrain()
	await physics_frame
	site2.queue_free()
	await physics_frame
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)
