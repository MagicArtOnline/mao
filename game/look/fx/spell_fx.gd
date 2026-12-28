extends Node3D
## The shared spell effects. It is handed plain events of things that have already happened (scripts/spell_events.gd) and plain
## facts that hold now (pending waits), and draws them. It reads no model, decides nothing and returns nothing to the game.
##
## Every node is made in _init and reused, so a storm of spells costs the same nodes as one. Time is this node's own clock: the
## same seed, events and steps give the same picture. The palette and weights come from the look (fx_tokens.gd).
const FxTokens = preload("res://look/fx/fx_tokens.gd")
const FlashLimiter = preload("res://look/fx/flash_limiter.gd")
const Motes = preload("res://look/fx/motes.gd")
const STRAND_SHADER = preload("res://look/fx/strand.gdshader")
const GLYPH_SHADER = preload("res://look/fx/glyph.gdshader")
const WEDGE_SHADER = preload("res://look/fx/wedge.gdshader")
const EMBER_SHADER = preload("res://look/fx/ember.gdshader")
const DUST_SHADER = preload("res://look/fx/dust.gdshader")

## Hard caps, all effects together.
const MAX_EMBERS := 500
const MAX_DUST := 1000
const MAX_LIGHTS := 4
const MAX_STRANDS := 40
const MAX_GLYPHS := 16
const MAX_WEDGES := 9
## One waiting ring per running spell; the core allows four.
const MAX_RINGS := 4

## Seconds after the commit. A strand has landed at GATHER + TRAVEL, under a quarter of a second.
const GATHER := 0.07
const TRAVEL := 0.16
const SETTLE := 0.38
## A push acts at once, so its mana is quick.
const PUSH_GATHER := 0.02
const PUSH_TRAVEL := 0.06
## How long a stone takes to show the new heat once the mana is in it.
const WARM_UP := 0.35
## The lab's ordinary amounts: an effect of this size is drawn at scale 1.
const USUAL_ENERGY := 20.0
const USUAL_IMPULSE := 3.0
const SEGMENTS := 44
const REBASE := 600.0

enum Glyph { SENSE, SENSE_UNKNOWN, WAIT, HEAT }

## Nodes of one kind, taken for a while and given back by the clock.
class Pool:
	var nodes: Array = []
	var until := PackedFloat32Array()

	func add(node: Node3D) -> void:
		node.visible = false
		nodes.append(node)
		until.append(-1.0)

	func free_count(clock: float) -> int:
		var n := 0
		for t in until:
			if t <= clock: n += 1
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
var clock := 0.0
## Objects by target id, so that an effect stays on the thing it hit. The lab hands its own dictionary; it is only read.
var bodies: Dictionary = {}
var base_seed := 1
var _ground_tint: Callable
var _strands := Pool.new()
var _glyphs := Pool.new()
var _wedges := Pool.new()
var _lights := Pool.new()
var _rings := Pool.new()
var _embers: Motes
var _dust: Motes
var _playing: Array = []
var _waits: Array = []
var _gain := 1.0
var _serial := 0
var _shown := {}
var _held := {}

func _init(fx_tokens: FxTokens = null, ground_tint: Callable = Callable()) -> void:
	name = "spell_fx"
	top_level = true
	tokens = fx_tokens if fx_tokens != null else FxTokens.new()
	_ground_tint = ground_tint
	# Compatibility stores colour between 0 and 1: a gain above 1 would only clip the line to white.
	_gain = tokens.hdr_gain if RenderingServer.get_current_rendering_method() != "gl_compatibility" else 1.0
	var ribbon := _grid(SEGMENTS, 1)
	for i in MAX_STRANDS: _add(_strands, ribbon, STRAND_SHADER)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	for i in MAX_GLYPHS: _add(_glyphs, quad, GLYPH_SHADER)
	for i in MAX_RINGS: _add(_rings, quad, GLYPH_SHADER)
	var fan := _grid(10, 8)
	for i in MAX_WEDGES: _add(_wedges, fan, WEDGE_SHADER)
	for i in MAX_LIGHTS:
		var light := OmniLight3D.new()
		light.shadow_enabled = false
		light.light_specular = 0.2
		light.omni_attenuation = 1.4
		add_child(light)
		_lights.add(light)
	_embers = Motes.new(MAX_EMBERS, EMBER_SHADER)
	_paint(_embers.material_override)
	_dust = Motes.new(MAX_DUST, DUST_SHADER)
	add_child(_embers)
	add_child(_dust)

func _add(pool: Pool, mesh: Mesh, shader: Shader) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	var material := ShaderMaterial.new()
	material.shader = shader
	_paint(material)
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader places the vertices, so the engine cannot know the bounds.
	node.custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
	add_child(node)
	pool.add(node)

func _paint(material: ShaderMaterial) -> void:
	for pair in [["core_color", tokens.core], ["rim_color", tokens.rim], ["gain", _gain], ["halo", tokens.halo], ["min_pixels", tokens.strand_min_pixels]]:
		material.set_shader_parameter(pair[0], pair[1])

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

# ------------------------------------------------------------------ what the lab calls

## Shows things that have happened. Call it after the commit they came from, never before.
func play(events: Array) -> void:
	for event in events:
		_serial += 1
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([base_seed, _serial, int(event.beat), str(event.kind)])
		if event.status == "refused": _refusal(event, rng)
		else:
			match event.kind:
				"heat": _heat(event, rng)
				"push": _push(event, rng)
				"read": _sense(event, rng)

## The waits that are pending now: [{instance, target, beats_left, repeats_left}]. State, not an event: after a load the
## rings are simply there. The nearest wait of each running spell is shown.
func set_waits(waits: Array) -> void:
	var nearest := {}
	for wait in waits:
		if not bodies.has(wait.target): continue
		var best: Dictionary = nearest.get(wait.instance, {})
		if best.is_empty() or wait.beats_left < best.beats_left or (wait.beats_left == best.beats_left and wait.repeats_left > best.repeats_left):
			nearest[wait.instance] = wait
	_waits = nearest.values().slice(0, MAX_RINGS)
	_place_rings()

## The temperature to draw for an object: the model's own, except that a stone just heated keeps its old look until the mana
## has reached it and then warms. It may lag the model, never lead it.
func shown_temperature(id: String, actual: int) -> int:
	var shown := actual
	if _held.has(id):
		var held: Dictionary = _held[id]
		var t: float = (clock - held.lands) / WARM_UP
		if t >= 1.0: _held.erase(id)
		else: shown = roundi(lerpf(held.from, actual, smoothstep(0.0, 1.0, clampf(t, 0.0, 1.0))))
	_shown[id] = shown
	return shown

## Drops everything on screen and everything on its way: a load or a reset is a new moment, not a replay.
func clear() -> void:
	for pool in [_strands, _glyphs, _wedges, _lights, _rings]: pool.clear()
	_embers.clear()
	_dust.clear()
	_playing.clear()
	_waits.clear()
	_held.clear()
	_shown.clear()
	limiter.reset()
	clock = 0.0

## Live numbers, for the debug overlay and the tests.
func stats() -> Dictionary:
	return {"strands": MAX_STRANDS - _strands.free_count(clock), "glyphs": MAX_GLYPHS - _glyphs.free_count(clock), "wedges": MAX_WEDGES - _wedges.free_count(clock),
		"lights": _lights.nodes.filter(func(l: Node3D) -> bool: return l.visible).size(), "particles": _embers.live(clock) + _dust.live(clock), "rings": _waits.size(),
		"brightest": _lights.nodes.reduce(func(most: float, l: OmniLight3D) -> float: return maxf(most, l.light_energy) if l.visible else most, 0.0)}

func _process(delta: float) -> void:
	advance(minf(delta, 0.1))

func advance(delta: float) -> void:
	clock += delta
	if clock > REBASE and _playing.is_empty() and not _embers.visible and not _dust.visible: _rebase()
	for i in range(_playing.size() - 1, -1, -1):
		var item: Play = _playing[i]
		var age := clock - item.born
		if age >= item.life:
			item.node.visible = false
			_playing.remove_at(i)
		elif age >= 0.0:
			item.node.visible = true
			item.tick.call(age)
	_embers.advance(clock)
	_dust.advance(clock)
	_place_rings()

## Shader time is a 32-bit float: in a quiet moment the clock starts again so that it never grows coarse.
func _rebase() -> void:
	for pool in [_strands, _glyphs, _wedges, _lights]: pool.clear()
	_embers.clear()
	_dust.clear()
	_held.clear()
	limiter.shift(clock)
	clock = 0.0

# ------------------------------------------------------------------ the five effects

## Mana sweeps to the contact, turns to heat there, and leaves the rest to the material (the look's apply_heat).
func _heat(event: Dictionary, rng: RandomNumberGenerator) -> void:
	var size := _scale(event.energy, USUAL_ENERGY)
	var lands := GATHER + TRAVEL
	var spot := _anchor_to(event)
	var bright := limiter.grant(clock + lands)
	_held[event.target_id] = {"from": float(_shown.get(event.target_id, 20)), "lands": clock + lands}
	var paths := _transfer(event, rng, spot, _strand_count(event.cost), size, GATHER, TRAVEL, tokens.heat)
	var patch := _take(_glyphs, lands + 1.1, false)
	if patch != null:
		_tune(patch, {"mode": Glyph.HEAT, "body_color": tokens.heat, "edge_color": tokens.heat_edge, "seed": rng.randf(), "size": 0.24 * size, "strength": 0.0})
		_start(patch, lands * 0.92, 1.1, func(age: float) -> void:
			var open := smoothstep(0.0, 0.1 if bright else 0.4, age)
			_tune(patch, {"center": spot.call(), "face": event.normal, "progress": 0.35 + 0.65 * open + 0.25 * age, "strength": open * (1.0 - smoothstep(0.25, 1.05, age)) * (1.0 if bright else 0.7)}))
	_light(paths[0] if not paths.is_empty() else [], spot, lands, size, bright)
	var birth := clock + lands
	var from: Vector3 = spot.call()
	var out: Vector3 = event.normal
	for i in mini(int(14 * size), 40):
		var drift := out * rng.randf_range(0.1, 0.7) + Vector3(rng.randf_range(-0.35, 0.35), rng.randf_range(0.3, 1.1), rng.randf_range(-0.35, 0.35))
		_embers.emit(clock, birth + rng.randf() * 0.12, from + out * 0.03 + Vector3(rng.randf_range(-0.06, 0.06), rng.randf_range(-0.04, 0.06), 0.0), drift * sqrt(size), rng.randf_range(0.35, 0.95), rng.randf_range(0.006, 0.014), tokens.heat, 0.5, 2.2, rng.randf())
	# two narrow ribbons of warm air that rise and curl
	for i in 2:
		var plume := _take(_strands, lands + 1.3, false)
		if plume == null: break
		var lean := Vector3(rng.randf_range(-0.06, 0.06), 0.0, rng.randf_range(-0.06, 0.06))
		_dress(plume, tokens.heat, tokens.heat_edge, rng.randf(), 0.025)
		_tune(plume, {"softness": 1.0, "width": 0.032 * size, "turned": 0.0})
		_start(plume, lands + 0.08 + 0.1 * i, 1.1, func(age: float) -> void:
			var at: Vector3 = spot.call() + out * 0.04
			var rise := 0.5 * size
			_tune(plume, {"p0": at, "p1": at + Vector3.UP * rise * 0.35, "p2": at + lean * 2.0 + Vector3.UP * rise * 0.7, "p3": at - lean + Vector3.UP * rise, "head": smoothstep(0.0, 0.7, age), "tail": smoothstep(0.35, 1.1, age) * 0.8, "strength": 0.55 * (1.0 - smoothstep(0.5, 1.1, age))}))

## Force: a flat wedge along the push and the ground's own dust. No light, no colour of its own; the caster is pushed too.
func _push(event: Dictionary, rng: RandomNumberGenerator) -> void:
	var size := _scale(event.impulse, USUAL_IMPULSE)
	var spot := _anchor_to(event)
	_transfer(event, rng, spot, _strand_count(event.cost), size, PUSH_GATHER, PUSH_TRAVEL, tokens.mana)
	var tint := _dust_at(event.base)
	var direction: Vector3 = event.direction
	var flat := _flat(direction)
	var side := _across(flat)
	# one wedge along the ground under and beside the object, and a shorter one that follows it
	for i in 2:
		var wedge := _take(_wedges, 0.62, true)
		_tune(wedge, {"origin": event.base - flat * 0.6 + Vector3.UP * 0.05, "direction": flat, "across": side, "reach": (2.5 - 0.8 * i) * size, "seed": rng.randf(),
			"body_color": _against(tint, 0.3), "rim_color": _against(tint, 0.5), "strength": 0.9})
		_start(wedge, 0.08 * i, 0.52, func(age: float) -> void: _tune(wedge, {"progress": age / 0.52}))
	for i in mini(int(56 * size * tokens.dust_amount), 80):
		var spread := rng.randf_range(-1.0, 1.0)
		var from: Vector3 = event.base + side * spread * 0.4 + flat * rng.randf_range(-0.45, 0.1) + Vector3.UP * 0.03
		var speed := rng.randf_range(1.6, 5.2) * size * (1.0 - 0.45 * absf(spread))
		_dust.emit(clock, clock + rng.randf() * 0.05, from, (flat + side * spread * 0.42).normalized() * speed + Vector3.UP * rng.randf_range(0.15, 0.9), rng.randf_range(0.45, 0.95), rng.randf_range(0.05, 0.13) * size, _vary(tint, rng), -0.6, 3.2, rng.randf())
	# the same push on the caster: dust slides back past the feet, from the edges of the view
	var own := _dust_at(event.anchor)
	for i in mini(int(16 * size * tokens.dust_amount), 24):
		var hand := 1.0 if i % 2 == 0 else -1.0
		var from: Vector3 = event.anchor + side * hand * rng.randf_range(0.45, 0.8) + flat * rng.randf_range(0.9, 1.5) + Vector3.UP * 0.03
		_dust.emit(clock, clock + rng.randf() * 0.06, from, -flat * rng.randf_range(1.2, 2.6) * size + side * hand * 0.4 + Vector3.UP * rng.randf_range(0.1, 0.4), rng.randf_range(0.35, 0.7), rng.randf_range(0.03, 0.08), _vary(own, rng), -0.5, 3.0, rng.randf())

## Mana that was not taken. It never reaches the target: it stops short, loses its colour and drops. Why is told by its shape:
## "mana" is broken and hardly leaves the hand, "contact" reaches out and splits open on nothing, anything else is a plain stop.
func _refusal(event: Dictionary, rng: RandomNumberGenerator) -> void:
	var toward: Vector3 = event.target - event.source
	var far := toward.length()
	var reach: float = {"mana": 0.55, "contact": 0.85}.get(event.reason, 0.7)
	var side := _across(toward)
	var end: Vector3 = event.source + toward * minf(0.62, 1.5 / maxf(far, 0.1)) + side * 0.14 - Vector3.UP * 0.16
	var count := 2 if event.reason == "mana" else 3
	for i in count:
		var strand := _take(_strands, 1.0, true)
		_dress(strand, tokens.mana, tokens.refused, rng.randf(), 0.02)
		var stop := end + side * (i - 1) * 0.07 + Vector3.UP * (i % 2) * 0.05
		var path := path_points(event.source, stop, stop - event.source, i, count, rng.randf_range(-1.0, 1.0), 0.45)
		_tune(strand, {"p0": path[0], "p1": path[1], "p2": path[2], "p3": path[3]})
		var lag := 0.025 * i
		_tune(strand, {"width": tokens.strand_width * 0.9, "gaps": 1.0 if event.reason == "mana" else 0.0})
		_start(strand, 0.0, 0.95, func(age: float) -> void:
			var t := maxf(age - lag, 0.0)
			var out := smoothstep(0.0, GATHER + TRAVEL, t)
			var fallen := maxf(t - 0.34, 0.0) / 0.5
			_tune(strand, {"head": reach * out * (1.0 - 0.45 * fallen * fallen), "tail": 0.0, "turned": 1.2 * smoothstep(0.16, 0.34, t), "core_color": tokens.core.lerp(tokens.refused.lightened(0.3), smoothstep(0.16, 0.34, t)), "droop": 0.5 * fallen * fallen,
				"blunt": smoothstep(0.17, 0.21, t) if event.reason == "" else 0.0,
				"fray": smoothstep(0.2, 0.32, t) if event.reason == "contact" else 0.6 * smoothstep(0.35, 0.6, t), "strength": 1.0 - smoothstep(0.55, 0.92, t)}))

## A bracket that comes together once on the thing that was read, and a thread that brings the answer back. When nothing could be
## read the bracket stays broken and no thread returns.
func _sense(event: Dictionary, rng: RandomNumberGenerator) -> void:
	var known: bool = event.status == "known"
	var spot := _anchor_to(event)
	var mark := _take(_glyphs, 0.95, true)
	_tune(mark, {"mode": Glyph.SENSE if known else Glyph.SENSE_UNKNOWN, "body_color": tokens.sense, "size": 0.2, "face": Vector3.ZERO, "progress": 0.0})
	_start(mark, 0.0, 0.95, func(age: float) -> void:
		_tune(mark, {"center": spot.call(), "progress": clampf(age / 0.26, 0.0, 1.0), "strength": smoothstep(0.0, 0.08, age) * (1.0 - smoothstep(0.6, 0.95, age))}))
	if not known: return
	var thread := _take(_strands, 0.8, true)
	_dress(thread, tokens.sense, tokens.sense, rng.randf(), 0.02)
	_tune(thread, {"width": tokens.strand_width * 0.55})
	var path := path_points(event.source, event.target, event.target - event.source, 0, 1, rng.randf_range(-1.0, 1.0))
	_tune(thread, {"p0": path[3], "p1": path[2], "p2": path[1], "p3": path[0]})
	_start(thread, 0.28, 0.5, func(age: float) -> void:
		_tune(thread, {"head": smoothstep(0.0, 0.32, age), "tail": smoothstep(0.08, 0.5, age), "strength": 0.8 * (1.0 - smoothstep(0.3, 0.5, age))}))

func _place_rings() -> void:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var side := camera.global_basis.x if camera != null else Vector3.RIGHT
	for i in MAX_RINGS:
		var ring: MeshInstance3D = _rings.nodes[i]
		ring.visible = i < _waits.size() and is_instance_valid(bodies.get(_waits[i].target))
		if not ring.visible: continue
		var wait: Dictionary = _waits[i]
		var at: Vector3 = bodies[wait.target].global_position - side * (0.62 + 0.4 * i) + Vector3.UP * 0.12
		_tune(ring, {"mode": Glyph.WAIT, "center": at, "size": 0.2, "body_color": tokens.mana, "notches": clampi(wait.beats_left, 0, 10), "dots": clampi(wait.repeats_left, 0, 16), "strength": 0.95})

# ------------------------------------------------------------------ parts

## Sends count strands along their own curves to the spot. Returns the curves, for whatever travels with them.
func _transfer(event: Dictionary, rng: RandomNumberGenerator, spot: Callable, count: int, size: float, gather: float, travel: float, becomes: Color) -> Array:
	var paths: Array = []
	var life := gather + travel + SETTLE
	# When the pool runs low there are fewer strands, but always at least one.
	for i in clampi(_strands.free_count(clock), 1, count):
		var strand := _take(_strands, life, true)
		_dress(strand, tokens.mana, becomes, rng.randf(), 0.035)
		_tune(strand, {"width": tokens.strand_width * size * (1.0 if i == 0 else rng.randf_range(0.5, 0.8))})
		paths.append(_place(strand, event.source, event.target, event.target - event.source, i, count, rng))
		var lag := 0.012 * i * travel / TRAVEL
		_start(strand, 0.0, life, func(age: float) -> void:
			var t := clampf((age - gather - lag) / (travel - lag), 0.0, 1.0)
			var after := clampf((age - gather - travel * 0.75) / SETTLE, 0.0, 1.0)
			_tune(strand, {"p3": spot.call(), "head": 0.14 * smoothstep(0.0, gather, age) + 0.86 * pow(t, 1.35), "tail": pow(after, 1.6), "turned": 0.75 * smoothstep(0.75, 1.0, t) if becomes != tokens.mana else 0.0,
				"strength": 1.0 - smoothstep(0.6, 1.0, after)}))
	return paths

## The one light of a transfer: faint and violet with the head of the mana, then warm at the contact.
func _light(path: Array, spot: Callable, lands: float, size: float, bright: bool) -> void:
	var life := lands + FlashLimiter.length(bright)
	var light: OmniLight3D = _take(_lights, life, bright)
	if light == null: return
	light.omni_range = tokens.light_range * size
	_start(light, 0.0, life, func(age: float) -> void:
		var arrived := smoothstep(lands * 0.9, lands + 0.05, age)
		var t := clampf(age / lands, 0.0, 1.0)
		light.position = (_bezier(path, t) if t < 1.0 and path.size() == 4 else spot.call()) + Vector3.UP * 0.12
		light.light_color = tokens.mana.lerp(tokens.heat, arrived)
		light.light_energy = tokens.light_energy * size * (0.18 * smoothstep(0.0, 0.2, age) * (1.0 - arrived) + FlashLimiter.envelope(age - lands * 0.95, bright)))

## Lays a strand on a curve that leaves the hand low, keeps to the side and comes in to the target. Returns its four points.
func _place(strand: MeshInstance3D, from: Vector3, to: Vector3, toward: Vector3, index: int, count: int, rng: RandomNumberGenerator) -> Array:
	var path := path_points(from, to, toward, index, count, rng.randf_range(-1.0, 1.0))
	_tune(strand, {"p0": path[0], "p1": path[1], "p2": path[2], "p3": path[3]})
	return path

static func path_points(from: Vector3, to: Vector3, toward: Vector3, index: int, count: int, loose: float, sweep: float = 1.0) -> Array:
	var far := toward.length()
	var side := _across(toward)
	# the first strand swings widest; the others fan inside it and under it, so that they stay apart until the contact
	var lane := float(index) / maxf(count - 1, 1)
	var wide := lerpf(0.55, -0.24, lane) + 0.06 * loose
	var high := lerpf(0.2, 0.0, lane) + 0.05 * loose
	var room := minf(far, 3.0) * 0.6 * sweep
	return [from, from + toward * 0.3 + (side * wide * 0.8 - Vector3.UP * 0.2) * room, from + toward * 0.68 + (side * wide + Vector3.UP * high) * room, to]

static func _bezier(path: Array, t: float) -> Vector3:
	return (path[0] as Vector3).bezier_interpolate(path[1], path[2], path[3], t)

func _dress(strand: MeshInstance3D, body: Color, turn: Color, seed_value: float, curl: float) -> void:
	_tune(strand, {"body_color": body, "turn_color": turn, "core_color": tokens.core, "seed": seed_value, "curl": curl, "head": 0.0, "tail": 0.0, "droop": 0.0, "fray": 0.0, "gaps": 0.0, "blunt": 0.0, "turned": 0.0, "softness": 0.0, "strength": 0.0})

func _take(pool: Pool, life: float, steal: bool) -> Node3D:
	var node := pool.take(clock, clock + life, steal)
	if node == null: return null
	node.visible = false
	for i in range(_playing.size() - 1, -1, -1):
		if _playing[i].node == node: _playing.remove_at(i)
	return node

func _start(node: Node3D, delay: float, life: float, tick: Callable) -> void:
	var item := Play.new()
	item.node = node
	item.born = clock + delay
	item.life = life
	item.tick = tick
	_playing.append(item)

func _tune(node: MeshInstance3D, values: Dictionary) -> void:
	for key in values: node.material_override.set_shader_parameter(key, values[key])

## The contact point, as a function of now: it stays on the object it was made on.
func _anchor_to(event: Dictionary) -> Callable:
	var fixed: Vector3 = event.target
	var body = bodies.get(event.target_id)
	if not is_instance_valid(body): return func() -> Vector3: return fixed
	var local: Vector3 = body.to_local(fixed)
	return func() -> Vector3: return body.to_global(local) if is_instance_valid(body) else fixed

func _dust_at(at: Vector3) -> Color:
	return _ground_tint.call(at) if _ground_tint.is_valid() else tokens.dust

## Loose matter has to be seen against the ground it came from: a little darker than pale ground, a little lighter than dark ground.
static func _against(tint: Color, amount: float) -> Color:
	return tint.darkened(amount) if tint.get_luminance() > 0.35 else tint.lightened(amount * 0.8)

static func _vary(tint: Color, rng: RandomNumberGenerator) -> Color:
	return _against(tint, rng.randf_range(0.08, 0.42))

## Mana paid shows as the number of strands: 1 gives two, 2 gives three, never more than five.
static func _strand_count(cost: int) -> int:
	return clampi(1 + cost, 2, 5)

## Amounts are compressed: ten times the energy looks clearly bigger, not ten times as big.
static func _scale(amount: float, usual: float) -> float:
	return clampf(pow(maxf(amount, 0.0) / usual, 0.3), 0.5, 2.2)

static func _across(direction: Vector3) -> Vector3:
	var side := direction.cross(Vector3.UP)
	return side.normalized() if side.length_squared() > 0.0001 else Vector3.RIGHT

static func _flat(direction: Vector3) -> Vector3:
	var flat := Vector3(direction.x, 0.0, direction.z)
	return flat.normalized() if flat.length_squared() > 0.0001 else Vector3.FORWARD
