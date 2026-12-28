extends RefCounted
## The loose and standing things a spell can act on, besides the two test stones (stones.gd, which also draws the bench): worn, hand-made
## shapes that fill the collision shape they were given. They share one material for each kind of surface; heat is a second
## skin over the same mesh (heat_skin.gdshader) that exists only while the thing is warm, so a cool one costs nothing extra.
const Kit = preload("res://look/station/mesh_kit.gd")
const Paint = preload("res://look/station/paint.gd")
const Stones = preload("res://look/station/stones.gd")
## What heat does to the surface of each material (kind in heat_skin.gdshader); anything else answers like stone.
const SKIN := {"stone": 0, "wood": 1, "metal": 2, "clay": 3, "cloth": 4}
const SHINE := {"wood": 0.6, "clay": 0.35, "cloth": 0.15}
## How far the heat spreads in it, against stone.
const SPREAD := {"wood": 0.8, "cloth": 0.62}
const TIMBER := Color("8a6a4e")
const DARK := Color("54402f")
const PALE := Color("b39470")
const IRON := Color("4b4640")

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

## drawn: the scenery that already shows this thing (the hut's timber, the split rock, the pot over the fire), or null.
static func build(paint: Paint, body: Node3D, id: String, size: Vector3, drawn: MeshInstance3D) -> Warm:
	var warm := Warm.new()
	warm.paint = paint
	warm.size = size
	if drawn != null: warm.skins.append(drawn)
	elif id == "bench": warm.skins.append(Stones.bench(paint, body, size))
	else:
		for part in _parts(paint, body, id, size): warm.skins.append(Paint.add(body, part[0].mesh(), part[1]))
	var made_of: String = body.get_meta("material", "")
	warm.shine = SHINE.get(made_of, 1.0)
	warm.material = paint.mat("heat_skin", {"kind": SKIN.get(made_of, 0), "reach": clampf(size.length() * 0.45, 0.16, 0.6) * SPREAD.get(made_of, 1.0)})
	return warm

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
			_barrel(wood, other, size)
			return [[wood, timber], [other, iron]]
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

## Boards with gaps between posts that lean a little outwards; one board has slipped, one lid board is short.
static func _crate(kit: Kit, size: Vector3) -> void:
	var h := size * 0.5
	for side: float in [-1.0, 1.0]:
		for k in 3:
			var y := -h.y + 0.085 + k * 0.155
			var slip := 0.07 if side > 0.0 and k == 2 else 0.0
			var out := 0.94 + 0.03 * k
			kit.box(Transform3D(Basis(Vector3.BACK, slip + kit.rng.randf_range(-0.02, 0.02)), Vector3(0, y - slip * 0.3, side * (h.z * out - 0.03))), Vector3(size.x * 0.97, 0.135, 0.026), 0.009, TIMBER, 0.006)
			kit.box(Transform3D(Basis(Vector3.RIGHT, kit.rng.randf_range(-0.025, 0.025)), Vector3(side * (h.x * out - 0.03), y, 0)), Vector3(0.026, 0.13, size.z * 0.92), 0.009, TIMBER * 0.93, 0.006)
		for z: float in [-1.0, 1.0]:
			kit.beam(Vector3(side * h.x * 0.86, -h.y, z * h.z * 0.82), Vector3(side * h.x * 0.93, h.y * 0.97, z * h.z * 0.90), 0.055, 0.055, DARK, 0.018, 0.008)
		# rope handles
		var loop := PackedVector3Array()
		for k in 7: loop.append(Vector3(side * (h.x * 0.98 + 0.03 * sin(PI * k / 6)), 0.08 - 0.09 * sin(PI * k / 6), (k / 6.0 - 0.5) * 0.2))
		kit.tube(loop, PackedFloat32Array([0.013, 0.013, 0.013, 0.013, 0.013, 0.013, 0.013]), 6, Color("a08d68"))
	for k in 4:
		var short := 0.80 if k == 2 else 1.0
		kit.box(Transform3D(Basis(Vector3.UP, kit.rng.randf_range(-0.035, 0.035)), Vector3((short - 1.0) * h.x, h.y - 0.018, (k - 1.5) * size.z * 0.243)), Vector3(size.x * 0.98 * short, 0.03, size.z * 0.225), 0.010, TIMBER * 1.06, 0.006)
	kit.box(Transform3D(Basis.IDENTITY, Vector3(0, -h.y + 0.02, 0)), Vector3(size.x * 0.86, 0.03, size.z * 0.84), 0.006, DARK)

## Staves bent over two iron hoops, a sunk lid with a bung.
static func _barrel(kit: Kit, iron: Kit, size: Vector3) -> void:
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
	for y: float in [-0.62, -0.30, 0.30, 0.62]: iron.ring(Transform3D.IDENTITY.translated(Vector3(0, y * h, 0)), bulge.call(y * h) + 0.002, 0.011, IRON, 28)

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

## A stone cut to hug its collision shape: every plane is the shape's own extent in one of many directions.
static func _stone(kit: Kit, body: Node3D, size: Vector3) -> void:
	var points := PackedVector3Array()
	for child in body.get_children():
		if child is CollisionShape3D and child.shape is ConvexPolygonShape3D: points = child.shape.points
	if points.is_empty():
		for i in 8: points.append(size * 0.5 * Vector3(1 if i & 1 else -1, 1 if i & 2 else -1, 1 if i & 4 else -1))
	var planes := []
	var dirs := [Vector3.UP, Vector3.DOWN]
	for k in 46:
		var y := 0.95 - 1.8 * k / 45.0
		dirs.append(Vector3(cos(k * 2.4) * sqrt(1.0 - y * y), y, sin(k * 2.4) * sqrt(1.0 - y * y)))
	for d: Vector3 in dirs:
		var most := 0.0
		for p in points: most = maxf(most, d.dot(p))
		planes.append([d, most * (1.0 if d.y != 0.0 and absf(d.y) == 1.0 else 0.97)])
	kit.rock(Transform3D.IDENTITY, planes, 4 if size.x > 0.5 else 3, 30.0, 0.03)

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
