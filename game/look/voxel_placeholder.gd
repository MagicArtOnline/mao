extends "res://look/look.gd"
## Look #1: a blocky stand-in. PLACEHOLDER: procedural pixel-art textures drawn in code (no files, no downloads, nobody
## else's art), textured cubes with face shading and corner AO, a decorative blocky landscape, voxel props, a blocky sun and
## clouds, and square-cornered interface tokens. It is a temporary look the owner accepted for now, not an art direction.
const Tex = preload("res://look/voxel/block_textures.gd")
const Mesher = preload("res://look/voxel/voxel_mesher.gd")
const Scenery = preload("res://look/voxel/scenery.gd")
const SkyRig = preload("res://look/voxel/sky.gd")
const Props = preload("res://look/voxel/props.gd")

func id() -> String: return "voxel_placeholder"
func title() -> String: return "Voxel placeholder (blocky, procedural pixel textures)"

func build_environment(host: Node3D, camera_node: Node3D) -> Dictionary:
	var environment := WorldEnvironment.new()
	environment.environment = SkyRig.environment()
	host.add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -38, 0)
	sun.light_color = Color("#fff1d6")
	sun.light_energy = 0.8
	sun.shadow_enabled = true
	sun.shadow_blur = 1.6
	sun.directional_shadow_max_distance = 70.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	host.add_child(sun)
	var rig := SkyRig.new()
	rig.name = "sky"
	host.add_child(rig)
	rig.build(sun, camera_node)
	return {"sun": sun, "nodes": [environment, sun, rig]}

func build_ground(host: Node3D) -> Dictionary:
	var plaza := _plaza()
	host.add_child(plaza)
	var scenery := Scenery.new()
	scenery.name = "scenery"
	host.add_child(scenery)
	scenery.build()
	return {"nodes": [plaza, scenery], "stats": scenery.stats}

## The lab floor as one layer of blocks (stone and gravel in a checker), one mesh.
func _plaza() -> MeshInstance3D:
	var surface := Mesher.Surface.new()
	var solid := func(_p: Vector3i) -> bool: return false
	for x in range(-8, 8):
		for z in range(-2, 6):
			var tile: int = Tex.STONE if (x + z) % 2 == 0 else Tex.GRAVEL
			Mesher.add_block_face(surface, Vector3i(x, -1, z), Vector3i.UP, tile, solid)
			if x == -8: Mesher.add_block_face(surface, Vector3i(x, -1, z), Vector3i.LEFT, Tex.STONE, solid)
			if x == 7: Mesher.add_block_face(surface, Vector3i(x, -1, z), Vector3i.RIGHT, Tex.STONE, solid)
			if z == 5: Mesher.add_block_face(surface, Vector3i(x, -1, z), Vector3i.BACK, Tex.STONE, solid)
	var mesh := ArrayMesh.new()
	surface.commit_into(mesh, Tex.block_material())
	var instance := MeshInstance3D.new()
	instance.name = "plaza"
	instance.mesh = mesh
	return instance

## Which block a face shows: the lowest layer is the locked dark foundation; the exposed top is grass (gravel on the high
## ridge); up to three below it is dirt; deeper is stone.
func _tile(solid: Callable, cell: Vector3i, direction: Vector3i) -> int:
	if cell.y == 0: return Tex.SLATE_DARK
	var depth := 0
	while depth < 4 and solid.call(cell + Vector3i(0, depth + 1, 0)): depth += 1
	if depth == 0:
		if cell.y >= 4: return Tex.GRAVEL if direction == Vector3i.UP else Tex.STONE
		if direction == Vector3i.UP: return Tex.GRASS_TOP
		return Tex.DIRT if direction == Vector3i.DOWN else Tex.GRASS_SIDE
	return Tex.DIRT if depth <= 3 else Tex.STONE

func site_chunk(solid: Callable, x0: int, x1: int, z0: int, z1: int, size_y: int, _original: Callable = Callable()) -> Dictionary:
	var surface := Mesher.Surface.new()
	var faces := 0
	for x in range(x0, x1):
		for z in range(z0, z1):
			for y in range(size_y):
				var cell := Vector3i(x, y, z)
				if not solid.call(cell): continue
				for direction in [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.UP, Vector3i.DOWN, Vector3i.FORWARD, Vector3i.BACK]:
					if solid.call(cell + direction): continue
					Mesher.add_block_face(surface, cell, direction, _tile(solid, cell, direction), solid)
					faces += 1
	if faces == 0: return {"mesh": null, "faces": 0}
	var mesh := ArrayMesh.new()
	surface.commit_into(mesh, Tex.block_material())
	return {"mesh": mesh, "faces": faces}

func build_prop(body: Node3D, prop_id: String, size: Vector3) -> Object:
	var material := Props.attach(body, prop_id, size) if prop_id in ["amber", "slate", "bench"] else Props.attach_plain(body, size)
	if prop_id != "bench":
		body.add_child(Props.make_rising("ember"))
		body.add_child(Props.make_rising("steam"))
	return material

func apply_heat(handle: Object, body: Node3D, temperature: int, band: String) -> void:
	var hot: float = clampf((temperature - 20.0) / 70.0, 0, 1)
	var material: StandardMaterial3D = handle
	material.emission_enabled = hot > 0.0
	material.emission = Color.WHITE
	material.emission_energy_multiplier = hot * 0.55
	if body.has_node("ember"): body.get_node("ember").emitting = band == "hot"
	if body.has_node("steam"): body.get_node("steam").emitting = band == "warm"

func fx_tokens() -> FxTokens:
	var fx := FxTokens.new()
	fx.dust = Color("#d8c79a")
	return fx

## The shared journal interface with square corners, heavier lines and coarse grain, like the blocks.
func ui_tokens() -> UiTokens:
	var tokens := UiTokens.new()
	tokens.radius = 0
	tokens.line_width = 2.0
	tokens.grain_size = 4
	return tokens
