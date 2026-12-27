extends RefCounted
## Third option: base boxes + our delta list + plugin meshing only in regions that contain edits.
## is_solid answers from the delta model (the single source of truth); the plugin is never asked.
const NAME := "hybrid"
const REPORTS_REASONS := true
const Hybrid = preload("res://game/hybrid_terrain.gd")
const Delta = preload("res://game/terrain_delta.gd")
const Z_OFF := 8
var host: SceneTree
var h: Node3D

func setup() -> void:
	h = Hybrid.new()
	host.root.add_child(h)
	await host.physics_frame

func teardown() -> void:
	h.reset()
	await host.physics_frame
	h.queue_free()
	await host.physics_frame

func new_session() -> void:
	h.reset()
	await host.physics_frame

func is_solid(c: Vector3i) -> bool:
	return h.delta.is_solid(c)

func edit(c: Vector3i, solid: bool) -> String:
	var r: Dictionary = h.delta.edit(c, solid)
	h.apply(r)
	return r.status

func edit_box(mn: Vector3i, mx: Vector3i, solid: bool) -> String:
	var r: Dictionary = h.delta.edit_box(mn, mx, solid)
	h.apply(r)
	return r.status

func export_json() -> String:
	return h.delta.export_json()

func import_data(data: Variant) -> Dictionary:
	var r: Dictionary = h.delta.import_data(data)
	h.apply(r)
	return r

func edit_count() -> int:
	return h.delta.edit_count()

func ray(from: Vector3, to: Vector3) -> Variant:
	var hit: Dictionary = h.ray(from, to)
	return null if hit.is_empty() else hit.position.z - Z_OFF

func settle() -> void:
	await host.physics_frame

## Regions the plugin has touched must equal the delta model; untouched regions must hold no edits.
func consistency() -> int:
	var bad := 0
	for c in h.delta.edits:
		if h.state[Hybrid.region_of(c)] == Hybrid.S.BASE: bad += 1
	for r in Hybrid.REGIONS:
		if h.state[r] < Hybrid.S.APPLIED: continue
		for x in 16: for y in 8: for z in range(r * 8, r * 8 + 8):
			var c := Vector3i(x, y, z)
			if (h.tool.get_voxel(c + Vector3i(0, 0, Z_OFF)) != 0) != h.delta.is_solid(c): bad += 1
	return bad

func _until_idle() -> void:
	var t0 := Time.get_ticks_msec()
	while not h.idle() and Time.get_ticks_msec() - t0 < 30000: await host.physics_frame

func _ray_y(x: float, z: float, from_y: float = 8.0) -> Variant:
	var hit: Dictionary = h.ray(Vector3(x, from_y, z), Vector3(x, 0.5, z))
	return null if hit.is_empty() else hit.position.y

func extra_checks(runner) -> void:
	await new_session()
	runner.check(h.terrain == null and h.state == [0, 0], "hybrid: fresh site has NO plugin terrain at all; base boxes answer")
	runner.check(is_equal_approx(_ray_y(7.5, 6.5), 5.0) and is_equal_approx(_ray_y(7.5, 9.5), 4.0), "hybrid: base-only ray sees both ridge steps (y=5 and y=4)")
	var t0 := Time.get_ticks_usec()
	runner.check(edit(Vector3i(7, 2, 10), false) == "ok", "hybrid: one dig in region 1")
	await _until_idle()
	var first_ms := (Time.get_ticks_usec() - t0) / 1000.0
	runner.check(h.state[0] == Hybrid.S.BASE and h.state[1] == Hybrid.S.LIVE, "hybrid: only region 1 handed to the plugin; region 0 stays base-only")
	print("INFO bounds ", h.terrain.bounds, " region ", Hybrid.region_aabb(1))
	runner.check(h.terrain.bounds.encloses(Hybrid.region_aabb(1)) and not h.terrain.bounds.intersects(Hybrid.region_aabb(0)), "hybrid: plugin bounds (snapped to the 16-voxel block grid) cover region 1 and not region 0")
	runner.check(is_equal_approx(_ray_y(7.5, 6.5), 5.0), "hybrid: untouched region still collides (base boxes)")
	var y10: Variant = _ray_y(7.5, 10.5, 2.9)
	runner.check(y10 != null and is_equal_approx(y10, 2.0), "hybrid: ray starting inside the dug cell hits the tunnel floor (plugin), y=2")
	runner.check(h.bodies[1].collision_layer == 0 and h.bodies[0].collision_layer == Hybrid.BASE_LAYER, "hybrid: base boxes of region 1 retired, region 0 kept")
	t0 = Time.get_ticks_usec()
	edit(Vector3i(7, 2, 9), false)
	var second_us := Time.get_ticks_usec() - t0
	print("INFO hybrid first-edit activation (edit call until plugin collider live): %.1f ms; later edit call: %d us" % [first_ms, second_us])
	print("INFO hybrid region activations so far: ", h.activations)
	runner.check(consistency() == 0, "hybrid: plugin equals delta model in the live region")
	await host.physics_frame
	await host.physics_frame
	edit(Vector3i(7, 2, 8), false); edit(Vector3i(7, 2, 7), false)
	await _until_idle()
	runner.check(h.state == [Hybrid.S.LIVE, Hybrid.S.LIVE], "hybrid: second region activated when the tunnel crosses the seam")
	var deadline := Time.get_ticks_msec() + 30000
	var z: Variant = ray(Vector3(7.5, 2.5, 12.0), Vector3(7.5, 2.5, 2.0))
	while (z == null or not is_equal_approx(z, 7.0)) and Time.get_ticks_msec() < deadline:
		await host.physics_frame
		z = ray(Vector3(7.5, 2.5, 12.0), Vector3(7.5, 2.5, 2.0))
	runner.check(z != null and is_equal_approx(z, 7.0), "hybrid: ray reaches z=7 across the seam with both regions on the plugin")
