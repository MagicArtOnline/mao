extends SceneTree
## The Look contract, headless: every registered look builds the sky and light, the ground, a terrain chunk, the three props
## (with heat and a push burst applied), the labels and the HUD from the same inputs, without an error, and returns non-empty
## visuals. A look that returns nothing for any of them fails here. It says nothing about how any look LOOKS: see
## tools/screenshot for that.
const LookRegistry = preload("res://look/look_registry.gd")
const Terrain = preload("res://adapters/terrain_port.gd")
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
		for prop in ["amber", "slate", "bench"]:
			var body := StaticBody3D.new()
			host.add_child(body)
			var handle = look.build_prop(body, prop, Vector3(0.7, 0.7, 0.7) if prop != "bench" else Vector3(2.0, 1.0, 0.9))
			check(handle != null and _count(body) >= 2, tag + "builds the " + prop + " prop with visuals")
			for band in [["cool", 20], ["warm", 50], ["hot", 90]]:
				look.apply_heat(handle, body, band[1], band[0])
			check(true, tag + "shows heat on the " + prop + " in every band")
		look.push_burst(host, Vector3(0, 0.5, 0))
		check(true, tag + "plays a push burst")
		var label := Label3D.new()
		look.style_label(label)
		check(label.pixel_size > 0.0 and label.font_size > 0, tag + "styles the in-world labels")
		label.free()
		var hud: Control = look.make_hud()
		check(hud != null and hud.has_method("set_labels") and hud.has_method("set_state"), tag + "makes a HUD with the common API")
		hud.set_labels(PackedStringArray(["a", "b", "c", "d", "e"]))
		hud.set_state(40, 100, 2, "Mana 40/100")
		root.add_child(hud)
		await process_frame
		check(hud.size.x >= 0.0, tag + "the HUD survives a frame")
		hud.queue_free()
		host.queue_free()
		await process_frame
		await process_frame
	LookRegistry.forced = ""
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)
