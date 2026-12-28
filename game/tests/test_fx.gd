extends SceneTree
## The spell effects, headless: which committed results become which effects, that none leads its commit, and that the caps on
## nodes, lights, particles and flashes hold. How they LOOK is judged on screenshots.
const World = preload("res://scenes/world.tscn")
const Controls = preload("res://scripts/controls.gd")
const LookRegistry = preload("res://look/look_registry.gd")
const FlashLimiter = preload("res://look/fx/flash_limiter.gd")
const FxSettings = preload("res://look/fx/fx_settings.gd")
const SpellEvents = preload("res://scripts/spell_events.gd")
const HeatFx = preload("res://look/fx/heat_fx.gd")
const SpellFx = preload("res://look/fx/spell_fx.gd")
const STEP := 1.0 / 60.0
const HAND := Vector3(0.34, 1.1, -0.6)
const STONE := Vector3(0, 0.5, -2.2)
var _band := "cool"
var _material := "stone"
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

func _run() -> void:
	_events_section()
	_limiter_section()
	_settings_section()
	_effects_section()
	_caps_section()
	await _world_section()
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)

# ------------------------------------------------------------------ rows to events

func _view() -> Dictionary:
	return {"beat": 7, "target_id": "amber", "source": HAND, "anchor": Vector3.ZERO, "direction": Vector3.FORWARD, "aim": Vector3(0, 1.5, -2.4)}

func _place(id: String) -> Dictionary:
	if id == "nowhere": return {}
	return {"target": STONE, "normal": Vector3.BACK, "base": STONE - Vector3(0, 0.35, 0), "band": _band, "material": _material}

func _events(trace: Dictionary, targets: Dictionary = {}) -> Array:
	return SpellEvents.from_trace(trace, _view(), _place, targets)

func _ok(action: String) -> Dictionary:
	return {"action": "heat", "status": "ok", "cost": 2, "energy": 20} if action == "heat" else {"action": "push", "status": "ok", "cost": 1, "impulse": 3.0}

func _events_section() -> void:
	var heat: Dictionary = _events({"rows": [_ok("heat")]})[0]
	check(heat.kind == "heat" and heat.status == "applied" and heat.energy == 20.0 and heat.cost == 2 and heat.beat == 7 and heat.target_id == "amber" and heat.target == STONE and heat.source == HAND,
		"an applied heat row becomes one event with its place, energy, cost and beat")
	var push: Dictionary = _events({"rows": [_ok("push")]})[0]
	check(push.kind == "push" and push.impulse == 3.0 and push.direction == Vector3.FORWARD, "an applied push row carries its direction and impulse")
	_band = "hot"
	var hot: Dictionary = _events({"rows": [_ok("heat")]})[0]
	check(hot.band == "hot" and hot.material == "stone" and _events({"rows": [_ok("push")]})[0].band == "", "applied heat carries the band the target has reached; a push does not")
	var row := {"action": "heat", "status": "words", "code": "InsufficientMana", "cost": 2, "energy": 20}
	var poor: Dictionary = _events({"rows": [row]})[0]
	check(poor.status == "refused" and poor.reason == "mana" and poor.energy == 0.0 and poor.cost == 0, "a refused row is only a refusal: no energy, no cost")
	row.code = "OutOfContact"
	check(_events({"rows": [row]})[0].reason == "contact", "out of contact is a reason the player may know")
	var hidden: Array = []
	for code in ["ThermalLimit", "InvalidReaction", "GenerationMismatch", "SomethingNew", ""]:
		row.code = code
		hidden.append(_events({"rows": [row]})[0].reason)
	check(hidden.all(func(r: String) -> bool: return r == ""), "every other engine code stays untold: %s" % str(hidden))
	check(_events({"rows": [{"action": "remember", "status": "ok", "cost": 1}, {"action": "", "status": "invalid", "code": "InvalidGraph", "cost": 0}, {"status": "x", "action": 3}]}).is_empty(), "rows that are not heat or push make no effect")
	check(_events({}).is_empty() and _events({"rows": [], "reads": []}).is_empty(), "no commit, no effect")
	var reads := {"reads": [{"node": "r", "target": "amber", "absent": false, "band": "hot"}, {"node": "m", "target": "amber", "absent": false}], "rows": [_ok("heat").merged({"node": "h"})]}
	var mixed := _events(reads, {"r": "amber", "h": "slate"})
	check(mixed.size() == 2 and mixed[0].kind == "read" and mixed[0].status == "known" and mixed[1].kind == "heat" and mixed[1].target_id == "slate", "readings come first, a recalled memory is not sensing, a step hits the target it names")
	check(_events({"rows": [row]})[0].band == "", "a refusal does not tell the band either")
	check(not str(mixed[0]).contains("hot"), "a reading's event does not carry what was read")
	check(_events({"reads": [{"node": "", "target": "amber", "absent": true}]})[0].status == "unknown", "a reading that found nothing says so")
	var gone := _events({"rows": [_ok("heat").merged({"node": "h"})]}, {"h": "nowhere"})
	row.node = "h"
	check(gone.is_empty() and _events({"rows": [row]}, {"h": "nowhere"}).size() == 1, "a result at a place without a body is not drawn on something else; a refusal still is")
	var before := reads.duplicate(true)
	_events(reads, {"r": "amber"})
	check(reads == before, "the mapping leaves the trace as it was")
	_band = "cool"

# ------------------------------------------------------------------ flashes and the setting

func _limiter_section() -> void:
	var limiter := FlashLimiter.new()
	check(limiter.grant(0.0) and not limiter.grant(0.5) and limiter.grant(1.1), "one bright pulse a second at most, whoever asks")
	limiter.reduce = true
	check(not limiter.grant(50.0), "with reduce flashes on nothing is granted")
	var steepest := 0.0
	var peak := 0.0
	for i in 200:
		steepest = maxf(steepest, absf(FlashLimiter.envelope((i + 1) * 0.01, false) - FlashLimiter.envelope(i * 0.01, false)))
		peak = maxf(peak, FlashLimiter.envelope(i * 0.01, false))
	check(peak <= 0.31 and steepest < 0.03, "the soft envelope is dim and slow")

func _settings_section() -> void:
	var before: bool = FxSettings.reduce_flashes()
	FxSettings.set_reduce_flashes(true)
	var on: bool = FxSettings.reduce_flashes()
	FxSettings.set_reduce_flashes(false)
	check(not before and on and not FxSettings.reduce_flashes(), "reduce flashes is off by default and kept when set")
	OS.set_environment("MAO_REDUCE_FLASHES", "1")
	check(FxSettings.reduce_flashes(), "the environment variable wins")
	OS.set_environment("MAO_REDUCE_FLASHES", "")

# ------------------------------------------------------------------ the effects on their own

func _new_fx() -> SpellFx:
	var fx := SpellFx.new()
	root.add_child(fx)
	fx.set_process(false)
	return fx

func _run_for(fx: SpellFx, seconds: float) -> void:
	for i in roundi(seconds / STEP): fx.advance(STEP)

func _nodes(node: Node) -> int:
	var n := 1
	for child in node.get_children(): n += _nodes(child)
	return n

func _shown(pool) -> Array:
	return pool.nodes.filter(func(n: Node3D) -> bool: return n.visible)

func _param(node: Node3D, key: String) -> Variant:
	return node.material_override.get_shader_parameter(key)

## A body with a box shape at the stone's place, as the lab's objects have.
func _body(fx: SpellFx, id: String, material: String = "", at: Vector3 = STONE) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.freeze = true
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3.ONE * 0.7
	body.add_child(shape)
	if material != "": body.set_meta("material", material)
	fx.add_child(body)
	body.global_position = at
	fx.bodies[id] = body
	return body

func _effects_section() -> void:
	var fx := _new_fx()
	_body(fx, "amber")
	fx.play(_events({"rows": [_ok("heat")]}))
	fx.shown_temperature("amber", 20)
	check(fx.shown_temperature("amber", 40) == 20, "the stone keeps its old look while the mana travels")
	_run_for(fx, 0.14)
	var streams := _shown(fx.streams)
	check(streams.size() == 1 and _param(streams[0], "head") > 0.0 and _param(streams[0], "head") < 1.0 and _param(streams[0], "width") >= 0.12, "heat crosses as one thick body of mana, on its way at 0.14 s")
	check(_shown(fx.glows).is_empty() and _hot_sparks(fx, fx.clock) == 0, "nothing glows or sparks on the stone before the mana arrives")
	_run_for(fx, 0.11)
	check(is_equal_approx(_param(streams[0], "head"), 1.0) and _shown(fx.glows).size() == 1 and _hot_sparks(fx, fx.clock) > 0, "it has landed within a quarter of a second; the heat opens and sparks fly")
	_run_for(fx, 0.6)
	check(fx.shown_temperature("amber", 40) == 40, "then the stone shows the model's own temperature")
	_run_for(fx, 3.0)
	check(_given_back(fx) and fx.stats().lights == 0 and fx.stats().particles == 0, "and the effect ends completely")
	_levels_section(fx)
	_push_section(fx)
	_refusal_section(fx)
	_reading_section(fx)
	_feel_section(fx)

	# the same events, seed and steps give the same picture
	var pictures: Array = []
	for i in 2:
		var twin := _new_fx()
		_body(twin, "amber")
		twin.play(_events({"rows": [_ok("heat"), _ok("push")]}))
		_run_for(twin, 0.2)
		var picture := _shown(twin.streams).map(func(s: Node3D) -> Array: return [_param(s, "p1"), _param(s, "p2"), _param(s, "head"), _param(s, "seed"), _param(s, "width")])
		picture.append([twin.sparks._birth, twin.sparks._death, twin.dust._birth, twin.dust._death, twin.dust._body])
		pictures.append(picture)
		twin.free()
	check(pictures[0] == pictures[1] and not pictures[0].is_empty(), "the same seed gives the same mana, sparks and dust")
	fx.free()

func _given_back(fx: SpellFx) -> bool:
	return fx._playing.is_empty() and fx._pools().all(func(pool) -> bool: return _shown(pool).is_empty())

## Living sparks born by a moment that are really hot (a mote of mana is below 0, a dull speck of a refusal below a half).
func _hot_sparks(fx: SpellFx, by: float) -> int:
	return fx.sparks.count(fx.clock, by, 0.5)

## All sparks a landing will throw, counted before the first one dies.
func _landing_sparks(fx: SpellFx) -> int:
	return fx.sparks.count(fx.clock, INF, 0.5)

func _levels_section(fx: SpellFx) -> void:
	var seen := {}
	for band in ["cool", "warm", "hot"]:
		fx.clear()
		_band = band
		fx.play(_events({"rows": [_ok("heat")]}))
		var landed := _landing_sparks(fx)
		_run_for(fx, 0.8)
		seen[band] = [landed, _param(_shown(fx.glows)[0], "radius"), fx.dust.live(fx.clock)]
	check(seen.cool[0] * 2 < seen.warm[0] and seen.warm[0] * 1.5 < seen.hot[0] and seen.cool[1] < seen.warm[1] and seen.warm[1] < seen.hot[1], "each band is a clear step up in sparks and glow: %s" % str(seen))
	check(seen.cool[2] == 0 and seen.warm[2] > 0 and seen.hot[2] > seen.warm[2], "steam and smoke only from warm on")
	var by := {}
	for material in ["stone", "wood", "metal", "clay", "cloth", "something new"]:
		fx.clear()
		_material = material
		fx.play(_events({"rows": [_ok("heat")]}))
		var landed := _landing_sparks(fx)
		_run_for(fx, 0.8)
		by[material] = {"sparks": landed, "clouds": fx.dust.live(fx.clock), "char": _param(_shown(fx.glows)[0], "char_amount"), "cracks": _param(_shown(fx.glows)[0], "cracks")}
	check(by.metal.sparks > by.stone.sparks and by.metal.clouds == 0 and by.metal.cracks == 0.0 and by.wood.char > 0.0 and by.stone.char == 0.0 and by.wood.clouds > by.stone.clouds and by.clay.clouds > 0, "materials answer in their own way: %s" % str(by))
	check(by["something new"] == by.stone, "an unknown material answers like stone")
	_material = "stone"
	_band = "cool"
	_blaze_section(fx)

## What is hot stays alight: state, read from the band the lab shows.
func _blaze_section(fx: SpellFx) -> void:
	fx.clear()
	_run_for(fx, 0.5)
	check(fx.stats().blazes == 0, "nothing burns by itself")
	fx.show_band("amber", "warm")
	_run_for(fx, 0.5)
	check(fx.stats().blazes == 0, "a warm thing does not burn")
	fx.show_band("amber", "hot")
	_run_for(fx, 1.0)
	var slot = fx.blaze.slots[0]
	check(fx.stats().blazes == 1 and slot.flames.visible and slot.light.visible and _given_back(fx), "a hot thing carries flames and a light for as long as it is hot, without any burst")
	var least := INF
	var most := 0.0
	for i in 120:
		fx.advance(STEP)
		least = minf(least, slot.light.light_energy)
		most = maxf(most, slot.light.light_energy)
	check(most > least and most < least * 1.25, "its light flickers softly (%.2f to %.2f)" % [least, most])
	fx.limiter.reduce = true
	least = INF
	most = 0.0
	for i in 60:
		fx.advance(STEP)
		least = minf(least, slot.light.light_energy)
		most = maxf(most, slot.light.light_energy)
	fx.limiter.reduce = false
	check(is_equal_approx(least, most), "and holds still with reduce flashes on")
	fx.show_band("amber", "warm")
	_run_for(fx, 4.0)
	check(fx.stats().blazes == 0 and not slot.flames.visible and not slot.light.visible and fx.stats().particles == 0, "it dies down when the band does")
	_body(fx, "iron", "metal", STONE + Vector3(2, 0, 0))
	fx.show_band("iron", "hot")
	_run_for(fx, 0.8)
	check(fx.stats().blazes == 1 and not slot.flames.visible and slot.glow.visible, "hot metal glows and does not flame")
	for i in 6:
		_body(fx, "more%d" % i, "wood", STONE + Vector3(i, 0, -2))
		fx.show_band("more%d" % i, "hot")
	_run_for(fx, 1.0)
	check(fx.stats().blazes == fx.blaze.MAX_BLAZES and fx.stats().lights <= fx.blaze.MAX_LIT, "at most %d fires, %d of them with a light" % [fx.blaze.MAX_BLAZES, fx.blaze.MAX_LIT])
	for id in fx.bodies.keys():
		if id != "amber":
			fx.bodies[id].free()
			fx.bodies.erase(id)
	fx.clear()
	_where_section(fx)

## A fire stays in proportion: a small thing carries a small one, a long or fixed thing burns where it was touched and on that side.
func _where_section(fx: SpellFx) -> void:
	var small := _body(fx, "small", "stone")
	(small.get_child(0).shape as BoxShape3D).size = Vector3.ONE * 0.2
	var wall := _body(fx, "wall", "wood", STONE + Vector3(4, 0, 0))
	(wall.get_child(0).shape as BoxShape3D).size = Vector3(4, 2.4, 0.3)
	var touch := Vector3(1.2, 0.3, 0.15)
	fx.blaze.touched("wall", touch, Vector3.BACK)
	fx.show_band("small", "hot")
	fx.show_band("wall", "hot")
	_run_for(fx, 0.8)
	var by := {}
	for slot in fx.blaze.slots: by[slot.id] = slot
	check(by.small.size < 0.5 and by.wall.size == 1.0, "a small thing carries a small fire")
	check(by.wall.feet.all(func(f: Dictionary) -> bool: return f.at.distance_to(touch) < 0.5 and f.at.z > touch.z), "a wall burns at the place that was touched, outside its face")
	check(by.wall.light == null or (wall.to_local(by.wall.light.global_position) as Vector3).distance_to(touch) < 0.6, "and its light is there too")
	for id in ["small", "wall"]:
		fx.bodies[id].free()
		fx.bodies.erase(id)
	fx.clear()

func _push_section(fx: SpellFx) -> void:
	fx.clear()
	var hit := _events({"rows": [_ok("push")]})
	hit[0].direction = Vector3(1, 0, 0)
	fx.play(hit)
	_run_for(fx, 0.12)
	var shells := _shown(fx.shocks)
	check(not shells.is_empty() and _param(shells[0], "direction").is_equal_approx(Vector3(1, 0, 0)) and _param(_shown(fx.fronts)[0], "direction").is_equal_approx(Vector3(1, 0, 0)), "the pressure front runs along the force, in the air and over the ground")
	check(_shown(fx.lights).is_empty() and _hot_sparks(fx, INF) == 0 and fx.dust.live(fx.clock) > 0, "a push makes dust and no light")
	check(not fx.push._blow.is_empty(), "the plants are told about the front")
	var usual := _front_reach(fx)
	_run_for(fx, 3.0)
	check(_given_back(fx) and fx.push._blow.is_empty(), "and it ends completely")
	fx.clear()
	hit[0].impulse = 30.0
	fx.play(hit)
	_run_for(fx, 0.12)
	var strong := _front_reach(fx)
	check(strong > usual * 1.3 and strong < usual * 3.0, "ten times the impulse is clearly bigger but compressed (%.2f to %.2f m)" % [usual, strong])
	# uneven ground: the roll and its box follow the line from the caster's feet to the ground under the object
	for climb: float in [0.9, -0.9]:
		fx.clear()
		var uneven := _events({"rows": [_ok("push")]})
		uneven[0].base.y = uneven[0].anchor.y + climb
		fx.play(uneven)
		_run_for(fx, 0.12)
		var roll: Node3D = _shown(fx.fronts)[0]
		var climbed: float = _param(roll, "rise") * _param(roll, "run_up")
		check(is_equal_approx(climbed, climb) and roll.global_transform.basis.get_scale().y * 0.5 > absf(climb) + 0.5, "on ground that goes %+.1f m the dust front goes with it" % climb)
	fx.clear()

func _front_reach(fx: SpellFx) -> float:
	return _shown(fx.fronts)[0].global_transform.basis.get_scale().x

func _refusal_section(fx: SpellFx) -> void:
	var looks := {}
	for code in ["InsufficientMana", "OutOfContact", "ThermalLimit"]:
		fx.clear()
		fx.play(_events({"rows": [{"action": "heat", "status": "x", "code": code, "cost": 2}]}))
		var nearest := INF
		var honest := true
		for i in 60:
			fx.advance(STEP)
			for stream in _shown(fx.streams):
				for t in [0.25, 0.5, 0.75, 1.0]:
					var at: Vector3 = HeatFx.bezier([_param(stream, "p0"), _param(stream, "p1"), _param(stream, "p2"), _param(stream, "p3")], _param(stream, "head") * t)
					nearest = minf(nearest, at.distance_to(STONE))
			honest = honest and fx.stats().lights == 0 and _shown(fx.glows).is_empty() and _shown(fx.shocks).is_empty() and _shown(fx.fronts).is_empty() and _shown(fx.hazes).is_empty()
			if i == 28: looks[code] = [_param(_shown(fx.streams)[0], "gaps") > 0.5, _param(_shown(fx.streams)[0], "fray") > 0.5, _param(_shown(fx.streams)[0], "blunt") > 0.5]
			if i == 28: check(_param(_shown(fx.streams)[0], "turned") > 1.0, code + ": the mana is grey by half a second")
		check(honest and _hot_sparks(fx, INF) == 0, code + ": no light, no glow, no shockwave and only dull specks, at any moment")
		check(nearest > 0.4, code + ": the mana stops short of the target (%.2f m)" % nearest)
	check(looks["InsufficientMana"] == [true, false, false] and looks["OutOfContact"] == [false, true, false] and looks["ThermalLimit"] == [false, false, true], "each kind of refusal has its own shape")

func _reading_section(fx: SpellFx) -> void:
	fx.clear()
	fx.play(_events({"reads": [{"node": "", "target": "amber", "absent": false}]}))
	_run_for(fx, 0.3)
	check(_param(_shown(fx.glows)[0], "sweep") > 0.3 and fx.sparks.live(fx.clock) > 0 and _hot_sparks(fx, INF) == 0 and fx.stats().lights == 0, "a reading passes over the thing once and brings a few motes back")
	fx.clear()
	fx.play(_events({"reads": [{"node": "", "target": "amber", "absent": true}]}))
	_run_for(fx, 0.3)
	check(_shown(fx.glows).is_empty() and fx.sparks.live(fx.clock) == 0 and fx.dust.live(fx.clock) > 0, "a reading of nothing passes over nothing and brings nothing back")

func _feel_section(fx: SpellFx) -> void:
	var camera := Camera3D.new()
	fx.add_child(camera)
	camera.fov = 75.0
	fx.feel.camera = camera
	for calm in [false, true]:
		fx.clear()
		fx.limiter.reduce = calm
		fx.play(_events({"rows": [_ok("push")]}))
		fx.feel.closer = 1.0 if calm else 0.0
		var moved := 0.0
		for i in 90:
			fx.advance(STEP)
			moved = maxf(moved, absf(camera.fov - 75.0) + camera.position.length() + camera.rotation.length() + absf(camera.v_offset) * 10.0)
			if i == 10 and not calm: check(camera.rotation == Vector3.ZERO and camera.position == Vector3.ZERO, "the kick only moves the lens: the aim stays where the player put it")
		if calm: check(moved == 0.0, "with reduce flashes on the view neither kicks nor zooms")
		else: check(moved > 0.3 and moved < 6.0 and absf(camera.fov - 75.0) < 0.1 and absf(camera.v_offset) < 0.001, "a push kicks the view a little (%.2f) and lets it go" % moved)
	fx.limiter.reduce = false
	fx.feel.closer = 0.0

func _caps_section() -> void:
	var fx := _new_fx()
	_body(fx, "amber")
	fx.show_band("amber", "hot")
	_band = "hot"
	var nodes := _nodes(fx)
	var lights := fx.find_children("*", "OmniLight3D", true, false)
	check(SpellFx.MAX_SPARKS + SpellFx.MAX_DUST == 1500 and fx.sparks.capacity() + fx.dust.capacity() == 1500, "1500 particle slots in all")
	check(lights.size() == 4 and SpellFx.MAX_LIGHTS == 4 and lights.all(func(l: OmniLight3D) -> bool: return not l.shadow_enabled), "four lights, none with shadows")
	var worst := {"particles": 0, "lights": 0, "streams": 0, "flares": 0, "shocks": 0, "blazes": 0}
	var pulses: Array = []
	var last := 0.0
	var bright := 0.5 * fx.tokens.light_energy * 2.2
	for i in 300:
		if i % 6 == 0:
			var storm: Array = []
			for k in 4: storm.append_array(_events({"rows": [_ok("heat"), _ok("push"), {"action": "heat", "status": "x", "code": "OutOfContact", "cost": 2}], "reads": [{"node": "", "target": "amber", "absent": false}]}))
			for event in storm:
				event.energy *= 50.0
				event.impulse *= 50.0
			fx.play(storm)
		fx.advance(STEP)
		var now := fx.stats()
		for key in worst: worst[key] = maxi(worst[key], now[key])
		if now.brightest > bright and last <= bright: pulses.append(i * STEP)
		last = now.brightest
	check(worst.particles <= 1500 and worst.lights <= 4 and worst.streams <= SpellFx.MAX_STREAMS and worst.flares <= SpellFx.MAX_FLARES and worst.shocks <= SpellFx.MAX_SHOCKS and worst.particles > 500, "a storm of 800 results stays inside the caps: %s" % str(worst))
	check(_nodes(fx) == nodes, "and makes no new node")
	var closest := INF
	for i in range(1, pulses.size()): closest = minf(closest, pulses[i] - pulses[i - 1])
	check(pulses.size() >= 2 and closest >= 1.0 / 3.0, "the storm's light never pulses more than three times a second (closest %.2f s, %d pulses)" % [closest, pulses.size()])
	fx.show_band("amber", "cool")
	_run_for(fx, 5.0)
	check(_given_back(fx) and fx.stats().particles == 0, "and everything is given back")
	_band = "cool"
	fx.clock = SpellFx.REBASE + 1.0
	fx.advance(STEP)
	check(fx.clock < 1.0, "the clock starts again in a quiet moment")
	fx.free()

# ------------------------------------------------------------------ in the lab

func _world_section() -> void:
	var lab = World.instantiate()
	lab.requested_backend = "handmade"
	root.add_child(lab)
	for i in 3: await physics_frame
	var fx: SpellFx = lab.fx
	fx.set_process(false)
	lab.workbench.auto_beat = false
	fx.clear()
	check(fx._playing.is_empty() and fx._waits.is_empty(), "nothing plays in a lab where nothing was cast")
	var mana: int = lab.model.mana
	lab._apply_cast("amber", true, Vector3.FORWARD)
	check(lab.model.mana == mana - 2 and fx._playing.size() > 0 and lab.model.targets.amber.temperature > 20, "a cast is committed when its effect starts")
	check(fx.shown_temperature("amber", lab.model.targets.amber.temperature) == 20, "and the glow waits for the mana")
	fx.clear()
	lab.model.try_spend(lab.model.mana)
	var warm: int = lab.model.targets.amber.temperature
	lab._apply_cast("amber", true, Vector3.FORWARD)
	check(_kinds(fx) == ["refusal"] and lab.model.targets.amber.temperature == warm, "a refused cast shows only its refusal")

	lab._reset()
	check(fx._playing.is_empty(), "a reset stops every effect")
	lab.workbench.editor.example("keep-warm")
	lab.workbench._fill_targets()
	var snapshot: Dictionary = lab.model.snapshot()
	check(lab.model.waits().is_empty() and lab.model.node_targets(99).is_empty() and lab.model.snapshot() == snapshot, "nothing waits before a cast, and asking changes nothing")
	var cast: Dictionary = lab.workbench.cast()
	var waits: Array = lab.model.waits()
	snapshot = lab.model.snapshot()
	lab.model.waits()
	var named: Dictionary = lab.model.node_targets(cast.get("instance", 0))
	check(not waits.is_empty() and lab.model.snapshot() == snapshot, "a running spell's waits are readable without changing its state")
	check(waits.any(func(w: Dictionary) -> bool: return w.beats_left == 1 and w.repeats_left >= 0) and not named.is_empty() and named.values().all(func(id: String) -> bool: return lab.objects.has(id)), "with beats and repeats left, and each step's target: %s %s" % [str(waits), str(named)])
	check(fx._waits.size() == 1 and fx._rings[0].visible and _param(fx._rings[0], "dots") == fx._waits[0].repeats_left, "the ring shows them")
	var left: int = fx._waits[0].repeats_left
	lab.workbench.step_beat()
	lab.workbench.step_beat()
	check(fx._waits.size() == 1 and fx._waits[0].repeats_left < left, "and loses a dot when a repeat fires")
	lab._save()
	fx.clear()
	lab._load()
	check(fx._playing.is_empty() and fx.stats().particles == 0 and fx._waits.size() == 1, "a load plays no burst: only the pending wait is there again")
	fx.advance(STEP)
	check(_given_back(fx), "and none follows a moment later")

	lab.workbench.cast()
	fx.clear()
	lab.model.try_spend(lab.model.mana)
	lab.workbench.step_beat()
	check(not _kinds(fx).has("light") and not _kinds(fx).has("shock"), "a running spell that runs dry shows no transfer")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F4
	key.keycode = KEY_F4
	key.pressed = true
	check(Controls.pressed(key, Controls.REDUCE_FLASHES), "F4 is the reduce flashes key")
	lab._on_action(key)
	check(fx.limiter.reduce and FxSettings.reduce_flashes(), "it switches the limiter and is remembered")
	lab._on_action(key)

	# the middle of the view stays clear while the mana is away from the target
	var clear := true
	var eye := Vector3(0, 1.5, 0)
	for index in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		var path: Array = HeatFx.path_points(eye + lab.HAND, STONE + Vector3(0, 0.6, 0), index)
		for i in 6:
			var at: Vector3 = HeatFx.bezier(path, i * 0.1) - eye
			var seen := Vector2(at.x, at.y) / (-at.z * tan(deg_to_rad(37.5)))  # -1..1 over the height of the view
			if absf(seen.x) < 0.33 * 16.0 / 9.0 and seen.y > -0.33: clear = false
	check(clear, "the mana keeps out of the middle of the view for the first half of their way")
	for id in LookRegistry.names():
		var built: Node3D = LookRegistry.create(id).build_fx()
		check(built is SpellFx, id + ": builds the shared effects")
		built.free()
	lab.queue_free()
	await process_frame

## What is playing: "light", "shock", "glow", or only the parts a refusal is made of.
func _kinds(fx: SpellFx) -> Array:
	var kinds := {}
	for item in fx._playing:
		if item.node is Light3D: kinds["light"] = true
		elif item.node in fx.shocks.nodes or item.node in fx.fronts.nodes: kinds["shock"] = true
		elif item.node in fx.glows.nodes or item.node in fx.hazes.nodes: kinds["glow"] = true
		else: kinds["refusal"] = true
	return kinds.keys()
