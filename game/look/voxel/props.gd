extends RefCounted
## PLACEHOLDER LOOK. The lab's props as small voxel meshes: two stones (amber and slate: different tile, different
## chipped silhouette), a wooden bench with a pot on it, and the effects that show heat and a push (embers, steam, dust).
## Presentation only: the physics bodies and their box shapes are the lab's own and are not touched here.
const Tex = preload("res://look/voxel/block_textures.gd")
const Mesher = preload("res://look/voxel/voxel_mesher.gd")
const PlainProps = preload("res://look/plain_props.gd")
const STONE_CELLS := 5

static func _hash(x: int, y: int, z: int, salt: int) -> float:
	var n: int = (x * 73856093) ^ (y * 19349663) ^ (z * 83492791) ^ (salt * 2654435761)
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0xFFFF) / 65535.0

## Adds the prop's mesh to the body and returns the material the lab drives the heat glow through.
static func attach(body: Node3D, id: String, size: Vector3) -> StandardMaterial3D:
	var cells := {}
	var scale := 0.1
	var offset := Vector3.ZERO
	var tile_for := func(_c: Vector3i) -> int: return Tex.STONE
	var tint_for := func(c: Vector3i) -> Color:
		var f: float = 0.92 + _hash(c.x, c.y, c.z, 5) * 0.16
		return Color(f, f, f)
	match id:
		"amber", "slate":
			scale = size.x / STONE_CELLS
			offset = -size / 2.0
			var salt := 1 if id == "amber" else 2
			for x in STONE_CELLS:
				for y in STONE_CELLS:
					for z in STONE_CELLS:
						var edges := int(x == 0 or x == STONE_CELLS - 1) + int(y == 0 or y == STONE_CELLS - 1) + int(z == 0 or z == STONE_CELLS - 1)
						# Corners are chipped off and some edges bitten, differently per stone; slate is taller and flatter-cut.
						if edges == 3 and _hash(x, y, z, salt) < 0.85: continue
						if edges == 2 and _hash(x, y, z, salt + 10) < (0.08 if id == "amber" else 0.04): continue
						cells[Vector3i(x, y, z)] = true
			tile_for = func(_c: Vector3i) -> int: return Tex.AMBER if id == "amber" else Tex.SLATE
		"bench":
			scale = 0.25
			offset = Vector3(-1.0, -0.5, -0.375)
			var planks := {}
			for x in 8:
				for z in 3: planks[Vector3i(x, 3, z)] = Tex.PLANK
			for x in [0, 7]:
				for z in [0, 2]:
					for y in 3: planks[Vector3i(x, y, z)] = Tex.LOG_SIDE
			for x in range(1, 7):
				for z in 3: planks[Vector3i(x, 1, z)] = Tex.PLANK_DARK
			cells = planks
			tile_for = func(c: Vector3i) -> int: return cells[c]
	var surface := Mesher.Surface.new()
	var solid := func(p: Vector3i) -> bool: return cells.has(p)
	for c in cells:
		for dir in [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.UP, Vector3i.DOWN, Vector3i.BACK, Vector3i.FORWARD]:
			if cells.has(c + dir): continue
			Mesher.add_block_face(surface, c, dir, tile_for.call(c), solid, offset, scale, tint_for.call(c), scale)
	if id == "bench": _add_pot(surface, Vector3(0.45, 0.5, -0.2))
	var mesh := ArrayMesh.new()
	var material := Tex.block_material().duplicate() as StandardMaterial3D
	material.emission_texture = Tex.glow()
	material.emission = Color.WHITE
	material.emission_energy_multiplier = 0.0
	material.emission_enabled = false
	surface.commit_into(mesh, material)
	var instance := MeshInstance3D.new()
	instance.name = "voxels"
	instance.mesh = mesh
	body.add_child(instance)
	return material

## A thing without a voxel drawing: its own shapes in the colour of its material, glowing orange when hot.
static func attach_plain(body: Node3D, size: Vector3) -> StandardMaterial3D:
	var glow := GradientTexture1D.new()
	glow.gradient = Gradient.new()
	glow.gradient.colors = PackedColorArray([Color(1.0, 0.42, 0.12), Color(1.0, 0.42, 0.12)])
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.9
	material.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	material.emission_texture = glow
	for part in PlainProps.meshes(body, size):
		var instance := MeshInstance3D.new()
		instance.name = "plain"
		instance.mesh = part[0]
		instance.position = part[1]
		instance.material_override = material
		body.add_child(instance)
	return material

## A pot: a ring of dark slate blocks around a floor of dirt, standing on the bench top.
static func _add_pot(surface: Mesher.Surface, at: Vector3) -> void:
	var cells := {}
	for x in 3:
		for z in 3:
			for y in 2:
				var rim := x != 1 or z != 1
				if rim: cells[Vector3i(x, y, z)] = Tex.SLATE_DARK
				elif y == 0: cells[Vector3i(x, y, z)] = Tex.DIRT
	var solid := func(p: Vector3i) -> bool: return cells.has(p)
	for c in cells:
		for dir in [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.UP, Vector3i.DOWN, Vector3i.BACK, Vector3i.FORWARD]:
			if cells.has(c + dir): continue
			Mesher.add_block_face(surface, c, dir, cells[c], solid, at, 0.12, Color.WHITE, 0.12)

## Rising particles for a stone. kind "ember" is hot, "steam" is warm. Returns the node so the lab can switch it on and off.
static func make_rising(kind: String) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = kind
	p.emitting = false
	p.local_coords = false
	p.amount = 14 if kind == "ember" else 8
	p.lifetime = 1.1 if kind == "ember" else 1.8
	p.direction = Vector3.UP
	p.spread = 18.0
	p.initial_velocity_min = 0.5 if kind == "ember" else 0.25
	p.initial_velocity_max = 1.1 if kind == "ember" else 0.5
	p.gravity = Vector3(0, 0.2, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.3, 0.05, 0.3)
	p.position = Vector3(0, 0.38, 0)
	var cube := BoxMesh.new()
	var edge := 0.045 if kind == "ember" else 0.1
	cube.size = Vector3(edge, edge, edge)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color("#ffa23a") if kind == "ember" else Color(0.92, 0.95, 1.0, 0.5)
	if kind == "steam": m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cube.material = m
	p.mesh = cube
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	return p
