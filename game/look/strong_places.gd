extends Node3D
## The strong places of the lab as they are seen (scripts/mana_places.gd says where they are): the frozen stain with its meteor shard,
## and the old tree with mana in the cracks of its roots. Every look shares the shapes and brings its own wood, stone and leaves
## (look.gd place_material). Scenery with collision; nothing here is a spell target, and nothing here decides anything.
const ManaPlaces = preload("res://scripts/mana_places.gd")
const Kit = preload("res://look/station/mesh_kit.gd")
const FROST := Vector2(ManaPlaces.ROWS.frost.at)
const ROOTS := Vector2(ManaPlaces.ROWS.roots.at)
## The white circle: its radius, and the rings and spokes of its mesh.
const STAIN := ManaPlaces.FROST_STAIN
const RINGS := 14
const SPOKES := 56
## The frost climbs no higher than this from one ring to the next, in metres: what stands on the ground keeps its foot white and no more.
const CLIMB := 0.35
## Seconds of one slow swell of a place's own light, and how much of it swells. Far below anything that could flash.
const SWELL := 5.5
const SWELL_SHARE := 0.22
const SHARD_LIGHT := 0.8
const ROOT_LIGHT := 0.22
## Metres from which the shard throws its drifting glints.
const GLINT_RANGE := 30.0
const GLINTS_PER_SECOND := 3.0
## Shards: place from the middle, height, thickness, lean and turn.
const SHARDS := [[Vector2(0, 0), 2.1, 0.40, 0.26, 0.4], [Vector2(0.62, 0.30), 1.05, 0.23, 0.55, 5.6], [Vector2(-0.55, 0.38), 0.80, 0.20, 0.60, 3.6], [Vector2(-0.18, -0.66), 1.20, 0.22, 0.42, 1.9],
	[Vector2(1.35, -0.75), 0.34, 0.11, 0.7, 0.9], [Vector2(-1.55, -0.35), 0.30, 0.10, 0.8, 2.9], [Vector2(0.35, 1.70), 0.26, 0.09, 0.9, 4.7]]
## The roots leave out the side towards the station: there is room to sit between them.
const ROOT_WAYS := [0.35, 1.05, 1.75, 2.5, 3.2, 3.9, 4.55]
var _look: RefCounted
var _fx: Node3D
var _glow: Array[ShaderMaterial] = []
var _lights: Array = []
## 0..1 per place: how strongly somebody seated there draws on it now.
var _drawn := {"frost": 0.0, "roots": 0.0}
var _middle := {}
var _clock := 0.0
var _glint := 0.0
var _rng := RandomNumberGenerator.new()

func _init(look: RefCounted, fx: Node3D) -> void:
	name = "strong_places"
	_look = look
	_fx = fx

## Stands everything on the ground: height(Vector3) -> float, asked while only the ground is there.
func settle(height: Callable) -> void:
	if not _middle.is_empty(): return
	var ground := func(p: Vector2) -> Vector3: return Vector3(p.x, height.call(Vector3(p.x, 0.0, p.y)), p.y)
	_middle = {"frost": ground.call(FROST), "roots": ground.call(ROOTS)}
	_stain(ground)
	_shard(ground)
	_tree(ground)

## Somebody seated draws on a place: amount 0..1, 0 for nobody.
func draw_on(id: String, amount: float) -> void:
	for place in _drawn: _drawn[place] = amount if place == id else 0.0

func _process(delta: float) -> void:
	_clock += delta
	var swell := 1.0 + SWELL_SHARE * sin(_clock * TAU / SWELL)
	for row in _lights: row.light.light_energy = row.energy * swell * (1.0 + 0.5 * _drawn[row.id])
	for material in _glow: material.set_shader_parameter("glow", swell + 0.9 * _drawn[material.get_meta("place")])
	_glint += delta * GLINTS_PER_SECOND
	if _glint < 1.0 or _middle.is_empty(): return
	_glint = 0.0
	var camera := get_viewport().get_camera_3d()
	if camera == null or camera.global_position.distance_to(_middle.frost) > GLINT_RANGE: return
	var from: Vector3 = _middle.frost + Vector3(_rng.randfn() * 0.8, _rng.randf_range(0.3, 2.0), _rng.randfn() * 0.8)
	_fx.sparks.emit(_fx.clock, _fx.clock, from, Vector3(_rng.randfn() * 0.12, 0.16, _rng.randfn() * 0.12), 3.2, _rng.randf_range(0.005, 0.010), _fx.tokens.mana.lightened(0.45), 0.0, 0.05, _rng.randf(), Color(-1.0, -1.0, 0.0, 0.05))

# ------------------------------------------------------------------ the frozen stain

func _stain(ground: Callable) -> void:
	var kit := Kit.new(3)
	var row := SPOKES + 1
	var at := PackedVector3Array()
	for i in (RINGS + 1) * row:
		var spot: Vector3 = ground.call(FROST + _out(i))
		var inward: float = spot.y if i < row else at[i - row].y
		at.append(Vector3(spot.x, spot.y if spot.y - inward < CLIMB else inward, spot.z))
	for i in at.size():
		var ring := i / row
		var k := i % row
		var along := at[mini(ring + 1, RINGS) * row + k] - at[maxi(ring - 1, 0) * row + k]
		var round_it := at[maxi(ring, 1) * row + (k + 1) % SPOKES] - at[maxi(ring, 1) * row + (k + SPOKES - 1) % SPOKES]
		kit.vert(at[i], round_it.cross(along).normalized(), _out(i), Color.WHITE)
	for i in RINGS:
		for k in SPOKES: kit.quad(i * row + k, i * row + k + 1, (i + 1) * row + k + 1, (i + 1) * row + k)
	_add(kit.mesh(), _shader("frost", preload("res://look/places/frost.gdshader"), {"radius": STAIN}), false)
	# what the fall threw up lies round it in a ring
	var stones := Kit.new(17)
	for i in 19:
		var way := Vector2.from_angle(TAU * i / 19.0 + _rng.randf_range(-0.1, 0.1))
		var size := _rng.randf_range(0.10, 0.30)
		stones.rock(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(size, size * 0.7, size)), ground.call(FROST + way * (STAIN + _rng.randf_range(0.1, 0.5))) + Vector3.UP * size * 0.15), stones.stone_planes(), 3)
	_add(stones.mesh(), _material("rock"))

## Where a point of the stain's mesh lies from its middle.
static func _out(i: int) -> Vector2:
	return Vector2.from_angle(TAU * (i % (SPOKES + 1)) / SPOKES) * STAIN * (i / (SPOKES + 1)) / RINGS

func _shard(ground: Callable) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in SHARDS:
		var lean := Basis(Vector3.UP, row[4]) * Basis(Vector3.RIGHT, row[3])
		var at := Transform3D(lean, ground.call(FROST + row[0]) - Vector3.UP * 0.25 * row[1])
		var points := _crystal(row[1] * 1.25, row[2])
		_facets(tool, points, at)
		if row[1] > 0.5: _collide(points, at)
	_add(tool.commit(), _shader("frost", preload("res://look/places/shard.gdshader")))
	_light("frost", Vector3(0, 1.1, 0.0), 7.0, SHARD_LIGHT)
	var quad := QuadMesh.new()
	quad.size = Vector2(5.0, 7.5)
	var veil := _add(quad, _shader("frost", preload("res://look/places/cold_air.gdshader")), false)
	veil.position = _middle.frost + Vector3.UP * 3.4
	veil.extra_cull_margin = 4.0

## Six uneven sides that narrow to a point off the middle: rings of points, foot first, then the tip.
func _crystal(tall: float, thick: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	var turn := _rng.randf() * TAU
	for level in [[0.0, 0.92], [0.42, 1.0], [0.74, 0.66]]:
		for k in 6:
			var a := turn + TAU * (k + 0.22 * sin(k * 2.3 + turn)) / 6.0
			points.append(Vector3(cos(a) * thick * level[1], tall * (level[0] + (0.09 * sin(k * 1.9 + turn) if level[0] > 0.5 else 0.0)), sin(a) * thick * level[1] * 0.8))
	points.append(Vector3(thick * 0.18, tall, -thick * 0.1))
	return points

static func _facets(tool: SurfaceTool, points: PackedVector3Array, at: Transform3D) -> void:
	var faces := []
	for level in 2:
		for k in 6:
			var a := level * 6 + k
			var b := level * 6 + (k + 1) % 6
			faces.append_array([[a, a + 6, b + 6], [a, b + 6, b]])
	for k in 6: faces.append([12 + k, 18, 12 + (k + 1) % 6])
	for face in faces:
		var corners := [points[face[0]], points[face[1]], points[face[2]]]
		var normal: Vector3 = (corners[2] - corners[0]).cross(corners[1] - corners[0]).normalized()
		var middle: Vector3 = (corners[0] + corners[1] + corners[2]) / 3.0
		if normal.dot(Vector3(middle.x, 0.0, middle.z)) < 0.0:
			normal = -normal
			corners = [corners[0], corners[2], corners[1]]
		for p: Vector3 in corners:
			tool.set_normal((at.basis * normal).normalized())
			tool.set_color(Color(clampf(p.y / points[18].y, 0.0, 1.0), 0.0, 0.0))
			tool.add_vertex(at * p)

# ------------------------------------------------------------------ the old tree

func _tree(ground: Callable) -> void:
	var foot: Vector3 = _middle.roots
	var bark := Color("6b584a")
	var wood := Kit.new(23)
	var veins := Kit.new(24)
	var leaves := Kit.new(25)
	var trunk := PackedVector3Array()
	var radii := PackedFloat32Array()
	# a deep foot, for ground that falls away
	trunk.append(foot + Vector3(0, -1.3, -0.26))
	radii.append(1.34)
	for i in 10:
		var t := i / 9.0
		trunk.append(foot + Vector3(sin(t * 3.4) * 0.34, -0.45 + t * 4.4, cos(t * 2.6) * 0.26 - 0.26))
		radii.append(lerpf(0.66, 0.34, pow(t, 0.7)) + 0.62 * exp(-t * 7.0))
	wood.tube(trunk, radii, 16, bark, 0.16)
	_capsule(foot, foot + Vector3(0, 3.6, 0), 0.62)
	for i in ROOT_WAYS.size(): _root(ground, foot, ROOT_WAYS[i], wood, veins, bark)
	# mana also stands in the bark, low on the trunk
	for i in 5:
		var a := i * 1.31 + 0.4
		var way := Vector3(cos(a), 0, sin(a))
		var climb := PackedVector3Array()
		for k in 5: climb.append(foot + way.rotated(Vector3.UP, sin(k * 1.1 + i) * 0.13) * (1.22 - 0.13 * k) + Vector3.UP * (0.12 + 0.24 * k) + Vector3(sin((0.1 + k * 0.055) * 3.4) * 0.34, 0, 0))
		veins.tube(climb, PackedFloat32Array([0.012, 0.013, 0.011, 0.008, 0.003]), 5)
	var top := trunk[-1]
	var crown := foot + Vector3(0, 5.4, 0)
	for i in 9:
		var a := i * 2.4
		var reach := 1.0 if i > 5 else 2.2
		var end := top + Vector3(cos(a) * reach, 1.2 + 0.22 * i, sin(a) * reach)
		wood.tube(PackedVector3Array([top - Vector3.UP * 0.5, top.lerp(end, 0.5) + Vector3.UP * 0.12, end]), PackedFloat32Array([0.24, 0.14, 0.05]), 8, bark, 0.1)
		leaves.clump(end + Vector3.UP * 0.15, Vector3(1.25, 0.72, 1.2), crown, 120, 0.52, 0.5)
		for q in 2: leaves.clump(end + Vector3(leaves.rng.randf_range(-1.1, 1.1), leaves.rng.randf_range(-0.1, 0.6), leaves.rng.randf_range(-1.1, 1.1)), Vector3(0.7, 0.42, 0.68), crown, 40, 0.44, 0.65)
	_add(wood.mesh(), _material("wood"))
	_add(leaves.mesh(), _material("leaf"))
	_add(veins.mesh(), _shader("roots", preload("res://look/places/vein.gdshader")), false)
	_light("roots", Vector3(0.9, 0.55, -1.1), 4.5, ROOT_LIGHT)

## One root: over the ground, then into it, with a thin line of light in the crack along its back.
func _root(ground: Callable, foot: Vector3, turn: float, wood: Kit, veins: Kit, bark: Color) -> void:
	var path := PackedVector3Array()
	var crack := PackedVector3Array()
	var radii := PackedFloat32Array()
	var width := PackedFloat32Array()
	var bent := _rng.randf_range(-0.35, 0.35)
	var long := _rng.randf_range(2.7, 3.7)
	for k in 8:
		var t := k / 7.0
		var way := Vector2.from_angle(turn + bent * t * t + 0.10 * sin(t * 9.0 + turn))
		var flat := Vector2(foot.x, foot.z) + way * lerpf(0.35, long, t)
		var radius := lerpf(0.40, 0.06, pow(t, 0.75))
		var at: Vector3 = ground.call(flat) + Vector3.UP * (0.50 * exp(-t * 4.0) + radius * lerpf(0.55, -0.9, t * t))
		path.append(at)
		radii.append(radius)
	# finer steps than the root, wandering over its back
	for k in 29:
		var t := k / 28.0
		var i := mini(int(t * 7.0), 6)
		var along := path[i + 1] - path[i]
		var side := along.cross(Vector3.UP).normalized() * (0.55 * sin(t * 11.0 + turn) + 0.30 * sin(t * 31.0 + turn * 3.0))
		crack.append(path[i] + along * (t * 7.0 - i) + (Vector3.UP * 0.8 + side).normalized() * lerpf(radii[i], radii[i + 1], t * 7.0 - i) * 1.0)
		width.append(0.013 * sin(PI * clampf(t * 0.96 + 0.03, 0.0, 1.0)) * (0.8 + 0.4 * sin(t * 40.0 + turn)))
	wood.tube(path, radii, 9, bark, 0.12)
	veins.tube(crack, width, 5)
	for k in 4: _capsule(path[k], path[k + 1], radii[k + 1])

# ------------------------------------------------------------------ parts

func _material(kind: String) -> Material:
	var own: Material = _look.place_material(kind)
	if own != null: return own
	if kind == "leaf":
		var leaf := ShaderMaterial.new()
		leaf.shader = preload("res://look/station/shaders/leaf.gdshader")
		leaf.set_shader_parameter("leaf_tex", Kit.leaf_texture(false))
		return leaf
	var plain := StandardMaterial3D.new()
	plain.vertex_color_use_as_albedo = kind == "wood"
	plain.vertex_color_is_srgb = true
	if kind == "rock": plain.albedo_color = Color("8f8f9c")
	plain.roughness = 0.9
	return plain

## A material whose light swells with its place.
func _shader(place: String, shader: Shader, values: Dictionary = {}) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_meta("place", place)
	material.set_shader_parameter("noise_tex", _fx.noise)
	material.set_shader_parameter("mana", _fx.tokens.mana)
	material.set_shader_parameter("deep", _fx.tokens.mana_edge)
	material.set_shader_parameter("gain", _fx.tokens.hdr_gain if _fx.bends else 1.0)
	for key in values: material.set_shader_parameter(key, values[key])
	_glow.append(material)
	return material

func _add(mesh: Mesh, material: Material, shadow: bool = true) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	if not shadow: node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

func _light(place: String, from_middle: Vector3, reach: float, energy: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = _fx.tokens.mana.lightened(0.25)
	light.omni_range = reach
	light.light_energy = energy
	light.light_specular = 0.3
	light.position = _middle[place] + from_middle
	add_child(light)
	_lights.append({"light": light, "energy": energy, "id": place})

func _collide(points: PackedVector3Array, at: Transform3D) -> void:
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	_solid(shape, at)

func _capsule(from: Vector3, to: Vector3, radius: float) -> void:
	var shape := CapsuleShape3D.new()
	shape.radius = radius
	shape.height = from.distance_to(to) + 2.0 * radius
	var up := (to - from).normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	_solid(shape, Transform3D(Basis(side, up, side.cross(up)), (from + to) * 0.5))

func _solid(shape: Shape3D, at: Transform3D) -> void:
	var body := StaticBody3D.new()
	var holder := CollisionShape3D.new()
	holder.shape = shape
	body.add_child(holder)
	body.transform = at
	add_child(body)
