extends SceneTree
## Walking, running, jumping and lab flight (scripts/mover.gd), moved through the real scene's physics.
const World = preload("res://scenes/world.tscn")
const Mover = preload("res://scripts/mover.gd")
const Controls = preload("res://scripts/controls.gd")
const DELTA := 1.0 / 60.0
const START := Vector3(0, 0.95, 2)
var checks := 0
var failures := 0
var scene
var body: CharacterBody3D

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func stand() -> void:
	body.transform = Transform3D(Basis.IDENTITY, START)
	scene.mover.set_flying(body, false)
	await go(Vector3.ZERO, 0.2)

## Holds wish for a while, looking up or down by pitch; returns the highest point of the body reached.
func go(wish: Vector3, seconds: float, pitch := 0.0, run := false) -> float:
	var top := body.position.y
	for i in roundi(seconds / DELTA):
		await physics_frame
		scene.mover.step(body, body.basis * Basis(Vector3.RIGHT, pitch), wish, run, Vector3.ZERO, DELTA)
		top = maxf(top, body.position.y)
	return top

## The edges he walks over by himself, and those he does not (scripts/steps.gd). Every edge is a metre ahead of the start.
func _steps(rest: float) -> void:
	var forward := Vector3(0, 0, -1)
	var kerb := func(high: float) -> StaticBody3D: return scene._box(Vector3(3, high, 2), Vector3(0, high / 2.0, 0), Color.WHITE)
	for high: float in [0.1, 0.18, 0.25]:
		var block: StaticBody3D = kerb.call(high)
		for run: bool in [false, true]:
			await stand()
			var speed := Mover.RUN_SPEED if run else Mover.WALK_SPEED
			var way := await _watch(forward, 1.8 / speed, run)
			check(absf(START.z - body.position.z - 1.8) < 0.12 and absf(body.position.y - rest - high) < 0.02, "%s, he goes up %.2f m and keeps his speed" % ["running" if run else "walking", high])
			check(way.flew == 0 and way.back < 0.01, "without leaving the ground or sinking back")
			way = await _watch(forward, 2.2 / speed, run)
			check(absf(body.position.y - rest) < 0.02 and way.flew == 0, "and down on the other side on his feet (%d steps in the air)" % way.flew)
		block.free()

	var kerb_block: StaticBody3D = kerb.call(0.25)
	await stand()
	while body.position.y < rest + 0.03: await go(forward, DELTA)
	var half := body.position.y
	await go(Vector3.ZERO, 0.5)
	check(body.is_on_floor() and absf(body.position.y - half) < 0.03, "stopped half way over the edge he stands")
	kerb_block.free()

	var high_block: StaticBody3D = kerb.call(0.30)
	await stand()
	await go(forward, 0.8)
	check(body.position.y < rest + 0.02 and body.position.z > 1.2, "0.30 m stays closed")
	high_block.free()

	var under: StaticBody3D = kerb.call(0.2)
	var ceiling: StaticBody3D = scene._box(Vector3(3, 0.2, 2), Vector3(0, 1.95, 0), Color.WHITE)
	await stand()
	var kept := await _watch(forward, 0.8, true)
	check(body.position.y < rest + 0.02 and body.position.z > 1.2 and kept.flew == 0, "where he does not fit under the ceiling he stays below")
	ceiling.position.y += 0.2
	await stand()
	await go(forward, 0.4)
	check(absf(body.position.y - rest - 0.2) < 0.02, "and where he fits he goes in")
	ceiling.free()
	under.free()

	var stairs: Array[StaticBody3D] = []
	for i in 5: stairs.append(scene._box(Vector3(3, 0.18 * (i + 1), 0.28), Vector3(0, 0.09 * (i + 1), 0.9 - 0.28 * i), Color.WHITE))
	stairs.append(scene._box(Vector3(3, 0.9, 1.5), Vector3(0, 0.45, 0.9 - 0.28 * 4.5 - 0.75), Color.WHITE))
	await stand()
	var climbed := await _watch(forward, 0.65)
	check(absf(body.position.y - rest - 0.9) < 0.02 and climbed.flew == 0 and climbed.back < 0.01, "stairs, one after the other")
	check(climbed.most < 0.12, "never a whole stair at once (%.2f m)" % climbed.most)
	climbed = await _watch(-forward, 0.65)
	check(absf(body.position.y - rest) < 0.02 and climbed.flew == 0, "and down again")
	check(climbed.eye < 0.05, "the camera takes them as a slope in %s person (%.3f m)" % ["third" if scene.view.third_person() else "first", climbed.eye])
	scene.view.toggle()
	await _watch(Vector3.ZERO, 1.0)
	climbed = await _watch(forward, 0.65)
	check(climbed.eye < 0.05, "and in %s person (%.3f m)" % ["third" if scene.view.third_person() else "first", climbed.eye])
	scene.view.toggle()
	for stair in stairs: stair.free()

	var loose := RigidBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(1, 0.2, 1)
	loose.add_child(shape)
	loose.freeze = true
	scene.add_child(loose)
	loose.position = Vector3(0, 0.1, 0.5)
	await stand()
	await go(forward, 0.5)
	check(body.position.y < rest + 0.02, "a loose thing is not a stair")
	loose.free()

	var hill: StaticBody3D = scene._box(Vector3(3, 0.4, 4), Vector3(0, 0.9, -0.3), Color.WHITE)
	hill.rotation.x = deg_to_rad(55)
	await stand()
	await go(forward, 0.8)
	check(body.position.y < rest + 0.1, "steep ground stays closed")
	hill.free()

## Like go(), and tells how many steps he had no ground under him, how far he sank back the most he rose in one step and the most the camera did.
func _watch(wish: Vector3, seconds: float, run := false) -> Dictionary:
	var seen := {"flew": 0, "back": 0.0, "most": 0.0, "eye": 0.0}
	for i in roundi(seconds / DELTA):
		var was := body.position.y
		var eye: float = scene.camera.global_position.y
		await go(wish, DELTA, 0.0, run)
		scene.view.advance(DELTA)
		if not body.is_on_floor(): seen.flew += 1
		seen.back = maxf(seen.back, was - body.position.y)
		seen.eye = maxf(seen.eye, absf(scene.camera.global_position.y - eye))
		seen.most = maxf(seen.most, body.position.y - was)
	return seen

func _run() -> void:
	scene = World.instantiate()
	scene.requested_backend = "handmade"
	root.add_child(scene)
	await physics_frame
	body = scene.player
	scene.set_physics_process(false)
	var forward := Vector3(0, 0, -1)

	await stand()
	check(body.is_on_floor(), "the player stands on the floor")
	var rest := body.position.y
	var walked := []
	for pitch in [0.0, 1.4, -1.4]:
		await stand()
		await go(forward, 0.25, pitch)
		walked.append(START.z - body.position.z)
	check(is_equal_approx(walked[0], walked[1]) and is_equal_approx(walked[0], walked[2]), "W walks equally far looking ahead, up and down")
	check(absf(walked[0] - Mover.WALK_SPEED * 0.25) < 0.05 and absf(body.position.y - rest) < 0.02, "walking keeps its speed and stays on the ground")
	await stand()
	await go(forward, 0.25, 0.0, true)
	check(START.z - body.position.z > walked[0] * 1.5, "running is faster")

	await stand()
	var top := await go(Vector3.UP, DELTA)
	top = maxf(top, await go(Vector3.ZERO, 1.2))
	check(top - rest > 1.05 and top - rest < 1.4, "a jump clears a one-metre step and not much more")
	check(body.is_on_floor() and absf(body.position.y - rest) < 0.02, "and lands again")
	await go(Vector3.UP, 0.3)
	check(body.velocity.y < Mover.JUMP_SPEED - 1.0, "holding the key does not jump again in the air")

	var block: StaticBody3D = scene._box(Vector3(2, 1, 5), Vector3(0, 0.5, -1.5), Color.WHITE)
	await stand()
	await go(forward, 0.6)
	check(body.position.y < rest + 0.05, "a one-metre step stops a walk")
	await go(forward + Vector3.UP, DELTA)
	await go(forward, 0.9)
	check(body.position.y > rest + 0.95, "and a jump gets on top of it")
	block.free()

	await _steps(rest)

	await stand()
	scene.mover.set_flying(body, true)
	await go(Vector3.ZERO, 0.5)
	check(absf(body.position.y - rest) < 0.02, "flight hovers")
	await go(forward, 0.3, 1.2)
	check(body.position.y > rest + 2.0, "in flight W goes where the view points")
	var height := body.position.y
	await go(Vector3.UP, 0.2)
	check(body.position.y > height + 1.0, "in flight jump rises")
	await go(Vector3.DOWN, 3.0)
	check(body.position.y > rest - 0.05, "flight does not pass through the ground")
	await go(Vector3.UP, 0.2)
	scene.mover.set_flying(body, false)
	await go(Vector3.ZERO, 1.5)
	check(body.is_on_floor(), "leaving flight falls back to the ground")

	var held := Controls.key_event_for(Controls.RECIPE_PUSH)
	held.shift_pressed = true
	check(Controls.pressed(held, Controls.RECIPE_PUSH), "a slot can be chosen while running")
	scene._input(Controls.action_event(Controls.TOGGLE_FLY))
	var on: bool = scene.mover.flying
	scene._reset()
	check(on and not scene.mover.flying, "F switches flight on and a reset ends it")
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(1 if failures else 0)
