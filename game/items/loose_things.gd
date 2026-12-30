extends Node3D
## The things that lie and grow about (MAO.Core Belongings.Things), as bodies in the scene. The core says which there are; this gives each a
## place, a shape and its look, and nothing else. A loose one is a real body that magic can warm and push; a rooted one stands where it is.
## They are on a collision layer of their own: rays and other bodies meet them, the player walks over them and does not trip.
const Shapes = preload("res://look/item_shapes.gd")
const ItemView = preload("res://look/item_view.gd")
const Belongings = preload("res://adapters/belongings.gd")
const Spots = preload("res://items/item_spots.gd")
const Rules = preload("res://items/item_rules.gd")
const LAYER := 2
## Below the ground by this much, or below the world: something went wrong, it goes back to where it last lay.
const LOST_BELOW := -8.0
var _lab
var _handles := {}
## Where each was put, so that a lost one can come back.
var _put := {}
## height(Vector3) -> float: the ground, once it can be asked.
var _ground := Callable()

var _meant := ""
var _edge := ShaderMaterial.new()
## On everything else that lies about, and on the tool in the hand: what the evening sky still lights of it.
var evening_edge := ShaderMaterial.new()

func _init(lab) -> void:
	_lab = lab
	_edge.shader = preload("res://items/meant.gdshader")
	evening_edge.shader = preload("res://items/evening_edge.gdshader")
	name = "loose_things"

## The ground is there: everything takes its place.
func settle(ground: Callable) -> void:
	_ground = ground
	rebuild({})

## Makes the bodies anew from the core's things. places: {id: {transform, linear, angular}} from a save; what has none goes to its spot.
func rebuild(places: Dictionary) -> void:
	for id in _handles.keys(): _remove(id)
	_put.clear()
	if not _ground.is_valid(): return
	var things: Dictionary = _lab.model.belongings.things()
	for id: String in things:
		var row: Dictionary = things[id]
		if places.has(id) and not row.rooted: _add(id, row, places[id].transform, places[id].linear, places[id].angular)
		else: _add(id, row, _spot(id, row))

func _spot(id: String, row: Dictionary) -> Transform3D:
	var at := Spots.at(id)
	var half := Shapes.size(row.kind, row.rooted).y * 0.5
	at.y = _ground.call(at) + half * (0.86 if row.rooted else 1.05)
	return Transform3D(Basis(Vector3.UP, Spots.turn(id)), at)

## A thing that was just put down or thrown.
func appear(id: String, at: Transform3D, linear := Vector3.ZERO, angular := Vector3.ZERO) -> void:
	_add(id, _lab.model.belongings.thing(id), at, linear, angular)

func body(id: String) -> PhysicsBody3D: return _lab.bodies.get(id) if _handles.has(id) else null
func ids() -> Array: return _handles.keys()

## After one was taken: it is gone, or there are fewer of it.
func refresh(id: String) -> void:
	var row: Dictionary = _lab.model.belongings.thing(id)
	var at := body(id).transform
	_remove(id)
	if not row.is_empty(): _add(id, row, at)

func _add(id: String, row: Dictionary, at: Transform3D, linear := Vector3.ZERO, angular := Vector3.ZERO) -> void:
	var kind: Dictionary = Belongings.kind(row.kind)
	var size := Shapes.size(row.kind, row.rooted)
	if row.kind == "earth": size *= Shapes.earth_scale(row.count)
	var out: PhysicsBody3D = StaticBody3D.new() if row.rooted else RigidBody3D.new()
	out.name = id
	out.transform = at
	out.collision_layer = LAYER
	out.collision_mask = 1 | LAYER
	out.set_meta("target_id", id)
	out.set_meta("material", kind.material)
	out.set_meta("kind", row.kind)
	out.set_meta("size", size)
	if out is RigidBody3D:
		out.mass = maxf(kind.grams * row.count / 1000.0, 0.05)
		out.linear_velocity = linear
		out.angular_velocity = angular
		out.continuous_cd = true
		out.angular_damp = 1.2
		out.physics_material_override = PhysicsMaterial.new()
		out.physics_material_override.friction = Rules.SLIDE.get(kind.material, 0.7)
		out.physics_material_override.rough = true
		out.add_collision_exception_with(_lab.player)
	var shape := CollisionShape3D.new()
	shape.shape = _shape(row, size)
	out.add_child(shape)
	add_child(out)
	var shown := ItemView.node(_lab.look, row.kind, Shapes.variant(row.kind, id), row.count, row.rooted)
	shown.name = "drawing"
	out.add_child(shown)
	for mesh: MeshInstance3D in shown.get_children(): mesh.set_instance_shader_parameter("lies_flat", float(row.kind == "slate"))
	if row.kind == "lantern": out.add_child(ItemView.lamp())
	else: out.add_child(_glint())
	_handles[id] = _lab.look.warm_item(out, shown.get_children(), size)
	_lab.bodies[id] = out
	_put[id] = at

## All of them share one, and each shines at its own moment.
static var _star: QuadMesh
func _glint() -> MeshInstance3D:
	if _star == null:
		_star = QuadMesh.new()
		_star.material = ShaderMaterial.new()
		_star.material.shader = preload("res://items/glint.gdshader")
	var out := MeshInstance3D.new()
	out.name = "glint"
	out.mesh = _star
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.extra_cull_margin = 1.0
	return out

## The one thing the key would take now is lit along its edges; "" for none.
func mean(id: String) -> void:
	if id == _meant: return
	var before := _meant
	_meant = id
	for one in [before, id]: _light_edges(one)

## Heat has the overlay to itself while it shows.
func _light_edges(id: String) -> void:
	for mesh in _drawn(id):
		if mesh.material_overlay == null or mesh.material_overlay in [_edge, evening_edge]: mesh.material_overlay = _edge if id == _meant else evening_edge

func _drawn(id: String) -> Array:
	return body(id).get_node("drawing").get_children() if body(id) != null else []

## Quiet effects (F4): the lights stay, and do not flash.
func set_calm(on: bool) -> void:
	_edge.set_shader_parameter("calm", float(on))
	if _star != null: _star.material.set_shader_parameter("calm", float(on))

## The collision shape of a thing that is not there yet.
func shape_of(kind: String, count: int = 1) -> Shape3D:
	return _shape({"kind": kind, "rooted": false, "count": count}, Shapes.size(kind) * (Shapes.earth_scale(count) if kind == "earth" else 1.0))

## A simple hull of the box, or of the drawing where the drawing is a stone.
func _shape(row: Dictionary, size: Vector3) -> Shape3D:
	if row.kind in ["stone", "clay", "earth"] and not row.rooted:
		var hull := ConvexPolygonShape3D.new()
		var points := PackedVector3Array()
		for ring: Vector2 in [Vector2(0.62, -0.5), Vector2(1.0, -0.12), Vector2(0.92, 0.18), Vector2(0.5, 0.48)]:
			for k in 10: points.append(Vector3(cos(TAU * k / 10.0) * ring.x * 0.5, ring.y, sin(TAU * k / 10.0) * ring.x * 0.5) * size)
		hull.points = points
		return hull
	var box := BoxShape3D.new()
	box.size = size * (Vector3(0.95, 0.55, 0.5) if row.kind == "branch" else Vector3.ONE)
	return box

func _remove(id: String) -> void:
	var gone: PhysicsBody3D = _lab.bodies.get(id)
	_handles.erase(id)
	_lab.bodies.erase(id)
	if gone == null: return
	remove_child(gone)
	gone.queue_free()

## The ground changed at a place: what lies near it falls if there is nothing under it any more.
func wake(at: Vector3) -> void:
	for id in _handles:
		var one := body(id)
		if one is RigidBody3D and one.global_position.distance_to(at) < Rules.WAKE: one.sleeping = false

func _physics_process(_delta: float) -> void:
	set_calm(_lab.fx.limiter.reduce)
	evening_edge.set_shader_parameter("evening", float(_lab.look.time_of_day() == "dusk"))
	for id: String in _handles:
		var one := body(id)
		if one is RigidBody3D and one.position.y < LOST_BELOW:
			one.transform = _put[id]
			one.linear_velocity = Vector3.ZERO
			one.angular_velocity = Vector3.ZERO
		_show_heat(id, one)

func _show_heat(id: String, one: Node3D) -> void:
	var temperature: int = _lab.fx.shown_temperature(id, _lab.model.target(id).temperature)
	var band: String = _lab._heat_category(temperature)
	if _handles[id] != null: _lab.look.apply_heat(_handles[id], one, temperature, band)
	_lab.fx.show_band(id, band)
	_light_edges(id)

# ------------------------------------------------------------------ saving

## {id: {transform, linear, angular}} of the loose ones.
func places() -> Dictionary:
	var out := {}
	for id: String in _handles:
		var one := body(id)
		if one is RigidBody3D: out[id] = {"transform": one.transform, "linear": one.linear_velocity, "angular": one.angular_velocity}
	return out

## Those of the saved places that can be used; a damaged one costs the thing its place, never the thing.
static func sound_places(saved: Variant, valid: Callable) -> Dictionary:
	var out := {}
	if not saved is Dictionary: return out
	for id in saved:
		var row: Variant = saved[id]
		if id is String and row is Dictionary and valid.call(row.get("transform")) and row.get("linear") is Vector3 and row.linear.is_finite() and row.linear.length() < 100.0 \
				and row.get("angular") is Vector3 and row.angular.is_finite() and row.angular.length() < 100.0: out[id] = row
	return out
