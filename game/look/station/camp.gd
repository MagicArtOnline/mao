extends "res://look/station/piece.gd"
## The lived-in parts between the landmarks: the fire, the split rock, the instrument corner, the bridge and the yard's stones.
## Small props stand in five clusters (fire, hut wall, instruments, stream, yard edge) with empty ground between them.
const DARK := "54402f"
const TIMBER := "8a6a4e"
const IRON := "35312e"
const BRONZE := "9c7a48"
## Drawn here, but also things a spell can heat (objects.gd).
var split_rock: MeshInstance3D
var pot: MeshInstance3D

## Timber and iron of all clusters: one draw call each.
var _wood := Kit.new()
var _iron := Kit.new()

func build() -> void:
	_fire()
	_hut_wall()
	_instruments()
	_stream_side()
	_yard()
	add(_wood.mesh(), paint.mat("wood"))
	add(_iron.mesh(), metal(0.55, 0.5), Transform3D.IDENTITY, false)
	_rocks()

func _log(kit: Kit, at: Vector3, along: Vector3, r: float, color: Color) -> void:
	kit.tube(PackedVector3Array([at - along, at, at + along]), PackedFloat32Array([r, r * 1.05, r * 0.97]), 12, color, 0.09)

func _crate(kit: Kit, at: Transform3D) -> void:
	for k in 4: kit.box(at * Transform3D(Basis.IDENTITY, Vector3(0, -0.2 + k * 0.16, 0)), Vector3(0.66, 0.145, 0.52), 0.014, Color(TIMBER), 0.006)
	for sx in [-1, 1]:
		for sz in [-1, 1]: kit.box(at * Transform3D(Basis.IDENTITY, Vector3(sx * 0.32, 0.05, sz * 0.25)), Vector3(0.09, 0.70, 0.09), 0.014, Color(DARK))
	prop_count += 1

func _barrel(kit: Kit, iron: Kit, at: Transform3D) -> void:
	kit.lathe(at, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.24, 0.0), Vector2(0.31, 0.25), Vector2(0.33, 0.45), Vector2(0.31, 0.65), Vector2(0.25, 0.88), Vector2(0.22, 0.88), Vector2(0.21, 0.80), Vector2(0, 0.80)]), 18, Color("75573f"))
	for y in [0.16, 0.72]: iron.ring(at * Transform3D(Basis.IDENTITY, Vector3(0, y, 0)), 0.315, 0.02, Color("4b4640"), 24)
	prop_count += 1

func _bucket(kit: Kit, iron: Kit, at: Transform3D) -> void:
	kit.lathe(at, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.12, 0.0), Vector2(0.165, 0.28), Vector2(0.145, 0.28), Vector2(0.13, 0.20), Vector2(0, 0.20)]), 14, Color("75573f"))
	iron.ring(at * Transform3D(Basis.IDENTITY, Vector3(0, 0.07, 0)), 0.135, 0.010, Color("4b4640"), 18)
	iron.ring(at * Transform3D(Basis(Vector3.RIGHT, PI * 0.42), Vector3(0, 0.27, 0.05)), 0.155, 0.007, Color("4b4640"), 18)
	prop_count += 1

func _fire() -> void:
	var c := ground(Land.FIRE)
	var ring := Kit.new(31)
	for i in 10:
		var a := TAU * i / 10 + ring.rng.randf_range(-0.12, 0.12)
		var s := ring.rng.randf_range(0.17, 0.25)
		ring.rock(Transform3D(Basis(Vector3.UP, a * 3.0).scaled(Vector3(s * 1.1, s * 0.85, s)), c + Vector3(cos(a) * 0.82, 0.05, sin(a) * 0.82)), ring.stone_planes(4), 2, 14.0)
	add(ring.mesh(), paint.mat("rock", {"moss": 0.0, "soot": 0.35}), Transform3D.IDENTITY, false)
	# fresh wood outside, burning in the middle, charred where they meet
	var logs := Kit.new(32)
	for i in 6:
		var out := Vector3(cos(i * TAU / 6 + 0.2), 0, sin(i * TAU / 6 + 0.2))
		var foot := out * logs.rng.randf_range(0.50, 0.62) + Vector3.UP * 0.05
		var tip := -out.rotated(Vector3.UP, 0.3) * 0.10 + Vector3.UP * logs.rng.randf_range(0.34, 0.46)
		logs.tube(PackedVector3Array([foot, (foot + tip) * 0.5 + Vector3.UP * 0.02, tip]), PackedFloat32Array([0.085, 0.078, 0.062]), 9, Color("3a2c22"), 0.14)
	add(logs.mesh(), paint.mat("wood", {"ember": 3.0}), Transform3D(Basis.IDENTITY, c))
	var wood := Kit.new(33)
	for k in 3:
		var a := TAU * k / 3 + 0.35
		wood.rod(c + Vector3(cos(a) * 1.02, -0.05, sin(a) * 1.02), c + Vector3(-cos(a) * 0.10, 2.02, -sin(a) * 0.10), 0.034, Color("6b5140"), 7)
	for seat in [[Vector2(-0.4, -1.95), 0.15, 0.2], [Vector2(1.85, 0.55), 1.35, 0.19]]:
		_log(wood, ground(Land.FIRE + seat[0], 0.17), Vector3(cos(seat[1]), 0, sin(seat[1])) * 0.72, seat[2], Color("5d4736"))
	_wood.join(wood)
	var iron := Kit.new(34)
	iron.rod(c + Vector3(0, 1.98, 0), c + Vector3(0, 1.36, 0), 0.010, Color(IRON), 5)
	iron.lathe(Transform3D(Basis.IDENTITY, c + Vector3(0, 0.88, 0)), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.15, 0.02), Vector2(0.235, 0.12), Vector2(0.24, 0.24), Vector2(0.20, 0.34), Vector2(0.23, 0.37), Vector2(0.20, 0.37), Vector2(0.18, 0.32), Vector2(0.0, 0.30)]), 20, Color("33302e"))
	iron.ring(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), c + Vector3(0, 1.22, 0)), 0.20, 0.010, Color(IRON), 20)
	pot = add(iron.mesh(), metal(0.55, 0.5), Transform3D.IDENTITY, false)
	prop_count += 4
	var quad := QuadMesh.new()
	quad.size = Vector2(1.15, 1.35)
	quad.center_offset = Vector3(0, 0.67, 0)
	var flame := add(quad, paint.mat("flame"), Transform3D(Basis.IDENTITY, c + Vector3(0, 0.08, 0)), false)
	flame.custom_aabb = AABB(Vector3(-1, 0, -1), Vector3(2, 2, 2))
	light(c + Vector3(0, 0.78, 0), Color(1.0, 0.58, 0.30), 13.0, 5.5, 2.2, 1.0, true).omni_attenuation = 1.25
	var sparks := paint.particles("spark", {"amount": 40, "life": 2.6, "radius": 0.16, "speed": 1.3, "size": Vector2(0.015, 0.035), "wind": 0.5, "tint": Color(1.0, 0.30, 0.05), "params": {"energy": 7.0}})
	sparks.position = c + Vector3(0, 0.4, 0)
	root.add_child(sparks)
	puffs(c + Vector3(0, 1.25, 0), {"amount": 34, "life": 6.5, "radius": 0.12, "speed": 0.85, "size": Vector2(0.5, 0.9), "grow": 3.2, "params": {"density": 0.17}})

func _hut_wall() -> void:
	var hut := Transform3D(Basis(Vector3.UP, Land.HUT_YAW), ground(Land.HUT, 0.12))
	var wood := Kit.new(36)
	var iron := Kit.new(37)
	for i in 14:
		var row := 0 if i < 6 else (1 if i < 11 else 2)
		var column: int = i - [0, 6, 11][row]
		var p := hut * Vector3(-2.80, 0.12 + row * 0.19, 0.05 + (column + row * 0.5) * 0.23)
		wood.tube(PackedVector3Array([p - hut.basis.x * 0.34, p + hut.basis.x * wood.rng.randf_range(0.28, 0.36)]), PackedFloat32Array([0.105, 0.10]), 8, Color("7b5f48") * wood.rng.randf_range(0.8, 1.15), 0.1)
	_crate(wood, hut * Transform3D(Basis(Vector3.UP, 0.35), Vector3(1.25, 0.20, 2.45)))
	_barrel(wood, iron, hut * Transform3D(Basis.IDENTITY, Vector3(2.05, -0.08, 2.15)))
	_bucket(wood, iron, hut * Transform3D(Basis(Vector3.UP, 0.8), Vector3(0.45, -0.08, 2.75)))
	_wood.join(wood)
	_iron.join(iron)
	prop_count += 1

## A shuttered shelter for thermometers, a rain gauge, two marked poles and the box they came in.
func _instruments() -> void:
	var wood := Kit.new(41)
	var bronze := Kit.new(42)
	var at := ground(Vector2(9.6, -3.4))
	var dark := Color(DARK)
	var pale := Color("a89a84")
	wood.beam(at + Vector3(0, -0.2, 0), at + Vector3(0, 1.25, 0), 0.15, 0.15, dark)
	for i in 7:
		for q in 4:
			var a := q * PI * 0.5 + 0.3
			wood.box(Transform3D(Basis(Vector3.UP, -a) * Basis(Vector3.BACK, 0.5), at + Vector3(cos(a) * 0.30, 1.38 + i * 0.09, sin(a) * 0.30)), Vector3(0.02, 0.10, 0.58), 0.006, pale)
	wood.box(Transform3D(Basis(Vector3.UP, -0.3), at + Vector3(0, 1.28, 0)), Vector3(0.72, 0.06, 0.72), 0.015, dark)
	wood.box(Transform3D(Basis(Vector3.UP, -0.3) * Basis(Vector3.BACK, 0.12), at + Vector3(0, 2.08, 0)), Vector3(0.90, 0.07, 0.86), 0.02, dark)
	var gauge := ground(Vector2(10.5, -2.5))
	wood.beam(gauge + Vector3(0, -0.2, 0), gauge + Vector3(0, 0.72, 0), 0.09, 0.09, dark)
	bronze.lathe(Transform3D(Basis.IDENTITY, gauge + Vector3(0, 0.72, 0)), PackedVector2Array([Vector2(0, 0), Vector2(0.075, 0.0), Vector2(0.075, 0.30), Vector2(0.14, 0.42), Vector2(0.13, 0.42), Vector2(0.06, 0.30), Vector2(0, 0.28)]), 16, Color(BRONZE))
	for pole in [Vector2(8.9, -1.7), Vector2(9.2, 0.6)]:
		var foot := ground(pole)
		for k in 6: wood.beam(foot + Vector3(0.01 * k, -0.1 + k * 0.27, 0), foot + Vector3(0.01 * (k + 1), 0.17 + k * 0.27, 0), 0.05, 0.05, pale if k % 2 else Color("7a4f3e"), 0.008, 0.0)
	_crate(wood, Transform3D(Basis(Vector3.UP, 0.5), ground(Vector2(10.6, -4.1), 0.28)))
	_wood.join(wood)
	add(bronze.mesh(), metal())
	prop_count += 4

func _stream_side() -> void:
	var wood := Kit.new(35)
	var iron := Kit.new(38)
	var z := 1.6
	var x := Land.stream_x(z)
	for side in [-0.42, 0.42]: wood.beam(Vector3(x - 2.5, 0.0, z + side), Vector3(x + 2.5, 0.06, z + side), 0.2, 0.17, Color(DARK), 0.03, 0.02)
	for i in 15: wood.box(Transform3D(Basis(Vector3.UP, wood.rng.randf_range(-0.05, 0.05)), Vector3(x - 2.3 + i * 0.33, 0.14 + wood.rng.randf_range(-0.01, 0.015), z + wood.rng.randf_range(-0.04, 0.04))), Vector3(0.29, 0.07, 1.35), 0.016, Color("866a50"), 0.01)
	_bucket(wood, iron, Transform3D(Basis(Vector3.UP, 0.3), ground(Vector2(-10.3, 0.2))))
	# a depth gauge standing in the water
	var foot := Vector3(Land.stream_x(-3.0) + 0.9, -1.0, -3.0)
	for k in 7: wood.beam(foot + Vector3.UP * k * 0.26, foot + Vector3.UP * (k + 1) * 0.26, 0.07, 0.05, Color("a89a84") if k % 2 else Color("6a4a3c"), 0.008, 0.0)
	_wood.join(wood)
	_iron.join(iron)
	prop_count += 3

## Around the flat yard: a low rail, a coil of measuring cord, stacked crates. All outside the play space.
func _yard() -> void:
	var wood := Kit.new(43)
	for side in [[Vector2(-8.7, 5.6), Vector2(-8.6, 2.9)], [Vector2(-8.6, 2.9), Vector2(-8.8, 0.3)], [Vector2(3.4, 6.9), Vector2(6.4, 6.8)], [Vector2(6.4, 6.8), Vector2(8.8, 6.6)]]:
		var a := ground(side[0])
		var b := ground(side[1])
		for post in [a, b]: wood.beam(post + Vector3(0, -0.2, 0), post + Vector3(0.03, 0.92, 0.02), 0.13, 0.13, Color(DARK), 0.025, 0.015)
		wood.beam(a + Vector3(0, 0.74, 0), b + Vector3(0, 0.70, 0), 0.07, 0.12, Color("75604c"), 0.02, 0.015)
	_crate(wood, Transform3D(Basis(Vector3.UP, 0.2), ground(Vector2(9.4, 5.3), 0.28)))
	_crate(wood, Transform3D(Basis(Vector3.UP, -0.3), ground(Vector2(9.5, 4.5), 0.28)))
	for k in 4: wood.ring(Transform3D(Basis(Vector3.UP, k * 0.9), ground(Vector2(9.45, 5.25), 0.60 + k * 0.045)), 0.20 - k * 0.012, 0.026, Color("9a8a6c"), 22)
	_wood.join(wood)
	prop_count += 5

func _rocks() -> void:
	var rock := paint.mat("rock")
	# one block split by frost, the halves leaning apart
	var split := Kit.new(4)
	var shell := [
		[Vector3(-0.92, 0.30, 0.12).normalized(), 1.55], [Vector3(0.88, 0.34, 0.22).normalized(), 1.50],
		[Vector3(-0.15, 0.25, 0.95).normalized(), 1.10], [Vector3(0.2, 0.2, -0.95).normalized(), 1.15],
		[Vector3(-0.35, 0.93, 0.1).normalized(), 1.95], [Vector3(0.42, 0.86, -0.28).normalized(), 2.05],
		[Vector3(-0.6, 0.25, 0.75).normalized(), 1.40], [Vector3(0.65, 0.1, 0.75).normalized(), 1.42], [Vector3.DOWN, 1.4],
	]
	var turn := Basis(Vector3.UP, 0.7)
	var left := shell.duplicate()
	left.append([Vector3(0.97, 0.10, -0.2).normalized(), 0.10])
	var right := shell.duplicate()
	right.append([Vector3(-0.97, -0.10, 0.2).normalized(), 0.10])
	var at := ground(Land.ROCK, 0.85)
	split.rock(Transform3D(turn * Basis(Vector3.BACK, 0.14), at + turn * Vector3(-0.24, 0, 0)), left, 4, 46.0)
	split.rock(Transform3D(turn * Basis(Vector3.BACK, -0.13) * Basis(Vector3.UP, 0.12), at + turn * Vector3(0.30, -0.12, 0.1)), right, 4, 46.0)
	split_rock = add(split.mesh(), rock)
	var spots := [
		[Land.ROCK + Vector2(-2.0, 0.9), 0.62], [Land.ROCK + Vector2(2.0, 1.5), 0.42], [Land.ROCK + Vector2(1.3, 2.3), 0.26], [Land.ROCK + Vector2(-0.9, 2.3), 0.34],
		[Land.HUT + Vector2(3.6, 1.6), 0.7], [Land.HUT + Vector2(4.3, 0.6), 0.4], [Land.MAST + Vector2(1.7, 0.6), 0.45], [Land.MAST + Vector2(-1.6, -0.3), 0.55],
		[Vector2(-9.9, 4.6), 0.5], [Vector2(-10.6, 5.4), 0.32], [Vector2(-17.5, -4.0), 1.0], [Vector2(-18.8, -5.2), 0.7], [Vector2(17.0, -2.5), 0.9],
		[Vector2(-3.0, -21.5), 0.9], [Vector2(-4.4, -22.3), 0.55], [Vector2(12.4, 1.2), 0.6], [Vector2(13.1, 0.4), 0.35], [Vector2(-19.0, -20.0), 1.7],
	]
	# one mesh for each quarter of the land
	var quarters := {}
	for i in spots.size():
		var s: float = spots[i][1]
		var quarter := Vector2i(signi(int(spots[i][0].x)), signi(int(spots[i][0].y + 8.0)))
		if not quarters.has(quarter): quarters[quarter] = Kit.new(40)
		var kit: Kit = quarters[quarter]
		kit.rng.seed = 40 + i
		kit.rock(Transform3D(Basis(Vector3.UP, i * 1.9).scaled(Vector3(s * 1.15, s * 0.9, s)), ground(spots[i][0], s * 0.22)), kit.stone_planes(5), 4 if s > 0.95 else 3, 30.0)
	for quarter in quarters: add(quarters[quarter].mesh(), rock)
	_pebbles(rock)

## Stream pebbles and the flat stones trodden into the yard, sharing three shapes.
func _pebbles(rock: ShaderMaterial) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20
	var shapes := []
	for i in 3:
		var kit := Kit.new(90 + i)
		kit.rock(Transform3D(Basis.from_scale(Vector3(1.0, 0.55, 0.8)), Vector3.ZERO), kit.stone_planes(5), 2 if i == 0 else 1, 12.0)
		shapes.append([kit.mesh(), []])
	# the yard's flagstones: level tops, ragged outlines
	for i in 3:
		var kit := Kit.new(95 + i)
		var planes := [[Vector3.UP, 1.0], [Vector3.DOWN, 1.0]]
		for k in 7: planes.append([Vector3.RIGHT.rotated(Vector3.UP, (k + kit.rng.randf_range(-0.3, 0.3)) * TAU / 7), kit.rng.randf_range(0.72, 1.0)])
		kit.rock(Transform3D.IDENTITY, planes, 3, 40.0, 0.03)
		shapes.append([kit.mesh(), []])
	for i in 420:
		var z := rng.randf_range(-34.0, 20.0)
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		if land.noise(z * 3.0, side * 40.0) < -0.12: continue
		var x := Land.stream_x(z) + side * absf(rng.randfn(1.35, 0.42))
		if Land.away(x, z) < 0.4: continue
		var s := 0.05 + 0.20 * pow(rng.randf(), 3.0)
		shapes[0 if s > 0.13 else 1 + i % 2][1].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), ground(Vector2(x, z), s * 0.15)))
	# flat stones: their tops stand a finger's breadth over the floor, so nothing in play sinks or floats
	for i in 34:
		var p := Vector2(rng.randf_range(-7.2, 7.2), rng.randf_range(-1.6, 5.4))
		if absf(p.x - 0.35 * p.y) > 3.2 and rng.randf() < 0.75: continue
		var s := rng.randf_range(0.14, 0.32)
		shapes[3 + i % 3][1].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(s, 0.05, s * 0.85)), Vector3(p.x, 0.014 - 0.05, p.y)))
	var flag := paint.mat("rock", {"moss": 0.25, "base": Color(0.375, 0.355, 0.325)})
	for i in shapes.size(): Paint.add_many(root, shapes[i][0], rock if i < 3 else flag, shapes[i][1], i == 0)
