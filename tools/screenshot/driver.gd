extends SceneTree
## Screenshot driver (see README.md). Renders a fixed list of lab states to PNG files.
##
## Run through tools/screenshot/run.sh, which sets the environment and a display. Every state is reached through the
## game's own public paths: InputEvents sent through the viewport (look, cast, recipe and tool keys by action name),
## the workbench's own controls (their signals, exactly as test_spell_workbench.gd drives them) and the lab's methods.
## Nothing here writes model, terrain or body state directly.
##
## Environment: SHOT_OUT (output directory, required), SHOT_ONLY (comma separated state names, default all),
## SHOT_SIZE ("1920x1080", default 1280x720), SHOT_PAGES (1 = also the shell's other pages),
## SHOT_RENDERER ("compatibility" or "forward_plus": quit with 3 when another renderer is running; unset = no check),
## SHOT_LOOKS (comma separated look names, default every registered look). Each look is rendered in a fresh world into
## OUT/<look>/<state>.png and, when there are two or more, side by side into OUT/side_by_side/<state>.png.
const World = preload("res://scenes/world.tscn")
const ShellScene = preload("res://shell/shell.tscn")
const Controls = preload("res://scripts/controls.gd")
const ViewSettings = preload("res://view/view_settings.gd")
const LookRegistry = preload("res://look/look_registry.gd")
const NAMES := ["lab_idle", "lab_aimed", "lab_heat", "lab_inspect", "lab_push", "lab_refused", "lab_carve", "lab_help", "lab_debug", "wb_empty", "wb_keepwarm", "wb_wires", "wb_dropdown", "wb_cast_trace", "wb_refused", "title", "loading", "pause", "settings"]
## States of the game around the world (shell/); they need a start of their own.
const SHELL_NAMES := ["title", "loading", "pause", "settings"]
var size := Vector2i(1280, 720)
var lab: Node
var out_dir := ""
var only: PackedStringArray = []
var made: Array = []
var current_look := ""
var images := {}
var info := {}
## Godot's name for each renderer the tool can ask for.
const METHODS := {"compatibility": "gl_compatibility", "forward_plus": "forward_plus"}

func _initialize() -> void:
	out_dir = OS.get_environment("SHOT_OUT")
	if out_dir == "":
		push_error("SHOT_OUT is not set")
		quit(2)
		return
	if not _renderer_as_asked():
		quit(3)
		return
	DirAccess.make_dir_recursive_absolute(out_dir)
	var want := OS.get_environment("SHOT_ONLY")
	if want != "": only = want.split(",")
	var asked := OS.get_environment("SHOT_SIZE").split("x")
	if asked.size() == 2: size = Vector2i(int(asked[0]), int(asked[1]))
	call_deferred("_run")

## Godot falls back to OpenGL without failing when Vulkan is missing; a picture from the wrong renderer is worse than none.
func _renderer_as_asked() -> bool:
	var asked := OS.get_environment("SHOT_RENDERER")
	if asked == "": return true
	var running := RenderingServer.get_current_rendering_method()
	print("RENDERER ", running, " on ", RenderingServer.get_video_adapter_name())
	if METHODS.get(asked, "") == running: return true
	push_error("asked for %s but %s is running" % [asked, running])
	return false

func _frames(n: int) -> void:
	for i in n: await process_frame

## Seconds of game time, as physics frames.
func _wait(seconds: float) -> void:
	await _frames(int(seconds * 60.0) + 2)

## Nothing is drawn between pictures: on a software renderer that is most of the time. Godot still draws a frame whenever something new was
## uploaded (land, effects), whatever the render loop says, so the 3D picture is left out of those.
func _draw(on: bool) -> void:
	RenderingServer.render_loop_enabled = on
	root.disable_3d = not on

func _wanted(name: String) -> bool:
	return only.is_empty() or name in only

func _snap(name: String, settle: int = 6) -> void:
	if not _wanted(name):
		await _frames(settle)
		return
	# The last frames before a picture are drawn, so that effects that build up over frames (anti-aliasing, fog) have something to build on.
	_draw(true)
	await _frames(maxi(settle, 2))
	_draw(false)
	var image: Image = root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(out_dir.path_join(current_look))
	var path := out_dir.path_join(current_look).path_join(name + ".png")
	image.convert(Image.FORMAT_RGBA8)  # what the side-by-side pictures are put together from
	if image.save_png(path) == OK:
		made.append(name)
		images[[current_look, name]] = image
		print("SHOT ", current_look, " ", name, " ", image.get_width(), "x", image.get_height())
	else:
		push_error("could not write " + path)

func _press(action: String) -> void:
	root.push_input(Controls.action_event(action))
	await _frames(2)

func _click(settle: float = 0.1, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = true
	root.push_input(e)
	await _wait(settle)

## Looks with mouse motion, the lab's own path: yaw and pitch are what the lab would apply for that motion.
func _look_at_point(point: Vector3) -> void:
	var eye: Vector3 = lab.camera.global_position
	var delta := point - eye
	var yaw := atan2(-delta.x, -delta.z)
	var pitch := atan2(delta.y, Vector2(delta.x, delta.z).length())
	var current_yaw: float = lab.player.rotation.y
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(-(yaw - current_yaw), -(pitch - lab.camera.rotation.x)) / lab.mouse_turn
	motion.screen_relative = motion.relative
	root.push_input(motion, true)  # in layout units, whatever the window size
	await _frames(3)
	if absf(lab.player.rotation.y - yaw) > 0.05 or absf(lab.camera.rotation.x - pitch) > 0.05:
		push_warning("look did not take effect (mouse not captured?): yaw %f/%f pitch %f/%f" % [lab.player.rotation.y, yaw, lab.camera.rotation.x, pitch])

func _find(node_name: String) -> Node:
	return lab.workbench.find_child(node_name, true, false)

func _press_button(node_name: String) -> void:
	var b = _find(node_name)
	if b == null:
		push_error("no control " + node_name)
		return
	b.pressed.emit()
	await _frames(3)

func _pick_example(example_name: String) -> void:
	var option: OptionButton = _find("example_option")
	for i in option.item_count:
		if option.get_item_metadata(i) == example_name:
			option.select(i)
			option.item_selected.emit(i)
	await _press_button("example_load")

func _run() -> void:
	ViewSettings.starts_in_third = false  # these pictures look out of the eyes; view.gd shows third person
	_draw(false)
	var looks: Array = LookRegistry.names()
	if OS.get_environment("SHOT_LOOKS") != "": looks = Array(OS.get_environment("SHOT_LOOKS").split(","))
	for look_name in looks:
		current_look = look_name
		LookRegistry.forced = look_name
		root.size = size
		if SHELL_NAMES.any(_wanted): await _shell_states()
		if not only.is_empty() and Array(only).all(func(name: String) -> bool: return name in SHELL_NAMES): continue
		lab = World.instantiate()
		root.add_child(lab)
		await _frames(2)
		await _states()
		# draw-call and triangle numbers of the last frame, for the report
		info[look_name] = {"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), "primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)}
		print("RENDERINFO ", look_name, " ", info[look_name])
		lab.queue_free()
		await _frames(5)
	if looks.size() >= 2:
		DirAccess.make_dir_recursive_absolute(out_dir.path_join("side_by_side"))
		for state in NAMES:
			var parts: Array = []
			for look_name in looks:
				if images.has([look_name, state]): parts.append(images[[look_name, state]])
			if parts.size() != looks.size(): continue
			var both := Image.create(size.x * parts.size(), size.y, false, Image.FORMAT_RGBA8)
			for i in parts.size(): both.blit_rect(parts[i], Rect2i(Vector2i.ZERO, size), Vector2i(i * size.x, 0))
			both.save_png(out_dir.path_join("side_by_side").path_join(state + ".png"))
	print("DONE ", made.size(), " screenshots")
	quit(0)

## Title, loading, game menu and settings, reached as a player does. SHOT_PAGES also takes the pages nobody has to compare every time.
func _shell_states() -> void:
	var shell := ShellScene.instantiate()
	root.add_child(shell)
	root.size = size # the shell has fitted a first window to the screen
	await _frames(3)
	await _snap("title")
	shell._new_world()
	var seen := false
	while shell.state == shell.State.LOADING:
		if shell.loading.bar.value > 0.4 and not seen:
			seen = true
			await _snap("loading", 2)
		await process_frame
	await _wait(1.0)
	shell.open_pause()
	await _snap("pause")
	shell._open_settings()
	await _snap("settings")
	if OS.get_environment("SHOT_PAGES") != "":
		only.append_array(["settings_view", "settings_sound", "settings_comfort", "controls", "credits", "question", "play_help", "play_workbench"])
		for page in ["view", "sound", "comfort"]:
			shell.pages.back().show_page(page)
			await _snap("settings_" + page)
		shell.pages.back().back()
		shell._open_controls()
		await _snap("controls")
		shell.pages.back().back()
		shell._push(shell.CreditsPage.new(shell._tokens))
		await _snap("credits")
		shell.pages.back().back()
		shell.world.unsaved = true
		shell.leave(shell._quit)
		await _snap("question")
		# in the shell the interface makes room for these two in a small window
		shell.pages.back().back()
		shell.resume()
		await _press(Controls.HELP)
		await _snap("play_help")
		await _press(Controls.HELP)
		await _press(Controls.WORKBENCH_OPEN)
		await _snap("play_workbench")
	shell.queue_free()
	await _frames(5)

func _states() -> void:
	root.size = size
	await _frames(30)
	# The lab asks for a captured mouse unless headless; under a virtual display this may or may not hold.
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _snap("lab_idle")
	var amber: Vector3 = lab.objects.amber.global_position
	var slate: Vector3 = lab.objects.slate.global_position
	await _look_at_point(amber)
	await _snap("lab_aimed")
	# heat on amber, then let several beats of wall time pass
	await _press(Controls.RECIPE_HEAT)
	for i in 4:
		await _click()
		await _wait(0.2)
	await _wait(3.0)
	await _snap("lab_heat")
	await _click(0.6, MOUSE_BUTTON_RIGHT)
	await _snap("lab_inspect")
	await _click(0.4, MOUSE_BUTTON_RIGHT)
	await _press(Controls.RECIPE_PUSH)
	await _look_at_point(lab.objects.slate.global_position)
	await _click()
	await _wait(0.12)
	await _snap("lab_push")
	await _wait(3.0)
	# step back until the stone is out of reach: the same cast is refused
	Input.action_press(Controls.MOVE_BACK)
	for i in 200:
		await _look_at_point(lab.objects.slate.global_position)
		if not lab.last_contact: break
	Input.action_release(Controls.MOVE_BACK)
	await _wait(0.4)
	await _look_at_point(lab.objects.slate.global_position)
	await _click(0.0)
	await _snap("lab_refused", 0)
	# terrain: tool 4 against the first exposed terrain face in front of the player
	await _press(Controls.RESET)
	await _press(Controls.TOOL_CUT)
	# walk forward off the lab floor (held action, as a key would) and dig the ground ahead
	Input.action_press(Controls.MOVE_FORWARD)
	for i in 400:
		await process_frame
		if lab.player.global_position.z <= -3.0: break
	Input.action_release(Controls.MOVE_FORWARD)
	await _wait(0.3)
	var ahead: Vector3 = lab.player.global_position + Vector3(0, 0, -1.8)
	await _look_at_point(Vector3(ahead.x, 0.0, ahead.z))
	await _click()
	await _wait(0.5)
	await _snap("lab_carve")
	await _press(Controls.HELP)
	await _snap("lab_help")
	await _press(Controls.HELP)
	await _press(Controls.DEBUG)
	await _snap("lab_debug")
	await _press(Controls.DEBUG)
	await _press(Controls.RESET)
	await _look_at_point(lab.objects.amber.global_position)
	# the workbench
	await _press(Controls.WORKBENCH_OPEN)
	await _wait(0.3)
	await _snap("wb_empty")
	await _pick_example("keep-warm")
	await _snap("wb_keepwarm")
	# keyboard focus on a step deep in the graph: the board follows and lifts its connections
	_find("input_wlat_in").grab_focus()
	await _snap("wb_wires")
	_find("input_wlat_in").show_popup()
	await _snap("wb_dropdown")
	_find("input_wlat_in").get_popup().hide()
	await _press_button("cast")
	for i in 3:
		await _press_button("step")
	await _snap("wb_cast_trace")
	# a refusal with its reason: back to a fresh lab, a graph with a heat node whose inputs are not wired
	await _press_button("close")
	await _press(Controls.RESET)
	await _press(Controls.WORKBENCH_OPEN)
	await _press_button("new")
	await _press_button("palette_heat_1")
	await _press_button("cast")
	await _snap("wb_refused")
