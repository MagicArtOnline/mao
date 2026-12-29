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
	await _throwing_section()
	await _tools_section()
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
	_press(Controls.GATHER)
	check(bag.count("stone") == 1 and scene.handling.loose.body("wild_stone_1") == null and not scene.bodies.has("wild_stone_1") and bag.quick()[0] == "stone",
		"the key takes it: into the bag, out of the world, and ready on the first quick slot")
	check(scene.hud.gains.get_child_count() == 0 and scene.handling._flights.size() == 1, "it is on its way first")
	for i in 90: await process_frame
	await create_timer(0.7).timeout
	check(scene.handling._flights.is_empty() and scene.hud.gains.get_child_count() == 1, "then a note says what came")
	await _go_to("wild_clay_1")
	_press(Controls.GATHER)
	check(bag.count("clay") == 1 and bag.thing("wild_clay_1").count == 5 and scene.handling.loose.body("wild_clay_1") != null, "clay is taken a handful at a time and the bank stays")

func _putting_section() -> void:
	scene.player.position = Vector3(0, 0.95, 3)
	scene.player.rotation.y = 0
	await ticks(3)
	var weight := bag.grams()
	check(scene.handling.put_down(bag.place_of("clay"), 1) and bag.grams() == weight - 800, "putting down takes the weight out of the bag")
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
	var id: String = scene.handling.loose.ids().filter(func(one: String) -> bool: return bag.thing(one).kind == "lantern")[0]
	check(scene.handling.loose.body(id).find_child("lamp", true, false) != null, "it goes on giving light where it stands")
	bag.pick_up(id)
	scene.handling.loose.refresh(id)

func _digging_section() -> void:
	_press(Controls.TOOL_CUT)
	check(scene.handling.held.kind == "spade", "the digging key takes the spade into the hand")
	var cell := Vector3i(7, 2, 10)
	scene.model.mana = 100
	var cut: Dictionary = scene._work(cell, false, true)
	check(cut.status == "ok" and bag.count("earth") == 1, "what is dug out is earth in the bag")
	check(scene._work(cell, true, true).status == "ok" and bag.count("earth") == 0 and scene.terrain.is_solid(cell), "and filling takes it out again")
	check(scene._work(Vector3i(7, 2, 11), true, true).status != "ok", "without earth nothing is filled")
	_press(Controls.TOOL_CUT)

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
