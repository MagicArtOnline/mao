extends SceneTree
## The closer look (scripts/inspect.gd, ui/inspect_panel.gd), headless: RMB as the mouse sends it, what the panel says against what the
## model holds, and every way it ends. How it LOOKS is for tools/screenshot.
const ViewSettings = preload("res://view/view_settings.gd")
const World = preload("res://scenes/world.tscn")
const Controls = preload("res://scripts/controls.gd")
const FxSettings = preload("res://look/fx/fx_settings.gd")
const LookRegistry = preload("res://look/look_registry.gd")
const Text = preload("res://scripts/workbench_text.gd")
const Rules = preload("res://scripts/focus_rules.gd")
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
	for id in LookRegistry.names():
		LookRegistry.forced = id
		await _open()
		if id == LookRegistry.names()[0]: await _story()
		else:
			await _look_at("amber", 1.7)
			await _click()
			_run_for(0.3)
			check(lab.inspect.active() and lab.inspect.grey.veil.visible and Text.t("band_cool") in _words(), id + ": the closer look works the same")
		lab.queue_free()
		await process_frame
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)

func _open() -> void:
	lab = World.instantiate()
	lab.requested_backend = "handmade"
	root.add_child(lab)
	for i in 3: await physics_frame
	lab.workbench.auto_beat = false
	lab.inspect.set_process(false)
	lab.fx.set_process(false)

func _words() -> String:
	return lab.hud.inspect_panel.words()

func _run_for(seconds: float) -> void:
	for i in roundi(seconds / STEP):
		lab.inspect._process(STEP)
		lab.fx.advance(STEP)

func _look_at(id: String, distance: float) -> void:
	var at: Vector3 = lab.objects[id].global_position
	lab.player.global_position = Vector3(at.x, 0.95, at.z + distance)
	lab.camera.look_at(at)
	for i in 2: await physics_frame

func _click(button: MouseButton = MOUSE_BUTTON_RIGHT) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	lab._input(event)
	for i in 2: await physics_frame

func _story() -> void:
	var inspect = lab.inspect
	var panel = lab.hud.inspect_panel
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	check(not inspect.active() and not inspect.grey.veil.visible and not panel.visible, "nothing is inspected at the start: no grey pass, no panel")
	await _look_at("amber", 1.7)
	var before: Dictionary = lab.model.snapshot()
	await _click()
	check(inspect.active() and inspect.id == "amber" and lab.model.snapshot() == before, "RMB on a stone in reach looks at it and changes nothing in the model")
	_run_for(STEP * 3)
	check(inspect.amount > 0.0 and inspect.amount < 1.0 and inspect.grey.veil.visible, "the view eases in")
	_run_for(Rules.DRAIN)
	check(inspect.amount == 1.0 and inspect.attention == 1.0 and panel.visible and lab.camera.fov < 70.0, "and has settled when the wave has run out, a little closer")
	var words := _words()
	check(lab._object_name("amber") in words and "stone" in words and Text.t("band_cool") in words and "touch" in words and Text.t("inspect_now", [lab.model.beat()]) in words, "the panel says name, material, warmth, how and when")
	check(Text.t("inspect_exact") in words and Text.t("inspect_inside") in words, "and what is not known")
	check(lab.hud.reticle.modulate.a == 0.0 and lab.hud._tag_layer.modulate.a == 0.0, "crosshair and name tags step back")
	var middle: Vector2 = lab.camera.unproject_position(lab.objects.amber.global_position)
	check(inspect.grey.parts.size() > 0 and inspect._outline.size() >= 4 and Geometry2D.is_point_in_polygon(middle, inspect._outline), "the stone's own meshes keep their colour, and its outline places the panel")
	check(not Rect2(panel.plate.position, panel.plate.size).has_point(middle), "the panel does not cover the stone")

	# only what the reading gave: never the number, and not what changed since
	lab.model.cast(["heat"], "amber", true, true)
	lab.model.cast(["heat"], "amber", true, true)
	_run_for(3.3 - Rules.DRAIN)
	var actual: int = lab.model.targets.amber.temperature
	check(Text.t("band_cool") in _words() and Text.t("inspect_ago", [3, inspect.facts.beat]) in _words(), "a reading is what was felt then: it ages and does not follow the stone by itself")
	check(actual >= 35 and not str(actual) in _words() and not str(inspect.facts).contains(str(actual)) and not "35" in _words(), "neither the exact temperature nor the limits of the bands are on it")
	lab._physics_process(STEP)
	check(is_instance_valid(lab.player) and not paused, "the world goes on meanwhile")

	await _click()
	check(not inspect.active(), "RMB again ends it")
	_run_for(Rules.RETURN)
	check(inspect.amount == 0.0 and not inspect.grey.veil.visible and not panel.visible and lab.hud.reticle.modulate.a == 1.0, "the grey pass is off again when the colour is back")
	_run_for(0.5)
	check(absf(lab.camera.fov - 75.0) < 0.1, "and the lens is back")
	await _click()
	check(Text.t("band_warm") in _words(), "a new reading tells the new warmth")

	# the other ways out
	lab.player.global_position.x += 0.7
	_run_for(STEP)
	check(not inspect.active(), "walking away ends it")
	await _look_at("amber", 1.7)
	await _click()
	lab.camera.rotation.y += PI
	_run_for(STEP)
	check(not inspect.active(), "turning away ends it")
	lab.camera.rotation.y -= PI
	await _look_at("amber", 1.7)
	await _click()
	lab._input(Controls.action_event(Controls.RELEASE_CURSOR))
	check(not inspect.active(), "Esc ends it")
	await _click()
	var mana: int = lab.model.mana
	lab.cast_requested = true  # what a left click asks for; without a display the mouse is never captured
	for i in 2: await physics_frame
	check(not inspect.active() and lab.model.mana < mana, "a cast ends it, and is cast")
	await _look_at("amber", 1.7)
	await _click()
	lab.workbench.open()
	_run_for(STEP)
	check(not inspect.active(), "opening the workbench ends it")
	lab.workbench.close()
	await _click()
	lab._reset()
	check(not inspect.active() and inspect.amount == 0.0 and not inspect.grey.veil.visible, "a reset ends it at once")

	# the mark of the digging tools
	await _look_at("bench", 1.9)
	lab.tool = "cut"
	var ground := Vector3(0, 0, -7.5)
	lab.player.global_position = Vector3(0, 0.95, -6.0)
	lab.camera.look_at(ground)
	for i in 2: await physics_frame
	var marked: bool = lab.target_marker.visible
	lab.inspect.amount = 0.5
	for i in 2: await physics_frame
	check(marked and not lab.target_marker.visible and not lab.terrain_hit.is_empty(), "the ground mark does not lie in colour on the grey ground of a closer look")
	lab.inspect.amount = 0.0
	lab.tool = "spell"

	# what cannot be known
	await _look_at("slate", 4.0)
	lab.model.cast(["heat"], "slate", true, true)
	await _click()
	_run_for(0.3)
	words = _words()
	check(inspect.active() and Text.t("inspect_not_felt") in words and Text.reason("OutOfContact") in words and Text.t("inspect_how_warm") in words, "a thing out of reach is unknown, with the reason")
	check(["cool", "warm", "hot"].all(func(b: String) -> bool: return not Text.t("band_" + b) in words.replace(Text.t("inspect_how_warm"), "")) and not "touch" in words.replace(Text.reason("OutOfContact"), ""), "and no warmth is told or hinted")
	inspect.drop()
	lab.camera.look_at(lab.camera.global_position + Vector3(0.1, 5, 0.1))
	for i in 2: await physics_frame
	await _click()
	check(not inspect.active() and lab.hud.toasts.last_kind == "refused", "RMB on nothing opens nothing and says why")

	# every body of the table, by its own name and material
	var wrong := []
	for id in lab.objects:
		inspect.start(id, "warm")
		_run_for(0.3)
		words = _words()
		var body: Node3D = lab.objects[id]
		if not (lab._object_name(id) in words and Text.t("material_" + body.get_meta("material")) in words and Text.t("band_warm") in words): wrong.append(id)
		inspect.drop()
	check(lab.objects.size() > 3 and wrong.is_empty(), "all %d bodies are named with what they are made of %s" % [lab.objects.size(), str(wrong)])
	var kinds := {}
	for id in lab.objects:
		var handle = lab.materials[id]
		if handle.get("skins") != null: kinds[lab.objects[id].get_meta("material")] = handle.material.get_shader_parameter("kind")
	check(kinds == {"stone": 0, "wood": 1, "metal": 2, "clay": 3, "cloth": 4}, "the hot surface follows the material: %s" % str(kinds))

	# calm
	lab.fx.limiter.reduce = true
	await _look_at("amber", 1.7)
	_run_for(0.2)
	await _click()
	_run_for(0.4)
	check(inspect.grey.veil.visible and is_equal_approx(lab.camera.fov, 75.0), "with reduce flashes on the view does not zoom")
	lab.fx.limiter.reduce = false
	inspect.drop()
	var saved: Dictionary = lab._capture_state()
	await _click()
	check(str(lab._capture_state().keys()) == str(saved.keys()), "looking closely is not part of a save")
