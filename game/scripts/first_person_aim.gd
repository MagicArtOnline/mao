extends RefCounted
## What the player aims at, worked out once per physics step. A small stand-in with the shape the third-person view will bring
## (lab.view): distances and reach count from the character's eye, here the camera itself.
const NearAim = preload("res://scripts/near_aim.gd")
const Model = preload("res://adapters/magic_model.gd")
const LENGTH := 12.0
var _lab
var _last := ""

func _init(lab) -> void:
	_lab = lab

func eye() -> Vector3:
	return _lab.camera.global_position

func aim() -> Dictionary:
	var from := eye()
	var ahead: Vector3 = -_lab.camera.global_basis.z
	var exclude: Array[RID] = [_lab.player.get_rid()]
	var hit: Dictionary = _lab.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + ahead * LENGTH, 0xFFFFFFFF, exclude))
	if hit.is_empty() or not hit.collider.has_meta("target_id"):
		var near := NearAim.find(_lab.camera, LENGTH, exclude, _last)
		if not near.is_empty(): hit = near
	var out := {"id": "", "collider": hit.get("collider"), "point": hit.get("position", from + ahead * LENGTH), "normal": hit.get("normal", -ahead), "from": from,
		"direction": ahead, "distance": LENGTH, "in_reach": false, "blocked": false, "block_point": Vector3.ZERO}
	out.distance = from.distance_to(out.point)
	if out.distance > 0.001: out.direction = (out.point - from) / out.distance
	if out.collider != null and out.collider.has_meta("target_id"):
		out.id = out.collider.get_meta("target_id")
		out.in_reach = out.distance <= Model.TOUCH_RANGE
	_last = out.id
	return out
