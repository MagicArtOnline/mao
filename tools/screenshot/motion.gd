extends SceneTree
## Picture strips and frames of the character's moves on a bare floor (game/tests/motion_stage.gd); run through run.sh with SHOT_DRIVER=motion.
##   SHOT_ONLY=run,turn        moves by their names in motion_stage.gd (default: all but the long ones)
##   SHOT_FROM=0.4 SHOT_EVERY=3   first moment (s) and frames between two pictures of a strip; SHOT_COUNT=12 pictures
##   SHOT_VIEWS=side,behind    also front, quarter
##   SHOT_FILM=1               every second frame as its own file in OUT/<move>/, for a video
const Stage = preload("res://tests/motion_stage.gd")
const VIEWS := {"side": [90.0, 4.2, 0.0], "behind": [180.0, 3.6, 0.55], "front": [0.0, 4.2, 0.0], "quarter": [40.0, 4.2, 0.3]}
var stage
var cameras := {}
var out := OS.get_environment("SHOT_OUT")
var pane := Vector2i(250, 400)

func _initialize() -> void:
	print("RENDERER ", RenderingServer.get_current_rendering_method(), " on ", RenderingServer.get_video_adapter_name())
	call_deferred("_run")

func _env(name: String, usual: String) -> String:
	var said := OS.get_environment(name)
	return usual if said == "" else said

func _run() -> void:
	RenderingServer.render_loop_enabled = false
	var film := OS.get_environment("SHOT_FILM") != ""
	if film: pane = Vector2i(480, 540)
	root.size = pane
	root.msaa_3d = Viewport.MSAA_4X
	stage = Stage.new()
	root.add_child(stage)
	_light()
	var camera := Camera3D.new()
	camera.fov = 28.0
	root.add_child(camera)
	camera.make_current()
	var views := _env("SHOT_VIEWS", "side,behind").split(",")
	var moves: Array = Array(_env("SHOT_ONLY", ",".join(Stage.MOVES.keys().filter(func(m: String) -> bool: return Stage.seconds(m) < 8.0))).split(","))
	var first := roundi(float(_env("SHOT_FROM", "0.4")) * 60.0)
	var count := int(_env("SHOT_COUNT", "12"))
	for move: String in moves:
		var every := int(_env("SHOT_EVERY", str(maxi(1, (roundi(Stage.seconds(move) * 60.0) - first) / count))))
		var sheet := Image.create(pane.x * count, pane.y * views.size(), false, Image.FORMAT_RGB8)
		if film: DirAccess.make_dir_recursive_absolute(out + "/" + move)
		await stage.play(move, func(frame: int) -> void:
			if film and frame % 2 != 0: return
			if not film and (frame < first or (frame - first) % every != 0 or (frame - first) / every >= count): return
			var picture := Image.create(pane.x * views.size(), pane.y, false, Image.FORMAT_RGB8)
			for v in views.size():
				_frame(camera, VIEWS[views[v]])
				RenderingServer.force_draw(false)
				var shot := root.get_texture().get_image()
				shot.convert(Image.FORMAT_RGB8)
				if film: picture.blit_rect(shot, Rect2i(Vector2i.ZERO, pane), Vector2i(v * pane.x, 0))
				else: sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, pane), Vector2i((frame - first) / every * pane.x, v * pane.y))
			if film: picture.save_jpg("%s/%s/%04d.jpg" % [out, move, frame / 2], 0.92))
		if not film: sheet.save_jpg("%s/%s.jpg" % [out, move], 0.9)
		print("saved ", move)
	quit(0)

## A camera that stays beside the character, whatever way it turns: the way of the first aim counts.
func _frame(camera: Camera3D, view: Array) -> void:
	var at: Vector3 = stage.player.global_position + Vector3(0, -0.02, 0)
	var way := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(view[0]))
	camera.look_at_from_position(at + way * view[1] + Vector3.UP * view[2], at)
	camera.force_update_transform()  # two views in one frame: the server must hear of each

func _light() -> void:
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = Color("8d9aa3")
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color("b9c6d2")
	air.ambient_light_energy = 0.7
	var world := WorldEnvironment.new()
	world.environment = air
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 14.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.look_at_from_position(Vector3(3, 6, 2), Vector3.ZERO)
	root.add_child(sun)
	# lines a metre apart show a sliding foot
	var grid := StandardMaterial3D.new()
	var tile := Image.create(64, 64, true, Image.FORMAT_RGB8)
	tile.fill(Color("6f7468"))
	for i in 64:
		for k in 2:
			tile.set_pixel(i, k, Color("4c5049"))
			tile.set_pixel(k, i, Color("4c5049"))
	tile.generate_mipmaps()
	grid.albedo_texture = ImageTexture.create_from_image(tile)
	grid.uv1_triplanar = true
	grid.uv1_world_triplanar = true
	grid.uv1_scale = Vector3.ONE * 2.0
	for body in stage.get_children():
		if body is StaticBody3D: body.get_child(1).material_override = grid
