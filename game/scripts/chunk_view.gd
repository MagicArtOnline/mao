extends Node3D
## The hand-made backend's view: surface mesh and static collision derived from the port, rebuilt per
## horizontal chunk, only for the chunks a change touches. Holds no terrain state of its own.
const Terrain = preload("res://adapters/terrain_port.gd")
var port
var meshes := {}
var bodies := {}
var shapes := {}
var dressings := {}
var face_counts := {}
var rebuild_counts := {}

const LookRegistry = preload("res://look/look_registry.gd")
## The active look turns cells into a mesh; set by the world, else created from the registry on first use.
var look

static func chunk_for(cell: Vector3i) -> Vector2i:
	return Vector2i(floori(float(cell.x) / Terrain.CHUNK_SIZE), floori(float(cell.z) / Terrain.CHUNK_SIZE))

static func all_chunks() -> Array[Vector2i]:
	return [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]

## The chunk holding the cell plus any chunk that touches it, corners too: faces on a seam belong to both, and a look may shape
## and shade a point by every cell up to margin away.
static func affected_chunks(cell: Vector3i, margin: int = 1) -> Array[Vector2i]:
	var affected: Array[Vector2i] = [chunk_for(cell)]
	for x in range(maxi(cell.x - margin, 0), mini(cell.x + margin + 1, Terrain.SIZE.x)):
		for z in range(maxi(cell.z - margin, 0), mini(cell.z + margin + 1, Terrain.SIZE.z)):
			var chunk := chunk_for(Vector3i(x, cell.y, z))
			if not chunk in affected: affected.append(chunk)
	return affected

func apply(changed: Array) -> void:
	if look == null: look = LookRegistry.create()
	var margin: int = look.site_margin()
	var dirty: Array[Vector2i] = []
	for cell in changed:
		for chunk in affected_chunks(cell, margin):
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
	var original := func(p: Vector3i) -> bool: return model.baseline_solid(p)
	var x0: int = chunk.x * Terrain.CHUNK_SIZE
	var z0: int = chunk.y * Terrain.CHUNK_SIZE
	var built: Dictionary = look.site_chunk(solid, x0, mini(x0 + Terrain.CHUNK_SIZE, Terrain.SIZE.x), z0, mini(z0 + Terrain.CHUNK_SIZE, Terrain.SIZE.z), Terrain.SIZE.y, original)
	face_counts[chunk] = built.faces
	rebuild_counts[chunk] = rebuild_counts.get(chunk, 0) + 1
	if dressings.has(chunk): dressings[chunk].queue_free()
	dressings.erase(chunk)
	if built.get("dressing") != null:
		dressings[chunk] = built.dressing
		add_child(built.dressing)
	if built.faces == 0 or built.mesh == null:
		meshes[chunk].mesh = null
		shapes[chunk].shape = null
		return
	# one surface for the eye and for the hand
	meshes[chunk].mesh = built.mesh
	shapes[chunk].shape = built.shape if built.has("shape") else built.mesh.create_trimesh_shape()
