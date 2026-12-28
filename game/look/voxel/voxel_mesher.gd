extends RefCounted
## PLACEHOLDER LOOK. Builds block meshes with only the exposed faces, per-face shading and a cheap per-vertex ambient
## occlusion (darker corners). Presentation only: it reads solidity through a Callable and keeps no terrain state.
##
## add_block_face(cell, dir, tile, solid) appends one quad. solid is a Callable(Vector3i) -> bool that says whether a
## neighbouring cell blocks light/sight (used for AO only; the caller has already decided the face is exposed).
const Tex = preload("res://look/voxel/block_textures.gd")
## Face brightness by direction: a step between top, sides and bottom, baked into the vertex colour.
const SHADE := {Vector3i(0, 1, 0): 1.0, Vector3i(0, -1, 0): 0.55, Vector3i(1, 0, 0): 0.84, Vector3i(-1, 0, 0): 0.84, Vector3i(0, 0, 1): 0.72, Vector3i(0, 0, -1): 0.72}
const AO := [0.52, 0.68, 0.84, 1.0]
## Per direction: tangent axes u, v (u x v = outward normal) and the origin corner of the quad inside the cell.
const FACES := {
	Vector3i(1, 0, 0): [Vector3i(0, 1, 0), Vector3i(0, 0, 1), Vector3i(1, 0, 0)],
	Vector3i(-1, 0, 0): [Vector3i(0, 0, 1), Vector3i(0, 1, 0), Vector3i(0, 0, 0)],
	Vector3i(0, 1, 0): [Vector3i(0, 0, 1), Vector3i(1, 0, 0), Vector3i(0, 1, 0)],
	Vector3i(0, -1, 0): [Vector3i(1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, 0)],
	Vector3i(0, 0, 1): [Vector3i(1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, 0, 1)],
	Vector3i(0, 0, -1): [Vector3i(0, 1, 0), Vector3i(1, 0, 0), Vector3i(0, 0, 0)],
}

class Surface:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	func quad_count() -> int: return verts.size() / 4
	func commit_into(mesh: ArrayMesh, material: Material) -> void:
		if verts.is_empty(): return
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)

static func _occluder(solid: Callable, p: Vector3i) -> int:
	return 1 if solid.call(p) else 0

## offset: where the cell's min corner sits in the mesh. scale: edge length of one cell (props use small cells).
static func add_block_face(s: Surface, cell: Vector3i, dir: Vector3i, tile: int, solid: Callable, offset: Vector3 = Vector3.ZERO, scale: float = 1.0, tint: Color = Color.WHITE, span: float = 1.0) -> void:
	var f: Array = FACES[dir]
	var u: Vector3i = f[0]
	var v: Vector3i = f[1]
	var o: Vector3i = f[2]
	var rect := Tex.uv_rect(tile)
	if span < 1.0:
		# Small props sample a window of the tile, so a pixel is about as big as on the terrain; the window moves per cell.
		var jx: float = float(posmod(cell.x * 73 + cell.y * 31 + cell.z * 17, 7)) / 6.0
		var jy: float = float(posmod(cell.x * 19 + cell.y * 53 + cell.z * 29, 7)) / 6.0
		rect = Rect2(rect.position + Vector2(jx, jy) * (1.0 - span) * rect.size, rect.size * span)
	var ao_values := [0, 0, 0, 0]
	var base := s.verts.size()
	for k in 4:
		var iu: int = 1 if (k == 1 or k == 2) else 0
		var iv: int = 1 if (k == 2 or k == 3) else 0
		var corner := Vector3i(o) + u * iu + v * iv
		s.verts.append(offset + Vector3(Vector3i(cell) + corner) * scale)
		s.normals.append(Vector3(dir))
		# AO: the three cells beyond the face that touch this corner.
		var su: Vector3i = u if iu == 1 else -u
		var sv: Vector3i = v if iv == 1 else -v
		var beyond: Vector3i = cell + dir
		var a: int = _occluder(solid, beyond + su)
		var b: int = _occluder(solid, beyond + sv)
		var c: int = _occluder(solid, beyond + su + sv)
		var level: int = 0 if (a == 1 and b == 1) else 3 - (a + b + c)
		ao_values[k] = level
		var shade: float = SHADE[dir] * AO[level]
		s.colors.append(Color(shade * tint.r, shade * tint.g, shade * tint.b, 1.0))
		var texture_u: float
		var texture_v: float
		if dir.y != 0:
			texture_u = float(corner.x)
			texture_v = float(corner.z)
		else:
			texture_u = float(corner.z) if dir.x != 0 else float(corner.x)
			texture_v = 1.0 - float(corner.y)
		s.uvs.append(rect.position + Vector2(texture_u, texture_v) * rect.size)
	# Flip the diagonal so AO interpolates along the brighter pair (no anisotropy artefact).
	if ao_values[0] + ao_values[2] > ao_values[1] + ao_values[3]:
		s.indices.append_array(PackedInt32Array([base, base + 2, base + 1, base, base + 3, base + 2]))
	else:
		s.indices.append_array(PackedInt32Array([base + 1, base + 0, base + 3, base + 1, base + 3, base + 2]))
