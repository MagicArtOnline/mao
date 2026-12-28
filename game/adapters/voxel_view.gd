extends Node3D
## Voxel Tools view of the port. Needs the GDExtension (git-ignored, installed by
## labs/terrain-voxeltools/setup.sh); terrain_port.gd loads this script only after checking that the
## classes exist, so a checkout without the addon never parses it.
## The plugin stores, meshes and collides; it is a CACHE of our delta list. It has no stream (no SQLite),
## no say in what an edit means, and no bounds guard: terrain_port.gd has already judged every cell.
## Site cell (x,y,z) is voxel (x,y,z+Z_OFF) so the plugin's 16-voxel block seam falls at site z=8, where the
## hand-made backend has its chunk seam; the terrain node is moved back by Z_OFF, so this node's origin is the site corner.
const Terrain = preload("res://adapters/terrain_port.gd")
const Generator = preload("res://adapters/ridge_generator.gd")
const Z_OFF := 8
var port
## The active look, set by the world: it may give the cells a material.
var look
var terrain: VoxelTerrain
var viewer: VoxelViewer
var tool: VoxelTool
var pending := {}          # cells the plugin has not been told about yet (its block was not loaded)
var meshed := false
var collider_ready := [false, false]

func _ready() -> void:
	var library := VoxelBlockyLibrary.new()
	library.add_model(VoxelBlockyModelEmpty.new())   # 0: air
	library.add_model(VoxelBlockyModelCube.new())    # 1: solid
	library.bake()
	var mesher := VoxelMesherBlocky.new()
	mesher.library = library
	terrain = VoxelTerrain.new()
	terrain.mesher = mesher
	if look != null: terrain.material_override = look.cell_material()
	terrain.generator = Generator.new()
	terrain.bounds = AABB(Vector3(0, 0, Z_OFF), Vector3(Terrain.SIZE))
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
	# Anything the delta list already holds (a load that came before this node entered the tree).
	for c in port.edit_cells(): pending[c] = true

static func _voxel(cell: Vector3i) -> Vector3i:
	return cell + Vector3i(0, 0, Z_OFF)

## The cells the rules changed. Written to the plugin once its block exists, else queued.
func apply(changed: Array) -> void:
	for c in changed: pending[c] = true
	_flush()

func _flush() -> void:
	if not meshed or tool == null: return
	for c in pending: tool.set_voxel(_voxel(c), 1 if port.is_solid(c) else 0)
	pending.clear()

## Bring the plugin in line with the delta list. The generator already makes the baseline, so only edits are written.
func rebuild_all() -> void:
	apply(port.edit_cells())

func _physics_process(_dt: float) -> void:
	if terrain == null: return
	if not meshed and terrain.is_area_meshed(AABB(Vector3(0, 0, Z_OFF), Vector3(Terrain.SIZE))):
		meshed = true
		_flush()
	if meshed:
		for r in 2:
			if not collider_ready[r]: collider_ready[r] = not _probe(r).is_empty()

## Straight down through the foundation layer of region r (always solid): does the plugin collider answer?
func _probe(r: int) -> Dictionary:
	var zc := r * 8 + 0.5
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(1.5, 7.5, zc), global_position + Vector3(1.5, 0.5, zc))
	q.collision_mask = Terrain.LAYER_PROBE
	return get_world_3d().direct_space_state.intersect_ray(q)

func idle() -> bool:
	return meshed and pending.is_empty() and collider_ready[0] and collider_ready[1]

func is_terrain_hit(hit: Dictionary) -> bool:
	return hit.collider != null and (hit.collider == terrain or terrain.is_ancestor_of(hit.collider))

## Plugin voxels versus the delta list, over the whole site. 0 means the cache is exact.
func consistency() -> int:
	if not meshed: return -1
	var bad := 0
	for x in Terrain.SIZE.x: for y in Terrain.SIZE.y: for z in Terrain.SIZE.z:
		var c := Vector3i(x, y, z)
		if (tool.get_voxel(_voxel(c)) != 0) != port.is_solid(c): bad += 1
	return bad
