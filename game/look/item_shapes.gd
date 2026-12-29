extends RefCounted
## What each kind of thing looks like (the ids of the core's ItemKinds): shapes shared by every look, which brings its own surfaces
## (look.gd item_surface). One drawing serves the world, the hand, the bag page and the icons. Pure geometry; nothing here decides anything.
##
## parts(kind, seed, amount) -> [[Mesh, surface name], ...], origin in the middle of the thing, what is up is +Y. A long thing lies along X, except the
## spade, which stands along Y with the blade down. amount: how many a heap or a rooted plant or patch still holds.
const Kit = preload("res://look/station/mesh_kit.gd")
const BARK := Color("6b5443")
const BARK_PALE := Color("a68c6c")
const CUT := Color("cdb48c")
const IRON := Color("7f7c77")
const IRON_WORN := Color("cbc7be")
const ASH := Color("bb9668")
const LEATHER := Color("5a3f2c")
const LEAF := Color("5f7147")
const LEAF_LIGHT := Color("8a9a62")
const LEAF_BACK := Color("7d8a68")
const STEM := Color("77804f")
const FLOWER := Color("e6dfc8")
const CLAY := Color("a4694b")
const CLAY_DARK := Color("84503a")
const SOIL := Color("6a4f3a")
const SOIL_DARK := Color("4f3a2b")
## The box round one of a kind, in metres: for its collision, its name and how far a camera stands from it.
const SIZE := {
	"stone": Vector3(0.26, 0.18, 0.22), "slate": Vector3(0.38, 0.075, 0.28), "branch": Vector3(0.95, 0.12, 0.20), "herb": Vector3(0.24, 0.40, 0.24),
	"clay": Vector3(0.22, 0.155, 0.195), "earth": Vector3(0.46, 0.20, 0.42), "splinter": Vector3(0.30, 0.085, 0.085), "spent_splinter": Vector3(0.30, 0.085, 0.085),
	"spade": Vector3(0.21, 1.12, 0.10), "lantern": Vector3(0.19, 0.34, 0.19),
}
## The same, where it is rooted in the ground.
const ROOTED_SIZE := {"herb": Vector3(0.42, 0.52, 0.42), "clay": Vector3(0.80, 0.24, 0.66), "splinter": Vector3(0.72, 0.52, 0.64)}
## Kinds that look a little different from one to the next.
const VARIANTS := {"stone": 3, "slate": 3, "branch": 3, "herb": 3}

static func size(kind: String, rooted := false) -> Vector3:
	return ROOTED_SIZE.get(kind, SIZE[kind]) if rooted else SIZE.get(kind, Vector3.ONE * 0.2)

## Which of the variants a thing shows, from its id alone, so that it stays the same after a load.
static func variant(kind: String, id: String) -> int:
	return absi(id.hash()) % int(VARIANTS.get(kind, 1))

static func parts(kind: String, seed_value := 0, amount := 1, rooted := false) -> Array:
	if rooted:
		match kind:
			"herb": return _plant(seed_value)
			"clay": return _clay_patch(amount)
			"splinter": return _cluster(amount)
	match kind:
		"stone": return _stone(seed_value)
		"slate": return _slate(seed_value)
		"branch": return _branch(seed_value)
		"herb": return _cut_herb(seed_value)
		"clay": return _clay()
		"earth": return _earth(amount)
		"splinter": return _splinter("crystal")
		"spent_splinter": return _splinter("spent_crystal")
		"spade": return _spade()
		"lantern": return _lantern()
	return _unknown()

# ------------------------------------------------------------------ stone

static func _stone(seed_value: int) -> Array:
	var kit := Kit.new(911 + seed_value * 7)
	var half := size("stone") * 0.5
	kit.rock(Transform3D(Basis.from_scale(half * 1.12), Vector3.ZERO), kit.stone_planes(5, 0.86), 4, 15.0, 0.03)
	return [[kit.mesh(), "stone"]]

## A split slab: a broad plate, and one or two thinner ones that hold on to it with steps between them.
static func _slate(seed_value: int) -> Array:
	var kit := Kit.new(37 + seed_value * 5)
	var half := size("slate") * 0.5
	for layer in [[-0.36, 0.62, 1.0, 0.0], [0.30, 0.42, 0.86, 0.05], [0.78, 0.26, 0.55, -0.16]]:
		var planes := [[Vector3.UP, 1.0], [Vector3.DOWN, 1.0]]
		for k in 7:
			var a := TAU * (k + kit.rng.randf_range(-0.28, 0.28)) / 7.0
			planes.append([Vector3(cos(a), kit.rng.randf_range(-0.12, 0.12), sin(a)).normalized(), kit.rng.randf_range(0.74, 1.02)])
		var reach := Vector3(half.x * layer[2], half.y * layer[1], half.z * layer[2])
		kit.rock(Transform3D(Basis(Vector3.UP, kit.rng.randf_range(-0.12, 0.12)).scaled_local(reach), Vector3(layer[3] * half.x, layer[0] * half.y, -layer[3] * half.z)), planes, 4, 34.0, 0.02)
	return [[kit.mesh(), "slate"]]

# ------------------------------------------------------------------ wood and leaves

static func _branch(seed_value: int) -> Array:
	var kit := Kit.new(61 + seed_value * 3)
	var long := size("branch").x
	var spine := PackedVector3Array()
	var radii := PackedFloat32Array()
	for k in 11:
		var t := k / 10.0
		spine.append(Vector3((t - 0.5) * long, 0.018 * sin(t * 5.2 + seed_value) + 0.007 * sin(t * 17.0), 0.026 * sin(t * 3.7 + seed_value * 2.0)))
		radii.append(lerpf(0.032, 0.012, pow(t, 0.8)) * (1.0 + 0.10 * sin(t * 23.0 + seed_value)))
	kit.tube(spine, radii, 12, BARK, 0.16)
	_break(kit, spine[0], spine[0] - spine[1], radii[0])
	_break(kit, spine[-1], spine[-1] - spine[-2], radii[-1])
	for twig in [[3, 0.17, 1.0, 0.5], [5, 0.13, -1.0, 0.35], [8, 0.10, 1.0, -0.4]]:
		var root: Vector3 = spine[twig[0]]
		var way := Vector3(0.75, twig[3], twig[2] * 0.75).normalized()
		var thick: float = radii[twig[0]] * 0.55
		var tip := root + way * float(twig[1])
		var elbow := root.lerp(tip, 0.5) + Vector3(0.012, 0.010, -0.008 * twig[2])
		kit.tube(PackedVector3Array([root, elbow, tip]), PackedFloat32Array([thick, thick * 0.75, thick * 0.4]), 8, BARK * 1.08, 0.12)
		_break(kit, tip, tip - elbow, thick * 0.4)
	# where a side branch once was
	kit.ring(Transform3D(Basis(Vector3.RIGHT, 0.3), spine[2] + Vector3(0, radii[2] * 0.82, 0)), 0.0085, 0.0045, BARK_PALE, 10)
	return [[kit.mesh(), "wood"]]

## The pale splintered end of broken wood.
static func _break(kit: Kit, at: Vector3, way: Vector3, radius: float) -> void:
	way = way.normalized()
	kit.tube(PackedVector3Array([at - way * radius * 0.2, at + way * radius * 0.35]), PackedFloat32Array([radius * 0.92, radius * 0.72]), 10, CUT, 0.2)
	var side := way.cross(Vector3.UP).normalized()
	for k in 3: kit.rod(at + side * radius * (k - 1) * 0.45, at + side * radius * (k - 1) * 0.38 + way * radius * (0.9 + 0.55 * (k % 2)), radius * 0.20, CUT * 0.93, 4)

## The whole drawing, larger or smaller about its middle.
static func _grow(kit: Kit, by: float) -> void:
	for i in kit.v.size(): kit.v[i] *= by

## A leaf with a folded middle, seen from both sides. It grows from root along way and bends down by droop towards its tip.
static func _leaf(kit: Kit, root: Vector3, way: Vector3, long: float, wide: float, droop: float, tint: Color, waves := 0.0) -> void:
	var side := way.cross(Vector3.UP).normalized()
	const STEPS := 7
	var rows := []
	for k in STEPS + 1:
		var t := k / float(STEPS)
		var middle := root + way * long * t + Vector3.DOWN * droop * t * t
		var half := wide * 0.5 * pow(sin(PI * clampf(t * 0.93 + 0.05, 0.0, 1.0)), 0.8) * (1.0 + waves * sin(t * 26.0))
		var lift := Vector3.UP * half * 0.42
		rows.append([middle - side * half + lift, middle, middle + side * half + lift])
	for face: float in [1.0, -1.0]:
		var shade: Color = tint if face > 0.0 else LEAF_BACK
		for k in STEPS:
			for half in 2:
				var a: Vector3 = rows[k][half]
				var b: Vector3 = rows[k][half + 1]
				var c: Vector3 = rows[k + 1][half + 1]
				var d: Vector3 = rows[k + 1][half]
				var normal := (b - a).cross(d - a) if k == 0 else (b - a).cross(d - a) + (c - d).cross(d - a)
				if normal.length_squared() < 1e-14: normal = Vector3.UP
				normal = normal.normalized()
				normal = (normal if normal.y > 0.0 else -normal) * face
				var tip := shade.lerp(LEAF_LIGHT if face > 0.0 else shade, 0.5 * k / STEPS)
				var uv := Vector2(0.03, 0.05)
				kit.quad(kit.vert(a, normal, uv, tip * (0.94 if half == 0 else 1.05)), kit.vert(b, normal, uv, tip * 0.82), kit.vert(c, normal, uv, tip * 0.82), kit.vert(d, normal, uv, tip * (0.94 if half == 0 else 1.05)))

## Stalks with flat heads of small pale flowers.
static func _stalk(kit: Kit, root: Vector3, tip: Vector3, head: float) -> void:
	var middle := root.lerp(tip, 0.55) + Vector3(tip.x - root.x, 0.0, tip.z - root.z) * -0.18
	kit.tube(PackedVector3Array([root, middle, tip]), PackedFloat32Array([0.0042, 0.0034, 0.0026]), 6, STEM)
	var up := (tip - middle).normalized()
	var flat := Basis(Quaternion(Vector3.UP, up))
	for k in 17:
		var r := sqrt(k / 16.0) * head
		var at := tip + flat * Vector3(cos(k * 2.4) * r, head * (0.62 - 0.42 * pow(r / head, 2.0)), sin(k * 2.4) * r)
		if k % 2 == 0: kit.rod(tip, at, 0.0011, STEM * 1.1, 4)
		kit.lathe(Transform3D(flat, at), PackedVector2Array([Vector2(0, -0.004), Vector2(0.0085, 0.0), Vector2(0.0078, 0.0045), Vector2(0, 0.0065)]), 6, FLOWER * kit.rng.randf_range(0.86, 1.04))

static func _plant(seed_value: int) -> Array:
	const GROWN := 1.45
	var kit := Kit.new(83 + seed_value)
	var foot := Vector3(0, -ROOTED_SIZE.herb.y * 0.5 / GROWN, 0)
	for k in 13:
		var turn := k * 2.4 + seed_value
		var rise := lerpf(0.35, 1.15, k / 12.0)
		var way := Vector3(cos(turn), rise, sin(turn)).normalized()
		_leaf(kit, foot, way, kit.rng.randf_range(0.15, 0.21) * lerpf(1.0, 0.82, k / 12.0), 0.052, lerpf(0.05, 0.015, k / 12.0), LEAF.lerp(LEAF_LIGHT, kit.rng.randf() * 0.35), 0.06)
	for k in 4:
		var turn := k * 1.9 + seed_value * 0.7
		var reach := kit.rng.randf_range(0.03, 0.085)
		_stalk(kit, foot, foot + Vector3(cos(turn) * reach, kit.rng.randf_range(0.25, 0.335), sin(turn) * reach), kit.rng.randf_range(0.030, 0.042))
	_grow(kit, GROWN)
	return [[kit.mesh(), "leaf"]]

## A few stalks and leaves, tied with a blade of grass: what one takes along.
static func _cut_herb(seed_value: int) -> Array:
	var kit := Kit.new(97 + seed_value)
	var foot := Vector3(0, -0.17, 0)
	var knot := foot + Vector3.UP * 0.065
	for k in 7:
		var turn := k * 2.4
		var way := Vector3(cos(turn) * 0.45, 1.0, sin(turn) * 0.45).normalized()
		kit.rod(foot + Vector3(cos(turn), 0, sin(turn)) * -0.012, knot, 0.0032, STEM, 5)
		_leaf(kit, knot, way, kit.rng.randf_range(0.13, 0.18), 0.046, 0.03, LEAF.lerp(LEAF_LIGHT, kit.rng.randf() * 0.35), 0.06)
	for k in 4:
		var turn := k * 1.7 + 0.5
		_stalk(kit, knot, knot + Vector3(cos(turn) * 0.05, kit.rng.randf_range(0.20, 0.265), sin(turn) * 0.05), 0.036)
	for k in 3: kit.ring(Transform3D(Basis(Vector3.RIGHT, 0.10 * (k - 1)), knot + Vector3.UP * 0.004 * (k - 1)), 0.0115, 0.0028, BARK_PALE, 12)
	_grow(kit, 1.18)
	return [[kit.mesh(), "leaf"]]

# ------------------------------------------------------------------ clay and earth

static func _lump(kit: Kit, at: Vector3, half: Vector3, turn := 0.0, sharp := 7.0) -> void:
	kit.rock(Transform3D(Basis(Vector3.UP, turn).scaled_local(half), at), kit.stone_planes(6, 0.9), 3, sharp, 0.045)

## A handful pressed together: the four fingers left their grooves across it.
static func _clay() -> Array:
	var kit := Kit.new(129)
	var half := size("clay") * 0.5
	kit.rock(Transform3D(Basis.from_scale(half * 1.06), Vector3.ZERO), kit.stone_planes(5, 0.92), 5, 3.0, 0.05)
	for i in kit.v.size():
		var p := kit.v[i]
		var up := smoothstep(-0.1, 0.55, p.y / half.y)
		var phase := (p.x / half.x * 1.9 + 0.35 * p.z / half.z) * PI
		var deep := pow(0.5 + 0.5 * cos(phase), 3.0) * up
		kit.v[i] = p + Vector3.DOWN * deep * half.y * 0.26
		kit.n[i] = (kit.n[i] + Vector3(-sin(phase) * 1.1 * pow(0.5 + 0.5 * cos(phase), 2.0) * up, 0, 0)).normalized()
	return [[kit.mesh(), "clay"]]

## A wet bank with steps where it was cut; it gets lower with every handful.
static func _clay_patch(amount: int) -> Array:
	var kit := Kit.new(131)
	var half := ROOTED_SIZE.clay * 0.5
	var full := clampf(amount / 6.0, 0.15, 1.0)
	_lump(kit, Vector3(0, -half.y * 1.0, 0), Vector3(half.x * 1.05, half.y * 1.1, half.z * 1.05), 0.2, 8.0)
	for k in ceili(6.0 * full):
		var turn := k * 2.4 + 0.6
		var out := 0.42 if k > 0 else 0.0
		_lump(kit, Vector3(cos(turn) * half.x * out, -half.y * 0.30 + half.y * 0.55 * (1.0 if k == 0 else 0.35), sin(turn) * half.z * out), Vector3(half.x * 0.46, half.y * 0.72, half.z * 0.44), turn, 6.0)
	return [[kit.mesh(), "clay"]]

## Loose earth: a low heap with clods, larger the more of it there is.
static func _earth(amount: int) -> Array:
	var kit := Kit.new(141)
	var grown := earth_scale(amount)
	var half := size("earth") * 0.5 * grown
	kit.rock(Transform3D(Basis.from_scale(Vector3(half.x, half.y * 1.1, half.z)), Vector3(0, -half.y * 0.25, 0)), kit.stone_planes(7, 0.8), 4, 5.0, 0.09)
	for k in 16:
		var turn := k * 2.4
		var out := sqrt((k + 1) / 16.0)
		var clod := kit.rng.randf_range(0.022, 0.055)
		kit.rock(Transform3D(Basis(Vector3.UP, turn).scaled_local(Vector3(clod, clod * 0.75, clod * 0.9)), Vector3(cos(turn) * half.x * out, half.y * (0.62 - 1.35 * out * out), sin(turn) * half.z * out)), kit.stone_planes(5, 0.85), 2, 9.0, 0.08)
	return [[kit.mesh(), "earth"]]

static func earth_scale(amount: int) -> float:
	return clampf(pow(amount, 1.0 / 3.0), 1.0, 2.4)

# ------------------------------------------------------------------ crystal

## Six uneven sides that narrow to points at both ends, broken flat at one of them. COLOR.r is the height, as the shard's shader reads it.
static func _crystal(kit: Kit, at: Transform3D, long: float, thick: float) -> void:
	var rings := []
	for level in [[0.0, 0.34], [0.10, 0.80], [0.38, 1.0], [0.72, 0.62], [1.0, 0.0]]:
		var ring := PackedVector3Array()
		for k in 6:
			var a := TAU * (k + 0.24 * sin(k * 2.3)) / 6.0
			ring.append(Vector3(cos(a) * thick * level[1], long * (level[0] + (0.05 * sin(k * 1.9) if level[0] > 0.0 and level[0] < 1.0 else 0.0)), sin(a) * thick * 0.78 * level[1]))
		rings.append([ring, level[0]])
	for r in rings.size() - 1:
		for k in 6:
			var corners := [rings[r][0][k], rings[r][0][(k + 1) % 6], rings[r + 1][0][(k + 1) % 6], rings[r + 1][0][k]]
			var normal: Vector3 = (corners[1] - corners[0]).cross(corners[3] - corners[0])
			if normal.length_squared() < 1e-14: normal = (corners[2] - corners[0]).cross(corners[3] - corners[0])
			var middle: Vector3 = (corners[0] + corners[1] + corners[2] + corners[3]) * 0.25
			if normal.dot(Vector3(middle.x, 0, middle.z)) < 0.0: normal = -normal
			normal = (at.basis * normal).normalized()
			var ids := []
			for i in 4: ids.append(kit.vert(at * corners[i], normal, Vector2.ZERO, Color(rings[r + (1 if i > 1 else 0)][1], 0, 0)))
			kit.quad(ids[0], ids[1], ids[2], ids[3])
	var foot := []
	for p in rings[0][0]: foot.append(kit.vert(at * p, -at.basis.y.normalized(), Vector2.ZERO, Color(0.5, 0, 0)))
	for k in range(1, 5): kit.tri(foot[0], foot[k], foot[k + 1])

static func _splinter(surface: String) -> Array:
	var kit := Kit.new(151)
	var long := size("splinter").x
	var lying := Basis(Vector3.BACK, -PI * 0.5)
	_crystal(kit, Transform3D(lying, Vector3(-long * 0.5, 0, 0)), long, 0.041)
	_crystal(kit, Transform3D(lying * Basis(Vector3.RIGHT, 0.30), Vector3(-long * 0.44, 0.015, 0.015)), long * 0.52, 0.024)
	return [[kit.mesh(), surface]]

## Splinters that stand in the frozen ground, as many as there still are, with the stumps of those that were taken.
static func _cluster(amount: int) -> Array:
	var crystals := Kit.new(157)
	var stones := Kit.new(159)
	var foot := -ROOTED_SIZE.splinter.y * 0.5
	for k in 5:
		var turn := k * 1.35
		var reach := kit_range(stones, 0.14, 0.27)
		_lump(stones, Vector3(cos(turn) * reach, foot + 0.02, sin(turn) * reach), Vector3(0.105, 0.07, 0.09) * kit_range(stones, 0.8, 1.35), turn, 16.0)
	for k in 3:
		var turn := k * TAU / 3.0 + 0.5
		var lean := Basis(Vector3(cos(turn), 0, sin(turn)).cross(Vector3.UP).normalized(), -0.42 - 0.08 * k)
		var at := Vector3(cos(turn) * 0.075, foot - 0.02, sin(turn) * 0.075)
		_crystal(crystals, Transform3D(lean, at), 0.50 - 0.07 * k if k < amount else 0.06, 0.056)
	return [[crystals.mesh(), "crystal"], [stones.mesh(), "stone"]]

static func kit_range(kit: Kit, low: float, high: float) -> float: return kit.rng.randf_range(low, high)

# ------------------------------------------------------------------ tools

## A forged blade on an ash handle: rolled treads for the foot, a socket with rivets, a cross grip.
static func _spade() -> Array:
	var wood := Kit.new(171)
	var iron := Kit.new(173)
	var handle := PackedVector3Array()
	var radii := PackedFloat32Array()
	for k in 9:
		var t := k / 8.0
		handle.append(Vector3(0.004 * sin(t * 6.0), lerpf(-0.20, 0.52, t), 0.010 * sin(t * 3.1)))
		radii.append(0.0165 - 0.003 * sin(t * PI))
	wood.tube(handle, radii, 12, ASH, 0.04)
	wood.tube(PackedVector3Array([Vector3(-0.062, 0.535, 0), Vector3(-0.03, 0.54, 0), Vector3(0.03, 0.54, 0), Vector3(0.062, 0.535, 0)]), PackedFloat32Array([0.0145, 0.0175, 0.0175, 0.0145]), 12, ASH * 1.06, 0.03)
	# leather where the lower hand holds
	for k in 9: iron.ring(Transform3D(Basis(Vector3.RIGHT, 0.10), Vector3(0, 0.02 + k * 0.0125, 0.003)), 0.0178, 0.0055, LEATHER * (1.0 + 0.10 * (k % 2)), 12)
	iron.lathe(Transform3D(Basis.IDENTITY, Vector3(0, -0.25, 0)), PackedVector2Array([Vector2(0.027, 0.0), Vector2(0.0255, 0.05), Vector2(0.0205, 0.135), Vector2(0.0225, 0.145), Vector2(0.0185, 0.150)]), 12, IRON)
	iron.lathe(Transform3D(Basis.IDENTITY, Vector3(0, 0.515, 0)), PackedVector2Array([Vector2(0.0165, -0.03), Vector2(0.020, -0.02), Vector2(0.021, 0.012), Vector2(0.017, 0.02)]), 12, IRON)
	for side: float in [-1.0, 1.0]:
		iron.rod(Vector3(0, -0.165, side * 0.015), Vector3(0, -0.165, side * 0.026), 0.005, IRON_WORN, 8)
		iron.rod(Vector3(side * 0.024, -0.262, 0), Vector3(side * 0.098, -0.268, 0.004), 0.0078, IRON_WORN, 8)
	_blade(iron)
	return [[wood.mesh(), "wood"], [iron.mesh(), "iron"]]

## The sheet of the spade: hollow from side to side, drawn to a rounded edge that work has polished.
static func _blade(kit: Kit) -> void:
	const ACROSS := 12
	const DOWN := 12
	for face: float in [1.0, -1.0]:
		var ids := []
		for j in DOWN + 1:
			var t := j / float(DOWN)
			for i in ACROSS + 1:
				var u := i / float(ACROSS) * 2.0 - 1.0
				var half := lerpf(0.108, 0.090, smoothstep(0.0, 0.85, t))
				var low := -0.265 - 0.285 * (1.0 - 0.17 * pow(absf(u), 2.6))
				var y := lerpf(-0.265, low, t)
				var hollow := 0.020 * (1.0 - u * u) + 0.018 * t * t - 0.013 * exp(-pow(u / 0.16, 2.0)) * (1.0 - t)
				var normal := Vector3(0.40 * u, -0.06, 1.0).normalized() * face
				# polished along the cutting edge and up both sides
				var worn := clampf(smoothstep(0.55, 0.9, t + 0.06 * sin(u * 9.0)) + smoothstep(0.80, 1.0, absf(u)), 0.0, 1.0)
				ids.append(kit.vert(Vector3(u * half, y, -hollow + face * 0.0016 * (1.0 - 0.8 * t)), normal, Vector2(u * half, y), IRON.lerp(IRON_WORN, worn)))
		for j in DOWN: for i in ACROSS:
			var a: int = ids[j * (ACROSS + 1) + i]
			kit.quad(a, a + 1, a + ACROSS + 2, a + ACROSS + 1)

## A traveller's lantern: iron foot and roof, four bars, horn panes round a small flame, a bail to carry it by.
static func _lantern() -> Array:
	var iron := Kit.new(181)
	var flame := Kit.new(183)
	var panes := Kit.new(185)
	const FOOT := -0.17
	iron.lathe(Transform3D(Basis.IDENTITY, Vector3(0, FOOT, 0)), PackedVector2Array([Vector2(0, 0), Vector2(0.078, 0), Vector2(0.084, 0.008), Vector2(0.080, 0.020), Vector2(0.066, 0.028), Vector2(0.066, 0.036), Vector2(0, 0.036)]), 20, IRON)
	iron.lathe(Transform3D(Basis.IDENTITY, Vector3(0, FOOT, 0)), PackedVector2Array([Vector2(0.058, 0.176), Vector2(0.080, 0.176), Vector2(0.083, 0.184), Vector2(0.060, 0.205), Vector2(0.034, 0.222), Vector2(0.030, 0.240), Vector2(0.036, 0.246), Vector2(0.026, 0.256), Vector2(0.010, 0.264), Vector2(0, 0.265)]), 20, IRON)
	for k in 4:
		var a := k * PI * 0.5 + PI * 0.25
		var out := Vector3(cos(a), 0, sin(a)) * 0.066
		iron.rod(out + Vector3.UP * (FOOT + 0.03), out + Vector3.UP * (FOOT + 0.18), 0.0048, IRON_WORN, 8)
	for level in [0.078, 0.128]: iron.ring(Transform3D(Basis.IDENTITY, Vector3(0, FOOT + level, 0)), 0.067, 0.0026, IRON, 24)
	# the bail
	var bail := PackedVector3Array()
	var thick := PackedFloat32Array()
	for k in 13:
		var a := PI * k / 12.0
		bail.append(Vector3(cos(a) * 0.076, FOOT + 0.19 + sin(a) * 0.145, 0))
		thick.append(0.0036)
	iron.tube(bail, thick, 8, IRON_WORN)
	iron.tube(PackedVector3Array([Vector3(-0.026, FOOT + 0.334, 0), Vector3(0, FOOT + 0.3365, 0), Vector3(0.026, FOOT + 0.334, 0)]), PackedFloat32Array([0.0085, 0.0095, 0.0085]), 10, LEATHER)
	iron.lathe(Transform3D(Basis.IDENTITY, Vector3(0, FOOT + 0.034, 0)), PackedVector2Array([Vector2(0.022, 0), Vector2(0.024, 0.010), Vector2(0.018, 0.020), Vector2(0.005, 0.024), Vector2(0.004, 0.036)]), 12, IRON_WORN)
	flame.lathe(Transform3D(Basis.IDENTITY, Vector3(0, FOOT + 0.066, 0)), PackedVector2Array([Vector2(0, 0), Vector2(0.010, 0.008), Vector2(0.0135, 0.020), Vector2(0.0085, 0.040), Vector2(0.003, 0.056), Vector2(0, 0.064)]), 12, Color.WHITE)
	panes.lathe(Transform3D(Basis.IDENTITY, Vector3(0, FOOT, 0)), PackedVector2Array([Vector2(0.061, 0.036), Vector2(0.061, 0.176)]), 24, Color.WHITE)
	return [[iron.mesh(), "iron"], [flame.mesh(), "flame"], [panes.mesh(), "pane"]]

## Where the light of a lantern stands, from its middle.
const FLAME := Vector3(0, -0.075, 0)

## Something a newer or damaged save knows and this version does not: a closed bundle of cloth.
static func _unknown() -> Array:
	var kit := Kit.new(191)
	kit.lathe(Transform3D.IDENTITY, PackedVector2Array([Vector2(0, -0.09), Vector2(0.05, -0.09), Vector2(0.078, -0.078), Vector2(0.095, -0.05), Vector2(0.10, -0.02), Vector2(0.094, 0.01), Vector2(0.074, 0.035), Vector2(0.042, 0.050),
		Vector2(0.026, 0.057), Vector2(0.030, 0.070), Vector2(0.044, 0.086), Vector2(0.056, 0.10), Vector2(0.040, 0.092), Vector2(0, 0.075)]), 28, Color("8f7d62"))
	kit.ring(Transform3D(Basis.IDENTITY, Vector3(0, 0.057, 0)), 0.028, 0.006, LEATHER, 16)
	return [[kit.mesh(), "cloth"]]
