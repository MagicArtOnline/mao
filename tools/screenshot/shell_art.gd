extends SceneTree
## Makes the pictures of the shell from the game itself, into the directory SHOT_OUT: title.webp (the clearing in the evening, without a player),
## boot.png and icon.png (the emblem). Copy them to game/shell/art after a change of the look; run it through run.sh with
## SHOT_DRIVER=shell_art SHOT_RENDERER=forward_plus SHOT_SIZE=2560x1440.
## SHOT_VIEW ("x,y,z,yaw,pitch" in metres and degrees) tries another place.
const World = preload("res://scenes/world.tscn")
const Emblem = preload("res://shell/emblem.gd")
const MenuTheme = preload("res://shell/menu_theme.gd")
const Text = preload("res://scripts/workbench_text.gd")
const LookRegistry = preload("res://look/look_registry.gd")
const VIEW := "9.5,3.4,9.0,31,-6"
const TIME := "dusk"
const QUALITY := 0.88
const BOOT := Vector2i(720, 480)
const ICON := 256

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var out := OS.get_environment("SHOT_OUT")
	var tokens = LookRegistry.create().ui_tokens()
	if not OS.has_environment("SHOT_VIEW"):
		await _emblem(tokens, BOOT, true, out.path_join("boot.png"))
		await _emblem(tokens, Vector2i(ICON, ICON), false, out.path_join("icon.png"))
	RenderingServer.render_loop_enabled = false
	var asked := OS.get_environment("SHOT_SIZE").split("x")
	root.size = Vector2i(int(asked[0]), int(asked[1]))
	var world: Node3D = World.instantiate()
	root.add_child(world)
	await process_frame
	world.hud.hide()
	world.look.set_time_of_day(TIME)
	world.open_land.stream.Budget = 300.0
	var view := (OS.get_environment("SHOT_VIEW") if OS.has_environment("SHOT_VIEW") else VIEW).split_floats(",")
	world.mover.set_flying(world.player, true)
	world.player.global_position = Vector3(view[0], view[1], view[2])
	world.player.rotation.y = deg_to_rad(view[3])
	world.camera.rotation.x = deg_to_rad(view[4])
	for i in 2000:
		await process_frame
		if i > 60 and world.open_land.stream.Settled(): break
	RenderingServer.render_loop_enabled = true
	for i in 12: await process_frame
	root.get_texture().get_image().save_webp(out.path_join("title.webp"), true, QUALITY)
	print("DONE title")
	quit()

func _emblem(tokens, size: Vector2i, words: bool, path: String) -> void:
	var view := SubViewport.new()
	view.size = size
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_2d = Viewport.MSAA_4X
	root.add_child(view)
	var center := CenterContainer.new()
	center.theme = MenuTheme.build(tokens)
	view.add_child(center)
	center.size = size
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	center.add_child(column)
	var sign := Emblem.new(tokens, minf(size.x, size.y) * (0.5 if words else 1.0))
	sign.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(sign)
	if words:
		for line in [["game_short", "BrandLabel"], ["game_long", "BrandLineLabel"]]:
			var label := Label.new()
			label.text = Text.t(line[0])
			label.theme_type_variation = line[1]
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			column.add_child(label)
	for i in 4: await process_frame
	view.get_texture().get_image().save_png(path)
	view.queue_free()
