extends "res://look/station/piece.gd"
## The fire, the split rock and the stream's gravel. Everything else that stands or lies around is a thing a spell can act on and
## is drawn by objects.gd: nothing here may look like a target that is none.
const IRON := "35312e"
## Drawn here, but also things a spell can heat (objects.gd).
var split_rock: MeshInstance3D
var pot: MeshInstance3D
var hearth: Array = []

func build() -> void:
	_fire()
	_rocks()

func _fire() -> void:
	var c := ground(Land.FIRE)
	var ring := Kit.new(31)
	for i in 10:
		var a := TAU * i / 10 + ring.rng.randf_range(-0.12, 0.12)
		var s := ring.rng.randf_range(0.17, 0.25)
		ring.rock(Transform3D(Basis(Vector3.UP, a * 3.0).scaled(Vector3(s * 1.1, s * 0.85, s)), c + Vector3(cos(a) * 0.82, 0.05, sin(a) * 0.82)), ring.stone_planes(4), 2, 14.0)
	hearth.append(add(ring.mesh(), paint.mat("rock", {"moss": 0.0, "soot": 0.35}), Transform3D.IDENTITY, false))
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
	hearth.append(add(wood.mesh(), paint.mat("wood")))
	var iron := Kit.new(34)
	iron.rod(c + Vector3(0, 1.98, 0), c + Vector3(0, 1.36, 0), 0.010, Color(IRON), 5)
	iron.lathe(Transform3D(Basis.IDENTITY, c + Vector3(0, 0.88, 0)), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.15, 0.02), Vector2(0.235, 0.12), Vector2(0.24, 0.24), Vector2(0.20, 0.34), Vector2(0.23, 0.37), Vector2(0.20, 0.37), Vector2(0.18, 0.32), Vector2(0.0, 0.30)]), 20, Color("33302e"))
	iron.ring(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), c + Vector3(0, 1.22, 0)), 0.20, 0.010, Color(IRON), 20)
	pot = add(iron.mesh(), metal(0.55, 0.5), Transform3D.IDENTITY, false)
	prop_count += 2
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
	prop_count += 1
	_pebbles(rock)

## Gravel along the stream, sharing three shapes: too small to be aimed at one by one.
func _pebbles(rock: ShaderMaterial) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20
	var shapes := []
	for i in 3:
		var kit := Kit.new(90 + i)
		kit.rock(Transform3D(Basis.from_scale(Vector3(1.0, 0.55, 0.8)), Vector3.ZERO), kit.stone_planes(5), 1, 12.0)
		shapes.append([kit.mesh(), []])
	for i in 420:
		var z := rng.randf_range(-34.0, 20.0)
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		if land.noise(z * 3.0, side * 40.0) < -0.12: continue
		var x := Land.stream_x(z) + side * absf(rng.randfn(1.35, 0.42))
		if Land.away(x, z) < 0.4: continue
		var s := 0.035 + 0.055 * pow(rng.randf(), 2.0)
		shapes[i % 3][1].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), ground(Vector2(x, z), s * 0.15)))
	for shape in shapes: Paint.add_many(root, shape[0], rock, shape[1], false)
