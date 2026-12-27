extends RefCounted
## Terrain port on the real Voxel Tools plugin. Our delta list is the source of truth: every edit is validated and
## recorded by terrain_delta.gd FIRST; only the cells it reports as changed are written to the plugin. The plugin
## keeps no stream (no SQLite): a save is the delta list, a load replays it onto a fresh terrain.
const NAME := "voxeltools"
const REPORTS_REASONS := true
const Site = preload("res://game/site.gd")
const Delta = preload("res://game/terrain_delta.gd")
const Z_OFF := 8
var host: SceneTree
var site: Node3D
var delta = Delta.new()

func setup() -> void:
	site = Site.new()
	host.root.add_child(site)
	site.build("")
	var area := AABB(Vector3(0, 0, Z_OFF), Vector3(Delta.SIZE))
	var t0 := Time.get_ticks_msec()
	while not site.terrain.is_area_meshed(area) and Time.get_ticks_msec() - t0 < 30000: await host.physics_frame
	for i in 4: await host.physics_frame

func teardown() -> void:
	site.free_terrain()
	await host.physics_frame
	site.queue_free()
	await host.physics_frame

func new_session() -> void:
	await teardown()
	delta = Delta.new()
	await setup()

func _apply(changed: Array) -> void:
	for c in changed: site.tool.set_voxel(site.wpos(c), 1 if delta.is_solid(c) else 0)

func is_solid(c: Vector3i) -> bool:
	return site.is_solid(c) if Delta.contains(c) else false  # plugin state, bounds-guarded by us

func edit(c: Vector3i, solid: bool) -> String:
	var r := delta.edit(c, solid)
	_apply(r.changed)
	return r.status

func edit_box(mn: Vector3i, mx: Vector3i, solid: bool) -> String:
	var r := delta.edit_box(mn, mx, solid)
	_apply(r.changed)
	return r.status

func export_json() -> String:
	return delta.export_json()

func import_data(data: Variant) -> Dictionary:
	var r := delta.import_data(data)
	_apply(r.changed)
	return r

func edit_count() -> int:
	return delta.edit_count()

func ray(from: Vector3, to: Vector3) -> Variant:
	var q := PhysicsRayQueryParameters3D.create(from + Vector3(0, 0, Z_OFF), to + Vector3(0, 0, Z_OFF))
	var hit := site.get_world_3d().direct_space_state.intersect_ray(q)
	return null if hit.is_empty() else hit.position.z - Z_OFF

func settle() -> void:
	await host.physics_frame

## Sweep of the whole site: plugin voxels versus the delta model.
func consistency() -> int:
	var bad := 0
	for x in Delta.SIZE.x: for y in Delta.SIZE.y: for z in Delta.SIZE.z:
		var c := Vector3i(x, y, z)
		if site.is_solid(c) != delta.is_solid(c): bad += 1
	return bad

func extra_checks(runner) -> void:
	# The bounds finding: the plugin applies out-of-bounds writes inside a loaded block; the port refuses first.
	var before := delta.export_json()
	var status := edit(Vector3i(5, 2, 16), false)
	runner.check(status == "outside_site" and delta.export_json() == before and site.tool.get_voxel(Vector3i(5, 2, 16 + Z_OFF)) == 0,
		"voxeltools: out-of-bounds edit refused by the port; plugin untouched")
