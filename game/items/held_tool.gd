extends Node3D
## The tool in the character's hand: hung on the hand's bone, so whatever the arm does carries it along, and a second copy before the
## camera in first person. It only shows what the core says is in the hand.
const ItemView = preload("res://look/item_view.gd")
const Shapes = preload("res://look/item_shapes.gd")
const HAND := "hand_r"
## How each tool sits in the grip. grip: the point of the drawing the fist closes round. turn: degrees of the drawing against the character
## (x to its left, y up, z ahead) while the hand hangs down. hangs: it always hangs straight down from the hand. first: its place and turn (degrees) before the camera.
const HOLD := {
	"spade": {"grip": Vector3(0, 0.12, 0), "turn": Vector3(-62, 6, 0), "first": [Vector3(0.34, -0.33, -0.62), Vector3(116, -10, 0)]},
	"lantern": {"grip": Vector3(0, 0.166, 0), "turn": Vector3.ZERO, "hangs": true, "first": [Vector3(0.38, -0.36, -0.66), Vector3.ZERO]},
}
const SWING_BACK := 26.0
const SWING_DAMP := 3.2
var kind := ""
var _lab
var _seen: Node3D
var _near: Node3D
var _bone := -1
var _rest := Basis.IDENTITY
## The lantern on its bail: how far it hangs aside, in the world, and how fast that changes.
var _swing := Vector3.ZERO
var _speed := Vector3.ZERO
var _last := Vector3.ZERO
var _last_velocity := Vector3.ZERO

func _init(lab) -> void:
	_lab = lab
	name = "held_tool"
	top_level = true
	# after the avatar has moved
	process_physics_priority = 10

func show_tool(now: String) -> void:
	if now == kind: return
	kind = now
	for node: Node3D in [_seen, _near]:
		if node != null: node.queue_free()
	_seen = null
	_near = null
	if kind == "" or not HOLD.has(kind): return
	_seen = ItemView.node(_lab.look, kind)
	add_child(_seen)
	_near = ItemView.node(_lab.look, kind, 0, 1, false, false)
	_lab.camera.add_child(_near)
	if kind == "lantern":
		var light := ItemView.lamp()
		_seen.add_child(light)
	_swing = Vector3.ZERO
	_speed = Vector3.ZERO
	_place(0.0)

## Where the light of the hand comes from, or INF.
func flame() -> Vector3:
	return _seen.global_transform * Shapes.FLAME if kind == "lantern" and _seen != null else Vector3.INF

func _physics_process(delta: float) -> void:
	if _seen != null: _place(delta)

func _place(delta: float) -> void:
	var skeleton: Skeleton3D = _lab.avatar.body.skeleton()
	if skeleton == null: return
	var bone := skeleton.find_bone(HAND)
	if bone < 0: return
	if bone != _bone:
		_bone = bone
		_rest = skeleton.get_bone_global_rest(bone).basis.orthonormalized()
	var how: Dictionary = HOLD[kind]
	var palm: Vector3 = _lab.avatar.hand()
	var turned := Basis.from_euler(how.turn * PI / 180.0)
	var basis_now: Basis
	if how.get("hangs", false):
		_sway(palm, delta)
		basis_now = Basis(Quaternion(Vector3.DOWN, (Vector3.DOWN + _swing).normalized())) * _lab.avatar.global_basis.orthonormalized()
	else:
		# the part of the hand's turn away from rest carries the tool
		var hand := (skeleton.global_basis * skeleton.get_bone_global_pose(bone).basis).orthonormalized()
		basis_now = hand * _hanging(skeleton, bone).inverse() * turned
	_seen.global_transform = Transform3D(basis_now, palm - basis_now * how.grip)
	var third: float = _lab.view.amount
	for mesh: Node in _seen.get_children():
		if mesh is MeshInstance3D and not mesh.material_override is StandardMaterial3D:
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if third == 0.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		elif mesh is MeshInstance3D: mesh.visible = third > 0.0
	_near.visible = third == 0.0 and _lab.avatar.seated() == 0.0
	_near.position = how.first[0]
	_near.rotation_degrees = how.first[1]

## The hand's basis, in the character's own space, while the arm hangs relaxed; the holds of HOLD are given against it.
var _relaxed := {}
func _hanging(skeleton: Skeleton3D, bone: int) -> Basis:
	if not _relaxed.has(bone):
		var upper := skeleton.find_bone("upperarm_r")
		var fore := skeleton.find_bone("lowerarm_r")
		var arm := skeleton.get_bone_global_rest(bone).origin - skeleton.get_bone_global_rest(fore).origin
		if upper < 0 or fore < 0 or arm.length_squared() < 1e-8: return _rest
		_relaxed[bone] = Basis(Quaternion(arm.normalized(), Vector3(-0.06, -1.0, 0.08).normalized())) * _rest
	return _relaxed[bone]

## A weight on a short string: it lags behind when the hand is moved and comes to rest again.
func _sway(palm: Vector3, delta: float) -> void:
	if delta <= 0.0 or _last.distance_to(palm) > 1.0:
		_last = palm
		_last_velocity = Vector3.ZERO
		return
	var velocity := (palm - _last) / delta
	var pull := ((velocity - _last_velocity) / delta).limit_length(30.0)
	_last = palm
	_last_velocity = velocity
	_speed += (-pull * 0.9 - _swing * SWING_BACK - _speed * SWING_DAMP) * delta
	_swing = (_swing + _speed * delta).limit_length(0.7)
	_swing.y = 0.0
