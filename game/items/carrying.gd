extends Node3D
## Things on their way between the ground, the hand and the bag, as pictures: the core has moved them already, and a body on the ground is
## there before the way or after it.
const ItemView = preload("res://look/item_view.gd")
const Rules = preload("res://items/item_rules.gd")
var _lab
## Things on their way to the player: {node, from, age, kind, count, rooted, held}.
var flights: Array[Dictionary] = []
## Things on their way to the ground: {node, to, age, in_hand}.
var laying: Array[Dictionary] = []

func _init(lab) -> void:
	_lab = lab
	name = "carrying"

func take(kind: String, seed_value: int, from: Transform3D, count: int, rooted: bool) -> void:
	flights.append({"node": _show(kind, seed_value, count, from), "from": from, "age": 0.0, "kind": kind, "count": count, "rooted": rooted, "held": false})

## in_hand: it was the tool in the hand, so it does not come out of the bag.
func lay(kind: String, seed_value: int, to: Transform3D, count: int, in_hand: bool) -> void:
	var node := _show(kind, seed_value, count, to)
	if kind == "lantern": node.add_child(ItemView.lamp())
	laying.append({"node": node, "to": to, "age": 0.0, "in_hand": in_hand})
	_move_down(laying.back())

func _show(kind: String, seed_value: int, count: int, at: Transform3D) -> Node3D:
	var node := ItemView.node(_lab.look, kind, seed_value, count, false, false)
	add_child(node)
	node.global_transform = at
	return node

func drop() -> void:
	for one in flights + laying: one.node.queue_free()
	flights.clear()
	laying.clear()

## They lie on the ground now, as bodies.
func laid() -> void:
	for one in laying: one.node.queue_free()
	laying.clear()

func bag_at() -> Vector3:
	return _lab.player.global_transform * Rules.BAG if _seen() else _lab.camera.global_transform * Vector3(0.25, -0.45, -0.35)

func _seen() -> bool: return _lab.view.amount > 0.0

func _process(delta: float) -> void:
	for flight in flights.duplicate():
		flight.age += delta
		_move_up(flight)
	for one in laying:
		one.age += delta
		_move_down(one)

## Out of the grass into the hand, and with the hand to the bag.
func _move_up(flight: Dictionary) -> void:
	var t := clampf((flight.age - (Rules.REACH_SECONDS if _seen() else Rules.REACH_FIRST)) / Rules.FLIGHT_SECONDS, 0.0, 1.0)
	if t <= 0.0: return
	if not flight.held: _lab.sound.items.taken(flight.rooted, flight.from.origin)
	flight.held = true
	var node: Node3D = flight.node
	var hand: Vector3 = _lab.avatar.hand() if _seen() else flight.from.origin.lerp(bag_at(), t)
	node.global_position = flight.from.origin.lerp(hand, smoothstep(0.0, Rules.IN_HAND, t)).lerp(bag_at(), smoothstep(Rules.IN_HAND, 1.0, t))
	node.global_basis = flight.from.basis * Basis(Vector3(0.4, 1.0, 0.1).normalized(), t * 2.6) * Basis.from_scale(Vector3.ONE * lerpf(1.0, 0.32, smoothstep(0.45, 1.0, t)))
	if t < 1.0: return
	_lab.sound.items.stowed(bag_at())
	flights.erase(flight)
	node.queue_free()
	_lab.hud.gained(flight.kind, flight.count, _lab.model.belongings.count(flight.kind))

## Out of the bag into the hand, and with the hand down to the place.
func _move_down(one: Dictionary) -> void:
	var t := clampf(one.age / (Rules.LAY_SECONDS if _seen() else Rules.LAY_FIRST), 0.0, 1.0)
	var out := 1.0 if one.in_hand else smoothstep(0.0, 0.4, t)
	var hand: Vector3 = _lab.avatar.hand() if _seen() else bag_at()
	var node: Node3D = one.node
	node.global_position = bag_at().lerp(hand, out).lerp(one.to.origin, smoothstep(0.55, 1.0, t))
	node.global_basis = one.to.basis * Basis.from_scale(Vector3.ONE * lerpf(0.32, 1.0, out))
