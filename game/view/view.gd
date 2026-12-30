extends RefCounted
## The player's view: first person, or third person close over a shoulder. It places the camera and says what is aimed at.
##
## The way the player looks is the same in both views: the player's own node turns left and right, the camera node up and down, with no
## delay. Third person only moves the camera back and to the side. So walking, flying, saves and the mouse know nothing of the view.
##
## Aiming has two rays. The first goes from the camera through the crosshair and finds the point that is meant. The second goes from the
## character's eye to that point: reach counts from there, and what stands in between is in the way ("blocked"), whatever the camera sees
## over it. With the same thing under the crosshair both views give the same answer.
const Settings = preload("res://view/view_settings.gd")
const Boom = preload("res://view/boom.gd")
const Follow = preload("res://view/follow.gd")
const Model = preload("res://adapters/magic_model.gd")
const LabObjects = preload("res://scripts/lab_objects.gd")
## The eyes in first person, from the middle of the player's shape.
const EYE := Vector3(0, 0.55, 0)
## The shoulder the camera looks over: to the side and up from the eye.
const SHOULDER := Vector2(0.40, 0.14)
## How far a look finds something.
const LENGTH := 12.0
const CHANGE_SECONDS := 0.32
const SWAP_SECONDS := 0.28
const DISTANCE_STEP := 0.1
## Turning towards a point also moves the camera round the character, so the turn is corrected this often.
const AIM_ROUNDS := 8
## The character fades while the camera is between these distances from its head or back.
const FADE := Vector2(0.42, 0.78)
## Two hits this close are the same place.
const SAME_PLACE := 0.06
## Loose things smaller than this do not move the camera.
const SMALL_THING := 0.5
## A step of the ground is this much slower for the camera than for the feet.
const STEP_RATE := 13.0
const STEP_MOST := 0.4
## The eyes, and the camera with them, go this far down with a character that sits.
const SEATED_DOWN := 0.55

## 0 first person .. 1 third person, and the shoulder: 1 right .. -1 left. Both on the way to what the settings say.
var amount := 0.0
var shoulder := 1.0
var boom := Boom.new()
var follow := Follow.new()
## Forgives a small miss: near(camera, length, exclude, preferred_id) -> a physics hit or {}. Not set: nothing is forgiven.
var near := Callable()
## What aim() said last.
var aimed := {}
var _lab
var _third := false
var _right := true
var _distance := 0.0
var _low := 0.0
## How far the camera's place is from its usual one: soft steps and follow.gd, as far as there is room.
var _late := Vector3.ZERO
## How far from the eyes the aimed point was when a change of view began; 0 while nothing changes.
var _depth := 0.0
var _last_height := INF
var _seated := 0.0

func _init(lab) -> void:
	_lab = lab
	apply_settings()
	amount = float(_third)
	shoulder = 1.0 if _right else -1.0
	boom.reset(_distance)

## Reads the settings again, after a page or a key has changed them. The view goes there smoothly.
func apply_settings() -> void:
	_third = Settings.third_person()
	_right = Settings.right_shoulder()
	_distance = Settings.distance()

func third_person() -> bool: return _third

func toggle() -> void:
	Settings.set_third_person(not _third)
	apply_settings()
	if _third and amount == 0.0: boom.reset(_distance)

func swap_shoulder() -> void:
	Settings.set_right_shoulder(not _right)
	apply_settings()

## steps > 0: closer.
func move_closer(steps: int) -> void:
	Settings.set_distance(_distance - steps * DISTANCE_STEP)
	apply_settings()

# ------------------------------------------------------------------ the camera

## One physics step, after the player has moved.
func advance(delta: float) -> void:
	var wanted := float(_third)
	var side := 1.0 if _right else -1.0
	var was_low := _low != 0.0
	_soften_steps(delta)
	var sinking: bool = _seated != _lab.avatar.seated()
	_seated = _lab.avatar.seated()
	if amount == 0.0 and wanted == 0.0:
		if sinking or was_low: place()
		shoulder = side
		_depth = 0.0
		_let_go()
		return  # in pure first person the camera is nobody's business
	var changing := amount != wanted or shoulder != side
	if not changing: _depth = 0.0
	elif _depth == 0.0: _depth = LENGTH if aimed.is_empty() else clampf(eye().distance_to(aimed.point), 1.0, LENGTH)
	var meant := _meant() if changing else Vector3.ZERO
	amount = move_toward(amount, wanted, delta / CHANGE_SECONDS)
	shoulder = move_toward(shoulder, side, 2.0 * delta / SWAP_SECONDS)
	var around := _not_in_the_way()
	var feel = _lab.fx.feel
	follow.advance(_lab.player.velocity, _lab.player.global_basis.x, _lab.player.is_on_floor(), _lab.mover.flying, 0.0 if feel.still else feel.strength, delta)
	feel.wider = follow.wider * amount
	_late = boom.reach(_space(), around, eye(), Vector3.UP * _low + follow.offset)
	boom.advance(_space(), around, eye() + _late, _to_shoulder(), _lab.camera.global_basis.orthonormalized(), _distance + follow.back, delta)
	place()
	if changing:
		for i in AIM_ROUNDS:
			_look_at(meant)
			place()
	_fade()

## Puts the camera where it belongs for the way the player looks now. Also called by the mouse, so that the view turns at once.
func place() -> void:
	if amount == 0.0:
		if not _third: _lab.camera.position = _eyes() + Vector3.UP * _low
		return
	var pitch := Basis(Vector3.RIGHT, _lab.camera.rotation.x)
	var third: Vector3 = _eyes() + _lab.player.global_basis.inverse() * _late + Vector3(_side(), SHOULDER.y, 0) * boom.side + pitch.z * boom.distance
	_lab.camera.position = _eyes().lerp(third, smoothstep(0.0, 1.0, amount))

## In first person nothing follows.
func _let_go() -> void:
	follow.reset()
	_late = Vector3.ZERO
	_lab.fx.feel.wider = 0.0

## The eyes from the middle of the player's shape, standing or seated.
func _eyes() -> Vector3:
	return EYE + Vector3.DOWN * SEATED_DOWN * smoothstep(0.0, 1.0, _seated)

func _side() -> float:
	return SHOULDER.x * smoothstep(-1.0, 1.0, shoulder) * 2.0 - SHOULDER.x

func _to_shoulder() -> Vector3:
	return _lab.player.global_basis * Vector3(_side(), SHOULDER.y, 0)

## The feet go up a kerb at once; the camera takes a moment.
func _soften_steps(delta: float) -> void:
	var height: float = _lab.player.global_position.y
	var moved := height - _last_height
	_last_height = height
	if _lab.player.is_on_floor() and absf(moved) < STEP_MOST: _low = clampf(_low - moved, -STEP_MOST, STEP_MOST)
	_low = lerpf(_low, 0.0, 1.0 - exp(-STEP_RATE * delta))
	if absf(_low) < 0.0005: _low = 0.0

## The point under the crosshair, which stays under it while the camera moves to its new place: as far from the eyes as the thing that was
## aimed at when the change began. The mouse still moves it.
func _meant() -> Vector3:
	var from: Vector3 = _lab.camera.global_position - eye()
	var ahead: Vector3 = -_lab.camera.global_basis.z
	var along := from.dot(ahead)
	return eye() + from + ahead * (sqrt(maxf(along * along - from.length_squared() + _depth * _depth, 0.0)) - along)

func _look_at(point: Vector3) -> void:
	var way: Vector3 = point - _lab.camera.global_position
	if way.length() < 0.5: return
	_lab.player.rotation.y = atan2(-way.x, -way.z)
	_lab.camera.rotation.x = clampf(atan2(way.y, Vector2(way.x, way.z).length()), -1.45, 1.45)

func _fade() -> void:
	var body = _lab.avatar.body
	body.set_shadow_only(amount == 0.0)
	var from: Vector3 = _lab.camera.global_position
	var near_body := Geometry3D.get_closest_point_to_segment(from, _lab.avatar.head() + Vector3.UP * 0.08, _lab.avatar.chest())
	body.set_seen(smoothstep(FADE.x, FADE.y, from.distance_to(near_body)))

func _not_in_the_way() -> Array[RID]:
	var out: Array[RID] = [_lab.player.get_rid()]
	for body: Node3D in _lab.bodies.values():
		# what can be picked up (items/loose_things.gd) is never in the way
		if body.has_meta("size"): out.append(body.get_rid())
		elif body is RigidBody3D:
			var size: Vector3 = LabObjects.of(body.get_meta("target_id")).size
			if maxf(size.x, maxf(size.y, size.z)) < SMALL_THING: out.append(body.get_rid())
	return out

func _space() -> PhysicsDirectSpaceState3D:
	return _lab.get_world_3d().direct_space_state

# ------------------------------------------------------------------ what is aimed at

## Where the character sees and reaches from.
func eye() -> Vector3:
	return _lab.camera.global_position if amount == 0.0 else _lab.player.global_transform * _eyes()

## The way from the eye to what is under the crosshair: the direction of a cast.
func direction() -> Vector3:
	return -_lab.camera.global_basis.z if amount == 0.0 or aimed.is_empty() else aimed.direction

## What the player aims at now: {id, collider, point, normal, from, direction, distance, in_reach, blocked, block_point}. id is the thing a
## spell can act on, or "". blocked: something else stands between the character and the point; then nothing is in reach.
func aim() -> Dictionary:
	var from := eye()
	var camera: Camera3D = _lab.camera
	var ahead := -camera.global_basis.z
	var exclude: Array[RID] = [_lab.player.get_rid()]
	# what is beside or behind the character is not in front of it, though the camera may see it
	var start := camera.global_position + ahead * maxf((from - camera.global_position).dot(ahead), 0.0)
	var hit := _ray(start, start + ahead * LENGTH, exclude)
	if near.is_valid() and (hit.is_empty() or not hit.collider.has_meta("target_id")):
		var close: Dictionary = near.call(camera, LENGTH, exclude, aimed.get("id", ""))
		if not close.is_empty() and (close.position - start).dot(ahead) > 0.0: hit = close
	aimed = {"id": "", "collider": hit.get("collider"), "point": hit.get("position", start + ahead * LENGTH), "normal": hit.get("normal", -ahead), "from": from,
		"direction": ahead, "distance": LENGTH, "in_reach": false, "blocked": false, "block_point": Vector3.ZERO}
	aimed.distance = from.distance_to(aimed.point)
	if amount > 0.0 and aimed.distance > 0.001: aimed.direction = (aimed.point - from) / aimed.distance
	if hit.is_empty(): return aimed
	if hit.collider.has_meta("target_id"): aimed.id = hit.collider.get_meta("target_id")
	if amount > 0.0:
		var between := _ray(from, aimed.point, exclude)
		# another side of the same thing is that thing; another part of the ground is in the way
		var other: bool = not between.is_empty() and (between.collider != hit.collider or aimed.id == "")
		if other and between.position.distance_to(aimed.point) > SAME_PLACE:
			aimed.blocked = true
			aimed.block_point = between.position
	aimed.in_reach = not aimed.blocked and aimed.distance <= Model.TOUCH_RANGE
	return aimed

func _ray(from: Vector3, to: Vector3, exclude: Array[RID]) -> Dictionary:
	return _space().intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 0xFFFFFFFF, exclude))
