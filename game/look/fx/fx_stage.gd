extends Node3D
## What every spell effect is built from: a fixed set of nodes that are taken for a while and given back by the clock, the two particle
## fields, and the small shared parts (a burst of sparks, a puff, a light). It knows no spell; heat_fx.gd, push_fx.gd, blaze.gd and
## spell_fx.gd do.
##
## Every node is made in _init and reused, so a storm of spells costs the same nodes as one. Time is this node's own clock: the same seed,
## events and steps give the same picture. The palette and weights come from the look (fx_tokens.gd).
const FxTokens = preload("res://look/fx/fx_tokens.gd")
const FlashLimiter = preload("res://look/fx/flash_limiter.gd")
const CameraFeel = preload("res://look/fx/camera_feel.gd")
const Motes = preload("res://look/fx/motes.gd")

## Hard caps, all effects together.
const MAX_SPARKS := 500
const MAX_DUST := 1000
## Lights of single casts; blaze.gd has two more, so four in all.
const MAX_CAST_LIGHTS := 2
const MAX_STREAMS := 8
const MAX_FLARES := 16
const MAX_GLOWS := 8
const MAX_SHOCKS := 6
const MAX_FRONTS := 4
const MAX_HAZES := 4
const SEGMENTS := 32
const REBASE := 600.0
const GRAVITY := -9.8

## Nodes of one kind, taken for a while and given back by the clock.
class Pool:
	var nodes: Array = []
	var until := PackedFloat32Array()

	func add(node: Node3D) -> void:
		node.visible = false
		nodes.append(node)
		until.append(-1.0)

	func used(clock: float) -> int:
		var n := 0
		for t in until:
			if t > clock: n += 1
		return n

	## A free node, or with steal the one that would be free first, or null.
	func take(clock: float, end: float, steal: bool) -> Node3D:
		var best := -1
		for i in nodes.size():
			if until[i] <= clock: best = i; break
			if steal and (best < 0 or until[i] < until[best]): best = i
		if best < 0: return null
		until[best] = end
		return nodes[best]

	func clear() -> void:
		until.fill(-1.0)
		for node in nodes: node.visible = false

## One node being animated: tick(age) is called from born until life is over.
class Play:
	var node: Node3D
	var born: float
	var life: float
	var tick: Callable

var tokens: FxTokens
var limiter := FlashLimiter.new()
var feel := CameraFeel.new()
var clock := 0.0
## Objects by target id, so that an effect stays on the thing it hit. The lab hands its own dictionary; it is only read.
var bodies: Dictionary = {}
var base_seed := 1
## True where the renderer hands back the finished picture for bending (haze, pressure front).
var bends := RenderingServer.get_current_rendering_method() != "gl_compatibility"
var noise := _noise_texture()
var streams := Pool.new()
var flares := Pool.new()
var glows := Pool.new()
var shocks := Pool.new()
var fronts := Pool.new()
var hazes := Pool.new()
var lights := Pool.new()
var sparks: Motes
var dust: Motes
var _ground_tint: Callable
var _playing: Array = []
var _boxes := {}
var _materials: Array[ShaderMaterial] = []
static var _noise: ImageTexture

func _init(fx_tokens: FxTokens = null, ground_tint: Callable = Callable()) -> void:
	name = "spell_fx"
	top_level = true
	tokens = fx_tokens if fx_tokens != null else FxTokens.new()
	_ground_tint = ground_tint
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	_fill(glows, MAX_GLOWS, box, preload("res://look/fx/glow.gdshader"), 1)
	_fill(fronts, MAX_FRONTS, box, preload("res://look/fx/ground_front.gdshader"), 0)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	# the picture that haze and fronts bend holds only solid things, so they go first and light is drawn over them
	_fill(hazes, MAX_HAZES, quad, preload("res://look/fx/haze.gdshader"), -2)
	_fill(shocks, MAX_SHOCKS, _grid(10, 40), preload("res://look/fx/shock.gdshader"), -1)
	_fill(flares, MAX_FLARES, quad, preload("res://look/fx/flare.gdshader"), 3)
	_fill(streams, MAX_STREAMS, _grid(SEGMENTS, 1), preload("res://look/fx/stream.gdshader"), 3)
	for i in MAX_CAST_LIGHTS: lights.add(new_light())
	sparks = Motes.new(MAX_SPARKS, new_material(preload("res://look/fx/spark.gdshader"), 4))
	dust = Motes.new(MAX_DUST, new_material(preload("res://look/fx/dust.gdshader"), 1))
	add_child(sparks)
	add_child(dust)

func _fill(pool: Pool, count: int, mesh: Mesh, shader: Shader, priority: int) -> void:
	for i in count: pool.add(new_node(mesh, shader, priority))

func new_node(mesh: Mesh, shader: Shader, priority: int) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = new_material(shader, priority)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Most shaders place the vertices themselves, so the engine cannot know the bounds.
	node.custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
	add_child(node)
	return node

func new_material(shader: Shader, priority: int) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.render_priority = priority
	_materials.append(material)
	# Compatibility stores colour between 0 and 1: a gain above 1 would only clip light to white.
	for pair in [["noise_tex", noise], ["core_color", tokens.core], ["rim_color", tokens.rim], ["cover", tokens.cover], ["gain", tokens.hdr_gain if bends else 1.15]]:
		material.set_shader_parameter(pair[0], pair[1])
	return material

## Shader values that only the look knows, such as the light of the sky in dug places (matter_light.gdshaderinc).
func give(values: Dictionary) -> void:
	for material in _materials:
		for key in values: material.set_shader_parameter(key, values[key])

func new_light() -> OmniLight3D:
	var light := OmniLight3D.new()
	light.shadow_enabled = false
	light.light_specular = 0.35
	light.omni_attenuation = 1.8
	light.visible = false
	add_child(light)
	return light

## One soft, seamless noise for every shader here, painted once.
static func _noise_texture() -> ImageTexture:
	if _noise != null: return _noise
	var source := FastNoiseLite.new()
	source.seed = 11
	source.frequency = 0.022
	source.fractal_octaves = 4
	var image := source.get_seamless_image(256, 256)
	image.generate_mipmaps()
	_noise = ImageTexture.create_from_image(image)
	return _noise

## A flat strip, x 0..1 along, y -1..1 across.
static func _grid(along: int, across: int) -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in along + 1:
		for k in across + 1:
			var uv := Vector2(float(i) / along, float(k) / across)
			verts.append(Vector3(uv.x, uv.y * 2.0 - 1.0, 0.0))
			uvs.append(uv)
	for i in along:
		for k in across:
			var a := i * (across + 1) + k
			var b := a + across + 1
			indices.append_array(PackedInt32Array([a, b, b + 1, a, b + 1, a + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

# ------------------------------------------------------------------ the clock

func _process(delta: float) -> void:
	advance(minf(delta, 0.1))

func advance(delta: float) -> void:
	clock += delta
	if clock > REBASE and _playing.is_empty() and not sparks.visible and not dust.visible: _rebase()
	for i in range(_playing.size() - 1, -1, -1):
		var item: Play = _playing[i]
		var age := clock - item.born
		if age >= item.life:
			item.node.visible = false
			_playing.remove_at(i)
		elif age >= 0.0:
			item.node.visible = true
			item.tick.call(age)
	sparks.advance(clock)
	dust.advance(clock)
	feel.still = limiter.reduce
	feel.advance(delta)

func _pools() -> Array:
	return [streams, flares, glows, shocks, fronts, hazes, lights]

func _stop_all() -> void:
	for pool in _pools(): pool.clear()
	sparks.clear()
	dust.clear()
	_playing.clear()

## Shader time is a 32-bit float: in a quiet moment the clock starts again so that it never grows coarse.
func _rebase() -> void:
	_stop_all()
	limiter.shift(clock)
	clock = 0.0

func take(pool: Pool, life: float, steal: bool) -> Node3D:
	var node := pool.take(clock, clock + life, steal)
	if node == null: return null
	node.visible = false
	for i in range(_playing.size() - 1, -1, -1):
		if _playing[i].node == node: _playing.remove_at(i)
	return node

func start(node: Node3D, delay: float, life: float, tick: Callable) -> void:
	var item := Play.new()
	item.node = node
	item.born = clock + delay
	item.life = life
	item.tick = tick
	_playing.append(item)

## Gives a playing node another tick, its own age in seconds.
func retime(node: Node3D, tick: Callable) -> void:
	for item in _playing:
		if item.node == node: item.tick = tick

static func tune(node: GeometryInstance3D, values: Dictionary) -> void:
	for key in values: node.material_override.set_shader_parameter(key, values[key])

# ------------------------------------------------------------------ parts

## The contact point, as a function of now: it stays on the object it was made on.
func anchor_to(event: Dictionary) -> Callable:
	var fixed: Vector3 = event.target
	var body = bodies.get(event.target_id)
	if not is_instance_valid(body): return func() -> Vector3: return fixed
	var local: Vector3 = body.to_local(fixed)
	return func() -> Vector3: return body.to_global(local) if is_instance_valid(body) else fixed

## The box an object fills, in its own space, from its collision shapes.
func box_of(body: Node3D) -> AABB:
	var key := body.get_instance_id()
	if not _boxes.has(key):
		var box := AABB()
		for child in body.get_children():
			if not child is CollisionShape3D or child.shape == null: continue
			var part: AABB = child.transform * (child.shape as Shape3D).get_debug_mesh().get_aabb()
			box = part if box.size == Vector3.ZERO else box.merge(part)
		_boxes[key] = box if box.size != Vector3.ZERO else AABB(Vector3.ONE * -0.35, Vector3.ONE * 0.7)
	return _boxes[key]

## Lays a glow box round an object for this frame.
func enclose(glow: MeshInstance3D, body: Node3D) -> void:
	var box := box_of(body)
	var grown := box.grow(0.05)
	glow.global_transform = body.global_transform * Transform3D(Basis.from_scale(grown.size), grown.get_center())
	tune(glow, {"to_local": body.global_transform.affine_inverse(), "half_size": box.size * 0.5 + Vector3.ONE * 0.04, "foot": (body.global_transform * box).position.y, "middle": box.get_center()})

## A soft body of light at a place that may move. shape(age01) -> shader values for that moment.
func flare(at: Callable, delay: float, life: float, colors: Array, shape: Callable, rng: RandomNumberGenerator) -> Node3D:
	var node := take(flares, delay + life, false)
	if node == null: return null
	tune(node, {"body_color": colors[0], "edge_color": colors[1], "core_color": tokens.core, "seed": rng.randf(), "open": 0.0, "torn": 0.5, "core": 1.0, "strength": 0.0})
	start(node, delay, life, func(age: float) -> void:
		tune(node, {"center": at.call(), "turn": age * 1.6})
		tune(node, shape.call(age / life)))
	return node

## Throws count sparks out of a surface. o: speed, life, size, heat (0 dead, 1 white-hot), over (seconds they are spread over), wide (0 along the
## normal, 1 all over the half-sphere), up, trail (seconds of streak).
func spray(count: int, birth: float, at: Vector3, normal: Vector3, ground: float, o: Dictionary, rng: RandomNumberGenerator) -> void:
	for i in count:
		var way := (normal + _any_way(rng) * float(o.get("wide", 0.8))).normalized()
		if way.dot(normal) < 0.05: way = (way + normal * 0.6).normalized()
		# many slow ones, a few that fly far
		var speed: float = o.speed * lerpf(0.25, 1.0, pow(rng.randf(), 1.8))
		var from := at + normal * 0.02 + _any_way(rng) * float(o.get("around", 0.03))
		sparks.emit(clock, birth + rng.randf() * o.get("over", 0.04), from, way * speed + Vector3.UP * float(o.get("up", 0.8)) * rng.randf(), o.life * rng.randf_range(0.45, 1.0), o.size * rng.randf_range(0.6, 1.2), Color.WHITE,
			GRAVITY * o.get("weight", 1.0), 0.9, rng.randf(), Color(maxf(from.y - ground, 0.0), o.heat, 0.42, o.get("trail", 0.045)))

## Soft matter: dust, smoke or steam. density 0..1.
func puff(birth: float, at: Vector3, velocity: Vector3, life: float, size: float, tint: Color, rise: float, drag: float, density: float, swell: float, rng: RandomNumberGenerator) -> void:
	dust.emit(clock, birth, at, velocity, life, size, tint, rise, drag, rng.randf(), Color(Motes.NO_GROUND, density, 0.0, swell))

## Hard bits that fly, fall and hop.
func chip(birth: float, at: Vector3, velocity: Vector3, life: float, size: float, tint: Color, ground: float, rng: RandomNumberGenerator) -> void:
	dust.emit(clock, birth, at, velocity, life, size, tint, GRAVITY, 0.8, rng.randf(), Color(maxf(at.y - ground, 0.0), 2.0, 0.35, 0.0))

func dust_at(at: Vector3) -> Color:
	return _ground_tint.call(at) if _ground_tint.is_valid() else tokens.dust

static func vary(tint: Color, rng: RandomNumberGenerator) -> Color:
	return tint.lightened(rng.randf_range(0.0, 0.16)) if rng.randf() < 0.5 else tint.darkened(rng.randf_range(0.0, 0.16))

## Amounts are compressed: ten times the energy looks clearly bigger, not ten times as big.
static func scale_of(amount: float, usual: float) -> float:
	return clampf(pow(maxf(amount, 0.0) / usual, 0.3), 0.5, 2.2)

static func _any_way(rng: RandomNumberGenerator) -> Vector3:
	return Vector3(rng.randfn(), rng.randfn(), rng.randfn()).limit_length(2.0) * 0.6

static func across(direction: Vector3) -> Vector3:
	var side := direction.cross(Vector3.UP)
	return side.normalized() if side.length_squared() > 0.0001 else Vector3.RIGHT

static func flat(direction: Vector3) -> Vector3:
	var level := Vector3(direction.x, 0.0, direction.z)
	return level.normalized() if level.length_squared() > 0.0001 else Vector3.FORWARD
