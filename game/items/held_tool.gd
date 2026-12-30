extends Node3D
## The tool in the character's hand: given to the avatar, which carries it along with whatever the arm does, and a second copy before the
## camera in first person. It only shows what the core says is in the hand.
const ItemView = preload("res://look/item_view.gd")
const Shapes = preload("res://look/item_shapes.gd")
const BladeEarth = preload("res://items/blade_earth.gd")
const Avatar = preload("res://body/avatar.gd")
## How each tool sits in the fist. grip: the point of the drawing the hand closes round. turn: degrees of the drawing in the fist (y out of
## it at the thumb, z along the fingers). carry: how the avatar holds it. hangs: it always hangs straight down from the hand.
## first: its place and turn (degrees) before the camera, for the lens LENS; the picture of it is the same through every other. The lantern
## hangs between the mana and the spells, in his left hand.
const LENS := 75.0
const HOLD := {
	"spade": {"carry": Avatar.TOOL, "grip": Vector3(0, 0.12, 0), "turn": Vector3(180, 0, 0), "first": [Vector3(0.34, -0.33, -0.62), Vector3(116, -10, 0)]},
	"lantern": {"carry": Avatar.LANTERN, "grip": Vector3(0, 0.166, 0), "turn": Vector3.ZERO, "hangs": true, "first": [Vector3(-0.145, -0.36, -0.66), Vector3.ZERO]},
}
## The spade at work before the camera: at these shares of the time, metres and degrees away from its place. The body does the same in Acts.cs.
const WORK_SECONDS := 0.75
const DIG := [[0.0, Vector3.ZERO, Vector3.ZERO], [0.24, Vector3(-0.12, -0.10, -0.30), Vector3(-14, 6, 0)], [0.42, Vector3(-0.12, -0.15, -0.26), Vector3(-4, 6, 0)], [0.75, Vector3(-0.06, 0.12, -0.06), Vector3(30, 4, 8)], [1.0, Vector3.ZERO, Vector3.ZERO]]
const FILL := [[0.0, Vector3.ZERO, Vector3.ZERO], [0.35, Vector3(-0.12, 0.10, -0.22), Vector3(-6, 6, -38)], [0.60, Vector3(-0.12, -0.12, -0.28), Vector3(-2, 6, 0)], [0.72, Vector3(-0.12, 0.0, -0.24), Vector3(4, 6, 0)], [0.84, Vector3(-0.12, -0.12, -0.28), Vector3(-2, 6, 0)], [1.0, Vector3.ZERO, Vector3.ZERO]]
const SWING_BACK := 26.0
const SWING_DAMP := 3.2
var kind := ""
var earth: BladeEarth
var _lab
var _seen: Node3D
var _near: Node3D
## The fist: moved by the avatar.
var _fist := Node3D.new()
## The lantern on its bail: how far it hangs aside, in the world, and how fast that changes.
var _swing := Vector3.ZERO
var _speed := Vector3.ZERO
var _last := Vector3.ZERO
var _moves: Array = []
var _working := 0.0
var _last_velocity := Vector3.ZERO

func _init(lab) -> void:
	_lab = lab
	earth = BladeEarth.new(lab)
	name = "held_tool"
	top_level = true
	add_child(_fist)
	# after the avatar has moved
	process_physics_priority = 10

func show_tool(now: String) -> void:
	if now == kind: return
	kind = now
	earth.off_spades()
	for node: Node3D in [_seen, _near]:
		if node != null: node.queue_free()
	_seen = null
	_near = null
	if not HOLD.has(kind):
		_lab.avatar.give("")
		return
	_lab.avatar.give(HOLD[kind].carry, _fist)
	_seen = ItemView.node(_lab.look, kind)
	add_child(_seen)
	for mesh: MeshInstance3D in _seen.get_children(): mesh.material_overlay = _lab.handling.loose.evening_edge
	_near = ItemView.node(_lab.look, kind, 0, 1, false, false)
	_lab.camera.add_child(_near)
	if kind == "spade": earth.on_spades([_seen, _near])
	if kind == "lantern":
		var light := ItemView.lamp()
		_seen.add_child(light)
	_swing = Vector3.ZERO
	_speed = Vector3.ZERO
	_place(0.0)

## The spade digs ("cut") or puts earth back ("fill").
func work(tool: String) -> void:
	_moves = DIG if tool == "cut" else FILL
	_working = 0.0

## Where the work has the tool now, away from its place: metres, degrees.
func _work_now(delta: float) -> Array:
	if _moves.is_empty(): return [Vector3.ZERO, Vector3.ZERO]
	_working += delta / WORK_SECONDS
	for i in _moves.size() - 1:
		if _working > _moves[i + 1][0]: continue
		var t := smoothstep(_moves[i][0], _moves[i + 1][0], _working)
		return [_moves[i][1].lerp(_moves[i + 1][1], t), _moves[i][2].lerp(_moves[i + 1][2], t)]
	_moves = []
	return [Vector3.ZERO, Vector3.ZERO]

## Where the light of the hand comes from, or INF.
func flame() -> Vector3:
	return _seen.global_transform * Shapes.FLAME if kind == "lantern" and _seen != null else Vector3.INF

func _physics_process(delta: float) -> void:
	if _seen != null: _place(delta)

func _place(delta: float) -> void:
	var how: Dictionary = HOLD[kind]
	var palm: Vector3 = _fist.global_position
	var turned := Basis.from_euler(how.turn * PI / 180.0)
	var basis_now: Basis
	if how.get("hangs", false):
		_sway(palm, delta)
		basis_now = Basis(Quaternion(Vector3.DOWN, (Vector3.DOWN + _swing).normalized())) * _lab.avatar.global_basis.orthonormalized()
	else: basis_now = _fist.global_basis.orthonormalized() * turned
	_seen.global_transform = Transform3D(basis_now, palm - basis_now * how.grip)
	var third: float = _lab.view.amount
	for mesh: Node in _seen.get_children():
		if mesh is MeshInstance3D and not mesh.material_override is StandardMaterial3D:
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if third == 0.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		elif mesh is MeshInstance3D: mesh.visible = third > 0.0
	_near.visible = third == 0.0 and _lab.avatar.seated() == 0.0
	var moved := _work_now(delta)
	var lens: float = tan(deg_to_rad(_lab.camera.fov) / 2.0) / tan(deg_to_rad(LENS) / 2.0)
	_near.transform = Transform3D(Basis.from_scale(Vector3(lens, lens, 1.0)), Vector3.ZERO) * Transform3D(Basis.from_euler((how.first[1] + moved[1]) * PI / 180.0), how.first[0] + moved[0])
	earth.advance(third == 0.0, delta)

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
