extends RefCounted
## How the third-person camera follows: a little late when he starts, a little on when he stops, somewhat to the side he goes to, down
## with him when he lands, and further back with a wider lens at a sprint. It only moves the camera, never the way it points: what is under
## the crosshair is what is aimed at. How much of it is shown is the player's setting for camera movement; "reduce flashes" takes it away.
## Metres the camera stays behind for each m/s of change, along the ground and up; and how soon it catches up (1/s).
const LATE := 0.055
const LATE_UP := 0.02
const CATCH_UP := 4.5
## Metres to the side for each m/s to the side.
const AHEAD := 0.035
## No more than this (m) in any of it.
const MOST := 0.26
const SOFT := 11.0
## A landing: metres a second for each m/s of falling, from this speed on; and the spring that brings the camera up again.
const DIP := 0.24
const DIP_FROM := 2.0
const DIP_MOST := 2.6
const PULL := 150.0
const LOSS := 19.0
## A sprint, from the first speed to the second (m/s): metres further back and degrees wider.
const SPRINT := Vector2(4.5, 7.0)
const SPRINT_BACK := 0.35
const SPRINT_WIDER := 6.0
const SPRINT_RATE := 3.2

## What it asks for now: an offset in the world, metres to add to the distance, degrees to add to the lens.
var offset := Vector3.ZERO
var back := 0.0
var wider := 0.0
var _slow := Vector3.ZERO
var _soft := Vector3.ZERO
var _dip := 0.0
var _dip_speed := 0.0
var _falling := 0.0
var _sprint := 0.0

## The scene has jumped or the view has changed: nothing to follow.
func reset() -> void:
	_slow = Vector3.ZERO
	_soft = Vector3.ZERO
	_dip = 0.0
	_dip_speed = 0.0
	_falling = 0.0
	_sprint = 0.0
	offset = Vector3.ZERO
	back = 0.0
	wider = 0.0

## share 0..1: how much of it the player wants to see. right: the camera's right.
func advance(velocity: Vector3, right: Vector3, grounded: bool, flying: bool, share: float, delta: float) -> void:
	_slow = _slow.lerp(velocity, 1.0 - exp(-CATCH_UP * delta))
	var late := _slow - velocity
	var wish := Vector3(late.x * LATE, late.y * LATE_UP, late.z * LATE) + right * right.dot(_slow) * AHEAD
	_soft = _soft.lerp(wish.limit_length(MOST), 1.0 - exp(-SOFT * delta))
	if grounded and _falling > DIP_FROM and not flying: _dip_speed -= minf(_falling * DIP, DIP_MOST)
	_falling = 0.0 if grounded else maxf(-velocity.y, 0.0)
	_dip_speed += (-PULL * _dip - LOSS * _dip_speed) * delta
	_dip += _dip_speed * delta
	var fast := smoothstep(SPRINT.x, SPRINT.y, Vector2(velocity.x, velocity.z).length())
	_sprint = lerpf(_sprint, fast, 1.0 - exp(-SPRINT_RATE * delta))
	offset = (_soft + Vector3.UP * _dip) * share
	back = _sprint * SPRINT_BACK * share
	wider = _sprint * SPRINT_WIDER * share
