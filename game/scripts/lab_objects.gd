extends RefCounted
## The one table of the things in the lab a spell can act on: what they are called, what they are made of, how heavy they are, the
## shape physics uses and where they start. The scene builds, names, saves, restores and resets bodies from here and nowhere
## else. The rules' side (heat capacity, whether a push may move it) is the core's catalogue (LabBodies.cs, DESIGN 3.7);
## test_lab_objects.gd holds the two together. Masses, sizes and places are temporary lab values, not balance.
##
## To add a body: a row in LabBodies.cs, a row here, and, if a look should draw it specially, a case in game/look/station/objects.gd.
##
## Row: name; material (stone, wood, metal, clay or cloth, given to every body as meta "material"); size (the box around it);
## at (x, height of the body's origin over the ground, z); turn (radians about y); parts (see shapes()).
## Movable ones add mass (kg) and slide (friction). hang: {from, hook (in that body's space), drop}: it hangs there on a joint.
## tag: where its name stands, in the body's space. zone: true for a thermal zone (DESIGN 3.6) that has a body of its own here.
const TABLE := {
	"amber": {"name": "Amber stone", "material": "stone", "mass": 2.0, "size": Vector3(0.7, 0.7, 0.7), "at": Vector3(-0.8, 0.45, -0.5), "parts": [["box", Vector3(0.7, 0.7, 0.7)]]},
	"slate": {"name": "Slate stone", "material": "stone", "mass": 4.0, "size": Vector3(0.7, 0.7, 0.7), "at": Vector3(0.8, 0.45, -0.5), "parts": [["box", Vector3(0.7, 0.7, 0.7)]]},
	"bench": {"name": "Bench", "material": "wood", "size": Vector3(2.0, 1.0, 0.9), "at": Vector3(2.8, 0.5, 2.0), "parts": [["box", Vector3(2.0, 1.0, 0.9)]]},
	"crate": {"name": "Wooden crate", "material": "wood", "mass": 1.4, "slide": 0.5, "size": Vector3(0.66, 0.48, 0.52), "at": Vector3(-4.3, 0.25, -0.7), "turn": 0.35, "parts": [["box", Vector3(0.66, 0.48, 0.52)]]},
	"barrel": {"name": "Empty cask", "material": "wood", "mass": 2.0, "slide": 0.5, "size": Vector3(0.62, 0.82, 0.62), "at": Vector3(-5.3, 0.42, -0.3), "parts": [["turned", [Vector2(0.235, -0.41), Vector2(0.30, -0.14), Vector2(0.30, 0.14), Vector2(0.235, 0.41)]]]},
	"log": {"name": "Log", "material": "wood", "mass": 2.4, "slide": 0.6, "size": Vector3(1.2, 0.34, 0.34), "at": Vector3(-4.0, 0.18, 2.3), "turn": 0.5, "parts": [["lying", [Vector2(0.155, -0.6), Vector2(0.165, 0.0), Vector2(0.15, 0.6)]]]},
	"sack": {"name": "Grain sack", "material": "cloth", "mass": 1.2, "slide": 0.8, "size": Vector3(0.54, 0.6, 0.54), "at": Vector3(-4.7, 0.31, 0.5), "turn": -0.4, "parts": [["turned", [Vector2(0.20, -0.30), Vector2(0.27, -0.15), Vector2(0.23, 0.06), Vector2(0.08, 0.30)]]]},
	"jar": {"name": "Clay jar", "material": "clay", "mass": 0.8, "slide": 0.6, "size": Vector3(0.40, 0.46, 0.40), "at": Vector3(4.5, 0.24, 2.5), "parts": [["turned", [Vector2(0.12, -0.23), Vector2(0.20, 0.0), Vector2(0.15, 0.13), Vector2(0.09, 0.23)]]]},
	"pebble": {"name": "Small stone", "material": "stone", "mass": 0.4, "slide": 0.7, "size": Vector3(0.24, 0.17, 0.20), "at": Vector3(3.9, 0.10, -0.2), "turn": 0.8, "parts": [["stone", 3]]},
	"cobble": {"name": "Loose stone", "material": "stone", "mass": 1.1, "slide": 0.7, "size": Vector3(0.40, 0.29, 0.34), "at": Vector3(3.4, 0.16, -0.9), "turn": 2.1, "parts": [["stone", 5]]},
	"boulder": {"name": "Heavy stone", "material": "stone", "mass": 6.0, "slide": 0.8, "size": Vector3(0.80, 0.58, 0.70), "at": Vector3(4.7, 0.30, -1.1), "turn": 0.4, "parts": [["stone", 8]]},
	"post": {"name": "Lantern post", "material": "wood", "size": Vector3(0.24, 2.2, 0.24), "at": Vector3(5.8, 0.0, 0.6), "turn": 0.35, "tag": Vector3(0, 1.5, 0),
		"parts": [["box", Vector3(0.18, 2.2, 0.18), Vector3(0, 1.1, 0)], ["box", Vector3(0.75, 0.10, 0.10), Vector3(-0.40, 2.02, 0)]]},
	"lantern": {"name": "Hanging lantern", "material": "metal", "mass": 1.4, "size": Vector3(0.24, 0.36, 0.24), "hang": {"from": "post", "hook": Vector3(-0.66, 1.97, 0), "drop": 0.52},
		"parts": [["turned", [Vector2(0.11, -0.18), Vector2(0.12, 0.06), Vector2(0.03, 0.18)]]]},
	"wall": {"name": "Hut wall", "material": "wood", "size": Vector3(4.2, 2.3, 3.6), "at": Vector3(14.2, 0.0, -14.6), "turn": -0.62, "tag": Vector3(1.1, 1.75, 1.8),
		"parts": [["box", Vector3(1.0, 2.2, 0.24), Vector3(-1.55, 1.2, 1.67)], ["box", Vector3(1.75, 2.2, 0.24), Vector3(1.12, 1.2, 1.67)], ["box", Vector3(4.1, 2.2, 0.24), Vector3(0, 1.2, -1.67)],
			["box", Vector3(0.24, 2.2, 3.5), Vector3(-1.97, 1.2, 0)], ["box", Vector3(0.24, 2.2, 3.5), Vector3(1.97, 1.2, 0)]]},
	"rock": {"name": "Split rock", "material": "stone", "size": Vector3(2.8, 2.6, 2.3), "at": Vector3(-11.2, 0.85, -11.4), "turn": 0.7, "tag": Vector3(0, 0.6, 0),
		"parts": [["cut", [[Vector3(-0.92, 0.30, 0.12), 1.60], [Vector3(0.88, 0.34, 0.22), 1.60], [Vector3(-0.15, 0.25, 0.95), 1.12], [Vector3(0.2, 0.2, -0.95), 1.15], [Vector3(-0.35, 0.93, 0.1), 1.80],
			[Vector3(0.42, 0.86, -0.28), 1.85], [Vector3(-0.6, 0.25, 0.75), 1.45], [Vector3(0.65, 0.1, 0.75), 1.45], [Vector3.DOWN, 1.4]]]]},
	"potside": {"name": "Iron pot, outside", "material": "metal", "zone": true, "size": Vector3(0.48, 0.38, 0.48), "at": Vector3(10.9, 1.07, -8.4), "tag": Vector3(0, 0.3, 0),
		"parts": [["turned", [Vector2(0.14, -0.19), Vector2(0.24, -0.05), Vector2(0.23, 0.18)]]]},
}
const SIDES := 12

static func ids() -> Array: return TABLE.keys()

static func title(id: String) -> String: return TABLE[id].name if TABLE.has(id) else id

## The ids of the bodies that move, in table order: exactly what a save holds a place for.
static func movable() -> Array: return ids().filter(func(id: String) -> bool: return TABLE[id].has("mass"))

## The name tag's place in the body's own space.
static func tag(id: String) -> Vector3: return TABLE[id].get("tag", Vector3(0, 0.5, 0))

## The physics body with its shapes and metas, not placed yet.
static func body(id: String) -> PhysicsBody3D:
	var row: Dictionary = TABLE[id]
	var out: PhysicsBody3D
	if row.has("mass"):
		var rigid := RigidBody3D.new()
		rigid.mass = row.mass
		rigid.linear_damp = 0.6
		rigid.angular_damp = 1.5
		# A push can send a small thing further in one step than it is wide.
		rigid.continuous_cd = row.mass < 1.0
		if row.has("slide"):
			rigid.physics_material_override = PhysicsMaterial.new()
			rigid.physics_material_override.friction = row.slide
		out = rigid
	else: out = StaticBody3D.new()
	out.name = id
	out.set_meta("target_id", id)
	out.set_meta("material", row.material)
	for part in shapes(id):
		var shape := CollisionShape3D.new()
		shape.shape = part[0]
		shape.position = part[1]
		out.add_child(shape)
	return out

## The collision shapes, as [Shape3D, offset]. Parts: box size (offset); turned [radius, height]... round the y axis; lying: the same
## round the x axis; stone seed: a rough stone that fills the row's size; cut [normal, distance]...: what those planes leave.
static func shapes(id: String) -> Array:
	var out := []
	for part in TABLE[id].parts:
		var shape: Shape3D
		if part[0] == "box":
			shape = BoxShape3D.new()
			shape.size = part[1]
		else:
			shape = ConvexPolygonShape3D.new()
			match part[0]:
				"turned": shape.points = _turned(part[1], Basis.IDENTITY)
				"lying": shape.points = _turned(part[1], Basis(Vector3.BACK, PI * 0.5))
				"stone": shape.points = _stone(part[1], TABLE[id].size * 0.5)
				"cut": shape.points = _cut(part[1])
		out.append([shape, part[2] if part.size() > 2 else Vector3.ZERO])
	return out

static func _turned(profile: Array, turn: Basis) -> PackedVector3Array:
	var points := PackedVector3Array()
	for ring: Vector2 in profile:
		for k in SIDES: points.append(turn * Vector3(cos(TAU * k / SIDES) * ring.x, ring.y, sin(TAU * k / SIDES) * ring.x))
	return points

static func _stone(seed_value: int, half: Vector3) -> PackedVector3Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	# a tilted top, a flat foot, five leaning sides and five slanting shoulders: no two faces square to each other
	var planes := [[Vector3(rng.randf_range(-0.3, 0.3), 1, rng.randf_range(-0.3, 0.3)), 0.86], [Vector3.DOWN, 0.94]]
	for k in 5:
		var a := TAU * (k + rng.randf_range(-0.25, 0.25)) / 5
		planes.append([Vector3(cos(a), rng.randf_range(-0.15, 0.35), sin(a)), rng.randf_range(0.78, 0.95)])
		a += TAU * rng.randf_range(0.35, 0.65) / 5
		planes.append([Vector3(cos(a), rng.randf_range(0.6, 1.3), sin(a)), rng.randf_range(0.62, 0.84)])
	var points := _cut(planes)
	for i in points.size(): points[i] *= half
	return points

static func _cut(planes: Array) -> PackedVector3Array:
	var list: Array[Plane] = []
	for cut in planes: list.append(Plane((cut[0] as Vector3).normalized(), cut[1]))
	return Geometry3D.compute_convex_mesh_points(list)

## Where a body starts, over the ground found by ground(Vector3) -> float (the height under a point). A hanging one needs
## the transforms already placed.
static func spawn(id: String, ground: Callable, placed: Dictionary) -> Transform3D:
	var row: Dictionary = TABLE[id]
	if row.has("hang"):
		var from: Transform3D = placed[row.hang.from]
		return Transform3D(from.basis, from * row.hang.hook - Vector3(0, row.hang.drop, 0))
	var at: Vector3 = row.at
	return Transform3D(Basis(Vector3.UP, row.get("turn", 0.0)), Vector3(at.x, ground.call(at) + at.y, at.z))

## Whether a saved place is one the body can be in: a hanging one cannot be further from its hook than its rope.
static func within_reach(id: String, at: Vector3, placed: Dictionary) -> bool:
	var row: Dictionary = TABLE[id]
	return not row.has("hang") or at.distance_to(placed[row.hang.from] * row.hang.hook) <= row.hang.drop + 0.15
