extends "res://look/station/piece.gd"
## The two built landmarks of the station: the hut and the instrument mast.
## The glowing panes and the lantern flame; the time of day turns them up and down.
var window: StandardMaterial3D
## What a spell can heat (objects.gd): the hut's timber, roof and stones, and the mast.
var hut_work: Array = []
var mast_work: Array = []
var hut_fittings: Array = []
var mast_fittings: Array = []
var _at: Transform3D

## A one-room hut of thick, slightly crooked timber under a sagging shingle roof; door, two lit windows, chimney, lantern.
func hut() -> void:
	_at = Transform3D(Basis(Vector3.UP, Land.HUT_YAW), ground(Land.HUT, 0.12))
	var timber := Color("8a6a4e")
	var dark := Color("54402f")
	var b := Kit.new(7)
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
	hut_work.append(add(b.mesh(), paint.mat("wood"), _at))
	# shingles
	var r := Kit.new(8)
	var rows := 15
	var slate := [Color("6b5b50"), Color("5c5450"), Color("776352"), Color("66605a")]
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
				r.plate(Transform3D(bas, (p0 + p1) * 0.5 + up * r.rng.randf_range(0.03, 0.055)), Vector3(0.36 + r.rng.randf_range(-0.03, 0.06), 0.045, sw - 0.012), 0.008, slate[r.rng.randi() % 4])
				z += sw
	# boards under the shingles, seen from the eaves and from inside
	for side in [-1, 1]:
		for i in 8:
			var a := Vector3(side * 2.80 * i / 8, _roof_y(2.80 * i / 8), 0)
			var e := Vector3(side * 2.80 * (i + 1) / 8, _roof_y(2.80 * (i + 1) / 8), 0)
			for k in 4:
				var z := (k - 1.5) * (d + 0.96) / 4
				var down := Vector3(0, _sag(z) - 0.035, z)
				var dir := (e - a).normalized()
				r.box(Transform3D(Basis(dir, Vector3.BACK.cross(dir), Vector3.BACK), (a + e) * 0.5 + down), Vector3(a.distance_to(e) + 0.01, 0.03, (d + 0.96) / 4 + 0.01), 0.004, Color("5a4c40"))
	var prev := Vector3.ZERO
	for k in 9:
		var z := lerpf(-d * 0.5 - 0.62, d * 0.5 + 0.62, k / 8.0)
		var p := Vector3(0, _roof_y(0.0) + _sag(z) + 0.09, z)
		if k > 0:
			r.beam(prev, p, 0.26, 0.13, Color("5a4c40"), 0.03, 0.01)
		prev = p
	hut_work.append(add(r.mesh(), paint.mat("shingle"), _at))
	# footing stones and a leaning chimney
	var st := Kit.new(12)
	for i in 26:
		var a := TAU * i / 26.0
		var p := Vector3(clampf(cos(a) * 3.4, -w * 0.5 - 0.02, w * 0.5 + 0.02), -0.10, clampf(sin(a) * 3.0, -d * 0.5 - 0.02, d * 0.5 + 0.02))
		if p.z > d * 0.45 and p.x > -1.1 and p.x < 0.35:
			continue
		var s := st.rng.randf_range(0.24, 0.34)
		st.rock(Transform3D(Basis(Vector3.UP, a * 2.0).scaled(Vector3(s * 1.2, s * 0.8, s)), p), st.stone_planes(4), 2, 14.0)
	for i in 9:
		var y := 0.1 + i * 0.52
		for q in 4:
			var off := Vector3(0.22 if q & 1 else -0.22, 0, 0.22 if q & 2 else -0.22) * (1.0 - i * 0.035)
			st.rock(Transform3D(Basis(Vector3.UP, q * 1.3 + i).scaled(Vector3(0.34, 0.31, 0.33) * (1.0 - i * 0.03)), Vector3(w * 0.5 + 0.30 + i * 0.03, y, -0.75) + off), st.stone_planes(4), 2, 14.0)
	hut_work.append(add(st.mesh(), paint.mat("rock", {"moss": 0.5, "base": Color(0.50, 0.48, 0.45)}), _at))
	# warm panes and a hanging lantern
	window = StandardMaterial3D.new()
	window.albedo_color = Color(0.30, 0.20, 0.10)
	window.roughness = 0.25
	window.emission_enabled = true
	window.emission = Color(1.0, 0.52, 0.18)
	var pane := QuadMesh.new()
	pane.size = Vector2(0.84, 0.78)
	hut_fittings.append(add(pane, window, _at * Transform3D(Basis(), Vector3(1.11, 1.3, d * 0.5 + 0.01)), false))
	hut_fittings.append(add(pane, window, _at * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-w * 0.5 - 0.01, 1.3, 0)), false))
	var lan := Kit.new(3)
	var lt := Vector3(0.52, 1.72, d * 0.5 + 0.52)
	lan.rod(lt + Vector3(0, 0.34, -0.5), lt + Vector3(0, 0.34, 0.06), 0.022, Color("3a3632"))
	lan.rod(lt + Vector3(0, 0.34, 0), lt + Vector3(0, 0.14, 0), 0.008, Color("3a3632"))
	lan.lathe(Transform3D(Basis(), lt), PackedVector2Array([Vector2(0.0, 0.16), Vector2(0.10, 0.11), Vector2(0.09, 0.09)]), 8, Color("4a4038"))
	lan.lathe(Transform3D(Basis(), lt), PackedVector2Array([Vector2(0.09, -0.11), Vector2(0.10, -0.14), Vector2(0.0, -0.15)]), 8, Color("4a4038"))
	for k in 4:
		var a := TAU * k / 4 + 0.4
		lan.rod(lt + Vector3(cos(a) * 0.085, -0.11, sin(a) * 0.085), lt + Vector3(cos(a) * 0.085, 0.10, sin(a) * 0.085), 0.008, Color("4a4038"), 4)
	hut_fittings.append(add(lan.mesh(), paint.mat("wood", {"grain": 0.0, "rough": 0.5, "metal": 0.6}), _at, false))
	var bulb := SphereMesh.new()
	bulb.radius = 0.05
	bulb.height = 0.13
	bulb.radial_segments = 10
	bulb.rings = 6
	hut_fittings.append(add(bulb, window, _at * Transform3D(Basis(), lt - Vector3(0, 0.03, 0)), false))
	light(_at * Vector3(-0.2, 1.75, -0.1), Color(1.0, 0.62, 0.30), 5.5, 3.6, 0.8)
	light(_at * (lt + Vector3(0, -0.04, 0.12)), Color(1.0, 0.64, 0.32), 5.0, 1.8, 0.0)
	puffs(_at * Vector3(2.55, 4.85, -0.75), {"amount": 26, "life": 7.0, "radius": 0.10, "speed": 0.7, "size": Vector2(0.4, 0.7), "grow": 3.6, "params": {"density": 0.20}})


## Roof height above the hut floor at distance u from the ridge line: steep at the top, flared at the eaves.
func _roof_y(u: float) -> float:
	return 4.35 - 1.32 * u + 0.155 * u * u


func _sag(z: float) -> float:
	return -0.24 * (1.0 - pow(clampf(z / 2.2, -1.0, 1.0), 2.0)) + 0.05

## The landmark: a tall leaning mast with yards at three heights, turning cups, a vane, two streamers and an open ring head.
func mast() -> void:
	var base := ground(Land.MAST)
	var top := 12.4
	var b := Kit.new(21)
	var wood := Color("7e6148")
	var dark := Color("54402f")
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
		b.lathe(Transform3D(Basis(), base + Vector3(0.03, h, 0)), PackedVector2Array([Vector2(0.2, -0.09), Vector2(0.255, -0.07), Vector2(0.255, 0.07), Vector2(0.2, 0.09)]), 14, Color("4b4640"))
	# yards at three heights, turned to different bearings
	for y in [[5.2, 1.5, 0.5], [7.9, 1.15, 2.1], [10.3, 0.75, 1.1]]:
		var dir := Vector3(cos(y[2]), 0, sin(y[2]))
		var c := base + Vector3(0.08, y[0], 0.04)
		b.beam(c - dir * y[1], c + dir * y[1] * 0.8, 0.10, 0.10, dark, 0.02, 0.01)
		b.rod(c - dir * y[1] * 0.7, c + Vector3.UP * 0.62, 0.014, Color("3a3632"), 5)
		b.rod(c + dir * y[1] * 0.6, c + Vector3.UP * 0.62, 0.014, Color("3a3632"), 5)
	# ladder pegs
	for i in 15:
		var y := 2.9 + i * 0.42
		var a := 0.6 if i % 2 else 3.6
		b.rod(base + Vector3(0.06, y, 0.04), base + Vector3(0.06 + cos(a) * 0.36, y + 0.03, 0.04 + sin(a) * 0.36), 0.022, dark, 5)
	mast_work.append(add(b.mesh(), paint.mat("wood")))
	# guy ropes, bronze rings and the instrument head
	var m := Kit.new(22)
	var bronze := Color("9c7a48")
	for k in 3:
		var a := TAU * k / 3 - PI * 0.5
		var foot := Vector2(Land.MAST.x + cos(a) * 5.6, Land.MAST.y + sin(a) * 5.6)
		m.rod(Vector3(foot.x, land.height(foot.x, foot.y), foot.y), base + Vector3(0.10, 9.6, 0.05), 0.013, Color("4a4440"), 5)
		m.rod(Vector3(foot.x, land.height(foot.x, foot.y) - 0.2, foot.y), Vector3(foot.x, land.height(foot.x, foot.y) + 0.35, foot.y), 0.045, Color("4a4440"), 6)
	var head := base + Vector3(0.11, top + 0.42, -0.01)
	m.ring(Transform3D(Basis(Vector3.RIGHT, 1.25), head), 0.62, 0.028, bronze)
	m.ring(Transform3D(Basis(Vector3.BACK, 0.95) * Basis(Vector3.RIGHT, 0.3), head), 0.53, 0.022, bronze)
	m.lathe(Transform3D(Basis(), head), PackedVector2Array([Vector2(0, 0.13), Vector2(0.09, 0.09), Vector2(0.13, 0), Vector2(0.09, -0.09), Vector2(0, -0.13)]), 12, bronze)
	m.rod(head - Vector3.UP * 0.55, head + Vector3.UP * 0.75, 0.02, bronze)
	mast_fittings.append(add(m.mesh(), paint.mat("wood", {"grain": 0.0, "rough": 0.42, "metal": 0.75}), Transform3D.IDENTITY, false))
	# spinning cups on the middle yard, wind vane on the lower one
	var spinner := Node3D.new()
	spinner.position = base + Vector3(0.08, 8.35, 0.04) + Vector3(cos(2.1), 0, sin(2.1)) * -1.12
	root.add_child(spinner)
	moving.append({"node": spinner, "spin": 4.2})
	var cups := Kit.new(23)
	cups.rod(Vector3(0, -0.4, 0), Vector3(0, 0.05, 0), 0.02, bronze)
	for k in 3:
		var a := TAU * k / 3
		var e := Vector3(cos(a), 0, sin(a)) * 0.40
		cups.rod(Vector3.ZERO, e, 0.012, bronze, 5)
		cups.lathe(Transform3D(Basis(Vector3(cos(a), 0, sin(a)), PI * 0.5), e), PackedVector2Array([Vector2(0.0, -0.10), Vector2(0.07, -0.07), Vector2(0.10, 0.0), Vector2(0.09, 0.0), Vector2(0.0, -0.08)]), 10, bronze)
	var metal := paint.mat("wood", {"grain": 0.0, "rough": 0.42, "metal": 0.75})
	mast_fittings.append(add(cups.mesh(), metal, Transform3D(), false, spinner))
	var vane := Node3D.new()
	vane.position = base + Vector3(0.08, 5.65, 0.04) + Vector3(cos(0.5), 0, sin(0.5)) * -1.42
	root.add_child(vane)
	moving.append({"node": vane, "vane": -atan2(Paint.WIND.y, Paint.WIND.x)})
	var va := Kit.new(24)
	va.rod(Vector3(0, -0.45, 0), Vector3(0, 0.12, 0), 0.02, bronze)
	va.rod(Vector3(-0.55, 0, 0), Vector3(0.5, 0, 0), 0.016, bronze)
	va.box(Transform3D(Basis(), Vector3(0.52, 0.02, 0)), Vector3(0.34, 0.26, 0.015), 0.004, bronze)
	va.lathe(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(-0.55, 0, 0)), PackedVector2Array([Vector2(0.06, 0), Vector2(0.0, 0.18)]), 8, bronze)
	add(va.mesh(), metal, Transform3D(), false, vane)
	# two long streamers show the shared wind
	for c in [[10.75, 0.34, 2.3, "8f5f48"], [8.5, 0.24, 1.5, "b7a27c"]]:
		var s := Kit.new(1)
		for i in 25:
			for j in 4:
				s.vert(Vector3(0, (j / 3.0 - 0.5) * c[1] * (1.0 - i / 24.0 * 0.55), 0), Vector3.BACK, Vector2(i / 24.0, j / 3.0), Color.WHITE)
		for i in 24:
			for j in 3:
				s.idx.append_array([i * 4 + j, i * 4 + j + 1, i * 4 + j + 5, i * 4 + j, i * 4 + j + 5, i * 4 + j + 4])
		var mi := add(s.mesh(), paint.mat("cloth", {"base": Color(c[3]), "cloth_length": c[2]}), Transform3D(Basis(), base + Vector3(0.1, c[0], 0.03)), false)
		mi.custom_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))
