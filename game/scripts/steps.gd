extends RefCounted
## Small steps for a body with a round foot: kerbs, stairs, thresholds. Without this the round foot stops at an edge higher than about
## 9 cm, and leaves the ground at every edge on the way down. The body keeps its speed; only its height follows the edge.
##
## An edge is a step when what lies behind it is flat enough to stand on, leaves room for the whole body, is not a loose thing, and is no
## higher than MOST over the ground in front of it. The same rule holds up and down, so whatever he walks down he can walk up again.
const MOST := 0.25
## Places behind the edge (m) that must be flat: two, so that one small facet of a steep hill is not a stair.
const TREAD := [0.05, 0.15]
const SPARE := 0.02
const UP := Vector3.UP

var _body: CharacterBody3D
var _usual_angle := 0.0
var _usual_snap := 0.0
var _height := 0.0

## Moves a walking body by its velocity and over the steps in its way. It must not be used for a jump, a fall or a flight.
func slide(body: CharacterBody3D, delta: float) -> void:
	_take(body)
	var way := Vector3(body.velocity.x, 0, body.velocity.z) * delta
	var stood := body.is_on_floor()
	if stood:
		_stand_on(body.get_last_slide_collision())
		if way.length() > 0.001: _go_up(way)
	body.move_and_slide()
	if stood and not body.is_on_floor(): _go_down()
	body.floor_max_angle = _usual_angle

func _take(body: CharacterBody3D) -> void:
	if body == _body: return
	_body = body
	_usual_angle = body.floor_max_angle
	_usual_snap = body.floor_snap_length
	for owner_id in body.get_shape_owners():
		var shape := body.shape_owner_get_shape(owner_id, 0)
		if shape is CapsuleShape3D:
			_height = shape.height

## Half way over an edge the round foot rests on a point that would be too steep for ground.
func _stand_on(touched: KinematicCollision3D) -> void:
	if touched == null: return
	for i in touched.get_collision_count(): _allow(touched, i)

func _allow(touched: KinematicCollision3D, i: int) -> bool:
	var lean := touched.get_normal(i).angle_to(UP)
	if lean <= _usual_angle or not _is_step(touched, i): return false
	_body.floor_max_angle = maxf(_body.floor_max_angle, minf(lean + 0.05, PI / 2.0 - 0.01))
	return true

func _go_up(way: Vector3) -> void:
	var from := _body.global_transform
	var met := KinematicCollision3D.new()
	if not _body.test_move(from, way, met, 0.001, false, 4): return
	var steps := false
	for i in met.get_collision_count():
		if met.get_normal(i).dot(way) < 0.0 and _allow(met, i): steps = true
	if not steps: return
	var rise := MOST + SPARE
	if _body.test_move(from, UP * rise, met): rise = met.get_travel().y
	var over := from.translated(UP * rise)
	var gone := way
	if _body.test_move(over, way, met): gone = met.get_travel()
	if gone.dot(way) < way.length_squared() * 0.2: return
	var down := rise
	if _body.test_move(over.translated(gone), UP * -rise, met): down = -met.get_travel().y
	_body.global_position.y += maxf(rise - down, 0.0)

func _go_down() -> void:
	var met := KinematicCollision3D.new()
	if not _body.test_move(_body.global_transform, UP * -(MOST + SPARE), met, 0.001, false, 4): return
	for i in met.get_collision_count():
		if met.get_normal(i).angle_to(UP) <= _usual_angle or _allow(met, i):
			_body.floor_snap_length = MOST + SPARE
			_body.apply_floor_snap()
			_body.floor_snap_length = _usual_snap
			_body.velocity.y = 0.0
			return

func _is_step(touched: KinematicCollision3D, i: int) -> bool:
	if _loose(touched.get_collider(i)): return false
	var inward := -touched.get_normal(i) * Vector3(1, 0, 1)
	if inward.length() < 0.01: return false
	var edge := touched.get_position(i)
	inward = inward.normalized()
	var before := edge - inward * TREAD[0]
	var ground := _hit(before + UP * SPARE, before + UP * -(MOST + SPARE))
	if ground.is_empty(): return false
	for deep: float in TREAD:
		var over := edge + inward * deep
		var tread := _hit(over + UP * (MOST + SPARE), over + UP * -0.1)
		if tread.is_empty() or _loose(tread.collider) or tread.normal.angle_to(UP) > _usual_angle: return false
		if tread.position.y - ground.position.y > MOST + 0.005: return false
		if not _hit(tread.position + UP * 0.01, tread.position + UP * _height).is_empty(): return false
	return true

func _hit(from: Vector3, to: Vector3) -> Dictionary:
	return _body.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, _body.collision_mask, [_body.get_rid()]))

static func _loose(thing: Object) -> bool: return thing is RigidBody3D or thing is CharacterBody3D
