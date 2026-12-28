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
const Tex = preload("res://scripts/block_textures.gd")
const Mesher = preload("res://scripts/voxel_mesher.gd")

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
	var surface := Mesher.Surface.new()
	var solid := func(p: Vector3i) -> bool: return model.is_solid(p)
	var faces := 0
	for x in range(chunk.x * Terrain.CHUNK_SIZE, mini((chunk.x + 1) * Terrain.CHUNK_SIZE, Terrain.SIZE.x)):
		for z in range(chunk.y * Terrain.CHUNK_SIZE, mini((chunk.y + 1) * Terrain.CHUNK_SIZE, Terrain.SIZE.z)):
			for y in range(Terrain.SIZE.y):
				var cell := Vector3i(x, y, z)
				if not model.is_solid(cell): continue
				for direction in Terrain.DIRECTIONS:
					if model.is_solid(cell + direction): continue
					Mesher.add_block_face(surface, cell, direction, _tile(model, cell, direction), solid)
					faces += 1
	face_counts[chunk] = faces
	rebuild_counts[chunk] = rebuild_counts.get(chunk, 0) + 1
	if faces == 0:
		meshes[chunk].mesh = null
		shapes[chunk].shape = null
		return
	var mesh := ArrayMesh.new()
	surface.commit_into(mesh, Tex.block_material())
	meshes[chunk].mesh = mesh
	shapes[chunk].shape = mesh.create_trimesh_shape()

## Which block a face shows: the lowest layer is the locked dark foundation; the exposed top is grass (gravel on the high
## ridge); up to three below it is dirt; deeper is stone. Looks only; the terrain rules never see this.
func _tile(model: RefCounted, cell: Vector3i, direction: Vector3i) -> int:
	if cell.y == 0: return Tex.SLATE_DARK
	var depth := 0
	while depth < 4 and model.is_solid(cell + Vector3i(0, depth + 1, 0)): depth += 1
	if depth == 0:
		if cell.y >= 4: return Tex.GRAVEL if direction == Vector3i.UP else Tex.STONE
		if direction == Vector3i.UP: return Tex.GRASS_TOP
		return Tex.DIRT if direction == Vector3i.DOWN else Tex.GRASS_SIDE
	return Tex.DIRT if depth <= 3 else Tex.STONE
