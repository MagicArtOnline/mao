extends Node
## Start screen, benchmark run, results and free look.
## Options after `--`:  --run  --quick  --out=DIR  --expect=vulkan|d3d12  --selftest  --validate=FILE
##   --shot=morning|dusk  --ui=start|look|results (with --from=FILE)  --preset=high  --cam=0..1  --frames=N  --look (start in free look)  --esc-after=SECONDS
## Exit codes: 0 fine, 1 a check failed, 2 aborted, 3 fell back to OpenGL (nothing measured), 4 results not saved.

const Station := preload("res://src/station.gd")
const Presets := preload("res://src/presets.gd")
const Stats := preload("res://src/stats.gd")
const Report := preload("res://src/report.gd")
const Hud := preload("res://src/hud.gd")

const SETTLE := 1.2
const MEASURE := 4.6
const PREWARM := 0.45
const AUTO_START := 15.0

enum Mode { BUILD, MENU, RUN, RESULTS, LOOK }

var args := {}
var mode := Mode.BUILD
var station: Station
var cam: Camera3D
var hud: Hud
var report := {}
var saved := {}

var _abort := false
var _last_us := 0
var _frame_ms := 0.0
var _smooth := 16.0
var _menu_left := AUTO_START
var _yaw := 0.0
var _pitch := 0.0
var _look := {}
var _look_name := "custom"
var _show_help := true
var _been_in_menu := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	if args.has("validate"):
		_validate_file(args.validate)
		return
	if args.has("selftest"):
		var t = load("res://src/selftest.gd").new()
		add_child(t)
		get_tree().quit(await t.run(self))
		return
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if args.has("res"):
		var r: PackedStringArray = args.res.split("x")
		get_window().content_scale_size = Vector2i(int(r[0]), int(r[1]))
	elif not args.has("shot") and not args.has("windowed"):
		get_window().mode = Window.MODE_EXCLUSIVE_FULLSCREEN
	hud = Hud.new()
	add_child(hud)
	# the HUD is laid out for 1920x1080 and scaled to other picture sizes
	hud.scale = Vector2.ONE * (get_window().content_scale_size.y / 1080.0)
	hud.chosen.connect(_on_chosen)
	hud.progress_screen()
	hud.progress("Building the station", "one moment", 0.0)
	await _frames(3)
	make_scene()
	if args.has("shot"):
		await _shot()
	elif args.has("run"):
		if is_fallback():
			await _save_fallback()
			get_tree().quit(3)
			return
		await _run()
		get_tree().quit(2 if report.status == "aborted" else (0 if saved.get("ok", false) else 4))
	elif args.has("look"):
		_enter_look()
	else:
		if is_fallback():
			await _save_fallback()
		_menu()


## Check helper: the same key event a person would send.
func _press_escape() -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_ESCAPE
	ev.pressed = true
	Input.parse_input_event(ev)


func make_scene() -> void:
	station = Station.new()
	add_child(station)
	station.build()
	cam = Camera3D.new()
	cam.fov = 58
	cam.near = 0.08
	cam.far = 2400.0
	add_child(cam)
	cam.transform = station.camera_at(0.0)
	cam.make_current()
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


# ---- what are we running on -------------------------------------------------------

func is_fallback() -> bool:
	return RenderingServer.get_current_rendering_method() != "forward_plus"


func requested_driver() -> String:
	return args.get("expect", "vulkan")


func renderer_info() -> Dictionary:
	var types := ["other", "integrated GPU", "discrete GPU", "virtual GPU", "software (CPU)"]
	var ver := ""
	for part in OS.get_video_adapter_driver_info():
		ver = (ver + " " + part).strip_edges()
	return {
		"method": RenderingServer.get_current_rendering_method(),
		"requested_driver": requested_driver(),
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"fallback": is_fallback(),
		"adapter": RenderingServer.get_video_adapter_name(),
		"adapter_type": types[clampi(RenderingServer.get_video_adapter_type(), 0, 4)],
		"api_version": RenderingServer.get_video_adapter_api_version(),
		"driver_version": ver if ver != "" else "unknown",
	}


func _problem() -> String:
	var r := renderer_info()
	if r.fallback:
		return "Godot fell back to OpenGL (%s). Forward+ did not start, so nothing here can be measured. Update the graphics driver, or try the other .bat file." % r.driver
	if r.driver != r.requested_driver:
		return "Asked for %s but Godot started %s. Results will be labelled %s." % [r.requested_driver, r.driver, r.driver]
	if r.adapter_type == "software (CPU)":
		return "This is a software renderer, not a graphics card. The numbers say nothing about performance."
	if r.adapter_type == "integrated GPU":
		return "Running on integrated graphics. If this PC has a separate card, choose High performance for this program in Windows graphics settings."
	return ""


func new_report() -> Dictionary:
	var v := Engine.get_version_info()
	var info := renderer_info()
	var notes := []
	if _problem() != "":
		notes.append(_problem())
	if args.has("quick"):
		notes.append("Quick test run with shortened segments: not a performance result.")
	var size := get_viewport().get_visible_rect().size
	return {
		"schema": Report.SCHEMA, "status": "complete",
		"valid_for_performance": not info.fallback and info.adapter_type != "software (CPU)" and not args.has("quick"),
		"notes": notes,
		"when_utc": Time.get_datetime_string_from_system(true, true),
		"bench_version": str(ProjectSettings.get_setting("application/config/version")),
		"engine": str(v.string), "build": "release" if not OS.is_debug_build() else "debug",
		"system": {"os": OS.get_name() + " " + OS.get_version(), "cpu": OS.get_processor_name().strip_edges(), "cpu_threads": OS.get_processor_count()},
		"renderer": info,
		"run": {
			"render_resolution": "%dx%d" % [size.x, size.y],
			"window_size": "%dx%d" % [get_window().size.x, get_window().size.y],
			"measure_seconds": measure_s(), "settle_seconds": settle_s(),
			"vsync": "off" if DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED else "ON",
			"scene_build_ms": station.build_ms if station else 0,
			"grass_clumps_at_200_percent": station.grass_instances() if station else 0,
		},
		"segments": [], "terrain_edit": {},
	}


func measure_s() -> float:
	return float(args.get("measure", "0.8")) if args.has("quick") else MEASURE


func settle_s() -> float:
	return float(args.get("settle", "0.3")) if args.has("quick") else SETTLE


# ---- the run --------------------------------------------------------------------------

func _run() -> void:
	mode = Mode.RUN
	_abort = false
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	report = new_report()
	hud.progress_screen()
	station.set_dug(false)
	# warm-up: show every setup once so shaders and pipelines are compiled before anything is timed
	for i in Presets.SEGMENTS.size():
		if _abort:
			break
		var s: Array = Presets.SEGMENTS[i]
		_use(s)
		hud.progress("Warming up", "preparing effect %d of %d.  Esc quits" % [i + 1, Presets.SEGMENTS.size()], 0.06 * i / Presets.SEGMENTS.size())
		await _drive(PREWARM if not args.has("quick") else 0.15, PackedFloat64Array(), {})
	for i in Presets.SEGMENTS.size():
		if _abort:
			break
		await _segment(i)
	if not _abort:
		await _edit_test()
	station.set_dug(false)
	if _abort:
		report.status = "aborted"
		report.valid_for_performance = false
		report.notes.append("Stopped early with Esc.")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_save()


func _use(s: Array) -> void:
	if station.time_of_day != s[3]:
		station.set_time(s[3])
	station.apply(Presets.resolve(s[2]))


func _segment(i: int) -> void:
	var s: Array = Presets.SEGMENTS[i]
	var n := Presets.SEGMENTS.size()
	_use(s)
	hud.progress(s[1], "%d of %d.  Esc quits" % [i + 1, n], 0.06 + 0.86 * i / n)
	cam.transform = station.camera_at(0.0)
	await _hold(settle_s())
	var compiled := _compilations()
	var ms := PackedFloat64Array()
	var extra := {"gpu": PackedFloat64Array(), "cpu": PackedFloat64Array(), "draws": 0.0, "prims": 0.0}
	await _drive(measure_s(), ms, extra)
	if _abort or ms.is_empty():
		return
	var mb := 1.0 / (1024.0 * 1024.0)
	var row := {
		"id": s[0], "label": s[1], "time_of_day": s[3], "settings": station.applied.duplicate(),
		"frame_ms": Stats.summary(ms), "gpu_ms": Stats.summary(extra.gpu), "cpu_render_ms": Stats.summary(extra.cpu),
		"draw_calls": int(extra.draws / ms.size()), "primitives": int(extra.prims / ms.size()),
		"video_mem_mb": snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) * mb, 0.1),
		"texture_mem_mb": snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) * mb, 0.1),
		"buffer_mem_mb": snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) * mb, 0.1),
		"pipeline_compilations": _compilations() - compiled,
		"avg_ms_vs_base": 0.0,
	}
	if not report.segments.is_empty():
		row.avg_ms_vs_base = snappedf(row.frame_ms.avg - report.segments[0].frame_ms.avg, 0.001)
	report.segments.append(row)


func _compilations() -> int:
	var t := 0
	for k in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
		t += RenderingServer.get_rendering_info(k)
	return t


func _hold(seconds: float) -> void:
	var end := Time.get_ticks_usec() + int(seconds * 1e6)
	await _frames(2)
	while Time.get_ticks_usec() < end and not _abort:
		await get_tree().process_frame


## Flies the camera path once in `seconds`, collecting one sample per drawn frame.
func _drive(seconds: float, ms: PackedFloat64Array, extra: Dictionary) -> void:
	var vp := get_viewport().get_viewport_rid()
	var t0 := Time.get_ticks_usec()
	var last := t0
	while not _abort:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		cam.transform = station.camera_at((now - t0) / 1e6 / seconds)
		ms.append((now - last) / 1000.0)
		last = now
		if not extra.is_empty():
			extra.gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
			extra.cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu())
			extra.draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			extra.prims += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		if (now - t0) / 1e6 >= seconds:
			break


## Digs and refills one terrain chunk while SDFGI runs: first leaving the bounce light stale,
## then forcing Godot to rebuild it by switching SDFGI off for two frames.
func _edit_test() -> void:
	var p := Presets.resolve({"sdfgi": true, "volfog": true, "ssao": true, "glow": true})
	if station.time_of_day != "morning":
		station.set_time("morning")
	station.apply(p)
	cam.transform = station.camera_at(0.78)
	hud.progress("Digging while the light is on", "worst single frame.  Esc quits", 0.93)
	await _hold(settle_s() + 0.6)
	var normal := PackedFloat64Array()
	await _watch(normal, 40 if not args.has("quick") else 6)
	normal.sort()
	var out := {
		"median_frame_ms": snappedf(Stats.percentile(normal, 50.0), 0.001),
		"method": "One 8 m terrain chunk gets new vertex data. 'edit_and_toggle' also sets sdfgi_enabled false for two frames, then true. Watched: 45 frames after each edit.",
	}
	for kind in ["edit_only", "edit_and_toggle"]:
		var worst := PackedFloat64Array()
		var over := 0
		for i in (6 if not args.has("quick") else 2):
			if _abort:
				return
			var ms := PackedFloat64Array()
			var last := Time.get_ticks_usec()
			station.set_dug(not station.dug)
			if kind == "edit_and_toggle":
				station.env.sdfgi_enabled = false
				for f in 2:
					await get_tree().process_frame
					ms.append((Time.get_ticks_usec() - last) / 1000.0)
					last = Time.get_ticks_usec()
				station.env.sdfgi_enabled = true
			await _watch(ms, 45 if not args.has("quick") else 6, last)
			for x in ms:
				if x > 33.0:
					over += 1
			ms.sort()
			worst.append(ms[ms.size() - 1])
		worst.sort()
		out[kind] = {"repeats": worst.size(), "worst_ms": snappedf(worst[worst.size() - 1], 0.001),
			"median_worst_ms": snappedf(Stats.percentile(worst, 50.0), 0.001), "frames_over_33ms": over}
		hud.progress("Digging while the light is on", "worst single frame.  Esc quits", 0.97)
	report.terrain_edit = out


func _watch(ms: PackedFloat64Array, frames: int, last := 0) -> void:
	if last == 0:
		await get_tree().process_frame
		last = Time.get_ticks_usec()
	for i in frames:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		ms.append((now - last) / 1000.0)
		last = now


func result_dirs() -> PackedStringArray:
	var d := PackedStringArray()
	if args.has("out"):
		d.append(args.out)
	elif OS.has_feature("template"):
		d.append(OS.get_executable_path().get_base_dir().path_join("results"))
	d.append("user://results")
	return d


func _save() -> void:
	saved = Report.save(report, result_dirs())
	print(Report.table(report))
	print("saved: ", saved.get("json", saved.error))
	if args.has("run"):
		return
	mode = Mode.RESULTS
	hud.results_screen(report, saved.get("dir", ""), "" if saved.ok else "Not saved: " + str(saved.error))


func _save_fallback() -> void:
	report = new_report()
	report.status = "fallback_to_opengl"
	saved = Report.save(report, result_dirs())
	printerr("FALLBACK: ", _problem())


# ---- menu and free look ------------------------------------------------------------------

func _menu() -> void:
	mode = Mode.MENU
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	station.set_time("dusk")
	station.apply(Presets.by_id("low" if is_fallback() else "medium"))
	var r := renderer_info()
	var lines := PackedStringArray(["%s   |   %s on %s" % [r.adapter, "Forward+" if not r.fallback else "OpenGL", r.driver],
		"Results are saved next to this program. Nothing is sent anywhere."])
	hud.start_screen(lines, _problem(), not r.fallback)
	# only the first visit counts down; coming back from a run or free look must not start another run
	_menu_left = INF if _been_in_menu else AUTO_START
	_been_in_menu = true


func _on_chosen(action: String) -> void:
	match action:
		"run":
			await _run()
		"look":
			_enter_look()
		"quit":
			get_tree().quit(3 if is_fallback() else 0)
		"folder":
			OS.shell_open(saved.dir)
		"copy":
			DisplayServer.clipboard_set(Report.table(report))


func _enter_look() -> void:
	mode = Mode.LOOK
	_look_name = "low" if is_fallback() else "medium"
	_look = Presets.by_id(_look_name)
	station.apply(_look)
	hud.look_screen()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var e := cam.transform.basis.get_euler()
	_pitch = e.x
	_yaw = e.y


const KEYS := {
	KEY_1: ["sdfgi", "SDFGI"], KEY_2: ["volfog", "volumetric fog"], KEY_3: ["ssao", "SSAO"], KEY_4: ["ssil", "SSIL"],
	KEY_5: ["contact", "contact shadows"], KEY_6: ["soft", "soft shadows"], KEY_7: ["ssr", "reflections"],
	KEY_8: ["glow", "glow"], KEY_9: ["taa", "TAA"], KEY_0: ["fsr2", "FSR2 quality"], KEY_M: ["magic", "magic"],
}


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion and mode == Mode.LOOK and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= ev.relative.x * 0.0022
		_pitch = clampf(_pitch - ev.relative.y * 0.0022, -1.5, 1.5)
	if mode == Mode.MENU and (ev is InputEventKey or ev is InputEventMouseButton) and ev.is_pressed():
		_menu_left = INF


func _input(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	if mode == Mode.MENU:
		_menu_left = INF
	if ev.keycode == KEY_ESCAPE:
		match mode:
			Mode.RUN: _abort = true
			Mode.LOOK: _menu.call_deferred()
			Mode.MENU, Mode.RESULTS: get_tree().quit()
		return
	if mode != Mode.LOOK:
		return
	if KEYS.has(ev.keycode):
		var k: String = KEYS[ev.keycode][0]
		_look[k] = not _look[k]
		if k == "taa" and _look.taa:
			_look.fsr2 = false
		if k == "fsr2" and _look.fsr2:
			_look.taa = false
		_look_name = "custom"
	match ev.keycode:
		KEY_G:
			_look.grass = {0.0: 0.5, 0.5: 1.0, 1.0: 2.0, 2.0: 0.0}[_look.grass]
			_look_name = "custom"
		KEY_P:
			_look_name = {"low": "medium", "medium": "high", "high": "base", "base": "low", "custom": "low"}[_look_name]
			_look = Presets.by_id(_look_name)
		KEY_T:
			station.set_time("dusk" if station.time_of_day == "morning" else "morning")
		KEY_X:
			station.set_dug(not station.dug)
			return
		KEY_H:
			_show_help = not _show_help
			return
	station.apply(_look)


func _process(dt: float) -> void:
	var now := Time.get_ticks_usec()
	_frame_ms = (now - _last_us) / 1000.0
	_last_us = now
	_smooth = lerpf(_smooth, _frame_ms, 0.05)
	if args.has("esc-after") and now / 1e6 > float(args["esc-after"]):
		args.erase("esc-after")
		_press_escape()
	if mode == Mode.MENU:
		cam.transform = station.camera_at(0.12 + 0.10 * sin(now / 1e6 * 0.10))
		_menu_left -= dt
		if _menu_left <= 0.0:
			_on_chosen("run")
		elif is_finite(_menu_left):
			hud.live("Starts by itself in %d s. Press any key to stop the countdown." % ceili(_menu_left))
		else:
			hud.live("Ready.")
	elif mode == Mode.LOOK:
		cam.basis = Basis.from_euler(Vector3(_pitch, _yaw, 0))
		var d := Vector3(Input.get_axis("ui_left", "ui_right"), 0, 0)
		d.x += float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		d.z = float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
		var up := float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q))
		var speed := 9.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 3.2
		var p := cam.position + (cam.basis * d.limit_length() + Vector3.UP * up) * speed * minf(dt, 0.1)
		p.y = clampf(p.y, station.ground_y(p.x, p.z) + 0.35, 60.0)
		cam.position = Vector3(clampf(p.x, -60, 60), p.y, clampf(p.z, -60, 60))
		_look_text()


func _look_text() -> void:
	var t := "%.1f ms   %d pictures/s   preset: %s   %s" % [_smooth, roundi(1000.0 / maxf(_smooth, 0.001)), _look_name, station.time_of_day]
	if _show_help:
		t += "\nWASD walk, Q/E down/up, Shift faster, mouse look\n"
		for k in KEYS:
			t += "\n%s  %s: %s" % [OS.get_keycode_string(k), KEYS[k][1], "on" if _look[KEYS[k][0]] else "off"]
		t += "\nG  grass: %d %%\nP  next preset\nT  morning or dusk\nX  dig or refill (bounce light stays stale until 1 is pressed twice)\nH  hide this text\nEsc  menu" % int(_look.grass * 100)
	hud.live(t)


# ---- tools for checks and pictures ------------------------------------------------------------

func _shot() -> void:
	hud.clear()
	station.set_time(args.shot if args.shot in ["morning", "dusk"] else "dusk")
	station.apply(Presets.by_id(args.get("preset", "high")))
	if args.has("dig"):
		station.set_dug(true)
	cam.transform = station.camera_at(float(args.get("cam", "0")))
	if args.has("pos"):
		var f: PackedFloat64Array = args.pos.split_floats(",")
		cam.look_at_from_position(Vector3(f[0], f[1], f[2]), Vector3(f[3], f[4], f[5]))
	match args.get("ui", ""):
		"start":
			_menu()
			mode = Mode.BUILD
		"results":
			hud.results_screen(JSON.parse_string(FileAccess.get_file_as_string(args.from)), "results", "")
		"look":
			_enter_look()
	await _frames(int(args.get("frames", "45")))
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	var err := im.save_png(args.get("out", "user://shot.png"))
	print("shot ", im.get_size(), " err=", err, " method=", RenderingServer.get_current_rendering_method(), " build_ms=", station.build_ms,
		" grass=", station.grass_instances(), " draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		" prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	get_tree().quit(3 if is_fallback() else (0 if err == OK else 1))


func _validate_file(path: String) -> void:
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	var bad := PackedStringArray(["not a JSON object"]) if not d is Dictionary else Report.validate(d)
	print("valid" if bad.is_empty() else "INVALID: " + ", ".join(bad))
	get_tree().quit(0 if bad.is_empty() else 1)
