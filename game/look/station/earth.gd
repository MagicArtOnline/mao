extends RefCounted
## The editable site of the station look: one smooth surface over the solid cells, and what lies on it.
##   mesh      the surface, for the eye and (as "shape") for the hand: what you see is what you touch;
##   dressing  grass where the old turf still lies, clods where it was dug, stones and roots in the cuts. It never collides.
## The cells stay the only truth. SmoothEarth.cs makes the surface from them; this file reads the cells and gives it materials.
## The land around the site (y below GROUND) counts as solid earth, so a hole dug at the border has a wall.
const Kit = preload("res://look/station/mesh_kit.gd")
const Paint = preload("res://look/station/paint.gd")
const Plants = preload("res://look/station/plants.gd")
const Land = preload("res://look/station/land.gd")
const Smooth = preload("res://look/station/SmoothEarth.cs")
const SIZE := Vector3i(16, 8, 16)
## Height of the surrounding ground, in cells of the site.
const GROUND := 2
## An edit can move the surface this many cells away (SmoothEarth.Margin), so chunks that near are built again.
const MARGIN := 2
## Columns around a chunk that its untouched ground depends on (SmoothEarth.Around).
const AROUND := 6
## Points per cell edge of the surface's lattice (SmoothEarth.Cuts).
const CUTS := 4

var paint: Paint
var _smooth = Smooth.new()
var _lump: ArrayMesh
var _root: ArrayMesh

func _init(a_paint: Paint, land: Land) -> void:
	paint = a_paint
	var kit := Kit.new(70)
	kit.rock(Transform3D(Basis.from_scale(Vector3(1.0, 0.7, 0.85)), Vector3.ZERO), kit.stone_planes(5), 1, 12.0)
	_lump = kit.mesh()
	_root = _root_mesh()
	var worn := PackedFloat32Array()
	for x in SIZE.x * CUTS + 1:
		for z in SIZE.z * CUTS + 1: worn.append(land.worn(Vector2(x, z) / CUTS + Land.SITE.position))
	_smooth.SetWorn(worn)

static func _inside(cell: Vector3i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.z >= 0 and cell.x < SIZE.x and cell.y < SIZE.y and cell.z < SIZE.z

func build(solid: Callable, original: Callable, x0: int, x1: int, z0: int, z1: int, size_y: int) -> Dictionary:
	var now := PackedByteArray()
	var before := PackedByteArray()
	var known := original.is_valid()
	var any := false
	for x in range(x0 - MARGIN, x1 + MARGIN):
		for y in range(-MARGIN, size_y + MARGIN):
			for z in range(z0 - MARGIN, z1 + MARGIN):
				var cell := Vector3i(x, y, z)
				if not _inside(cell):
					var around := 1 if y < GROUND else 0
					now.append(around)
					before.append(around)
					continue
				var here: bool = solid.call(cell)
				now.append(1 if here else 0)
				before.append(1 if (original.call(cell) if known else here) else 0)
				any = any or (here and x >= x0 and x < x1 and z >= z0 and z < z1)
	if not any: return {"mesh": null, "faces": 0}
	var columns := PackedFloat32Array() if _smooth.Knows(before, x0, z0) else _columns(original if known else solid, x0, x1, z0, z1, size_y)
	var built: Dictionary = _smooth.Build(now, before, columns, x0, x1, z0, z1, size_y)
	if built.indices.is_empty(): return {"mesh": null, "faces": 0}
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(built.soup)
	return {"mesh": _mesh(built), "shape": shape, "faces": built.indices.size() / 3, "dressing": _dressing(built)}

## The top of every column before any edit, with the margin the untouched ground needs (SmoothEarth.Around).
static func _columns(original: Callable, x0: int, x1: int, z0: int, z1: int, size_y: int) -> PackedFloat32Array:
	var tops := PackedFloat32Array()
	for x in range(x0 - AROUND, x1 + AROUND):
		for z in range(z0 - AROUND, z1 + AROUND):
			var top := GROUND
			if x >= 0 and z >= 0 and x < SIZE.x and z < SIZE.z:
				top = size_y
				while top > 0 and not original.call(Vector3i(x, top - 1, z)): top -= 1
			tops.append(top)
	return tops

func _mesh(built: Dictionary) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = built.points
	arrays[Mesh.ARRAY_NORMAL] = built.normals
	arrays[Mesh.ARRAY_COLOR] = built.colors
	arrays[Mesh.ARRAY_TEX_UV] = built.depths
	arrays[Mesh.ARRAY_TEX_UV2] = built.marks
	arrays[Mesh.ARRAY_INDEX] = built.indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, paint.shared("earth"))
	return mesh

func _dressing(built: Dictionary) -> Node3D:
	var node := Node3D.new()
	node.name = "dressing"
	Plants.fields(node, paint, built.grass_near, built.grass_far)
	_scatter(node, _lump, paint.shared("rock", {"base": Color(0.36, 0.285, 0.225), "moss": 0.0}, "clod"), built.clods)
	_scatter(node, _lump, paint.shared("rock", {"base": Color(0.385, 0.375, 0.36), "moss": 0.25}, "embedded"), built.stones)
	_scatter(node, _root, paint.shared("wood", {"grain": 0.3}, "root"), built.roots)
	return node

static func _scatter(node: Node3D, mesh: Mesh, material: Material, rows: PackedFloat32Array) -> void:
	if rows.is_empty(): return
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = rows.size() / 12
	many.buffer = rows
	var shown := MultiMeshInstance3D.new()
	shown.multimesh = many
	shown.material_override = material
	shown.visibility_range_end = 40.0
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(shown)

## A few thin roots, one metre long before scaling: out of the cut along x, then hanging.
static func _root_mesh() -> ArrayMesh:
	var kit := Kit.new(77)
	for i in 3:
		var points := PackedVector3Array()
		var radii := PackedFloat32Array()
		var turn := kit.rng.randf_range(-0.9, 0.9)
		var long := kit.rng.randf_range(0.6, 1.0)
		for k in 5:
			var t := k / 4.0
			points.append(Vector3((0.42 * t - 0.25 * t * t) * long, 0.10 * sin(t * 3.0) - 0.85 * t * t * long, turn * 0.5 * t + 0.05 * sin(t * 9.0 + i)))
			radii.append(lerpf(0.045, 0.010, t))
		kit.tube(points, radii, 4, Color("5b4738"), 0.1)
	return kit.mesh()
