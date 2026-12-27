extends RefCounted
## Bounded, hand-authored volumetric test site. Not a terrain plugin or final world storage.
const SIZE := Vector3i(16, 8, 16)
const CHUNK_SIZE := 8
const VERSION := 1
const SITE_ID := "field-lab-v1"
const DIRECTIONS := [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.UP, Vector3i.DOWN, Vector3i.FORWARD, Vector3i.BACK]

var _edits: Dictionary = {}

func contains(cell: Vector3i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.z >= 0 and cell.x < SIZE.x and cell.y < SIZE.y and cell.z < SIZE.z

func initial_solid(cell: Vector3i) -> bool:
	if not contains(cell): return false
	# Ground with a manual stepped ridge, not procedural terrain.
	var height := 2
	if cell.x >= 3 and cell.x <= 12 and cell.z >= 3 and cell.z <= 10: height = 4
	if cell.x >= 5 and cell.x <= 10 and cell.z >= 5 and cell.z <= 8: height = 5
	return cell.y < height

func is_solid(cell: Vector3i) -> bool:
	return contains(cell) and bool(_edits.get(cell, initial_solid(cell)))

func chunk_for(cell: Vector3i) -> Vector2i:
	return Vector2i(floori(float(cell.x) / CHUNK_SIZE), floori(float(cell.z) / CHUNK_SIZE))

func all_chunks() -> Array[Vector2i]:
	return [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]

func affected_chunks(cell: Vector3i) -> Array[Vector2i]:
	var affected: Array[Vector2i] = [chunk_for(cell)]
	for direction in DIRECTIONS:
		var neighbor: Vector3i = cell + direction
		if contains(neighbor):
			var chunk := chunk_for(neighbor)
			if not chunk in affected: affected.append(chunk)
	return affected

func edit(cell: Vector3i, solid: bool) -> Dictionary:
	if not contains(cell): return {"status": "outside site", "chunks": []}
	if cell.y == 0: return {"status": "foundation locked", "chunks": []}
	if is_solid(cell) == solid: return {"status": "no change", "chunks": []}
	if solid == initial_solid(cell):
		_edits.erase(cell)
	else:
		_edits[cell] = solid
	return {"status": "ok", "chunks": affected_chunks(cell)}

func edit_count() -> int:
	return _edits.size()

func snapshot() -> Dictionary:
	return {"version": VERSION, "site": SITE_ID, "edits": _edits.duplicate(true)}

func restore(data: Dictionary) -> bool:
	if data.get("version") != VERSION or data.get("site") != SITE_ID:
		return false
	var stored: Variant = data.get("edits")
	if not stored is Dictionary or stored.size() > SIZE.x * (SIZE.y - 1) * SIZE.z:
		return false
	var validated := {}
	for cell in stored:
		if not cell is Vector3i or not contains(cell) or cell.y == 0:
			return false
		var value: Variant = stored[cell]
		if not value is bool or value == initial_solid(cell):
			return false
		validated[cell] = value
	_edits = validated
	return true
