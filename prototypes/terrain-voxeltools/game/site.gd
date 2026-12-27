extends Node3D
## Builds the real Voxel Tools setup for the acceptance scenarios. All voxel
## storage, meshing, collision, and streaming are plugin classes. This script is
## only wiring plus the two app-level rules the sandbox also had (locked
## foundation row, no-op detection). Placement-vs-player is not ported.
const Generator = preload("res://game/ridge_generator.gd")
const SIZE := Vector3i(16, 8, 16)
const Z_OFF := 8  # must equal ridge_generator.gd Z_OFFSET

var terrain: VoxelTerrain
var viewer: VoxelViewer
var tool: VoxelTool
var db_path := ""
var body_rid_exclude: Array[RID] = []

func build(database_path: String = "") -> void:
	db_path = database_path
	var library := VoxelBlockyLibrary.new()
	library.add_model(VoxelBlockyModelEmpty.new())   # index 0: air
	library.add_model(VoxelBlockyModelCube.new())    # index 1: solid
	library.bake()
	var mesher := VoxelMesherBlocky.new()
	mesher.library = library
	terrain = VoxelTerrain.new()
	terrain.mesher = mesher
	terrain.generator = Generator.new()
	if db_path != "":
		var stream := VoxelStreamSQLite.new()
		stream.database_path = db_path
		terrain.stream = stream
	terrain.bounds = AABB(Vector3(0, 0, Z_OFF), Vector3(SIZE))
	terrain.generate_collisions = true
	terrain.max_view_distance = 64
	add_child(terrain)
	viewer = VoxelViewer.new()
	viewer.view_distance = 64
	add_child(viewer)
	viewer.global_position = Vector3(8, 4, 16)
	tool = terrain.get_voxel_tool()
	tool.channel = VoxelBuffer.CHANNEL_TYPE

func wpos(cell: Vector3i) -> Vector3i:
	return cell + Vector3i(0, 0, Z_OFF)

func is_solid(cell: Vector3i) -> bool:
	return tool.get_voxel(wpos(cell)) != 0

## Same policy as sandbox TerrainModel.edit(): returns a status string.
func edit(cell: Vector3i, solid: bool) -> String:
	if cell.x < 0 or cell.y < 0 or cell.z < 0 or cell.x >= SIZE.x or cell.y >= SIZE.y or cell.z >= SIZE.z:
		return "outside site"
	if cell.y == 0: return "foundation locked"
	if is_solid(cell) == solid: return "no change"
	tool.set_voxel(wpos(cell), 1 if solid else 0)
	return "ok"

func free_terrain() -> void:
	terrain.queue_free()
	viewer.queue_free()
