extends SceneTree
## The sound system, headless (sound/): the table and its files, the buses and what the player sets, the limits of the voices, and that each
## thing that happens starts its sound at its moment and nothing else does. How it SOUNDS is measured by tools/sound and judged by ear.
const World = preload("res://scenes/world.tscn")
const Buses = preload("res://sound/buses.gd")
const Table = preload("res://sound/sound_table.gd")
const Voices = preload("res://sound/voices.gd")
const Ground = preload("res://sound/ground.gd")
const InterfaceSounds = preload("res://sound/interface_sounds.gd")
const HeatFx = preload("res://look/fx/heat_fx.gd")
const Land = preload("res://look/station/land.gd")
const ManaPlaces = preload("res://scripts/mana_places.gd")
const Mover = preload("res://scripts/mover.gd")
const OpenLand = preload("res://scripts/open_land.gd")
const LookRegistry = preload("res://look/look_registry.gd")

## A mouse cannot be captured without a window, so the way to go is set here.
class Walker extends Mover:
	var wish := Vector3.ZERO
	func step(body: CharacterBody3D, view: Basis, _wish: Vector3, _run: bool, push: Vector3, delta: float) -> void:
		super.step(body, view, wish, false, push, delta)

var checks := 0
var failures := 0
var lab
var walker := Walker.new()
var heard: Array[String] = []

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_test_table()
	_test_buses()
	await _test_voices()
	await _test_interface()
	OpenLand.forced = "closed"
	LookRegistry.forced = "station"
	lab = World.instantiate()
	lab.requested_backend = "handmade"
	root.add_child(lab)
	lab.mover = walker
	lab.workbench.auto_beat = false
	lab.sound.voices.started.connect(func(sound: String, _placed: bool) -> void: heard.append(sound))
	await _live(1.5)
	await _test_quiet_start()
	_test_ground()
	await _test_feet()
	await _test_spells()
	await _test_reading()
	await _test_things()
	await _test_items()
	await _test_breath()
	await _test_load()
	await _test_news()
	lab.queue_free()
	await process_frame
	check(_air_filter().cutoff_hz == Buses.OPEN_HZ, "the world leaves the air as it found it")
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)

func _live(seconds: float) -> void:
	await create_timer(seconds, true, true).timeout

func _count(start: String) -> int:
	return heard.filter(func(sound: String) -> bool: return sound.begins_with(start)).size()

func _air_filter() -> AudioEffectLowPassFilter:
	return AudioServer.get_bus_effect(AudioServer.get_bus_index(Buses.AIR), Buses.FILTER)

func _stand(at: Vector3) -> void:
	lab.player.global_position = at + Vector3.UP * 0.95
	lab.player.velocity = Vector3.ZERO

# ------------------------------------------------------------------ the parts

func _test_table() -> void:
	var missing: Array = []
	for sound in Table.ROWS:
		for path in Table.paths(sound):
			if not ResourceLoader.exists(path): missing.append(path)
	check(missing.is_empty(), "every sound of the table has its files %s" % [missing])
	var listed: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://sound/SOURCES.json")).files
	var used := {}
	for sound in Table.ROWS:
		for path in Table.paths(sound): used[path.get_file()] = true
	check(listed.keys().all(func(file: String) -> bool: return used.has(file)) and used.keys().all(func(file: String) -> bool: return listed.has(file)), "every file is used and has its source written down")
	check(Table.ROWS.keys().all(func(sound: String) -> bool: return Buses.PARENTS.has(Table.row(sound).bus)), "every sound has a bus")
	for ground in ["grass", "earth", "gravel", "stone", "wood", "sand", "snow", "mud", "water"]:
		if not Table.ROWS.has("step_" + ground): missing.append(ground)
	check(missing.is_empty() and Table.row("nothing").is_empty(), "every ground has its step")

func _test_buses() -> void:
	Buses.ensure()
	var count := AudioServer.bus_count
	Buses.ensure()
	check(AudioServer.bus_count == count and AudioServer.get_bus_send(AudioServer.get_bus_index(Buses.AIR)) == StringName(Buses.WORLD), "the buses are made once, and the air is part of the world")
	var full := AudioServer.get_bus_volume_db(AudioServer.get_bus_index(Buses.MAGIC))
	Buses.set_volume(Buses.MAGIC, 0.5)
	check(is_zero_approx(full) and is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(Buses.MAGIC)), linear_to_db(0.5 ** 1.7)), "half a slider is about half as loud")
	Buses.set_volume(Buses.MAGIC, 0.0)
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index(Buses.MAGIC)), "nothing is really nothing")
	Buses.set_volume(Buses.MAGIC, 1.0)
	Buses.set_mono(true)
	check(AudioServer.is_bus_effect_enabled(0, 0) and not AudioServer.is_bus_mute(AudioServer.get_bus_index(Buses.MAGIC)), "one sound for both ears can be asked for")
	Buses.set_mono(false)
	check(not AudioServer.is_bus_effect_enabled(0, 0), "and taken back")

func _test_voices() -> void:
	var voices := Voices.new(3, 2)
	root.add_child(voices)
	await process_frame
	var nodes := voices.get_child_count()
	check(voices.play_flat("ui_press") and not voices.play_flat("ui_press"), "the same sound does not start twice in one moment")
	var different := true
	for i in 12:
		var before: int = voices._last_file["ui_press"]
		voices._last.clear()
		voices._stream("ui_press")
		different = different and voices._last_file["ui_press"] != before
	check(different, "a variation never comes twice in a row")
	for sound in ["blackbird", "hut_creak", "cloth"]: voices.play(sound, Vector3.ZERO)
	check(voices.play("push", Vector3.ZERO) and voices.sounding("cloth") == 0 and voices.sounding("push") == 1, "when it is full the least important goes")
	voices.play("heat_small", Vector3.ZERO)
	voices.play("land", Vector3.ZERO)
	check(not voices.play("cloth", Vector3.ZERO), "and nothing less important comes in")
	voices.hold("fires", {"a": {"sound": "read_tone", "level": 1.0}})
	await _live(1.0)
	check(voices.level_of("a") == 1.0, "a held sound comes up")
	voices.hold("fires", {})
	await _live(0.2)
	var fading := voices.level_of("a")
	check(fading > 0.0 and fading < 1.0, "it fades when it is let go")
	await _live(1.0)
	check(voices.sounding("read_tone") == 0 and voices.level_of("a") == 0.0, "and ends")
	check(voices.get_child_count() == nodes, "playing makes no nodes")
	voices.queue_free()

func _test_interface() -> void:
	var menus := Control.new()
	root.add_child(menus)
	var sounds := InterfaceSounds.new(menus)
	root.add_child(sounds)
	var said: Array = []
	sounds.voices.started.connect(func(sound: String, _placed: bool) -> void: said.append(sound))
	var button := Button.new()
	menus.add_child(button)
	await process_frame
	button.mouse_entered.emit()
	button.pressed.emit()
	sounds.say("ui_open")
	await process_frame
	await process_frame
	check(said == ["ui_open"], "of several things in one moment only the most telling is heard %s" % [said])
	button.disabled = true
	button.mouse_entered.emit()
	await process_frame
	await process_frame
	check(said.size() == 1, "a button that does nothing says nothing")
	sounds.queue_free()
	menus.queue_free()

func _test_quiet_start() -> void:
	check(_count("land") + _count("hit_") + _count("step_") == 0, "a world that starts does not thud %s" % [heard])
	var eye: Vector3 = lab.view.eye()
	var ears: Vector3 = lab.sound.ears.global_position
	check(lab.sound.ears.is_current() and ears.distance_to(eye) <= lab.camera.global_position.distance_to(eye) + 0.01, "the ears are between the head and the camera")

func _test_ground() -> void:
	var land: RefCounted = lab.look.land
	var on := func(at: Vector2) -> String: return Ground.under(lab, Vector3(at.x, land.height(at.x, at.y), at.y))
	check(on.call(ManaPlaces.ROWS.frost.at) == "snow", "the frozen place is snow")
	var bench: Vector3 = lab.objects.bench.global_position
	check(Ground.under(lab, bench + Vector3.UP * 0.5) == "wood", "a bench is wood")
	check(Ground.under(lab, Vector3(Land.stream_x(-6.0), Land.WATER_Y - 0.2, -6.0)) == "water", "the stream is water")
	var kinds := {}
	for x in range(-24, 25, 2):
		for z in range(-30, 20, 2): kinds[on.call(Vector2(x, z))] = true
	check(kinds.has("grass") and kinds.has("earth") and kinds.keys().all(func(ground: String) -> bool: return Table.ROWS.has("step_" + ground)), "every place has a ground with a sound %s" % [kinds.keys()])

func _test_feet() -> void:
	_stand(Vector3(1, 0.0, 3))
	await _live(0.6)
	heard.clear()
	await _live(0.6)
	check(_count("step_") == 0, "who stands makes no steps")
	walker.wish = Vector3(0, 0, 1)
	await _live(2.0)
	walker.wish = Vector3.ZERO
	var steps := _count("step_")
	check(steps >= 4 and steps <= 10, "two seconds of walking are a few steps (%d)" % steps)
	await _live(0.5)
	heard.clear()
	walker.wish = Vector3.UP
	await _live(0.1)
	walker.wish = Vector3.ZERO
	await _live(1.4)
	check(_count("step_") >= 2 and _count("land") == 1, "a jump is heard leaving and landing %s" % [heard])

func _event(kind: String, status: String, more: Dictionary = {}) -> Dictionary:
	var out := {"kind": kind, "status": status, "source": Vector3(0, 1, 0), "target": Vector3(0, 1, -2), "band": "hot", "material": "wood", "energy": 20.0, "impulse": 3.0}
	out.merge(more, true)
	return out

func _test_spells() -> void:
	heard.clear()
	lab.sound.play([_event("heat", "applied")])
	check(heard.has("heat_gather") and _count("heat_large") == 0, "heat gathers first")
	await _live(HeatFx.LANDS + 0.15)
	check(_count("heat_large") == 1, "and bursts when its light lands")
	heard.clear()
	lab.sound.play([_event("heat", "applied", {"band": "cool"})])
	lab.sound.drop()
	await _live(HeatFx.LANDS + 0.15)
	check(_count("heat_small") == 0, "after a load nothing arrives that was on its way")
	heard.clear()
	lab.sound.play([_event("push", "applied")])
	check(_count("push") == 2, "a push has a front and a weight")
	heard.clear()
	lab.sound.play([_event("heat", "refused")])
	check(heard.has("refused") and _count("heat") == 0, "a refused cast sounds refused")
	lab.sound.deaf = true
	heard.clear()
	lab.sound.play([_event("push", "applied")])
	check(heard.is_empty(), "the loading screen's trial of all spells is not heard")
	lab.sound.deaf = false
	lab.fx.blaze.slots[0].id = "crate"
	var fires: Dictionary = lab.sound.spells._fires()
	lab.fx.blaze.slots[0].level = 1.0
	fires = lab.sound.spells._fires()
	check(fires.has("fire:crate") and fires["fire:crate"].bus == Buses.AIR, "what burns is heard")
	lab.fx.blaze.slots[0].level = 0.0
	check(lab.sound.spells._fires().is_empty(), "and falls silent with its flames")

func _test_reading() -> void:
	heard.clear()
	lab.inspect.start("amber", "cool")
	await _live(0.1)
	check(heard.has("read_open") and heard.has("read_tone"), "a closer look is heard")
	lab.inspect.set_process(false)
	lab.inspect.amount = 1.0
	await _live(0.1)
	var at := AudioServer.get_bus_index(Buses.AIR)
	check(_air_filter().cutoff_hz < 300.0 and AudioServer.get_bus_volume_db(at) < -30.0, "the world falls silent with its colours")
	lab.inspect.set_process(true)
	lab.inspect.drop()
	await _live(0.2)
	check(_air_filter().cutoff_hz > 10000.0 and AudioServer.get_bus_volume_db(at) > -1.0 and heard.has("read_close"), "and comes back with them")

func _test_things() -> void:
	var crate: RigidBody3D = lab.objects.crate
	await _live(1.0)
	heard.clear()
	await _live(0.5)
	check(_count("hit_") == 0, "things at rest are silent %s" % [heard])
	crate.global_position += Vector3.UP * 1.5
	await _live(1.2)
	check(_count("hit_wood") >= 1, "a crate that falls knocks like wood %s" % [heard])

func _test_items() -> void:
	heard.clear()
	var stone: RigidBody3D = lab.handling.loose.body("wild_stone_1")
	_stand(Vector3(stone.global_position.x, 0.0, stone.global_position.z + 1.0))
	await _live(0.5)
	heard.clear()
	lab.handling.gather()
	await _live(1.6)
	check(_count("take") == 1 and _count("stow") == 1 and heard.find("take") < heard.find("stow"), "a stone is taken up and goes into the bag %s" % [heard])
	heard.clear()
	lab.handling.put_down(lab.model.belongings.place_of("stone"), 1)
	await _live(0.25)
	check(_count("hit_") == 0, "nothing knocks before his hands are down %s" % [heard])
	await _live(0.8)
	check(_count("stow") == 1 and heard.count("hit_stone_soft") == 1 and _count("hit_") == 1, "and comes out again and is set down once %s" % [heard])
	heard.clear()
	lab.handling.gather()
	await _live(1.6)
	lab.handling._throw("stone", lab.model.belongings.place_of("stone"))
	await _live(1.5)
	check(_count("hit_stone") >= 1, "a thrown stone knocks where it lands %s" % [heard])

func _test_breath() -> void:
	_stand(Vector3(6, 0.0, 4))
	await _live(0.8)
	heard.clear()
	lab.cultivation.sit()
	await _live(0.5)
	check(heard.has("sit") and _count("breath_") == 1, "who sits is heard, and the breath leads %s" % [heard])
	lab.sound.spells.breath_heard = false
	await _live(0.9)
	check(lab.sound.voices.sounding("breath_in") + lab.sound.voices.sounding("breath_out") == 0, "the breath can be turned off")
	lab.sound.spells.breath_heard = true
	lab.cultivation.stand()

func _test_load() -> void:
	var told: Array = []
	lab.sound.told.connect(func(what: String) -> void: told.append(what))
	lab._log_io("save", "")
	lab._log_io("load", "damaged")
	check(told == ["save", "refused_io"], "the interface hears whether saving went well")
	lab._reset()
	await _live(0.3)
	heard.clear()
	await _live(0.4)
	check(_count("hit_") + _count("land") == 0, "a reset does not thud %s" % [heard])

func _test_news() -> void:
	var sounds := InterfaceSounds.new(root)
	root.add_child(sounds)
	sounds.adopt(lab)
	var said: Array = []
	sounds.voices.started.connect(func(sound: String, _placed: bool) -> void: said.append(sound))
	lab.hud.forget_news()
	heard.clear()
	lab.learning.awake = true
	lab.learning.did("heat", "stone")
	check(said == ["news_small"], "something found has its small sound %s" % [said])
	lab.learning.did("heat", "stone")
	check(said.size() == 1, "and only the first time")
	said.clear()
	lab.hud.discovered("land", "", "", 10, true)
	lab.hud.level_reached(2, 100)
	await _live(1.0)
	check(said == ["news_great"], "a great place sounds with its words, and the level waits for its own %s" % [said])
	await _live(4.0)
	check(said == ["news_great", "news_level"], "then the level is heard %s" % [said])
	heard.clear()
	while lab.model.growth().level == 1: lab.model.learn("land", "try_%d" % lab.model.deeds().size(), 0, "station")
	await _live(0.2)
	check(not heard.has("store_grew"), "what a level adds to the store has no second sound %s" % [heard])
	lab.learning.awake = false
	lab._reset()
	sounds.queue_free()
