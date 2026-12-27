extends Node3D
## "Third option": our own base (heightfield compiled to box prisms, collision only) + our own delta list. The Voxel
## Tools plugin is created lazily and meshes only the 16x8x8 REGIONS (one voxel block each) that contain an edit.
## Regions without edits are answered by the base boxes alone; no plugin block exists there.
## Region r = site z in [8r, 8r+8), which is exactly one 16-voxel plugin block given Z_OFF = 8.
const Delta = preload("res://game/terrain_delta.gd")
const Generator = preload("res://game/ridge_generator.gd")
const Z_OFF := 8
const REGIONS := 2
const BASE_LAYER := 2   # base boxes live on physics layer 2, plugin colliders on layer 1
const VOXEL_LAYER := 1
enum S { BASE, AWAIT_MESH, APPLIED, LIVE }

var delta = Delta.new()
var terrain: VoxelTerrain
var viewer: VoxelViewer
var tool: VoxelTool
var bodies: Array[StaticBody3D] = []
var state: Array[int] = [S.BASE, S.BASE]
var probe_frames: Array[int] = [0, 0]
var activations := 0

func _ready() -> void:
	_build_base()

static func region_of(c: Vector3i) -> int:
	return clampi(c.z / 8, 0, REGIONS - 1)

static func region_aabb(r: int) -> AABB:
	return AABB(Vector3(0, 0, Z_OFF + r * 8), Vector3(16, 8, 8))

func _build_base() -> void:
	for r in REGIONS:
		var body := StaticBody3D.new()
		body.collision_layer = BASE_LAYER
		body.collision_mask = 0
		add_child(body)
		body.position = Vector3(0, 0, Z_OFF)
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
				x = x1 + 1
		bodies.append(body)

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
	terrain.generator = Generator.new()
	terrain.generate_collisions = true
	terrain.collision_layer = VOXEL_LAYER
	terrain.max_view_distance = 64
	add_child(terrain)
	viewer = VoxelViewer.new()
	viewer.view_distance = 64
	add_child(viewer)
	viewer.global_position = Vector3(8, 4, 16)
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
	elif state[r] >= S.APPLIED: tool.set_voxel(c + Vector3i(0, 0, Z_OFF), 1 if delta.is_solid(c) else 0)
	# AWAIT_MESH: nothing to do, the whole region is replayed from the delta list once its block exists

func _physics_process(_dt: float) -> void:
	for r in REGIONS:
		if state[r] == S.AWAIT_MESH and terrain.is_area_meshed(region_aabb(r)):
			for c in delta.edits:
				if region_of(c) == r: tool.set_voxel(c + Vector3i(0, 0, Z_OFF), 1 if delta.edits[c] else 0)
			state[r] = S.APPLIED
			probe_frames[r] = 0
		elif state[r] == S.APPLIED:
			probe_frames[r] += 1
			# Hand over from base boxes to the plugin collider only once the plugin collider answers on its own layer.
			var zc := Z_OFF + r * 8 + 0.5
			var q := PhysicsRayQueryParameters3D.create(Vector3(1.5, 7.5, zc), Vector3(1.5, 0.5, zc))
			q.collision_mask = VOXEL_LAYER
			if probe_frames[r] > 2 and not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
				bodies[r].collision_layer = 0
				state[r] = S.LIVE

func idle() -> bool:
	for r in REGIONS: if state[r] == S.AWAIT_MESH or state[r] == S.APPLIED: return false
	return true

func reset() -> void:
	delta = Delta.new()
	if terrain != null:
		terrain.queue_free(); viewer.queue_free()
		terrain = null; viewer = null; tool = null
	for r in REGIONS:
		state[r] = S.BASE
		bodies[r].collision_layer = BASE_LAYER

func apply(r: Dictionary) -> void:
	for c in r.changed: _sync_cell(c)

func ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from + Vector3(0, 0, Z_OFF), to + Vector3(0, 0, Z_OFF))
	return get_world_3d().direct_space_state.intersect_ray(q)
