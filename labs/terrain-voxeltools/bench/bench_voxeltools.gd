extends SceneTree
## Headless CPU/wall-clock numbers for Voxel Tools. NO GPU, NO rendering: Godot's dummy
## renderer ignores draw cost. Latency is quantised by the 60 Hz physics tick (~16.7 ms).
## Run: godot --headless --path . --script res://bench/bench_voxeltools.gd
const Site = preload("res://game/site.gd")
const Z_OFF := 8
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

func ray_z(site: Node3D) -> Variant:
	var q := PhysicsRayQueryParameters3D.create(Vector3(7.5, 2.5, 12.0 + Z_OFF), Vector3(7.5, 2.5, 2.0 + Z_OFF))
	var hit := site.get_world_3d().direct_space_state.intersect_ray(q)
	return null if hit.is_empty() else hit.position.z - Z_OFF

func until_ray(site: Node3D, want: float) -> int:
	var t0 := Time.get_ticks_usec()
	while true:
		var z: Variant = ray_z(site)
		if z != null and is_equal_approx(z, want): break
		if Time.get_ticks_usec() - t0 > 20000000: return -1
		await physics_frame
	return Time.get_ticks_usec() - t0

func db_bytes(db: String) -> String:
	var parts := []
	for suffix in ["", "-wal", "-shm", "-journal"]:
		if FileAccess.file_exists(db + suffix): parts.append("%s=%d" % [suffix if suffix != "" else "db", FileAccess.get_file_as_bytes(db + suffix).size()])
	return ", ".join(parts)

func stats(a: Array) -> String:
	a.sort()
	return "min %.1f / median %.1f / p95 %.1f / max %.1f ms (n=%d)" % [a[0] / 1000.0, a[a.size() / 2] / 1000.0, a[int(a.size() * 0.95)] / 1000.0, a[-1] / 1000.0, a.size()]

func _run() -> void:
	print("BENCH Voxel Tools GDExtension 1.7x on ", Engine.get_version_info().string, " (headless, no GPU)")
	var rss0 := rss_mb()
	var db := OS.get_user_data_dir().path_join("bench.sqlite")
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir())
	var tb := Time.get_ticks_usec()
	var site := Site.new()
	root.add_child(site)
	site.build(db)
	var area := AABB(Vector3(0, 0, Z_OFF), Vector3(Site.SIZE))
	while not site.terrain.is_area_meshed(area): await physics_frame
	for i in 4: await physics_frame
	print("startup to meshed+collidable: %.1f ms" % ((Time.get_ticks_usec() - tb) / 1000.0))
	print("RSS before %.1f MB, after build %.1f MB; Godot static mem %.2f MB" % [rss0, rss_mb(), OS.get_static_memory_usage() / 1048576.0])
	var call_us := []; var dig_us := []; var fill_us := []; var e2e := []
	for c in CYCLES:
		var t := Time.get_ticks_usec()
		for z in range(10, 6, -1): site.edit(Vector3i(7, 2, z), false)
		var d := Time.get_ticks_usec() - t
		call_us.append(d)
		var w := await until_ray(site, 7.0)
		dig_us.append(w); e2e.append(d + w)
		t = Time.get_ticks_usec()
		for z in range(10, 6, -1): site.edit(Vector3i(7, 2, z), true)
		call_us.append(Time.get_ticks_usec() - t)
		fill_us.append(await until_ray(site, 11.0))
	print("4-cell edit, set_voxel call cost (sync): ", stats(call_us))
	print("4-cell dig -> physics ray sees new collision: ", stats(dig_us))
	print("END-TO-END 4-cell dig (call + wait until physics sees it): ", stats(e2e))
	print("4-cell fill -> physics ray sees restored collision: ", stats(fill_us))
	# Save sizes. Dig 4 cells, then a 24-cell layer, save each time.
	for z in range(10, 6, -1): site.edit(Vector3i(7, 2, z), false)
	await until_ray(site, 7.0)
	var tr = site.terrain.save_modified_blocks()
	while not tr.is_complete(): await physics_frame
	print("SQLite bytes after 4 edits (db+wal, stream still open): ", db_bytes(db))
	for x in range(5, 11): for z in range(5, 9): site.edit(Vector3i(x, 2, z), false)
	tr = site.terrain.save_modified_blocks()
	while not tr.is_complete(): await physics_frame
	print("SQLite bytes after 4 + 24 more edits (db+wal, stream still open): ", db_bytes(db))
	print("RSS at end %.1f MB" % rss_mb())
	site.free_terrain()
	for i in 10: await physics_frame
	print("SQLite bytes after terrain freed (stream closed): ", db_bytes(db))
	quit()
