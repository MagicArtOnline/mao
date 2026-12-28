extends RefCounted
## The land around the lab: its height, what covers it (wet bank, ash, bare earth), the meshes and the stream. Decorative
## and never saved. The play space (PLAY) stays exactly flat at y = 0; the site inside it is drawn by earth.gd.
const Kit = preload("res://look/station/mesh_kit.gd")
const Paint = preload("res://look/station/paint.gd")
## The lab floor and the editable site, as the world places them: x -8..8, z -18..6, and the site alone.
const PLAY := Rect2(-8, -18, 16, 24)
const SITE := Rect2(-8, -18, 16, 16)
## The finely drawn square and its middle; beyond it one ring mesh runs out to the ridge.
const CENTER := Vector2(0, -6)
const SIZE := 64.0
const STEP := 0.5
const CHUNK := 8.0
const WATER_Y := -0.50
## How far the walkable land reaches from the centre (as far as the earlier looks).
const REACH := 64.0

const FIRE := Vector2(10.9, -8.4)
const HUT := Vector2(14.2, -14.6)
const HUT_YAW := -0.62
const MAST := Vector2(5.2, -22.0)
const ROCK := Vector2(-11.2, -11.4)

var _hills := FastNoiseLite.new()
var _ridge := FastNoiseLite.new()
var _mask: Image

func _init() -> void:
	_hills.seed = 11
	_hills.frequency = 0.045
	_hills.fractal_octaves = 3
	_ridge.seed = 5
	_ridge.frequency = 0.0032
	_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_ridge.fractal_octaves = 3

func noise(x: float, z: float) -> float:
	return _hills.get_noise_2d(x, z)

## Metres from the play space (0 inside).
static func away(x: float, z: float) -> float:
	return Vector2(maxf(absf(x - PLAY.get_center().x) - PLAY.size.x * 0.5, 0.0), maxf(absf(z - PLAY.get_center().y) - PLAY.size.y * 0.5, 0.0)).length()

static func stream_x(z: float) -> float:
	return -13.6 + 1.5 * sin(z * 0.17 + 0.9) + 0.5 * sin(z * 0.41) + maxf(0.0, z - 8.0) * 0.12

## The view opens to the ridge a little left of straight ahead: 1 along that line, 0 away from it.
static func opening(x: float, z: float) -> float:
	return exp(-pow((atan2(x - CENTER.x, CENTER.y - z) + 0.16) / 0.42, 2.0))

func height(x: float, z: float) -> float:
	var d := away(x, z)
	if d <= 0.0: return 0.0
	var p := Vector2(x, z)
	var y := noise(x, z) * 0.9 + 0.12
	y = lerpf(0.05, y, smoothstep(3.2, 8.0, p.distance_to(HUT)) * smoothstep(1.8, 5.0, p.distance_to(FIRE)))
	y *= smoothstep(0.0, 7.0, d)
	var far := p.distance_to(CENTER)
	y += maxf(smoothstep(19.0, 48.0, far) * (3.6 + 5.0 * noise(x * 0.35 + 70.0, z * 0.35)), 0.0) * (1.0 - 0.85 * opening(x, z))
	var s := absf(x - stream_x(z))
	y = lerpf(y, minf(y, 0.05), smoothstep(6.0, 2.0, s))
	y -= smoothstep(2.4, 0.35, s) * 1.02
	return y

func far_height(x: float, z: float) -> float:
	var far := Vector2(x, z).distance_to(CENTER)
	var y := height(x, z)
	if far > 60.0:
		var crest := maxf(0.0, (_ridge.get_noise_2d(x, z) * 0.5 + 0.5) - 0.28)
		y = lerpf(y, y * 0.6 + crest * 235.0 * smoothstep(110.0, 760.0, far), smoothstep(60.0, 150.0, far))
	return y

static func _site_distance(p: Vector2) -> float:
	return maxf(maxf(SITE.position.x - p.x, p.x - SITE.end.x), maxf(SITE.position.y - p.y, p.y - SITE.end.y))

func _path_distance(p: Vector2) -> float:
	var best := 100.0
	for line in [[Vector2(7.5, -1.0), Vector2(10.2, -5.0), FIRE + Vector2(-1.0, 0.8), HUT + Vector2(-1.9, 3.0)], [Vector2(-7.5, 1.0), Vector2(-11.0, 1.6), Vector2(-16.0, 1.6), Vector2(-24.0, 4.0)], [Vector2(0.5, 5.5), Vector2(0.0, 11.0), Vector2(2.5, 19.0), Vector2(1.0, 30.0)]]:
		for i in line.size() - 1:
			best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])))
	return best

## What covers the ground: r wet, g ash, a bare earth.
func _cover(x: float, z: float) -> Color:
	var p := Vector2(x, z)
	var s := absf(x - stream_x(z))
	var rough := noise(x * 9.0, z * 9.0) * 0.7
	var wet := smoothstep(3.0, 1.9, s + rough * 0.6)
	var ash := smoothstep(1.55, 0.75, p.distance_to(FIRE) + rough * 0.5)
	var bare := smoothstep(1.3, 0.35, _path_distance(p) + rough * 0.7)
	bare = maxf(bare, smoothstep(2.9, 1.5, p.distance_to(FIRE) + rough))
	bare = maxf(bare, smoothstep(3.4, 2.6, p.distance_to(HUT) + rough))
	bare = maxf(bare, smoothstep(2.6, 1.5, s + rough))
	bare = maxf(bare, smoothstep(3.0, 1.6, p.distance_to(ROCK) + rough) * 0.8)
	bare = maxf(bare, smoothstep(0.38, 0.55, noise(x * 2.2 + 40.0, z * 2.2)) * 0.9)
	# at the site's border the land wears the same turf as the site does
	bare *= smoothstep(0.1, 1.2, _site_distance(p))
	# the yard: trodden earth, the grass creeping in from its edges
	var yard := maxf(absf(x) - 6.6, absf(z - 2.5) - 3.1)
	bare = maxf(bare, smoothstep(0.7, -0.6, yard + rough * 1.6) * 0.95)
	return Color(wet, ash, 0.0, bare)

func cover_at(x: float, z: float) -> Color:
	var n := _mask.get_width()
	return _mask.get_pixel(clampi(int((x - CENTER.x + SIZE * 0.5) / SIZE * n), 0, n - 1), clampi(int((z - CENTER.y + SIZE * 0.5) / SIZE * n), 0, n - 1))

func _paint_mask() -> void:
	var n := 256
	var data := PackedByteArray()
	data.resize(n * n * 4)
	var i := 0
	for row in n:
		for column in n:
			var c := _cover(((column + 0.5) / n - 0.5) * SIZE + CENTER.x, ((row + 0.5) / n - 0.5) * SIZE + CENTER.y)
			data[i] = int(c.r * 255.0)
			data[i + 1] = int(c.g * 255.0)
			data[i + 3] = int(c.a * 255.0)
			i += 4
	_mask = Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, data)

## Builds the land under host. Returns the nodes and the triangle count.
func build(host: Node3D, paint: Paint) -> Dictionary:
	_paint_mask()
	var nodes: Array = []
	var triangles := 0
	var corner := CENTER - Vector2.ONE * SIZE * 0.5
	var ground := paint.mat("ground", {"mask": ImageTexture.create_from_image(_mask), "mask_rect": Vector4(corner.x, corner.y, SIZE, SIZE)})
	var cells := int(SIZE / STEP)
	# heights with one row of margin on every side, so normals meet across chunks
	var row := cells + 3
	var heights := PackedFloat32Array()
	heights.resize(row * row)
	for j in row:
		for i in row: heights[j * row + i] = height(corner.x + (i - 1) * STEP, corner.y + (j - 1) * STEP)
	var per := int(CHUNK / STEP)
	for cj in range(0, cells, per):
		for ci in range(0, cells, per):
			var mesh := _chunk(heights, row, corner, ci, cj, per, SITE)
			if mesh == null: continue
			nodes.append(Paint.add(host, mesh, ground))
			triangles += mesh.surface_get_array_index_len(0) / 3
			# the world owns the lab floor's collision, so the walkable land leaves the whole play space out
			_collide(host, mesh if away(corner.x + ci * STEP + CHUNK * 0.5, corner.y + cj * STEP + CHUNK * 0.5) > CHUNK else _chunk(heights, row, corner, ci, cj, per, PLAY))
	_outer_collision(host)
	nodes.append(Paint.add(host, _far_mesh(), paint.mat("far"), Transform3D.IDENTITY, false))
	nodes.append(Paint.add(host, _water_mesh(), paint.mat("water"), Transform3D.IDENTITY, false))
	return {"nodes": nodes, "triangles": triangles}

static func _collide(host: Node3D, mesh: ArrayMesh) -> void:
	if mesh == null: return
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	body.add_child(shape)
	host.add_child(body)

static func _commit(verts: PackedVector3Array, normals: PackedVector3Array, indices: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

## One square of land, leaving out the cells inside hole.
static func _chunk(heights: PackedFloat32Array, row: int, corner: Vector2, ci: int, cj: int, per: int, hole: Rect2) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for j in range(cj, cj + per + 1):
		for i in range(ci, ci + per + 1):
			var k := (j + 1) * row + i + 1
			verts.append(Vector3(corner.x + i * STEP, heights[k], corner.y + j * STEP))
			normals.append(Vector3(heights[k - 1] - heights[k + 1], 2.0 * STEP, heights[k - row] - heights[k + row]).normalized())
	for j in per:
		for i in per:
			if hole.has_point(corner + Vector2(ci + i + 0.5, cj + j + 0.5) * STEP): continue
			var a := j * (per + 1) + i
			indices.append_array([a, a + 1, a + per + 1, a + 1, a + per + 2, a + per + 1])
	return null if indices.is_empty() else _commit(verts, normals, indices)

## Coarse collision from the fine square out to REACH, following the far mesh.
func _outer_collision(host: Node3D) -> void:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var step := 4.0
	var n := int(REACH * 2.0 / step)
	var inner := Rect2(CENTER - Vector2.ONE * SIZE * 0.5, Vector2.ONE * SIZE)
	for j in n + 1:
		for i in n + 1:
			var p := CENTER + Vector2(i * step - REACH, j * step - REACH)
			verts.append(Vector3(p.x, far_height(p.x, p.y), p.y))
			normals.append(Vector3.UP)
	for j in n:
		for i in n:
			if inner.has_point(CENTER + Vector2((i + 0.5) * step - REACH, (j + 0.5) * step - REACH)): continue
			var a := j * (n + 1) + i
			indices.append_array([a, a + 1, a + n + 1, a + 1, a + n + 2, a + n + 1])
	_collide(host, _commit(verts, normals, indices))

## Rings from under the edge of the fine square out to the ridge, growing with distance.
func _far_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var rings := 70
	var segments := 240
	for i in rings + 1:
		var r := 29.0 * pow(1700.0 / 29.0, float(i) / rings)
		for k in segments + 1:
			var a := TAU * k / segments
			var x := cos(a) * r + CENTER.x
			var z := sin(a) * r + CENTER.y
			var d := maxf(1.0, r * 0.03)
			var y := far_height(x, z)
			normals.append(Vector3(y - far_height(x + d, z), d, y - far_height(x, z + d)).normalized())
			verts.append(Vector3(x, y - 0.55 * smoothstep(47.0, 33.0, r), z))
	for i in rings:
		for k in segments:
			var a := i * (segments + 1) + k
			indices.append_array([a, a + 1, a + segments + 1, a + 1, a + segments + 2, a + segments + 1])
	return _commit(verts, normals, indices)

## The stream surface; COLOR.r holds the depth under it, which the shader turns into shallows, deeps and foam.
func _water_mesh() -> ArrayMesh:
	var kit := Kit.new()
	var rows := 160
	var columns := 14
	var from := CENTER.y + SIZE * 0.5
	for j in rows + 1:
		var z := from - SIZE * j / rows
		for i in columns + 1:
			var off := (float(i) / columns - 0.5) * 4.8
			var x := stream_x(z) + off
			kit.vert(Vector3(x, WATER_Y, z), Vector3.UP, Vector2(off, -z), Color(maxf(0.0, WATER_Y - height(x, z)), 0, 0))
	for j in rows:
		for i in columns:
			var a := j * (columns + 1) + i
			kit.quad(a, a + 1, a + columns + 2, a + columns + 1)
	return kit.mesh()
