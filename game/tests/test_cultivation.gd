extends SceneTree
## Mana coming in from the world, headless (scripts/cultivation.gd, scripts/breath.gd, scripts/mana_places.gd): how much arrives where and
## how, every way of sitting and getting up, both ways of concentrating, the larger store and its save. How it LOOKS is for tools/screenshot.
const ViewSettings = preload("res://view/view_settings.gd")
const World = preload("res://scenes/world.tscn")
const Breath = preload("res://scripts/breath.gd")
const Controls = preload("res://scripts/controls.gd")
const Cultivation = preload("res://scripts/cultivation.gd")
const LookRegistry = preload("res://look/look_registry.gd")
const ManaPlaces = preload("res://scripts/mana_places.gd")
const Model = preload("res://adapters/magic_model.gd")
const Text = preload("res://scripts/workbench_text.gd")
const STEP := 1.0 / 60.0
## A place of the lab that is far from every strong one.
const MEADOW := Vector2(6.0, 4.0)

## The lab with a way to walk: the real one listens to the movement keys only while the mouse is captured, which no headless window can do.
class Walker extends "res://scripts/world.gd":
	var way := Vector3.ZERO
	func _wish() -> Vector3: return way

var checks := 0
var failures := 0
var lab
var sitting: Cultivation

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
	_test_breath()
	_test_places()
	for id in LookRegistry.names():
		LookRegistry.forced = id
		await _open()
		await _test_scenery(id)
		if id == LookRegistry.names()[0]:
			await _test_waiting()
			await _test_sitting()
			await _test_reading_seated()
			await _test_getting_up()
			await _test_growing()
			await _test_saving()
			await _test_pause()
		lab.queue_free()
		await process_frame
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)

func _open() -> void:
	lab = World.instantiate()
	lab.set_script(Walker)
	lab.requested_backend = "handmade"
	root.add_child(lab)
	for i in 3: await physics_frame
	lab.set_physics_process(false)
	lab.workbench.auto_beat = false
	sitting = lab.cultivation

## The lab's own physics step, by hand, so that a slow machine changes nothing.
func _live(seconds: float) -> void:
	for i in roundi(seconds / STEP):
		await physics_frame
		lab._physics_process(STEP)

## World time only, for the long stretches.
func _pass(seconds: float) -> void:
	for i in roundi(seconds / Cultivation.TICK): sitting.step(Cultivation.TICK)

func _put(at: Vector2) -> void:
	sitting.drop()
	Input.action_release(Controls.CULTIVATE)
	var skip: Array[RID] = [lab.player.get_rid()]
	lab.player.global_position = Vector3(at.x, lab._ground_height(Vector3(at.x, 9.0, at.y), skip, 0.0) + 0.95, at.y)
	lab.player.velocity = Vector3.ZERO
	lab.recoil = Vector3.ZERO
	await _live(0.4)

func _empty() -> void:
	lab.model.try_spend(lab.model.mana)
	lab._update_hud()

func _press(action: String) -> void:
	lab._input(Controls.action_event(action))

## Mana that arrives in a while at a place, from an empty store.
func _gain(at: Vector2, seconds: float, seated: bool) -> int:
	await _put(at)
	if seated: _press(Controls.CULTIVATE)
	_pass(2.0)
	_empty()
	_pass(seconds)
	return lab.model.mana

# ------------------------------------------------------------------ the rhythm and the places, without a scene

## Breathes by hand for a number of breaths, each held for some seconds in and out.
func _breathe(breath: Breath, times: int, inward: float, outward: float) -> void:
	for i in times:
		for part in [[true, inward], [false, outward]]:
			for k in roundi(part[1] / 0.1): breath.step(0.1, part[0])

func _test_breath() -> void:
	var breath := Breath.new()
	breath.begin(false)
	var turns := 0
	var was := true
	var most := 0.0
	var step := 0.0
	for i in 1205:
		var before := breath.level
		breath.step(0.1, false)
		if breath.inhaling and not was: turns += 1
		was = breath.inhaling
		most = maxf(most, breath.level)
		step = maxf(step, absf(breath.level - before))
	check(turns == 12 and most > 0.98, "left alone the breath goes by itself, six times a minute (%d in two minutes)" % turns)
	check(step < 0.06, "and never jumps (at most %.3f in a tenth of a second)" % step)
	check(not breath.steady, "the breath that goes by itself is not counted as the player's")
	for pace in [[4.0, 6.0], [5.0, 5.0], [3.0, 3.0], [6.0, 8.0]]:
		breath.begin(false)
		_breathe(breath, 3, pace[0], pace[1])
		check(breath.steady, "a pace of the player's own is a calm breath: %.0f in, %.0f out" % pace)
	breath.begin(false)
	_breathe(breath, 1, 0.2, 0.2)
	check(not breath.steady and not breath._led, "a tap changes nothing: the rhythm goes on by itself")
	_breathe(breath, 8, 0.3, 0.3)
	check(not breath.steady, "tapping quickly is not breathing")
	breath.begin(true)
	_breathe(breath, 1, 20.0, 0.1)
	check(not breath.steady and not breath._led, "holding the key without end hands the rhythm back")

func _test_places() -> void:
	check(ManaPlaces.ROWS.size() >= 2 and ManaPlaces.here(MEADOW) == {"id": "open", "reach": 0}, "there are strong places, and the meadow is not one")
	for id in ManaPlaces.ROWS:
		var row: Dictionary = ManaPlaces.ROWS[id]
		var edge: Dictionary = ManaPlaces.here(row.at + Vector2((row.full + row.reach) * 0.5, 0))
		check(ManaPlaces.here(row.at) == {"id": id, "reach": 100} and edge.reach > 0 and edge.reach < 100 and ManaPlaces.here(row.at + Vector2(row.reach, 0)).reach == 0, id + ": whole in the middle, less towards the edge, nothing outside")
		var near: Dictionary = ManaPlaces.pull(row.at + Vector2(3, 0))
		var far: Dictionary = ManaPlaces.pull(row.at + Vector2(row.felt * 0.6, 0) * (-1.0 if id == "roots" else 1.0))
		check(near.id == id and far.id == id and near.share > far.share and far.share > 0.0, id + ": its pull is felt from far off and grows on the way there")
	check(ManaPlaces.pull(Vector2(0, 1)).share > 0.0, "a pull is felt where the player starts, so the first place can be found")

# ------------------------------------------------------------------ in the lab

func _test_scenery(look_id: String) -> void:
	for id in ManaPlaces.ROWS:
		var at: Vector2 = ManaPlaces.ROWS[id].at
		var query := PhysicsRayQueryParameters3D.create(Vector3(at.x, 30, at.y), Vector3(at.x, -10, at.y))
		var hit: Dictionary = lab.get_world_3d().direct_space_state.intersect_ray(query)
		check(not hit.is_empty() and lab.strong_places.is_ancestor_of(hit.collider), "%s: something stands at %s" % [look_id, id])
		await _put(at + Vector2(0.0, 2.4))
		_press(Controls.CULTIVATE)
		await _live(1.0)
		check(sitting.seated and sitting.place.id == id and sitting.place.reach > 80, "%s: one can sit down at %s" % [look_id, id])

func _test_waiting() -> void:
	await _put(MEADOW)
	_empty()
	lab.way = Vector3.FORWARD
	await _live(1.0)
	check(sitting.posture == Model.MOVING and lab.hud.gauge._rate > 0.0, "a little mana comes in while walking, and the gauge shows it")
	lab.way = Vector3.ZERO
	await _live(2.0)
	check(sitting.posture == Model.RESTING and not sitting.seated, "standing still for a moment is rest")
	var hint: Array = sitting.prompts([])
	check(hint.size() == 1 and hint[0].text == Text.t("prompt_sit") and sitting.prompts(["x"]) == ["x"], "with an empty store and nothing else to say, sitting down is suggested")
	var rest: int = await _gain(MEADOW, 60.0, false)
	var seated: int = await _gain(MEADOW, 60.0, true)
	check(rest > 0 and seated > rest and seated < 40, "a minute in the meadow: %d at rest, %d seated" % [rest, seated])
	var gains := {}
	for id in ManaPlaces.ROWS: gains[id] = await _gain(ManaPlaces.ROWS[id].at + Vector2(0, 2.4), 12.0, true)
	check(gains.frost > gains.roots and gains.roots > seated * 12 / 60 * 2, "twelve seconds seated: %d at the shard, %d at the tree, far more than in the meadow" % [gains.frost, gains.roots])
	await _put(MEADOW)
	_empty()
	var store: int = lab.model.capacity()
	_pass(1500.0)
	check(lab.model.mana == lab.model.capacity() and lab.hud.gauge._rate == 0.0, "an empty store always fills again, stops when full, and the gauge falls still")
	_empty()
	check(lab.model.capacity() == store, "waiting and resting do not enlarge the store")

func _test_sitting() -> void:
	await _put(MEADOW)
	var eye: float = lab.camera.position.y
	lab.unsaved = false
	_pass(3.0)
	check(not lab.unsaved, "mana that comes in by itself is nothing to be asked about when leaving")
	_press(Controls.CULTIVATE)
	check(lab.unsaved, "sitting down is")
	await _live(1.2)
	check(sitting.seated and sitting.seat == 1.0 and lab.camera.position.y < eye - 0.4 and lab.hud.breath_guide.visible, "the key sits the player down: the view sinks and the breath appears")
	var low: float = lab.camera.position.y
	lab.view.place()
	check(is_equal_approx(lab.camera.position.y, low), "looking around while seated does not lift the view")
	check(sitting.prompts([]).size() == 2 and sitting.prompts([])[1].text == Text.t("prompt_stand"), "what to do is said once")
	_pass(Cultivation.HINT_SECONDS)
	check(sitting.prompts([]).is_empty(), "and then the picture is left alone")
	_press(Controls.CULTIVATE)
	await _live(0.3)
	check(sitting.seated, "the key again is a breath, not a way up")
	check(sitting.flow.strands.any(func(s) -> bool: return s.life > 0.0) or sitting.flow._next > 0.0, "mana is on its way to the player")
	_pass(5.0)
	var busy: int = sitting.flow.strands.filter(func(s) -> bool: return s.life > 0.0).size()
	check(busy > 0 and busy <= sitting.flow.strands.size(), "streams are drawn, a bounded number of them (%d)" % busy)

## The closer look (scripts/inspect.gd) and sitting go together: reading is no reason to get up, and the breath steps back for it.
func _test_reading_seated() -> void:
	await _put(MEADOW)
	_press(Controls.CULTIVATE)
	await _live(1.2)
	lab._put("crate", Transform3D(Basis.IDENTITY, lab.player.global_position - lab.player.global_basis.z * 1.3 + Vector3.DOWN * 0.4))
	await _live(0.2)
	lab.last_target = "crate"
	lab.last_contact = true
	lab._look_closely()
	lab.model.try_spend(20)
	var before: float = lab.model.mana + lab.model.remainder()
	for i in 90: await process_frame
	_pass(2.0)
	check(sitting.seated and lab.inspect.active(), "a seated player can look closely at a thing and stays seated")
	check(lab.hud.breath_guide.modulate.a < 0.5, "the breath steps back for the reading")
	check(lab.model.mana + lab.model.remainder() > before, "and mana goes on coming in")
	lab.inspect.drop()
	check(sitting.seated and lab.hud.breath_guide.modulate.a == 1.0, "when they look away the breath is there again")
	for path in ["places/frost", "places/cold_air", "places/vein", "fx/thread"]:
		check(load("res://look/%s.gdshader" % path).code.contains("drained("), path + " loses its colour with the world while a thing is read")
	lab._put("crate", lab.spawns.crate)

func _test_getting_up() -> void:
	var ends := {
		"walking": func() -> void: lab.way = Vector3.BACK,
		"jumping": func() -> void: lab.way = Vector3.UP,
		"casting": func() -> void: lab._apply_cast("amber", true, Vector3.FORWARD),
		"being pushed": func() -> void: lab.recoil = Vector3(1.5, 0, 0),
		"being shoved": func() -> void: lab.player.global_position.x += 0.4,
		"flying": func() -> void: _press(Controls.TOGGLE_FLY),
		"a reset": func() -> void: _press(Controls.RESET),
	}
	for name in ends:
		await _put(MEADOW)
		_press(Controls.CULTIVATE)
		await _live(0.2)
		var before: bool = sitting.seated
		ends[name].call()
		await _live(0.1)
		check(before and not sitting.seated, name + " ends it")
		lab.way = Vector3.ZERO
		if lab.mover.flying: _press(Controls.TOGGLE_FLY)
	await _put(MEADOW)
	_press(Controls.CULTIVATE)
	lab.player.global_position.x += 10000.0
	sitting.step(STEP)
	check(sitting.seated, "the scene moving its origin far from the lab does not count as a shove")
	await _put(MEADOW)
	await _live(1.2)
	check(sitting.seat == 0.0 and absf(lab.camera.position.y - lab.View.EYE.y) < 0.001 and not lab.hud.breath_guide.visible, "on their feet the view is as it was")
	_press(Controls.TOGGLE_FLY)
	_press(Controls.CULTIVATE)
	check(not sitting.seated, "nobody sits down in the air")
	_press(Controls.TOGGLE_FLY)

## Seconds seated until the store grows for the first time.
func _until_grown(by_hand: bool) -> float:
	_press(Controls.RESET)
	await _put(MEADOW)
	_press(Controls.CULTIVATE)
	var passed := 0.0
	while lab.model.capacity() == Model.MAX_MANA and passed < 600.0:
		if by_hand:
			if fmod(passed, 10.0) < 4.0: Input.action_press(Controls.CULTIVATE)
			else: Input.action_release(Controls.CULTIVATE)
		sitting.step(Cultivation.TICK)
		passed += Cultivation.TICK
	Input.action_release(Controls.CULTIVATE)
	return passed

func _test_growing() -> void:
	var still := await _until_grown(false)
	var by_hand := await _until_grown(true)
	check(still < 120.0 and by_hand < still, "sitting still enlarges the store after %.0f s, breathing along after %.0f s" % [still, by_hand])
	check(lab.hud.gauge.max_mana == Model.MAX_MANA + 1 and lab.hud.gauge._grow > 0.0, "the gauge shows the larger store")
	_pass(120.0)
	var more: int = lab.model.capacity()
	check(more > Model.MAX_MANA + 1 and more < Model.MAX_MANA + 6, "two more minutes bring a little more (%d)" % more)
	sitting.stand()
	_pass(60.0)
	check(lab.model.capacity() == more and lab.model.calm() == 0.0, "getting up keeps what was trained; only the calm is gone")

func _test_saving() -> void:
	var before: Dictionary = lab.model.snapshot()
	check(before.version == 6 and before.has("absorption") and lab._capture_state().version == lab.LAB_SAVE_VERSION, "a trained store is saved in magic snapshot version 6")
	var kept: Dictionary = lab._capture_world()
	var capacity: int = lab.model.capacity()
	_press(Controls.RESET)
	check(lab.model.capacity() == Model.MAX_MANA and lab.hud.gauge.max_mana == Model.MAX_MANA, "a reset starts with the untrained store")
	var file := FileAccess.open(lab.WORLD_SAVE, FileAccess.WRITE)
	file.store_var(kept, false)
	file.close()
	lab._load()
	check(lab.last_load_error == "" and lab.model.snapshot() == before and lab.hud.gauge.max_mana == capacity, "a load brings back the store, the training and the parts of a mana")
	var broken: Dictionary = kept.duplicate(true)
	broken.lab.model.absorption = {"capacity": 100000}
	file = FileAccess.open(lab.WORLD_SAVE, FileAccess.WRITE)
	file.store_var(broken, false)
	file.close()
	lab._load()
	check(lab.last_load_error != "" and lab.model.snapshot() == before, "a save with an impossible store is refused and changes nothing")

func _test_pause() -> void:
	await _put(MEADOW)
	_press(Controls.CULTIVATE)
	_empty()
	lab.set_physics_process(true)
	paused = true
	var before: Dictionary = lab.model.snapshot()
	for i in 40: await physics_frame
	check(lab.model.snapshot() == before, "nothing comes in while the game is paused")
	paused = false
	for i in 40: await physics_frame
	check(lab.model.snapshot() != before, "and it goes on afterwards")
	lab.set_physics_process(false)
