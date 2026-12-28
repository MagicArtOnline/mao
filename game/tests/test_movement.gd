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
