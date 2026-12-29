extends RefCounted
## How the place around the player carries sound: closed in by rock or walls, under water, or silent because one thing has all the attention.
const Buses = preload("res://sound/buses.gd")
const Ground = preload("res://sound/ground.gd")
## Rays that look for walls, one each physics step, and how far; the mean of all of them is how closed the place is.
const WAYS := 9
const FAR := 12.0
const UP := 0.35
const EASE := 1.2

## 0 under the open sky .. 1 between near walls.
var closed := 0.0
var _lab
var _found := PackedFloat32Array()
var _next := 0
var _wet := 0.0

func _init(lab) -> void:
	_lab = lab
	_found.resize(WAYS)

func step(delta: float) -> void:
	var eye: Vector3 = _lab.view.eye()
	var way := Vector3.UP if _next == 0 else (Vector3.FORWARD.rotated(Vector3.UP, TAU * _next / (WAYS - 1)) + Vector3.UP * UP).normalized()
	var hit: Dictionary = _lab._ray(eye, eye + way * FAR, [_lab.player.get_rid()])
	_found[_next] = 0.0 if hit.is_empty() else 1.0 - 0.6 * eye.distance_to(hit.position) / FAR
	_next = (_next + 1) % WAYS
	var sum := 0.0
	for share in _found: sum += share
	closed = move_toward(closed, sum / WAYS, EASE * delta)
	var stream := Ground.stream_of(_lab)
	var ear: Vector3 = _lab.camera.global_position
	_wet = move_toward(_wet, 1.0 if stream != null and stream.WaterAt(ear.x, ear.z) > ear.y else 0.0, 5.0 * delta)
	Buses.set_air(_lab.inspect.amount, _wet, closed)
