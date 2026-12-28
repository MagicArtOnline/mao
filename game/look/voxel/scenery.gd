extends Node3D
## PLACEHOLDER LOOK. A decorative blocky landscape around the lab: rolling hills, a pond, a few trees, rocks and
## flowers. It is NOT the editable site and not a terrain representation: nothing here is saved, edited or read by any
## rule. It is generated from a fixed seed by a hash noise (no engine noise class, so it is identical everywhere), as
## a handful of chunk meshes (one ArrayMesh per 16x16 columns), never one node per block.
const Tex = preload("res://look/voxel/block_textures.gd")
const Mesher = preload("res://look/voxel/voxel_mesher.gd")
const SEED := 20261228
const CHUNK := 16
## Columns covered, in cells (x0..x1, z0..z1 exclusive end).
const AREA := Rect2i(-64, -80, 128, 112)
## The lab plaza and the editable site; scenery leaves this rectangle alone (cell coordinates).
const HOLE := Rect2i(-8, -18, 16, 24)
const BOTTOM := -3
const POND_CENTER := Vector2(24, 14)
const POND_RADIUS := 7.0
var heights := {}
var extra := {}
var plants: Array = []
var stats := {"chunks": 0, "quads": 0, "plants": 0, "trees": 0}
var collision_bodies: Array = []

static func _hash(x: int, z: int, salt: int) -> float:
	var n: int = (x * 374761393) ^ (z * 668265263) ^ ((salt + SEED) * 2246822519)
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0xFFFFFF) / 16777215.0

static func _value_noise(x: float, z: float, cell: float, salt: int) -> float:
	var gx := x / cell
	var gz := z / cell
	var x0 := floori(gx)
	var z0 := floori(gz)
	var fx := gx - x0
	var fz := gz - z0
	fx = fx * fx * (3.0 - 2.0 * fx)
	fz = fz * fz * (3.0 - 2.0 * fz)
	var a := lerpf(_hash(x0, z0, salt), _hash(x0 + 1, z0, salt), fx)
	var b := lerpf(_hash(x0, z0 + 1, salt), _hash(x0 + 1, z0 + 1, salt), fx)
	return lerpf(a, b, fz)

func _in_hole(x: int, z: int) -> bool:
	return HOLE.has_point(Vector2i(x, z))

func _pond_distance(x: int, z: int) -> float:
	return Vector2(x + 0.5, z + 0.5).distance_to(POND_CENTER)

func column_height(x: int, z: int) -> int:
	var key := Vector2i(x, z)
	if heights.has(key): return heights[key]
	var dx := maxf(maxf(HOLE.position.x - (x + 0.5), (x + 0.5) - HOLE.end.x), 0.0)
	var dz := maxf(maxf(HOLE.position.y - (z + 0.5), (z + 0.5) - HOLE.end.y), 0.0)
	var d := Vector2(dx, dz).length()
	var amp := clampf((d - 4.0) / 14.0, 0.0, 1.0)
	var n := _value_noise(x, z, 14.0, 1) * 0.7 + _value_noise(x, z, 5.0, 2) * 0.3
	var h := roundi((n - 0.42) * 14.0 * amp)
	var pond := _pond_distance(x, z)
	if pond < POND_RADIUS: h = -2 if pond < POND_RADIUS - 1.5 else -1
	elif pond < POND_RADIUS + 1.5: h = 0
	heights[key] = h
	return h

func is_solid(p: Vector3i) -> bool:
	if p.y < BOTTOM: return true
	if _in_hole(p.x, p.z): return p.y < 0
	return p.y < column_height(p.x, p.z) or extra.has(p)

func _top_tile(x: int, z: int, h: int) -> int:
	var pond := _pond_distance(x, z)
	if pond < POND_RADIUS + 1.5: return Tex.SAND
	if h >= 5: return Tex.GRAVEL
	return Tex.GRASS_TOP

func _tile(p: Vector3i, dir: Vector3i) -> int:
	if extra.has(p): return extra[p]
	var h := column_height(p.x, p.z)
	var depth := h - 1 - p.y
	var sandy := _pond_distance(p.x, p.z) < POND_RADIUS + 1.5
	if depth == 0:
		if dir == Vector3i.UP: return _top_tile(p.x, p.z, h)
		if dir == Vector3i.DOWN: return Tex.DIRT
		return Tex.SAND if sandy else (Tex.STONE if h >= 5 else Tex.GRASS_SIDE)
	if sandy and depth <= 2: return Tex.SAND
	return Tex.DIRT if depth <= 3 else Tex.STONE

func build() -> void:
	_place_extras()
	for cx in range(AREA.position.x, AREA.end.x, CHUNK):
		for cz in range(AREA.position.y, AREA.end.y, CHUNK):
			_build_chunk(Vector2i(cx, cz))

func _free_ground(x: int, z: int) -> bool:
	if HOLE.grow(3).has_point(Vector2i(x, z)): return false
	if _pond_distance(x, z) < POND_RADIUS + 3.0: return false
	return column_height(x, z) >= 0

func _place_extras() -> void:
	# Trees on a coarse grid with a hash deciding who gets one: trunk of logs, leaves blob of leaf blocks.
	for gx in range(AREA.position.x + 4, AREA.end.x - 4, 7):
		for gz in range(AREA.position.y + 4, AREA.end.y - 4, 7):
			if _hash(gx, gz, 10) < 0.5: continue
			var x := gx + int(_hash(gx, gz, 11) * 4.0)
			var z := gz + int(_hash(gx, gz, 12) * 4.0)
			if not _free_ground(x, z) or column_height(x, z) >= 5: continue
			var base := column_height(x, z)
			var trunk := 3 + int(_hash(x, z, 13) * 2.0)
			for y in trunk: extra[Vector3i(x, base + y, z)] = Tex.LOG_SIDE
			var top := base + trunk
			for dy in range(-1, 2):
				var r := 2 if dy < 1 else 1
				for dx in range(-r, r + 1):
					for dz in range(-r, r + 1):
						if absi(dx) == r and absi(dz) == r and _hash(x + dx, z + dz, 14 + dy) < 0.5: continue
						var p := Vector3i(x + dx, top + dy, z + dz)
						if not extra.has(p): extra[p] = Tex.LEAVES
			stats.trees += 1
	# Rock clusters: two or three stacked stone blocks.
	for gx in range(AREA.position.x + 6, AREA.end.x - 6, 11):
		for gz in range(AREA.position.y + 6, AREA.end.y - 6, 11):
			if _hash(gx, gz, 20) < 0.45: continue
			var x := gx + int(_hash(gx, gz, 21) * 5.0)
			var z := gz + int(_hash(gx, gz, 22) * 5.0)
			if not _free_ground(x, z) or extra.has(Vector3i(x, column_height(x, z), z)): continue
			var base := column_height(x, z)
			extra[Vector3i(x, base, z)] = Tex.STONE
			if _hash(x, z, 23) > 0.4: extra[Vector3i(x + 1, base, z)] = Tex.STONE
			if _hash(x, z, 24) > 0.6: extra[Vector3i(x, base + 1, z)] = Tex.STONE
	# Flowers are cross quads on grass tops with nothing standing on them.
	for x in range(AREA.position.x, AREA.end.x):
		for z in range(AREA.position.y, AREA.end.y):
			if _hash(x, z, 30) < 0.985 or not _free_ground(x, z): continue
			var h := column_height(x, z)
			if h >= 5 or extra.has(Vector3i(x, h, z)) or extra.has(Vector3i(x, h - 1, z)): continue
			plants.append([Vector3(x, h, z), Tex.FLOWER_RED if _hash(x, z, 31) < 0.5 else Tex.FLOWER_YELLOW])

func _build_chunk(origin: Vector2i) -> void:
	var opaque := Mesher.Surface.new()
	var water := Mesher.Surface.new()
	var plant := Mesher.Surface.new()
	var solid := func(p: Vector3i) -> bool: return is_solid(p)
	var none := func(_p: Vector3i) -> bool: return false
	var dirs := [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.UP, Vector3i.DOWN, Vector3i.BACK, Vector3i.FORWARD]
	for x in range(origin.x, origin.x + CHUNK):
		for z in range(origin.y, origin.y + CHUNK):
			if _in_hole(x, z): continue
			var h := column_height(x, z)
			var low := h
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + d.x
				var nz: int = z + d.y
				low = mini(low, 0 if _in_hole(nx, nz) else column_height(nx, nz))
			for y in range(maxi(mini(low, h - 1), BOTTOM), h):
				var cell := Vector3i(x, y, z)
				for dir in dirs:
					if is_solid(cell + dir): continue
					Mesher.add_block_face(opaque, cell, dir, _tile(cell, dir), solid)
			if h < 0 and _pond_distance(x, z) < POND_RADIUS - 1.5:
				Mesher.add_block_face(water, Vector3i(x, -2, z), Vector3i.UP, Tex.WATER, none)
	for cell in extra:
		if cell.x < origin.x or cell.x >= origin.x + CHUNK or cell.z < origin.y or cell.z >= origin.y + CHUNK: continue
		for dir in dirs:
			if is_solid(cell + dir): continue
			Mesher.add_block_face(opaque, cell, dir, extra[cell], solid)
	for item in plants:
		var at: Vector3 = item[0]
		if at.x < origin.x or at.x >= origin.x + CHUNK or at.z < origin.y or at.z >= origin.y + CHUNK: continue
		_cross_quads(plant, at, item[1])
	var mesh := ArrayMesh.new()
	opaque.commit_into(mesh, Tex.block_material())
	if opaque.verts.is_empty(): return
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	body.add_child(shape)
	add_child(body)
	collision_bodies.append(body)
	water.commit_into(mesh, Tex.water_material())
	plant.commit_into(mesh, Tex.plant_material())
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if absi(origin.x) > 24 or origin.y < -50 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(instance)
	stats.chunks += 1
	stats.quads += opaque.quad_count() + water.quad_count() + plant.quad_count()
	stats.plants += plant.quad_count() / 2

static func _cross_quads(s: Mesher.Surface, at: Vector3, tile: int) -> void:
	var rect := Tex.uv_rect(tile)
	var half := 0.38
	var tall := 0.8
	var c := at + Vector3(0.5, 0, 0.5)
	for axis in [Vector3(1, 0, 1).normalized(), Vector3(1, 0, -1).normalized()]:
		var base := s.verts.size()
		var a: Vector3 = c - axis * half
		var b: Vector3 = c + axis * half
		s.verts.append_array(PackedVector3Array([a, b, b + Vector3.UP * tall, a + Vector3.UP * tall]))
		for k in 4:
			s.normals.append(Vector3.UP)
			s.colors.append(Color.WHITE)
		s.uvs.append_array(PackedVector2Array([rect.position + Vector2(0, rect.size.y), rect.position + rect.size, rect.position + Vector2(rect.size.x, 0), rect.position]))
		s.indices.append_array(PackedInt32Array([base, base + 2, base + 1, base, base + 3, base + 2]))
