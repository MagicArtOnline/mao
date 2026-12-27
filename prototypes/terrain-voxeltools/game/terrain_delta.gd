extends RefCounted
## GDScript twin of MAO.Terrain.DeltaTerrain (prototypes/terrain-core-dotnet): baseline + our own delta list,
## engine independent (no nodes, no plugin). The shared scenario file keeps the two implementations honest.
## Baseline is the "field-lab-v1" ridge of terrain-sandbox.
const Generator = preload("res://game/ridge_generator.gd")
const SIZE := Vector3i(16, 8, 16)
const LOCKED_LAYERS := 1
const BASELINE_ID := "field-lab-v1"
const VERSION := 1
const MAX_BOX_VOLUME := 512

var edits: Dictionary = {}  # Vector3i -> bool, present only when different from the baseline

static func baseline_solid(c: Vector3i) -> bool:
	return contains(c) and c.y < Generator.initial_height(c.x, c.z)

static func contains(c: Vector3i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.z >= 0 and c.x < SIZE.x and c.y < SIZE.y and c.z < SIZE.z

func is_solid(c: Vector3i) -> bool:
	return contains(c) and bool(edits.get(c, baseline_solid(c)))

func edit_count() -> int:
	return edits.size()

## Returns {"status": String, "changed": Array[Vector3i]}
func edit(c: Vector3i, solid: bool) -> Dictionary:
	if not contains(c): return {"status": "outside_site", "changed": []}
	if c.y < LOCKED_LAYERS: return {"status": "foundation_locked", "changed": []}
	if is_solid(c) == solid: return {"status": "no_change", "changed": []}
	_put(c, solid)
	return {"status": "ok", "changed": [c]}

## Atomic: all corners/volume/foundation judged before the first cell changes.
func edit_box(mn: Vector3i, mx: Vector3i, solid: bool) -> Dictionary:
	if mn.x > mx.x or mn.y > mx.y or mn.z > mx.z: return {"status": "invalid_volume", "changed": []}
	if not contains(mn) or not contains(mx): return {"status": "outside_site", "changed": []}
	var volume := (mx.x - mn.x + 1) * (mx.y - mn.y + 1) * (mx.z - mn.z + 1)
	if volume > MAX_BOX_VOLUME: return {"status": "volume_too_large", "changed": []}
	if mn.y < LOCKED_LAYERS: return {"status": "foundation_locked", "changed": []}
	var changed: Array[Vector3i] = []
	for x in range(mn.x, mx.x + 1):
		for y in range(mn.y, mx.y + 1):
			for z in range(mn.z, mx.z + 1):
				var c := Vector3i(x, y, z)
				if is_solid(c) != solid: changed.append(c)
	if changed.is_empty(): return {"status": "no_change", "changed": []}
	for c in changed: _put(c, solid)
	return {"status": "ok", "changed": changed}

func _put(c: Vector3i, solid: bool) -> void:
	if solid == baseline_solid(c): edits.erase(c)
	else: edits[c] = solid

static func _cmp(a: Vector3i, b: Vector3i) -> bool:
	if a.x != b.x: return a.x < b.x
	if a.y != b.y: return a.y < b.y
	return a.z < b.z

## Canonical wire text, byte-identical to MAO.Terrain ExportJson().
func export_json() -> String:
	var keys: Array = edits.keys()
	keys.sort_custom(_cmp)
	var parts := PackedStringArray()
	for c in keys:
		parts.append("[%d,%d,%d,%s]" % [c.x, c.y, c.z, "true" if edits[c] else "false"])
	return "{\"version\":%d,\"baseline\":\"%s\",\"edits\":[%s]}" % [VERSION, BASELINE_ID, ",".join(parts)]

static func _as_int(v: Variant) -> Variant:
	# GDScript's JSON yields floats for every number; integral floats count as integers (same rule as the C# reader).
	if typeof(v) == TYPE_INT: return v
	if typeof(v) == TYPE_FLOAT and v == floorf(v) and absf(v) < 1e15: return int(v)
	return null

## data: a parsed JSON value (Dictionary expected). Returns {"accepted": bool, "reason": String, "changed": Array[Vector3i]}.
## Nothing is mutated unless the whole list validates.
func import_data(data: Variant) -> Dictionary:
	if typeof(data) != TYPE_DICTIONARY: return _refuse("malformed")
	var version: Variant = _as_int(data.get("version"))
	if version == null or version != VERSION: return _refuse("version_mismatch")
	var base: Variant = data.get("baseline")
	if typeof(base) != TYPE_STRING: return _refuse("baseline_mismatch")
	if base != BASELINE_ID: return _refuse("baseline_mismatch")
	var list: Variant = data.get("edits")
	if typeof(list) != TYPE_ARRAY: return _refuse("malformed")
	if list.size() > SIZE.x * (SIZE.y - LOCKED_LAYERS) * SIZE.z: return _refuse("too_many_edits")
	var scratch := {}
	for item in list:
		if typeof(item) != TYPE_ARRAY or item.size() != 4 or typeof(item[3]) != TYPE_BOOL: return _refuse("malformed")
		var x: Variant = _as_int(item[0]); var y: Variant = _as_int(item[1]); var z: Variant = _as_int(item[2])
		if x == null or y == null or z == null: return _refuse("malformed")
		if x < 0 or y < 0 or z < 0 or x >= SIZE.x or y >= SIZE.y or z >= SIZE.z: return _refuse("out_of_bounds")
		var c := Vector3i(x, y, z)
		if c.y < LOCKED_LAYERS: return _refuse("foundation_locked")
		if item[3] == baseline_solid(c): return _refuse("redundant_edit")
		if scratch.has(c): return _refuse("duplicate_edit")
		scratch[c] = item[3]
	var changed: Array[Vector3i] = []
	for c in edits: if not scratch.has(c): changed.append(c)
	for c in scratch: if not edits.has(c) or edits[c] != scratch[c]: changed.append(c)
	edits = scratch
	return {"accepted": true, "reason": "ok", "changed": changed}

func import_text(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK: return _refuse("malformed")
	return import_data(json.data)

func _refuse(reason: String) -> Dictionary:
	return {"accepted": false, "reason": reason, "changed": []}
