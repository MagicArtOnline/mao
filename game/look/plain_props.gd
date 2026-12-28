extends RefCounted
## A simple stand-in for a thing a look has no drawing for: the collision shapes themselves as smooth-edged meshes, one colour for
## each material. Every look can use it; only shape and colour come from here, the look brings its own material.
const TINT := {"stone": Color("8f8f9c"), "wood": Color("b98962"), "metal": Color("6f7683"), "clay": Color("c77f62"), "cloth": Color("d6c39a")}

## [[ArrayMesh with vertex colours, Vector3 offset], ...] for the shapes under body; a box of that size when it has none.
static func meshes(body: Node3D, size: Vector3) -> Array:
	var tint: Color = TINT.get(body.get_meta("material", "stone"), TINT.stone)
	var out := []
	for child in body.get_children():
		if not child is CollisionShape3D: continue
		if child.shape is ConvexPolygonShape3D: out.append([_hull(child.shape.points, tint), child.position])
		elif child.shape is BoxShape3D: out.append([_hull(_corners(child.shape.size), tint), child.position])
	return out if not out.is_empty() else [[_hull(_corners(size), tint), Vector3.ZERO]]

## A box with cut corners, so nothing reads as a cube.
static func _corners(size: Vector3) -> PackedVector3Array:
	var points := PackedVector3Array()
	var cut := minf(size.x, minf(size.y, size.z)) * 0.16
	for i in 8:
		var s := Vector3(1 if i & 1 else -1, 1 if i & 2 else -1, 1 if i & 4 else -1)
		for axis in 3:
			var p := size * 0.5 - Vector3.ONE * cut
			p[axis] += cut
			points.append(s * p)
	return points

## The hull of the points: every vertex of a ball goes to the point that lies furthest its way.
static func _hull(points: PackedVector3Array, tint: Color) -> ArrayMesh:
	var ball := SphereMesh.new()
	ball.radial_segments = 32
	ball.rings = 17
	var arrays := ball.get_mesh_arrays()
	var place := PackedVector3Array()
	for d: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		var best := points[0]
		for p in points:
			if p.dot(d) > best.dot(d) + 0.000001: best = p
		place.append(best)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i in range(0, index.size(), 3):
		var a := place[index[i]]
		var b := place[index[i + 1]]
		var c := place[index[i + 2]]
		var normal := (c - a).cross(b - a)
		if normal.length() < 0.0000001: continue
		normal = normal.normalized()
		for p: Vector3 in [a, b, c]:
			tool.set_normal(normal)
			tool.set_color(tint.lightened(0.10 * maxf(normal.y, 0.0)))
			tool.add_vertex(p)
	return tool.commit()
