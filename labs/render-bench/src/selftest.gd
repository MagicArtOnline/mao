extends Node
## Fast checks that need no graphics card: run with `godot --headless --path . -- --selftest`.
## Prints one line per check; the caller exits 0 when all pass and 1 when any fails.

const Stats := preload("res://src/stats.gd")
const Presets := preload("res://src/presets.gd")
const Report := preload("res://src/report.gd")

var _failed := 0
var _count := 0


func ok(cond: bool, what: String) -> void:
	_count += 1
	if not cond:
		_failed += 1
	print("PASS " if cond else "FAIL ", what)


func near(a: float, b: float) -> bool:
	return absf(a - b) < 0.0011


func run(main: Node) -> int:
	_statistics()
	main.make_scene()
	await get_tree().process_frame
	_scene(main.station)
	_presets(main.station)
	_edit(main.station)
	_report(main)
	print("selftest: %d checks, %d failed" % [_count, _failed])
	return 0 if _failed == 0 else 1


func _statistics() -> void:
	# 1..100 shuffled: rank = p/100 * 99, so p95 = 95.05 and p99 = 99.01
	var a := PackedFloat64Array()
	for i in 100:
		a.append(((i * 37) % 100) + 1)
	var s := Stats.summary(a)
	ok(s.count == 100 and near(s.avg, 50.5), "average of 1..100 is 50.5")
	ok(near(s.p50, 50.5) and near(s.p95, 95.05) and near(s.p99, 99.01), "percentiles of 1..100")
	ok(near(s.max, 100.0) and near(s.worst_1pct_avg, 100.0), "worst 1 % of 1..100")
	ok(a[0] == 1.0 and a[1] == 38.0, "input is not reordered")
	var spike := PackedFloat64Array()
	spike.resize(199)
	spike.fill(10.0)
	spike.append(110.0)
	s = Stats.summary(spike)
	ok(near(s.avg, 10.5) and near(s.p95, 10.0) and near(s.worst_1pct_avg, 60.0), "one spike in 200 frames")
	ok(Stats.summary(PackedFloat64Array()).avg == 0.0 and near(Stats.summary(PackedFloat64Array([7.0])).p99, 7.0), "empty and single inputs")


func _scene(st: Node3D) -> void:
	ok(st.get_child_count() > 100, "scene builds (%d nodes, %d ms)" % [st.get_child_count(), st.build_ms])
	ok(st.magic_particles() == 1500 and st.magic_light_count() == 4, "1500 particles and 4 lights")
	ok(st.grass_instances() > 50000, "grass clumps: %d" % st.grass_instances())
	var bad := 0
	for mi in st.find_children("*", "MeshInstance3D", true, false):
		var box: AABB = mi.mesh.get_aabb()
		if mi.mesh.get_surface_count() == 0 or not (box.position.is_finite() and box.size.is_finite()):
			bad += 1
	ok(bad == 0, "every mesh has finite geometry")
	var under := 0
	for i in 101:
		var p: Vector3 = st.camera_at(i / 100.0).origin
		if p.y < st.ground_y(p.x, p.z) + 1.0:
			under += 1
	ok(under == 0, "camera path stays above the ground")
	ok(st.state_at(st.FIRE.x, st.FIRE.y).g > 0.8 and st.state_at(st.FROST.x, st.FROST.y).b > 0.8 and st.state_at(st.stream_x(0.0), 0.0).r > 0.9, "burnt, frosted and wet patches are in the mask")


func _presets(st: Node3D) -> void:
	var ids := {}
	var vp := get_viewport()
	for s in Presets.SEGMENTS:
		ids[s[0]] = true
		for k in s[2]:
			ok(k == "_from" or Presets.BASE.has(k), "%s: setting %s is known" % [s[0], k])
		var p := Presets.resolve(s[2])
		st.set_time(s[3])
		st.apply(p)
		var e: Environment = st.env
		var good: bool = e.sdfgi_enabled == p.sdfgi and e.volumetric_fog_enabled == p.volfog and e.ssao_enabled == p.ssao \
			and e.ssil_enabled == p.ssil and e.ssr_enabled == p.ssr and e.glow_enabled == p.glow \
			and st.sun.shadow_contact_shadows_allow == p.contact and (st.sun.light_angular_distance > 0.0) == p.soft \
			and vp.use_taa == p.taa and (vp.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR2) == p.fsr2 and st._magic.visible == p.magic \
			and st.time_of_day == s[3]
		ok(good, "preset applies: " + s[0])
	ok(ids.size() == Presets.SEGMENTS.size(), "segment ids are unique")
	ok(Presets.SEGMENTS[0][0] == "base" and Presets.resolve({}) == Presets.BASE, "first segment is base")
	for id in ["sdfgi", "volfog", "ssao", "ssil", "contact", "soft", "ssr", "glow", "taa", "fsr2", "magic"]:
		var p := Presets.by_id(id)
		var diff := 0
		for k in p:
			if p[k] != Presets.BASE[k]:
				diff += 1
		ok(diff == 1, "%s differs from base in one setting" % id)
	var m := preload("res://src/main.gd")
	var total: float = Presets.SEGMENTS.size() * (m.PREWARM + m.SETTLE + m.MEASURE) + 20.0
	ok(total <= 180.0, "planned run is %.0f s, at most 180" % total)


func _edit(st: Node3D) -> void:
	var before: float = st.ground_y(st.DIG.x, st.DIG.y)
	st.set_dug(true)
	ok(st.ground_y(st.DIG.x, st.DIG.y) < before - 0.9, "digging lowers the ground")
	st.set_dug(false)
	ok(near(st.ground_y(st.DIG.x, st.DIG.y), before), "refilling restores it")


func _report(main: Node) -> void:
	var r: Dictionary = main.new_report()
	var f := Stats.summary(PackedFloat64Array([10.0, 11.0, 12.0]))
	for s in Presets.SEGMENTS:
		r.segments.append({"id": s[0], "label": s[1], "time_of_day": s[3], "settings": Presets.resolve(s[2]), "frame_ms": f, "gpu_ms": f, "cpu_render_ms": f,
			"draw_calls": 1, "primitives": 2, "video_mem_mb": 3.0, "texture_mem_mb": 1.0, "buffer_mem_mb": 2.0, "pipeline_compilations": 0, "avg_ms_vs_base": 0.0})
	var e := {"repeats": 1, "worst_ms": 1.0, "median_worst_ms": 1.0, "frames_over_33ms": 0}
	r.terrain_edit = {"median_frame_ms": 1.0, "method": "test", "edit_only": e, "edit_and_toggle": e}
	ok(Report.validate(r).is_empty(), "a full report is valid " + str(Report.validate(r)))
	var dir := OS.get_user_data_dir().path_join("selftest")
	var res := Report.save(r, PackedStringArray(["res://project.godot/results", dir]))
	ok(res.ok, "report is saved to the first writable folder " + str(res.error))
	if res.ok:
		var back = JSON.parse_string(FileAccess.get_file_as_string(res.json))
		ok(back is Dictionary and Report.validate(back).is_empty(), "the JSON file reads back as valid")
		ok(FileAccess.get_file_as_string(res.txt).contains("HIGH preset"), "the text table lists the presets")
		DirAccess.remove_absolute(res.json)
		DirAccess.remove_absolute(res.txt)
	var broken := r.duplicate(true)
	broken.segments[3].erase("gpu_ms")
	ok(not Report.validate(broken).is_empty(), "a missing field is refused")
	broken = r.duplicate(true)
	broken.segments[0].frame_ms = f.duplicate()
	broken.segments[0].frame_ms.p95 = 99.0
	ok(not Report.validate(broken).is_empty(), "impossible percentiles are refused")
	broken = r.duplicate(true)
	broken.notes.append("saved in " + OS.get_user_data_dir())
	ok(not Report.save(broken, PackedStringArray([dir])).ok, "a report containing a private path is refused")
	# headless has no Forward+, so this also exercises the fallback branch
	ok(main.is_fallback() == (RenderingServer.get_current_rendering_method() != "forward_plus"), "fallback detection agrees with the engine")
