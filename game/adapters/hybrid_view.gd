extends Node3D
## "Third option" view: our own base (heightfield compiled to box prisms: collision and a plain mesh) plus the
## Voxel Tools plugin, created lazily, only for the 16x8x8 REGIONS (one plugin block each) that hold an edit.
## A fresh site has no plugin object at all. Needs the GDExtension; loaded by terrain_port.gd only when it exists.
## Truth is the port's delta list; the plugin and the boxes are caches. Region r = site z in [8r, 8r+8).
## Derived from labs/terrain-voxeltools/game/hybrid_terrain.gd (the lab keeps its own copy: nothing outside
## labs/ may depend on labs/).
const Terrain = preload("res://adapters/terrain_port.gd")
const Generator = preload("res://adapters/ridge_generator.gd")
const Z_OFF := 8
const REGIONS := 2
enum S { BASE, AWAIT_MESH, APPLIED, LIVE }
var port
## The active look, set by the world: it may give the cells a material.
var look
var terrain: VoxelTerrain
var viewer: VoxelViewer
var tool: VoxelTool
var bodies: Array[StaticBody3D] = []
var base_meshes: Array[Node3D] = []
var state: Array[int] = [S.BASE, S.BASE]
var probe_frames: Array[int] = [0, 0]
var activations := 0

func _ready() -> void:
	_build_base()
	# Edits that were loaded before this node entered the tree.
	apply(port.edit_cells())

static func region_of(c: Vector3i) -> int:
	return clampi(c.z / 8, 0, REGIONS - 1)

static func region_aabb(r: int) -> AABB:
	return AABB(Vector3(0, 0, Z_OFF + r * 8), Vector3(16, 8, 8))

func _build_base() -> void:
	var material: Material = look.cell_material() if look != null else null
	if material == null:
		material = StandardMaterial3D.new()
		material.albedo_color = Color("#728c5e")
	for r in REGIONS:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.set_meta("terrain", true)
		add_child(body)
		var visual := Node3D.new()
		add_child(visual)
		for z in range(r * 8, r * 8 + 8):
			var x := 0
			while x < 16:
				var h := Generator.initial_height(x, z)
				var x1 := x
				while x1 + 1 < 16 and Generator.initial_height(x1 + 1, z) == h: x1 += 1
				var w := x1 - x + 1
				var shape := CollisionShape3D.new()
				var box := BoxShape3D.new()
				box.size = Vector3(w, h, 1)
				shape.shape = box
				shape.position = Vector3(x + w / 2.0, h / 2.0, z + 0.5)
				body.add_child(shape)
				var mesh := MeshInstance3D.new()
				var cube := BoxMesh.new()
				cube.size = box.size
				mesh.mesh = cube
				mesh.material_override = material
				mesh.position = shape.position
				visual.add_child(mesh)
				x = x1 + 1
		bodies.append(body)
		base_meshes.append(visual)

func _ensure_terrain() -> void:
	if terrain != null: return
	var library := VoxelBlockyLibrary.new()
	library.add_model(VoxelBlockyModelEmpty.new())
	library.add_model(VoxelBlockyModelCube.new())
	library.bake()
	var mesher := VoxelMesherBlocky.new()
	mesher.library = library
	terrain = VoxelTerrain.new()
	terrain.mesher = mesher
	if look != null: terrain.material_override = look.cell_material()
	terrain.generator = Generator.new()
	terrain.generate_collisions = true
	terrain.collision_layer = 1 | Terrain.LAYER_PROBE
	terrain.max_view_distance = 64
	terrain.position = Vector3(0, 0, -Z_OFF)
	add_child(terrain)
	viewer = VoxelViewer.new()
	viewer.view_distance = 64
	terrain.add_child(viewer)
	viewer.position = Vector3(8, 4, 16)
	tool = terrain.get_voxel_tool()
	tool.channel = VoxelBuffer.CHANNEL_TYPE

func _activate(r: int) -> void:
	_ensure_terrain()
	state[r] = S.AWAIT_MESH
	activations += 1
	var b := AABB()
	var first := true
	for i in REGIONS:
		if state[i] == S.BASE: continue
		b = region_aabb(i) if first else b.merge(region_aabb(i))
		first = false
	terrain.bounds = b

func _sync_cell(c: Vector3i) -> void:
	var r := region_of(c)
	if state[r] == S.BASE: _activate(r)
	elif state[r] >= S.APPLIED: tool.set_voxel(c + Vector3i(0, 0, Z_OFF), 1 if port.is_solid(c) else 0)
	# AWAIT_MESH: the whole region is replayed from the delta list once its block exists

func apply(changed: Array) -> void:
	for c in changed: _sync_cell(c)

## Bring the plugin in line with the delta list. Only edits are written, so a fresh site creates no plugin object.
func rebuild_all() -> void:
	apply(port.edit_cells())

func _physics_process(_dt: float) -> void:
	for r in REGIONS:
		if state[r] == S.AWAIT_MESH and terrain.is_area_meshed(region_aabb(r)):
			for c in port.edit_cells():
				if region_of(c) == r: tool.set_voxel(c + Vector3i(0, 0, Z_OFF), 1 if port.is_solid(c) else 0)
			state[r] = S.APPLIED
			probe_frames[r] = 0
		elif state[r] == S.APPLIED:
			probe_frames[r] += 1
			# Hand over from the base boxes to the plugin collider only once the plugin collider answers on its own layer.
			var zc := r * 8 + 0.5
			var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(1.5, 7.5, zc), global_position + Vector3(1.5, 0.5, zc))
			q.collision_mask = Terrain.LAYER_PROBE
			if probe_frames[r] > 2 and not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
				bodies[r].collision_layer = 0
				base_meshes[r].visible = false
				state[r] = S.LIVE

func idle() -> bool:
	for r in REGIONS: if state[r] == S.AWAIT_MESH or state[r] == S.APPLIED: return false
	return true

func is_terrain_hit(hit: Dictionary) -> bool:
	if hit.collider == null: return false
	if hit.collider.has_meta("terrain"): return true
	return terrain != null and (hit.collider == terrain or terrain.is_ancestor_of(hit.collider))

## Plugin voxels versus the delta list in every region that is LIVE. Regions still on base boxes have no plugin voxels.
func consistency() -> int:
	var bad := 0
	for r in REGIONS:
		if state[r] < S.APPLIED: continue
		for x in 16: for y in 8: for z in range(r * 8, r * 8 + 8):
			var c := Vector3i(x, y, z)
			if (tool.get_voxel(c + Vector3i(0, 0, Z_OFF)) != 0) != port.is_solid(c): bad += 1
	return bad
