extends SceneTree
## Pictures of the generated land around the lab (see README.md); run it through run.sh with SHOT_DRIVER=land. Prints draw calls and
## primitives of every picture, so it is also how the budget is checked.
##
## Environment: SHOT_OUT, SHOT_SIZE, SHOT_RENDERER as for driver.gd; SHOT_ONLY (comma separated, default all): start_n, start_e,
## start_s, start_w, km02, km1, km3, hills, swamp, ridge, glass, fly (a row of frames in fast flight), or a free place as
## at:<x>:<z>:<metres above ground>:<yaw>:<pitch in degrees>.
const World = preload("res://scenes/world.tscn")
const NAMES := ["start_n", "start_e", "start_s", "start_w", "km02", "km1", "km3", "hills", "swamp", "ridge", "glass", "fly"]
const YAW := {"start_n": 0, "start_e": -90, "start_s": 180, "start_w": 90}
var lab: Node
var out := ""
var size := Vector2i(1280, 720)

func _initialize() -> void:
	out = OS.get_environment("SHOT_OUT")
	print("RENDERER ", RenderingServer.get_current_rendering_method(), " on ", RenderingServer.get_video_adapter_name())
	var asked := OS.get_environment("SHOT_SIZE").split("x")
	if asked.size() == 2: size = Vector2i(int(asked[0]), int(asked[1]))
	call_deferred("_run")

func _run() -> void:
	RenderingServer.render_loop_enabled = false
	root.size = size
	lab = World.instantiate()
	root.add_child(lab)
	await process_frame
	lab.hud.hide()
	if lab.open_land != null: lab.open_land.stream.Budget = 300.0 # a picture has no frame rate; the flight sets it back
	var names: Array = NAMES if OS.get_environment("SHOT_ONLY") == "" else Array(OS.get_environment("SHOT_ONLY").split(","))
	for name in names: await _shot(name)
	quit(0)

func _shot(name: String) -> void:
	var lands: Dictionary = lab.open_land.stream.OpeningLands() if lab.open_land != null else {}
	if YAW.has(name): await _picture(name, Vector2(0, 1), 0.95, YAW[name], 0.0)
	elif name.begins_with("at:"):
		var n := name.split(":")
		await _picture("at_" + "_".join(n.slice(1)), Vector2(float(n[1]), float(n[2])), float(n[3]), float(n[4]), float(n[5]))
	elif name == "fly": await _fly()
	elif name in ["km02", "km1", "km3"]:
		var far: float = {"km02": 200.0, "km1": 1000.0, "km3": 3000.0}[name]
		await _picture(name, Vector2(0, -far), 1.0, 0.0, 0.0)
	elif lands.has(name):
		# from a little outside the middle, looking in
		var middle: Vector2 = lands[name]
		await _picture(name, middle * 0.86, 4.0, rad_to_deg(atan2(-middle.x, -middle.y)), -6.0)
	else: await _picture(name, Vector2(-120, 160), 2.0, 150.0, 0.0)

func _put(at: Vector2, above: float, yaw: float, pitch: float) -> void:
	lab.mover.set_flying(lab.player, true)
	if lab.open_land != null: lab.open_land.return_to_lab()
	var y: float = 0.0 if at.length() < 20.0 else lab.open_land.stream.HeightAt(at.x, at.y)
	lab.player.position = Vector3(at.x, y + above, at.y)
	lab.player.rotation.y = deg_to_rad(yaw)
	lab.camera.rotation.x = deg_to_rad(pitch)

func _picture(name: String, at: Vector2, above: float, yaw: float, pitch: float) -> void:
	_put(at, above, yaw, pitch)
	for i in 4: await process_frame
	if lab.open_land == null: # the closed scenery, for comparing the start views
		await _save(name)
		return
	var began := Time.get_ticks_msec()
	while not lab.open_land.stream.Settled() and Time.get_ticks_msec() - began < 120000: await process_frame
	await _save(name)
	print("STATS ", lab.open_land.stream.Stats())

func _save(name: String, frames: int = 8) -> void:
	RenderingServer.render_loop_enabled = true
	for i in frames: await process_frame
	RenderingServer.render_loop_enabled = false
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("SHOT ", name, "" if lab.open_land == null or lab.open_land.stream.Settled() else " (still loading)", " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		" primitives ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))

## Eight pictures a second apart at the highest flying speed, at the pace of a real clock so the workers get no extra time.
func _fly() -> void:
	_put(Vector2(-60, -60), 14.0, 20.0, -8.0)
	for i in 4: await process_frame
	while not lab.open_land.stream.Settled(): await process_frame
	lab.open_land.stream.Budget = 2.0
	var way: Vector3 = -lab.player.global_basis.z * 22.0
	for shot in 8:
		var began := Time.get_ticks_msec()
		var last := began
		while Time.get_ticks_msec() - began < 1000:
			OS.delay_msec(12)
			await process_frame
			var now := Time.get_ticks_msec()
			lab.player.position += way * (now - last) / 1000.0
			last = now
			lab.player.position.y = lab.open_land.stream.HeightAt(lab.player.position.x, lab.player.position.z) + 14.0
		await _save("fly_%d" % shot, 4)
	print("STATS ", lab.open_land.stream.Stats())
