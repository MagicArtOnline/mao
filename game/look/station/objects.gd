extends RefCounted
## The loose and standing things a spell can act on, besides the two test stones (stones.gd, which also draws the bench): worn, hand-made
## shapes that fill the collision shape they were given. They share one material for each kind of surface; heat is a second
## skin over the same mesh (heat_skin.gdshader) that exists only while the thing is warm, so a cool one costs nothing extra.
const Kit = preload("res://look/station/mesh_kit.gd")
const Paint = preload("res://look/station/paint.gd")
const Stones = preload("res://look/station/stones.gd")
## What heat does to the surface of each material (kind in heat_skin.gdshader); anything else answers like stone.
const SKIN := {"stone": 0, "wood": 1, "metal": 2, "clay": 3, "cloth": 4, "plant": 1, "earth": 3}
const SHINE := {"wood": 0.6, "clay": 0.35, "cloth": 0.15, "plant": 0.15, "earth": 0.3}
## How far the heat spreads in it, against stone.
const SPREAD := {"wood": 0.8, "cloth": 0.62}
const TIMBER := Color("8a6a4e")
const DARK := Color("54402f")
const PALE := Color("b39470")
const IRON := Color("4b4640")
## Thin, low or half-buried things: their shadow says little and would cost a draw call in every shadow pass.
const NO_SHADOW := ["bucket", "pole", "gauge", "rail", "bridge", "outcrop"]

## How warm it is, as drawn. The skin, the light and the particles are made at the first warmth.
class Warm extends Stones.Heat:
	var paint: Paint
	var skins: Array = []
	var size := Vector3.ONE

	func show_band(body: Node3D, now: String) -> void:
		if light == null:
			if now == "cool": return
			Stones.add_sources(self, paint, body, size.min(Vector3.ONE * 0.8))
		var before := level
		super.show_band(body, now)
		if (before > 0.0) == (level > 0.0): return
		for skin: MeshInstance3D in skins: skin.material_overlay = material if level > 0.0 else null

	## Where the caster looks at it, or else the side that faces the caster.
	func _touch(body: Node3D) -> void:
		var at := body.global_position
		var camera := body.get_viewport().get_camera_3d() if body.is_inside_tree() else null
		if camera != null:
			var eye := camera.global_position
			for toward: Vector3 in [eye - camera.global_basis.z * 12.0, at]:
				var hit := body.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye + (toward - eye).normalized() * 0.4, toward))
				if hit.get("collider") != body: continue
				at = hit.position
				light.global_position = at + hit.normal * 0.25
				steam.global_position = at
				sparks.global_position = at
				break
		material.set_shader_parameter("touch", (skins[0] as Node3D).global_transform.affine_inverse() * at)

## drawn: the scenery that already shows this thing (the hut, the split rock, the pot over the fire), or empty. Things of a kind
## share one mesh; stones are each cut to their own shape.
static func build(paint: Paint, body: Node3D, id: String, size: Vector3, drawn: Array) -> Warm:
	var made_of: String = body.get_meta("material", "")
	if not drawn.is_empty(): return warm(paint, drawn, made_of, size)
	if id == "bench": return warm(paint, [Stones.bench(paint, body, size)], made_of, size)
	var kind: String = body.get_meta("kind", id)
	var key: String = id if made_of == "stone" else kind
	var parts: Array = paint.once("prop " + key, func() -> Array: return _parts(paint, body, kind, size).map(func(part: Array) -> Array: return [part[0].mesh(), part[1]]))
	return warm(paint, parts.map(func(part: Array) -> MeshInstance3D: return Paint.add(body, part[0], part[1], Transform3D.IDENTITY, not kind in NO_SHADOW)), made_of, size)

## What shows the heat of these meshes.
static func warm(paint: Paint, skins: Array, made_of: String, size: Vector3) -> Warm:
	var out := Warm.new()
	out.paint = paint
	out.size = size
	out.skins = skins
	out.shine = SHINE.get(made_of, 1.0)
	out.material = paint.mat("heat_skin", {"kind": SKIN.get(made_of, 0), "reach": clampf(size.length() * 0.45, 0.16, 0.6) * SPREAD.get(made_of, 1.0)})
	return out

## [[Kit, material], ...]: everything of one material is one mesh.
static func _parts(paint: Paint, body: Node3D, id: String, size: Vector3) -> Array:
	var wood := Kit.new(500 + absi(id.hash()) % 100)
	var other := Kit.new(700 + absi(id.hash()) % 100)
	var timber := paint.shared("wood")
	var iron := paint.shared("wood", {"grain": 0.0, "rough": 0.55, "metal": 0.5}, "iron")
	match id:
		"crate":
			_crate(wood, size)
			return [[wood, timber]]
		"barrel":
			_barrel(wood, size)
			return [[wood, timber]]
		"bucket":
			_bucket(wood, size)
			return [[wood, timber]]
		"woodpile":
			_woodpile(wood)
			return [[wood, timber]]
		"bridge":
			_bridge(wood)
			return [[wood, timber]]
		"shelter":
			_shelter(wood)
			return [[wood, timber]]
		"gauge":
			_gauge(wood)
			return [[wood, paint.shared("wood", {"grain": 0.0, "rough": 0.42, "metal": 0.7}, "bronze")]]
		"rail":
			_rail(wood)
			return [[wood, timber]]
		"pole":
			_pole(wood)
			return [[wood, timber]]
		"outcrop":
			_stone(wood, body, size)
			return [[wood, paint.shared("rock")]]
		"log":
			_log(wood, size)
			return [[wood, timber]]
		"sack":
			_sack(wood, size)
			return [[wood, paint.shared("wood", {"grain": 0.0, "rough": 0.97}, "sacking")]]
		"jar":
			_jar(wood, size)
			return [[wood, paint.shared("wood", {"grain": 0.22, "rough": 0.62}, "clay")]]
		"post":
			_post(wood)
			return [[wood, timber]]
		"lantern":
			_lantern(wood, other, size)
			var flame := StandardMaterial3D.new()
			flame.albedo_color = Color(0.45, 0.28, 0.12)
			flame.emission_enabled = true
			flame.emission = Color(1.0, 0.52, 0.18)
			flame.emission_energy_multiplier = 1.3
			return [[wood, iron], [other, flame]]
	if body.get_meta("material", "") == "stone":
		_stone(wood, body, size)
		return [[wood, paint.shared("stone", {"base": Color(0.40, 0.385, 0.36), "vein": Color(0.50, 0.48, 0.44), "layered": 0.35}, "loose_stone")]]
	_planks(wood, body, size)
	return [[wood, timber]]

## A hand-made box, wider at the top: uneven boards with gaps, worn round corner posts, a lid that sags, a rope tied round it.
static func _crate(kit: Kit, size: Vector3) -> void:
	var h := size * 0.5
	var rng := kit.rng
	var wide := func(y: float) -> float: return lerpf(0.88, 1.0, (y + h.y) / size.y)
	for side: float in [-1.0, 1.0]:
		var y := -h.y + 0.02
		while y < h.y - 0.08:
			var tall := minf(rng.randf_range(0.085, 0.15), h.y - 0.035 - y)
			var w: float = wide.call(y + tall * 0.5)
			var tint := TIMBER * rng.randf_range(0.78, 1.08)
			var lean := rng.randf_range(-0.035, 0.035)
			kit.box(Transform3D(Basis(Vector3.BACK, lean) * Basis(Vector3.RIGHT, side * 0.07), Vector3(rng.randf_range(-0.012, 0.012), y + tall * 0.5, side * (h.z * w - 0.035))), Vector3(size.x * w * rng.randf_range(0.90, 0.97), tall - 0.012, 0.024), 0.010, tint, 0.009)
			kit.box(Transform3D(Basis(Vector3.RIGHT, -lean) * Basis(Vector3.BACK, -side * 0.07), Vector3(side * (h.x * w - 0.035), y + tall * 0.5, rng.randf_range(-0.01, 0.01))), Vector3(0.024, tall - 0.012, size.z * w * rng.randf_range(0.86, 0.94)), 0.010, tint * 0.93, 0.009)
			y += tall
		for z: float in [-1.0, 1.0]:
			var post := PackedVector3Array()
			var radii := PackedFloat32Array()
			for k in 5:
				var at := lerpf(-h.y, h.y * rng.randf_range(0.82, 0.96), k / 4.0)
				var w: float = wide.call(at) * 0.93
				post.append(Vector3(side * h.x * w + rng.randf_range(-0.005, 0.005), at, z * h.z * w))
				radii.append(rng.randf_range(0.026, 0.036) * (0.8 if k in [0, 4] else 1.0))
			kit.tube(post, radii, 8, DARK, 0.08)
	# the lid: boards of unequal width, each bent under its own weight, one broken short
	var z := -h.z * 0.98
	for k in 4:
		var deep: float = [0.27, 0.21, 0.28, 0.22][k] * size.z
		var reach := h.x * (0.62 if k == 2 else rng.randf_range(0.97, 1.03))
		var sag := rng.randf_range(0.018, 0.034)
		var tint := TIMBER * rng.randf_range(0.92, 1.16)
		var drop := func(x: float) -> float: return h.y - 0.012 - sag * (1.0 - pow(x / h.x, 2.0))
		_bent_board(kit, -h.x * rng.randf_range(0.97, 1.03), reach, drop, z + 0.005, z + deep - 0.007, tint)
		z += deep
	kit.box(Transform3D(Basis.IDENTITY, Vector3(0, -h.y + 0.02, 0)), Vector3(size.x * 0.80, 0.03, size.z * 0.80), 0.006, DARK)
	# rope over the lid and under the box, with its knot
	var rope := Color("a08d68")
	for x: float in [-0.13, -0.105]:
		var loop := PackedVector3Array()
		for p in [[-0.225, 0.0], [-0.215, 0.80], [0.0, 0.94], [0.228, 0.99], [0.236, 0.90], [0.222, 0.0], [0.205, -0.93], [-0.215, -0.97], [-0.225, 0.0]]:
			var side := signf(p[0]) * 0.030 if absf(p[1]) < 0.95 and absf(p[0]) > 0.1 else 0.0
			loop.append(Vector3(x + 0.02 * p[1], h.y * p[1], p[0] + side))
		var thick := PackedFloat32Array()
		thick.resize(loop.size())
		thick.fill(0.011)
		kit.tube(loop, thick, 6, rope, 0.06)
	kit.tube(PackedVector3Array([Vector3(-0.15, h.y * 0.88, 0.05), Vector3(-0.11, h.y * 0.99, 0.055), Vector3(-0.07, h.y * 0.90, 0.045)]), PackedFloat32Array([0.018, 0.028, 0.016]), 8, rope * 0.9, 0.15)
	kit.tube(PackedVector3Array([Vector3(-0.08, h.y * 0.95, 0.05), Vector3(-0.01, h.y * 0.93, 0.09), Vector3(0.04, h.y * 0.90, 0.07)]), PackedFloat32Array([0.010, 0.009, 0.012]), 6, rope)

## A board along x whose upper face follows `height`, in one piece: its ends are a little askew.
static func _bent_board(kit: Kit, from: float, to: float, height: Callable, near: float, far: float, tint: Color) -> void:
	var skew := kit.rng.randf_range(-0.012, 0.012)
	var rows := []
	for s in 9:
		var x := lerpf(from, to, s / 8.0)
		var y: float = height.call(x)
		var bow := 0.004 * sin(s * 1.9 + near * 40.0)
		rows.append([Vector3(x + skew, y, near + bow), Vector3(x - skew, y, far + bow)])
	var thick := Vector3.DOWN * 0.024
	var face := func(corners: Array, out: Vector3) -> void:
		var normal: Vector3 = (corners[1] - corners[0]).cross(corners[2] - corners[0]).normalized()
		if normal.dot(out) < 0.0: normal = -normal
		var ids := corners.map(func(corner: Vector3) -> int: return kit.vert(corner, normal, Vector2(corner.x, corner.z), tint))
		kit.quad(ids[0], ids[1], ids[2], ids[3])
	for s in 8:
		var a: Vector3 = rows[s][0]
		var b: Vector3 = rows[s][1]
		var c: Vector3 = rows[s + 1][1]
		var d: Vector3 = rows[s + 1][0]
		face.call([a, b, c, d], Vector3.UP)
		face.call([d + thick, c + thick, b + thick, a + thick], Vector3.DOWN)
		face.call([a + thick, a, d, d + thick], Vector3.FORWARD)
		face.call([c + thick, c, b, b + thick], Vector3.BACK)
	face.call([rows[0][1] + thick, rows[0][1], rows[0][0], rows[0][0] + thick], Vector3.LEFT)
	face.call([rows[8][0] + thick, rows[8][0], rows[8][1], rows[8][1] + thick], Vector3.RIGHT)

## Staves bent over two iron hoops, a sunk lid with a bung.
static func _barrel(kit: Kit, size: Vector3) -> void:
	var h := size.y * 0.5
	var bulge := func(y: float) -> float: return lerpf(size.x * 0.5, size.x * 0.385, pow(absf(y / h), 1.8))
	var staves := 15
	for i in staves:
		var turn := Basis(Vector3.UP, TAU * i / staves)
		var tint := TIMBER * kit.rng.randf_range(0.78, 1.02)
		var top := h - kit.rng.randf_range(0.0, 0.018)
		for k in 6:
			var y0 := lerpf(-h, top, k / 6.0)
			var y1 := lerpf(-h, top, (k + 1) / 6.0)
			var r0: float = bulge.call(y0) - 0.018
			var r1: float = bulge.call(y1) - 0.018
			var a := turn * Vector3(0, y0, r0)
			var b := turn * Vector3(0, y1, r1)
			var along := (b - a).normalized()
			var x := turn.x
			kit.box(Transform3D(Basis(x, along, x.cross(along)), (a + b) * 0.5), Vector3(TAU * (r0 + r1) * 0.5 / staves * 0.985, a.distance_to(b) + 0.004, 0.034), 0.007, tint)
	for end: float in [-1.0, 1.0]:
		var y := end * (h - 0.05)
		kit.lathe(Transform3D(Basis.IDENTITY, Vector3(0, y, 0)), PackedVector2Array([Vector2(size.x * 0.37, 0), Vector2(0, 0)] if end > 0 else [Vector2(0, 0), Vector2(size.x * 0.37, 0)]), 20, DARK * 1.2)
	kit.rod(Vector3(0.05, h - 0.06, 0.04), Vector3(0.05, h - 0.02, 0.04), 0.035, PALE, 9)
	for y: float in [-0.62, -0.30, 0.30, 0.62]: kit.ring(Transform3D.IDENTITY.translated(Vector3(0, y * h, 0)), bulge.call(y * h) + 0.002, 0.011, IRON, 28)

## Bark with a broken branch, pale sawn ends.
static func _log(kit: Kit, size: Vector3) -> void:
	var points := PackedVector3Array()
	var radii := PackedFloat32Array()
	for k in 9:
		var t := k / 8.0 - 0.5
		points.append(Vector3(t * size.x * 0.97, 0.008 * sin(k * 1.7), 0.010 * cos(k * 1.3)))
		radii.append(size.y * 0.47 * (1.0 + 0.045 * sin(k * 2.3)))
	kit.tube(points, radii, 16, Color("5d4736"), 0.07)
	for end: float in [-1.0, 1.0]:
		for ring in [[0.41, 0.489, PALE], [0.27, 0.4915, PALE * 0.86], [0.13, 0.494, PALE * 0.98]]: kit.rod(Vector3(end * size.x * 0.40, 0, 0), Vector3(end * size.x * ring[1], 0, 0), size.y * ring[0], ring[2], 14)
	kit.tube(PackedVector3Array([Vector3(0.18, 0.08, 0.05), Vector3(0.23, 0.16, 0.09), Vector3(0.25, 0.20, 0.11)]), PackedFloat32Array([0.05, 0.038, 0.032]), 8, Color("6b5140"), 0.1)

## A slumped sack: heavy at the bottom, folds up to a tied neck.
static func _sack(kit: Kit, size: Vector3) -> void:
	var points := PackedVector3Array()
	var radii := PackedFloat32Array()
	for ring in [[-0.49, 0.36], [-0.44, 0.44], [-0.30, 0.49], [-0.12, 0.485], [0.04, 0.43], [0.17, 0.32], [0.26, 0.19], [0.31, 0.10], [0.35, 0.115], [0.42, 0.18], [0.47, 0.20]]:
		points.append(Vector3(0.05 * maxf(ring[0], 0.0), ring[0] * size.y, 0.03 * ring[0]))
		radii.append(ring[1] * size.x)
	kit.tube(points, radii, 22, Color("a08a66"), 0.055)
	for k in 2: kit.ring(Transform3D(Basis(Vector3.RIGHT, 0.12 * k), Vector3(0.015, (0.305 + 0.022 * k) * size.y, 0.01)), 0.105 * size.x, 0.010, Color("5f4c36"), 16)

## A thrown jar with finger lines, a cord round the neck and a cloth-wrapped stopper.
static func _jar(kit: Kit, size: Vector3) -> void:
	var clay := Color("96634a")
	var profile := PackedVector2Array([Vector2(0, -0.5)])
	for ring in [[0.27, -0.5], [0.30, -0.47], [0.40, -0.30], [0.475, -0.10], [0.495, 0.02], [0.465, 0.13], [0.38, 0.23], [0.26, 0.30], [0.215, 0.34], [0.215, 0.385], [0.265, 0.42], [0.25, 0.44], [0.17, 0.44]]: profile.append(Vector2(ring[0], ring[1]))
	for i in profile.size(): profile[i] = Vector2(profile[i].x * size.x, profile[i].y * size.y)
	kit.lathe(Transform3D(Basis(Vector3.BACK, 0.012)), profile, 28, clay)
	for y: float in [0.06, 0.10]: kit.ring(Transform3D.IDENTITY.translated(Vector3(0, y * size.y, 0)), 0.482 * size.x, 0.004, clay * 0.72, 28)
	kit.ring(Transform3D(Basis(Vector3.RIGHT, 0.06), Vector3(0, 0.355 * size.y, 0)), 0.222 * size.x, 0.009, Color("a08d68"), 18)
	kit.tube(PackedVector3Array([Vector3(0, 0.38, 0) * size.y, Vector3(0, 0.45, 0) * size.y, Vector3(0.004, 0.495 * size.y, 0)]), PackedFloat32Array([0.19 * size.x, 0.20 * size.x, 0.12 * size.x]), 12, Color("b5a888"), 0.06)

## Stones cut to hug the collision shapes: every plane is the shape's own extent in one of many directions.
static func _stone(kit: Kit, body: Node3D, size: Vector3) -> void:
	var stones := []
	for child in body.get_children():
		if child is CollisionShape3D and child.shape is ConvexPolygonShape3D: stones.append([child.position, child.shape.points])
	if stones.is_empty():
		var corners := PackedVector3Array()
		for i in 8: corners.append(size * 0.5 * Vector3(1 if i & 1 else -1, 1 if i & 2 else -1, 1 if i & 4 else -1))
		stones.append([Vector3.ZERO, corners])
	var dirs := [Vector3.UP, Vector3.DOWN]
	for k in 46:
		var y := 0.95 - 1.8 * k / 45.0
		dirs.append(Vector3(cos(k * 2.4) * sqrt(1.0 - y * y), y, sin(k * 2.4) * sqrt(1.0 - y * y)))
	for stone in stones:
		var middle := Vector3.ZERO
		for p in stone[1]: middle += p / stone[1].size()
		var planes := []
		for d: Vector3 in dirs:
			var most := 0.0
			for p in stone[1]: most = maxf(most, d.dot(p - middle))
			planes.append([d, most * (1.0 if absf(d.y) == 1.0 else 0.97)])
		kit.rock(Transform3D(Basis.IDENTITY, stone[0] + middle), planes, 4 if size.x > 0.5 else 3, 30.0, 0.03)

## A staved bucket with two hoops and a bail that has fallen to one side.
static func _bucket(kit: Kit, size: Vector3) -> void:
	var h := size.y * 0.5
	var r := size.x * 0.5
	for i in 11:
		var turn := Basis(Vector3.UP, TAU * i / 11)
		var top := h - kit.rng.randf_range(0.0, 0.014)
		var a := turn * Vector3(0, -h, r * 0.71)
		var b := turn * Vector3(0, top, r * 0.94)
		var along := (b - a).normalized()
		kit.box(Transform3D(Basis(turn.x, along, turn.x.cross(along)), (a + b) * 0.5), Vector3(TAU * r * 0.86 / 11, a.distance_to(b), 0.018), 0.005, Color("75573f") * kit.rng.randf_range(0.85, 1.12), 0.003)
	kit.lathe(Transform3D(Basis.IDENTITY, Vector3(0, -h + 0.03, 0)), PackedVector2Array([Vector2(r * 0.70, 0), Vector2(0, 0)]), 14, DARK)
	for y: float in [-0.55, 0.45]: kit.ring(Transform3D.IDENTITY.translated(Vector3(0, y * h, 0)), r * lerpf(0.76, 1.0, (y + 1.0) * 0.5) + 0.002, 0.008, IRON, 20)
	var bail := PackedVector3Array()
	var thin := PackedFloat32Array()
	for k in 9:
		bail.append(Vector3(cos(PI * k / 8) * r * 0.98, h * 0.82 - 0.02 * sin(PI * k / 8), sin(PI * k / 8) * r * 1.08))
		thin.append(0.006)
	kit.tube(bail, thin, 5, IRON)

## Split billets in three rows.
static func _woodpile(kit: Kit) -> void:
	for i in 14:
		var row := 0 if i < 6 else (1 if i < 11 else 2)
		var column: int = i - [0, 6, 11][row]
		var p := Vector3(0, 0.09 + row * 0.19, -0.575 + (column + row * 0.5) * 0.23)
		kit.tube(PackedVector3Array([p - Vector3(kit.rng.randf_range(0.30, 0.35), 0, 0), p + Vector3(kit.rng.randf_range(0.28, 0.35), 0, 0)]), PackedFloat32Array([0.105, 0.10]), 8, Color("7b5f48") * kit.rng.randf_range(0.8, 1.15), 0.1)

static func _bridge(kit: Kit) -> void:
	for side in [-0.42, 0.42]: kit.beam(Vector3(-2.5, 0.0, side), Vector3(2.5, 0.06, side), 0.2, 0.17, DARK, 0.03, 0.02)
	for i in 15: kit.box(Transform3D(Basis(Vector3.UP, kit.rng.randf_range(-0.05, 0.05)), Vector3(-2.3 + i * 0.33, 0.14 + kit.rng.randf_range(-0.01, 0.015), kit.rng.randf_range(-0.04, 0.04))), Vector3(0.29, 0.07, 1.35), 0.016, Color("866a50"), 0.01)

## A shuttered box for thermometers on a post.
static func _shelter(kit: Kit) -> void:
	kit.beam(Vector3(0, -0.2, 0), Vector3(0, 1.25, 0), 0.15, 0.15, DARK)
	for i in 7:
		for q in 4: kit.box(Transform3D(Basis(Vector3.UP, -q * PI * 0.5) * Basis(Vector3.BACK, 0.5), Vector3(cos(q * PI * 0.5) * 0.30, 1.38 + i * 0.09, sin(q * PI * 0.5) * 0.30)), Vector3(0.02, 0.10, 0.58), 0.006, Color("a89a84"))
	kit.box(Transform3D(Basis.IDENTITY, Vector3(0, 1.28, 0)), Vector3(0.72, 0.06, 0.72), 0.015, DARK)
	kit.box(Transform3D(Basis(Vector3.BACK, 0.12), Vector3(0, 2.08, 0)), Vector3(0.90, 0.07, 0.86), 0.02, DARK)

static func _gauge(kit: Kit) -> void:
	kit.beam(Vector3(0, -0.2, 0), Vector3(0, 0.72, 0), 0.09, 0.09, DARK)
	kit.lathe(Transform3D(Basis.IDENTITY, Vector3(0, 0.72, 0)), PackedVector2Array([Vector2(0, 0), Vector2(0.075, 0.0), Vector2(0.075, 0.30), Vector2(0.14, 0.42), Vector2(0.13, 0.42), Vector2(0.06, 0.30), Vector2(0, 0.28)]), 16, Color("9c7a48"))

## Three posts and two long rails, as its shapes have them.
static func _rail(kit: Kit) -> void:
	for post in [[-2.6, -2.57, 0.92, 0.02], [0.0, -0.03, 0.94, 0.0], [2.6, 2.64, 0.90, -0.02]]: kit.beam(Vector3(post[0], -0.4, 0), Vector3(post[1], post[2], post[3]), 0.13, 0.13, DARK, 0.03, 0.015)
	kit.beam(Vector3(-2.65, 0.74, 0), Vector3(0.05, 0.70, 0.02), 0.12, 0.07, Color("75604c"), 0.02, 0.015)
	kit.beam(Vector3(-0.05, 0.71, -0.02), Vector3(2.65, 0.75, 0.01), 0.12, 0.07, Color("6d5946"), 0.02, 0.015)

static func _pole(kit: Kit) -> void:
	for k in 6: kit.beam(Vector3(0.01 * k, -0.1 + k * 0.27, 0), Vector3(0.01 * (k + 1), 0.17 + k * 0.27, 0), 0.055, 0.055, Color("a89a84") if k % 2 else Color("7a4f3e"), 0.008, 0.0)

## A crooked post with an arm and a brace, wedged between stones.
static func _post(kit: Kit) -> void:
	kit.tube(PackedVector3Array([Vector3(0.01, -0.25, 0), Vector3(0.0, 0.5, 0.012), Vector3(-0.012, 1.2, 0.0), Vector3(0.008, 1.8, -0.01), Vector3(0.0, 2.2, 0.0)]), PackedFloat32Array([0.105, 0.095, 0.085, 0.080, 0.070]), 10, DARK * 1.15, 0.07)
	kit.beam(Vector3(0.12, 2.0, 0), Vector3(-0.76, 2.035, 0.01), 0.075, 0.085, TIMBER, 0.02, 0.008)
	kit.beam(Vector3(-0.03, 1.60, 0), Vector3(-0.42, 1.99, 0), 0.055, 0.06, DARK, 0.014, 0.006)
	for k in 3: kit.ring(Transform3D(Basis(Vector3.BACK, 0.2), Vector3(0, 1.93 + 0.05 * k, 0)), 0.092, 0.012, Color("a08d68"), 14)
	for k in 5: kit.tube(PackedVector3Array([Vector3(cos(k * 1.26) * 0.17, -0.06, sin(k * 1.26) * 0.17), Vector3(cos(k * 1.26) * 0.12, 0.12 + 0.03 * (k % 2), sin(k * 1.26) * 0.12)]), PackedFloat32Array([0.05, 0.035]), 7, DARK, 0.15)

## A tin lantern: roof, four ribs, foot, a flame behind them; the bail and the rope reach up to the hook it hangs from.
static func _lantern(kit: Kit, flame: Kit, size: Vector3) -> void:
	var r := size.x * 0.5
	var h := size.y * 0.5
	kit.lathe(Transform3D.IDENTITY, PackedVector2Array([Vector2(0, -h), Vector2(r * 0.92, -h), Vector2(r * 0.96, -h + 0.03), Vector2(r * 0.70, -h + 0.05), Vector2(0, -h + 0.05)]), 14, IRON)
	kit.lathe(Transform3D.IDENTITY, PackedVector2Array([Vector2(0, 0.055), Vector2(r * 1.0, 0.055), Vector2(r * 0.98, 0.075), Vector2(r * 0.45, 0.135), Vector2(r * 0.25, 0.165), Vector2(0, h)]), 14, IRON)
	for k in 4: kit.rod(Vector3(cos(k * PI * 0.5 + 0.4) * r * 0.80, -h + 0.03, sin(k * PI * 0.5 + 0.4) * r * 0.80), Vector3(cos(k * PI * 0.5 + 0.4) * r * 0.84, 0.07, sin(k * PI * 0.5 + 0.4) * r * 0.84), 0.008, IRON, 5)
	kit.ring(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, h + 0.03, 0)), 0.045, 0.006, IRON, 14)
	kit.rod(Vector3(0, h + 0.07, 0), Vector3(0, 0.52, 0), 0.008, Color("a08d68"), 5)
	flame.lathe(Transform3D.IDENTITY, PackedVector2Array([Vector2(0, -h + 0.05), Vector2(r * 0.42, -h + 0.08), Vector2(r * 0.50, -0.06), Vector2(r * 0.30, 0.03), Vector2(0, 0.055)]), 12, Color.WHITE)

## Anything without a drawing of its own: upright weathered boards over each of its shapes.
static func _planks(kit: Kit, body: Node3D, size: Vector3) -> void:
	var boxes := []
	for child in body.get_children():
		if child is CollisionShape3D and child.shape is BoxShape3D: boxes.append([child.position, child.shape.size])
	if boxes.is_empty(): boxes = [[Vector3.ZERO, size]]
	for box in boxes:
		var long: Vector3 = box[1]
		var axis := 0 if long.x >= long.z else 2
		var count := maxi(1, roundi(long[axis] / 0.26))
		for k in count:
			var at: Vector3 = box[0]
			at[axis] += ((k + 0.5) / count - 0.5) * long[axis]
			var board := long
			board[axis] = long[axis] / count - 0.012
			board.y -= kit.rng.randf_range(0.0, 0.05)
			kit.box(Transform3D(Basis.IDENTITY, at), board, 0.016, TIMBER, 0.008)
