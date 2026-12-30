extends SceneTree
## Things, the bag and the tools in the whole scene: taking, putting down, throwing, digging with the spade, the wheel, the bag page and the save.
const World = preload("res://scenes/world.tscn")
const Belongings = preload("res://adapters/belongings.gd")
const Controls = preload("res://scripts/controls.gd")
const Text = preload("res://scripts/workbench_text.gd")
const Pictures = preload("res://ui/item_pictures.gd")
const Shapes = preload("res://look/item_shapes.gd")
const Spots = preload("res://items/item_spots.gd")
const Rules = preload("res://items/item_rules.gd")
const PutSpot = preload("res://items/put_spot.gd")
const Tokens = preload("res://ui/ui_tokens.gd")
const BagPage = preload("res://screens/bag/bag_page.gd")
var checks := 0
var failures := 0
var scene
var bag: Belongings

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func ticks(n: int) -> void:
	for i in n: await physics_frame

func _press(action: String) -> void:
	scene._input(Controls.action_event(action))

func _run() -> void:
	ProjectSettings.set_setting("mao/land/name", "closed")
	scene = World.instantiate()
	scene.requested_backend = "handmade"
	root.add_child(scene)
	await ticks(4)
	bag = scene.model.belongings
	_table_section()
	await _taking_section()
	await _putting_section()
	await _room_section()
	await _edge_section()
	await _throwing_section()
	await _tools_section()
	await _clear_section()
	await _turning_section()
	await _digging_section()
	await _wheel_section()
	await _page_section()
	await _save_section()
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)

func _table_section() -> void:
	var kinds := Belongings.kinds()
	var said := func(key: String) -> bool: return Text.t(key) != key
	check(kinds.all(func(id: String) -> bool: return said.call(Belongings.kind(id).name_key) and said.call("about_" + id) and said.call("material_" + Belongings.kind(id).material)), "every kind has its words")
	check(kinds.all(func(id: String) -> bool: return Pictures.of(id) != null) and Pictures.of("") != null, "every kind has its picture, and what is unknown has one")
	check(kinds.all(func(id: String) -> bool: return not Shapes.parts(id).is_empty() and Shapes.size(id).length() > 0.05), "every kind has its shape")
	check(bag.things().keys().all(func(id: String) -> bool: return scene.handling.loose.body(id) != null) and scene.handling.loose.ids().size() == bag.things().size(), "every thing that lies about has a body, and no body is without its thing")
	check(scene.handling.loose.ids().all(func(id: String) -> bool: return not id in scene.objects) and scene.bodies.has("wild_stone_1"), "things are aimed at like the lab's objects and stay apart from them")
	check(bag.rows().map(func(r: Dictionary) -> String: return r.kind) == ["spade", "lantern"], "the bag starts with the spade and the lantern")

## Stands the character close to a thing, looking at it.
func _go_to(id: String) -> void:
	var at: Vector3 = scene.handling.loose.body(id).global_position
	var from := Vector3(cos(Spots.turn(id)), 0, sin(Spots.turn(id))) * 1.2
	scene.player.position = Vector3(at.x + from.x, at.y + 1.0, at.z + from.z)
	scene.player.rotation.y = atan2(from.x, from.z)
	await ticks(20)

func _taking_section() -> void:
	scene.player.position = Vector3(0, 0.95, 5.6)
	await ticks(3)
	_press(Controls.GATHER)
	check(bag.grams() == 2700, "with nothing near, the key takes nothing")
	await _go_to("wild_stone_1")
	check(scene.handling.within_reach() == "wild_stone_1" and scene.handling.prompt()[0].text == "Take loose stone", "a stone in front of the feet can be taken, and the strip of keys says so")
	await _step_section()
	check(bag.count("stone") == 1 and scene.handling.loose.body("wild_stone_1") == null and not scene.bodies.has("wild_stone_1") and bag.quick()[0] == "stone",
		"the key takes it: into the bag, out of the world, and ready on the first quick slot")
	check(scene.hud.gains.get_child_count() == 0 and scene.handling.carrying.flights.size() == 1, "it is on its way first")
	for i in 90: await process_frame
	await create_timer(0.7).timeout
	check(scene.handling.carrying.flights.is_empty() and scene.hud.gains.get_child_count() == 1, "then a note says what came")
	await _go_to("wild_clay_1")
	_press(Controls.GATHER)
	await ticks(40)
	check(bag.count("clay") == 1 and bag.thing("wild_clay_1").count == 5 and scene.handling.loose.body("wild_clay_1") != null, "clay is taken a handful at a time and the bank stays")

## To a stone that is too far for his hand he steps up; whatever the player does ends the step.
func _step_section() -> void:
	var stone: Vector3 = scene.handling.loose.body("wild_stone_1").global_position
	var stood: Vector3 = scene.player.global_position
	var far := func() -> float: return ((stone - scene.player.global_position) * Vector3(1, 0, 1)).length()
	_press(Controls.GATHER)
	check(scene.handling.approach.on() and bag.count("stone") == 0 and far.call() > 1.1, "to a thing too far for his hand he steps up first")
	await ticks(5)
	scene.cast_requested = true
	await ticks(2)
	var there: Vector3 = scene.player.global_position
	await ticks(20)
	check(not scene.handling.approach.on() and bag.count("stone") == 0 and scene.player.global_position.distance_to(there) < 0.05, "a spell in between ends the step, and the thing stays where it is")
	scene.player.global_position = stood
	await ticks(5)
	_press(Controls.GATHER)
	await ticks(4)
	_press(Controls.CULTIVATE)
	await ticks(20)
	check(not scene.handling.approach.on() and bag.count("stone") == 0 and scene.cultivation.seated, "so does sitting down")
	scene.cultivation.stand()
	scene.player.global_position = stood
	await ticks(60)
	_press(Controls.GATHER)
	await ticks(4)
	var wanted: Vector3 = scene.handling.approach.wish(Vector3(0, 0, 1), 1.0 / 60.0)
	check(wanted == Vector3(0, 0, 1) and not scene.handling.approach.on() and bag.count("stone") == 1, "who walks on goes his own way at once, and has the thing")
	scene._reset()
	bag = scene.model.belongings
	# a wall between them: he stays and reaches out
	await _go_to("wild_stone_1")
	var wall := StaticBody3D.new()
	wall.add_child(CollisionShape3D.new())
	wall.get_child(0).shape = BoxShape3D.new()
	wall.get_child(0).shape.size = Vector3(0.3, 1.0, 0.3)
	wall.position = scene.player.global_position.lerp(stone, 0.5) + Vector3(0, 0.2, 0)
	scene.add_child(wall)
	await ticks(2)
	check(not scene.handling.approach.start("wild_stone_1"), "where something stands in the way he does not step")
	wall.free()
	await ticks(2)
	_press(Controls.GATHER)
	await ticks(40)
	check(far.call() < Rules.ARM + 0.1 and far.call() > Rules.ARM - 0.15, "he stands before it when he takes it (%.2f m)" % far.call())

func _putting_section() -> void:
	scene.player.position = Vector3(0, 0.95, 3)
	scene.player.rotation.y = 0
	await ticks(3)
	var weight := bag.grams()
	var bodies: int = scene.handling.loose.ids().size()
	check(scene.handling.put_down(bag.place_of("clay"), 1) and bag.grams() == weight - 800, "putting down takes the weight out of the bag")
	check(scene.handling.loose.ids().size() == bodies and scene.handling.carrying.laying.size() == 1, "it is in the hands on the way down first")
	await ticks(int(Rules.LAY_SECONDS * 60) + 3)
	check(scene.handling.loose.ids().size() == bodies + 1 and scene.handling.carrying.laying.is_empty(), "and lies there when they reach the ground")
	var fresh: String = scene.handling.loose.ids().filter(func(id: String) -> bool: return bag.thing(id).kind == "clay" and not bag.thing(id).rooted)[0]
	var body: RigidBody3D = scene.handling.loose.body(fresh)
	await ticks(90)
	check(body.global_position.distance_to(scene.player.global_position) < 2.2 and body.linear_velocity.length() < 0.2 and body.global_position.y > -0.1, "it is a real body that comes to rest in front of the character")
	var before := body.global_position
	scene.model.mana = 100
	var heat: Array = scene.model.cast(["heat"], fresh, true)
	check(heat[0].status == "ok", "magic acts on it as on anything else")
	scene.workbench_apply_row({"action": "push", "impulse": 2.0}, fresh, Vector3(0, 0.2, -1))
	await ticks(30)
	check(body.global_position.distance_to(before) > 0.1, "and a push moves it")
	var warm: float = scene.model.target(fresh).temperature
	check(bag.pick_up(fresh).status == "ok" and warm > 20 and bag.rows().filter(func(r: Dictionary) -> bool: return r.kind == "clay")[0].temperature > 20, "what is warm goes warm into the bag")
	scene.handling.loose.refresh(fresh)

## The evening light on lying things: on all of them, and it makes way for the one that would be taken.
func _edge_section() -> void:
	var loose = scene.handling.loose
	loose.mean("")
	await ticks(3)
	var worn := func(id: String) -> Array: return loose._drawn(id).map(func(mesh: MeshInstance3D) -> Material: return mesh.material_overlay)
	var cool: Array = loose.ids().filter(func(id: String) -> bool: return scene._heat_category(scene.model.target(id).temperature) == "cool")
	check(cool.size() > 5 and cool.all(func(id: String) -> bool: return worn.call(id).all(func(on: Material) -> bool: return on == loose.evening_edge)), "everything that lies about has the evening light on its edges")
	loose.mean(cool[0])
	check(worn.call(cool[0]).all(func(on: Material) -> bool: return on == loose._edge), "the one that would be taken is lit in its own way")
	loose.mean("")
	check(worn.call(cool[0]).all(func(on: Material) -> bool: return on == loose.evening_edge), "and has the evening light back afterwards")

## Every kind, in both views: put where the camera sees it, on the ground, not inside anything.
func _room_section() -> void:
	var kinds: Array = Belongings.kinds()
	var handling = scene.handling
	var spots := func(at: Vector3, turn: float) -> Array:
		scene.player.position = at
		scene.player.rotation.y = turn
		await ticks(20)
		var out := []
		for kind: String in kinds: out.append(PutSpot.find(scene, handling.loose.shape_of(kind), handling._lying(kind, 0)))
		return out
	var free := func(found: Array) -> bool:
		var space: PhysicsDirectSpaceState3D = scene.get_world_3d().direct_space_state
		for i in kinds.size():
			if found[i] == null: continue
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape = handling.loose.shape_of(kinds[i])
			query.transform = found[i]
			query.exclude = [scene.player.get_rid()] as Array[RID]
			if not space.intersect_shape(query, 1).is_empty(): return false
		return true
	var before := func(found: Array) -> bool:
		return found.all(func(t: Variant) -> bool: return t != null and (scene.player.global_basis.inverse() * (t.origin - scene.player.global_position)).z < -0.6)
	var seen := func(found: Array) -> bool:
		return found.all(func(t: Variant) -> bool: return PutSpot._seen(scene, t.origin) and not scene.camera.is_position_behind(t.origin))
	var was: bool = scene.view.third_person()
	if not was: _press(Controls.TOGGLE_VIEW)
	await ticks(40)
	scene.camera.rotation.x = -0.25
	var open: Array = await spots.call(Vector3(0, 0.95, 3), 0.0)
	check(before.call(open) and seen.call(open) and free.call(open), "in third person every kind is put in front of the character, where the camera sees it past them")
	_press(Controls.SWAP_SHOULDER)
	await ticks(40)
	open = await spots.call(Vector3(0, 0.95, 3), 0.0)
	check(before.call(open) and seen.call(open), "and past the other shoulder too")
	_press(Controls.SWAP_SHOULDER)
	_press(Controls.TOGGLE_VIEW)
	await ticks(40)
	open = await spots.call(Vector3(0, 0.95, 3), 0.0)
	check(before.call(open) and free.call(open), "in first person as well")
	if was: _press(Controls.TOGGLE_VIEW)
	await ticks(40)
	# close against the slate, against the bank of the mound and all round the station: nothing ends inside something
	var clear := true
	var tried := 0
	for at: Vector3 in [Vector3(0.9, 0.95, 0.4), Vector3(0, 0.95, -4.0), Vector3(3.0, 0.95, 2.0), Vector3(-1.2, 0.95, -0.6)]:
		for k in 8:
			var found: Array = await spots.call(at, TAU * k / 8.0)
			tried += found.filter(func(t: Variant) -> bool: return t != null).size()
			clear = clear and free.call(found)
	check(clear and tried > 150, "beside stones, the table and the bank nothing is put inside anything (%d places)" % tried)
	# shut in on all sides
	var wall := StaticBody3D.new()
	for k in 8:
		var side := CollisionShape3D.new()
		side.shape = BoxShape3D.new()
		side.shape.size = Vector3(1.0, 3.0, 0.2)
		side.transform = Transform3D(Basis(Vector3.UP, TAU * k / 8.0), Basis(Vector3.UP, TAU * k / 8.0) * Vector3(0, 1.0, -0.6))
		wall.add_child(side)
	wall.position = Vector3(0, 0, 3)
	scene.add_child(wall)
	scene.player.position = Vector3(0, 0.95, 3)
	await ticks(4)
	var grams := bag.grams()
	check(not handling.put_down(bag.place_of("spade"), 1) and bag.grams() == grams, "with no room the thing stays in the bag")
	wall.queue_free()
	await ticks(4)
	scene.player.rotation.y = 0.0
	scene.camera.rotation.x = 0.0
	await ticks(20)

func _throwing_section() -> void:
	var known: Array = scene.handling.loose.ids()
	_press(Controls.QUICK_1)
	var flying: Array = scene.handling.loose.ids().filter(func(id: String) -> bool: return not id in known)
	check(flying.size() == 1 and bag.count("stone") == 0, "a quick slot's key throws the thing")
	if flying.size() == 1:
		var from: Vector3 = scene.handling.loose.body(flying[0]).global_position
		await ticks(25)
		check(scene.handling.loose.body(flying[0]).global_position.z < from.z - 2.0, "and it flies ahead")
	_press(Controls.QUICK_1)
	check(bag.quick()[0] == "stone" and scene.handling.loose.ids().size() == known.size() + flying.size(), "with none left the slot stays and nothing comes out of it")

func _tools_section() -> void:
	check(scene.handling.held.kind == "", "the hand is empty at first")
	check(scene.handling.take("lantern") and scene.handling.held.kind == "lantern" and scene.handling.held.flame().is_finite() and scene.hud.tools.tool.kind == "lantern", "the lantern goes into the hand, gives light and stands on the display")
	await ticks(3)
	check(scene.handling.held.flame().distance_to(scene.avatar.chest()) < 1.6, "its light is where the hand is")
	check(scene.handling.put_down(bag.place_of("lantern"), 1) and scene.handling.held.kind == "" and bag.hand() == "", "set down, it is in the hand no more")
	check(not scene.handling.take("lantern"), "and cannot be held from afar")
	scene.handling.soon.now()
	var id: String = scene.handling.loose.ids().filter(func(one: String) -> bool: return bag.thing(one).kind == "lantern")[0]
	check(scene.handling.loose.body(id).find_child("lamp", true, false) != null, "it goes on giving light where it stands")
	bag.pick_up(id)
	scene.handling.loose.refresh(id)

## Before the eyes a tool covers nothing of the display, whatever the lens and the shape of the window. (The spade's blade may cross the
## upper row while he works; at rest it does not.)
func _clear_section() -> void:
	var was: bool = scene.view.third_person()
	if was: _press(Controls.TOGGLE_VIEW)
	await ticks(60)
	scene.handling.take("lantern")
	var size := root.size
	var lens: float = scene.camera.fov
	var covered := []
	for shape: Vector2i in [Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1024, 768), Vector2i(2560, 1080)]:
		root.size = shape
		for degrees: float in [55.0, 75.0, 95.0]:
			scene.fx.feel.set_base_fov(degrees)
			await ticks(90)
			for i in 2: await process_frame
			var seen := _on_screen(scene.handling.held._near)
			for part: Control in [scene.hud.level, scene.hud.gauge, scene.hud._slot_row, scene.hud.tools, scene.hud.toasts, scene.hud.prompts, scene.hud.reticle]:
				if part == scene.hud.reticle:
					if seen.has_point(root.get_visible_rect().get_center()): covered.append([shape, degrees, "reticle"])
				elif part.is_visible_in_tree() and part.get_global_rect().has_area() and seen.intersects(part.get_global_rect()): covered.append([shape, degrees, part.name, seen, part.get_global_rect()])
	check(covered.is_empty(), "the lantern before the eyes covers nothing of the display %s" % str(covered.slice(0, 2)))
	root.size = size
	scene.fx.feel.set_base_fov(lens)
	scene.handling.take("")
	if was: _press(Controls.TOGGLE_VIEW)
	await ticks(60)

func _on_screen(shown: Node3D) -> Rect2:
	var out := Rect2()
	for mesh in shown.get_children():
		if not mesh is MeshInstance3D: continue
		for corner in 8:
			var at: Vector2 = scene.camera.unproject_position(mesh.global_transform * mesh.mesh.get_aabb().get_endpoint(corner))
			out = Rect2(at, Vector2.ZERO) if out == Rect2() else out.expand(at)
	return out

## With his face to the camera he takes the lantern: he stays so while he stands, and then turns to where he walks, as always.
func _turning_section() -> void:
	scene.player.position = Vector3(0, 0.95, 5)
	scene.player.rotation.y = 0.0
	scene.avatar.start_afresh()
	await ticks(10)
	scene.player.rotation.y = PI
	await ticks(30)
	var off := func() -> float: return absf(wrapf(scene.avatar.motion.Heading - rad_to_deg(scene.player.rotation.y), -180.0, 180.0))
	check(off.call() > 150.0, "standing he may face the camera (%.0f)" % off.call())
	scene.handling.take("lantern")
	await ticks(40)
	check(off.call() > 150.0, "taking the lantern does not turn him by itself (%.0f)" % off.call())
	# to the side: without a mouse no key moves him here, so he is moved from outside
	scene.recoil = Vector3(4, 0, 0)
	await ticks(20)
	var walks := func() -> float: return absf(wrapf(scene.avatar.motion.Heading + 90.0, -180.0, 180.0))
	check(walks.call() < 25.0, "when he walks he turns at once to where he walks (%.0f)" % walks.call())
	scene.handling.take("")
	scene.player.rotation.y = 0.0
	await ticks(100)

func _digging_section() -> void:
	_press(Controls.TOOL_CUT)
	check(scene.handling.held.kind == "spade", "the digging key takes the spade into the hand")
	var cell := Vector3i(7, 2, 10)
	scene.model.mana = 100
	var cut: Dictionary = scene._work(cell, false, true)
	check(cut.status == "ok" and bag.count("earth") == 1, "what is dug out is earth in the bag")
	check(scene._work(cell, true, true).status == "ok" and bag.count("earth") == 0 and scene.terrain.is_solid(cell), "and filling takes it out again")
	check(scene._work(Vector3i(7, 2, 11), true, true).status != "ok", "without earth nothing is filled")
	await _digging_on()
	await _waiting_section()
	_press(Controls.TOOL_CUT)

## The back of a hole can be dug from the same place. When the hole is too deep for that, the words say to step closer.
func _digging_on() -> void:
	var free: Array[RID] = [scene.player.get_rid()]
	var there := Vector3(0.2, scene._ground_height(Vector3(0.2, 9, -6.2), free, 0.0), -6.2)
	scene.player.position = Vector3(0, scene._ground_height(Vector3(0, 9, -4.4), free, 0.0) + 0.95, -4.4)
	for i in 30:
		var way: Vector3 = there - scene.camera.global_position
		scene.player.rotation.y = atan2(-way.x, -way.z)
		scene.camera.rotation.x = atan2(way.y, Vector2(way.x, way.z).length())
		await ticks(1)
	check(not scene.terrain_hit.is_empty(), "the spade has ground under the crosshair")
	scene.cast_requested = true
	await ticks(16)
	_spade_in_both_hands()
	await ticks(30)
	for i in 2:
		scene.cast_requested = true
		await ticks(46)
	check(bag.count("earth") == 3, "three digs follow each other from one place (%d)" % bag.count("earth"))
	check(scene.terrain_hit.is_empty() and scene._no_ground() == "spade_too_far", "then the ground is too far off, and the hint says to step closer")
	scene.camera.rotation.x = 1.2
	await ticks(4)
	check(scene._no_ground() == "spade_no_ground", "towards the sky it asks for open ground")
	scene.camera.rotation.x = 0.0

## The earth goes when the blade is in it. What was decided is safe before that: in a save, and after a reset.
func _waiting_section() -> void:
	var told: Array = []
	var hear := func(cells: Array) -> void: told.append_array(cells)
	scene.terrain.changed.connect(hear)
	scene.model.mana = 100
	scene.player.position = Vector3(1.2, scene._ground_height(Vector3(1.2, 9, -4.4), [scene.player.get_rid()] as Array[RID], 0.0) + 0.95, -4.4)
	scene.camera.rotation.x = -0.9
	scene.player.rotation.y = 0.0
	await ticks(20)
	var before: Dictionary = scene._capture_world()
	var edits: int = scene.terrain.edit_count()
	scene.cast_requested = true
	await ticks(1)
	check(scene.terrain.edit_count() == edits + 1 and told.is_empty(), "a dig is decided at once, and the ground is still to be seen")
	scene.cast_requested = true
	await ticks(3)
	check(scene.terrain.edit_count() == edits + 1, "the next one waits for it")
	scene.cast_requested = false
	await ticks(int(Rules.DIG_SECONDS * 60))
	check(told.size() == 1, "when the blade is in, the earth is out")
	var stones := bag.rows().size()
	scene.cast_requested = true
	await ticks(1)
	scene.handling.put_down(bag.place_of("spade"), 1)
	var saved: Dictionary = scene._capture_world()
	check(told.size() == 2 and saved.terrain == scene.terrain.export_json() and saved.lab.places.size() == scene.handling.loose.ids().filter(func(id: String) -> bool: return not bag.thing(id).rooted).size(), "a save in between has the hole and the place of the thing, and shows them")
	check(bag.things().keys().all(func(id: String) -> bool: return scene.handling.loose.body(id) != null) and stones == bag.rows().size() + 1, "nothing is without its body")
	scene.handling.take("lantern")
	scene.handling.put_down(bag.place_of("lantern"), 1)
	check(scene._restore_world(saved), "a load in between opens")
	bag = scene.model.belongings
	await ticks(40)
	check(scene.handling.held.kind == "" and bag.count("lantern") == 1 and scene.handling.carrying.laying.is_empty() and bag.things().size() == scene.handling.loose.ids().size() and not scene.terrain.held_back, "and is what was saved, with nothing left over")
	scene._restore_world(before)
	bag = scene.model.belongings
	await _ending_section(before)
	await _flying_section()
	scene._restore_world(before)
	bag = scene.model.belongings
	scene.terrain.changed.disconnect(hear)

func _dig_and_put() -> void:
	scene.handling.take("spade")
	scene.tool = "cut"
	scene.model.mana = 100
	scene.player.position = Vector3(1.2, scene._ground_height(Vector3(1.2, 9, -4.4), [scene.player.get_rid()] as Array[RID], 0.0) + 0.95, -4.4)
	scene.camera.rotation.x = -0.9
	scene.player.rotation.y = 0.0
	await ticks(20)
	scene.cast_requested = true
	await ticks(1)
	check(scene.terrain.held_back, "a deed waits to be seen")

## A reset and the end of the game in the middle of a deed.
func _ending_section(before: Dictionary) -> void:
	await _dig_and_put()
	scene._reset()
	bag = scene.model.belongings
	await ticks(40)
	check(scene.terrain.edit_count() == 0 and not scene.terrain.held_back and bag.count("earth") == 0 and bag.things().size() == scene.handling.loose.ids().size() and scene.handling.held.kind == "", "a reset in between leaves nothing of it behind")
	await _dig_and_put()
	scene.handling.put_down(bag.place_of("lantern"), 1)
	scene.cast_requested = false
	var text: String = scene.terrain.export_json()
	check(scene._save(), "it is saved while a thing is on its way down")
	# the same file in a game that has only just begun
	var other = World.instantiate()
	other.requested_backend = "handmade"
	var apart := SubViewport.new()
	apart.own_world_3d = true
	# not within a physics step, where the ground has no place yet
	await process_frame
	root.add_child(apart)
	apart.add_child(other)
	await ticks(4)
	check(other._load() and other.terrain.export_json() == text and other.terrain.edit_count() == 1 and other.model.belongings.count("earth") == 1, "who leaves then finds the hole and the earth again")
	var there: Array = other.handling.loose.ids().filter(func(id: String) -> bool: return other.model.belongings.thing(id).kind == "lantern")
	check(there.size() == 1 and other.model.belongings.count("lantern") == 0 and other.handling.loose.body(there[0]).global_position.distance_to(scene.handling.loose.body(there[0]).global_position) < 0.4, "and the lantern where he put it")
	apart.free()
	await ticks(2)
	scene._restore_world(before)
	bag = scene.model.belongings

## With reduced effects no earth flies.
func _flying_section() -> void:
	var fx = scene.fx
	fx.clear()
	await _dig_and_put()
	await ticks(15)
	for i in 3: await process_frame
	var load_on_it: Node3D = scene.handling.held._seen.get_child(-1)
	check(fx.dust.live(fx.clock) > 15 and load_on_it.visible, "clods and dust fly, and there is earth on the blade")
	check(not scene.terrain.held_back and not scene.target_marker.visible, "no mark lies over it")
	await ticks(60)
	check(not load_on_it.visible and scene.target_marker.visible, "neither stays so")
	var was: bool = fx.limiter.reduce
	fx.limiter.reduce = true
	fx.clear()
	await _dig_and_put()
	await ticks(15)
	check(fx.dust.live(fx.clock) == 0 and not load_on_it.visible, "with reduced effects there is none of it")
	fx.limiter.reduce = was
	await ticks(30)

func _spade_in_both_hands() -> void:
	var spade: Node3D = scene.handling.held._seen
	var along: Vector3 = spade.global_basis.y.normalized()
	var off := func(side: int) -> float: return (scene.avatar.hand(side) - spade.global_position).slide(along).length()
	check(off.call(1) < 0.06 and off.call(-1) < 0.12, "he digs with both hands on the shaft (%.2f, %.2f m beside it)" % [off.call(1), off.call(-1)])
	check(along.y > 0.2, "and the blade points into the ground (%.2f)" % along.y)

func _wheel_section() -> void:
	var event := Controls.action_event(Controls.TOOL_WHEEL)
	scene._input(event)
	check(scene.tool_wheel.is_open() and is_equal_approx(Engine.time_scale, Rules.WHEEL_TIME), "the held key opens the wheel and time runs slower")
	var move := InputEventMouseMotion.new()
	move.screen_relative = Vector2(60, 40)
	scene._input(move)
	var meant: String = scene.hud.wheel.chosen()
	check(meant == "spade" or meant == "lantern", "the mouse points at a tool")
	var up: InputEvent = event.duplicate()
	up.pressed = false
	scene._input(up)
	check(not scene.tool_wheel.is_open() and Engine.time_scale == 1.0 and scene.handling.in_hand() == meant, "letting go takes it, and time runs on")
	scene.handling.take("")

func _page_section() -> void:
	for id in ["wild_stone_2", "wild_stone_3", "wild_slate_1", "wild_herb_1"]:
		bag.pick_up(id)
		scene.handling.loose.refresh(id)
	var page := BagPage.new()
	page.tokens = Tokens.new()
	page.world = scene
	page.size = Vector2(1190, 560)
	root.add_child(page)
	page.build()
	page.shown()
	await process_frame
	check(page.cells.size() == bag.rows().size() and page.first == page.cells[0], "the bag page shows every place and starts at the first")
	page.show_category("tools")
	check(page.cells.map(func(c: Control) -> String: return c.kind) == ["spade", "lantern"], "a category shows only its kinds")
	page.show_category("all")
	var stones := bag.place_of("stone")
	page._choose(stones)
	page.detail.set_amount(99)
	check(page.detail.amount == 2, "no more can be chosen than there is")
	page.detail.set_amount(1)
	page.detail._split.pressed.emit()
	check(bag.count("stone") == 2 and bag.rows().filter(func(r: Dictionary) -> bool: return r.kind == "stone").size() == 2 and page.cells.size() == bag.rows().size(), "splitting makes a second place, of the same stones")
	var places := range(bag.rows().size()).filter(func(i: int) -> bool: return bag.rows()[i].kind == "stone")
	page._move(places[1], places[0])
	check(bag.rows().filter(func(r: Dictionary) -> bool: return r.kind == "stone").size() == 1, "drawing one onto the other joins them")
	page._choose(bag.place_of("slate"))
	page._set_quick(1)
	check(bag.quick()[1] == "slate" and scene.hud.tools.quick[1].kind == "slate", "a thing is put on a quick slot, and the display shows it")
	check(not bag.knows("slate") and page.detail._about.text.contains(Text.t("bag_read_it")), "what was never read closely says so")
	scene.inspect.start("wild_slate_2", "cool")
	scene.inspect.drop()
	page.refresh()
	check(bag.knows("slate") and not page.detail._about.text.contains(Text.t("bag_read_it")), "reading one closely fills it in")
	var then: Array[Callable] = []
	page.left_for.connect(func(what: Callable) -> void: then.append(what))
	page.detail._down.pressed.emit()
	check(then.size() == 1 and bag.count("slate") == 1, "putting down leaves the page first")
	page.queue_free()
	await process_frame
	then[0].call()
	await ticks(40)
	check(bag.count("slate") == 0, "and is then done in the world")

func _save_section() -> void:
	scene.handling.take("lantern")
	var data: Dictionary = scene._capture_state()
	var stone: String = scene.handling.loose.ids().filter(func(id: String) -> bool: return bag.thing(id).kind == "slate" and not bag.thing(id).rooted and not id.begins_with("wild"))[0]
	var at: Vector3 = scene.handling.loose.body(stone).global_position
	data.belongings.bag.append({"kind": "moon_flute", "count": 2, "tune": "low"})
	var rows := bag.rows().size()
	bag.pick_up("wild_branch_1")
	check(scene._restore_state(data), "a save with a thing this version does not know opens")
	bag = scene.model.belongings
	check(bag.rows().size() == rows + 1 and bag.rows()[-1].kind == "" and bag.count("branch") == 0, "it is shown as unknown, beside everything that was there")
	check(scene._capture_state().belongings.bag[-1].get("tune") == "low", "and is written again as it was")
	check(scene.handling.held.kind == "lantern" and scene.handling.loose.body(stone).global_position.distance_to(at) < 0.05, "the tool is in the hand again and what was put down lies where it lay")
	check(scene.handling.loose.body("wild_stone_1") == null and scene.handling.loose.body("wild_branch_1") != null, "what was taken stays taken, what was not is there")
	var old: Dictionary = data.duplicate(true)
	old.version = 3
	for key in ["belongings", "places"]: old.erase(key)
	check(scene._restore_state(old) and scene.model.belongings.rows().size() == 2, "a save from before there was a bag opens with the starting bag")
	data.belongings = "nothing"
	check(not scene._restore_state(data) and scene.last_load_error == "belongings_refused", "a broken bag is refused by name")
