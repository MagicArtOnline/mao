extends RefCounted
## Shows everything a spell can put on the screen once, behind the loading screen, so that the graphics driver has built its shaders and
## pipelines before the player sees them. Forward+ prepares most of it when a node enters the tree; the Compatibility renderer only when a thing
## is really drawn in view, so everything is really drawn. Nothing of the world's rules is touched: the events are made up and only shown.
## Full-screen effects and others that are normally hidden can join the group GROUP: they are shown for the same frames.
const GROUP := "warm_up"
const TURNS := 4
const FRAMES_PER_TURN := 3
## The effects need their time: a flame stands, a wave runs, a refusal fizzles out.
const SPELL_SECONDS := 0.9
## Compiling goes on in the background; it is done when the count stands still for this long, or never waited for longer than LIMIT.
const QUIET_SECONDS := 0.25
const LIMIT := 8.0
const COMPILES := [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]
const HOT := 400

## The parts to run one after another, each with a wait of its own: a loading screen counts them.
static func run(world: Node3D, tree: SceneTree, step: Callable) -> void:
	world.sound.deaf = true
	var camera: Camera3D = world.camera
	var view := camera.transform
	var hidden := tree.get_nodes_in_group(GROUP).filter(func(node: Node) -> bool: return world.is_ancestor_of(node) and not node.visible)
	for node in hidden: node.show()
	for id in world.objects: world._look_thermal(id, HOT)
	for turn in TURNS:
		camera.rotation = Vector3(0, TAU * turn / TURNS, 0)
		for i in FRAMES_PER_TURN: await tree.process_frame
		step.call(0.5 * (turn + 1) / TURNS)
	await _show_spells(world, tree)
	step.call(0.8)
	await _wait_for_pipelines(tree)
	step.call(1.0)
	camera.transform = view
	for node in hidden:
		if is_instance_valid(node): node.hide()
	world.fx.clear()
	world.fx.limiter.reset()
	world.fx.feel.reset()
	for id in world.objects: world._look_thermal(id, world.model.target(id).temperature)
	world._refresh_waits()
	world.sound.deaf = false

static func _show_spells(world: Node3D, tree: SceneTree) -> void:
	var id: String = world.objects.keys()[0]
	var camera: Camera3D = world.camera
	camera.look_at(world.objects[id].global_position)
	world._show_results({"reads": [{"node": "", "target": id, "absent": false}], "rows": [
		{"action": "heat", "status": "ok", "energy": 100, "cost": 0}, {"action": "push", "status": "ok", "impulse": 1.0, "cost": 0},
		{"action": "heat", "status": "refused", "code": "", "cost": 0}]}, id, -camera.global_basis.z)
	await _seconds(SPELL_SECONDS, tree)

static func _wait_for_pipelines(tree: SceneTree) -> void:
	var began := Time.get_ticks_msec()
	var quiet := began
	var before := compiled()
	while Time.get_ticks_msec() - quiet < QUIET_SECONDS * 1000.0 and Time.get_ticks_msec() - began < LIMIT * 1000.0:
		await tree.process_frame
		var now := compiled()
		if now != before: quiet = Time.get_ticks_msec()
		before = now

static func _seconds(seconds: float, tree: SceneTree) -> void:
	await tree.create_timer(seconds, true).timeout

## Pipelines the renderer has built so far (always 0 in Compatibility, which does not count them).
static func compiled() -> int:
	return COMPILES.reduce(func(sum: int, what: int) -> int: return sum + RenderingServer.get_rendering_info(what), 0)
