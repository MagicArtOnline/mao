extends RefCounted
## Small procedural mesh builder of the station look: bevelled timbers, tubes, lathes, rings, planar rocks, leaf cards and grass blades.
## Everything is appended to one buffer, so a whole building becomes one draw call. Pure geometry: no materials, no nodes.

var v := PackedVector3Array()
var n := PackedVector3Array()
var uv := PackedVector2Array()
var c := PackedColorArray()
var idx := PackedInt32Array()
var rng := RandomNumberGenerator.new()


func _init(seed_value := 1) -> void:
	rng.seed = seed_value


func vert(p: Vector3, normal: Vector3, tex: Vector2, col: Color) -> int:
	v.append(p)
	n.append(normal)
	uv.append(tex)
	c.append(col)
	return v.size() - 1


## Takes over everything another kit has made, so several things become one draw call.
func join(other: RefCounted) -> void:
	var first := v.size()
	v.append_array(other.v)
	n.append_array(other.n)
	uv.append_array(other.uv)
	c.append_array(other.c)
	for i in other.idx: idx.append(first + i)


## Adds a triangle with the winding Godot treats as front-facing for its own normals.
func tri(a: int, b: int, d: int) -> void:
	var face := (v[a] - v[d]).cross(v[a] - v[b])
	if face.dot(n[a] + n[b] + n[d]) < 0.0:
		idx.append_array([a, d, b])
	else:
		idx.append_array([a, b, d])


func quad(a: int, b: int, d: int, e: int) -> void:
	tri(a, b, d)
	tri(a, d, e)


## A box with chamfered edges. Corners are nudged by `jitter` metres so it looks cut by hand.
func box(t: Transform3D, size: Vector3, bevel := 0.02, col := Color.WHITE, jitter := 0.0) -> void:
	var h := size * 0.5
	bevel = minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.6)
	var long_axis := size.max_axis_index()
	var off := Vector2(rng.randf() * 7.0, rng.randf() * 7.0)
	var tint := col * rng.randf_range(0.86, 1.12)
	tint.a = 1.0
	var nb := t.basis.inverse().transposed()
	var ids := []
	for i in 8:
		var s := Vector3(1 if i & 1 else -1, 1 if i & 2 else -1, 1 if i & 4 else -1)
		var j := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * jitter
		var corner := []
		for axis in 3:
			var p := s * h - s * bevel
			p[axis] = s[axis] * h[axis]
			p += j
			var nn := Vector3.ZERO
			nn[axis] = s[axis]
			var side := (axis + 1) % 3
			if side == long_axis:
				side = (axis + 2) % 3
			var along := p[long_axis] if axis != long_axis else p[(axis + 1) % 3]
			corner.append(vert(t * p, (nb * nn).normalized(), Vector2(along, p[side]) + off, tint))
		ids.append(corner)
	for axis in 3:
		var a := 1 << ((axis + 1) % 3)
		var b := 1 << ((axis + 2) % 3)
		for s in [0, 1 << axis]:
			quad(ids[s][axis], ids[s | a][axis], ids[s | a | b][axis], ids[s | b][axis])
		# the four edges that run along this axis
		var e1 := (axis + 1) % 3
		var e2 := (axis + 2) % 3
		for k in 4:
			var base := (a if k & 1 else 0) | (b if k & 2 else 0)
			var far_end := base | (1 << axis)
			quad(ids[base][e1], ids[far_end][e1], ids[far_end][e2], ids[base][e2])
	for i in 8:
		tri(ids[i][0], ids[i][1], ids[i][2])


## A thin plate for shingles by the hundred: the top is a little smaller than the foot.
func plate(t: Transform3D, size: Vector3, bevel: float, col: Color) -> void:
	var off := Vector2(rng.randf() * 7.0, rng.randf() * 7.0)
	var tint := col * rng.randf_range(0.86, 1.12)
	tint.a = 1.0
	var corners := [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]
	var rows := [[], []]
	for i in 4:
		var s: Vector3 = corners[i]
		for k in 2:
			var p := Vector3(s.x * (size.x * 0.5 - bevel * (1 - k)), size.y * (0.5 - k), s.z * (size.z * 0.5 - bevel * (1 - k)))
			rows[k].append(vert(t * p, (t.basis * (Vector3.UP + s * (0.12 + 0.9 * k))).normalized(), Vector2(p.x, p.z) + off, tint))
	quad(rows[0][0], rows[0][1], rows[0][2], rows[0][3])
	for i in 4: quad(rows[0][i], rows[0][(i + 1) % 4], rows[1][(i + 1) % 4], rows[1][i])
	var under := []
	for corner in rows[1]: under.append(vert(v[corner], (t.basis * Vector3.DOWN).normalized(), uv[corner], tint))
	quad(under[0], under[1], under[2], under[3])


## A timber between two points.
func beam(a: Vector3, b: Vector3, w: float, d: float, col: Color, bevel := 0.025, jitter := 0.008) -> void:
	var dir := (b - a).normalized()
	var ref := Vector3.UP if absf(dir.y) < 0.95 else Vector3.FORWARD
	var x := dir.cross(ref).normalized()
	box(Transform3D(Basis(x, dir, x.cross(dir)), (a + b) * 0.5), Vector3(w, a.distance_to(b), d), bevel, col, jitter)


func tube(pts: PackedVector3Array, radii: PackedFloat32Array, sides := 10, col := Color.WHITE, rough := 0.0) -> void:
	var length := 0.0
	var start := v.size()
	var x := Vector3.ZERO
	for i in pts.size():
		var dir := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		if i == 0:
			x = dir.cross(Vector3.FORWARD if absf(dir.z) < 0.9 else Vector3.RIGHT).normalized()
		else:
			length += pts[i].distance_to(pts[i - 1])
			x = (x - dir * x.dot(dir)).normalized()
		var y := dir.cross(x)
		for k in sides + 1:
			var a := TAU * k / sides
			var nn := x * cos(a) + y * sin(a)
			var r := radii[i] * (1.0 + rough * sin(a * 3.0 + i * 0.7) * 0.6 + rough * sin(a * 5.0 + 1.3) * 0.4)
			vert(pts[i] + nn * r, nn, Vector2(length, a * maxf(radii[i], 0.05)), col)
	var row := sides + 1
	for i in pts.size() - 1:
		for k in sides:
			var a := start + i * row + k
			quad(a, a + 1, a + row + 1, a + row)
	for e in [0, pts.size() - 1]:
		var dir: Vector3 = (pts[0] - pts[1]).normalized() if e == 0 else (pts[e] - pts[e - 1]).normalized()
		var mid := vert(pts[e], dir, Vector2.ZERO, col)
		var ring := []
		for k in sides + 1:
			ring.append(vert(v[start + e * row + k], dir, Vector2(0.1 * cos(TAU * k / sides), 0.1 * sin(TAU * k / sides)), col))
		for k in sides:
			tri(mid, ring[k], ring[k + 1])


func rod(a: Vector3, b: Vector3, r: float, col: Color, sides := 6) -> void:
	tube(PackedVector3Array([a, b]), PackedFloat32Array([r, r]), sides, col)


## profile: x = radius, y = height.
func lathe(t: Transform3D, profile: PackedVector2Array, sides := 20, col := Color.WHITE) -> void:
	var start := v.size()
	for i in profile.size():
		var d := profile[mini(i + 1, profile.size() - 1)] - profile[maxi(i - 1, 0)]
		for k in sides + 1:
			var a := TAU * k / sides
			var out := Vector3(cos(a), 0, sin(a))
			var nn := (out * d.y - Vector3.UP * d.x).normalized()
			vert(t * (out * profile[i].x + Vector3.UP * profile[i].y), (t.basis * nn).normalized(), Vector2(a * profile[i].x, profile[i].y), col)
	var row := sides + 1
	for i in profile.size() - 1:
		for k in sides:
			var a := start + i * row + k
			quad(a, a + 1, a + row + 1, a + row)


func ring(t: Transform3D, radius: float, thick: float, col: Color, sides := 40) -> void:
	var start := v.size()
	for i in sides + 1:
		var a := TAU * i / sides
		var out := Vector3(cos(a), 0, sin(a))
		for k in 7:
			var b := TAU * k / 6
			var nn := out * cos(b) + Vector3.UP * sin(b)
			vert(t * (out * radius + nn * thick), (t.basis * nn).normalized(), Vector2(a * radius, b * thick), col)
	for i in sides:
		for k in 6:
			var a := start + i * 7 + k
			quad(a, a + 1, a + 8, a + 7)


## A stone cut by a few big planes whose edges are rounded: 1/r is a high power mean of the planes.
## planes: Array of [normal, distance]. COLOR.r = worn edge, COLOR.g = height within the stone.
func rock(t: Transform3D, planes: Array, detail := 4, sharp := 16.0, chip := 0.03) -> void:
	var ico := icosphere(detail)
	var dirs: PackedVector3Array = ico[0]
	var faces: PackedInt32Array = ico[1]
	var fn := FastNoiseLite.new()
	fn.seed = rng.randi() % 10000
	fn.frequency = 1.1
	fn.fractal_octaves = 2
	var pts := PackedVector3Array()
	var edge := PackedFloat32Array()
	var lo := INF
	var hi := -INF
	for d in dirs:
		var total := 0.0
		var best := 0.0
		for pl in planes:
			var q := d.dot(pl[0]) / float(pl[1])
			if q > 0.0:
				total += pow(q, sharp)
				best = maxf(best, q)
		var inv := pow(total, 1.0 / sharp)
		var e := clampf((inv / best - 1.0) * sharp * 1.45, 0.0, 1.0)
		var r := (1.0 / inv) * (1.0 + chip * fn.get_noise_3dv(d * 2.0) * (0.35 + 1.3 * e))
		var p := d * r
		pts.append(p)
		edge.append(e)
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
	var normals := PackedVector3Array()
	normals.resize(pts.size())
	for i in range(0, faces.size(), 3):
		var a := pts[faces[i]]
		var fnm := (pts[faces[i + 1]] - a).cross(pts[faces[i + 2]] - a)
		if fnm.dot(a) < 0.0:
			fnm = -fnm
		for k in 3:
			normals[faces[i + k]] += fnm
	var nb := t.basis.inverse().transposed()
	var start := v.size()
	for i in pts.size():
		vert(t * pts[i], (nb * normals[i]).normalized(), Vector2.ZERO, Color(edge[i], (pts[i].y - lo) / (hi - lo), 0))
	for i in range(0, faces.size(), 3):
		tri(start + faces[i], start + faces[i + 1], start + faces[i + 2])


## Planes for a natural stone: `main` big faces spread apart, the rest close it further out.
func stone_planes(main := 5, squash := 0.72) -> Array:
	var out := []
	var tries := 0
	while out.size() < main and tries < 400:
		tries += 1
		var d := Vector3(rng.randfn(), rng.randfn() * 0.7 + 0.25, rng.randfn()).normalized()
		var ok := true
		for o in out:
			if d.angle_to(o[0]) < 0.95:
				ok = false
		if ok:
			out.append([d, rng.randf_range(0.62, 0.95) * (squash if absf(d.y) > 0.6 else 1.0)])
	for i in 8:
		var a := TAU * i / 8 + rng.randf() * 0.3
		out.append([Vector3(cos(a), rng.randf_range(-0.35, 0.3), sin(a)).normalized(), rng.randf_range(0.95, 1.15)])
	out.append([Vector3.UP, 1.0 * squash])
	out.append([Vector3.DOWN, 0.8])
	return out


static var _ico := {}


static func icosphere(level: int) -> Array:
	if _ico.has(level):
		return _ico[level]
	var g := (1.0 + sqrt(5.0)) / 2.0
	var p := PackedVector3Array()
	for q in [[-1, g, 0], [1, g, 0], [-1, -g, 0], [1, -g, 0], [0, -1, g], [0, 1, g], [0, -1, -g], [0, 1, -g], [g, 0, -1], [g, 0, 1], [-g, 0, -1], [-g, 0, 1]]:
		p.append(Vector3(q[0], q[1], q[2]).normalized())
	var f := PackedInt32Array([0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8, 3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1])
	for l in level:
		var mids := {}
		var nf := PackedInt32Array()
		for i in range(0, f.size(), 3):
			var m := []
			for k in 3:
				var a := f[i + k]
				var b := f[i + (k + 1) % 3]
				var key := mini(a, b) * 1000000 + maxi(a, b)
				if not mids.has(key):
					p.append(((p[a] + p[b]) * 0.5).normalized())
					mids[key] = p.size() - 1
				m.append(mids[key])
			nf.append_array([f[i], m[0], m[2], f[i + 1], m[1], m[0], f[i + 2], m[2], m[1], m[0], m[1], m[2]])
		f = nf
	_ico[level] = [p, f]
	return _ico[level]


## One leaf card. COLOR: r = light, g = random, b = sway.
func card(t: Transform3D, normal: Vector3, col: Color) -> void:
	var a := vert(t * Vector3(-0.5, -0.5, 0), normal, Vector2(0, 1), col)
	var b := vert(t * Vector3(0.5, -0.5, 0), normal, Vector2(1, 1), col)
	var d := vert(t * Vector3(0.5, 0.5, 0), normal, Vector2(1, 0), col)
	var e := vert(t * Vector3(-0.5, 0.5, 0), normal, Vector2(0, 0), col)
	idx.append_array([a, b, d, a, d, e])


## A cushion of leaves: cards on a flattened ellipsoid, normals from the cushion and the whole crown.
func clump(center: Vector3, r: Vector3, crown: Vector3, count: int, size: float, sway: float) -> void:
	for i in count:
		var d := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		if d.y < -0.35 and rng.randf() < 0.75:
			d.y = -d.y
		var depth := rng.randf_range(0.72, 1.04)
		var p := center + d * r * depth
		var facing := (d + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.38).normalized()
		var x := facing.cross(Vector3.UP).normalized()
		if x.length() < 0.1:
			x = Vector3.RIGHT
		var b := Basis(x, facing.cross(x).normalized() * -1.0, facing) * Basis(Vector3.BACK, rng.randf() * TAU)
		b = b.scaled_local(Vector3.ONE * size * rng.randf_range(0.75, 1.25))
		var nn := (d * 0.75 + (p - crown).normalized() * 0.55 + Vector3.UP * 0.15).normalized()
		var lit := clampf(0.42 + d.y * 0.38 + (depth - 0.9) * 1.2 + (p.y - crown.y) * 0.07, 0.0, 1.0)
		card(Transform3D(b, p), nn, Color(lit, rng.randf(), sway))


func arrays() -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_INDEX] = idx
	return a


func mesh() -> ArrayMesh:
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays())
	return m


## Two small textures painted in code: r = shade, a = coverage.
static func leaf_texture(needles: bool, seed_value := 5) -> ImageTexture:
	var s := 256
	var im := Image.create_empty(s, s, false, Image.FORMAT_RGBA8)
	im.fill(Color(0.5, 0.5, 0.5, 0.0))
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var leaves := []
	if needles:
		# a drooping frond: short needles along a stem that runs up the card
		for i in 46:
			var t := i / 45.0
			for side in [-1.0, 1.0]:
				var len_n := lerpf(0.42, 0.10, t) * r.randf_range(0.8, 1.1)
				leaves.append([Vector2(0.5, 0.97 - t * 0.86), Vector2(side, -0.62).normalized(), len_n, 0.020, 0.45 + 0.5 * t * r.randf_range(0.8, 1.2)])
		leaves.append([Vector2(0.5, 0.99), Vector2(0, -1), 0.95, 0.014, 0.25])
	else:
		for i in 26:
			var a := r.randf() * TAU
			var d := Vector2(cos(a), sin(a))
			var root := Vector2(0.5, 0.5) + d * r.randf_range(0.0, 0.24)
			var len_l := r.randf_range(0.17, 0.25)
			leaves.append([root, d.rotated(r.randf_range(-0.7, 0.7)), len_l, len_l * 0.27, r.randf_range(0.35, 0.95)])
	for l in leaves:
		var a: Vector2 = l[0] * s
		var d: Vector2 = l[1]
		var len_px: float = l[2] * s
		var w: float = l[3] * s
		var e := a + d * len_px
		var lo := a.min(e) - Vector2(w, w)
		var hi := a.max(e) + Vector2(w, w)
		for y in range(maxi(0, int(lo.y)), mini(s - 1, int(hi.y) + 1)):
			for x in range(maxi(0, int(lo.x)), mini(s - 1, int(hi.x) + 1)):
				var q := Vector2(x, y) - a
				var u := q.dot(d) / len_px
				if u <= 0.0 or u >= 1.0:
					continue
				var side_d := q.dot(d.orthogonal())
				var half := w * sin(PI * pow(u, 0.8))
				if absf(side_d) < half:
					var shade: float = l[4] * (1.0 if side_d > 0.0 else 0.82)
					if absf(side_d) < 1.1:
						shade *= 0.8
					im.set_pixel(x, y, Color(shade, shade, shade, 1.0))
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)
