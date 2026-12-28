extends RefCounted
## The things on the yard the player works with: the amber stone, the slate stone and the work bench, and how the stones show heat (the bench: objects.gd).
const Kit = preload("res://look/station/mesh_kit.gd")
const Daylight = preload("res://look/station/daylight.gd")
const Paint = preload("res://look/station/paint.gd")
## What a band looks like. Only these three words decide the picture; the number behind them never reaches it.
const GLOW := {"cool": 0.0, "warm": 0.42, "hot": 1.0}
## Seconds to pass from one band's look to the next.
const FADE := 0.9
## Energy of the light a hot thing throws: in full quality, and in Compatibility, which adds light up brighter.
const HOT_LIGHT := 0.5
const HOT_LIGHT_COMPAT := 0.45

## One object's heat as it is drawn: material, light, steam and sparks, moving towards the current band.
class Heat extends RefCounted:
	var material: ShaderMaterial
	var light: OmniLight3D
	var steam: GPUParticles3D
	var sparks: GPUParticles3D
	var band := "cool"
	var level := 0.0
	## How much of its heat it throws as light: a scorched sack hardly any.
	var shine := 1.0

	func show_band(body: Node3D, now: String) -> void:
		var target: float = GLOW.get(now, 0.0)
		if now != band:
			if target > GLOW[band]: _touch(body)
			band = now
			steam.emitting = band != "cool"
			steam.amount_ratio = 1.0 if band == "hot" else 0.45
			sparks.emitting = band == "hot"
		if level == target: return
		level = move_toward(level, target, body.get_physics_process_delta_time() / FADE)
		material.set_shader_parameter("heat", level)
		light.light_energy = (HOT_LIGHT if Daylight.full_quality() else HOT_LIGHT_COMPAT) * shine * smoothstep(0.5, 1.0, level)
		light.visible = light.light_energy > 0.0

	## Heat in this lab comes from the caster's touch, so it enters on the side that faces the viewer.
	func _touch(body: Node3D) -> void:
		if not body.is_inside_tree(): return
		var camera := body.get_viewport().get_camera_3d()
		if camera == null: return
		var side := body.global_transform.affine_inverse() * camera.global_position
		if side.length() < 0.01: return
		side = side.normalized() * 0.36
		material.set_shader_parameter("touch", side)
		light.position = side * 1.5

static func build(paint: Paint, body: Node3D, id: String, size: Vector3) -> Heat:
	var heat := Heat.new()
	match id:
		"amber": heat.material = _amber(paint, body, size)
		_: heat.material = _slate(paint, body, size)
	add_sources(heat, paint, body, size)
	return heat

## The light, steam and sparks a warm thing gives off, dark and still until it is.
static func add_sources(heat: Heat, paint: Paint, body: Node3D, size: Vector3) -> void:
	var light := OmniLight3D.new()
	light.name = "heat_light"
	light.light_color = Color(1.0, 0.42, 0.16)
	light.omni_range = clampf(size.length() * 1.3, 0.9, 1.6)
	light.omni_attenuation = 1.9
	light.position = Vector3(0, size.y * 0.3, size.z * 0.75)
	light.visible = false
	body.add_child(light)
	heat.light = light
	heat.steam = paint.particles("smoke", {"amount": 12, "life": 2.4, "radius": size.y * 0.32, "speed": 0.32, "size": Vector2(0.10, 0.18), "grow": 2.6, "wind": 0.22, "params": {"density": 0.13, "base": Color(0.80, 0.82, 0.85)}})
	heat.steam.name = "steam"
	heat.sparks = paint.particles("spark", {"amount": 10, "life": 1.5, "radius": size.y * 0.35, "speed": 0.45, "size": Vector2(0.010, 0.022), "wind": 0.4, "tint": Color(1.0, 0.30, 0.05), "params": {"energy": 5.0}})
	heat.sparks.name = "ember"
	for source: GPUParticles3D in [heat.steam, heat.sparks]:
		source.emitting = false
		source.position.y = size.y * 0.25
		body.add_child(source)

## Cut planes of a block that fills the collision box, with corners knocked off.
static func _block(half: Vector3, knocks: Array) -> Array:
	var planes := [[Vector3.RIGHT, half.x], [Vector3.LEFT, half.x], [Vector3.UP, half.y], [Vector3.DOWN, half.y], [Vector3.BACK, half.z], [Vector3.FORWARD, half.z]]
	for knock in knocks: planes.append([(knock[0] as Vector3).normalized(), knock[1]])
	return planes

## A squat, heavy boulder of banded ochre: a few big leaning planes, softened edges.
static func _amber(paint: Paint, body: Node3D, size: Vector3) -> ShaderMaterial:
	var kit := Kit.new(301)
	var half := size * 0.5
	# a boulder that fills its box without repeating it: every face leans, the top slopes, the corners are long gone
	var planes := [[Vector3.DOWN, half.y]]
	for face in [[Vector3(0.22, 1, 0.12), 0.335], [Vector3(1, 0.20, 0.24), 0.345], [Vector3(-1, 0.30, -0.16), 0.345], [Vector3(0.18, 0.26, 1), 0.345], [Vector3(-0.28, 0.14, -1), 0.345],
			[Vector3(1, 0.9, 0.7), 0.375], [Vector3(-0.8, 1.1, 0.8), 0.37], [Vector3(-0.6, 0.9, -1), 0.375], [Vector3(0.9, 0.7, -0.9), 0.385], [Vector3(1, -0.2, 1), 0.40], [Vector3(-1, -0.1, 0.9), 0.395], [Vector3(-1, -0.2, -0.9), 0.41], [Vector3(0.9, -0.1, -1), 0.39]]:
		planes.append([(face[0] as Vector3).normalized(), face[1] * size.x / 0.7])
	kit.rock(Transform3D.IDENTITY, planes, 4, 20.0, 0.05)
	var material := paint.mat("stone", {"base": Color(0.455, 0.35, 0.245), "vein": Color(0.585, 0.47, 0.335)})
	Paint.add(body, kit.mesh(), material).name = "stone"
	return material

## One leaning block of blue-grey slate: its beds rise steeply to one side, all cut by the same worn faces, and on the high side
## two of them have broken away in steps.
static func _slate(paint: Paint, body: Node3D, size: Vector3) -> ShaderMaterial:
	var kit := Kit.new(302)
	var half := size * 0.5
	var bed := Vector3(-0.42, 0.88, 0.22).normalized()
	var along := bed.cross(Vector3.BACK).normalized()
	var frame := Basis(along, bed, along.cross(bed))
	var outline := [[Vector3.DOWN, half.y], [Vector3(0.10, 1, 0.05), half.y * 0.97], [Vector3(1, 0.22, 0.12), half.x * 0.99], [Vector3(-1, -0.12, 0.20), half.x * 0.99], [Vector3(0.14, 0.24, 1), half.z * 0.99], [Vector3(-0.10, -0.08, -1), half.z * 0.99],
		[Vector3(1, 0.1, 1), half.x * 1.22], [Vector3(-1, 0.2, 0.9), half.x * 1.26], [Vector3(-0.8, 0, -1), half.x * 1.20], [Vector3(1, 0.5, -0.9), half.x * 1.16], [Vector3(0.9, 1, 0.2), half.x * 1.05]]
	# [thickness, how far its rim stands back, where it has broken off along the bed (or none)], as shares of the box
	var beds := [[0.36, 0.0, INF], [0.07, 0.045, INF], [0.27, 0.0, INF], [0.06, 0.04, INF], [0.17, 0.012, 0.13], [0.30, 0.03, -0.12]]
	var low := -0.62 * size.y
	for layer in beds:
		var high: float = low + layer[0] * size.y
		var planes := [[bed, high + 0.012], [-bed, 0.022 - low]]
		for face in outline: planes.append([(face[0] as Vector3).normalized(), face[1] - (layer[1] * size.x if face[0] != Vector3.DOWN else 0.0)])
		if layer[2] != INF: planes.append([(along + Vector3(0, 0, 0.25)).normalized(), layer[2] * size.x])
		_slab(kit, frame, planes, half)
		low = high
	var material := paint.mat("stone", {"base": Color(0.285, 0.31, 0.35), "vein": Color(0.375, 0.40, 0.44), "layered": 1.0, "bed": bed})
	Paint.add(body, kit.mesh(), material).name = "stone"
	return material

## The thin piece those planes leave inside the box, if any. It is cut round and pressed flat, so its rim keeps even detail.
static func _slab(kit: Kit, frame: Basis, planes: Array, half: Vector3) -> void:
	var inside := []
	for x in 29: for y in 29: for z in 15:
		var p := Vector3(x / 14.0 - 1.0, y / 14.0 - 1.0, z / 7.0 - 1.0) * half
		if planes.all(func(plane: Array) -> bool: return p.dot(plane[0]) <= plane[1]): inside.append(p)
	if inside.size() < 12: return
	var middle := Vector3.ZERO
	for p in inside: middle += p / inside.size()
	var reach := Vector3.ONE * 0.02
	for p in inside: reach = reach.max((frame.transposed() * (p - middle)).abs())
	var press := frame * Basis.from_scale(reach)
	var local := []
	for plane in planes:
		var normal: Vector3 = press.transposed() * (plane[0] as Vector3)
		local.append([normal.normalized(), maxf(plane[1] - middle.dot(plane[0]), 0.004) / normal.length()])
	kit.rock(Transform3D(press, middle), local, 4, 60.0, 0.03)

## A thick-topped work bench on trestles with what is used on it: a balance, a clay cup of chalk, a slate, rolled notes.
static func bench(paint: Paint, body: Node3D, size: Vector3) -> MeshInstance3D:
	var wood := Kit.new(303)
	var top := size.y * 0.5
	var timber := Color("8a6a4e")
	var dark := Color("54402f")
	for i in 4: wood.box(Transform3D(Basis.IDENTITY, Vector3(0, top - 0.055, (i - 1.5) * size.z * 0.248)), Vector3(size.x, 0.11, size.z * 0.24), 0.02, timber, 0.006)
	for x: float in [-0.72, 0.72]:
		wood.beam(Vector3(x, top - 0.16, -size.z * 0.44), Vector3(x, top - 0.16, size.z * 0.44), 0.13, 0.10, dark, 0.02)
		for z: float in [-1.0, 1.0]: wood.beam(Vector3(x * 1.06, -size.y * 0.5, z * size.z * 0.42), Vector3(x * 0.98, top - 0.2, z * size.z * 0.30), 0.12, 0.12, dark, 0.02)
		wood.beam(Vector3(x * 1.02, -0.18, -size.z * 0.36), Vector3(x * 1.02, -0.18, size.z * 0.36), 0.09, 0.07, dark, 0.015)
	wood.beam(Vector3(-0.76, -0.18, 0), Vector3(0.76, -0.18, 0), 0.08, 0.10, dark, 0.015)
	wood.box(Transform3D(Basis(Vector3.UP, 0.25), Vector3(-0.10, top + 0.012, 0.16)), Vector3(0.36, 0.022, 0.26), 0.006, Color("454a50"))
	for i in 3: wood.rod(Vector3(-0.62, top + 0.035 + (0.05 if i == 2 else 0.0), -0.16 + i * 0.075 - (0.112 if i == 2 else 0.0)), Vector3(-0.28, top + 0.035 + (0.05 if i == 2 else 0.0), -0.20 + i * 0.075 - (0.112 if i == 2 else 0.0)), 0.034, Color("b8a98a"), 9)
	wood.lathe(Transform3D(Basis.IDENTITY, Vector3(0.20, top, -0.22)), PackedVector2Array([Vector2(0, 0), Vector2(0.055, 0), Vector2(0.07, 0.11), Vector2(0.058, 0.11), Vector2(0.048, 0.03), Vector2(0, 0.03)]), 14, Color("8c6552"))
	for k in 3: wood.rod(Vector3(0.20 + 0.02 * (k - 1), top + 0.03, -0.22), Vector3(0.20 + 0.055 * (k - 1), top + 0.17, -0.22 + 0.02 * k), 0.010, Color("c4bba8"), 6)
	var boards := Paint.add(body, wood.mesh(), paint.mat("wood"))
	boards.name = "bench"
	# a two-pan balance: the station measures things
	var brass := Kit.new(304)
	var tint := Color("9c7a48")
	var foot := Vector3(0.62, top, 0.02)
	brass.lathe(Transform3D(Basis.IDENTITY, foot), PackedVector2Array([Vector2(0, 0), Vector2(0.10, 0.0), Vector2(0.09, 0.02), Vector2(0.018, 0.035), Vector2(0.013, 0.34), Vector2(0.024, 0.36), Vector2(0, 0.39)]), 16, tint)
	brass.rod(foot + Vector3(-0.05, 0.355, -0.21), foot + Vector3(0.05, 0.325, 0.21), 0.008, tint)
	for side in [[Vector3(-0.05, 0.355, -0.21), 0.24], [Vector3(0.05, 0.325, 0.21), 0.24]]:
		var hook: Vector3 = foot + side[0]
		var pan := hook - Vector3(0, side[1], 0)
		for k in 3: brass.rod(hook, pan + Vector3(cos(k * TAU / 3) * 0.075, 0.015, sin(k * TAU / 3) * 0.075), 0.0025, tint, 4)
		brass.lathe(Transform3D(Basis.IDENTITY, pan), PackedVector2Array([Vector2(0, 0), Vector2(0.05, 0.003), Vector2(0.085, 0.018), Vector2(0.08, 0.018), Vector2(0, 0.006)]), 16, tint)
	Paint.add(body, brass.mesh(), paint.mat("wood", {"grain": 0.0, "rough": 0.38, "metal": 0.8}), Transform3D.IDENTITY, false).name = "balance"
	return boards
