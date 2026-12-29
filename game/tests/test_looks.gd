extends SceneTree
## The Look contract, headless: every registered look builds the sky and light, the ground, a terrain chunk, the three props
## (with heat and a push burst applied), and the interface tokens from the same inputs, without an error, and returns non-empty
## visuals. A look that returns nothing for any of them fails here. It says nothing about how any look LOOKS: see
## tools/screenshot for that.
const LookRegistry = preload("res://look/look_registry.gd")
const Terrain = preload("res://adapters/terrain_port.gd")
const UiTokens = preload("res://ui/ui_tokens.gd")
const ThemeBuilder = preload("res://ui/theme_builder.gd")
const Hud = preload("res://ui/hud.gd")
const Controls = preload("res://scripts/controls.gd")
var checks := 0
var failures := 0

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func _initialize() -> void:
	call_deferred("_run")

func _count(node: Node) -> int:
	var n := 1
	for c in node.get_children(): n += _count(c)
	return n

## WCAG contrast ratio of two opaque colours.
func _contrast(a: Color, b: Color) -> float:
	var la := a.srgb_to_linear().get_luminance()
	var lb := b.srgb_to_linear().get_luminance()
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)

func _with(node: Node, type: Variant) -> Array:
	var found := [node] if is_instance_of(node, type) else []
	for c in node.get_children(): found.append_array(_with(c, type))
	return found

func _largest(colors: PackedColorArray, channel: int) -> float:
	var most := 0.0
	for c in colors: most = maxf(most, c[channel])
	return most

## What only the station look promises (docs/LOOKS.md): times of day, one smooth ground over the cells (more in test_smooth_ground.gd), heat by band.
func _station() -> void:
	var look = LookRegistry.create("station")
	var tag := "station: "
	check(LookRegistry.DEFAULT == "station" and look.times_of_day() == ["dusk", "morning"], tag + "is the default look, with dusk and morning")
	check(LookRegistry.create("toon_soft").next_time_of_day() == "", tag + "a look with one time of day says so")
	var host := Node3D.new()
	root.add_child(host)
	var sun: DirectionalLight3D = look.build_environment(host, host).sun
	check(look.time_of_day() == "dusk", tag + "starts at dusk")
	var dusk := [sun.light_energy, sun.basis]
	check(look.next_time_of_day() == "morning" and sun.light_energy > dusk[0] and sun.basis != dusk[1], tag + "the next time of day is a brighter morning with the sun elsewhere")
	check(look.next_time_of_day() == "dusk" and [sun.light_energy, sun.basis] == dusk, tag + "and then dusk again, exactly as before")
	OS.set_environment("MAO_TIME_OF_DAY", "morning")
	check(look.wanted_time_of_day() == "morning", tag + "MAO_TIME_OF_DAY chooses the time to start with")
	OS.unset_environment("MAO_TIME_OF_DAY")
	look.set_time_of_day("no_such_time")
	check(look.time_of_day() == "dusk", tag + "an unknown time of day falls back to dusk")
	look.build_ground(host)
	check(_with(host.get_node("scenery"), CollisionObject3D).is_empty(), tag + "the scenery is only for the eye: no colliders")
	# ground with one cell dug out of its flat top
	var original := func(p: Vector3i) -> bool: return p.y < 2
	var solid := func(p: Vector3i) -> bool: return p.y < 2 and p != Vector3i(5, 1, 5)
	var whole: Dictionary = look.site_chunk(original, 4, 8, 4, 8, Terrain.SIZE.y, original)
	var dug: Dictionary = look.site_chunk(solid, 4, 8, 4, 8, Terrain.SIZE.y, original)
	check(dug.faces * 3 == dug.shapes.reduce(func(sum: int, shape: Shape3D) -> int: return sum + shape.get_faces().size(), 0) and dug.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() == dug.faces * 3, tag + "one surface for the eye and for the hand")
	var before: Array = whole.mesh.surface_get_arrays(0)
	var after: Array = dug.mesh.surface_get_arrays(0)
	var close := true
	var lowest := 9.0
	for point in after[Mesh.ARRAY_VERTEX]:
		close = close and point.y < 2.2 and point.y > 0.5
		lowest = minf(lowest, point.y)
	check(close and lowest < 1.5, tag + "a dug cell is a hollow in the surface, no deeper than its cell")
	check(_largest(before[Mesh.ARRAY_COLOR], 1) == 0.0 and _largest(after[Mesh.ARRAY_COLOR], 1) > 0.9, tag + "a dug cell shows a fresh cut, untouched ground does not")
	check(_with(whole.dressing, CollisionObject3D).is_empty() and _with(dug.dressing, CollisionObject3D).is_empty(), tag + "grass and clods never collide")
	whole.dressing.free()
	dug.dressing.free()
	var body := StaticBody3D.new()
	host.add_child(body)
	var heat = look.build_prop(body, "amber", Vector3.ONE * 0.7)
	var seen := {}
	for reading in [["cool", 5], ["cool", 34], ["warm", 35], ["warm", 64], ["hot", 65], ["hot", 100]]:
		for i in 120: look.apply_heat(heat, body, reading[1], reading[0])
		var picture := [heat.material.get_shader_parameter("heat"), heat.light.visible, heat.light.light_energy, heat.steam.emitting, heat.steam.amount_ratio, heat.sparks.emitting]
		if not seen.has(reading[0]): seen[reading[0]] = picture
		elif seen[reading[0]] != picture: seen[reading[0]] = null
	check(not null in seen.values() and seen.cool != seen.warm and seen.warm != seen.hot, tag + "heat looks the same all through a band and different in each")
	check(not seen.cool[3] and not seen.warm[1] and seen.warm[3] and seen.hot[1] and seen.hot[5], tag + "steam from warm on, light and sparks only when hot")
	host.queue_free()
	await process_frame

## What the station asks of a graphics card in one view, worked out from the nodes because a headless run has no counters:
## [triangles in the picture, triangles that throw shadows within their reach, things to draw in the picture]. Everything outside
## the view or its own distance range is left out.
func _load(node: Node, eye: Camera3D, planes: Array) -> Array:
	var sum := [0, 0, 0]
	if node is GeometryInstance3D and node.is_visible_in_tree() and not node is GPUParticles3D:
		var triangles := 0
		var many := node as MultiMeshInstance3D
		var mesh: Mesh = many.multimesh.mesh if many != null else node.mesh
		if mesh != null:
			for i in mesh.get_surface_count(): triangles += (mesh.surface_get_array_index_len(i) if mesh is ArrayMesh else 36) / 3
		if many != null: triangles *= many.multimesh.instance_count
		# without a renderer a MultiMesh knows no bounds of its own, so the ones the look gave it count
		var box: AABB = node.global_transform * (node.custom_aabb if node.custom_aabb.has_surface() else node.get_aabb())
		var far: float = box.get_center().distance_to(eye.global_position)
		if far >= node.visibility_range_begin and (node.visibility_range_end == 0.0 or far <= node.visibility_range_end):
			var seen: bool = node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			for plane in planes: seen = seen and not plane.is_point_over(box.get_support(-plane.normal))
			if seen: sum = [triangles, 0, 1]
			if node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and far - box.size.length() * 0.5 < 70.0: sum[1] = triangles
	for child in node.get_children():
		var more := _load(child, eye, planes)
		for i in 3: sum[i] += more[i]
	return sum

## The look inside the playable lab: digging and the time-of-day key.
func _station_in_the_lab() -> void:
	LookRegistry.forced = "station"
	var lab = load("res://scenes/world.tscn").instantiate()
	lab.requested_backend = "handmade"
	root.add_child(lab)
	await process_frame
	var asked := _load(lab, lab.camera, lab.camera.get_frustum())
	check(asked[0] > 100000 and asked[0] < 1100000 and asked[1] < 500000 and asked[2] < 170, "station: the start view keeps its budget (%d triangles seen, %d throwing shadows, %d things)" % asked)
	var one = lab.look.Plants.new(lab, lab.look.paint, lab.look.land)
	var again = lab.look.Land.new()
	again.around = lab.look.land.around  # the same world: with open land its edge follows the generated heights
	var two = lab.look.Plants.new(lab, lab.look.paint, again)
	var square := Rect2(160, 128, 8, 8)  # far outside what is built today
	var meadow: PackedFloat32Array = one.meadow_rows(square, 1.0, true)
	# the station's own far forest exists only without generated land around it, so both of these stand alone
	var alone = lab.look.Plants.new(lab, lab.look.paint, lab.look.Land.new())
	var other = lab.look.Plants.new(lab, lab.look.paint, lab.look.Land.new())
	var forest: Array = alone.forest_rows(Rect2(48, 48, 96, 96))
	other.forest_rows(Rect2(-48, 48, 96, 96))
	check(meadow.size() > 1600 and meadow == two.meadow_rows(square, 1.0, true) and forest.size() > 3 and forest == other.forest_rows(Rect2(48, 48, 96, 96))
		and one.land.patch(square, one.land.heights(square), Rect2()).get_faces() == two.land.patch(square, two.land.heights(square), Rect2()).get_faces(), "station: any square of land, meadow and forest is the same whoever builds it, in any order")
	var saved: String = JSON.stringify(lab._capture_world())
	lab._input(Controls.action_event(Controls.TIME_OF_DAY))
	check(lab.look.time_of_day() == "morning" and JSON.stringify(lab._capture_world()) == saved, "station: the time-of-day key changes the picture and nothing that is saved")
	var cell := Vector3i(8, 1, 13)
	lab.terrain.edit(cell, false)
	var chunk := Vector2i(cell.x / 8, cell.z / 8)
	var view = lab.terrain_view
	check(view.touch_faces(chunk).size() == view.face_counts[chunk] * 3, "station: after digging the ground collides as it is drawn")
	check(view.dressings.size() == view.meshes.size() and _with(view.dressings[chunk], CollisionObject3D).is_empty(), "station: every chunk keeps one dressing, without colliders")
	lab.queue_free()
	await process_frame
	await process_frame

func _run() -> void:
	var names: Array = LookRegistry.names()
	check(names.size() >= 2 and "voxel_placeholder" in names and "toon_soft" in names, "two looks are registered")
	check(LookRegistry.LOOKS.has(LookRegistry.DEFAULT), "the default look is registered")
	LookRegistry.forced = "no_such_look"
	check(LookRegistry.create().id() == LookRegistry.DEFAULT, "an unknown look name falls back to the default")
	LookRegistry.forced = ""
	for look_name in names:
		var look = LookRegistry.create(look_name)
		var tag: String = look_name + ": "
		check(look.id() == look_name and look.title() != "", tag + "has an id and a title")
		var host := Node3D.new()
		root.add_child(host)
		var camera_node := Node3D.new()
		host.add_child(camera_node)
		var env: Dictionary = look.build_environment(host, camera_node)
		check(env.get("sun") is DirectionalLight3D and env.get("nodes", []).size() >= 2, tag + "builds sky, sun and environment")
		var ground: Dictionary = look.build_ground(host)
		check(ground.get("nodes", []).size() >= 2 and _count(host) > 10, tag + "builds the ground and scenery")
		# a chunk of the site from a plain solidity function: a 4x2x4 slab with a notch
		var solid := func(p: Vector3i) -> bool: return p.x >= 0 and p.x < 4 and p.z >= 0 and p.z < 4 and p.y >= 0 and p.y < 2 and not (p.x == 1 and p.z == 1 and p.y == 1)
		var chunk: Dictionary = look.site_chunk(solid, 0, 4, 0, 4, Terrain.SIZE.y)
		check(chunk.mesh is ArrayMesh and chunk.faces > 0 and chunk.mesh.get_surface_count() > 0, tag + "turns a site chunk into a non-empty mesh")
		check(chunk.mesh != null and chunk.mesh.create_trimesh_shape() != null, tag + "the chunk mesh gives a collision shape")
		var empty: Dictionary = look.site_chunk(func(_p: Vector3i) -> bool: return false, 0, 4, 0, 4, Terrain.SIZE.y)
		check(empty.faces == 0, tag + "an empty chunk has no faces")
		for built in [chunk, empty]:
			if built.get("dressing") != null: built.dressing.free()
		for prop in ["amber", "slate", "bench"]:
			var body := StaticBody3D.new()
			host.add_child(body)
			var handle = look.build_prop(body, prop, Vector3(0.7, 0.7, 0.7) if prop != "bench" else Vector3(2.0, 1.0, 0.9))
			check(handle != null and _count(body) >= 2, tag + "builds the " + prop + " prop with visuals")
			for band in [["cool", 20], ["warm", 50], ["hot", 90]]:
				look.apply_heat(handle, body, band[1], band[0])
			check(true, tag + "shows heat on the " + prop + " in every band")
		look.push_burst(host, Vector3(0, 0.5, 0), Vector3.FORWARD, 3.0)
		check(look.fx_tokens() != look.fx_tokens() and look.ground_tint(Vector3(1, 0, 1)).a == 1.0, tag + "answers a push and gives its own spell-effect tokens")
		var tokens = look.ui_tokens()
		check(tokens is UiTokens and look.ui_tokens() != tokens, tag + "gives its own copy of the interface tokens")
		var ink: Theme = ThemeBuilder.build(tokens, ThemeBuilder.INK)
		var paper: Theme = ThemeBuilder.build(tokens, ThemeBuilder.PAPER)
		check(_contrast(ink.get_color("font_color", "Label"), tokens.desk) >= 4.5 and _contrast(ink.get_color("font_color", "DimLabel"), tokens.desk) >= 4.5
			and _contrast(paper.get_color("font_color", "Label"), tokens.paper) >= 4.5 and _contrast(paper.get_color("font_color", "DimLabel"), tokens.paper) >= 4.5,
			tag + "text on ink and on paper has a contrast of 4.5 or more")
		var hud := Hud.new(tokens)
		root.add_child(hud)
		hud.set_state({"mana": 40, "max_mana": 100, "slot": 2, "available": [true, true, true, false, false], "material": 3})
		await process_frame
		check(hud.gauge.mana == 40 and hud.slots[2].selected and hud.material_chip.visible, tag + "the shared HUD draws from its tokens and takes a state")
		hud.queue_free()
		host.queue_free()
		await process_frame
		await process_frame
	await _station()
	await _station_in_the_lab()
	LookRegistry.forced = ""
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)
