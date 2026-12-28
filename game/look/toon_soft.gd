extends "res://look/look.gd"
## Look #2: a soft, stylised, pastel look, the direction the owner wants in the long run, as far as procedural code goes.
## Smooth rolling ground with colour gradients, a banded (cel) shader with a soft rim light and inverted-hull outlines,
## rounded props, puffy trees, little flowers and grass tufts that sway, a gradient sky with a glowing sun and puffy
## clouds, soft glowing motes for magic, plum-tinted interface tokens. No downloaded asset, no texture file: everything is drawn in code.
## It is NOT finished art: real painted textures, authored characters and animation are beyond what code can make.
const Mesher = preload("res://look/voxel/voxel_mesher.gd")
const Scenery = preload("res://look/voxel/scenery.gd")
const Rig = preload("res://look/toon/toon_rig.gd")
const TOON_SHADER = preload("res://look/toon/toon.gdshader")
const OUTLINE_SHADER = preload("res://look/toon/outline.gdshader")
const FLORA_SHADER = preload("res://look/toon/flora.gdshader")
const CHUNK := 16
const HOLE := Rect2i(-8, -18, 16, 24)
const AREA := Rect2i(-64, -80, 128, 112)
const POND_CENTER := Vector2(24, 14)
const POND_RADIUS := 7.0
static var _toon_cache := {}

func id() -> String: return "toon_soft"
func title() -> String: return "Toon soft (pastel, cel-shaded, outlined; procedural)"

# ------------------------------------------------------------------ materials

func _outline(width: float = 0.022, color: Color = Color("#5d4566")) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = OUTLINE_SHADER
	m.set_shader_parameter("width", width)
	m.set_shader_parameter("outline_color", color)
	return m

func _toon(tint: Color = Color.WHITE, outlined: bool = true, width: float = 0.022, bands: float = 3.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = TOON_SHADER
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("bands", bands)
	if outlined: m.next_pass = _outline(width)
	return m

# ------------------------------------------------------------------ sky and light

func build_environment(host: Node3D, camera_node: Node3D) -> Dictionary:
	var env := Environment.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#79b4f0")
	sky_material.sky_horizon_color = Color("#fde7d6")
	sky_material.ground_horizon_color = Color("#fde7d6")
	sky_material.ground_bottom_color = Color("#d6dcf2")
	sky_material.sky_curve = 0.22
	sky_material.sun_angle_max = 32.0
	sky_material.sun_curve = 0.12
	var sky := Sky.new()
	sky.sky_material = sky_material
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#ddd5ec")
	env.ambient_light_energy = 0.45
	env.fog_enabled = true
	env.fog_light_color = Color("#f6dfd6")
	env.fog_density = 0.006
	env.fog_sky_affect = 0.15
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = false
	env.glow_intensity = 0.5
	env.glow_bloom = 0.08
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.04
	var environment := WorldEnvironment.new()
	environment.environment = env
	host.add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -40, 0)
	sun.light_color = Color("#ffe9c9")
	sun.light_energy = 0.55
	sun.shadow_enabled = true
	sun.shadow_blur = 2.2
	sun.directional_shadow_max_distance = 70.0
	host.add_child(sun)
	var rig := Rig.new()
	rig.name = "sky_rig"
	host.add_child(rig)
	rig.clouds = _clouds()
	rig.add_child(rig.clouds)
	return {"sun": sun, "nodes": [environment, sun, rig]}

func _clouds() -> Node3D:
	var holder := Node3D.new()
	holder.name = "clouds"
	holder.position.y = 48.0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 10
	sphere.rings = 5
	mm.mesh = sphere
	var transforms: Array = []
	for i in 26:
		var cx := (Scenery._hash(i, 3, 101) - 0.5) * 220.0
		var cz := (Scenery._hash(i, 5, 102) - 0.5) * 220.0
		var puffs := 3 + int(Scenery._hash(i, 7, 103) * 3.0)
		for k in puffs:
			var r := 4.0 + Scenery._hash(i, k, 104) * 4.0
			var at := Vector3(cx + (k - puffs / 2.0) * 5.0, Scenery._hash(i, k, 105) * 2.0, cz + (Scenery._hash(i, k, 106) - 0.5) * 4.0)
			transforms.append(Transform3D(Basis.from_scale(Vector3(r * 1.3, r * 0.65, r)), at))
	mm.instance_count = transforms.size()
	for i in transforms.size(): mm.set_instance_transform(i, transforms[i])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = mm
	var material := _toon(Color("#ffffff"), false, 0.0, 2.0)
	material.set_shader_parameter("rim_amount", 0.0)
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.extra_cull_margin = 300.0
	# The paint of a cloud is vertex colour: give the sphere a white colour array.
	var arrays: Array = sphere.get_mesh_arrays()
	var colors := PackedColorArray()
	colors.resize(arrays[Mesh.ARRAY_VERTEX].size())
	colors.fill(Color("#fff7f2"))
	arrays[Mesh.ARRAY_COLOR] = colors
	var painted := ArrayMesh.new()
	painted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mm.mesh = painted
	holder.add_child(instance)
	return holder

# ------------------------------------------------------------------ ground

static func _height(x: float, z: float) -> float:
	var dx := maxf(maxf(HOLE.position.x - x, x - HOLE.end.x), 0.0)
	var dz := maxf(maxf(HOLE.position.y - z, z - HOLE.end.y), 0.0)
	var d := Vector2(dx, dz).length()
	var amp := clampf((d - 2.0) / 14.0, 0.0, 1.0)
	amp = amp * amp * (3.0 - 2.0 * amp)
	var n := Scenery._value_noise(x, z, 16.0, 1) * 0.7 + Scenery._value_noise(x, z, 6.0, 2) * 0.3
	var h := (n - 0.42) * 15.0 * amp
	var pond := Vector2(x, z).distance_to(POND_CENTER)
	var basin := 1.0 - smoothstep(POND_RADIUS - 2.0, POND_RADIUS + 3.0, pond)
	return lerpf(h, -1.5, basin)

static func _ground_color(x: float, z: float, h: float, slope: float) -> Color:
	var n := Scenery._value_noise(x, z, 9.0, 7)
	var grass := Color("#8fd08a").lerp(Color("#c9e79a"), n)
	grass = grass.lerp(Color("#e6efae"), clampf(h / 9.0, 0.0, 1.0) * 0.6)
	var pond := Vector2(x, z).distance_to(POND_CENTER)
	if pond < POND_RADIUS + 1.8: grass = grass.lerp(Color("#f3e4b4"), 1.0 - smoothstep(POND_RADIUS - 0.5, POND_RADIUS + 1.8, pond))
	return grass.lerp(Color("#d9b48f"), clampf((slope - 0.5) * 1.4, 0.0, 0.7))

func build_ground(host: Node3D) -> Dictionary:
	var nodes: Array = []
	nodes.append(_plaza(host))
	var stats := {"chunks": 0, "triangles": 0, "trees": 0, "flowers": 0}
	var material := _toon(Color.WHITE, false)
	material.set_shader_parameter("rim_amount", 0.08)
	for cx in range(AREA.position.x, AREA.end.x, CHUNK):
		for cz in range(AREA.position.y, AREA.end.y, CHUNK):
			var mesh := _ground_chunk(cx, cz)
			if mesh == null: continue
			var instance := MeshInstance3D.new()
			instance.mesh = mesh
			instance.material_override = material
			host.add_child(instance)
			var body := StaticBody3D.new()
			var shape := CollisionShape3D.new()
			shape.shape = mesh.create_trimesh_shape()
			body.add_child(shape)
			host.add_child(body)
			nodes.append(instance)
			stats.chunks += 1
			stats.triangles += mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() / 3
	nodes.append(_water(host))
	nodes.append_array(_flora(host, stats))
	return {"nodes": nodes, "stats": stats}

func _ground_chunk(cx: int, cz: int) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var index := {}
	for x in range(cx, cx + CHUNK + 1):
		for z in range(cz, cz + CHUNK + 1):
			var h := _height(x, z)
			var e := 0.5
			var nrm := Vector3(_height(x - e, z) - _height(x + e, z), 2.0 * e, _height(x, z - e) - _height(x, z + e)).normalized()
			index[Vector2i(x, z)] = verts.size()
			verts.append(Vector3(x, h, z))
			normals.append(nrm)
			colors.append(_ground_color(x, z, h, 1.0 - nrm.y))
	for x in range(cx, cx + CHUNK):
		for z in range(cz, cz + CHUNK):
			if HOLE.has_point(Vector2i(x, z)): continue
			var a: int = index[Vector2i(x, z)]
			var b: int = index[Vector2i(x + 1, z)]
			var c: int = index[Vector2i(x + 1, z + 1)]
			var d: int = index[Vector2i(x, z + 1)]
			# clockwise seen from above (Godot front faces)
			indices.append_array(PackedInt32Array([a, b, c, a, c, d]))
	if indices.is_empty(): return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _water(host: Node3D) -> Node3D:
	var disc := CylinderMesh.new()
	disc.top_radius = POND_RADIUS + 0.5
	disc.bottom_radius = POND_RADIUS + 0.5
	disc.height = 0.05
	disc.radial_segments = 40
	disc.rings = 1
	var arrays: Array = disc.get_mesh_arrays()
	var colors := PackedColorArray()
	colors.resize(arrays[Mesh.ARRAY_VERTEX].size())
	colors.fill(Color("#8fd0f0"))
	arrays[Mesh.ARRAY_COLOR] = colors
	var painted := ArrayMesh.new()
	painted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var instance := MeshInstance3D.new()
	instance.name = "pond"
	instance.mesh = painted
	var material := _toon(Color.WHITE, false)
	material.set_shader_parameter("alpha", 0.72)
	material.set_shader_parameter("rim_amount", 0.5)
	instance.material_override = material
	instance.position = Vector3(POND_CENTER.x, -0.75, POND_CENTER.y)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(instance)
	return instance

## The lab floor: soft cream and peach tiles with small gaps, one mesh.
func _plaza(host: Node3D) -> MeshInstance3D:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var inset := 0.04
	for x in range(-8, 8):
		for z in range(-2, 6):
			var base := verts.size()
			for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				verts.append(Vector3(x + inset + corner.x * (1.0 - 2.0 * inset), -0.005, z + inset + corner.y * (1.0 - 2.0 * inset)))
				normals.append(Vector3.UP)
				colors.append(Color("#fff0cf") if (x + z) % 2 == 0 else Color("#ffddc2"))
			indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
	# a darker base slab under the tiles shows through the gaps
	var base := verts.size()
	for corner in [Vector2(-8, -2), Vector2(8, -2), Vector2(8, 6), Vector2(-8, 6)]:
		verts.append(Vector3(corner.x, -0.03, corner.y))
		normals.append(Vector3.UP)
		colors.append(Color("#d9b9b0"))
	indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var instance := MeshInstance3D.new()
	instance.name = "plaza"
	instance.mesh = mesh
	instance.material_override = _toon(Color.WHITE, false)
	host.add_child(instance)
	return instance

func _painted(source: Mesh, color: Color, top: Color = Color(0, 0, 0, 0)) -> ArrayMesh:
	var arrays: Array = source.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors := PackedColorArray()
	colors.resize(verts.size())
	var low := 1e9
	var high := -1e9
	for v in verts:
		low = minf(low, v.y)
		high = maxf(high, v.y)
	for i in verts.size():
		var t := inverse_lerp(low, high, verts[i].y)
		colors[i] = color.darkened(0.12).lerp(top if top.a > 0.0 else color.lightened(0.14), t)
	arrays[Mesh.ARRAY_COLOR] = colors
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out

func _flora(host: Node3D, stats: Dictionary) -> Array:
	var made: Array = []
	var trunk_mesh := _painted(_cylinder(0.14, 0.2, 1.7), Color("#b98962"), Color("#c99a72"))
	var puff_mesh := _painted(_sphere(1.0, 10, 6), Color("#7fc77f"), Color("#b6e59a"))
	var trunks: Array = []
	var puffs: Array = []
	for gx in range(AREA.position.x + 4, AREA.end.x - 4, 10):
		for gz in range(AREA.position.y + 4, AREA.end.y - 4, 10):
			if Scenery._hash(gx, gz, 10) < 0.42: continue
			var x := float(gx) + Scenery._hash(gx, gz, 11) * 5.0
			var z := float(gz) + Scenery._hash(gx, gz, 12) * 5.0
			if HOLE.grow(4).has_point(Vector2i(int(x), int(z))) or Vector2(x, z).distance_to(POND_CENTER) < POND_RADIUS + 4.0: continue
			var h := _height(x, z)
			if h < 0.0 or h > 6.0: continue
			var scale := 0.9 + Scenery._hash(gx, gz, 13) * 0.7
			trunks.append(Transform3D(Basis.from_scale(Vector3(scale, scale, scale)), Vector3(x, h + 0.85 * scale, z)))
			for k in 3:
				var r := (1.05 + Scenery._hash(gx, gz, 20 + k) * 0.45) * scale
				var at := Vector3(x + (k - 1) * 0.75 * scale, h + (2.0 + (0.5 if k == 1 else 0.0)) * scale, z + (Scenery._hash(gx, gz, 30 + k) - 0.5) * 0.9 * scale)
				puffs.append(Transform3D(Basis.from_scale(Vector3(r, r * 0.92, r)), at))
			stats.trees += 1
	made.append(_multi(host, trunk_mesh, trunks, _toon(Color.WHITE, true, 0.03), "trunks"))
	made.append(_multi(host, puff_mesh, puffs, _toon(Color.WHITE, true, 0.05), "canopies"))
	# flowers and tufts
	var flower_transforms: Array = []
	var flower_colors: Array = []
	var tuft_transforms: Array = []
	var palette := [Color("#ff9db8"), Color("#ffe27a"), Color("#c7a6ff"), Color("#ffffff"), Color("#ffb27a")]
	for x in range(AREA.position.x, AREA.end.x, 3):
		for z in range(AREA.position.y, AREA.end.y, 3):
			var r := Scenery._hash(x, z, 40)
			if r < 0.55: continue
			var px := x + Scenery._hash(x, z, 41) * 2.0
			var pz := z + Scenery._hash(x, z, 42) * 2.0
			if HOLE.grow(1).has_point(Vector2i(int(px), int(pz))) or Vector2(px, pz).distance_to(POND_CENTER) < POND_RADIUS + 1.0: continue
			var h := _height(px, pz)
			if h < -0.2 or h > 7.0: continue
			var s := 0.7 + Scenery._hash(x, z, 43) * 0.6
			var t := Transform3D(Basis(Vector3.UP, Scenery._hash(x, z, 44) * 3.14).scaled(Vector3(s, s, s)), Vector3(px, h, pz))
			if r > 0.93:
				flower_transforms.append(t)
				flower_colors.append(palette[int(Scenery._hash(x, z, 45) * palette.size()) % palette.size()])
			else:
				tuft_transforms.append(t)
	stats.flowers = flower_transforms.size()
	made.append(_flora_multi(host, _cross_quad(0.55, 0.7), _flower_texture(), flower_transforms, flower_colors, "flowers"))
	made.append(_flora_multi(host, _cross_quad(0.7, 0.55), _tuft_texture(), tuft_transforms, [], "tufts"))
	return made

func _multi(host: Node3D, mesh: Mesh, transforms: Array, material: Material, node_name: String) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size(): mm.set_instance_transform(i, transforms[i])
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = mm
	instance.material_override = material
	host.add_child(instance)
	return instance

func _flora_multi(host: Node3D, mesh: Mesh, texture: Texture2D, transforms: Array, colors: Array, node_name: String) -> MultiMeshInstance3D:
	var material := ShaderMaterial.new()
	material.shader = FLORA_SHADER
	material.set_shader_parameter("tex", texture)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_color(i, colors[i] if i < colors.size() else Color.WHITE)
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = mm
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(instance)
	return instance

static func _cross_quad(width: float, height: float) -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for axis in [Vector3(1, 0, 0), Vector3(0, 0, 1)]:
		var base := verts.size()
		verts.append_array(PackedVector3Array([-axis * width / 2.0, axis * width / 2.0, axis * width / 2.0 + Vector3.UP * height, -axis * width / 2.0 + Vector3.UP * height]))
		uvs.append_array(PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]))
		for k in 4: normals.append(Vector3.UP)
		indices.append_array(PackedInt32Array([base, base + 2, base + 1, base, base + 3, base + 2]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

static func _flower_texture() -> ImageTexture:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(14, 32):
		for x in range(15, 17): img.set_pixel(x, y, Color("#7fc77f"))
	for y in range(20, 26): img.set_pixel(18, y, Color("#7fc77f"))
	for y in 14:
		for x in 32:
			var d := Vector2(x - 15.5, y - 7.5)
			var ang := atan2(d.y, d.x)
			var petal := 6.5 + 2.5 * cos(ang * 5.0)
			if d.length() < petal: img.set_pixel(x, y, Color.WHITE)
			if d.length() < 2.6: img.set_pixel(x, y, Color("#ffd75e"))
	return ImageTexture.create_from_image(img)

static func _tuft_texture() -> ImageTexture:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for blade in 5:
		var cx := 6.0 + blade * 5.0
		var lean := (blade - 2) * 1.6
		var tall := 20 + (blade % 3) * 4
		for y in tall:
			var t := float(y) / tall
			var x := cx + lean * t * t * 3.0
			var w := (1.0 - t) * 1.8 + 0.4
			for dx in range(-2, 3):
				if absf(dx) <= w: img.set_pixel(clampi(int(x) + dx, 0, 31), 31 - y, Color("#8fd08a").lerp(Color("#c4eb9a"), t))
	return ImageTexture.create_from_image(img)

# ------------------------------------------------------------------ the editable site

func site_chunk(solid: Callable, x0: int, x1: int, z0: int, z1: int, size_y: int, _original: Callable = Callable()) -> Dictionary:
	var surface := Mesher.Surface.new()
	var faces := 0
	for x in range(x0, x1):
		for z in range(z0, z1):
			for y in range(size_y):
				var cell := Vector3i(x, y, z)
				if not solid.call(cell): continue
				var depth := 0
				while depth < 4 and solid.call(cell + Vector3i(0, depth + 1, 0)): depth += 1
				for direction in [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.UP, Vector3i.DOWN, Vector3i.FORWARD, Vector3i.BACK]:
					if solid.call(cell + direction): continue
					Mesher.add_block_face(surface, cell, direction, 0, solid, Vector3.ZERO, 1.0, _site_color(cell, direction, depth))
					faces += 1
	if faces == 0: return {"mesh": null, "faces": 0}
	# Soft shading: bend every normal toward the sky so the cel bands read as rounded, not as box faces.
	for i in surface.normals.size(): surface.normals[i] = (surface.normals[i] + Vector3.UP * 0.8).normalized()
	var mesh := ArrayMesh.new()
	var material := _toon(Color.WHITE, true, 0.018)
	surface.commit_into(mesh, material)
	return {"mesh": mesh, "faces": faces}

func _site_color(cell: Vector3i, direction: Vector3i, depth: int) -> Color:
	var jitter := 0.9 + Scenery._hash(cell.x, cell.y * 7 + cell.z, 55) * 0.16 + float(cell.y) * 0.015
	var c: Color
	if cell.y == 0: c = Color("#9d94bd")
	elif depth == 0 and direction == Vector3i.UP: c = Color("#e6efae") if cell.y >= 4 else Color("#7fcf7a")
	elif depth == 0: c = Color("#e8c9a0") if cell.y >= 4 else Color("#cf9f72")
	elif depth <= 3: c = Color("#c4936a")
	else: c = Color("#b9b2cf")
	return Color(c.r * jitter, c.g * jitter, c.b * jitter)

# ------------------------------------------------------------------ props

static func _sphere(radius: float, segments: int, rings: int) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = segments
	s.rings = rings
	return s

static func _cylinder(top: float, bottom: float, height: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = height
	c.radial_segments = 10
	c.rings = 1
	return c

func _stone_mesh(prop_id: String, size: Vector3) -> ArrayMesh:
	var smooth := prop_id == "amber"
	var source := _sphere(0.5, 20 if smooth else 8, 12 if smooth else 5)
	var arrays: Array = source.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors := PackedColorArray()
	colors.resize(verts.size())
	var base := Color("#e39a58") if smooth else Color("#7d98cf")
	var top := Color("#f5c088") if smooth else Color("#a7bbe6")
	for i in verts.size():
		var v := verts[i]
		var bump := 1.0 + (Scenery._hash(roundi(v.x * 40.0), roundi(v.y * 40.0), roundi(v.z * 40.0) + (1 if smooth else 2)) - 0.5) * (0.07 if smooth else 0.12)
		v *= bump
		v = Vector3(v.x * size.x / 1.0, v.y * (size.y / 1.0) * (0.95 if smooth else 1.0), v.z * size.z / 1.0)
		if v.y < -size.y * 0.5 * 0.78: v.y = -size.y * 0.5 * 0.78
		verts[i] = v
		colors[i] = base.darkened(0.1).lerp(top, clampf(v.y / size.y + 0.5, 0.0, 1.0))
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _part(parent: Node3D, mesh: Mesh, material: Material, at: Vector3, part_name: String = "part") -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = part_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	parent.add_child(instance)
	return instance

func build_prop(body: Node3D, prop_id: String, size: Vector3) -> Object:
	if prop_id == "bench":
		var wood := _toon(Color.WHITE, true, 0.02)
		var slab := BoxMesh.new()
		slab.size = Vector3(size.x, 0.2, size.z)
		_part(body, _painted(slab, Color("#d9a877"), Color("#ecc596")), wood, Vector3(0, size.y / 2.0 - 0.1, 0), "voxels")
		for lx in [-0.8, 0.8]:
			for lz in [-0.28, 0.28]:
				_part(body, _painted(_cylinder(0.09, 0.11, 0.8), Color("#b98962")), wood, Vector3(lx, -0.1, lz), "leg")
		var pot := _toon(Color.WHITE, true, 0.02)
		var squash := _painted(_sphere(0.26, 16, 9), Color("#e58f7a"), Color("#f4ad99"))
		_part(body, squash, pot, Vector3(0.45, size.y / 2.0 + 0.16, -0.1), "pot")
		_part(body, _painted(_sphere(0.17, 12, 7), Color("#8fd08a"), Color("#b7e8a0")), _toon(Color.WHITE, true, 0.015), Vector3(0.45, size.y / 2.0 + 0.46, -0.1), "plant")
		return wood
	var material := _toon(Color.WHITE, true, 0.025)
	var instance := MeshInstance3D.new()
	instance.name = "voxels"
	instance.mesh = _stone_mesh(prop_id, size)
	instance.material_override = material
	body.add_child(instance)
	# a couple of pebbles at the foot of each stone
	for k in 2:
		var pebble := _painted(_sphere(0.07, 10, 6), Color("#e39a58") if prop_id == "amber" else Color("#7d98cf"))
		_part(body, pebble, _toon(Color.WHITE, true, 0.012), Vector3(0.45 - k * 0.9, -size.y / 2.0 + 0.05, 0.3 + k * 0.1), "pebble")
	body.add_child(_motes("ember"))
	body.add_child(_motes("steam"))
	return material

func _motes(kind: String) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = kind
	p.emitting = false
	p.local_coords = false
	var hot := kind == "ember"
	p.amount = 18 if hot else 9
	p.lifetime = 2.2 if hot else 2.6
	p.direction = Vector3.UP
	p.spread = 25.0
	p.initial_velocity_min = 0.25
	p.initial_velocity_max = 0.6
	p.gravity = Vector3(0, 0.15, 0)
	p.tangential_accel_min = -0.4
	p.tangential_accel_max = 0.4
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.32
	p.position = Vector3(0, 0.2, 0)
	var sphere := _sphere(0.5, 8, 4)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.72, 0.42, 0.75) if hot else Color(1.0, 0.85, 0.9, 0.4)
	sphere.material = m
	p.mesh = sphere
	p.scale_amount_min = 0.05
	p.scale_amount_max = 0.1 if hot else 0.14
	var ramp := Curve.new()
	ramp.add_point(Vector2(0, 0.4))
	ramp.add_point(Vector2(0.3, 1.0))
	ramp.add_point(Vector2(1, 0.0))
	p.scale_amount_curve = ramp
	return p

func apply_heat(handle: Object, body: Node3D, temperature: int, band: String) -> void:
	var material: ShaderMaterial = handle
	material.set_shader_parameter("heat", clampf((temperature - 20.0) / 70.0, 0, 1) * 0.8)
	if body.has_node("ember"): body.get_node("ember").emitting = band == "hot"
	if body.has_node("steam"): body.get_node("steam").emitting = band == "warm"

func push_burst(host: Node, at: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = true
	p.explosiveness = 1.0
	p.amount = 28
	p.lifetime = 0.8
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 0.25
	p.emission_ring_inner_radius = 0.2
	p.emission_ring_height = 0.02
	p.direction = Vector3.UP
	p.spread = 12.0
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.3
	p.radial_accel_min = 3.0
	p.radial_accel_max = 3.6
	p.tangential_accel_min = 1.0
	p.tangential_accel_max = 1.6
	p.damping_min = 2.0
	p.damping_max = 3.0
	var sphere := _sphere(0.5, 8, 4)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.95, 0.85, 0.7)
	sphere.material = m
	p.mesh = sphere
	p.scale_amount_min = 0.08
	p.scale_amount_max = 0.16
	host.add_child(p)
	p.global_position = at
	host.get_tree().create_timer(1.3).timeout.connect(p.queue_free)

## The shared journal interface, a little rounder and with a plum tint to its ink, to sit with the lavender shadows.
func ui_tokens() -> UiTokens:
	var tokens := UiTokens.new()
	tokens.radius = 6
	tokens.ink = Color(0.086, 0.078, 0.110, 0.84)
	tokens.desk = Color("#1a1821")
	tokens.raised = Color("#2c2935")
	return tokens
