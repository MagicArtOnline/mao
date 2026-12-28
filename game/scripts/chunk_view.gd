extends Node3D
## The hand-made backend's view: face mesh and static collision derived from the port, rebuilt per
## horizontal chunk, only for the chunks a change touches. Holds no terrain state of its own.
const Terrain = preload("res://adapters/terrain_port.gd")
var port
var meshes := {}
var bodies := {}
var shapes := {}
var face_counts := {}
var rebuild_counts := {}

## PLACEHOLDER LOOK: textured blocks (scripts/block_textures.gd), exposed faces only, per-face shading and corner AO
## (scripts/voxel_mesher.gd). The material is picked by depth under the surface; presentation only.
const LookRegistry = preload("res://look/look_registry.gd")
## The active look turns cells into a mesh; set by the world, else created from the registry on first use.
var look

static func chunk_for(cell: Vector3i) -> Vector2i:
	return Vector2i(floori(float(cell.x) / Terrain.CHUNK_SIZE), floori(float(cell.z) / Terrain.CHUNK_SIZE))

static func all_chunks() -> Array[Vector2i]:
	return [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]

## The chunk holding the cell plus any chunk that holds a neighbour (faces on a seam belong to both).
static func affected_chunks(cell: Vector3i) -> Array[Vector2i]:
	var affected: Array[Vector2i] = [chunk_for(cell)]
	for direction in Terrain.DIRECTIONS:
		var neighbor: Vector3i = cell + direction
		if neighbor.x >= 0 and neighbor.y >= 0 and neighbor.z >= 0 and neighbor.x < Terrain.SIZE.x and neighbor.y < Terrain.SIZE.y and neighbor.z < Terrain.SIZE.z:
			var chunk := chunk_for(neighbor)
			if not chunk in affected: affected.append(chunk)
	return affected

func apply(changed: Array) -> void:
	var dirty: Array[Vector2i] = []
	for cell in changed:
		for chunk in affected_chunks(cell):
			if not chunk in dirty: dirty.append(chunk)
	for chunk in dirty: rebuild(port, chunk)

func rebuild_all() -> void:
	for chunk in all_chunks(): rebuild(port, chunk)

func is_terrain_hit(hit: Dictionary) -> bool:
	return hit.collider != null and hit.collider.has_meta("terrain")

func idle() -> bool:
	return true

func consistency() -> int:
	return -1

func rebuild(model: RefCounted, chunk: Vector2i) -> void:
	if look == null: look = LookRegistry.create()
	if not meshes.has(chunk):
		var mesh_instance := MeshInstance3D.new()
		add_child(mesh_instance)
		meshes[chunk] = mesh_instance
		var body := StaticBody3D.new()
		body.set_meta("terrain", true)
		body.set_meta("chunk", chunk)
		add_child(body)
		bodies[chunk] = body
		var shape := CollisionShape3D.new()
		body.add_child(shape)
		shapes[chunk] = shape
	var solid := func(p: Vector3i) -> bool: return model.is_solid(p)
	var x0: int = chunk.x * Terrain.CHUNK_SIZE
	var z0: int = chunk.y * Terrain.CHUNK_SIZE
	var built: Dictionary = look.site_chunk(solid, x0, mini(x0 + Terrain.CHUNK_SIZE, Terrain.SIZE.x), z0, mini(z0 + Terrain.CHUNK_SIZE, Terrain.SIZE.z), Terrain.SIZE.y)
	face_counts[chunk] = built.faces
	rebuild_counts[chunk] = rebuild_counts.get(chunk, 0) + 1
	if built.faces == 0 or built.mesh == null:
		meshes[chunk].mesh = null
		shapes[chunk].shape = null
		return
	meshes[chunk].mesh = built.mesh
	shapes[chunk].shape = built.mesh.create_trimesh_shape()
