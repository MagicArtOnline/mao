extends Node
## Makes a world while a loading screen shows how far it is: the scene from disk on another thread, then one building step a frame, then
## the land around the player, then a warm-up of everything a spell draws. The world's time does not run meanwhile: the tree is paused
## when "finished" comes. shell.gd owns the
## result; when loading is broken off, freeing this node is enough.
const WarmUp = preload("res://shell/warm_up.gd")
const SaveFiles = preload("res://scripts/save_files.gd")
const Person = preload("res://body/person.gd")
const CharacterView = preload("res://body/figure/CharacterView.cs")
const SCENE := "res://scenes/world.tscn"
## About how long each part takes compared with the others (measured once, headless, in milliseconds): only the bar's pace hangs on it.
const WEIGHTS := {"load_open": 700, "load_sky": 50, "load_site": 150, "load_land": 3000, "load_things": 100, "load_player": 1500, "load_effects": 100, "load_screen": 200, "load_save": 100, "load_settle": 4000, "load_warm": 1500}
## Milliseconds a frame the land may use while nobody plays.
const LAND_BUDGET := 12.0
## Seconds until a slow machine starts to play in the coarse picture of the land, the finer one then comes during play; and until play starts
## whatever is missing: the land holds the player as long as there is no ground.
const COARSE_ENOUGH_AFTER := 20.0
const SETTLE_LIMIT := 60.0
const COARSE_PICTURE := 0.1
## The physics engine takes new ground in with its next step; only then can the ground be asked for its height.
const PHYSICS_FRAMES := 2

signal progress(share: float, step: String)
## world is null when the scene could not be opened; load_error is the reason a save was refused ("" when it was not).
signal finished(world: Node3D, load_error: String)

var _done := 0.0
var _all := 0.0

## host: the node the world becomes a child of. resume: take over the save. person: who the player is in a new world (body/person.gd).
func start(host: Node, resume: bool, prepare: Callable = Callable(), person: String = Person.last()) -> void:
	# made on other threads meanwhile, so nothing waits for it later
	if resume: person = SaveFiles.person()
	if Person.refusal(person) != "": person = Person.DEFAULT
	CharacterView.Prepare(person)
	for key in WEIGHTS: _all += WEIGHTS[key] if resume or key != "load_save" else 0
	var scene: PackedScene = await _open()
	if scene == null:
		finished.emit(null, "")
		return
	var world: Node3D = scene.instantiate()
	world.staged = true
	world.person = person
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	host.add_child(world)
	await _build(world)
	if prepare.is_valid(): prepare.call(world)
	var refused := ""
	if resume:
		_tell("load_save", 0.0)
		await _frame()
		if not world._load(): refused = world.last_load_error
		_count("load_save")
		if refused != "":
			finished.emit(world, refused)
			return
	await _settle(world)
	await _warm(world)
	finished.emit(world, refused)

## The threaded load leaves a few empty objects of the engine behind that Godot 4.8 warns about on exit ("ObjectDB instances were leaked");
## the same happens without any code of the game, and a plain load, which has none, would freeze the window.
func _open() -> PackedScene:
	_tell("load_open", 0.0)
	if ResourceLoader.load_threaded_request(SCENE) != OK: return null
	var share := []
	while true:
		match ResourceLoader.load_threaded_get_status(SCENE, share):
			ResourceLoader.THREAD_LOAD_IN_PROGRESS: _tell("load_open", share[0])
			ResourceLoader.THREAD_LOAD_LOADED: break
			_: return null
		await _frame()
	_count("load_open")
	return ResourceLoader.load_threaded_get(SCENE)

func _build(world: Node3D) -> void:
	var steps: Array = world.build_steps()
	var of_key := {}
	for step in steps: of_key[step[0]] = of_key.get(step[0], 0) + 1
	for step in steps:
		_tell(step[0], 0.0)
		await _frame()
		while step[0] == "load_player" and not CharacterView.Prepared(world.person): await _frame()
		step[1].call()
		_count(step[0], of_key[step[0]])
	for i in PHYSICS_FRAMES: await get_tree().physics_frame
	world.begin()
	get_tree().paused = true

## Waits for the land where the player stands. It alone runs while the tree is paused.
func _settle(world: Node3D) -> void:
	if world.open_land != null:
		var stream: Node3D = world.open_land.stream
		var budget: float = stream.Budget
		var began := Time.get_ticks_msec()
		stream.process_mode = Node.PROCESS_MODE_ALWAYS
		stream.Budget = LAND_BUDGET
		while world.open_land.hold(world.player, world.camera) or not stream.Settled():
			var waited := (Time.get_ticks_msec() - began) / 1000.0
			if waited > SETTLE_LIMIT or (waited > COARSE_ENOUGH_AFTER and stream.Arrived() >= COARSE_PICTURE and not world.open_land.hold(world.player, world.camera)): break
			_tell("load_settle", stream.Arrived())
			await _frame()
		stream.Budget = budget
		stream.process_mode = Node.PROCESS_MODE_INHERIT
	_count("load_settle")

func _warm(world: Node3D) -> void:
	_tell("load_warm", 0.0)
	world.fx.process_mode = Node.PROCESS_MODE_ALWAYS
	await WarmUp.run(world, get_tree(), func(share: float) -> void: _tell("load_warm", share))
	world.fx.process_mode = Node.PROCESS_MODE_INHERIT
	_count("load_warm")

func _frame() -> void:
	await get_tree().process_frame

func _tell(key: String, share: float) -> void:
	progress.emit((_done + WEIGHTS[key] * share) / _all, key)

func _count(key: String, pieces: int = 1) -> void:
	_done += WEIGHTS[key] / float(pieces)
	progress.emit(_done / _all, key)
