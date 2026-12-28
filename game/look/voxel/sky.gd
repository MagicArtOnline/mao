extends Node3D
## PLACEHOLDER LOOK. A day-colour sky: gradient sky and light fog (set up by environment()), a blocky sun that stays at
## the same place in the view, and pixelated clouds drifting. No day/night cycle. Presentation only.
const Tex = preload("res://look/voxel/block_textures.gd")
const Mesher = preload("res://look/voxel/voxel_mesher.gd")
const CLOUD_HEIGHT := 46.0
const CLOUD_CELL := 6.0
const PERIOD := 20
const DRIFT := 1.6
var follow: Node3D
var clouds: Node3D
var sun_quad: MeshInstance3D
var sun_dir := Vector3.UP

static func environment() -> Environment:
	var env := Environment.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#4f8fd6")
	sky_material.sky_horizon_color = Color("#bfe3f5")
	sky_material.ground_horizon_color = Color("#bfe3f5")
	sky_material.ground_bottom_color = Color("#8ab0c2")
	sky_material.sun_angle_max = 0.0
	var sky := Sky.new()
	sky.sky_material = sky_material
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#a9c4e0")
	env.ambient_light_energy = 0.42
	env.fog_enabled = true
	env.fog_light_color = Color("#c4e3f2")
	env.fog_density = 0.007
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	return env

## sun_light: the DirectionalLight3D; the quad is placed on the line the light comes from. camera_node: what to follow.
func build(sun_light: DirectionalLight3D, camera_node: Node3D) -> void:
	follow = camera_node
	var rect := Tex.uv_rect(Tex.SUN)
	var quad := QuadMesh.new()
	quad.size = Vector2(46, 46)
	sun_quad = MeshInstance3D.new()
	sun_quad.mesh = quad
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = Tex.atlas()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.uv1_scale = Vector3(rect.size.x, rect.size.y, 1)
	m.uv1_offset = Vector3(rect.position.x, rect.position.y, 0)
	m.fog_enabled = false
	sun_quad.material_override = m
	sun_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sun_quad)
	sun_dir = sun_light.global_basis.z.normalized()
	# QuadMesh faces +Z; look_at points -Z, so aim away from the viewer to show the front.
	sun_quad.look_at_from_position(sun_dir * 700.0, sun_dir * 1400.0, Vector3.UP)
	_build_clouds()

func _build_clouds() -> void:
	clouds = Node3D.new()
	add_child(clouds)
	var surface := Mesher.Surface.new()
	var none := func(_p: Vector3i) -> bool: return false
	var count := 0
	var dirs := [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.UP, Vector3i.DOWN, Vector3i.BACK, Vector3i.FORWARD]
	var cells := {}
	for ix in range(-PERIOD, PERIOD):
		for iz in range(-PERIOD, PERIOD):
			var px := posmod(ix, PERIOD)
			var pz := posmod(iz, PERIOD)
			var n: int = (px * 374761393) ^ (pz * 668265263) ^ 977
			n = (n ^ (n >> 13)) * 1274126177
			n = n ^ (n >> 16)
			if float(n & 0xFFFF) / 65535.0 < 0.3: cells[Vector3i(ix, 0, iz)] = true
	var solid := func(p: Vector3i) -> bool: return cells.has(p)
	for c in cells:
		for dir in dirs:
			if cells.has(c + dir): continue
			Mesher.add_block_face(surface, c, dir, Tex.CLOUD, none, Vector3.ZERO, CLOUD_CELL, Color(1, 1, 1))
			count += 1
	var mesh := ArrayMesh.new()
	var material := StandardMaterial3D.new()
	material.albedo_texture = Tex.atlas()
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material.vertex_color_use_as_albedo = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.fog_enabled = false
	surface.commit_into(mesh, material)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.extra_cull_margin = 400.0
	clouds.add_child(instance)
	clouds.position.y = CLOUD_HEIGHT

func _process(delta: float) -> void:
	if follow != null and sun_quad != null:
		# The sun keeps its place in the view; clouds are in the world and drift, wrapping by one pattern period.
		sun_quad.global_position = follow.global_position + sun_dir * 700.0
	if clouds != null:
		clouds.position.x += delta * DRIFT
		if clouds.position.x > PERIOD * CLOUD_CELL: clouds.position.x -= PERIOD * CLOUD_CELL
