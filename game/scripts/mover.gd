extends RefCounted
## How the player's body moves: walk, run, jump, and the lab's free flight. It turns what is held into a velocity and moves
## the body; it reads no keys and knows no spells. The numbers are lab values for getting around, not game balance.
const Steps = preload("res://scripts/steps.gd")
const WALK_SPEED := 4.0
const RUN_SPEED := 7.0
const FLY_SPEED := 9.0
const FLY_RUN_SPEED := 22.0
const GRAVITY := 9.8
## Clears a one-metre step with a little to spare.
const JUMP_SPEED := 4.9
## A jump still counts this long after walking off an edge.
const LATE_JUMP := 0.12

var flying := false
var _since_floor := INF
var _steps := Steps.new()

func set_flying(body: CharacterBody3D, on: bool) -> void:
	flying = on
	body.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING if on else CharacterBody3D.MOTION_MODE_GROUNDED
	body.velocity = Vector3.ZERO
	_since_floor = INF

## wish: x right, y up, z back, each -1..1. Walking follows only the way the body faces, so looking up or down changes nothing;
## flight goes where the view points. push is velocity from outside (a spell's recoil).
func step(body: CharacterBody3D, view: Basis, wish: Vector3, run: bool, push: Vector3, delta: float) -> void:
	if flying:
		var way := view * Vector3(wish.x, 0, wish.z) + Vector3.UP * wish.y
		body.velocity = way.limit_length() * (FLY_RUN_SPEED if run else FLY_SPEED) + push
		body.move_and_slide()
		return
	_walk(body, wish, run, push, delta)
	if body.velocity.y > 0.0: body.move_and_slide()
	else: _steps.slide(body, delta)

func _walk(body: CharacterBody3D, wish: Vector3, run: bool, push: Vector3, delta: float) -> void:
	var way := body.basis * Vector3(wish.x, 0, wish.z).limit_length() * (RUN_SPEED if run else WALK_SPEED)
	body.velocity.x = way.x + push.x
	body.velocity.z = way.z + push.z
	if body.is_on_floor():
		body.velocity.y = 0
		_since_floor = 0.0
	else:
		body.velocity.y -= GRAVITY * delta
		_since_floor += delta
	body.velocity.y += push.y * delta
	if wish.y > 0 and _since_floor <= LATE_JUMP:
		body.velocity.y = JUMP_SPEED
		_since_floor = INF
