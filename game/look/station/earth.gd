extends RefCounted
## The editable site of the station look: one smooth surface over the solid cells, and what lies on it.
##   mesh      the surface, for the eye and (as "shapes") for the hand: what you see is what you touch;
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
var _worn := PackedFloat32Array()
## One mesher for each chunk seen so far, by its columns, so chunks can be built at the same time.
var _smooth := {}
## The collision shapes each chunk was given last: pieces an edit does not move are used again, as making one is slow.
var _touch := {}
var _lump: ArrayMesh
var _root: ArrayMesh

func _init(a_paint: Paint, land: Land) -> void:
	paint = a_paint
	var kit := Kit.new(70)
	kit.rock(Transform3D(Basis.from_scale(Vector3(1.0, 0.7, 0.85)), Vector3.ZERO), kit.stone_planes(5), 1, 12.0)
	_lump = kit.mesh()
	_root = _root_mesh()
	for x in SIZE.x * CUTS + 1:
		for z in SIZE.z * CUTS + 1: _worn.append(land.worn(Vector2(x, z) / CUTS + Land.SITE.position))

func prepare(solid: Callable, original: Callable, chunks: Array[Rect2i], size_y: int) -> void:
	if chunks.is_empty(): return
	var all := chunks[0]
	for c in chunks: all = all.merge(c)
	var cells := _read(solid, original, all, size_y)
	for c in chunks: _start(cells, solid, original, c, size_y)

func build(solid: Callable, original: Callable, x0: int, x1: int, z0: int, z1: int, size_y: int) -> Dictionary:
	var key := Rect2i(x0, z0, x1 - x0, z1 - z0)
	if not _smooth.has(key) or not _smooth[key].Started(): _start(_read(solid, original, key, size_y), solid, original, key, size_y)
	var built: Dictionary = _smooth[key].Finish()
	var last: Array = _touch.get(key, [])
	var shapes: Array[Shape3D] = []
	for i in built.touch.size():
		if built.touch[i] == null:
			shapes.append(last[i])
			continue
		var shape := ConcavePolygonShape3D.new()
		if not built.touch[i].is_empty(): shape.set_faces(built.touch[i])
		shapes.append(shape)
	_touch[key] = shapes
	if not built.has("indices") or built.indices.is_empty(): return {"mesh": null, "faces": 0}
	return {"mesh": _mesh(built), "shapes": shapes, "faces": built.indices.size() / 3, "dressing": _dressing(built)}

## The cells of the whole site, now and before any edit, x first, then y, then z: [now, before]. Only the columns within reach of
## the square are asked for; several chunks share one reading.
static func _read(solid: Callable, original: Callable, square: Rect2i, size_y: int) -> Array[PackedByteArray]:
	var near := square.grow(MARGIN).intersection(Rect2i(0, 0, SIZE.x, SIZE.z))
	var now := PackedByteArray()
	now.resize(SIZE.x * size_y * SIZE.z)
	for x in range(near.position.x, near.end.x):
		for y in size_y:
			for z in range(near.position.y, near.end.y):
				if solid.call(Vector3i(x, y, z)): now[(x * size_y + y) * SIZE.z + z] = 1
	if not original.is_valid(): return [now, now]
	var before := PackedByteArray()
	before.resize(now.size())
	for x in range(near.position.x, near.end.x):
		for y in size_y:
			for z in range(near.position.y, near.end.y):
				if original.call(Vector3i(x, y, z)): before[(x * size_y + y) * SIZE.z + z] = 1
	return [now, before]

## Sets the chunk's mesher to work; build waits for what it makes.
func _start(cells: Array[PackedByteArray], solid: Callable, original: Callable, square: Rect2i, size_y: int) -> void:
	if not _smooth.has(square):
		_smooth[square] = Smooth.new()
		_smooth[square].SetWorn(_worn)
	var smooth = _smooth[square]
	var x0 := square.position.x
	var x1 := square.end.x
	var z0 := square.position.y
	var z1 := square.end.y
	if not smooth.Take(cells[0], cells[1], x0, x1, z0, z1, size_y): return
	var columns := PackedFloat32Array() if smooth.Knows(x0, z0) else _columns(original if original.is_valid() else solid, x0, x1, z0, z1, size_y)
	smooth.Start(columns, x0, x1, z0, z1, size_y)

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
