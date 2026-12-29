extends RefCounted
## The one table of the things in the lab a spell can act on: what they are called, what they are made of, how heavy they are, the
## shape physics uses and where they start. The scene builds, names, saves, restores and resets bodies from here and nowhere
## else. The rules' side (heat capacity, whether a push may move it) is the core's catalogue (LabBodies.cs, DESIGN 3.7);
## test_lab_objects.gd holds the two together. Masses, sizes and places are temporary lab values, not balance.
##
## Things of a kind share a row: "also" holds what each further one has of its own (its place, or its scale), and they get the ids
## crate_2, crate_3 and so on, as in the core's catalogue. Row for one body: of(id).
##
## To add a body: a row in LabBodies.cs, a row here, and, if a look should draw it specially, a case in game/look/station/objects.gd.
##
## Row: name; material (stone, wood, metal, clay or cloth, given to every body as meta "material"); size (the box around it);
## at (x, height of the body's origin over the ground, z), or over y = 0 with level: true; turn (radians about y); parts (see shapes()).
## Movable ones add mass (kg) and slide (friction). hang: {from, hook (in that body's space), drop}: it hangs there on a joint.
## tag: where its name stands, in the body's space. scale: of the whole thing. zone: true for a thermal zone (DESIGN 3.6) that has a body of its own here.
const TABLE := {
	"amber": {"name": "Amber stone", "material": "stone", "mass": 2.0, "size": Vector3(0.7, 0.7, 0.7), "at": Vector3(-0.8, 0.45, -0.5), "parts": [["box", Vector3(0.7, 0.7, 0.7)]]},
	"slate": {"name": "Slate stone", "material": "stone", "mass": 4.0, "size": Vector3(0.7, 0.7, 0.7), "at": Vector3(0.8, 0.45, -0.5), "parts": [["box", Vector3(0.7, 0.7, 0.7)]]},
	"bench": {"name": "Bench", "material": "wood", "size": Vector3(2.0, 1.0, 0.9), "at": Vector3(2.8, 0.5, 2.0),
		"parts": [["box", Vector3(2.0, 1.0, 0.9)], ["box", Vector3(0.24, 0.38, 0.56), Vector3(0.62, 0.69, 0.02)], ["box", Vector3(0.18, 0.17, 0.14), Vector3(0.20, 0.585, -0.21)]]},
	"crate": {"name": "Wooden crate", "material": "wood", "mass": 1.4, "slide": 0.5, "size": Vector3(0.66, 0.48, 0.52), "at": Vector3(-4.3, 0.25, -0.7), "turn": 0.35,
		"also": [{"at": Vector3(13.79, 0.25, -11.88), "turn": -0.27}, {"at": Vector3(10.6, 0.25, -4.1), "turn": 0.5}, {"at": Vector3(9.4, 0.25, 5.4), "turn": 0.2}, {"at": Vector3(9.6, 0.25, 4.4), "turn": -0.3}],
		"parts": [["hull", [Vector3(-0.29, -0.24, -0.22), Vector3(0.29, -0.24, -0.22), Vector3(0.29, -0.24, 0.22), Vector3(-0.29, -0.24, 0.22), Vector3(-0.32, 0.22, -0.255), Vector3(0.32, 0.22, -0.255), Vector3(0.32, 0.22, 0.255), Vector3(-0.32, 0.22, 0.255)]]]},
	"barrel": {"name": "Empty cask", "material": "wood", "mass": 2.0, "slide": 0.5, "size": Vector3(0.62, 0.82, 0.62), "at": Vector3(-5.3, 0.42, -0.3), "also": [{"at": Vector3(14.62, 0.42, -11.66)}],
		"parts": [["turned", [Vector2(0.235, -0.41), Vector2(0.30, -0.14), Vector2(0.30, 0.14), Vector2(0.235, 0.41)]]]},
	"log": {"name": "Log", "material": "wood", "mass": 2.4, "slide": 0.6, "size": Vector3(1.2, 0.34, 0.34), "at": Vector3(-4.0, 0.18, 2.3), "turn": 0.5,
		"also": [{"at": Vector3(10.5, 0.18, -10.35), "turn": -0.15}, {"at": Vector3(12.75, 0.18, -7.85), "turn": -1.35}], "parts": [["lying", [Vector2(0.155, -0.6), Vector2(0.165, 0.0), Vector2(0.15, 0.6)]]]},
	"sack": {"name": "Grain sack", "material": "cloth", "mass": 1.2, "slide": 0.8, "size": Vector3(0.54, 0.6, 0.54), "at": Vector3(-4.7, 0.31, 0.5), "turn": -0.4, "parts": [["turned", [Vector2(0.20, -0.30), Vector2(0.27, -0.15), Vector2(0.23, 0.06), Vector2(0.08, 0.30)]]]},
	"jar": {"name": "Clay jar", "material": "clay", "mass": 0.8, "slide": 0.6, "size": Vector3(0.40, 0.46, 0.40), "at": Vector3(4.5, 0.24, 2.5), "parts": [["turned", [Vector2(0.12, -0.23), Vector2(0.20, 0.0), Vector2(0.15, 0.13), Vector2(0.09, 0.23)]]]},
	"bucket": {"name": "Bucket", "material": "wood", "mass": 0.7, "slide": 0.6, "size": Vector3(0.33, 0.30, 0.33), "at": Vector3(12.97, 0.16, -12.1), "turn": 0.2, "also": [{"at": Vector3(-9.45, 0.16, 0.3), "turn": 0.3}],
		"parts": [["turned", [Vector2(0.12, -0.15), Vector2(0.165, 0.15)]]]},
	"pebble": {"name": "Small stone", "material": "stone", "mass": 0.4, "slide": 0.7, "size": Vector3(0.24, 0.17, 0.20), "at": Vector3(3.9, 0.10, -0.2), "turn": 0.8, "parts": [["stone", 3]]},
	"cobble": {"name": "Loose stone", "material": "stone", "mass": 1.1, "slide": 0.7, "size": Vector3(0.40, 0.29, 0.34), "at": Vector3(3.4, 0.16, -0.9), "turn": 2.1, "parts": [["stone", 5]]},
	"boulder": {"name": "Heavy stone", "material": "stone", "mass": 6.0, "slide": 0.8, "size": Vector3(0.80, 0.58, 0.70), "at": Vector3(4.7, 0.30, -1.1), "turn": 0.4, "parts": [["stone", 8]]},
	"post": {"name": "Lantern post", "material": "wood", "size": Vector3(0.24, 2.2, 0.24), "at": Vector3(5.8, 0.0, 0.6), "turn": 0.35, "tag": Vector3(0, 1.5, 0),
		"parts": [["box", Vector3(0.18, 2.2, 0.18), Vector3(0, 1.1, 0)], ["box", Vector3(0.75, 0.10, 0.10), Vector3(-0.40, 2.02, 0)]]},
	"lantern": {"name": "Hanging lantern", "material": "metal", "mass": 1.4, "size": Vector3(0.24, 0.36, 0.24), "hang": {"from": "post", "hook": Vector3(-0.66, 1.97, 0), "drop": 0.52},
		"parts": [["turned", [Vector2(0.11, -0.18), Vector2(0.12, 0.06), Vector2(0.03, 0.18)]]]},
	"wall": {"name": "Hut", "material": "wood", "size": Vector3(4.2, 2.3, 3.6), "at": Vector3(14.2, 0.0, -14.6), "turn": -0.62, "tag": Vector3(1.1, 1.75, 1.8),
		"parts": [["box", Vector3(1.0, 2.2, 0.24), Vector3(-1.55, 1.2, 1.67)], ["box", Vector3(1.75, 2.2, 0.24), Vector3(1.12, 1.2, 1.67)], ["box", Vector3(4.1, 2.2, 0.24), Vector3(0, 1.2, -1.67)],
			["box", Vector3(0.24, 2.2, 3.5), Vector3(-1.97, 1.2, 0)], ["box", Vector3(0.24, 2.2, 3.5), Vector3(1.97, 1.2, 0)],
			["hull", [Vector3(0, 2.3, -2.2), Vector3(0, 2.3, 2.2), Vector3(0, 4.5, -2.2), Vector3(0, 4.5, 2.2), Vector3(2.8, 1.98, -2.2), Vector3(2.8, 1.98, 2.2)]],
			["hull", [Vector3(0, 2.3, -2.2), Vector3(0, 2.3, 2.2), Vector3(0, 4.5, -2.2), Vector3(0, 4.5, 2.2), Vector3(-2.8, 1.98, -2.2), Vector3(-2.8, 1.98, 2.2)]],
			["beam", Vector3(2.30, 0.0, -0.75), Vector3(2.55, 4.85, -0.75), 0.95], ["beam", Vector3(-0.98, 1.0, 1.77), Vector3(-1.34, 1.0, 2.70), 1.75, 0.08]]},
	"rock": {"name": "Split rock", "material": "stone", "size": Vector3(2.8, 2.6, 2.3), "at": Vector3(-11.2, 0.85, -11.4), "turn": 0.7, "tag": Vector3(0, 0.6, 0),
		"parts": [["cut", [[Vector3(-0.92, 0.30, 0.12), 1.60], [Vector3(0.88, 0.34, 0.22), 1.60], [Vector3(-0.15, 0.25, 0.95), 1.12], [Vector3(0.2, 0.2, -0.95), 1.15], [Vector3(-0.35, 0.93, 0.1), 1.80],
			[Vector3(0.42, 0.86, -0.28), 1.85], [Vector3(-0.6, 0.25, 0.75), 1.45], [Vector3(0.65, 0.1, 0.75), 1.45], [Vector3.DOWN, 1.4]]]]},
	"potside": {"name": "Iron pot, outside", "material": "metal", "zone": true, "size": Vector3(0.48, 0.38, 0.48), "at": Vector3(10.9, 1.07, -8.4), "tag": Vector3(0, 0.3, 0),
		"parts": [["turned", [Vector2(0.14, -0.19), Vector2(0.24, -0.05), Vector2(0.23, 0.18)]]]},
	"hearth": {"name": "Fire place", "material": "stone", "size": Vector3(2.1, 2.0, 2.1), "at": Vector3(10.9, 0.0, -8.4), "tag": Vector3(0, 0.6, 0),
		"parts": [["turned", [Vector2(1.05, -0.1), Vector2(1.05, 0.16), Vector2(0.75, 0.28), Vector2(0.15, 0.46)]], ["beam", Vector3(0.96, 0, 0.35), Vector3(-0.09, 2.0, -0.03), 0.08],
			["beam", Vector3(-0.78, 0, 0.66), Vector3(0.08, 2.0, -0.06), 0.08], ["beam", Vector3(-0.18, 0, -1.0), Vector3(0.02, 2.0, 0.10), 0.08]]},
	"mast": {"name": "Instrument mast", "material": "wood", "size": Vector3(1.6, 12.4, 1.6), "at": Vector3(5.2, 0.0, -22.0), "tag": Vector3(0, 1.7, 0),
		"parts": [["beam", Vector3(0, -0.2, 0), Vector3(0.13, 12.4, 0), 0.40], ["beam", Vector3(1.18, -0.1, 0.65), Vector3(0.11, 2.7, 0.06), 0.18], ["beam", Vector3(-1.15, -0.1, 0.70), Vector3(-0.10, 2.7, 0.06), 0.18], ["beam", Vector3(-0.02, -0.1, -1.35), Vector3(0, 2.7, -0.12), 0.18]]},
	"bridge": {"name": "Plank bridge", "material": "wood", "size": Vector3(5.0, 0.3, 1.4), "at": Vector3(-11.92, 0.0, 1.6), "level": true, "tag": Vector3(0, 0.4, 0),
		"parts": [["hull", [Vector3(-2.65, -0.12, -0.68), Vector3(-2.65, -0.12, 0.68), Vector3(2.65, -0.12, -0.68), Vector3(2.65, -0.12, 0.68), Vector3(-2.3, 0.17, -0.68), Vector3(-2.3, 0.17, 0.68), Vector3(2.3, 0.17, -0.68), Vector3(2.3, 0.17, 0.68)]]]},
	"woodpile": {"name": "Stacked firewood", "material": "wood", "size": Vector3(0.72, 0.62, 1.4), "at": Vector3(15.95, 0.0, -12.37), "turn": -0.62, "tag": Vector3(0, 0.75, 0),
		"parts": [["hull", [Vector3(-0.35, -0.05, -0.69), Vector3(-0.35, -0.05, 0.69), Vector3(0.35, -0.05, -0.69), Vector3(0.35, -0.05, 0.69), Vector3(-0.35, 0.60, -0.32), Vector3(-0.35, 0.60, 0.32), Vector3(0.35, 0.60, -0.32), Vector3(0.35, 0.60, 0.32)]]]},
	"shelter": {"name": "Thermometer shelter", "material": "wood", "size": Vector3(0.9, 2.2, 0.9), "at": Vector3(9.6, 0.0, -3.4), "turn": -0.3, "tag": Vector3(0, 2.3, 0),
		"parts": [["beam", Vector3(0, -0.2, 0), Vector3(0, 1.25, 0), 0.15], ["box", Vector3(0.74, 0.86, 0.74), Vector3(0, 1.68, 0)]]},
	"gauge": {"name": "Rain gauge", "material": "metal", "size": Vector3(0.28, 1.2, 0.28), "at": Vector3(10.5, 0.0, -2.5), "tag": Vector3(0, 1.3, 0),
		"parts": [["turned", [Vector2(0.05, -0.2), Vector2(0.08, 0.72), Vector2(0.14, 1.14)]]]},
	"rail": {"name": "Fence", "material": "wood", "size": Vector3(5.4, 1.1, 0.16), "at": Vector3(-8.7, 0.0, 2.95), "turn": 1.57, "tag": Vector3(0, 1.1, 0), "also": [{"at": Vector3(6.2, 0.0, 6.8), "turn": 0.03}],
		"parts": [["beam", Vector3(-2.65, 0.74, 0), Vector3(0, 0.70, 0.02), 0.12, 0.07], ["beam", Vector3(0, 0.71, -0.02), Vector3(2.65, 0.75, 0.01), 0.12, 0.07], ["beam", Vector3(-2.6, -0.3, 0), Vector3(-2.57, 0.92, 0.02), 0.13], ["beam", Vector3(0, -0.3, 0), Vector3(-0.03, 0.94, 0.0), 0.13], ["beam", Vector3(2.6, -0.3, 0), Vector3(2.64, 0.90, -0.02), 0.13]]},
	"pole": {"name": "Measuring pole", "material": "wood", "size": Vector3(0.10, 1.6, 0.10), "at": Vector3(8.9, 0.0, -1.7), "tag": Vector3(0, 1.7, 0), "also": [{"at": Vector3(9.2, 0.0, 0.6), "turn": 1.0}, {"at": Vector3(-12.6, 0.0, -3.0), "turn": 2.2}],
		"parts": [["beam", Vector3(0, -0.2, 0), Vector3(0.06, 1.52, 0), 0.08]]},
	"outcrop": {"name": "Rocks", "material": "stone", "size": Vector3(3.6, 1.8, 3.2), "scale": 0.7, "at": Vector3(17.8, 0.22, -13.0), "tag": Vector3(0, 1.0, 0),
		"also": [{"at": Vector3(6.9, 0.22, -21.4), "scale": 0.5, "turn": 2.0}, {"at": Vector3(-9.9, 0.22, 4.6), "scale": 0.5, "turn": 4.0}, {"at": Vector3(-17.5, 0.22, -4.0), "scale": 1.0, "turn": 0.6}, {"at": Vector3(17.0, 0.22, -2.5), "scale": 0.9, "turn": 2.6},
			{"at": Vector3(-3.0, 0.22, -21.5), "scale": 0.9, "turn": 1.2}, {"at": Vector3(12.4, 0.22, 1.2), "scale": 0.6, "turn": 3.4}, {"at": Vector3(-19.0, 0.22, -20.0), "scale": 1.7, "turn": 5.0}, {"at": Vector3(-13.2, 0.22, -10.5), "scale": 0.62, "turn": 5.4}, {"at": Vector3(-9.2, 0.22, -9.9), "scale": 0.42, "turn": 3.0}],
		"parts": [["stone", 11, Vector3.ZERO, Vector3(2.3, 1.8, 2.0)], ["stone", 14, Vector3(-1.15, -0.25, 1.0), Vector3(1.4, 1.0, 1.2)]]},
}
const SIDES := 12

static var _rows := _all_rows()

## One row for each body: the table with "also" written out.
static func _all_rows() -> Dictionary:
	var out := {}
	for kind in TABLE:
		var row: Dictionary = TABLE[kind].duplicate()
		var also: Array = row.get("also", [])
		row.erase("also")
		row.kind = kind
		out[kind] = row
		for i in also.size(): out["%s_%d" % [kind, i + 2]] = row.merged(also[i], true)
	for id in out: out[id].size *= out[id].get("scale", 1.0)
	return out

static func ids() -> Array: return _rows.keys()

static func of(id: String) -> Dictionary: return _rows[id]

static func title(id: String) -> String: return of(id).name if _rows.has(id) else id

## The name with its number where there are several, for a list.
static func title_in_list(id: String) -> String:
	return title(id) + (" " + id.get_slice("_", 1) if id.contains("_") else "")

## The ids of the bodies that move, in table order: exactly what a save holds a place for.
static func movable() -> Array: return ids().filter(func(id: String) -> bool: return of(id).has("mass"))

## The name tag's place in the body's own space.
static func tag(id: String) -> Vector3: return of(id).get("tag", Vector3(0, 0.5, 0)) * of(id).get("scale", 1.0)

## The physics body with its shapes and metas, not placed yet.
static func body(id: String) -> PhysicsBody3D:
	var row: Dictionary = of(id)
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
	out.set_meta("kind", row.kind)
	for part in shapes(id):
		var shape := CollisionShape3D.new()
		shape.shape = part[0]
		shape.position = part[1]
		out.add_child(shape)
	return out

## The collision shapes, as [Shape3D, offset]. Parts: box size (offset); turned [radius, height]... round the y axis; lying: the same
## round the x axis; stone seed (offset, size): a rough stone that fills that size, or the row's; cut [normal, distance]...: what those
## planes leave; hull points...; beam from, to, width (depth): a timber, wide across and deep level, given as its eight corners, end by end.
static func shapes(id: String) -> Array:
	var out := []
	var scale: float = of(id).get("scale", 1.0)
	for part in of(id).parts:
		var offset: Vector3 = part[2] * scale if part.size() > 2 and part[0] in ["box", "stone"] else Vector3.ZERO
		if part[0] == "box":
			var box := BoxShape3D.new()
			box.size = part[1] * scale
			out.append([box, offset])
			continue
		var points: PackedVector3Array
		match part[0]:
			"turned": points = _turned(part[1], Basis.IDENTITY)
			"lying": points = _turned(part[1], Basis(Vector3.BACK, PI * 0.5))
			"stone": points = _stone(part[1], part[3] * 0.5 if part.size() > 3 else of(id).size * 0.5 / scale)
			"cut": points = _cut(part[1])
			"hull": points = PackedVector3Array(part[1])
			"beam": points = _beam(part[1], part[2], part[3], part[4] if part.size() > 4 else part[3])
		for i in points.size(): points[i] *= scale
		var hull := ConvexPolygonShape3D.new()
		hull.points = points
		out.append([hull, offset])
	return out

static func _beam(a: Vector3, b: Vector3, width: float, depth: float) -> PackedVector3Array:
	var along := (b - a).normalized()
	var level := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
	var across := level.cross(along)
	var points := PackedVector3Array()
	for end: Vector3 in [a, b]:
		for corner in [[-1, -1], [1, -1], [1, 1], [-1, 1]]: points.append(end + across * width * 0.5 * corner[0] + level * depth * 0.5 * corner[1])
	return points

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
	var row: Dictionary = of(id)
	if row.has("hang"):
		var from: Transform3D = placed[row.hang.from]
		return Transform3D(from.basis, from * row.hang.hook - Vector3(0, row.hang.drop, 0))
	var at: Vector3 = row.at
	return Transform3D(Basis(Vector3.UP, row.get("turn", 0.0)), Vector3(at.x, (0.0 if row.get("level", false) else float(ground.call(at))) + at.y * row.get("scale", 1.0), at.z))

## Whether a saved place is one the body can be in: a hanging one cannot be further from its hook than its rope.
static func within_reach(id: String, at: Vector3, placed: Dictionary) -> bool:
	var row: Dictionary = of(id)
	return not row.has("hang") or at.distance_to(placed[row.hang.from] * row.hang.hook) <= row.hang.drop + 0.15
