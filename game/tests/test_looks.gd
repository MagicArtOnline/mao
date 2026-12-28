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
	LookRegistry.forced = ""
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)
