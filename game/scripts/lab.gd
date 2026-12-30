extends Node3D
## Experimental Godot adapter. The model owns mana and temperature.
const Model = preload("res://adapters/magic_model.gd")
const Workbench = preload("res://scripts/spell_workbench.gd")
const Controls = preload("res://scripts/controls.gd")
const Text = preload("res://scripts/workbench_text.gd")
const Mover = preload("res://scripts/mover.gd")
const LabObjects = preload("res://scripts/lab_objects.gd")
const EventLog = preload("res://scripts/event_log.gd")
const SpellEvents = preload("res://scripts/spell_events.gd")
const FxSettings = preload("res://look/fx/fx_settings.gd")
const LookRegistry = preload("res://look/look_registry.gd")
const NearAim = preload("res://scripts/near_aim.gd")
const FocusRules = preload("res://scripts/focus_rules.gd")
const Gaze = preload("res://scripts/gaze.gd")
const Inspect = preload("res://scripts/inspect.gd")
const Cultivation = preload("res://scripts/cultivation.gd")
const StrongPlaces = preload("res://look/strong_places.gd")
const Hud = preload("res://ui/hud.gd")
const Learning = preload("res://scripts/learning.gd")
const Reticle = preload("res://ui/reticle.gd")
const Pages = preload("res://screens/pages.gd")
const Handling = preload("res://items/handling.gd")
const WheelHold = preload("res://items/wheel_hold.gd")
const View = preload("res://view/view.gd")
const Avatar = preload("res://body/avatar.gd")
const LabSound = preload("res://sound/lab_sound.gd")
const SAVE_FILE := "user://magic-sandbox-v1.save"
## Lab save versions. 1: model (magic snapshot version 1), bodies, player, pitch, recoil, recipe. 2: adds "workbench"
## (the run record) and lets "model" be a magic snapshot with running graph instances (version 2 or 3). Version 1 is
## read and migrated (no running spell). 3: "bodies" may hold every movable body of scripts/lab_objects.gd (1 and 2 hold exactly
## OLD_BODIES) and "model" a magic snapshot of version 5. A body a save does not name is at its starting place. Anything newer is
## refused by name. 4: adds "belongings" (the core's own record of the bag, the hand and what lies about) and "places" (where the loose
## things lie); an older save opens with the bag and the things of an untouched lab. Saves are always written as 4; the magic snapshot
## inside has its own version, 6 once mana was absorbed.
const LAB_SAVE_VERSION := 4
const OLD_BODIES := ["amber", "slate"]
const MAX_SAVE_BYTES := 200000
## A saved place further out than this is damage, not travel.
const MAX_DISTANCE := 4096.0
const BODY_MASS := 70.0
## Radians the view turns for one pixel of the mouse, at sensitivity 1.
const MOUSE_TURN := 0.0025
## Where the caster's mana leaves in first person, in camera space: a hand held low and to the right, clear of the middle of the view.
const HAND := Vector3(0.34, -0.4, -0.6)
## Esc was pressed and nothing was open that it could close. Without a listener (the scene started alone) the mouse is released instead.
signal menu_wanted
## The player wants a section of the game screen (screens/pages.gd).
signal screen_wanted(section: String)
## Set before the node enters the tree to build the world in steps (shell/world_loader.gd): _ready then only prepares, the caller runs
## build_steps() one after the other and ends with begin().
var staged := false
## The player did something a save would keep, and it is not saved. Whoever adds state to the save sets it when that state changes.
var unsaved := false
## Radians per pixel of the mouse, sideways and up; a negative second number turns up into down.
var mouse_turn := Vector2.ONE * MOUSE_TURN
var model: RefCounted
var workbench: Control
## Why the last load was refused: a stable code from scripts/workbench_text.gd ("" when it was not), plus an optional
## detail (a place or a nested code) that is shown after it.
var last_load_error := ""
var last_load_detail := ""
var player: CharacterBody3D
var camera: Camera3D
## First and third person: where the camera is and what is aimed at (view/view.gd).
var view: View
## The player's character as it is seen (body/avatar.gd).
var avatar: Avatar
var mover := Mover.new()
var objects: Dictionary = {}
## Everything a spell can act on, by id: objects, and the loose and rooted things (items/loose_things.gd), which come and go.
var bodies: Dictionary = {}
var materials: Dictionary = {}
var recipe: Array = ["heat"]
var recoil := Vector3.ZERO
## What the player sees over the world (ui/hud.gd). Null until it is built.
var hud: Hud
## The active look (look/look_registry.gd): everything the player sees comes through it.
var look
## Draws committed spell results and pending waits (look/fx/spell_fx.gd). It only ever hears about what has happened.
var fx: Node3D
## The closer look at one object (scripts/inspect.gd).
var inspect: Inspect
## Mana coming in from the world, and sitting down for more of it (scripts/cultivation.gd).
var cultivation: Cultivation
var strong_places: StrongPlaces
## Taking, putting down, throwing, and the tool in the hand (items/handling.gd).
var handling: Handling
## The hold-to-choose wheel of tools (items/wheel_hold.gd).
var tool_wheel: WheelHold
## What all of it sounds like (sound/lab_sound.gd).
var sound: LabSound
## What the character learns from what it does (scripts/learning.gd).
var learning: Learning
## The one thing really looked at, which alone gets a name (scripts/gaze.gd).
var gaze := Gaze.new()
var cast_requested := false
var read_requested := false
var last_target: String = ""
var last_contact := false
## Where every body starts, by id: found once, when the first physics frame can tell where the ground is (_place_bodies).
var spawns: Dictionary = {}
## What the hanging bodies are tied up with (hang_up).
var _joints: Array[PinJoint3D] = []
## Below this a body has left the world and goes back to where it started.
const LOST_BELOW := -8.0

func _new_model() -> RefCounted:
	return Model.new()

func _ready() -> void:
	Controls.install()
	look = LookRegistry.create()
	model = _new_model()
	if staged:
		set_physics_process(false)
		set_process_input(false)
		return
	for step in build_steps(): step[1].call()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

## What the world is built from, in order: [[text key of what is being made, what makes it], ...].
func build_steps() -> Array:
	return _room_steps() + [["load_player", _build_player], ["load_effects", _build_fx], ["load_effects", _build_strong_places],
		["load_screen", _build_hud], ["load_screen", _build_workbench], ["load_screen", _build_cultivation], ["load_things", _build_handling], ["load_effects", _build_sound]]

func _room_steps() -> Array:
	return [["load_land", _build_room]]

## The end of a staged build: time starts to run. The loose things stood unplaced until now, so they are set down again, at rest.
func begin() -> void:
	_place_bodies()
	for id in LabObjects.movable(): _put(id, spawns[id])
	set_physics_process(true)

func _build_fx() -> void:
	fx = look.build_fx()
	fx.bodies = bodies
	fx.limiter.reduce = FxSettings.reduce_flashes()
	fx.feel.camera = camera
	add_child(fx)

func _build_strong_places() -> void:
	strong_places = StrongPlaces.new(look, fx)
	add_child(strong_places)

func _build_cultivation() -> void:
	cultivation = Cultivation.new(self)
	learning = Learning.new(self)
	learning.show_level()

func _build_handling() -> void:
	handling = Handling.new(self)
	add_child(handling)
	tool_wheel = WheelHold.new(self)
	add_child(tool_wheel)

func _build_sound() -> void:
	sound = LabSound.new(self)
	add_child(sound)

func _build_room() -> void:
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#132333")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#a3bcd3")
	env.ambient_light_energy = 0.8
	environment.environment = env
	add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-57, -27, 0)
	light.light_color = Color("#ffe6c4")
	light.light_energy = 1.35
	light.shadow_enabled = true
	add_child(light)
	_box(Vector3(14, 0.4, 16), Vector3(0, -0.2, -2), Color("#334d57"))
	_box(Vector3(14, 3.5, 0.3), Vector3(0, 1.75, -10), Color("#415965"))
	_box(Vector3(0.3, 3.5, 16), Vector3(-7, 1.75, -2), Color("#415965"))
	_box(Vector3(0.3, 3.5, 16), Vector3(7, 1.75, -2), Color("#415965"))
	_box(Vector3(14, 3.5, 0.3), Vector3(0, 1.75, 6), Color("#415965"))
	# Floor markings and luminous-looking wall panel establish scale without assets.
	for x in range(-6, 7, 2):
		_decor_box(Vector3(0.025, 0.006, 14), Vector3(x, 0.004, -2), Color("#59737c"))
	for z in range(-8, 5, 2):
		_decor_box(Vector3(12, 0.006, 0.025), Vector3(0, 0.004, z), Color("#59737c"))
	_decor_box(Vector3(5.4, 1.45, 0.05), Vector3(0, 2.2, -9.81), Color("#1a333e"))
	_label3d(self, "M A O  /  FIELD LAB", Vector3(0, 2.5, -9.77), 0.012)
	_label3d(self, "EXPERIMENT 01  •  HEAT / IMPULSE", Vector3(0, 1.98, -9.77), 0.008)
	_build_targets()

func _box(size: Vector3, at: Vector3, tint: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	add_child(body)
	body.position = at
	_add_shape(body, size)
	_add_mesh(body, size, tint)
	return body

func _decor_box(size: Vector3, at: Vector3, tint: Color) -> void:
	var node := Node3D.new()
	add_child(node)
	node.position = at
	_add_mesh(node, size, tint)

func _add_shape(body: CollisionObject3D, size: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)

func _add_mesh(body: Node3D, size: Vector3, tint: Color) -> StandardMaterial3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 0.82
	mesh.material_override = material
	body.add_child(mesh)
	return material

func _label3d(parent: Node3D, string: String, at: Vector3, pixel_size: float) -> Label3D:
	var label := Label3D.new()
	label.text = string
	label.position = at
	label.pixel_size = pixel_size
	label.font_size = 48
	label.outline_size = 7
	label.modulate = Color("#e7f4e9")
	parent.add_child(label)
	return label

## Every body of the table (scripts/lab_objects.gd), at its place over flat ground until _place_bodies finds the real one.
func _build_targets() -> void:
	var flat := {}
	for id in LabObjects.ids():
		var body: PhysicsBody3D = LabObjects.body(id)
		flat[id] = LabObjects.spawn(id, func(_at: Vector3) -> float: return 0.0, flat)
		body.transform = flat[id]
		add_child(body)
		materials[id] = look.build_prop(body, id, LabObjects.of(id).size)
		objects[id] = body
		bodies[id] = body

## Sets every body on whatever ground is under its place and ties up the hanging ones. Once, before the first physics step.
func _place_bodies() -> void:
	if not spawns.is_empty(): return
	var not_ground: Array[RID] = [player.get_rid()]
	for id in objects: not_ground.append(objects[id].get_rid())
	var ground := func(at: Vector3) -> float: return _ground_height(at + Vector3.UP * 6.0, not_ground, 0.0)
	strong_places.settle(ground)
	for id in objects:
		spawns[id] = LabObjects.spawn(id, ground, spawns)
		objects[id].transform = spawns[id]
	hang_up()
	handling.loose.settle(ground)

## Ties the hanging bodies to their hooks. A joint does not outlive its bodies leaving the physics world, so this is done again whenever
## they come back (open_land.gd).
func hang_up() -> void:
	for joint in _joints: joint.free()
	_joints.clear()
	for id in spawns:
		var hang: Dictionary = LabObjects.of(id).get("hang", {})
		if hang.is_empty(): continue
		var joint := PinJoint3D.new()
		joint.position = spawns[hang.from] * hang.hook
		add_child(joint)
		joint.node_a = joint.get_path_to(objects[hang.from])
		joint.node_b = joint.get_path_to(objects[id])
		_joints.append(joint)

## The height of the ground under a point, or otherwise when there is none within reach.
func _ground_height(from: Vector3, exclude: Array[RID], otherwise: float) -> float:
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 12.0, 0xFFFFFFFF, exclude)
	return get_world_3d().direct_space_state.intersect_ray(query).get("position", Vector3(0, otherwise, 0)).y

func _put(id: String, at: Transform3D, linear := Vector3.ZERO, angular := Vector3.ZERO) -> void:
	var body: RigidBody3D = objects[id]
	body.transform = at
	body.linear_velocity = linear
	body.angular_velocity = angular
	body.sleeping = false

func _build_player() -> void:
	player = CharacterBody3D.new()
	player.name = "Player"
	add_child(player)
	player.position = Vector3(0, 0.95, 1)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.8
	shape.shape = capsule
	player.add_child(shape)
	camera = Camera3D.new()
	camera.position.y = 0.55
	camera.current = true
	player.add_child(camera)
	avatar = Avatar.new(player)
	player.add_child(avatar)
	look.dress_character(avatar.body.give)
	view = View.new(self)
	view.near = NearAim.find
	avatar.body.set_shadow_only(view.amount == 0.0)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new(look.ui_tokens())
	layer.add_child(hud)
	inspect = Inspect.new(self)
	add_child(inspect)
	_update_hud()

func _build_workbench() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	workbench = Workbench.new()
	layer.add_child(workbench)
	workbench.setup(self, null, look.ui_tokens())
	# The overlay is opaque; hiding the HUD as well keeps its text from being drawn over (or under) it.
	workbench.opened.connect(func() -> void: hud.hide())
	workbench.closed.connect(func() -> void: hud.show())

## The pages in front of the world: Tab opens the spell workbench, F1 the controls page. While one is open the lab ignores
## every key and mouse event (the page handles its own), so typing in a field cannot cast, save or reset. Returns true when
## the lab must stop.
func _page_swallows(event: InputEvent) -> bool:
	if workbench != null and workbench.is_open: return true
	var help_open: bool = hud.help.visible
	if workbench != null and Controls.pressed(event, Controls.WORKBENCH_OPEN):
		if help_open: hud.toggle_help()
		hud.end_intro()
		workbench.open()
		get_viewport().set_input_as_handled()
		return true
	if Controls.pressed(event, Controls.HELP) or (help_open and Controls.pressed(event, Controls.RELEASE_CURSOR)):
		hud.toggle_help()
		return true
	return help_open

## Workbench host API: contact is a lab proxy (the character's eye is within reach of the target's centre or of its near side).
func workbench_env(id: String) -> Dictionary:
	var direction: Vector3 = view.direction()
	var contact: bool = bodies.has(id) and (view.eye().distance_to(bodies[id].global_position) <= Model.TOUCH_RANGE + 0.5
		or view.eye().distance_to(_contact_place(id).target) <= Model.TOUCH_RANGE)
	return {"contact": contact, "reaction_valid": direction.length_squared() > 0.01, "direction": direction}

func workbench_apply_row(row: Dictionary, id: String, direction: Vector3) -> void:
	cultivation.stand()
	if row.get("action", "") == "push" and bodies.has(id) and bodies[id] is RigidBody3D and direction.length_squared() > 0.01:
		bodies[id].apply_central_impulse(direction.normalized() * row.impulse)
		_recoil(-direction.normalized() * row.impulse / BODY_MASS)
	_update_hud()

## Workbench host API: one beat of the running spell has been committed; show it. targets says which body each step names.
func workbench_show(trace: Dictionary, id: String, direction: Vector3, targets: Dictionary) -> void:
	unsaved = true
	learning.watch(_show_results(trace, id, direction, targets))

## The one way a spell result reaches the eye: after the commit, as plain events (scripts/spell_events.gd), which it returns. The loading
## screen shows made-up ones too (shell/warm_up.gd), so it is the callers who tell what was really done to `learning`.
func _show_results(trace: Dictionary, id: String, direction: Vector3, targets: Dictionary = {}) -> Array:
	var forward: Vector3 = direction.normalized() if direction.length_squared() > 0.01 else view.direction()
	var seen := {"beat": model.beat(), "target_id": id, "source": _hand(_deed(trace), forward), "anchor": _ground_under_player(), "direction": forward,
		"aim": _aim_point()}
	var events: Array = SpellEvents.from_trace(trace, seen, _contact_place, targets)
	fx.play(events)
	sound.play(events)
	for event in events:
		if event.kind == "push" and event.status == "applied": look.push_burst(self, event.base, event.direction, event.impulse)
	_refresh_waits()
	return events

## What the hands do for a trace: the one word body/avatar.gd knows it by, "" for a mere look. A push needs both hands, whatever else is cast.
func _deed(trace: Dictionary) -> String:
	var actions: Array = trace.get("rows", []).map(func(row: Dictionary) -> String: return str(row.get("action", "")))
	if "push" in actions and "heat" in actions: return "both"
	return "push" if "push" in actions else "heat" if "heat" in actions else ""

## Starts what the character does for a cast and says where its mana leaves: the hand that is seen, or the old low place in first person.
func _hand(deed: String, direction: Vector3) -> Vector3:
	avatar.act(deed)
	if view.amount == 0.0: return camera.global_transform * HAND
	return avatar.hand_at_release(deed, direction) if deed != "" else avatar.hand()

## A push pushes back: on the body that moves and on the one that is seen.
func _recoil(speed: Vector3) -> void:
	recoil += speed
	avatar.shove(speed)

func _show_refused() -> void:
	hud.refuse()
	avatar.act("refused")

## The ground where the caster stands, or the feet in the air when it is far below.
func _ground_under_player() -> Vector3:
	var feet := player.global_position - Vector3(0, 0.95, 0)
	feet.y = maxf(_ground_height(player.global_position, [player.get_rid()], feet.y), feet.y - 2.0)
	return feet

## Where a cast that has no target ends: the first thing in the way within reach, else the air at arm's length.
func _aim_point() -> Vector3:
	var eye: Vector3 = view.eye()
	var end: Vector3 = eye + view.direction() * Model.TOUCH_RANGE
	return _ray(eye, end, [player.get_rid()]).get("position", end)

func _ray(from: Vector3, to: Vector3, leave_out: Array) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude.assign(leave_out)
	return get_world_3d().direct_space_state.intersect_ray(query)

## Where a spell meets a target as seen from the caster: the surface point, its normal and the ground under it; the coarse
## band it has now and what it is made of. Empty for an id that has no body here.
func _contact_place(id: String) -> Dictionary:
	if not bodies.has(id): return {}
	var center: Vector3 = bodies[id].global_position
	var eye: Vector3 = view.eye()
	var place := {"target": center, "normal": (eye - center).normalized(), "base": Vector3(center.x, _ground_height(center, [player.get_rid(), bodies[id].get_rid()], center.y - 0.35), center.z),
		"band": _heat_category(model.target(id).temperature), "material": str(bodies[id].get_meta("material", "stone"))}
	# the aimed point first, else the side of the object that faces the caster
	for toward in [eye + view.direction() * View.LENGTH, center]:
		var hit := _ray(eye, toward, [player.get_rid()])
		if hit.get("collider") == bodies[id]:
			place.target = hit.position
			place.normal = hit.normal
			break
	return place

func _refresh_waits() -> void:
	if fx != null: fx.set_waits(model.waits())

## A load or a reset: whatever was on its way belongs to the old moment. Only state is drawn again, never a burst.
func _restart_fx() -> void:
	if fx == null: return
	fx.clear()
	avatar.start_afresh()
	inspect.drop()
	cultivation.drop()
	learning.show_level()
	gaze.clear()
	sound.drop()
	_refresh_waits()

func _input(event: InputEvent) -> void:
	if _page_swallows(event) or tool_wheel.takes(event): return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# screen_relative: the same hand movement turns the same way at every window size
		player.rotate_y(-event.screen_relative.x * mouse_turn.x)
		camera.rotation.x = clampf(camera.rotation.x - event.screen_relative.y * mouse_turn.y, -1.45, 1.45)
		view.place()
	elif event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and event.button_index == MOUSE_BUTTON_LEFT:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif event.button_index == MOUSE_BUTTON_LEFT:
			cast_requested = true
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			read_requested = true
		elif event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and view.third_person():
			view.move_closer(1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
	elif (event is InputEventKey or event is InputEventAction) and event.is_pressed() and not event.is_echo():
		_on_action(event)

## Every key the lab reads, by action (scripts/controls.gd). Subclasses read their own actions first, then call this.
func _on_action(event: InputEvent) -> void:
	if Controls.pressed(event, Controls.RECIPE_HEAT): recipe = ["heat"]
	elif Controls.pressed(event, Controls.RECIPE_PUSH): recipe = ["push"]
	elif Controls.pressed(event, Controls.RECIPE_BOTH): recipe = ["heat", "push"]
	elif Controls.pressed(event, Controls.SAVE): _save()
	elif Controls.pressed(event, Controls.LOAD): _load()
	elif Controls.pressed(event, Controls.RESET): _reset()
	elif Controls.pressed(event, Controls.TOGGLE_FLY): _toggle_fly()
	elif Controls.pressed(event, Controls.CULTIVATE): cultivation.sit()
	elif Controls.pressed(event, Controls.GATHER): handling.gather()
	elif Controls.pressed(event, Controls.QUICK_1): handling.use_quick(0)
	elif Controls.pressed(event, Controls.QUICK_2): handling.use_quick(1)
	elif Controls.pressed(event, Controls.TOGGLE_VIEW): _toggle_view()
	elif Controls.pressed(event, Controls.SWAP_SHOULDER): view.swap_shoulder()
	elif Controls.pressed(event, Controls.DEBUG): hud.toggle_debug()
	elif Controls.pressed(event, Controls.TIME_OF_DAY): _report(Text.t("time_of_day_" + look.next_time_of_day()))
	elif Controls.pressed(event, Controls.REDUCE_FLASHES): _toggle_reduce_flashes()
	elif Controls.pressed(event, Controls.RELEASE_CURSOR) and not inspect.stop(): _want_menu()
	elif Pages.asked_by(event) != "": screen_wanted.emit(Pages.asked_by(event))
	_update_hud()

## The page of spells puts a recipe into the hand.
func take_recipe(actions: Array) -> void:
	recipe = actions.duplicate()
	_update_hud()

func _want_menu() -> void:
	if menu_wanted.get_connections().is_empty(): Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else: menu_wanted.emit()

func _toggle_fly() -> void:
	mover.set_flying(player, not mover.flying)
	_report(Text.t("fly_on" if mover.flying else "fly_off"))

func _toggle_view() -> void:
	view.toggle()
	_report(Text.t("view_third" if view.third_person() else "view_first"))

## Calmer spell effects, kept for the next start (look/fx/fx_settings.gd).
func _toggle_reduce_flashes() -> void:
	fx.limiter.reduce = not fx.limiter.reduce
	FxSettings.set_reduce_flashes(fx.limiter.reduce)
	_report(Text.t("reduce_flashes_on" if fx.limiter.reduce else "reduce_flashes_off"))

## Where the held keys want to go: x right, y up, z back.
func _wish() -> Vector3:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or hud.help.visible: return Vector3.ZERO
	return Vector3(
		float(Controls.held(Controls.MOVE_RIGHT)) - float(Controls.held(Controls.MOVE_LEFT)),
		float(Controls.held(Controls.JUMP)) - float(Controls.held(Controls.FLY_DOWN)),
		float(Controls.held(Controls.MOVE_BACK)) - float(Controls.held(Controls.MOVE_FORWARD)))

## False while the ground around the player is not there yet: they wait in place.
func _may_move() -> bool: return true

## False for the moment in which the last deed is not to be seen yet: the next one waits for it.
func _may_cast() -> bool: return true

## False while the scene shows another part of the world than the lab.
func _at_lab() -> bool: return true

## The land the player is in: "" at the station, else a region of the generated world.
func land_here() -> String: return ""

func _physics_process(delta: float) -> void:
	_place_bodies()
	if workbench != null: workbench.tick(delta)
	if _may_move():
		var wish := handling.approach.wish(_wish(), delta)
		mover.step(player, camera.global_basis, wish, Controls.held(Controls.RUN) and not handling.approach.on(), recoil, delta)
	recoil = recoil.move_toward(Vector3.ZERO, 8.0 * delta)
	avatar.look_closely = inspect.active()
	avatar.advance(mover.flying, view.direction(), view.amount == 0.0, delta)
	view.advance(delta)
	cultivation.step(delta)
	learning.step(delta)
	_aim()
	gaze.update(delta, _gaze_candidate())
	hud.set_side(view.amount * view.shoulder)
	hud.set_aim(_reticle(), cultivation.prompts(handling.prompt() + _prompts()))
	hud.set_tags(_name_tags())
	if hud.debug.visible: hud.debug.set_rows(_debug_rows())
	if cast_requested and _may_cast():
		cast_requested = false
		handling.approach.drop()
		inspect.stop()
		_apply_cast(last_target, last_contact, view.direction())
	if read_requested:
		read_requested = false
		if not inspect.stop(): _look_closely()
	for id in objects:
		# Coarse category only; the exact internal temperature is not exposed to the player.
		_look_thermal(id, fx.shown_temperature(id, model.target(id).temperature))
		if objects[id].position.y < LOST_BELOW: _put(id, spawns[id])
	sound.step(delta)

## RMB: feel the thing aimed at. A thing in sight but out of reach is looked at too, and its warmth is said to be unknown.
func _look_closely() -> void:
	learning.watch(_show_results({"reads": [{"node": "", "target": last_target, "absent": not last_contact}]}, last_target, view.direction()))
	if last_contact: inspect.start(last_target, _heat_category(model.target(last_target).temperature))
	elif last_target != "": inspect.start(last_target, "", "blocked" if view.aimed.blocked else "OutOfContact")
	else: _report(Text.t("read_out_of_reach", [Text.reason("OutOfContact")]), "refused")

## Shows a stone's heat: the glowing texture variant fades in with the temperature and warm stones steam, hot ones throw
## embers. The band is the lab's own coarse category (_heat_category), the same one RMB reads out; nothing here is a rule.
func _look_thermal(id: String, temperature: int) -> void:
	var band := _heat_category(temperature)
	look.apply_heat(materials[id], objects[id], temperature, band)
	fx.show_band(id, band)

func _aim() -> void:
	var aimed: Dictionary = view.aim()
	last_target = aimed.id
	last_contact = aimed.id != "" and aimed.in_reach
	hud.set_block(aimed.block_point if aimed.blocked and _aims_at_something() else Vector3.INF, camera)

## False while nothing the hand could reach is meant, so that nothing can be in the way either.
func _aims_at_something() -> bool:
	return last_target != ""

func _object_name(id: String) -> String:
	return Handling.title(bodies[id].get_meta("kind")) if handling != null and handling.loose.body(id) != null else LabObjects.title(id)

## How the crosshair answers to what is aimed at.
func _reticle() -> int:
	if last_target.is_empty(): return Reticle.IDLE
	if view.aimed.blocked: return Reticle.BLOCKED
	return Reticle.REACH if last_contact else Reticle.FAR

## The keys that do something right now, for the strip under the crosshair (ui/key_prompts.gd).
func _prompts() -> Array:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: return [{"icon": "mouse_left", "text": Text.t("prompt_look")}]
	if not last_contact or gaze.id != last_target: return []
	var out := [{"icon": "mouse_right", "text": Text.t("prompt_read")}]
	if not recipe.is_empty(): out.push_front({"icon": "mouse_left", "text": Text.t("prompt_cast", [_recipe_name()])})
	return out

func _recipe_name() -> String:
	return " + ".join(PackedStringArray(recipe.map(func(action: String) -> String: return Text.t("action_" + action))))

## What the gaze may settle on now: the thing aimed at, near enough for its size to be told by name.
func _gaze_candidate() -> String:
	return last_target if last_target != "" and view.aimed.distance <= FocusRules.name_range(bodies[last_target].get_meta("size") if bodies[last_target].has_meta("size") else LabObjects.of(last_target).size) else ""

## The one name tag: of the thing that is really looked at (scripts/gaze.gd), over it, or at the aimed place when its top is out of view.
func _name_tags() -> Dictionary:
	if gaze.id == "" or not bodies.has(gaze.id): return {}
	var body: Node3D = bodies[gaze.id]
	var top := body.global_position + (Vector3(0, body.get_meta("size").y * 0.5 + 0.14, 0) if body.has_meta("size") else Vector3(0, 0.5, 0) if body is RigidBody3D else body.global_basis * LabObjects.tag(gaze.id))
	if camera.is_position_behind(top) or not get_viewport().get_visible_rect().has_point(camera.unproject_position(top)):
		if last_target != gaze.id: return {}
		top = view.aimed.point
	return {gaze.id: {"title": _object_name(gaze.id), "note": "" if last_target != gaze.id else Text.t("in_reach" if last_contact else "something_between" if view.aimed.blocked else "out_of_reach"), "at": camera.unproject_position(top)}}


func _heat_category(temperature: int) -> String:
	if temperature < 35: return "cool"
	if temperature < 65: return "warm"
	return "hot"

func _apply_cast(id: String, contact: bool, direction: Vector3) -> Array:
	cultivation.stand()
	var rows: Array = model.cast(recipe, id, contact, direction.length_squared() > 0.01)
	var messages: PackedStringArray = []
	for row in rows:
		if row.status == "ok":
			if row.action == "push":
				bodies[id].apply_central_impulse(direction.normalized() * row.impulse)
				_recoil(-direction.normalized() * row.impulse / BODY_MASS)
			messages.append(Text.t("action_done", [Text.t("action_" + row.action), row.cost]))
		else:
			var why: String = Text.reason(str(row.get("code", row.status)))
			messages.append(Text.t("refused_plain", [Text.t("action_" + row.action), why]) if row.action in ["heat", "push"] else why)
			EventLog.shared().record("row", {"outcome": "refused", "code": str(row.get("code", "")), "beat": model.beat(), "source": "lab"})
	var all_ok: bool = rows.all(func(r): return r.status == "ok")
	EventLog.shared().record("cast", {"outcome": "ok" if all_ok else "refused", "rows": rows.size(), "beat": model.beat(), "source": "lab"})
	_report("   ".join(messages), "ok" if all_ok else "refused")
	var some_ok: bool = rows.any(func(r): return r.status == "ok")
	if some_ok: unsaved = true
	learning.watch(_show_results({"rows": rows}, id, direction))
	if not some_ok: _show_refused()
	elif not all_ok: hud.refuse()
	_update_hud()
	return rows

func _update_hud() -> void:
	if hud != null: hud.set_state({"mana": model.mana, "max_mana": model.capacity(), "slot": _slot(), "available": _available(), "material": _material_shown(), "things": _things_shown()})

func _things_shown() -> Dictionary:
	var bag = model.belongings
	return {"tool": bag.hand(), "quick": Array(bag.quick()).map(func(kind: String) -> Array: return [kind, bag.count(kind)])}

## The slot that is selected: 0 heat, 1 push, 2 both (either order), -1 for an empty recipe. The world adds the tools.
func _slot() -> int:
	if recipe == ["heat"]: return 0
	if recipe == ["push"]: return 1
	if recipe.size() == 2: return 2
	return -1

## Per slot: false only when data the lab holds proves the action cannot work now. The price of heat and push belongs to the
## core and is not known here, so those are never dimmed.
func _available() -> Array:
	return [true, true, true, true, true]

## Retained material while it matters, -1 while it does not.
func _material_shown() -> int:
	return -1

## Developer rows for the F3 overlay: [[name, value], ...].
func _debug_rows() -> Array:
	var at := player.global_position
	return [
		["Magic core", model.backend_name()], ["Look", look.id()], ["Mana", "%d / %d" % [model.mana, model.capacity()]],
		["Recipe", str(recipe)], ["Beat", model.beat()], ["Running spells", model.active_instances()],
		["Target", "%s (%s)" % [last_target, "contact" if last_contact else "no contact"] if last_target != "" else "-"],
		["Position", "%.1f  %.1f  %.1f" % [at.x, at.y, at.z]], ["Frames per second", int(Engine.get_frames_per_second())],
		["Draw calls", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)]]

## Says what just happened; kind is "ok", "refused" or "info" (ui/toast_stack.gd).
func _report(message: String, kind: String = "info") -> void:
	hud.toast(message, kind)

func _capture_state() -> Dictionary:
	handling.stop_and_show()
	var body_states := {}
	for id in objects:
		if objects[id] is RigidBody3D:
			var body: RigidBody3D = objects[id]
			body_states[id] = {"transform": body.transform, "linear": body.linear_velocity, "angular": body.angular_velocity}
	return {"version": LAB_SAVE_VERSION, "model": model.snapshot(), "bodies": body_states, "player": player.transform, "pitch": camera.rotation.x, "recoil": recoil, "recipe": recipe.duplicate(),
		"workbench": workbench.export_run() if workbench != null else {"direction": Vector3.FORWARD},
		"belongings": model.belongings.snapshot(), "places": handling.loose.places()}

func _refuse(code: String, detail: String = "") -> bool:
	last_load_error = code
	last_load_detail = detail
	return false

func _restore_state(data: Dictionary) -> bool:
	last_load_error = ""
	last_load_detail = ""
	var version: Variant = data.get("version")
	if not version is int or version < 1 or version > LAB_SAVE_VERSION:
		return _refuse("save_version_unsupported", str(version) if version is int else "")
	if not data.get("model") is Dictionary or not data.get("bodies") is Dictionary:
		return _refuse("save_malformed")
	if version == 1 and data.model.get("version") != 1:
		return _refuse("save_v1_running_spell")
	var run_direction := Vector3.FORWARD
	if version >= 2:
		var problem: String = Workbench.run_record_problem(data.get("workbench"))
		if problem != "": return _refuse(problem)
		run_direction = data.workbench.direction
	var candidate = _new_model()
	if not candidate.restore(data.model): return _refuse("magic_state_refused")
	if not _valid_transform(data.get("player")) or not data.get("recoil") is Vector3 or not data.recoil.is_finite():
		return _refuse("lab_state_invalid", "player")
	var pitch: Variant = data.get("pitch")
	if not (pitch is float or pitch is int) or not is_finite(float(pitch)) or absf(float(pitch)) > 1.45:
		return _refuse("lab_state_invalid", "pitch")
	var selected: Variant = data.get("recipe")
	if not selected in [[], ["heat"], ["push"], ["heat", "push"], ["push", "heat"]]:
		return _refuse("lab_state_invalid", "recipe")
	_place_bodies()
	if not data.bodies.has_all(OLD_BODIES) or (version < 3 and data.bodies.size() != OLD_BODIES.size()): return _refuse("lab_state_invalid", "bodies")
	for id in data.bodies:
		if not id in LabObjects.movable(): return _refuse("lab_state_invalid", "bodies")
		var row: Variant = data.bodies[id]
		if not row is Dictionary or not _valid_transform(row.get("transform")): return _refuse("lab_state_invalid", id)
		for key in ["linear", "angular"]:
			if not row.get(key) is Vector3 or not row[key].is_finite() or row[key].length() > 100: return _refuse("lab_state_invalid", id)
		if not LabObjects.within_reach(id, row.transform.origin, spawns): return _refuse("lab_state_invalid", id)
	if version >= 4 and not (data.get("belongings") is Dictionary and candidate.belongings.restore(data.belongings)): return _refuse("belongings_refused")
	handling.stop_and_show()
	model = candidate
	recipe = selected.duplicate()
	player.transform = data.player
	mover.set_flying(player, false)
	player.velocity = Vector3.ZERO
	camera.rotation.x = pitch
	recoil = data.recoil
	for id in LabObjects.movable():
		if data.bodies.has(id): _put(id, data.bodies[id].transform, data.bodies[id].linear, data.bodies[id].angular)
		else: _put(id, spawns[id])
	if workbench != null: workbench.sync_to_model(run_direction, true)
	_restart_fx()
	handling.start_afresh(Handling.LooseThings.sound_places(data.get("places"), _valid_transform))
	_update_hud()
	return true

## Tell the overlay what a refused load did (nothing), from the one reason both lab and world set.
func _note_refused() -> void:
	if workbench != null: workbench.note_load_refused(last_load_error if last_load_error != "" else "not_a_save", last_load_detail)

func _valid_transform(value: Variant) -> bool:
	return value is Transform3D and value.is_finite() and value.origin.length() < MAX_DISTANCE and absf(value.basis.determinant() - 1.0) < 0.05

## True when the file was written.
func _save() -> bool:
	var file := FileAccess.open(SAVE_FILE + ".tmp", FileAccess.WRITE)
	if file == null:
		_report(Text.reason("save_open_failed"), "refused"); _log_io("save", "save_open_failed"); return false
	file.store_var(_capture_state(), false)
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK or DirAccess.rename_absolute(ProjectSettings.globalize_path(SAVE_FILE + ".tmp"), ProjectSettings.globalize_path(SAVE_FILE)) != OK:
		_report(Text.reason("save_write_failed"), "refused"); _log_io("save", "save_write_failed"); return false
	_report(Text.t("lab_saved"), "ok")
	_log_io("save", "")
	unsaved = false
	return true

## True when the save was taken over; else last_load_error says why, and nothing has changed.
func _load() -> bool:
	last_load_error = "no_valid_save"
	last_load_detail = ""
	var file := FileAccess.open(SAVE_FILE, FileAccess.READ)
	if file == null or file.get_length() > MAX_SAVE_BYTES:
		_report(Text.reason("no_valid_save"), "refused"); _log_io("load", "no_valid_save"); _note_refused(); return false
	last_load_error = "not_a_save"
	var data: Variant = file.get_var(false)
	if data is Dictionary and _restore_state(data):
		_report(Text.t("lab_loaded"), "ok")
		_log_io("load", "")
		unsaved = false
		return true
	var code: String = last_load_error if last_load_error != "" else "not_a_save"
	_report(Text.t("lab_load_refused", [Text.reason_with(code, last_load_detail)]), "refused")
	_log_io("load", code)
	_note_refused()
	return false

## One save/load event: no code means it worked.
func _log_io(kind: String, code: String) -> void:
	sound.told.emit(kind if code == "" else "refused_io")
	EventLog.shared().record(kind, {"outcome": "refused", "code": code} if code != "" else {"outcome": "ok"})

func _reset() -> void:
	handling.stop_and_show()
	model = _new_model()
	_place_bodies()
	for id in LabObjects.movable(): _put(id, spawns[id])
	player.transform = Transform3D(Basis.IDENTITY, Vector3(0, 0.95, 1))
	mover.set_flying(player, false)
	player.velocity = Vector3.ZERO
	camera.rotation = Vector3.ZERO
	recoil = Vector3.ZERO
	recipe = ["heat"]
	if workbench != null: workbench.sync_to_model(Vector3.FORWARD, false)
	_restart_fx()
	handling.start_afresh()
	_update_hud()
	unsaved = false
	_report(Text.t("lab_reset"))
