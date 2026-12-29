extends RefCounted
## The fire of things that are hot now: flames that lick the object, embers, smoke, wavering air and a flickering light. It is a picture of
## the band "hot" and nothing more. There is no burning rule: nothing is used up, nothing spreads, and it dies down when the band does.
## State, not an event: after a load a hot thing burns again without any burst.
const Stage = preload("res://look/fx/fx_stage.gd")
const Materials = preload("res://look/fx/materials.gd")
const Motes = preload("res://look/fx/motes.gd")
const MAX_BLAZES := 4
## Only the first ones also throw light: with the lights of the casts that makes four.
const MAX_LIT := 2
const TONGUES := 16
const RISE := 0.5
const DIE_DOWN := 0.9
## A thing longer than this burns round the place it was touched, not all over.
const LOCAL := 1.2

class Slot:
	var id := ""
	var level := 0.0
	var flames: MultiMeshInstance3D
	var glow: MeshInstance3D
	var haze: MeshInstance3D
	var light: OmniLight3D
	var feet: Array = []
	var spot := Vector3.ZERO    # where it burns and which way that faces, in the object
	var facing := Vector3.UP
	var local := false
	var size := 1.0             # of the fire: a small thing carries a small one
	var owed := 0.0
	var rng := RandomNumberGenerator.new()

var stage: Stage
var slots: Array = []
var _bands := {}
var _touched := {}
var _facing := {}

func _init(fx_stage: Stage) -> void:
	stage = fx_stage
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	for i in MAX_BLAZES:
		var slot := Slot.new()
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_custom_data = true
		many.mesh = quad
		many.instance_count = TONGUES
		slot.flames = MultiMeshInstance3D.new()
		slot.flames.multimesh = many
		slot.flames.material_override = stage.new_material(preload("res://look/fx/flame.gdshader"), 2)
		slot.flames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		slot.flames.custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
		stage.add_child(slot.flames)
		slot.glow = stage.new_node(box, preload("res://look/fx/glow.gdshader"), 1)
		slot.haze = stage.new_node(quad, preload("res://look/fx/haze.gdshader"), -2)
		if i < MAX_LIT: slot.light = stage.new_light()
		slots.append(slot)
		_hide(slot)

## The band an object is drawn with now. Called every step for every object; only "hot" does anything here.
func show(id: String, band: String) -> void:
	_bands[id] = band

## Where heat last went into an object and which way that side faces, in the object's own space.
func touched(id: String, local: Vector3, facing: Vector3) -> void:
	_touched[id] = local
	_facing[id] = facing

func clear() -> void:
	_bands.clear()
	_touched.clear()
	_facing.clear()
	for slot in slots: _hide(slot)

func lit() -> int:
	return slots.filter(func(s: Slot) -> bool: return s.level > 0.0).size()

func _hide(slot: Slot) -> void:
	slot.id = ""
	slot.level = 0.0
	slot.owed = 0.0
	for node in [slot.flames, slot.glow, slot.haze, slot.light]:
		if node != null: node.visible = false

func advance(delta: float) -> void:
	_settle()
	for slot in slots:
		if slot.id == "": continue
		var body = stage.bodies.get(slot.id)
		var burning: bool = _bands.get(slot.id, "") == "hot" and is_instance_valid(body)
		slot.level = move_toward(slot.level, 1.0 if burning else 0.0, delta / (RISE if burning else DIE_DOWN))
		if slot.level <= 0.0 or not is_instance_valid(body): _hide(slot)
		else: _draw(slot, body, delta)

## Gives free slots to hot things that have none, the nearest to the eye first.
func _settle() -> void:
	var waiting: Array = _bands.keys().filter(func(id: String) -> bool: return _bands[id] == "hot" and is_instance_valid(stage.bodies.get(id)) and not slots.any(func(s: Slot) -> bool: return s.id == id))
	if waiting.is_empty(): return
	var camera := stage.feel.camera
	if is_instance_valid(camera):
		var eye := camera.global_position
		waiting.sort_custom(func(a: String, b: String) -> bool: return eye.distance_squared_to(stage.bodies[a].global_position) < eye.distance_squared_to(stage.bodies[b].global_position))
	for slot in slots:
		if slot.id != "" or waiting.is_empty(): continue
		slot.id = waiting.pop_front()
		_light_up(slot, stage.bodies[slot.id])

## Chooses where the tongues stand: low ones round the sides, tall ones on top.
func _light_up(slot: Slot, body: Node3D) -> void:
	slot.rng.seed = hash([stage.base_seed, slot.id])
	slot.feet.clear()
	var box := stage.box_of(body)
	var half := box.size * 0.5
	var middle := box.get_center()
	slot.size = clampf(box.size.length() / 1.2, 0.35, 1.0)
	slot.local = maxf(box.size.x, box.size.z) > LOCAL
	slot.spot = _touched.get(slot.id, middle)
	slot.facing = _facing.get(slot.id, Vector3.UP)
	if slot.local:
		_burn_locally(slot, body, box)
		return
	for i in TONGUES:
		var crown := i < 6
		var a := (i + slot.rng.randf() * 0.6) * TAU / (6.0 if crown else TONGUES - 6.0)
		var ring := slot.rng.randf_range(0.15, 0.55) if crown else slot.rng.randf_range(1.02, 1.12)
		var high := slot.rng.randf_range(0.72, 0.95) if crown else slot.rng.randf_range(0.08, 0.62)
		slot.feet.append({"at": middle + Vector3(cos(a) * half.x * ring, 0.0, sin(a) * half.z * ring), "high": high, "wide": slot.rng.randf_range(0.17, 0.25) * (1.0 if crown else 0.7), "tall": slot.rng.randf_range(0.65, 1.0) if crown else slot.rng.randf_range(0.42, 0.68), "seed": slot.rng.randf()})
	_dress(slot)

## A long or fixed thing burns on the side that was touched: tongues that stand a little off that face, rising from the place.
func _burn_locally(slot: Slot, body: Node3D, box: AABB) -> void:
	if not _touched.has(slot.id) and is_instance_valid(stage.feel.camera):
		# after a load nobody remembers the touch: the side towards the eye
		var eye := body.to_local(stage.feel.camera.global_position)
		var middle := box.get_center()
		var hit = box.intersects_segment(eye, middle)
		slot.spot = hit if hit != null else middle
		var out := (slot.spot - middle) / (box.size * 0.5)
		var axis := out.abs().max_axis_index()
		slot.facing = Vector3.ZERO
		slot.facing[axis] = 1.0 if out[axis] >= 0.0 else -1.0
	var up := (body.global_basis.inverse() * Vector3.UP).normalized()
	var side := slot.facing.cross(up)
	side = side.normalized() if side.length() > 0.2 else Vector3.RIGHT
	var room := box.grow(0.09)
	for i in TONGUES:
		var across := (i / (TONGUES - 1.0) - 0.5) * 0.62 + slot.rng.randf_range(-0.03, 0.03)
		var middle := 1.0 - absf(across) / 0.40
		var lift := slot.rng.randf_range(-0.16, 0.16) * middle
		slot.feet.append({"at": (slot.spot + side * across + up * lift + slot.facing * slot.rng.randf_range(0.03, 0.09)).clamp(room.position, room.end), "high": 0.0,
			"wide": slot.rng.randf_range(0.10, 0.17), "tall": slot.rng.randf_range(0.28, 0.42) + 0.38 * middle * slot.rng.randf(), "seed": slot.rng.randf()})
	_dress(slot)

func _dress(slot: Slot) -> void:
	Stage.tune(slot.glow, {"body_color": stage.tokens.heat, "edge_color": stage.tokens.heat_edge, "seed": slot.rng.randf(), "sweep": -1.0, "touch": slot.spot, "radius": 0.55 * slot.size})
	Stage.tune(slot.haze, {"seed": slot.rng.randf(), "size": Vector2(0.42, 1.25) * slot.size})

func _draw(slot: Slot, body: Node3D, delta: float) -> void:
	var answer := Materials.of(Materials.name_of(body))
	var now := stage.clock
	var world: AABB = body.global_transform * stage.box_of(body)
	var many := slot.flames.multimesh
	slot.flames.visible = answer.flame > 0.0
	if slot.flames.visible:
		for i in slot.feet.size():
			var foot: Dictionary = slot.feet[i]
			var at: Vector3 = body.global_transform * (foot.at as Vector3)
			if not slot.local: at.y = world.position.y + world.size.y * foot.high
			# each tongue swells and sinks on its own time
			var breath := 0.62 + 0.38 * sin(now * (2.1 + foot.seed * 1.9) + foot.seed * 50.0)
			many.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(foot.wide, foot.tall, 1.0) * slot.size * sqrt(answer.flame)), at))
			many.set_instance_custom_data(i, Color(foot.seed, breath, 0.0, 0.0))
		var speed: Vector3 = body.linear_velocity if body is RigidBody3D else Vector3.ZERO
		Stage.tune(slot.flames, {"now": now, "strength": smoothstep(0.0, 1.0, slot.level) * minf(answer.flame + 0.25, 1.0), "lean": (Vector3(0.10, 0.0, 0.04) - speed * 0.10).limit_length(0.35)})
	slot.glow.visible = answer.lasting > 0.0 or answer.char * stage.tokens.char_amount > 0.0
	stage.enclose(slot.glow, body)
	var pulse := 1.0 if stage.limiter.reduce else 1.0 + 0.05 * sin(now * 7.3) + 0.04 * sin(now * 12.7 + 1.0)
	Stage.tune(slot.glow, {"strength": 0.62 * answer.lasting * slot.level * pulse, "cracks": answer.cracks, "char_amount": answer.char * slot.level * 0.9 * stage.tokens.char_amount})
	slot.haze.visible = stage.bends
	Stage.tune(slot.haze, {"center": body.global_transform * (slot.spot + slot.facing * 0.1) + Vector3.UP * 0.5 if slot.local else Vector3(world.get_center().x, world.end.y - 0.15 * slot.size, world.get_center().z), "flow": now, "strength": 0.8 * slot.level})
	if slot.light != null: _shine(slot, body, world, pulse * minf(answer.flame + answer.lasting, 1.0))
	_shed(slot, body, world, answer, delta)

func _shine(slot: Slot, body: Node3D, world: AABB, pulse: float) -> void:
	var eye := stage.feel.camera
	var toward := (eye.global_position - world.get_center()).normalized() if is_instance_valid(eye) else Vector3.BACK
	slot.light.visible = true
	if slot.local: slot.light.position = body.global_transform * (slot.spot + slot.facing * 0.35) + Vector3.UP * 0.2
	else: slot.light.position = world.get_center() + toward * world.size.length() * 0.36 + Vector3.UP * world.size.y * 0.35
	slot.light.light_color = stage.tokens.heat.lerp(stage.tokens.core, 0.15)
	slot.light.omni_range = stage.tokens.light_range * 0.62 * slot.size
	slot.light.light_energy = stage.tokens.light_energy * 0.42 * slot.level * pulse

## Embers and smoke at a steady rate, whatever the frame rate. They stop when the thing is no longer hot.
func _shed(slot: Slot, body: Node3D, world: AABB, answer: Dictionary, delta: float) -> void:
	slot.owed += delta * 9.0 * slot.level
	while slot.owed >= 1.0:
		slot.owed -= 1.0
		var rng := slot.rng
		var top := world.get_center() + Vector3(rng.randf_range(-0.4, 0.4) * minf(world.size.x, 1.0), world.size.y * 0.45, rng.randf_range(-0.4, 0.4) * minf(world.size.z, 1.0))
		if slot.local: top = body.global_transform * (slot.spot + slot.facing * 0.1) + Vector3(rng.randf_range(-0.25, 0.25), rng.randf_range(0.0, 0.35), rng.randf_range(-0.1, 0.1))
		if rng.randf() < 0.62 * answer.sparks:
			stage.sparks.emit(stage.clock, stage.clock, top, Vector3(rng.randfn() * 0.25 + 0.12, rng.randf_range(0.5, 1.5), rng.randfn() * 0.25), rng.randf_range(0.7, 1.6), rng.randf_range(0.004, 0.007), Color.WHITE, 0.3, 1.1, rng.randf(), Color(Motes.NO_GROUND, 0.85, 0.0, 0.05))
		if rng.randf() < 0.55 * answer.smoke:
			stage.puff(stage.clock, top + Vector3.UP * 0.25, Vector3(0.12 + rng.randfn() * 0.06, rng.randf_range(0.45, 0.8), rng.randfn() * 0.06), rng.randf_range(1.4, 2.6), rng.randf_range(0.10, 0.18), Stage.vary(stage.tokens.smoke, rng), 0.12, 0.7, 0.30, 2.0, rng)
		if rng.randf() < 0.16 * answer.steam:
			stage.puff(stage.clock, top, Vector3(0.12, rng.randf_range(0.4, 0.7), 0.04), rng.randf_range(0.9, 1.6), rng.randf_range(0.08, 0.14), stage.tokens.steam, 0.1, 0.9, 0.26, 1.8, rng)
