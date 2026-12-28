extends Node3D
## The hand-made backend's view: surface mesh and static collision derived from the port, rebuilt per
## horizontal chunk, only for the chunks a change touches. Holds no terrain state of its own.
const Terrain = preload("res://adapters/terrain_port.gd")
var port
var meshes := {}
var bodies := {}
## The CollisionShape3Ds of every chunk, in an array.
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
	_rebuild_these(dirty)

func rebuild_all() -> void:
	_rebuild_these(all_chunks())

func _rebuild_these(chunks: Array[Vector2i]) -> void:
	if look == null: look = LookRegistry.create()
	var model = port
	var squares: Array[Rect2i] = []
	for chunk in chunks: squares.append(_columns(chunk))
	look.prepare_site(func(p: Vector3i) -> bool: return model.is_solid(p), squares, Terrain.SIZE.y, func(p: Vector3i) -> bool: return model.baseline_solid(p))
	for chunk in chunks: rebuild(model, chunk)

static func _columns(chunk: Vector2i) -> Rect2i:
	return Rect2i(chunk * Terrain.CHUNK_SIZE, Vector2i.ONE * Terrain.CHUNK_SIZE).intersection(Rect2i(0, 0, Terrain.SIZE.x, Terrain.SIZE.z))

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
		shapes[chunk] = []
	var solid := func(p: Vector3i) -> bool: return model.is_solid(p)
	var original := func(p: Vector3i) -> bool: return model.baseline_solid(p)
	var square := _columns(chunk)
	var built: Dictionary = look.site_chunk(solid, square.position.x, square.end.x, square.position.y, square.end.y, Terrain.SIZE.y, original)
	face_counts[chunk] = built.faces
	rebuild_counts[chunk] = rebuild_counts.get(chunk, 0) + 1
	if dressings.has(chunk): dressings[chunk].queue_free()
	dressings.erase(chunk)
	if built.get("dressing") != null:
		dressings[chunk] = built.dressing
		add_child(built.dressing)
	if built.faces == 0 or built.mesh == null:
		meshes[chunk].mesh = null
		_touch(chunk, [])
		return
	# one surface for the eye and for the hand
	meshes[chunk].mesh = built.mesh
	_touch(chunk, built.shapes if built.has("shapes") else [built.mesh.create_trimesh_shape()])

## Gives a chunk's body its collision shapes; one that it already has costs nothing.
func _touch(chunk: Vector2i, wanted: Array) -> void:
	while shapes[chunk].size() < wanted.size():
		shapes[chunk].append(CollisionShape3D.new())
		bodies[chunk].add_child(shapes[chunk][-1])
	for i in shapes[chunk].size():
		var shape: Shape3D = wanted[i] if i < wanted.size() else null
		if shapes[chunk][i].shape != shape: shapes[chunk][i].shape = shape

## Every triangle of a chunk that can be touched, three points each.
func touch_faces(chunk: Vector2i) -> PackedVector3Array:
	var faces := PackedVector3Array()
	for node in shapes[chunk]:
		if node.shape != null: faces.append_array(node.shape.get_faces())
	return faces
