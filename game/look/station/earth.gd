extends RefCounted
## The editable site of the station look. From one chunk of cells it makes three things:
##   mesh      the exposed cell faces, exactly: this is the collision shape, and nothing here bends it;
##   drawn     the same faces cut finer, with worn edges, ledges and normals to match: what the player sees instead;
##   dressing  grass on turf that is still there, clods on fresh ground, stones in the lower layers. It never collides.
## Every shift of a drawn point depends only on where the point is and which cells are solid around it, so faces and chunks
## always meet without a gap. The land around the site (y below GROUND) counts as solid earth, so a hole dug at the border has
## a wall to look at.
const Kit = preload("res://look/station/mesh_kit.gd")
const Paint = preload("res://look/station/paint.gd")
const Plants = preload("res://look/station/plants.gd")
const SIZE := Vector3i(16, 8, 16)
## Height of the surrounding ground, in cells of the site.
const GROUND := 2
## Pieces per cell edge in the drawn mesh, and how far around a point the earth is averaged to find worn edges (metres).
const CUTS := 4
const REACH := 0.34
## How far a right-angled edge is worn back, and how rough the sides are.
const WEAR := 0.52
const ROUGH := 0.075
## direction -> [u, v, corner of the face]; u x v points out.
const FACES := {
	Vector3i.RIGHT: [Vector3i(0, 1, 0), Vector3i(0, 0, 1), Vector3i(1, 0, 0)],
	Vector3i.LEFT: [Vector3i(0, 0, 1), Vector3i(0, 1, 0), Vector3i(0, 0, 0)],
	Vector3i.UP: [Vector3i(0, 0, 1), Vector3i(1, 0, 0), Vector3i(0, 1, 0)],
	Vector3i.DOWN: [Vector3i(1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, 0)],
	Vector3i.BACK: [Vector3i(1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, 0, 1)],
	Vector3i.FORWARD: [Vector3i(0, 1, 0), Vector3i(1, 0, 0), Vector3i(0, 0, 0)],
}
const SIDES := [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.FORWARD, Vector3i.BACK]

var paint: Paint
var _rough := FastNoiseLite.new()
var _clump: ArrayMesh
var _lumps: Array = []
# the chunk being built: earth now and earth before any edit, with one cell of margin, and the original top of each column
var _low: Vector3i
var _span: Vector3i
var _now := PackedByteArray()
var _before := PackedByteArray()
var _tops := PackedInt32Array()
var _verts := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _uvs := PackedVector2Array()
var _indices := PackedInt32Array()
var _grass_rows := PackedFloat32Array()
var _clods: Array = []
var _stones: Array = []

func _init(a_paint: Paint) -> void:
	paint = a_paint
	_rough.seed = 23
	_rough.frequency = 0.55
	_rough.fractal_octaves = 2
	_clump = Plants.blade_clump()
	for i in 2:
		var kit := Kit.new(70 + i)
		kit.rock(Transform3D(Basis.from_scale(Vector3(1.0, 0.7, 0.85)), Vector3.ZERO), kit.stone_planes(5), 2, 14.0)
		_lumps.append(kit.mesh())

static func _inside(cell: Vector3i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.z >= 0 and cell.x < SIZE.x and cell.y < SIZE.y and cell.z < SIZE.z

func _index(cell: Vector3i) -> int:
	var p := cell - _low
	return (p.x * _span.y + p.y) * _span.z + p.z

func _earth(cell: Vector3i) -> bool: return _now[_index(cell)] != 0
func _was_earth(cell: Vector3i) -> bool: return _before[_index(cell)] != 0
func _top(cell: Vector3i) -> int: return _tops[(cell.x - _low.x) * _span.z + cell.z - _low.z]

func build(solid: Callable, original: Callable, x0: int, x1: int, z0: int, z1: int, size_y: int) -> Dictionary:
	_read(solid, original, x0, x1, z0, z1, size_y)
	var exact := PackedVector3Array()
	var exact_normals := PackedVector3Array()
	var exact_indices := PackedInt32Array()
	var faces := 0
	_verts.clear(); _normals.clear(); _colors.clear(); _uvs.clear(); _indices.clear()
	_grass_rows.clear()
	_clods = [[], []]
	_stones = [[], []]
	for x in range(x0, x1):
		for z in range(z0, z1):
			for y in size_y:
				var cell := Vector3i(x, y, z)
				if _earth(cell):
					for direction in FACES:
						var beyond: Vector3i = cell + direction
						if _inside(beyond) and _earth(beyond): continue
						_exact_face(cell, direction, exact, exact_normals, exact_indices)
						faces += 1
						if not _earth(beyond): _face(cell, direction)
				else:
					for direction in SIDES:
						var beyond: Vector3i = cell + direction
						if not _inside(beyond) and _earth(beyond): _face(beyond, -direction)
	if faces == 0: return {"mesh": null, "faces": 0}
	return {"mesh": _commit(exact, exact_normals, exact_indices), "faces": faces, "drawn": _drawn(), "dressing": _dressing()}

## Reads the cells once, with a margin of one: the port answers through C#, so every cell is asked only once.
func _read(solid: Callable, original: Callable, x0: int, x1: int, z0: int, z1: int, size_y: int) -> void:
	_low = Vector3i(x0 - 1, -1, z0 - 1)
	_span = Vector3i(x1 - x0 + 2, size_y + 2, z1 - z0 + 2)
	_now.resize(_span.x * _span.y * _span.z)
	_tops.resize(_span.x * _span.z)
	var known := original.is_valid()
	_before.resize(_now.size())
	var i := 0
	for x in _span.x:
		for y in _span.y:
			for z in _span.z:
				var cell := _low + Vector3i(x, y, z)
				var here := _inside(cell)
				var earth: bool = solid.call(cell) if here else cell.y < GROUND
				_now[i] = 1 if earth else 0
				var was: bool = original.call(cell) if here and known else earth
				_before[i] = 1 if was else 0
				if y == 0: _tops[x * _span.z + z] = 0
				if was: _tops[x * _span.z + z] = cell.y + 1
				i += 1

static func _exact_face(cell: Vector3i, direction: Vector3i, verts: PackedVector3Array, normals: PackedVector3Array, indices: PackedInt32Array) -> void:
	var frame: Array = FACES[direction]
	var base := verts.size()
	var corner: Vector3i = cell + frame[2]
	for step: Vector3i in [Vector3i.ZERO, frame[0], frame[0] + frame[1], frame[1]]:
		verts.append(Vector3(corner + step))
		normals.append(Vector3(direction))
	indices.append_array([base, base + 2, base + 1, base, base + 3, base + 2])

static func _commit(verts: PackedVector3Array, normals: PackedVector3Array, indices: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _drawn() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if _verts.is_empty(): return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_INDEX] = _indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, paint.shared("earth"))
	return mesh

## How much of the box around p is earth (w) and which way it gets denser (xyz). One half and straight out on a flat face,
## less at an outer edge, more in an inner corner.
func _density(p: Vector3) -> Vector4:
	var low := (p - Vector3.ONE * REACH).floor()
	var high := (p + Vector3.ONE * REACH).floor()
	var part := (p + Vector3.ONE * REACH - high) / (2.0 * REACH)
	var base := _index(Vector3i(low))
	var step := Vector3i(high - low)
	var sx := step.x * _span.y * _span.z
	var sy := step.y * _span.z
	var wx := part.x if step.x else 1.0
	var wy := part.y if step.y else 1.0
	var wz := part.z if step.z else 1.0
	var a := float(_now[base]); var b := float(_now[base + step.z])
	var c := float(_now[base + sy]); var d := float(_now[base + sy + step.z])
	var e := float(_now[base + sx]); var f := float(_now[base + sx + step.z])
	var g := float(_now[base + sx + sy]); var h := float(_now[base + sx + sy + step.z])
	var ab := lerpf(a, b, wz); var cd := lerpf(c, d, wz); var ef := lerpf(e, f, wz); var gh := lerpf(g, h, wz)
	var near := lerpf(ab, cd, wy)
	var far := lerpf(ef, gh, wy)
	return Vector4(far - near, lerpf(cd - ab, gh - ef, wx), lerpf(lerpf(b - a, d - c, wy), lerpf(f - e, h - g, wy), wx), lerpf(near, far, wx))

## One exposed face, cut fine and worn, with what the earth shader needs at every point.
func _face(cell: Vector3i, direction: Vector3i) -> void:
	var frame: Array = FACES[direction]
	var u := Vector3(frame[0]) / CUTS
	var v := Vector3(frame[1]) / CUTS
	var corner := Vector3(cell + frame[2])
	var beyond := cell + direction
	var top := _top(cell)
	var fill := 0.0 if _was_earth(cell) else 1.0
	var fresh := 1.0 if fill > 0.0 or _was_earth(beyond) else 0.0
	var turf := 1.0 if fill == 0.0 and top == cell.y + 1 and not _earth(cell + Vector3i.UP) else 0.0
	var base := _verts.size()
	for j in CUTS + 1:
		for i in CUTS + 1:
			var p := corner + u * i + v * j
			var density := _density(p)
			var inward := Vector3(density.x, density.y, density.z).normalized()
			var steep := 1.0 - absf(inward.y)
			var shift := (0.5 - density.w) * WEAR
			# roughness grows where the ground is steep; the flat tops stay where the feet and the stones are
			shift += steep * ROUGH * (_rough.get_noise_3dv(p) + 0.6 * _rough.get_noise_2d(p.y * 3.1, 7.0))
			# where the site meets the land around it, the edge stays exactly where the land's own mesh begins
			if p.y == GROUND and (p.x == 0.0 or p.z == 0.0 or p.x == SIZE.x or p.z == SIZE.z): shift = 0.0
			_verts.append(p + inward * shift)
			_normals.append(-inward)
			_colors.append(Color(turf, fresh, fill, clampf(1.0 - (density.w - 0.5) * 1.3, 0.4, 1.0)))
			_uvs.append(Vector2(top - p.y, p.y))
	for j in CUTS:
		for i in CUTS:
			var a := base + j * (CUTS + 1) + i
			_indices.append_array([a, a + CUTS + 2, a + 1, a, a + CUTS + 1, a + CUTS + 2])
	_dress(cell, direction, top, turf > 0.0, fresh > 0.0, fill > 0.0)

func _dress(cell: Vector3i, direction: Vector3i, top: int, turf: bool, fresh: bool, fill: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([cell, direction])
	var at := Vector3(cell)
	if direction == Vector3i.UP:
		at.y += 1.0
		if turf: _turf(cell, at, rng)
		elif fresh:
			for i in rng.randi_range(2, 6 if fill else 4):
				var s := rng.randf_range(0.02, 0.065)
				_lump(_clods, at + Vector3(rng.randf(), s * 0.2, rng.randf()), s, rng)
			# what falls off a cut gathers at its foot
			for side: Vector3i in SIDES:
				if not _earth(cell + Vector3i.UP + side): continue
				for i in 3:
					var s := rng.randf_range(0.03, 0.09)
					_lump(_clods, at + Vector3(0.5, s * 0.1, 0.5) + Vector3(side) * 0.44 + Vector3(side.z, 0, side.x) * rng.randf_range(-0.5, 0.5), s, rng)
	elif direction != Vector3i.DOWN and not fill:
		var out := Vector3(direction)
		var across := Vector3(direction.z, 0, direction.x)
		var deep := top - cell.y > 1 or cell.y == 0
		if rng.randf() < (0.5 if deep else 0.22):
			var s := rng.randf_range(0.10, 0.19) if deep else rng.randf_range(0.04, 0.08)
			_lump(_stones, at + Vector3(0.5, rng.randf_range(0.15, 0.6), 0.5) + out * (0.5 - s * 0.35) + across * rng.randf_range(-0.32, 0.32), s, rng)

func _lump(list: Array, at: Vector3, size: float, rng: RandomNumberGenerator) -> void:
	list[rng.randi() % 2].append(Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, 0)).scaled(Vector3.ONE * size), at))

## Short dry grass in patches, longer where a step shelters it, hanging a little over an open edge.
func _turf(cell: Vector3i, at: Vector3, rng: RandomNumberGenerator) -> void:
	var patch := _rough.get_noise_2d(cell.x * 0.9 + 60.0, cell.z * 0.9)
	var dry := clampf(0.62 + patch * 0.6, 0.1, 1.0)
	for i in maxi(0, int(4.0 + patch * 9.0)):
		_tuft(at + Vector3(rng.randf_range(0.12, 0.88), -0.01, rng.randf_range(0.12, 0.88)), rng.randf_range(0.07, 0.17), dry, rng)
	for side: Vector3i in SIDES:
		var across := Vector3(side.z, 0, side.x)
		var middle := at + Vector3(0.5, 0, 0.5)
		if not _earth(cell + side):
			for i in 4: _tuft(middle + Vector3(side) * 0.37 + across * rng.randf_range(-0.5, 0.5) + Vector3(0, -0.05, 0), rng.randf_range(0.12, 0.22), dry, rng)
		elif _earth(cell + side + Vector3i.UP) and _was_earth(cell + side + Vector3i.UP):
			for i in 3: _tuft(middle + Vector3(side) * 0.42 + across * rng.randf_range(-0.5, 0.5), rng.randf_range(0.16, 0.34), dry * 0.8, rng)

func _tuft(at: Vector3, tall: float, dry: float, rng: RandomNumberGenerator) -> void:
	_grass_rows.append_array(Plants.clump_row(at, tall, rng.randf() * TAU, clampf(dry + rng.randf_range(-0.2, 0.2), 0.0, 1.0), rng.randf(), rng.randf_range(0.8, 1.15)))

func _dressing() -> Node3D:
	var node := Node3D.new()
	node.name = "dressing"
	if not _grass_rows.is_empty(): node.add_child(Plants.clump_field(_clump, _grass_rows, paint.shared("grass")))
	for i in 2:
		if not _clods[i].is_empty(): Paint.add_many(node, _lumps[i], paint.shared("rock", {"base": Color(0.36, 0.285, 0.225), "moss": 0.0}, "clod"), _clods[i])
		if not _stones[i].is_empty(): Paint.add_many(node, _lumps[i], paint.shared("rock", {"base": Color(0.385, 0.375, 0.36), "moss": 0.25}, "embedded"), _stones[i])
	return node
