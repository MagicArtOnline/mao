extends SceneTree
## Things, tools and the bag in play, in third person, through the real world scene (see README.md). SHOT_ONLY picks from STATES.
##   SHOT_DRIVER=items SHOT_RENDERER=forward_plus tools/screenshot/run.sh OUT
## SHOT_TIME=morning or dusk.
const World = preload("res://scenes/world.tscn")
const Controls = preload("res://scripts/controls.gd")
const Spots = preload("res://items/item_spots.gd")
const STATES := ["stone", "slate", "slate_near", "branch", "herb", "clay", "splinter", "gather", "gather_side", "gained", "lay", "lay_side", "put", "throw", "spade", "spade_side", "spade_walk", "dig_early", "dig", "dig_side", "dig_lift", "dig_more", "fill", "fill_side", "lantern", "lantern_side", "lantern_ground", "wheel", "first_spade", "first_dig", "first_lantern"]
const FIND := {"stone": "wild_stone_1", "slate": "wild_slate_1", "branch": "wild_branch_1", "herb": "wild_herb_2", "clay": "wild_clay_1", "splinter": "wild_splinter_1"}
var lab: Node
var watch := Camera3D.new()

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_draw(false)
	var asked := OS.get_environment("SHOT_SIZE").split("x")
	if asked.size() == 2: root.size = Vector2i(int(asked[0]), int(asked[1]))
	lab = World.instantiate()
	root.add_child(lab)
	watch.fov = 30.0
	root.add_child(watch)
	await _wait(0.4)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if OS.get_environment("SHOT_TIME") != "": lab.look.set_time_of_day(OS.get_environment("SHOT_TIME"))
	var only := OS.get_environment("SHOT_ONLY")
	for state: String in STATES if only == "" else Array(only.split(",")):
		_press(Controls.RESET)
		if not lab.view.third_person(): _press(Controls.TOGGLE_VIEW)
		await _wait(0.9)
		lab.hud.end_intro()
		for toast in lab.hud.toasts.get_children(): toast.queue_free()
		await _state(state)
		await _save(state)
		for action in [Controls.MOVE_FORWARD]: Input.action_release(action)
	quit(0)

func _wait(seconds: float) -> void:
	for i in int(seconds * 60.0): await physics_frame

func _press(action: String) -> void:
	root.push_input(Controls.action_event(action))

func _stand(at: Vector3, toward: Vector3) -> void:
	lab.player.position = at
	for i in 12:
		var way: Vector3 = toward - lab.camera.global_position
		lab.player.rotation.y = atan2(-way.x, -way.z)
		lab.camera.rotation.x = atan2(way.y, Vector2(way.x, way.z).length())
		await physics_frame

## In front of one of the things that lie about.
func _go_to(id: String, away: float = 1.7) -> void:
	var at: Vector3 = lab.handling.loose.body(id).global_position
	var from := Vector3(cos(Spots.turn(id)), 0, sin(Spots.turn(id))) * away
	var player: Array[RID] = [lab.player.get_rid()]
	var feet: float = lab._ground_height(at + from + Vector3.UP * 4.0, player, at.y)
	await _stand(Vector3(at.x + from.x, feet + 0.95, at.z + from.z), at)
	await _wait(0.7)
	await _stand(lab.player.position, at)
	await _wait(0.4)

func _give(kind: String, count: int) -> void:
	for id in lab.handling.loose.ids():
		if count > 0 and lab.model.belongings.thing(id).kind == kind:
			lab.model.belongings.pick_up(id)
			lab.handling.loose.refresh(id)
			count -= 1
	lab._update_hud()

func _from(degrees: float, far: float = 3.6) -> void:
	lab.hud.hide()
	var middle: Vector3 = lab.avatar.global_position + Vector3.UP * 0.95
	var way: Vector3 = lab.avatar.global_basis * Vector3.BACK.rotated(Vector3.UP, deg_to_rad(degrees))
	watch.look_at_from_position(middle + way * far + Vector3.UP * 0.3, middle)
	watch.make_current()

func _state(state: String) -> void:
	if FIND.has(state): await _go_to(FIND[state])
	match state:
		"slate_near":
			await _go_to("wild_slate_1", 2.6)
			var over: Vector3 = lab.camera.global_position
			_from(0.0)
			watch.look_at_from_position(over, lab.handling.loose.body("wild_slate_1").global_position)
		"gather", "gather_side", "gained":
			await _go_to("wild_stone_1")
			_press(Controls.GATHER)
			while lab.handling.approach.on(): await physics_frame
			await _wait(0.42 if state != "gained" else 0.9)
			if state == "gather_side": _from(-60.0)
		"lay", "lay_side":
			_give("stone", 5)
			await _stand(Vector3(0, 0.95, 3), Vector3(0.4, 0.6, -4))
			await _wait(0.5)
			lab.handling.put_down(lab.model.belongings.place_of("stone"), 1)
			await _wait(0.43)
			if state == "lay_side": _from(-60.0)
		"put", "throw":
			_give("stone", 5)
			_give("branch", 3)
			await _stand(Vector3(0, 0.95, 3), Vector3(0.4, 0.6, -4))
			await _wait(0.5)
			if state == "put":
				lab.handling.put_down(lab.model.belongings.place_of("stone"), 4)
				lab.handling.put_down(lab.model.belongings.place_of("branch"), 1)
				await _wait(0.8)
			else:
				_press(Controls.QUICK_1)
				await _wait(0.22)
		"spade", "dig_early", "dig", "dig_side", "dig_lift", "dig_more", "fill", "fill_side", "spade_side", "spade_walk", "first_spade", "first_dig":
			var free: Array[RID] = [lab.player.get_rid()]
			var ahead: float = lab._ground_height(Vector3(0.2, 9, -6.2), free, 0.0)
			await _stand(Vector3(0, lab._ground_height(Vector3(0, 9, -4.4), free, 0.0) + 0.95, -4.4), Vector3(0.2, ahead, -6.2))
			_press(Controls.TOOL_CUT)
			if state in ["first_spade", "first_dig"]: _press(Controls.TOGGLE_VIEW)
			await _wait(0.6)
			if state in ["dig_early", "dig", "dig_side", "dig_lift", "dig_more", "first_dig", "fill", "fill_side"]:
				lab.cast_requested = true
				await _wait({"dig_early": 0.14, "dig": 0.24, "dig_side": 0.24, "dig_lift": 0.42, "first_dig": 0.2}.get(state, 0.9))
			if state == "dig_more":
				for i in 2:
					lab.cast_requested = true
					await _wait(0.9)
			if state in ["fill", "fill_side"]:
				_press(Controls.TOOL_FILL)
				await _wait(0.2)
				lab.cast_requested = true
				await _wait(0.24 if state == "fill_side" else 0.36)
			if state == "spade_walk":
				lab.player.rotation.y += PI * 0.5
				Input.action_press(Controls.MOVE_FORWARD)
				await _wait(0.75)
			if state in ["spade_side", "spade_walk", "dig_side", "dig_lift", "fill_side"]: _from(-60.0)
		"lantern", "lantern_side", "lantern_ground", "first_lantern":
			lab.look.set_time_of_day("dusk")
			await _stand(Vector3(-3, 0.95, 3), Vector3(-7, 0.4, 8))
			lab.handling.take("lantern")
			if state == "first_lantern": _press(Controls.TOGGLE_VIEW)
			await _wait(0.7)
			if state == "lantern_ground":
				lab.handling.put_down(lab.model.belongings.place_of("lantern"), 1)
				await _wait(0.6)
			if state == "lantern_side": _from(-60.0)
		"wheel":
			_press(Controls.TOOL_WHEEL)
			var move := InputEventMouseMotion.new()
			move.screen_relative = Vector2(60, 40)
			root.push_input(move)
			for i in 20: await process_frame

func _draw(on: bool) -> void:
	RenderingServer.render_loop_enabled = on
	root.disable_3d = not on

func _save(state: String) -> void:
	_draw(true)
	for i in 3: await process_frame
	root.get_texture().get_image().save_png(OS.get_environment("SHOT_OUT").path_join(state + ".png"))
	_draw(false)
	print("SHOT ", state)
	lab.camera.make_current()
	lab.hud.show()
	if lab.tool_wheel.is_open(): lab.tool_wheel._end(false)
