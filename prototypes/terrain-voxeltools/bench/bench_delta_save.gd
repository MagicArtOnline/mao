extends SceneTree
## Headless (dummy renderer, NO GPU) re-measurement with the delta list as the save format.
## Per backend: bytes of the exported delta list for 4 and 28 edits, and time from "fresh session + import saved list"
## until a physics ray sees the saved tunnel (z=7), 10 trials. Quantised by the 60 Hz physics tick.
## godot --headless --path . --script res://bench/bench_delta_save.gd
const TRIALS := 10
func _initialize() -> void:
	call_deferred("_run")

func ray_z(b) -> Variant:
	return b.ray(Vector3(7.5, 2.5, 12.0), Vector3(7.5, 2.5, 2.0))

func _run() -> void:
	print("BENCH delta-list save/load, Godot ", Engine.get_version_info().string, " headless, no GPU")
	for name in ["voxeltools", "hybrid"]:
		var b = load("res://contract/backend_%s.gd" % name).new()
		b.host = self
		await b.setup()
		for z in range(10, 6, -1): b.edit(Vector3i(7, 2, z), false)
		var s4: String = b.export_json()
		for x in range(5, 11): for z in range(5, 9): b.edit(Vector3i(x, 2, z), false)
		var s28: String = b.export_json()
		print("%s: delta list 4 edits = %d bytes, %d edits = %d bytes" % [name, s4.length(), b.edit_count(), s28.length()])
		var samples := []
		var data = JSON.parse_string(s4)
		for i in TRIALS:
			await b.new_session()
			var t0 := Time.get_ticks_usec()
			var r: Dictionary = b.import_data(data)
			var ok := false
			while Time.get_ticks_usec() - t0 < 20000000:
				var z = ray_z(b)
				if z != null and is_equal_approx(z, 7.0): ok = true; break
				await physics_frame
			samples.append((Time.get_ticks_usec() - t0) / 1000.0 if ok and r.accepted else -1.0)
		samples.sort()
		print("%s: load (fresh session already meshed, import 4-edit list) -> ray sees z=7: min %.1f / median %.1f / max %.1f ms (n=%d)" % [name, samples[0], samples[TRIALS / 2], samples[-1], TRIALS])
		await b.teardown()
	quit()
