extends SceneTree
## Names and the grey world, headless: a name for the one thing really looked at and never another (scripts/gaze.gd, near_aim.gd, lab.gd), and
## what the closer look does to the picture and puts back (look/reading/grey_world.gd). How it LOOKS is for tools/screenshot.
const ViewSettings = preload("res://view/view_settings.gd")
const World = preload("res://scenes/world.tscn")
const Gaze = preload("res://scripts/gaze.gd")
const LabObjects = preload("res://scripts/lab_objects.gd")
const LookRegistry = preload("res://look/look_registry.gd")
const Rules = preload("res://scripts/focus_rules.gd")
const Text = preload("res://scripts/workbench_text.gd")
const STEP := 1.0 / 60.0
var checks := 0
var failures := 0
var lab

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func _initialize() -> void:
	ViewSettings.starts_in_third = false  # this suite places the camera at the eyes
	call_deferred("_run")

func _run() -> void:
	_gaze_section()
	for id in LookRegistry.names():
		LookRegistry.forced = id
		lab = World.instantiate()
		lab.requested_backend = "handmade"
		root.add_child(lab)
		for i in 3: await physics_frame
		lab.workbench.auto_beat = false
		lab.inspect.set_process(false)
		if id == LookRegistry.names()[0]:
			await _names_section()
			await _shell_section()
			await _third_person_section()
		await _grey_section(id)
		lab.queue_free()
		await process_frame
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)

# ------------------------------------------------------------------ the dwell

## What the gaze says after looking at one thing after another: [[under the crosshair, seconds], ...].
func _looked(gaze: Gaze, story: Array) -> String:
	for part in story:
		for i in roundi(part[1] / STEP): gaze.update(STEP, part[0])
	return gaze.id

func _gaze_section() -> void:
	check(_looked(Gaze.new(), [["a", Rules.DWELL * 0.7]]) == "" and _looked(Gaze.new(), [["a", Rules.DWELL + 0.05]]) == "a", "a name waits for a steady look")
	check(_looked(Gaze.new(), [["a", 0.1], ["b", 0.1], ["c", 0.1], ["d", 0.1]]) == "", "a glance that sweeps over many things names none of them")
	var gaze := Gaze.new()
	_looked(gaze, [["a", 0.5]])
	var blinked := false
	for i in 20:
		blinked = blinked or _looked(gaze, [["", 0.1], ["a", 0.05]]) != "a"
	check(not blinked, "the edge of a thing does not make the name blink")
	check(_looked(gaze, [["", Rules.LINGER + 0.05]]) == "", "looking away ends it")
	_looked(gaze, [["a", 0.5]])
	check(_looked(gaze, [["b", STEP]]) == "" and _looked(gaze, [["b", Rules.DWELL + 0.05]]) == "b", "another thing ends the old name at once and earns its own")

# ------------------------------------------------------------------ the names in the lab

func _steady(seconds: float = Rules.DWELL) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second) + 3: await physics_frame

func _stand(at: Vector3, look: Vector3) -> void:
	lab.player.global_position = at
	lab.player.velocity = Vector3.ZERO
	lab.camera.look_at(look)

func _names_section() -> void:
	var tags = lab.hud
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var stone: Vector3 = lab.objects.amber.global_position
	_stand(stone + Vector3(0, 0.5, 1.6), stone)
	await physics_frame
	await physics_frame
	check(lab.last_target == "amber" and tags.visible_tags().is_empty(), "the crosshair answers at once, the name not yet")
	await _steady()
	check(tags.visible_tags() == ["amber"], "a steady look names the stone and nothing else, though the slate stands beside it: %s" % str(tags.visible_tags()))
	_stand(stone + Vector3(0, 0.5, 1.6), stone + Vector3(0, 4, 0))
	await _steady(Rules.LINGER)
	check(tags.visible_tags().is_empty(), "standing next to things names none of them")

	# a little beside a small thing
	var small: Vector3 = lab.objects.pebble.global_position
	var eye := small + Vector3(0, 1.4, 1.6)
	var wide: float = rad_to_deg(atan(0.24 / eye.distance_to(small)))
	var side := Vector3.RIGHT * tan(deg_to_rad(0.4)) * eye.distance_to(small)
	var edge := 0.0
	_stand(eye, small)
	lab.player.set_physics_process(false)
	for i in 40:
		lab.camera.look_at(small + side * i)
		await physics_frame
		await physics_frame
		if lab.last_target != "pebble": break
		edge = 0.4 * i
	check(edge > 0.4 and edge < wide + Rules.TOLERANCE + 0.5, "a small stone is meant by a crosshair a hair beside it, not by one far off (%.1f degrees)" % edge)

	# never through a wall, and not from far away
	var hut: Vector3 = lab.objects.wall.global_position
	_stand(hut + Vector3(0, 1.0, 9.0), hut + Vector3(0, 1.0, 0))
	await _steady()
	var seen := {}
	for id in lab.objects:
		var from: Vector3 = lab.objects[id].global_position + Vector3(0, 0.6, 30.0)
		lab.gaze.clear()
		_stand(from, lab.objects[id].global_position)
		await _steady()
		if not tags.visible_tags().is_empty(): seen[id] = tags.visible_tags()
	check(seen.is_empty(), "nothing is named from thirty metres away: %s" % str(seen))
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(3, 3, 0.05)
	wall.add_child(shape)
	lab.add_child(wall)
	stone = lab.objects.amber.global_position
	wall.global_position = stone + Vector3(0, 0, 0.9)
	_stand(stone + Vector3(0, 0.5, 1.9), stone)
	await _steady()
	check(lab.last_target == "" and tags.visible_tags().is_empty(), "nothing is named through a wall")
	wall.queue_free()
	await _steady()
	check(tags.visible_tags() == ["amber"], "with the wall gone the same look names it")
	check(Rules.name_range(LabObjects.of("pebble").size) < Rules.name_range(LabObjects.of("wall").size) and Rules.name_range(Vector3.ONE * 100.0) == Rules.NAME_FAR, "a hut is named from further away than a pebble, and nothing beyond %d m" % int(Rules.NAME_FAR))

	# the keys follow the name; the mouse is never captured without a display, so the rule is asked and not the strip
	lab.gaze.clear()
	var before: Array = lab._prompts()
	await _steady()
	check(lab.gaze.id == "amber" and not "Look closely" in str(before) and (Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or Text.t("prompt_read") in str(lab._prompts())), "the key prompt comes with the name and not before it")
	lab.player.set_physics_process(true)

# ------------------------------------------------------------------ the grey world

func _run_inspect(seconds: float) -> void:
	for i in ceili(seconds / STEP): lab.inspect._process(STEP)

func _grey_section(look: String) -> void:
	var inspect = lab.inspect
	var grey = inspect.grey
	lab.fx.limiter.reduce = false
	var bare := []
	var left := []
	for id in lab.objects:
		var body: Node3D = lab.objects[id]
		var parts: Array = lab.look.parts_of(id, body)
		var layers := parts.map(func(part: MeshInstance3D) -> int: return part.layers)
		var children := parts.map(func(part: MeshInstance3D) -> int: return part.get_child_count())
		inspect.start(id, "warm")
		if parts.is_empty() or grey.parts.size() != parts.size() or parts.any(func(part: MeshInstance3D) -> bool: return part.mesh == null): bare.append(id)
		inspect.drop()
		await process_frame
		if layers != parts.map(func(part: MeshInstance3D) -> int: return part.layers) or children != parts.map(func(part: MeshInstance3D) -> int: return part.get_child_count()): left.append(id)
	check(bare.is_empty(), look + ": every body keeps its colour by its own meshes %s" % str(bare))
	check(left.is_empty() and not grey.veil.visible and not grey.lamp.visible, look + ": and nothing is left on any of them afterwards %s" % str(left))

	var stone: Vector3 = lab.objects.amber.global_position
	_stand(stone + Vector3(0, 0.5, 1.6), stone)
	await physics_frame
	await physics_frame
	inspect.start("amber", "hot")
	var reach := -1.0
	var grows := true
	for i in ceili(Rules.DRAIN / STEP) + 1:
		inspect._process(STEP)
		var now: float = grey._grey.get_shader_parameter("reach")
		grows = grows and now >= reach
		reach = now
	check(grows and is_equal_approx(reach, Rules.WAVE_FAR) and grey._grey.get_shader_parameter("even") == 0.0, look + ": the grey runs outward from the stone to the horizon")
	check(grey._surface.get_shader_parameter("rings") == 3 and not grey._surface.get_shader_parameter("broken"), look + ": hot is three rings, not only a colour")
	inspect.stop()
	_run_inspect(Rules.RETURN * 0.5)
	check(inspect.amount > 0.2 and inspect.amount < 0.8 and grey.veil.visible, look + ": the colour flows back and does not jump")
	inspect.start("slate", "")
	check(grey._surface.get_shader_parameter("broken") and grey.parts.size() > 0, look + ": another thing can be read meanwhile, and what was not felt has a broken ring")
	inspect.stop()
	_run_inspect(Rules.RETURN + 0.1)
	check(inspect.amount == 0.0 and not grey.veil.visible, look + ": afterwards nothing is drawn any more")

	lab.fx.limiter.reduce = true
	inspect.start("amber", "cool")
	_run_inspect(0.1)
	check(grey._grey.get_shader_parameter("even") == 1.0 and grey._grey.get_shader_parameter("amount") < 0.2, look + ": with calm effects there is no wave, the picture changes slowly as a whole")
	inspect.drop()
	lab.fx.limiter.reduce = false

# ------------------------------------------------------------------ together with the menu and the loading screen

func _shell_section() -> void:
	var inspect = lab.inspect
	var grey = inspect.grey
	var warmed := get_nodes_in_group("warm_up").filter(func(node: Node) -> bool: return grey.is_ancestor_of(node) and not node.visible)
	check(warmed.has(grey.veil) and warmed.any(func(node: Node) -> bool: return node.material_override == grey._surface), "both shaders of the grey world are drawn once while the game loads")
	var asked := []
	var ask := func() -> void: asked.append(true)
	lab.menu_wanted.connect(ask)
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	inspect.start("amber", "warm")
	inspect.set_process(true)
	await process_frame
	paused = true
	var before: float = inspect.amount
	for i in 10: await process_frame
	check(inspect.active() and inspect.amount == before, "the grey stands still while the menu holds the world")
	paused = false
	inspect.set_process(false)
	lab._on_action(esc)
	check(not inspect.active() and asked.is_empty(), "Esc ends the close look first")
	lab._on_action(esc)
	check(asked.size() == 1, "and only then asks for the menu")
	lab.menu_wanted.disconnect(ask)
	inspect.drop()
	await process_frame

# ------------------------------------------------------------------ over the shoulder

func _over_shoulder(at: Vector3) -> void:
	for i in 8:
		lab.view._look_at(at)
		lab.view.place()

func _third_person_section() -> void:
	lab.gaze.clear()
	lab.view.toggle()
	var stone: Vector3 = lab.objects.amber.global_position
	_stand(stone + Vector3(0, 0.5, 1.7), stone)
	await _steady(0.8)
	_over_shoulder(stone)
	await _steady(0.4)
	var tags: Dictionary = lab._name_tags()
	check(lab.view.amount == 1.0 and tags.keys() == ["amber"] and lab.last_contact and lab.hud.prompts.is_visible_in_tree(), "over the shoulder a steady look names the same one thing: %s" % str(tags.keys()))
	lab.inspect.start("amber", "cool")
	var character: Array = lab.avatar.find_children("*", "MeshInstance3D", true, false)
	check(not character.is_empty() and character.all(func(part: Node) -> bool: return part not in lab.inspect.grey.parts and part.get_child_count() == 0), "the character stands in the grey world like everything else")
	lab.inspect.drop()
	# it covers the eyes but ends short of the shoulder the camera looks over
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(1.0, 2.4, 0.06)
	wall.add_child(shape)
	lab.add_child(wall)
	wall.global_position = Vector3(stone.x - 0.32, 1.2, stone.z + 1.25)
	_over_shoulder(stone + Vector3(0.12, 0.1, 0))
	await _steady()
	tags = lab._name_tags()
	check(lab.view.aimed.blocked and tags.has("amber") and tags.amber.note == Text.t("something_between"), "a name says when something is in the way of the hand")
	lab._look_closely()
	check(lab.inspect.facts.get("band", "?") == "" and lab.inspect.facts.reason == Text.t("read_blocked"), "and so does the closer look, which then does not know the warmth")
	lab.inspect.drop()
	wall.queue_free()
	lab.view.toggle()
	await _steady(0.8)
