extends Node3D
## The measuring station: a small site built entirely in code. View-only scenery, no simulation.
## North is -Z. The fire is near the origin, the hut to the right, the stream to the left.

const Builder := preload("res://src/builder.gd")
const Presets := preload("res://src/presets.gd")

const SIZE := 64.0
const CHUNK := 8.0
const STEP := 0.32
const WATER_Y := -0.50
const FIRE := Vector2(0.6, 2.2)
const HUT := Vector2(6.0, -4.6)
const MAST := Vector2(0.5, -7.6)
const ROCK := Vector2(-3.7, -3.6)
const DIG := Vector2(4.6, 4.4)
const DIG_R := 1.55
const FROST := Vector2(-2.0, 5.9)
const SCORCH := Vector2(3.0, 0.4)
const WIND := Vector2(0.93, 0.37)

var env: Environment
var sun: DirectionalLight3D
var fire_light: OmniLight3D
var lamp: OmniLight3D
var porch: OmniLight3D
var applied := {}
var time_of_day := ""
var dug := false
var build_ms := 0

var _noise := FastNoiseLite.new()
var _ridge := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()
var _noise_tex: ImageTexture
var _mask_tex: ImageTexture
var _mask: Image
var _leaf_tex: ImageTexture
var _needle_tex: ImageTexture
var _heights := PackedFloat32Array()
var _cells := int(SIZE / STEP)
var _chunks := {}
var _dig_mesh: ArrayMesh
var _dig_original: ArrayMesh
var _grass: Array[MultiMeshInstance3D] = []
var _magic: Node3D
var _magic_lights: Array[OmniLight3D] = []
var _fog_volume: FogVolume
var _sky_mat: ShaderMaterial
var _smoke: Array[ShaderMaterial] = []
var _window_mat: StandardMaterial3D
var _spinner: Node3D
var _vane: Node3D
var _t := 0.0
var _hut_t: Transform3D


func build() -> void:
	var t0 := Time.get_ticks_msec()
	_rng.seed = 20
	_noise.seed = 11
	_noise.frequency = 0.045
	_noise.fractal_octaves = 3
	_ridge.seed = 5
	_ridge.frequency = 0.0032
	_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_ridge.fractal_octaves = 3
	_hut_t = Transform3D(Basis(Vector3.UP, 0.12), Vector3(HUT.x, height(HUT.x, HUT.y) + 0.12, HUT.y))
	_make_textures()
	_make_terrain()
	_make_far()
	_make_water()
	_make_rocks()
	_make_hut()
	_make_mast()
	_make_camp()
	_make_trees()
	_make_grass()
	_make_magic()
	_make_lights()
	set_time("dusk")
	apply(Presets.resolve({}))
	build_ms = Time.get_ticks_msec() - t0


# ---- shape of the land -------------------------------------------------------

func stream_x(z: float) -> float:
	return -8.6 + 2.6 * sin(z * 0.17 + 0.9) + 0.7 * sin(z * 0.41) + maxf(0.0, z - 4.0) * 0.18


func height(x: float, z: float) -> float:
	var r := Vector2(x, z).length()
	var y := _noise.get_noise_2d(x, z) * 0.9 + 0.12
	var flat := smoothstep(3.0, 9.0, Vector2(x, z).distance_to(FIRE)) * smoothstep(3.0, 8.0, Vector2(x, z).distance_to(HUT))
	y = lerpf(0.08, y, 0.25 + 0.75 * flat)
	# the land climbs away from the clearing, but stays low where the long view opens
	var ang := atan2(x, -z)
	var opening := exp(-pow((ang + 0.22) / 0.42, 2.0))
	var rise := smoothstep(15.0, 44.0, r) * (3.6 + 5.0 * _noise.get_noise_2d(x * 0.35 + 70.0, z * 0.35))
	y += maxf(rise, 0.0) * (1.0 - 0.85 * opening)
	var s := absf(x - stream_x(z))
	y = lerpf(y, minf(y, 0.05), smoothstep(6.0, 2.0, s))
	y -= smoothstep(2.5, 0.35, s) * 1.02
	return y


func _far_height(x: float, z: float) -> float:
	var r := Vector2(x, z).length()
	var y := height(x, z)
	if r > 60.0:
		var m := maxf(0.0, (_ridge.get_noise_2d(x, z) * 0.5 + 0.5) - 0.28)
		var a := smoothstep(110.0, 760.0, r)
		y = lerpf(y, y * 0.6 + m * 200.0 * a, smoothstep(60.0, 150.0, r))
	return y


func path_dist(p: Vector2) -> float:
	var best := 100.0
	var pts := [Vector2(-0.6, 15.0), Vector2(0.2, 8.0), FIRE + Vector2(0.4, 1.2), Vector2(3.0, -0.6), Vector2(4.6, -2.0)]
	for i in pts.size() - 1:
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1])))
	return best


## r wet, g burnt, b frost, a bare earth: a stand-in for simulated state.
func state_at(x: float, z: float) -> Color:
	var p := Vector2(x, z)
	var s := absf(x - stream_x(z))
	var wob := _noise.get_noise_2d(x * 9.0, z * 9.0) * 0.7
	var wet := smoothstep(3.0, 1.9, s + wob * 0.6)
	wet = maxf(wet, 0.75 * smoothstep(1.0, 0.4, p.distance_to(Vector2(1.9, 6.7)) + wob * 0.5))
	var burn := smoothstep(1.55, 0.75, p.distance_to(FIRE) + wob * 0.5)
	burn = maxf(burn, smoothstep(1.35, 0.5, p.distance_to(SCORCH) + wob * 0.8) * 0.9)
	var frost := smoothstep(2.0, 0.8, p.distance_to(FROST) + wob * 0.9)
	var bare := smoothstep(1.35, 0.35, path_dist(p) + wob * 0.7)
	bare = maxf(bare, smoothstep(3.1, 1.6, p.distance_to(FIRE) + wob))
	bare = maxf(bare, smoothstep(3.4, 2.6, p.distance_to(HUT) + wob))
	bare = maxf(bare, smoothstep(2.7, 1.5, s + wob))
	bare = maxf(bare, smoothstep(2.5, 1.3, p.distance_to(ROCK) + wob) * 0.8)
	bare = maxf(bare, smoothstep(0.38, 0.55, _noise.get_noise_2d(x * 2.2 + 40.0, z * 2.2)) * 0.9)
	return Color(wet, burn, frost, bare)


# ---- materials -----------------------------------------------------------------

func _mat(shader: String, params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % shader)
	for u in m.shader.get_shader_uniform_list():
		match u.name:
			"noise_tex": m.set_shader_parameter("noise_tex", _noise_tex)
			"state_mask": m.set_shader_parameter("state_mask", _mask_tex)
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


func _add(mesh: Mesh, mat: Material, t := Transform3D(), shadow := true, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = t
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent else self).add_child(mi)
	return mi


func _make_textures() -> void:
	var fn := FastNoiseLite.new()
	fn.seed = 3
	fn.frequency = 0.014
	fn.fractal_octaves = 5
	var im := fn.get_seamless_image(512, 512)
	im.generate_mipmaps()
	_noise_tex = ImageTexture.create_from_image(im)
	var res := 384
	var data := PackedByteArray()
	data.resize(res * res * 4)
	var i := 0
	for j in res:
		for k in res:
			var c := state_at(((k + 0.5) / res - 0.5) * SIZE, ((j + 0.5) / res - 0.5) * SIZE)
			data[i] = int(c.r * 255)
			data[i + 1] = int(c.g * 255)
			data[i + 2] = int(c.b * 255)
			data[i + 3] = int(c.a * 255)
			i += 4
	_mask = Image.create_from_data(res, res, false, Image.FORMAT_RGBA8, data)
	_mask_tex = ImageTexture.create_from_image(_mask)
	_leaf_tex = Builder.leaf_texture(false)
	_needle_tex = Builder.leaf_texture(true)


func _mask_at(x: float, z: float) -> Color:
	var res := _mask.get_width()
	return _mask.get_pixel(clampi(int((x / SIZE + 0.5) * res), 0, res - 1), clampi(int((z / SIZE + 0.5) * res), 0, res - 1))


# ---- terrain -------------------------------------------------------------------

func _make_terrain() -> void:
	var w := _cells + 3
	_heights.resize(w * w)
	for j in w:
		for i in w:
			_heights[j * w + i] = height((i - 1) * STEP - SIZE * 0.5, (j - 1) * STEP - SIZE * 0.5)
	var mat := _mat("ground")
	var per := int(CHUNK / STEP)
	var count := _cells / per
	for cz in count:
		for cx in count:
			var mi := _add(_chunk_mesh(cx * per, cz * per, per, false), mat)
			_chunks[Vector2i(cx, cz)] = mi
	var key := Vector2i(int((DIG.x + SIZE * 0.5) / CHUNK), int((DIG.y + SIZE * 0.5) / CHUNK))
	_dig_original = _chunks[key].mesh
	_dig_mesh = _chunk_mesh(key.x * per, key.y * per, per, true)
	_chunks["dig"] = _chunks[key]


func _h(i: int, j: int, cut: bool) -> float:
	var y := _heights[(j + 1) * (_cells + 3) + i + 1]
	if cut:
		var d := Vector2(i * STEP - SIZE * 0.5, j * STEP - SIZE * 0.5).distance_to(DIG)
		y -= smoothstep(DIG_R, DIG_R * 0.45, d) * 1.25
		y += smoothstep(0.55, 0.0, absf(d - DIG_R * 1.12)) * 0.16
	return y


func _chunk_mesh(i0: int, j0: int, per: int, cut: bool) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var idx := PackedInt32Array()
	for j in range(j0, j0 + per + 1):
		for i in range(i0, i0 + per + 1):
			v.append(Vector3(i * STEP - SIZE * 0.5, _h(i, j, cut), j * STEP - SIZE * 0.5))
			n.append(Vector3(_h(i - 1, j, cut) - _h(i + 1, j, cut), 2.0 * STEP, _h(i, j - 1, cut) - _h(i, j + 1, cut)).normalized())
	for j in per:
		for i in per:
			var a := j * (per + 1) + i
			idx.append_array([a, a + 1, a + per + 1, a + 1, a + per + 2, a + per + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## Runtime terrain edit: swaps in new vertex data for one 8 m chunk (built from scratch, as a real edit would).
func set_dug(on: bool) -> void:
	dug = on
	var src := _dig_mesh if on else _dig_original
	var fresh := ArrayMesh.new()
	fresh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, src.surface_get_arrays(0))
	_chunks["dig"].mesh = fresh
	RenderingServer.global_shader_parameter_set("dig", Vector4(DIG.x, DIG.y, DIG_R if on else 0.0, 0.0))


func ground_y(x: float, z: float) -> float:
	if absf(x) < SIZE * 0.5 - 1.0 and absf(z) < SIZE * 0.5 - 1.0:
		return _h(int((x + SIZE * 0.5) / STEP), int((z + SIZE * 0.5) / STEP), dug)
	return _far_height(x, z)


func _make_far() -> void:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var idx := PackedInt32Array()
	var rings := 110
	var seg := 300
	for i in rings + 1:
		var r := 29.0 * pow(1700.0 / 29.0, float(i) / rings)
		for k in seg + 1:
			var a := TAU * k / seg
			var x := cos(a) * r
			var z := sin(a) * r
			var d := maxf(1.0, r * 0.03)
			var y := _far_height(x, z)
			n.append(Vector3(y - _far_height(x + d, z), d, y - _far_height(x, z + d)).normalized())
			v.append(Vector3(x, y - 0.55 * smoothstep(47.0, 33.0, r), z))
	for i in rings:
		for k in seg:
			var a := i * (seg + 1) + k
			idx.append_array([a, a + 1, a + seg + 1, a + 1, a + seg + 2, a + seg + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := _mat("far")
	mat.shader = mat.shader
	_add(m, mat, Transform3D(), false)


func _make_water() -> void:
	var b := Builder.new()
	var rows := 200
	var cols := 14
	for j in rows + 1:
		var z := 32.0 - 64.0 * j / rows
		for i in cols + 1:
			var off := (float(i) / cols - 0.5) * 5.0
			var x := stream_x(z) + off
			b.vert(Vector3(x, WATER_Y, z), Vector3.UP, Vector2(off, -z), Color(maxf(0.0, WATER_Y - height(x, z)), 0, 0))
	for j in rows:
		for i in cols:
			var a := j * (cols + 1) + i
			b.quad(a, a + 1, a + cols + 2, a + cols + 1)
	_add(b.mesh(), _mat("water"), Transform3D(), false)


# ---- stones --------------------------------------------------------------------

func _make_rocks() -> void:
	var mat := _mat("rock")
	# the landmark stone: one block split by frost, the halves leaning apart
	var b := Builder.new(4)
	var shell := [
		[Vector3(-0.92, 0.30, 0.12).normalized(), 1.55], [Vector3(0.88, 0.34, 0.22).normalized(), 1.50],
		[Vector3(-0.15, 0.25, 0.95).normalized(), 1.10], [Vector3(0.2, 0.2, -0.95).normalized(), 1.15],
		[Vector3(-0.35, 0.93, 0.1).normalized(), 1.95], [Vector3(0.42, 0.86, -0.28).normalized(), 2.05],
		[Vector3(-0.6, 0.25, 0.75).normalized(), 1.40], [Vector3(0.65, 0.1, 0.75).normalized(), 1.42], [Vector3.DOWN, 1.4],
	]
	var y := height(ROCK.x, ROCK.y) + 0.85
	var left := shell.duplicate()
	left.append([Vector3(0.97, 0.10, -0.2).normalized(), 0.10])
	var right := shell.duplicate()
	right.append([Vector3(-0.97, -0.10, 0.2).normalized(), 0.10])
	b.rock(Transform3D(Basis(Vector3.BACK, 0.14), Vector3(ROCK.x - 0.24, y, ROCK.y)), left, 5, 46.0)
	b.rock(Transform3D(Basis(Vector3.BACK, -0.13) * Basis(Vector3.UP, 0.12), Vector3(ROCK.x + 0.30, y - 0.12, ROCK.y + 0.1)), right, 5, 46.0)
	_add(b.mesh(), mat)
	# companions, in clusters
	var spots := [
		[ROCK + Vector2(-2.1, 0.9), 0.75], [ROCK + Vector2(2.2, 0.8), 0.55], [ROCK + Vector2(1.75, 1.65), 0.30], [ROCK + Vector2(-1.3, 1.9), 0.38],
		[Vector2(-4.9, 7.4), 0.62], [Vector2(-4.1, 8.2), 0.34], [Vector2(-5.3, 5.9), 0.28], [Vector2(3.9, 8.0), 0.50], [Vector2(4.7, 8.5), 0.26],
		[HUT + Vector2(3.4, 2.0), 0.7], [HUT + Vector2(4.2, 1.2), 0.4], [MAST + Vector2(1.5, 0.5), 0.45], [MAST + Vector2(-1.4, -0.3), 0.55],
		[Vector2(-13.0, 1.5), 1.1], [Vector2(-14.3, 0.2), 0.7], [Vector2(12.5, 3.5), 0.9], [Vector2(-1.5, -16.0), 1.3], [Vector2(-3.2, -17.0), 0.8],
		[Vector2(10.0, -16.0), 1.6], [Vector2(-16.0, -14.0), 1.8],
	]
	for i in spots.size():
		var rb := Builder.new(40 + i)
		var s: float = spots[i][1]
		rb.rock(Transform3D(Basis(Vector3.UP, i * 1.9).scaled(Vector3(s * 1.15, s * 0.9, s)), Vector3.ZERO), rb.stone_planes(5), 5 if s > 0.9 else (4 if s > 0.4 else 3), 30.0)
		var p: Vector2 = spots[i][0]
		_add(rb.mesh(), mat, Transform3D(Basis(), Vector3(p.x, height(p.x, p.y) + s * 0.22, p.y)))
	# stream pebbles and path stones share three meshes
	var small := []
	for i in 3:
		var pb := Builder.new(90 + i)
		pb.rock(Transform3D(Basis.from_scale(Vector3(1.0, 0.55, 0.8)), Vector3.ZERO), pb.stone_planes(5), 2, 12.0)
		small.append([pb.mesh(), []])
	for i in 420:
		var z := _rng.randf_range(-26.0, 15.0)
		var side := 1.0 if _rng.randf() < 0.5 else -1.0
		if _noise.get_noise_2d(z * 3.0, side * 40.0) < -0.12:
			continue
		var x := stream_x(z) + side * absf(_rng.randfn(1.35, 0.42))
		var s := 0.05 + 0.20 * pow(_rng.randf(), 3.0)
		small[i % 3][1].append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(x, height(x, z) + s * 0.15, z)))
	for p in [Vector2(1.9, 0.7), Vector2(2.7, -0.25), Vector2(3.35, -1.1), Vector2(4.0, -1.75), Vector2(0.35, 5.6), Vector2(-0.1, 6.9), Vector2(0.4, 8.1)]:
		small[_rng.randi() % 3][1].append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(0.40, 0.16, 0.36)), Vector3(p.x, height(p.x, p.y) + 0.0, p.y)))
	for s in small:
		_multi(s[0], mat, s[1])


func _multi(mesh: Mesh, mat: Material, ts: Array, shadow := true) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = ts.size()
	for i in ts.size():
		mm.set_instance_transform(i, ts[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


# ---- buildings -----------------------------------------------------------------

func _srgb(hex: String) -> Color:
	return Color(hex).srgb_to_linear()


func _make_hut() -> void:
	var timber := _srgb("8a6a4e")
	var dark := _srgb("54402f")
	var b := Builder.new(7)
	var w := 3.9
	var d := 3.3
	var wall_h := 2.15
	# sill and leaning corner posts
	for s in [-1, 1]:
		b.beam(Vector3(-w * 0.55, 0.12, s * d * 0.5), Vector3(w * 0.55, 0.12, s * d * 0.5), 0.26, 0.26, dark, 0.04, 0.015)
		b.beam(Vector3(s * w * 0.5, 0.12, -d * 0.55), Vector3(s * w * 0.5, 0.12, d * 0.55), 0.24, 0.24, dark, 0.04, 0.015)
		for q in [-1, 1]:
			b.beam(Vector3(s * w * 0.5, 0.0, q * d * 0.5), Vector3(s * (w * 0.5 + 0.12), wall_h + 0.12, q * (d * 0.5 + 0.05)), 0.27, 0.27, dark, 0.05, 0.02)
	# plank walls; the front (+z) leaves a door and a window, the left side a window
	var walls := [
		[Vector3(-w * 0.5, 0, d * 0.5), Vector3(w * 0.5, 0, d * 0.5), [[-0.95, 0.15, 0.0, 1.82], [0.72, 1.50, 0.95, 1.65]]],
		[Vector3(w * 0.5, 0, -d * 0.5), Vector3(-w * 0.5, 0, -d * 0.5), []],
		[Vector3(-w * 0.5, 0, -d * 0.5), Vector3(-w * 0.5, 0, d * 0.5), [[-0.42, 0.42, 0.95, 1.65]]],
		[Vector3(w * 0.5, 0, d * 0.5), Vector3(w * 0.5, 0, -d * 0.5), []],
	]
	for wall in walls:
		var a: Vector3 = wall[0]
		var e: Vector3 = wall[1]
		var length := a.distance_to(e)
		var dir := (e - a) / length
		var out := Vector3.UP.cross(dir) * -1.0
		if out.dot((a + e) * 0.5) < 0.0:
			out = -out
		var x := 0.10
		while x < length - 0.12:
			var pw := minf(b.rng.randf_range(0.20, 0.33), length - 0.10 - x)
			var mid := x + pw * 0.5 - length * 0.5
			var spans := [[0.15, wall_h + b.rng.randf_range(-0.02, 0.05)]]
			for hole in wall[2]:
				if mid > hole[0] and mid < hole[1]:
					spans = [[hole[3], wall_h]]
					if hole[2] > 0.1:
						spans.append([0.15, hole[2]])
			for sp in spans:
				var p: Vector3 = a + dir * (x + pw * 0.5) + out * b.rng.randf_range(0.0, 0.035)
				b.box(Transform3D(Basis(dir, Vector3.UP, dir.cross(Vector3.UP)), p + Vector3.UP * (sp[0] + sp[1]) * 0.5), Vector3(pw - 0.014, sp[1] - sp[0], 0.09), 0.016, timber, 0.008)
			x += pw
	# gables: planks cut to the roof curve
	for s in [-1, 1]:
		var x := -w * 0.5 + 0.12
		while x < w * 0.5 - 0.1:
			var pw := b.rng.randf_range(0.22, 0.32)
			var top := _roof_y(minf(absf(x), absf(x + pw))) - 0.18
			if top > wall_h + 0.05:
				b.box(Transform3D(Basis(), Vector3(x + pw * 0.5, (wall_h + top) * 0.5, s * (d * 0.5 + 0.02))), Vector3(pw - 0.014, top - wall_h, 0.08), 0.016, timber * 0.92, 0.008)
			x += pw
		b.beam(Vector3(-w * 0.5 - 0.15, wall_h, s * (d * 0.5 + 0.07)), Vector3(w * 0.5 + 0.15, wall_h, s * (d * 0.5 + 0.07)), 0.22, 0.20, dark, 0.035, 0.015)
	# door frame, open door, window frames and bars
	var fz := d * 0.5 + 0.06
	b.beam(Vector3(-1.02, 0.1, fz), Vector3(-1.02, 1.95, fz), 0.16, 0.2, dark)
	b.beam(Vector3(0.22, 0.1, fz), Vector3(0.22, 1.95, fz), 0.16, 0.2, dark)
	b.beam(Vector3(-1.2, 1.95, fz + 0.02), Vector3(0.4, 1.99, fz + 0.02), 0.2, 0.24, dark)
	var hinge := Transform3D(Basis(Vector3.UP, -1.95), Vector3(-0.94, 0.12, fz + 0.06))
	for k in 4:
		b.box(hinge * Transform3D(Basis(), Vector3(0.14 + k * 0.26, 0.88, 0)), Vector3(0.25, 1.72, 0.06), 0.014, timber * 0.8, 0.006)
	for hy in [0.35, 1.4]:
		b.box(hinge * Transform3D(Basis(), Vector3(0.52, hy, 0.05)), Vector3(1.0, 0.13, 0.05), 0.012, dark)
	for win in [Transform3D(Basis(), Vector3(1.11, 1.3, fz)), Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-w * 0.5 - 0.06, 1.3, 0.0))]:
		for q in [-1, 1]:
			b.box(win * Transform3D(Basis(), Vector3(q * 0.44, 0, 0)), Vector3(0.10, 0.92, 0.15), 0.015, dark, 0.006)
			b.box(win * Transform3D(Basis(), Vector3(0, q * 0.41, 0.01)), Vector3(1.06, 0.11, 0.19), 0.015, dark, 0.006)
		b.box(win, Vector3(0.05, 0.75, 0.06), 0.01, dark)
		b.box(win, Vector3(0.80, 0.05, 0.06), 0.01, dark)
	# floor, step, a table and a shelf with jars inside
	b.box(Transform3D(Basis(), Vector3(0, 0.02, 0)), Vector3(w, 0.16, d), 0.02, dark)
	b.box(Transform3D(Basis(Vector3.UP, 0.05), Vector3(-0.38, -0.02, d * 0.5 + 0.55)), Vector3(1.5, 0.16, 0.6), 0.03, timber, 0.02)
	b.box(Transform3D(Basis(), Vector3(0.2, 0.85, -0.95)), Vector3(1.8, 0.08, 0.7), 0.02, timber)
	for q in [-0.6, 1.0]:
		b.box(Transform3D(Basis(), Vector3(q, 0.45, -0.95)), Vector3(0.1, 0.8, 0.5), 0.02, dark)
	# barge boards and rafters that carry the sagging roof
	for s in [-1, 1]:
		for side in [-1, 1]:
			var prev := Vector3.ZERO
			for k in 7:
				var u := k / 6.0 * 2.75
				var p := Vector3(side * u, _roof_y(u) - 0.10 - 0.02, s * (d * 0.5 + 0.44))
				if k > 0:
					b.beam(prev, p, 0.09, 0.24, dark, 0.02)
				prev = p
	_add(b.mesh(), _mat("wood"), _hut_t)
	# shingles
	var r := Builder.new(8)
	var rows := 15
	var slate := [_srgb("6b5b50"), _srgb("5c5450"), _srgb("776352"), _srgb("66605a")]
	for side in [-1, 1]:
		for i in rows:
			var u := 2.86 - i * 2.80 / rows
			var z := -d * 0.5 - 0.55
			while z < d * 0.5 + 0.5:
				var sw := r.rng.randf_range(0.20, 0.36)
				var zz := z + sw * 0.5
				var p0 := Vector3(side * u, _roof_y(u) + _sag(zz), zz)
				var u1 := maxf(u - 0.34, 0.0)
				var p1 := Vector3(side * u1, _roof_y(u1) + _sag(zz), zz)
				var dir := (p1 - p0).normalized()
				var up := dir.cross(Vector3.BACK) * float(side)
				if up.y < 0.0:
					up = -up
				var bas := Basis(dir, up, dir.cross(up)) * Basis(Vector3.BACK, -0.10) * Basis(Vector3.UP, r.rng.randf_range(-0.05, 0.05))
				r.box(Transform3D(bas, (p0 + p1) * 0.5 + up * r.rng.randf_range(0.03, 0.055)), Vector3(0.36 + r.rng.randf_range(-0.03, 0.06), 0.045, sw - 0.012), 0.012, slate[r.rng.randi() % 4], 0.006)
				z += sw
	var prev := Vector3.ZERO
	for k in 9:
		var z := lerpf(-d * 0.5 - 0.62, d * 0.5 + 0.62, k / 8.0)
		var p := Vector3(0, _roof_y(0.0) + _sag(z) + 0.09, z)
		if k > 0:
			r.beam(prev, p, 0.26, 0.13, _srgb("5a4c40"), 0.03, 0.01)
		prev = p
	_add(r.mesh(), _mat("shingle"), _hut_t)
	# footing stones and a leaning chimney
	var st := Builder.new(12)
	for i in 26:
		var a := TAU * i / 26.0
		var p := Vector3(clampf(cos(a) * 3.4, -w * 0.5 - 0.02, w * 0.5 + 0.02), -0.10, clampf(sin(a) * 3.0, -d * 0.5 - 0.02, d * 0.5 + 0.02))
		if p.z > d * 0.45 and p.x > -1.1 and p.x < 0.35:
			continue
		var s := st.rng.randf_range(0.24, 0.34)
		st.rock(Transform3D(Basis(Vector3.UP, a * 2.0).scaled(Vector3(s * 1.2, s * 0.8, s)), p), st.stone_planes(4), 3, 14.0)
	for i in 9:
		var y := 0.1 + i * 0.52
		for q in 4:
			var off := Vector3(0.22 if q & 1 else -0.22, 0, 0.22 if q & 2 else -0.22) * (1.0 - i * 0.035)
			st.rock(Transform3D(Basis(Vector3.UP, q * 1.3 + i).scaled(Vector3(0.34, 0.31, 0.33) * (1.0 - i * 0.03)), Vector3(w * 0.5 + 0.30 + i * 0.03, y, -0.75) + off), st.stone_planes(4), 3, 14.0)
	_add(st.mesh(), _mat("rock", {"moss": 0.5, "base": Color(0.50, 0.48, 0.45)}), _hut_t)
	# warm panes and a hanging lantern
	_window_mat = StandardMaterial3D.new()
	_window_mat.albedo_color = Color(0.30, 0.20, 0.10)
	_window_mat.roughness = 0.25
	_window_mat.emission_enabled = true
	_window_mat.emission = Color(1.0, 0.52, 0.18)
	var pane := QuadMesh.new()
	pane.size = Vector2(0.84, 0.78)
	_add(pane, _window_mat, _hut_t * Transform3D(Basis(), Vector3(1.11, 1.3, d * 0.5 + 0.01)), false)
	_add(pane, _window_mat, _hut_t * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-w * 0.5 - 0.01, 1.3, 0)), false)
	var lan := Builder.new(3)
	var lt := Vector3(0.52, 1.72, d * 0.5 + 0.52)
	lan.rod(lt + Vector3(0, 0.34, -0.5), lt + Vector3(0, 0.34, 0.06), 0.022, _srgb("3a3632"))
	lan.rod(lt + Vector3(0, 0.34, 0), lt + Vector3(0, 0.14, 0), 0.008, _srgb("3a3632"))
	lan.lathe(Transform3D(Basis(), lt), PackedVector2Array([Vector2(0.0, 0.16), Vector2(0.10, 0.11), Vector2(0.09, 0.09)]), 8, _srgb("4a4038"))
	lan.lathe(Transform3D(Basis(), lt), PackedVector2Array([Vector2(0.09, -0.11), Vector2(0.10, -0.14), Vector2(0.0, -0.15)]), 8, _srgb("4a4038"))
	for k in 4:
		var a := TAU * k / 4 + 0.4
		lan.rod(lt + Vector3(cos(a) * 0.085, -0.11, sin(a) * 0.085), lt + Vector3(cos(a) * 0.085, 0.10, sin(a) * 0.085), 0.008, _srgb("4a4038"), 4)
	_add(lan.mesh(), _mat("wood", {"grain": 0.0, "rough": 0.5, "metal": 0.6}), _hut_t)
	var bulb := SphereMesh.new()
	bulb.radius = 0.05
	bulb.height = 0.13
	bulb.radial_segments = 10
	bulb.rings = 6
	_add(bulb, _window_mat, _hut_t * Transform3D(Basis(), lt - Vector3(0, 0.03, 0)), false)


## Roof height above the hut floor at distance u from the ridge line: steep at the top, flared at the eaves.
func _roof_y(u: float) -> float:
	return 4.35 - 1.32 * u + 0.155 * u * u


func _sag(z: float) -> float:
	return -0.24 * (1.0 - pow(clampf(z / 2.2, -1.0, 1.0), 2.0)) + 0.05


func _make_mast() -> void:
	var gy := height(MAST.x, MAST.y)
	var base := Vector3(MAST.x, gy, MAST.y)
	var top := 12.4
	var b := Builder.new(21)
	var wood := _srgb("7e6148")
	var dark := _srgb("54402f")
	var pts := PackedVector3Array()
	var radii := PackedFloat32Array()
	for i in 13:
		var t := i / 12.0
		pts.append(base + Vector3(sin(t * 2.2) * 0.14, -0.4 + t * (top + 0.4), cos(t * 1.7) * 0.06))
		radii.append(lerpf(0.21, 0.075, t))
	b.tube(pts, radii, 10, wood, 0.05)
	for k in 3:
		var a := TAU * k / 3 + 0.5
		b.beam(base + Vector3(cos(a) * 1.35, -0.2, sin(a) * 1.35), base + Vector3(cos(a) * 0.12, 2.7, sin(a) * 0.12), 0.17, 0.15, dark, 0.03, 0.015)
	for h in [0.75, 2.55]:
		b.lathe(Transform3D(Basis(), base + Vector3(0.03, h, 0)), PackedVector2Array([Vector2(0.2, -0.09), Vector2(0.255, -0.07), Vector2(0.255, 0.07), Vector2(0.2, 0.09)]), 14, _srgb("4b4640"))
	# yards at three heights, turned to different bearings
	for y in [[5.2, 1.5, 0.5], [7.9, 1.15, 2.1], [10.3, 0.75, 1.1]]:
		var dir := Vector3(cos(y[2]), 0, sin(y[2]))
		var c := base + Vector3(0.08, y[0], 0.04)
		b.beam(c - dir * y[1], c + dir * y[1] * 0.8, 0.10, 0.10, dark, 0.02, 0.01)
		b.rod(c - dir * y[1] * 0.7, c + Vector3.UP * 0.62, 0.014, _srgb("3a3632"), 5)
		b.rod(c + dir * y[1] * 0.6, c + Vector3.UP * 0.62, 0.014, _srgb("3a3632"), 5)
	# ladder pegs
	for i in 15:
		var y := 2.9 + i * 0.42
		var a := 0.6 if i % 2 else 3.6
		b.rod(base + Vector3(0.06, y, 0.04), base + Vector3(0.06 + cos(a) * 0.36, y + 0.03, 0.04 + sin(a) * 0.36), 0.022, dark, 5)
	# shuttered shelter box for the thermometers, on its own post
	var sh := base + Vector3(-1.75, 0.0, 1.5)
	sh.y = height(sh.x, sh.z)
	b.beam(sh + Vector3(0, -0.2, 0), sh + Vector3(0, 1.25, 0), 0.15, 0.15, dark)
	var pale := _srgb("a89a84")
	for i in 7:
		for q in 4:
			var a := q * PI * 0.5 + 0.3
			b.box(Transform3D(Basis(Vector3.UP, -a) * Basis(Vector3.BACK, 0.5), sh + Vector3(cos(a) * 0.30, 1.38 + i * 0.09, sin(a) * 0.30)), Vector3(0.02, 0.10, 0.58), 0.006, pale)
	b.box(Transform3D(Basis(Vector3.UP, -0.3), sh + Vector3(0, 1.28, 0)), Vector3(0.72, 0.06, 0.72), 0.015, dark)
	b.box(Transform3D(Basis(Vector3.UP, -0.3) * Basis(Vector3.BACK, 0.12), sh + Vector3(0, 2.08, 0)), Vector3(0.90, 0.07, 0.86), 0.02, dark)
	_add(b.mesh(), _mat("wood"))
	# guy ropes, bronze rings and the instrument head
	var m := Builder.new(22)
	var bronze := _srgb("9c7a48")
	for k in 3:
		var a := TAU * k / 3 + 1.4
		var foot := Vector2(MAST.x + cos(a) * 5.6, MAST.y + sin(a) * 5.6)
		m.rod(Vector3(foot.x, height(foot.x, foot.y), foot.y), base + Vector3(0.10, 9.6, 0.05), 0.013, _srgb("4a4440"), 5)
		m.rod(Vector3(foot.x, height(foot.x, foot.y) - 0.2, foot.y), Vector3(foot.x, height(foot.x, foot.y) + 0.35, foot.y), 0.045, _srgb("4a4440"), 6)
	var head := base + Vector3(0.11, top + 0.42, -0.01)
	m.ring(Transform3D(Basis(Vector3.RIGHT, 1.25), head), 0.62, 0.028, bronze)
	m.ring(Transform3D(Basis(Vector3.BACK, 0.95) * Basis(Vector3.RIGHT, 0.3), head), 0.53, 0.022, bronze)
	m.lathe(Transform3D(Basis(), head), PackedVector2Array([Vector2(0, 0.13), Vector2(0.09, 0.09), Vector2(0.13, 0), Vector2(0.09, -0.09), Vector2(0, -0.13)]), 12, bronze)
	m.rod(head - Vector3.UP * 0.55, head + Vector3.UP * 0.75, 0.02, bronze)
	_add(m.mesh(), _mat("wood", {"grain": 0.0, "rough": 0.42, "metal": 0.75}))
	# spinning cups on the middle yard, wind vane on the lower one
	_spinner = Node3D.new()
	_spinner.position = base + Vector3(0.08, 8.35, 0.04) + Vector3(cos(2.1), 0, sin(2.1)) * -1.12
	add_child(_spinner)
	var cups := Builder.new(23)
	cups.rod(Vector3(0, -0.4, 0), Vector3(0, 0.05, 0), 0.02, bronze)
	for k in 3:
		var a := TAU * k / 3
		var e := Vector3(cos(a), 0, sin(a)) * 0.40
		cups.rod(Vector3.ZERO, e, 0.012, bronze, 5)
		cups.lathe(Transform3D(Basis(Vector3(cos(a), 0, sin(a)), PI * 0.5), e), PackedVector2Array([Vector2(0.0, -0.10), Vector2(0.07, -0.07), Vector2(0.10, 0.0), Vector2(0.09, 0.0), Vector2(0.0, -0.08)]), 10, bronze)
	var metal := _mat("wood", {"grain": 0.0, "rough": 0.42, "metal": 0.75})
	_add(cups.mesh(), metal, Transform3D(), true, _spinner)
	_vane = Node3D.new()
	_vane.position = base + Vector3(0.08, 5.65, 0.04) + Vector3(cos(0.5), 0, sin(0.5)) * -1.42
	add_child(_vane)
	var va := Builder.new(24)
	va.rod(Vector3(0, -0.45, 0), Vector3(0, 0.12, 0), 0.02, bronze)
	va.rod(Vector3(-0.55, 0, 0), Vector3(0.5, 0, 0), 0.016, bronze)
	va.box(Transform3D(Basis(), Vector3(0.52, 0.02, 0)), Vector3(0.34, 0.26, 0.015), 0.004, bronze)
	va.lathe(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(-0.55, 0, 0)), PackedVector2Array([Vector2(0.06, 0), Vector2(0.0, 0.18)]), 8, bronze)
	_add(va.mesh(), metal, Transform3D(), true, _vane)
	# two long streamers show the shared wind
	var cloth := PlaneMesh.new()
	cloth.size = Vector2(1, 1)
	for c in [[10.75, 0.34, 2.3, "a4593a"], [8.5, 0.24, 1.5, "b7a27c"]]:
		var s := Builder.new(1)
		for i in 25:
			for j in 4:
				s.vert(Vector3(0, (j / 3.0 - 0.5) * c[1] * (1.0 - i / 24.0 * 0.55), 0), Vector3.BACK, Vector2(i / 24.0, j / 3.0), Color.WHITE)
		for i in 24:
			for j in 3:
				s.idx.append_array([i * 4 + j, i * 4 + j + 1, i * 4 + j + 5, i * 4 + j, i * 4 + j + 5, i * 4 + j + 4])
		var mi := _add(s.mesh(), _mat("cloth", {"base": Color(c[3]), "cloth_length": c[2]}), Transform3D(Basis(), base + Vector3(0.1, c[0], 0.03)))
		mi.custom_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))


func _make_camp() -> void:
	var gy := height(FIRE.x, FIRE.y)
	var c := Vector3(FIRE.x, gy, FIRE.y)
	var st := Builder.new(31)
	for i in 10:
		var a := TAU * i / 10 + st.rng.randf_range(-0.12, 0.12)
		var s := st.rng.randf_range(0.17, 0.25)
		st.rock(Transform3D(Basis(Vector3.UP, a * 3.0).scaled(Vector3(s * 1.1, s * 0.85, s)), c + Vector3(cos(a) * 0.82, 0.05, sin(a) * 0.82)), st.stone_planes(4), 3, 14.0)
	_add(st.mesh(), _mat("rock", {"moss": 0.0, "soot": 0.35}))
	var logs := Builder.new(32)
	for i in 6:
		var a := i * TAU / 6 + 0.2
		var out := Vector3(cos(a), 0, sin(a))
		var p0 := out * logs.rng.randf_range(0.50, 0.62) + Vector3.UP * 0.05
		var p1 := -out.rotated(Vector3.UP, 0.3) * 0.10 + Vector3.UP * logs.rng.randf_range(0.34, 0.46)
		logs.tube(PackedVector3Array([p0, (p0 + p1) * 0.5 + Vector3.UP * 0.02, p1]), PackedFloat32Array([0.085, 0.078, 0.062]), 9, _srgb("3a2c22"), 0.14)
	_add(logs.mesh(), _mat("wood", {"ember": 3.0}), Transform3D(Basis(), c))
	# tripod with a pot, two seats, a wood pile, a crate and a barrel
	var b := Builder.new(33)
	var pole := _srgb("6b5140")
	for k in 3:
		var a := TAU * k / 3 + 0.35
		b.rod(c + Vector3(cos(a) * 1.02, -0.05, sin(a) * 1.02), c + Vector3(-cos(a) * 0.10, 2.02, -sin(a) * 0.10), 0.034, pole, 7)
	for s in [[Vector2(-1.55, 0.75), 0.9, 0.2], [Vector2(1.0, 1.75), -0.35, 0.19]]:
		var p: Vector2 = FIRE + s[0]
		var along := Vector3(cos(s[1]), 0, sin(s[1])) * 0.72
		var q := Vector3(p.x, height(p.x, p.y) + 0.17, p.y)
		b.tube(PackedVector3Array([q - along, q, q + along]), PackedFloat32Array([s[2], s[2] * 1.05, s[2] * 0.97]), 12, _srgb("5d4736"), 0.09)
	var pile := _hut_t * Vector3(-2.75, 0, 0.75)
	for i in 14:
		var row := 0 if i < 6 else (1 if i < 11 else 2)
		var col: int = i - [0, 6, 11][row]
		var p := pile + _hut_t.basis * Vector3(-0.05, 0.12 + row * 0.19, (col + row * 0.5) * 0.23 - 0.7)
		b.tube(PackedVector3Array([p - _hut_t.basis.x * 0.34, p + _hut_t.basis.x * b.rng.randf_range(0.28, 0.36)]), PackedFloat32Array([0.105, 0.10]), 8, _srgb("7b5f48") * b.rng.randf_range(0.8, 1.15), 0.1)
	var crate := _hut_t * Transform3D(Basis(Vector3.UP, 0.35), Vector3(1.25, 0.20, 2.45))
	for k in 4:
		b.box(crate * Transform3D(Basis(), Vector3(0, -0.2 + k * 0.16, 0)), Vector3(0.66, 0.145, 0.52), 0.014, _srgb("8a6a4e"), 0.006)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			b.box(crate * Transform3D(Basis(), Vector3(sx * 0.32, 0.05, sz * 0.25)), Vector3(0.09, 0.70, 0.09), 0.014, _srgb("54402f"))
	var bar := _hut_t * Transform3D(Basis(), Vector3(2.05, -0.08, 2.15))
	b.lathe(bar, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.24, 0.0), Vector2(0.31, 0.25), Vector2(0.33, 0.45), Vector2(0.31, 0.65), Vector2(0.25, 0.88), Vector2(0.22, 0.88), Vector2(0.21, 0.80), Vector2(0, 0.80)]), 18, _srgb("75573f"))
	_add(b.mesh(), _mat("wood"))
	var iron := Builder.new(34)
	for y in [0.16, 0.72]:
		iron.ring(bar * Transform3D(Basis(), Vector3(0, y, 0)), 0.315, 0.02, _srgb("4b4640"), 24)
	iron.rod(c + Vector3(0, 1.98, 0), c + Vector3(0, 1.36, 0), 0.010, _srgb("35312e"), 5)
	iron.lathe(Transform3D(Basis(), c + Vector3(0, 0.88, 0)), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.15, 0.02), Vector2(0.235, 0.12), Vector2(0.24, 0.24), Vector2(0.20, 0.34), Vector2(0.23, 0.37), Vector2(0.20, 0.37), Vector2(0.18, 0.32), Vector2(0.0, 0.30)]), 20, _srgb("33302e"))
	iron.ring(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), c + Vector3(0, 1.22, 0)), 0.20, 0.010, _srgb("35312e"), 20)
	_add(iron.mesh(), _mat("wood", {"grain": 0.0, "rough": 0.55, "metal": 0.5}))
	# a plank bridge over the stream
	var br := Builder.new(35)
	var bz := 0.6
	var bx := stream_x(bz)
	for s in [-0.42, 0.42]:
		br.beam(Vector3(bx - 2.5, 0.0, bz + s), Vector3(bx + 2.5, 0.06, bz + s), 0.2, 0.17, _srgb("54402f"), 0.03, 0.02)
	for i in 15:
		var x := bx - 2.3 + i * 0.33
		br.box(Transform3D(Basis(Vector3.UP, br.rng.randf_range(-0.05, 0.05)), Vector3(x, 0.14 + br.rng.randf_range(-0.01, 0.015), bz + br.rng.randf_range(-0.04, 0.04))), Vector3(0.29, 0.07, 1.35), 0.016, _srgb("866a50"), 0.01)
	_add(br.mesh(), _mat("wood"))
	# flame, embers, smoke, pot steam, chimney smoke
	var quad := QuadMesh.new()
	quad.size = Vector2(1.15, 1.35)
	quad.center_offset = Vector3(0, 0.67, 0)
	var fl := _add(quad, _mat("flame"), Transform3D(Basis(), c + Vector3(0, 0.08, 0)), false)
	fl.custom_aabb = AABB(Vector3(-1, 0, -1), Vector3(2, 2, 2))
	_particles(c + Vector3(0, 0.4, 0), 46, 2.6, 0.16, 1.3, Vector2(0.015, 0.035), "spark", {"energy": 7.0}, Color(1.0, 0.30, 0.05), 0.9)
	_smoke.append(_particles(c + Vector3(0, 1.25, 0), 34, 6.5, 0.12, 0.85, Vector2(0.5, 0.9), "smoke", {"density": 0.34}, Color.WHITE, 3.2))
	_smoke.append(_particles(c + Vector3(0, 1.30, 0), 14, 1.8, 0.12, 0.45, Vector2(0.16, 0.26), "smoke", {"density": 0.20, "base": Color(0.86, 0.88, 0.9)}, Color.WHITE, 2.0))
	_smoke.append(_particles(_hut_t * Vector3(2.55, 4.85, -0.75), 26, 7.0, 0.10, 0.7, Vector2(0.4, 0.7), "smoke", {"density": 0.32}, Color.WHITE, 3.6))


func _particles(at: Vector3, amount: int, life: float, spread_r: float, speed: float, size: Vector2, shader: String, params: Dictionary, col: Color, grow: float) -> ShaderMaterial:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.position = at
	p.visibility_aabb = AABB(Vector3(-4, -2, -4), Vector3(14, 12, 10))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = spread_r
	m.direction = Vector3.UP
	m.spread = 14.0
	m.initial_velocity_min = speed * 0.75
	m.initial_velocity_max = speed * 1.2
	m.gravity = Vector3(WIND.x, 0.02, WIND.y) * (0.16 if shader == "smoke" else 0.5)
	m.angle_min = 0.0
	m.angle_max = 360.0
	m.scale_min = size.x
	m.scale_max = size.y
	var g := Curve.new()
	g.max_value = 4.0
	g.add_point(Vector2(0, 0.5))
	g.add_point(Vector2(1, grow))
	var gt := CurveTexture.new()
	gt.curve = g
	m.scale_curve = gt
	m.color = col
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.12, 0.45, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	var gr := GradientTexture1D.new()
	gr.gradient = fade
	m.color_ramp = gr
	if shader == "spark":
		m.turbulence_enabled = true
		m.turbulence_noise_strength = 1.2
	p.process_material = m
	var q := QuadMesh.new()
	var mat := _mat(shader, params)
	q.material = mat
	p.draw_pass_1 = q
	add_child(p)
	return mat


# ---- plants --------------------------------------------------------------------

func _tree_meshes(seed_value: int, tall: float, lean: float) -> Array:
	var b := Builder.new(seed_value)
	var l := Builder.new(seed_value + 100)
	var bark := _srgb("6a5444")
	var pts := PackedVector3Array()
	var rad := PackedFloat32Array()
	for i in 9:
		var t := i / 8.0
		pts.append(Vector3(lean * t * t * tall * 0.5 + sin(t * 4.0 + seed_value) * 0.13, -0.3 + t * tall * 0.82, cos(t * 3.0 + seed_value) * 0.12 * t))
		rad.append(lerpf(0.23, 0.07, pow(t, 0.8)) + 0.24 * exp(-t * 11.0))
	b.tube(pts, rad, 11, bark, 0.13)
	var crown := Vector3(lean * tall * 0.42, tall * 0.92, 0)
	var ends := [pts[8] + Vector3(0.1, 0.25, 0)]
	var n := 7
	for i in n:
		var t := lerpf(0.46, 0.92, i / float(n - 1))
		var k := int(t * 8.0)
		var from := pts[k].lerp(pts[mini(k + 1, 8)], t * 8.0 - k)
		var a := i * 2.4 + seed_value
		var reach := lerpf(tall * 0.36, tall * 0.16, i / float(n - 1)) * b.rng.randf_range(0.85, 1.15)
		var dir := Vector3(cos(a), 0, sin(a) * 0.95)
		var mid := from + dir * reach * 0.5 + Vector3.UP * reach * 0.22 + Vector3(lean * 0.3, 0, 0)
		var end := from + dir * reach + Vector3.UP * reach * 0.62 + Vector3(lean * 0.8, 0, 0)
		b.tube(PackedVector3Array([from, mid, end]), PackedFloat32Array([0.085, 0.06, 0.028]), 7, bark, 0.08)
		ends.append(end)
	for e in ends:
		var s := l.rng.randf_range(0.80, 1.12) * tall / 5.4
		l.clump(e + Vector3(0, 0.12, 0), Vector3(1.05, 0.60, 1.0) * s, crown, 105, 0.50 * tall / 5.4, 0.55)
		for q in 2:
			var o := Vector3(l.rng.randf_range(-1, 1), l.rng.randf_range(-0.15, 0.55), l.rng.randf_range(-1, 1)) * 0.95 * s
			l.clump(e + o, Vector3(0.58, 0.36, 0.55) * s, crown, 34, 0.42 * tall / 5.4, 0.7)
	return [b.mesh(), l.mesh()]


func _conifer_mesh(seed_value: int, layers := 19) -> ArrayMesh:
	var b := Builder.new(seed_value)
	var widen := 1.0 if layers > 12 else 1.35
	for i in layers:
		var t := i / float(layers - 1)
		var y := lerpf(0.9, 5.7, pow(t, 0.9))
		var reach := lerpf(1.60, 0.34, pow(t, 0.95)) * b.rng.randf_range(0.88, 1.12)
		var count := int(lerpf(11, 6, t))
		for k in count:
			var a := TAU * k / count + i * 1.1 + b.rng.randf_range(-0.2, 0.2)
			var out := Vector3(cos(a), 0, sin(a))
			var side := Vector3(-sin(a), 0, cos(a))
			var r := reach * b.rng.randf_range(0.85, 1.12)
			var p0 := Vector3(0, y + 0.10, 0)
			var p1 := p0 + out * r * 0.55 + Vector3(0, -r * 0.13, 0)
			var p2 := p0 + out * r + Vector3(0, -r * 0.42, 0)
			var w := r * 0.36 * widen
			var nn := (out * 0.75 + Vector3.UP * 0.62).normalized()
			var lit := clampf(0.22 + 0.5 * t + b.rng.randf() * 0.12, 0, 1)
			var ids := []
			for q in [[p0, 1.0, 0.0], [p1, 0.52, 0.55], [p2, 0.03, 1.0]]:
				for s in [-1.0, 1.0]:
					var drop := Vector3(0, -absf(w) * 0.22, 0)
					ids.append(b.vert(q[0] + side * s * w + drop, (nn + side * s * 0.35).normalized(), Vector2(0.5 + 0.5 * s, q[1]), Color(lit * lerpf(0.45, 1.15, q[2]), 0.5, 0.3 * t + 0.25 * q[2])))
			b.idx.append_array([ids[0], ids[1], ids[3], ids[0], ids[3], ids[2], ids[2], ids[3], ids[5], ids[2], ids[5], ids[4]])
	return b.mesh()


func _make_trees() -> void:
	var bark := _mat("wood")
	var leaf := _mat("leaf", {"leaf_tex": _leaf_tex, "dark": Color(0.215, 0.255, 0.16), "light": Color(0.50, 0.525, 0.30)})
	var kinds := [_tree_meshes(3, 5.6, 0.16), _tree_meshes(8, 6.6, 0.10), _tree_meshes(14, 4.7, 0.22)]
	var spots := [[-6.4, -8.2, 1], [-12.6, -4.5, 0], [-13.8, 4.6, 1], [10.6, -8.6, 1], [11.6, -1.6, 0], [13.8, 3.4, 2], [5.0, -13.2, 0], [8.8, -15.0, 1],
		[-10.5, -15.0, 2], [-16.5, -10.0, 1], [16.0, -9.0, 0], [18.0, 1.0, 1], [-18.0, 0.0, 0], [14.0, -17.0, 1]]
	for s in spots:
		var t := Transform3D(Basis(Vector3.UP, _rng.randf_range(-0.5, 0.5)).scaled(Vector3.ONE * _rng.randf_range(0.92, 1.18)), Vector3(s[0], height(s[0], s[1]), s[1]))
		_add(kinds[s[2]][0], bark, t)
		_add(kinds[s[2]][1], leaf, t).gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	# low bushes, clustered at edges
	var bush := Builder.new(61)
	for q in [Vector3(0, 0.30, 0), Vector3(0.45, 0.20, 0.12), Vector3(-0.38, 0.22, 0.2), Vector3(0.05, 0.18, -0.42)]:
		bush.clump(q, Vector3(0.46, 0.34, 0.44), Vector3(0, 0.1, 0), 58, 0.30, 0.25)
	var bm := bush.mesh()
	var bts := []
	for p in [Vector2(3.1, -5.5), Vector2(8.9, -2.9), Vector2(9.4, -3.8), Vector2(-5.9, -5.0), Vector2(-5.4, -5.8), Vector2(-1.6, -8.6), Vector2(2.2, -8.8), Vector2(-5.4, 9.3), Vector2(6.3, 9.0),
		Vector2(-12.2, 7.2), Vector2(-12.8, -1.4), Vector2(9.8, 5.7), Vector2(10.8, 5.2), Vector2(4.2, -11.0), Vector2(-7.2, -13.5), Vector2(12.0, -5.8)]:
		bts.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.8, 1.5)), Vector3(p.x, height(p.x, p.y), p.y)))
	_multi(bm, _mat("leaf", {"leaf_tex": _leaf_tex, "dark": Color(0.20, 0.235, 0.15), "light": Color(0.455, 0.47, 0.285), "sway": 0.16}), bts)
	# conifers carry the middle distance
	var near_ts := [[], []]
	var far_ts := [[], []]
	var tries := 0
	while tries < 2600:
		tries += 1
		var a := _rng.randf() * TAU
		var r := 24.0 * pow(12.0, _rng.randf())
		var x := cos(a) * r
		var z := sin(a) * r
		if _noise.get_noise_2d(x * 0.45 + 300.0, z * 0.45) < 0.02 + 0.10 * exp(-pow((atan2(x, -z) + 0.22) / 0.30, 2.0)):
			continue
		if absf(x - stream_x(z)) < 5.0 and r < 60.0:
			continue
		var y := _far_height(x, z)
		var s := _rng.randf_range(0.85, 1.7) * (1.0 if r < 90.0 else 1.25)
		var t := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.95, 1.35), s)), Vector3(x, y - 0.3, z))
		(near_ts if r < 50.0 else far_ts)[tries % 2].append(t)
	var needle := _mat("leaf", {"leaf_tex": _needle_tex, "dark": Color(0.15, 0.195, 0.155), "light": Color(0.36, 0.415, 0.28), "sway": 0.10})
	var trunk := Builder.new(1)
	trunk.tube(PackedVector3Array([Vector3(0, -0.4, 0), Vector3(0, 2.0, 0), Vector3(0, 5.6, 0)]), PackedFloat32Array([0.17, 0.12, 0.03]), 7, _srgb("5a483b"))
	var tm := trunk.mesh()
	for i in 2:
		var cm := _conifer_mesh(70 + i)
		_multi(cm, needle, near_ts[i])
		_multi(tm, bark, near_ts[i])
		_multi(_conifer_mesh(80 + i, 11), needle, far_ts[i], false)


func _blade_clump() -> ArrayMesh:
	var b := Builder.new(5)
	for k in 7:
		var a := k * 2.399
		var out := Vector3(cos(a), 0, sin(a))
		var root := out * 0.15 * sqrt(k / 7.0 + 0.1)
		var tall := b.rng.randf_range(0.62, 1.05)
		var bend := b.rng.randf_range(0.10, 0.34)
		var ids := []
		for q in 4:
			var t := q / 3.0
			var p := root + out * bend * t * t + Vector3.UP * tall * (t - 0.12 * t * t)
			ids.append(b.vert(p, out, Vector2(-1, t), Color.WHITE))
			ids.append(b.vert(p, out, Vector2(1, t), Color.WHITE))
		for q in 2:
			b.idx.append_array([ids[q * 2], ids[q * 2 + 1], ids[q * 2 + 3], ids[q * 2], ids[q * 2 + 3], ids[q * 2 + 2]])
		b.idx.append_array([ids[4], ids[5], ids[6]])
	return b.mesh()


## Tiles of 8 m. Instances are shuffled, so drawing the first N of each tile is an even thinning.
func _make_grass() -> void:
	var clump := _blade_clump()
	var mat := _mat("grass")
	var tiles := {}
	for i in 175000:
		# denser near the clearing
		var r := 31.5 * pow(_rng.randf(), 0.72)
		var a := _rng.randf() * TAU
		var x := cos(a) * r
		var z := sin(a) * r + 1.0
		if absf(x) > 31.5 or absf(z) > 31.5:
			continue
		var st := _mask_at(x, z)
		if _rng.randf() < st.a * 1.25 + st.g * 2.0:
			continue
		var s := absf(x - stream_x(z))
		if s < 1.75:
			continue
		if (_hut_t.affine_inverse() * Vector3(x, _hut_t.origin.y, z)).abs().x < 2.3 and absf((_hut_t.affine_inverse() * Vector3(x, _hut_t.origin.y, z)).z) < 1.9:
			continue
		var patch := _noise.get_noise_2d(x * 2.6 + 20.0, z * 2.6)
		var tall := clampf(0.27 + patch * 0.42 + _rng.randf_range(-0.05, 0.10), 0.08, 0.60)
		tall *= 1.0 - 0.55 * smoothstep(0.0, 0.8, st.a)
		var reed := s < 2.6 and patch > 0.05
		if reed:
			tall = _rng.randf_range(0.55, 0.95)
		var dry := clampf(0.60 + _noise.get_noise_2d(x * 0.9, z * 0.9 + 90.0) * 1.5 + _rng.randf_range(-0.18, 0.18), 0.0, 1.0)
		var key := Vector2i(int((x + 32.0) / CHUNK), int((z + 32.0) / CHUNK))
		if not tiles.has(key):
			tiles[key] = PackedFloat32Array()
		var ang := _rng.randf() * TAU
		var ca := cos(ang) * (tall * 0.75 + 0.12)
		var sa := sin(ang) * (tall * 0.75 + 0.12)
		tiles[key].append_array([ca, 0.0, sa, x, 0.0, tall, 0.0, height(x, z) - 0.015, -sa, 0.0, ca, z,
			dry, _rng.randf(), 1.5 if reed else _rng.randf_range(0.8, 1.2), tall])
	for key in tiles:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = clump
		mm.instance_count = tiles[key].size() / 16
		mm.buffer = tiles[key]
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(mi)
		_grass.append(mi)


# ---- magic, light, sky ------------------------------------------------------------

func _make_magic() -> void:
	_magic = Node3D.new()
	_magic.position = Vector3(ROCK.x, height(ROCK.x, ROCK.y) + 0.4, ROCK.y)
	_magic.visible = false
	add_child(_magic)
	var p := GPUParticles3D.new()
	p.amount = 1500
	p.lifetime = 10.0
	p.explosiveness = 1.0
	p.visibility_aabb = AABB(Vector3(-4, -1, -4), Vector3(8, 9, 8))
	p.process_material = ShaderMaterial.new()
	p.process_material.shader = load("res://shaders/magic.gdshader")
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var q := QuadMesh.new()
	q.size = Vector2(0.17, 0.17)
	q.material = _mat("spark", {"energy": 3.4, "rim": 1.0})
	p.draw_pass_1 = q
	_magic.add_child(p)
	for c in [Color(0.35, 0.85, 1.0), Color(0.65, 0.35, 1.0), Color(1.0, 0.45, 0.12), Color(1.0, 0.92, 0.80)]:
		var l := OmniLight3D.new()
		l.light_color = c
		l.light_energy = 2.6
		l.omni_range = 6.0
		l.light_volumetric_fog_energy = 1.2
		_magic.add_child(l)
		_magic_lights.append(l)


func _make_lights() -> void:
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.4
	add_child(sun)
	fire_light = OmniLight3D.new()
	fire_light.light_color = Color(1.0, 0.50, 0.20)
	fire_light.omni_range = 13.0
	fire_light.omni_attenuation = 1.25
	fire_light.shadow_enabled = true
	fire_light.shadow_bias = 0.06
	fire_light.position = Vector3(FIRE.x, height(FIRE.x, FIRE.y) + 0.80, FIRE.y)
	add_child(fire_light)
	lamp = OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.62, 0.30)
	lamp.omni_range = 5.5
	lamp.shadow_enabled = true
	lamp.position = _hut_t * Vector3(-0.2, 1.75, -0.1)
	add_child(lamp)
	porch = OmniLight3D.new()
	porch.light_color = Color(1.0, 0.64, 0.32)
	porch.omni_range = 4.5
	porch.position = _hut_t * Vector3(0.52, 1.68, 2.30)
	add_child(porch)
	env = Environment.new()
	var sky := Sky.new()
	_sky_mat = _mat("sky")
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.adjustment_enabled = true
	env.fog_enabled = true
	env.fog_aerial_perspective = 0.55
	env.fog_sky_affect = 0.0
	env.glow_intensity = 0.55
	env.glow_strength = 1.0
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.ssao_radius = 1.1
	env.ssao_intensity = 2.0
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.9
	env.ssr_max_steps = 56
	env.sdfgi_cascades = 4
	env.sdfgi_min_cell_size = 0.2
	env.sdfgi_use_occlusion = true
	env.sdfgi_bounce_feedback = 0.4
	env.sdfgi_read_sky_light = true
	env.volumetric_fog_length = 90.0
	env.volumetric_fog_detail_spread = 2.0
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	_fog_volume = FogVolume.new()
	_fog_volume.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	_fog_volume.size = Vector3(11, 2.2, 60)
	_fog_volume.position = Vector3(-8.6, -0.1, -8)
	var fm := FogMaterial.new()
	fm.density = 0.05
	fm.albedo = Color(0.92, 0.95, 1.0)
	fm.edge_fade = 0.9
	fm.height_falloff = 1.2
	_fog_volume.material = fm
	add_child(_fog_volume)


func set_time(tod: String) -> void:
	time_of_day = tod
	var dusk := tod == "dusk"
	var dir := Vector3(-0.62, 0.17, -0.76) if dusk else Vector3(-0.80, 0.46, -0.38)
	sun.look_at_from_position(dir.normalized() * 40.0, Vector3.ZERO)
	sun.light_color = Color(1.0, 0.63, 0.44) if dusk else Color(1.0, 0.90, 0.75)
	sun.light_energy = 0.55 if dusk else 3.0
	sun.light_volumetric_fog_energy = 1.0 if dusk else 0.9
	fire_light.light_energy = 4.6 if dusk else 2.4
	fire_light.light_volumetric_fog_energy = 0.55 if dusk else 0.3
	lamp.light_energy = 3.6 if dusk else 1.0
	lamp.light_volumetric_fog_energy = 0.3
	porch.light_energy = 1.5 if dusk else 0.0
	porch.light_volumetric_fog_energy = 0.4
	_window_mat.emission_energy_multiplier = 2.6 if dusk else 0.35
	var p := {
		"zenith": Color(0.15, 0.215, 0.36), "horizon": Color(0.405, 0.435, 0.545), "band": Color(0.93, 0.62, 0.44),
		"cloud_lit": Color(0.70, 0.525, 0.525), "cloud_dark": Color(0.255, 0.285, 0.40), "low": Color(0.24, 0.24, 0.29),
		"sun_dir": dir, "sun_tint": Color(1.0, 0.62, 0.38), "sun_glow": 0.75, "energy": 0.70, "stars": 0.8, "cover": 0.44,
	} if dusk else {
		"zenith": Color(0.355, 0.51, 0.665), "horizon": Color(0.735, 0.80, 0.82), "band": Color(0.93, 0.87, 0.76),
		"cloud_lit": Color(0.95, 0.935, 0.90), "cloud_dark": Color(0.63, 0.685, 0.75), "low": Color(0.52, 0.55, 0.53),
		"sun_dir": dir, "sun_tint": Color(1.0, 0.90, 0.72), "sun_glow": 0.8, "energy": 1.0, "stars": 0.0, "cover": 0.50,
	}
	for k in p:
		_sky_mat.set_shader_parameter(k, p[k])
	env.ambient_light_energy = 1.45 if dusk else 0.85
	env.background_energy_multiplier = 1.0
	env.tonemap_exposure = 1.35 if dusk else 1.0
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.06
	env.fog_light_color = Color(0.38, 0.42, 0.54) if dusk else Color(0.70, 0.77, 0.80)
	env.fog_light_energy = 0.55 if dusk else 0.9
	env.fog_sun_scatter = 0.03
	env.volumetric_fog_albedo = Color(0.90, 0.92, 1.0)
	env.volumetric_fog_ambient_inject = 0.25
	for m in _smoke:
		m.set_shader_parameter("base", Color(0.52, 0.52, 0.55) if dusk else Color(0.78, 0.79, 0.80))
	_fog_for(applied.get("volfog", false))


func _fog_for(volumetric: bool) -> void:
	var dusk := time_of_day == "dusk"
	env.volumetric_fog_enabled = volumetric
	env.volumetric_fog_density = 0.0065 if dusk else 0.0045
	env.fog_density = (0.0030 if dusk else 0.0021) * (0.75 if volumetric else 1.0)
	_fog_volume.visible = volumetric


## Applies one resolved preset. Every key of Presets.BASE is handled here and nowhere else.
func apply(p: Dictionary) -> void:
	applied = p.duplicate()
	var vp := get_viewport()
	env.sdfgi_enabled = p.sdfgi
	RenderingServer.gi_set_use_half_resolution(p.sdfgi_half)
	_fog_for(p.volfog)
	env.ssao_enabled = p.ssao
	env.ssil_enabled = p.ssil
	env.ssr_enabled = p.ssr
	env.glow_enabled = p.glow
	for l in [sun, fire_light, lamp, porch] + _magic_lights:
		l.shadow_contact_shadows_allow = p.contact
	sun.light_angular_distance = 0.7 if p.soft else 0.0
	fire_light.light_size = 0.14 if p.soft else 0.0
	lamp.light_size = 0.08 if p.soft else 0.0
	var q := RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM if p.soft else RenderingServer.SHADOW_QUALITY_SOFT_LOW
	RenderingServer.directional_soft_shadow_filter_set_quality(q)
	RenderingServer.positional_soft_shadow_filter_set_quality(q)
	RenderingServer.directional_shadow_atlas_set_size(p.shadow_size, true)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if p.splits == 4 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	for g in _grass:
		g.visible = p.grass > 0.0
		# buffers hold the 200 % level
		g.multimesh.visible_instance_count = int(g.multimesh.instance_count * clampf(p.grass / 2.0, 0.0, 1.0))
	# FSR2 brings its own anti-aliasing; Godot warns if both are on even for a moment
	vp.use_taa = false
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if p.fsr2 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = 0.667 if p.fsr2 else 1.0
	vp.use_taa = p.taa and not p.fsr2
	_magic.visible = p.magic


func grass_instances() -> int:
	var total := 0
	for g in _grass:
		total += g.multimesh.instance_count
	return total


func magic_particles() -> int:
	return (_magic.get_child(0) as GPUParticles3D).amount


func magic_light_count() -> int:
	return _magic_lights.size()


func _process(dt: float) -> void:
	_t += dt
	if _spinner:
		_spinner.rotation.y += dt * 4.2
		_vane.rotation.y = -atan2(WIND.y, WIND.x) + sin(_t * 0.9) * 0.14
	if fire_light and time_of_day != "":
		var base := 4.6 if time_of_day == "dusk" else 2.4
		fire_light.light_energy = base * (1.0 + 0.10 * sin(_t * 9.0) + 0.07 * sin(_t * 23.0 + 1.0))
	if _magic and _magic.visible:
		for i in _magic_lights.size():
			var a := _t * 0.8 + i * TAU / 4
			_magic_lights[i].position = Vector3(cos(a) * 1.7, 1.2 + 0.9 * i + 0.4 * sin(_t + i), sin(a) * 1.7)


## The fixed camera path, t in 0..1: across the bank, along the fire, towards the hut and mast.
func camera_at(t: float) -> Transform3D:
	var eye := [Vector3(-1.6, 1.75, 12.2), Vector3(-2.6, 1.7, 8.6), Vector3(-1.9, 1.6, 5.4), Vector3(0.9, 1.65, 5.9), Vector3(3.2, 1.8, 7.0)]
	var look := [Vector3(1.0, 2.6, -4.0), Vector3(0.6, 2.4, -4.0), Vector3(1.6, 1.7, -3.0), Vector3(2.6, 2.4, -5.0), Vector3(-1.2, 2.6, -6.0)]
	var f := clampf(t, 0.0, 1.0) * (eye.size() - 1)
	var i := mini(int(f), eye.size() - 2)
	var u := f - i
	var e := _spline(eye, i, u)
	var l := _spline(look, i, u)
	e.y += height(e.x, e.z)
	return Transform3D(Basis(), e).looking_at(l, Vector3.UP)


func _spline(p: Array, i: int, u: float) -> Vector3:
	return p[i].cubic_interpolate(p[i + 1], p[maxi(i - 1, 0)], p[mini(i + 2, p.size() - 1)], u)
