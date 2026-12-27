extends RefCounted
## Thin adapter over the UNTOUCHED hand-made sandbox (terrain-sandbox). Run with --path terrain-sandbox: res:// is
## the sandbox project. What the adapter adds, and therefore what this backend does NOT test of the sandbox itself:
##  * status strings are mapped to the shared snake_case names;
##  * box edits are validated here (the sandbox has no box edit) and applied cell by cell through the sandbox;
##  * import converts the delta list to the sandbox snapshot (Vector3i-keyed Dictionary). A Dictionary cannot hold a
##    duplicate cell, so duplicates and malformed entries are refused by the conversion, not by restore().
##  * restore() returns only bool, so this backend cannot name a refusal reason (REPORTS_REASONS = false).
const NAME := "handmade"
const REPORTS_REASONS := false
const Terrain = preload("res://core/terrain_model.gd")
const Site = preload("res://game/site.tscn")
const MAX_BOX_VOLUME := 512
var host: SceneTree
var scene: Node3D

func setup() -> void:
	scene = Site.instantiate()
	host.root.add_child(scene)
	await host.physics_frame
	await host.physics_frame

func teardown() -> void:
	scene.queue_free()
	await host.process_frame

func new_session() -> void:
	scene.model = Terrain.new()
	scene._rebuild_all()

static func _map(status: String) -> String:
	return status.replace(" ", "_")

func is_solid(c: Vector3i) -> bool:
	return scene.model.is_solid(c)

func edit(c: Vector3i, solid: bool) -> String:
	return _map(scene._edit_cell(c, solid).status)

func edit_box(mn: Vector3i, mx: Vector3i, solid: bool) -> String:
	if mn.x > mx.x or mn.y > mx.y or mn.z > mx.z: return "invalid_volume"
	if not scene.model.contains(mn) or not scene.model.contains(mx): return "outside_site"
	if (mx.x - mn.x + 1) * (mx.y - mn.y + 1) * (mx.z - mn.z + 1) > MAX_BOX_VOLUME: return "volume_too_large"
	if mn.y == 0: return "foundation_locked"
	var any := false
	for x in range(mn.x, mx.x + 1):
		for y in range(mn.y, mx.y + 1):
			for z in range(mn.z, mx.z + 1):
				if scene._edit_cell(Vector3i(x, y, z), solid).status == "ok": any = true
	return "ok" if any else "no_change"

static func _cmp(a: Vector3i, b: Vector3i) -> bool:
	if a.x != b.x: return a.x < b.x
	if a.y != b.y: return a.y < b.y
	return a.z < b.z

func export_json() -> String:
	var snap: Dictionary = scene.model.snapshot()
	var keys: Array = snap.edits.keys()
	keys.sort_custom(_cmp)
	var parts := PackedStringArray()
	for c in keys: parts.append("[%d,%d,%d,%s]" % [c.x, c.y, c.z, "true" if snap.edits[c] else "false"])
	return "{\"version\":%d,\"baseline\":\"%s\",\"edits\":[%s]}" % [snap.version, snap.site, ",".join(parts)]

static func _int(v: Variant) -> Variant:
	if typeof(v) == TYPE_FLOAT and v == floorf(v): return int(v)
	return v if typeof(v) == TYPE_INT else null

func import_data(data: Variant) -> Dictionary:
	var refused := {"accepted": false, "reason": "?"}
	if typeof(data) != TYPE_DICTIONARY or typeof(data.get("edits")) != TYPE_ARRAY: return refused
	var snap := {"version": _int(data.get("version")), "site": data.get("baseline"), "edits": {}}
	for item in data.edits:
		if typeof(item) != TYPE_ARRAY or item.size() != 4 or typeof(item[3]) != TYPE_BOOL: return refused
		var x: Variant = _int(item[0]); var y: Variant = _int(item[1]); var z: Variant = _int(item[2])
		if x == null or y == null or z == null: return refused
		var c := Vector3i(x, y, z)
		if snap.edits.has(c): return refused
		snap.edits[c] = item[3]
	var candidate = Terrain.new()
	if not candidate.restore(snap): return refused
	scene.model = candidate
	scene._rebuild_all()
	return {"accepted": true, "reason": "ok"}

func edit_count() -> int:
	return scene.model.edit_count()

func ray(from: Vector3, to: Vector3) -> Variant:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [scene.player.get_rid()]
	var hit: Dictionary = scene.get_world_3d().direct_space_state.intersect_ray(q)
	return null if hit.is_empty() else hit.position.z

func settle() -> void:
	await host.physics_frame
	await host.physics_frame

func consistency() -> int:
	return -1

func extra_checks(_runner) -> void:
	pass
