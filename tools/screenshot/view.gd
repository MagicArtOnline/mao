extends SceneTree
## Pictures of the character and the third-person view (see README.md); run it through run.sh with SHOT_DRIVER=view.
## Three kinds of name in SHOT_ONLY (comma separated; default all of STATES):
##   <state>            what the player sees, in third person
##   <pose>@<angle>     the character alone from another camera: front, side, back, or degrees; e.g. run@side
##   <pose>@strip       a row of moments of that pose from the side, one picture each
## SHOT_TIME=morning or dusk; SHOT_LOOKS as for driver.gd (one look).
const World = preload("res://scenes/world.tscn")
const Controls = preload("res://scripts/controls.gd")
const LookRegistry = preload("res://look/look_registry.gd")
const STATES := ["stand", "walk", "run", "jump", "fly", "hover", "heat", "push", "read", "wall", "hut", "tunnel", "up", "down", "blocked", "first", "left", "slope", "fall", "land", "dig", "press", "sit", "strafe", "stairs", "kerb", "turn", "help"]
const ANGLES := {"back": 180.0, "side": -90.0, "front": 0.0, "quarter": 35.0}
const STRIP := 8
var lab: Node
var out := ""
var size := Vector2i(1280, 720)
var watch: Camera3D

func _initialize() -> void:
	out = OS.get_environment("SHOT_OUT")
	print("RENDERER ", RenderingServer.get_current_rendering_method(), " on ", RenderingServer.get_video_adapter_name())
	var asked := OS.get_environment("SHOT_SIZE").split("x")
	if asked.size() == 2: size = Vector2i(int(asked[0]), int(asked[1]))
	call_deferred("_run")

func _run() -> void:
	RenderingServer.render_loop_enabled = false
	root.size = size
	LookRegistry.forced = OS.get_environment("SHOT_LOOKS")
	lab = World.instantiate()
	root.add_child(lab)
	watch = Camera3D.new()
	watch.fov = 27.0
	root.add_child(watch)
	await _wait(0.4)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if OS.get_environment("SHOT_TIME") != "": lab.look.set_time_of_day(OS.get_environment("SHOT_TIME"))
	_press(Controls.TOGGLE_VIEW)
	await _wait(0.8)
	var names: Array = STATES if OS.get_environment("SHOT_ONLY") == "" else Array(OS.get_environment("SHOT_ONLY").split(","))
	for name: String in names:
		await _home()
		if name.contains("@"): await _pose(name.get_slice("@", 0), name.get_slice("@", 1))
		else:
			await _state(name)
			await _save(name)
		for action in [Controls.MOVE_FORWARD, Controls.MOVE_BACK, Controls.MOVE_LEFT, Controls.MOVE_RIGHT, Controls.RUN, Controls.JUMP]: Input.action_release(action)
	quit(0)

func _wait(seconds: float) -> void:
	for i in int(seconds * 60.0): await physics_frame

func _press(action: String) -> void:
	root.push_input(Controls.action_event(action))

func _click(button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	root.push_input(event)

func _home() -> void:
	_press(Controls.RESET)
	if lab.view.third_person() == false: _press(Controls.TOGGLE_VIEW)
	await _wait(0.9)
	lab.hud.toasts.hide()

func _place(at: Vector3, yaw: float, pitch: float = 0.0) -> void:
	lab.player.position = at
	lab.player.rotation.y = deg_to_rad(yaw)
	lab.camera.rotation.x = deg_to_rad(pitch)

func _look_at(point: Vector3) -> void:
	for i in 12:
		var way: Vector3 = point - lab.camera.global_position
		lab.player.rotation.y = atan2(-way.x, -way.z)
		lab.camera.rotation.x = atan2(way.y, Vector2(way.x, way.z).length())
		await physics_frame

func _hold(actions: Array, seconds: float) -> void:
	for action in actions: Input.action_press(action)
	await _wait(seconds)

func _state(name: String) -> void:
	match name:
		"walk": await _hold([Controls.MOVE_FORWARD], 0.8)
		"run":
			_place(Vector3(0, 0.95, 5), 200)
			await _hold([Controls.MOVE_FORWARD, Controls.RUN], 0.9)
		"jump": await _hold([Controls.JUMP], 0.35)
		"hover", "fly":
			_place(Vector3(0, 6, 1), 150, -8)
			_press(Controls.TOGGLE_FLY)
			await _hold([Controls.MOVE_FORWARD, Controls.RUN] if name == "fly" else [], 1.2)
		"heat", "push", "read":
			await _look_at(lab.objects.amber.global_position)
			_press(Controls.RECIPE_PUSH if name == "push" else Controls.RECIPE_HEAT)
			_click(MOUSE_BUTTON_RIGHT if name == "read" else MOUSE_BUTTON_LEFT)
			await _wait(0.16 if name != "read" else 0.9)
		"wall", "hut":
			var hut: Node3D = lab.objects.wall
			_place(hut.global_transform * Vector3(0.6, 0.0, 2.35) + Vector3.UP * 0.3, rad_to_deg(hut.rotation.y) + (0.0 if name == "hut" else 180.0))
			await _wait(0.8)
		"sit":
			lab.avatar.sit(true)
			await _wait(1.2)
		"land": await _hold([Controls.JUMP], 0.05); Input.action_release(Controls.JUMP); await _wait(1.02)
		"fall":
			_place(Vector3(0, 9, 1), 0)
			await _wait(0.8)
		"dig", "press":
			_press(Controls.TOOL_CUT)
			lab.avatar.act("cut" if name == "dig" else "fill")
			await _wait(0.25)
		"strafe": await _hold([Controls.MOVE_RIGHT], 0.7)
		"stairs", "kerb":
			_stairs(8 if name == "stairs" else 1, 0.18 if name == "stairs" else 0.25)
			_place(Vector3(0, 0.95, 4), 0)
			await _wait(0.4)
			await _hold([Controls.MOVE_FORWARD] if name == "stairs" else [Controls.MOVE_FORWARD, Controls.RUN], 0.55 if name == "stairs" else 0.3)
		"turn":
			_place(Vector3(0, 0.95, 5), 200)
			await _hold([Controls.MOVE_FORWARD, Controls.RUN], 0.8)
			Input.action_release(Controls.MOVE_FORWARD)
			Input.action_press(Controls.MOVE_BACK)
		"tunnel": await _tunnel()
		"up": _place(lab.player.position, 0, 55); await _wait(0.8)
		"down": _place(lab.player.position, 0, -65); await _wait(0.8)
		"left":
			_press(Controls.SWAP_SHOULDER)
			await _wait(0.6)
		"slope":
			_place(Vector3(-14, 6, 12), 40)
			await _wait(1.6)
		"first":
			_press(Controls.TOGGLE_VIEW)
			await _wait(0.6)
		"help": _press(Controls.HELP); await _wait(0.2)
		"blocked": await _blocked()

## Stairs in his way, or a single kerb.
func _stairs(count: int, high: float) -> void:
	for i in count: lab._box(Vector3(2.4, high * (i + 1), 0.4 if i < count - 1 else 3.0), Vector3(0, high * (i + 1) / 2.0, 1.8 - 0.4 * i - (0.0 if i < count - 1 else 1.3)), Color("8a8f86"))

## A way two cells high dug into the site, and the character in it.
func _tunnel() -> void:
	lab.terrain.edit_box(Vector3i(8, 2, 5), Vector3i(8, 3, 15), false)
	await _wait(0.5)
	_place(Vector3(0.5, 0.95, -10.0), 0)
	await _wait(1.0)

## A pillar of earth with a stone behind it: the camera sees the stone past the pillar, the character cannot reach it.
func _blocked() -> void:
	lab.terrain.edit_box(Vector3i(9, 2, 14), Vector3i(9, 4, 14), true)
	lab.objects.amber.position = Vector3(2.05, 0.7, -4.5)
	await _wait(0.8)
	for i in 14:
		_place(Vector3(1.75 - i * 0.05, 0.95, -2.7), 0)
		await _wait(0.4)
		await _look_at(lab.objects.amber.global_position + Vector3(0.05, 0.25, 0.0))
		await _wait(0.4)
		if lab.view.aimed.blocked and lab.view.aimed.id == "amber": return
	push_warning("no such place found")

func _pose(name: String, angle: String) -> void:
	await _state(name)
	lab.hud.hide()
	if angle != "strip":
		await _from(ANGLES.get(angle, float(angle)))
		await _save(name + "_" + angle, true)
	else:
		for i in STRIP:
			await _from(-90.0)
			await _save("%s_%d" % [name, i], true)
			await _wait(0.05)
	lab.hud.show()

func _from(degrees: float) -> void:
	var middle: Vector3 = lab.avatar.global_position + Vector3.UP * 0.92
	var way: Vector3 = lab.avatar.global_basis * Vector3.BACK.rotated(Vector3.UP, deg_to_rad(degrees))
	watch.look_at_from_position(middle + way * 4.6 + Vector3.UP * 0.25, middle)

func _save(name: String, watched: bool = false) -> void:
	lab.avatar.body.set_seen(1.0) if watched else null
	if watched: watch.make_current()
	RenderingServer.render_loop_enabled = true
	for i in 2: await process_frame
	RenderingServer.render_loop_enabled = false
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("SHOT ", name, " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	lab.camera.make_current()
