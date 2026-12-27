extends SceneTree
## Same scenario against the hand-made sandbox (terrain-sandbox). Run from the repo root:
##   godot --headless --path prototypes/terrain-sandbox --script $PWD/prototypes/terrain-voxeltools/bench/bench_handmade.gd
## (--script runs in the sandbox project, so res:// is the sandbox; nothing is written into the repo.)
const Site = preload("res://game/site.tscn")
const CYCLES := 20

func _initialize() -> void:
	call_deferred("_run")

func rss_mb() -> float:
	# /proc pseudo-files report length 0, so read line by line.
	var f := FileAccess.open("/proc/self/status", FileAccess.READ)
	while f != null and not f.eof_reached():
		var l := f.get_line()
		if l.begins_with("VmRSS:"): return float(l.replace("\t", " ").split(" ", false)[1]) / 1024.0
	return -1.0

func ray_z(scene: Node3D) -> Variant:
	var q := PhysicsRayQueryParameters3D.create(Vector3(7.5, 2.5, 12.0), Vector3(7.5, 2.5, 2.0))
	q.exclude = [scene.player.get_rid()]
	var hit := scene.get_world_3d().direct_space_state.intersect_ray(q)
	return null if hit.is_empty() else hit.position.z

func until_ray(scene: Node3D, want: float) -> int:
	var t0 := Time.get_ticks_usec()
	while true:
		var z: Variant = ray_z(scene)
		if z != null and is_equal_approx(z, want): break
		if Time.get_ticks_usec() - t0 > 20000000: return -1
		await physics_frame
	return Time.get_ticks_usec() - t0

func stats(a: Array) -> String:
	a.sort()
	return "min %.1f / median %.1f / p95 %.1f / max %.1f ms (n=%d)" % [a[0] / 1000.0, a[a.size() / 2] / 1000.0, a[int(a.size() * 0.95)] / 1000.0, a[-1] / 1000.0, a.size()]

func _run() -> void:
	print("BENCH hand-made chunk mesher on ", Engine.get_version_info().string, " (headless, no GPU)")
	var rss0 := rss_mb()
	var tb := Time.get_ticks_usec()
	var scene = Site.instantiate()
	root.add_child(scene)
	await physics_frame
	await physics_frame
	print("startup to meshed+collidable: %.1f ms" % ((Time.get_ticks_usec() - tb) / 1000.0))
	print("RSS before %.1f MB, after build %.1f MB; Godot static mem %.2f MB" % [rss0, rss_mb(), OS.get_static_memory_usage() / 1048576.0])
	var call_us := []; var dig_us := []; var fill_us := []; var e2e := []
	for c in CYCLES:
		var t := Time.get_ticks_usec()
		for z in range(10, 6, -1): scene._edit_cell(Vector3i(7, 2, z), false)
		var d := Time.get_ticks_usec() - t
		call_us.append(d)
		var w := await until_ray(scene, 7.0)
		dig_us.append(w); e2e.append(d + w)
		t = Time.get_ticks_usec()
		for z in range(10, 6, -1): scene._edit_cell(Vector3i(7, 2, z), true)
		call_us.append(Time.get_ticks_usec() - t)
		fill_us.append(await until_ray(scene, 11.0))
	print("4-cell edit, _edit_cell call cost (sync, includes mesh+trimesh rebuild): ", stats(call_us))
	print("4-cell dig -> physics ray sees new collision: ", stats(dig_us))
	print("END-TO-END 4-cell dig (call + wait until physics sees it): ", stats(e2e))
	print("4-cell fill -> physics ray sees restored collision: ", stats(fill_us))
	for z in range(10, 6, -1): scene._edit_cell(Vector3i(7, 2, z), false)
	scene._save()
	print("save file size after 4 edits: ", FileAccess.get_file_as_bytes(scene.SAVE_FILE).size(), " bytes")
	for x in range(5, 11): for z in range(5, 9): scene._edit_cell(Vector3i(x, 2, z), false)
	scene._save()
	print("save file size after 4 + 24 more edits: ", FileAccess.get_file_as_bytes(scene.SAVE_FILE).size(), " bytes")
	print("RSS at end %.1f MB" % rss_mb())
	quit()
