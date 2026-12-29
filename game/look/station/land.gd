extends RefCounted
## The land around the lab: its height, what covers it (wet bank, ash, bare earth), the meshes and the stream. Decorative
## and never saved. The play space (PLAY) stays exactly flat at y = 0; the site inside it is drawn by earth.gd.
## height, far_height, cover and patch depend on nothing but the place asked for, so any patch of land can be built by itself, in
## any order and on any thread.
const Kit = preload("res://look/station/mesh_kit.gd")
const Paint = preload("res://look/station/paint.gd")
const Regions = preload("res://look/station/regions.gd")
## The lab floor and the editable site, as the world places them: x -8..8, z -18..6, and the site alone.
const PLAY := Rect2(-8, -18, 16, 24)
const SITE := Rect2(-8, -18, 16, 16)
## The finely drawn square and its middle; beyond it one ring mesh runs out to the ridge.
const CENTER := Vector2(0, -6)
const SIZE := 64.0
const STEP := 0.5
const CHUNK := 16.0
const WATER_Y := -0.50
const WATER_TINT: Color = Regions.REGIONS[0].water
## Metres the stream runs on beyond the finely drawn square.
const STREAM_END := 12.0
## Metres by which the fine square and generated land overlap.
const OVERLAP := 1.0
## How far the walkable land reaches from the centre (as far as the earlier looks).
const REACH := 64.0
## Where feet have worn the turf away, as lines with a half width in metres; the last ones run over the site itself.
const PATHS := [
	[0.55, Vector2(2.2, 1.2), Vector2(7.5, -1.0), Vector2(9.8, -4.6), Vector2(9.9, -7.4), Vector2(12.0, -11.4)],
	[0.45, Vector2(-1.4, 1.8), Vector2(-7.5, 1.0), Vector2(-11.0, 1.6), Vector2(-16.0, 1.6), Vector2(-24.0, 4.0)],
	[0.45, Vector2(0.4, 2.4), Vector2(0.9, 5.5), Vector2(0.0, 11.0), Vector2(2.5, 19.0), Vector2(1.0, 30.0)],
	[0.95, Vector2(-0.6, 1.5), Vector2(1.6, 1.3)],
	[0.40, Vector2(0.4, 0.8), Vector2(0.2, -2.4), Vector2(-0.9, -5.7)],
	[0.32, Vector2(-0.9, -5.7), Vector2(-4.2, -6.0), Vector2(-6.4, -8.6), Vector2(-6.6, -13.5), Vector2(-5.4, -16.6), Vector2(0.5, -17.0), Vector2(4.6, -20.4)],
	[0.32, Vector2(-0.9, -5.7), Vector2(3.6, -5.6), Vector2(6.8, -5.0), Vector2(9.6, -5.6)],
]

const FIRE := Vector2(10.9, -8.4)
const HUT := Vector2(14.2, -14.6)
const HUT_YAW := -0.62
const MAST := Vector2(5.2, -22.0)
const ROCK := Vector2(-11.2, -11.4)

var _hills := FastNoiseLite.new()
var _ridge := FastNoiseLite.new()
var _mask: Image
var _ground: ShaderMaterial
## Height of the generated land around the station at (x, z), when there is some. Then the station's own ground ends with the fine square.
var around := Callable()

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

## 1 where the stream runs, falling to 0 a little beyond the finely drawn square: it rises from one pool and ends in another.
static func stream_run(z: float) -> float:
	return smoothstep(SIZE * 0.5 + STREAM_END, SIZE * 0.5 + 2.0, absf(z - CENTER.y))

## The view opens to the ridge a little left of straight ahead: 1 along that line, 0 away from it.
static func opening(x: float, z: float) -> float:
	return exp(-pow((atan2(x - CENTER.x, CENTER.y - z) + 0.16) / 0.42, 2.0))

## The hillside the site is cut into: it climbs right behind the site and comes forward on its left, so the banks of the site
## read as the worn nose of that hill. The hut and the fire keep their level ground, the mast stands on a small terrace.
func _rise(p: Vector2) -> float:
	var y := _hill(p)
	return lerpf(_hill(MAST), y, smoothstep(1.7, 4.5, p.distance_to(MAST)))

func _hill(p: Vector2) -> float:
	var uneven := noise(p.x * 1.6 + 30.0, p.y * 1.6)
	var back := SITE.position.y - p.y + uneven * 3.0
	var y := (2.5 * smoothstep(-0.2, 4.2, back) + 1.9 * smoothstep(3.5, 13.0, back)) * smoothstep(46.0, 24.0, back)
	y *= smoothstep(21.0, 9.0, absf(p.x - 0.5))
	# the shoulder on the left, beside the split rock
	y = maxf(y, (1.5 + uneven * 0.9) * smoothstep(0.0, 3.0, SITE.position.x - p.x + uneven * 0.8) * smoothstep(-4.0, -10.5, p.y + uneven * 2.5))
	# and a lower one on the right, falling away before the hut and the fire
	y = maxf(y, 1.15 * smoothstep(0.0, 1.7, p.x - SITE.end.x) * smoothstep(-9.6, -13.0, p.y + uneven * 2.0))
	return y * smoothstep(0.0, 0.9, away(p.x, p.y)) * smoothstep(3.0, 6.2, p.distance_to(HUT)) * smoothstep(2.0, 4.6, p.distance_to(FIRE))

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
	var run := stream_run(z)
	y = lerpf(y, minf(y, 0.05), smoothstep(6.0, 2.0, s) * run)
	y += _rise(p) * smoothstep(1.4, 4.4, s)
	y -= smoothstep(2.4, 0.35, s) * 1.02 * run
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

## How worn the ground is by feet, 0 to 1, with ragged edges. The same for the land and for the untouched site.
func worn(p: Vector2) -> float:
	var ragged := noise(p.x * 9.0, p.y * 9.0) * 0.5 + noise(p.x * 3.0 + 9.0, p.y * 3.0) * 0.5
	var most := 0.0
	for line in PATHS:
		var best := 100.0
		for i in range(1, line.size() - 1): best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])))
		most = maxf(most, smoothstep(line[0] + 0.55, line[0] - 0.25, best + ragged))
	return most * 0.95

## What covers the ground: r wet, g ash, a bare earth.
func cover(x: float, z: float) -> Color:
	var p := Vector2(x, z)
	var s := absf(x - stream_x(z))
	var rough := noise(x * 9.0, z * 9.0) * 0.7
	var wet := smoothstep(3.0, 1.9, s + rough * 0.6)
	var ash := smoothstep(1.55, 0.75, p.distance_to(FIRE) + rough * 0.5)
	var bare := smoothstep(2.9, 1.5, p.distance_to(FIRE) + rough)
	bare = maxf(bare, smoothstep(3.4, 2.6, p.distance_to(HUT) + rough))
	bare = maxf(bare, smoothstep(2.6, 1.5, s + rough))
	bare = maxf(bare, smoothstep(3.0, 1.6, p.distance_to(ROCK) + rough) * 0.8)
	bare = maxf(bare, smoothstep(0.38, 0.55, noise(x * 2.2 + 40.0, z * 2.2)) * 0.9)
	# in the play space and at the site's border only feet wear the turf, as they do on the site itself
	bare *= smoothstep(0.1, 1.6, away(x, z))
	bare = maxf(bare, worn(p))
	return Color(wet, ash, 0.0, bare)

## The same, quickly where the mask has already been painted.
func cover_at(x: float, z: float) -> Color:
	var at := (Vector2(x, z) - CENTER) / SIZE + Vector2.ONE * 0.5
	if _mask == null or at.x < 0.0 or at.y < 0.0 or at.x >= 1.0 or at.y >= 1.0: return cover(x, z)
	return _mask.get_pixel(int(at.x * _mask.get_width()), int(at.y * _mask.get_height()))

func _paint_mask() -> void:
	var n := 256
	var data := PackedByteArray()
	data.resize(n * n * 4)
	var i := 0
	for row in n:
		for column in n:
			var c := cover(((column + 0.5) / n - 0.5) * SIZE + CENTER.x, ((row + 0.5) / n - 0.5) * SIZE + CENTER.y)
			data[i] = int(c.r * 255.0)
			data[i + 1] = int(c.g * 255.0)
			data[i + 3] = int(c.a * 255.0)
			i += 4
	_mask = Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, data)

## Builds the land under host. Returns the nodes and the triangle count.
func build(host: Node3D, paint: Paint) -> Dictionary:
	var built := {"nodes": [], "triangles": 0}
	for step in build_steps(host, paint, built): step.call()
	return built

## The same in pieces, a strip of land each; they put what they made into built ({"nodes", "triangles"}).
func build_steps(host: Node3D, paint: Paint, built: Dictionary) -> Array[Callable]:
	var steps: Array[Callable] = [_prepare.bind(paint)]
	for strip in int(SIZE / CHUNK): steps.append(_build_strip.bind(strip, host, paint, built))
	steps.append(_build_rest.bind(host, paint, built))
	return steps

func _prepare(paint: Paint) -> void:
	_paint_mask()
	var corner := CENTER - Vector2.ONE * SIZE * 0.5
	_ground = paint.mat("ground", {"mask": ImageTexture.create_from_image(_mask), "mask_rect": Vector4(corner.x, corner.y, SIZE, SIZE)})

func _build_strip(strip: int, host: Node3D, paint: Paint, built: Dictionary) -> void:
	var corner := CENTER - Vector2.ONE * SIZE * 0.5
	var across := int(SIZE / CHUNK)
	for i in range(strip * across, (strip + 1) * across):
		var square := Rect2(corner + Vector2(i % across, i / across) * CHUNK, Vector2.ONE * CHUNK)
		var grid := heights(square)
		var mesh := patch(square, grid, SITE)
		if mesh == null: continue
		# only a hillside throws a shadow worth drawing the land again for
		built.nodes.append(Paint.add(host, mesh, _ground, Transform3D.IDENTITY, mesh.get_aabb().size.y > 2.6))
		built.triangles += mesh.surface_get_array_index_len(0) / 3
		# the world owns the lab floor's collision, so the walkable land leaves the whole play space out
		_collide(host, patch(square, grid, PLAY) if square.intersects(PLAY) else mesh)

func _build_rest(host: Node3D, paint: Paint, built: Dictionary) -> void:
	if not around.is_valid():
		_outer_collision(host)
		built.nodes.append(Paint.add(host, _far_mesh(), paint.mat("far"), Transform3D.IDENTITY, false))
	built.nodes.append(Paint.add(host, _water_mesh(), paint.shared("water"), Transform3D.IDENTITY, false))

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

## Heights every STEP over a square, with one row of margin on every side so that normals meet across squares.
func heights(square: Rect2) -> PackedFloat32Array:
	var row := int(square.size.x / STEP) + 3
	var grid := PackedFloat32Array()
	grid.resize(row * row)
	for j in row:
		for i in row: grid[j * row + i] = _surface(square.position.x + (i - 1) * STEP, square.position.y + (j - 1) * STEP)
	return grid

## The fine ground, brought to the height of the generated land where the two overlap; its last metre dips under it.
func _surface(x: float, z: float) -> float:
	var y := height(x, z)
	if not around.is_valid(): return y
	var rim := SIZE * 0.5 - maxf(absf(x - CENTER.x), absf(z - CENTER.y))
	if rim < 4.0: y = lerpf(around.call(x, z), y, smoothstep(OVERLAP, 4.0, rim)) - 0.12 * smoothstep(OVERLAP, 0.0, rim)
	return y

## One square of land from its heights, leaving out the cells inside hole.
static func patch(square: Rect2, grid: PackedFloat32Array, hole: Rect2) -> ArrayMesh:
	var per := int(square.size.x / STEP)
	var row := per + 3
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for j in per + 1:
		for i in per + 1:
			var k := (j + 1) * row + i + 1
			verts.append(Vector3(square.position.x + i * STEP, grid[k], square.position.y + j * STEP))
			normals.append(Vector3(grid[k - 1] - grid[k + 1], 2.0 * STEP, grid[k - row] - grid[k + row]).normalized())
	for j in per:
		for i in per:
			if hole.has_point(square.position + Vector2(i + 0.5, j + 0.5) * STEP): continue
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
	var rows := 220
	var columns := 14
	var length := SIZE + STREAM_END * 2.0
	var from := CENTER.y + length * 0.5
	for j in rows + 1:
		var z := from - length * j / rows
		for i in columns + 1:
			var off := (float(i) / columns - 0.5) * 4.8
			var x := stream_x(z) + off
			kit.vert(Vector3(x, WATER_Y, z), Vector3.UP, Vector2(off, -z), Color(maxf(0.0, WATER_Y - height(x, z)), WATER_TINT.r, WATER_TINT.g, WATER_TINT.b))
	for j in rows:
		for i in columns:
			var a := j * (columns + 1) + i
			kit.quad(a, a + 1, a + columns + 2, a + columns + 1)
	return kit.mesh()
