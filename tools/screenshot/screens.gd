extends SceneTree
## The game screen (game/screens/) and the display in play in third person, through the real shell. SHOT_ONLY picks shots by name.
##   SHOT_DRIVER=screens SHOT_RENDERER=forward_plus tools/screenshot/run.sh OUT
## SHOT_UI scales the interface (1.0 is normal), SHOT_SIZE is the window (1280x720), SHOT_LAND=closed takes the small scenery, which starts sooner.
const ShellScene = preload("res://shell/shell.tscn")
const Shell = preload("res://shell/shell.gd")
var shell: Shell
var only: PackedStringArray

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	only = OS.get_environment("SHOT_ONLY").split(",", false)
	_draw(false)
	shell = ShellScene.instantiate()
	root.add_child(shell)
	await process_frame
	if OS.get_environment("SHOT_UI") != "": shell.keeper.set_ui_scale(float(OS.get_environment("SHOT_UI")))
	if OS.get_environment("SHOT_LAND") != "": shell.book.set_value("land", OS.get_environment("SHOT_LAND"))
	shell.start(false)
	while shell.state != Shell.State.PLAYING: await process_frame
	# the shell has fitted a first window to the screen
	var size := OS.get_environment("SHOT_SIZE").split_floats("x") if OS.get_environment("SHOT_SIZE") != "" else PackedFloat64Array([1280, 720])
	root.size = Vector2i(int(size[0]), int(size[1]))
	if not shell.world.view.third_person(): shell.world.view.toggle()
	for i in 60: await physics_frame
	await _shot("play", 0.5)
	var world := shell.world
	for deed in [["push", "wood"], ["heat", "stone"]]: world.learning.did(deed[0], deed[1])
	await _shot("found", 1.0)
	world.hud.forget_news()
	world.learning.did("place", "roots")
	await _shot("place", 1.6)
	await _wait(3.2)
	await _shot("level", 0.2)
	world.hud.forget_news()
	for section in ["character", "spells"]:
		shell.open_screen(section)
		await _shot(section, 0.7)
		if section == "spells":
			root.find_child("keep-warm", true, false).grab_focus()
			await _shot("example", 0.4)
		shell.resume()
		await process_frame
	await _bag()
	print("DONE screens")
	shell.queue_free()  # as the game itself does it: the world ends first, then the engine
	RenderingServer.render_loop_enabled = true
	for i in 5: await process_frame
	quit()

## The bag with what a first walk brings home, at some of its things; "bag_few" as it is at the start.
func _bag() -> void:
	shell.open_screen("bag")
	await _shot("bag_few", 0.5)
	shell.resume()
	var bag = shell.world.model.belongings
	for id: String in bag.things():
		if bag.count("stone") + bag.count("slate") + bag.count("branch") + bag.count("herb") + bag.count("clay") + bag.count("splinter") < 24:
			bag.pick_up(id)
			shell.world.handling.loose.refresh(id)
	for i in 3: bag.dig()
	bag.draw_splinter()
	for kind in ["stone", "herb", "splinter"]: bag.learn(kind)
	bag.hold("lantern")
	shell.world._update_hud()
	for kind: String in ["stone", "branch", "herb", "clay", "splinter", "lantern", "spade"]:
		if not only.is_empty() and not "bag_" + kind in only: continue
		shell.open_screen("bag")
		await process_frame
		var page = shell.pages.back().page()
		page._choose(bag.place_of(kind))
		page._cell_of(page.chosen).grab_focus()
		await _shot("bag_" + kind, 0.5)
		shell.resume()
		await process_frame

## Drawing costs far more than playing here, so it only happens for the pictures.
func _draw(on: bool) -> void:
	RenderingServer.render_loop_enabled = on
	root.disable_3d = not on

## Lets the scene run for some seconds without drawing, then draws a few frames and keeps the last.
func _shot(name: String, seconds: float) -> void:
	if not only.is_empty() and not name in only: return
	await _wait(seconds)
	_draw(true)
	for i in 6: await process_frame
	root.get_texture().get_image().save_png(OS.get_environment("SHOT_OUT").path_join(name + ".png"))
	_draw(false)
	print("SHOT ", name)

## Seconds of the scene's own time (run.sh fixes the frame rate).
func _wait(seconds: float) -> void:
	for i in int(seconds * 60.0): await process_frame
