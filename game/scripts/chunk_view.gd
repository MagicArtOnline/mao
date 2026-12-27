extends Node3D
## Rebuild only affected horizontal chunks. Face mesh and static collision are derived from model state.
const Terrain = preload("res://scripts/terrain_model.gd")
var meshes := {}
var bodies := {}
var shapes := {}
var face_counts := {}
var rebuild_counts := {}
var material := StandardMaterial3D.new()

func _ready() -> void:
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.9

func rebuild(model: RefCounted, chunk: Vector2i) -> void:
	if not meshes.has(chunk):
		var mesh_instance := MeshInstance3D.new()
		add_child(mesh_instance)
		mesh_instance.material_override = material
		meshes[chunk] = mesh_instance
		var body := StaticBody3D.new()
		body.set_meta("terrain", true)
		body.set_meta("chunk", chunk)
		add_child(body)
		bodies[chunk] = body
		var shape := CollisionShape3D.new()
		body.add_child(shape)
		shapes[chunk] = shape
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := 0
	for x in range(chunk.x * Terrain.CHUNK_SIZE, mini((chunk.x + 1) * Terrain.CHUNK_SIZE, Terrain.SIZE.x)):
		for z in range(chunk.y * Terrain.CHUNK_SIZE, mini((chunk.y + 1) * Terrain.CHUNK_SIZE, Terrain.SIZE.z)):
			for y in range(Terrain.SIZE.y):
				var cell := Vector3i(x, y, z)
				if not model.is_solid(cell): continue
				for direction in Terrain.DIRECTIONS:
					if model.is_solid(cell + direction): continue
					_face(tool, cell, direction)
					faces += 1
	face_counts[chunk] = faces
	rebuild_counts[chunk] = rebuild_counts.get(chunk, 0) + 1
	if faces == 0:
		meshes[chunk].mesh = null
		shapes[chunk].shape = null
		return
	var mesh := tool.commit()
	meshes[chunk].mesh = mesh
	shapes[chunk].shape = mesh.create_trimesh_shape()

func _face(tool: SurfaceTool, cell: Vector3i, direction: Vector3i) -> void:
	var n := Vector3(direction)
	var u := Vector3.RIGHT if absf(n.x) < 0.5 else Vector3.BACK
	var v := n.cross(u)
	var center := Vector3(cell) + Vector3.ONE * 0.5 + n * 0.5
	var a := center - u * 0.5 - v * 0.5
	var b := center + u * 0.5 - v * 0.5
	var c := center + u * 0.5 + v * 0.5
	var d := center - u * 0.5 + v * 0.5
	var color := Color("#728c5e") if direction == Vector3i.UP else Color("#83694f")
	if cell.y == 0: color = Color("#4c5b63")
	elif cell.y >= 3 and direction != Vector3i.UP: color = Color("#b6956f")
	# Godot uses clockwise front faces; normals point out of the solid.
	for vertex in [a, c, b, a, d, c]:
		tool.set_normal(n)
		tool.set_color(color)
		tool.add_vertex(vertex)
