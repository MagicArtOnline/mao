extends SceneTree
## The spell effects, headless: which committed results become which effects, that none leads its commit, and that the caps on
## nodes, lights, particles and flashes hold. How they LOOK is judged on screenshots.
const World = preload("res://scenes/world.tscn")
const Controls = preload("res://scripts/controls.gd")
const LookRegistry = preload("res://look/look_registry.gd")
const FlashLimiter = preload("res://look/fx/flash_limiter.gd")
const FxSettings = preload("res://look/fx/fx_settings.gd")
const SpellEvents = preload("res://scripts/spell_events.gd")
const SpellFx = preload("res://look/fx/spell_fx.gd")
const STEP := 1.0 / 60.0
const HAND := Vector3(0.34, 1.1, -0.6)
const STONE := Vector3(0, 0.5, -2.2)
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
	return {"target": STONE, "normal": Vector3.BACK, "base": STONE - Vector3(0, 0.35, 0)}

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
	check(not str(mixed[0]).contains("hot"), "a reading's event does not carry what was read")
	check(_events({"reads": [{"node": "", "target": "amber", "absent": true}]})[0].status == "unknown", "a reading that found nothing says so")
	var gone := _events({"rows": [_ok("heat").merged({"node": "h"})]}, {"h": "nowhere"})
	row.node = "h"
	check(gone.is_empty() and _events({"rows": [row]}, {"h": "nowhere"}).size() == 1, "a result at a place without a body is not drawn on something else; a refusal still is")
	var before := reads.duplicate(true)
	_events(reads, {"r": "amber"})
	check(reads == before, "the mapping leaves the trace as it was")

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

func _effects_section() -> void:
	var fx := _new_fx()
	fx.play(_events({"rows": [_ok("heat")]}))
	fx.shown_temperature("amber", 20)
	check(fx.shown_temperature("amber", 40) == 20, "the stone keeps its old look while the mana travels")
	_run_for(fx, 0.1)
	var strands := _shown(fx._strands)
	check(strands.size() == 3 and strands.all(func(s: Node3D) -> bool: return _param(s, "head") > 0.0 and _param(s, "head") < 1.0), "heat of cost 2 sends three strands, on their way at 0.1 s")
	check(_shown(fx._glyphs).is_empty(), "nothing glows on the stone before the mana arrives")
	_run_for(fx, 0.15)
	check(strands.all(func(s: Node3D) -> bool: return is_equal_approx(_param(s, "head"), 1.0)) and _shown(fx._glyphs).size() == 1, "all strands have landed within a quarter of a second and the heat opens")
	_run_for(fx, 0.6)
	check(fx.shown_temperature("amber", 40) == 40, "then the stone shows the model's own temperature")
	_run_for(fx, 1.5)
	check(_shown(fx._strands).is_empty() and _shown(fx._lights).is_empty() and fx.stats().particles == 0, "and the effect ends completely")

	fx.clear()
	var hit := _events({"rows": [_ok("push")]})
	hit[0].direction = Vector3(1, 0, 0)
	fx.play(hit)
	_run_for(fx, 0.1)
	var wedge: Node3D = _shown(fx._wedges)[0]
	check(_param(wedge, "direction").is_equal_approx(Vector3(1, 0, 0)), "the push wedge points along the force")
	check(_shown(fx._lights).is_empty(), "a push makes no light")
	var usual: float = _param(wedge, "reach")
	fx.clear()
	hit[0].impulse = 30.0
	fx.play(hit)
	_run_for(fx, 0.1)
	var strong: float = _param(_shown(fx._wedges)[0], "reach")
	check(strong > usual * 1.5 and strong < usual * 3.0, "ten times the impulse is clearly bigger but compressed (%.2f to %.2f m)" % [usual, strong])

	var looks := {}
	for code in ["InsufficientMana", "OutOfContact", "ThermalLimit"]:
		fx.clear()
		fx.play(_events({"rows": [{"action": "heat", "status": "x", "code": code, "cost": 2}]}))
		var nearest := INF
		for i in 60:
			fx.advance(STEP)
			for strand in _shown(fx._strands):
				for t in [0.25, 0.5, 0.75, 1.0]:
					var at: Vector3 = SpellFx._bezier([_param(strand, "p0"), _param(strand, "p1"), _param(strand, "p2"), _param(strand, "p3")], _param(strand, "head") * t)
					nearest = minf(nearest, at.distance_to(STONE))
			if i == 28: looks[code] = [_param(_shown(fx._strands)[0], "gaps") > 0.5, _param(_shown(fx._strands)[0], "fray") > 0.5, _param(_shown(fx._strands)[0], "blunt") > 0.5]
			if i == 28: check(_param(_shown(fx._strands)[0], "turned") > 1.0 and _shown(fx._lights).is_empty() and _shown(fx._glyphs).is_empty() and fx.stats().particles == 0, code + ": the strand is grey by half a second, with no light, no mark and no particles")
		check(nearest > 0.4, code + ": the mana stops short of the target (%.2f m)" % nearest)
	check(looks["InsufficientMana"] == [true, false, false] and looks["OutOfContact"] == [false, true, false] and looks["ThermalLimit"] == [false, false, true], "each kind of refusal has its own shape")

	fx.clear()
	fx.play(_events({"reads": [{"node": "", "target": "amber", "absent": false}]}))
	_run_for(fx, 0.4)
	check(_param(_shown(fx._glyphs)[0], "mode") == SpellFx.Glyph.SENSE and _param(_shown(fx._glyphs)[0], "progress") == 1.0 and _shown(fx._strands).size() == 1, "a reading closes its bracket once and sends one thread back")
	fx.clear()
	fx.play(_events({"reads": [{"node": "", "target": "amber", "absent": true}]}))
	_run_for(fx, 0.4)
	check(_param(_shown(fx._glyphs)[0], "mode") == SpellFx.Glyph.SENSE_UNKNOWN and _shown(fx._strands).is_empty(), "a reading of nothing stays open and brings nothing back")

	# the same events, seed and steps give the same picture
	var pictures: Array = []
	for i in 2:
		var twin := _new_fx()
		twin.play(_events({"rows": [_ok("heat"), _ok("push")]}))
		_run_for(twin, 0.2)
		pictures.append(_shown(twin._strands).map(func(s: Node3D) -> Array: return [_param(s, "p1"), _param(s, "p2"), _param(s, "head"), _param(s, "seed"), _param(s, "width")]))
		twin.free()
	check(pictures[0] == pictures[1] and not pictures[0].is_empty(), "the same seed gives the same strands")
	fx.free()

func _caps_section() -> void:
	var fx := _new_fx()
	var nodes := _nodes(fx)
	check(SpellFx.MAX_EMBERS + SpellFx.MAX_DUST == 1500 and fx._embers.capacity() + fx._dust.capacity() == 1500, "1500 particle slots in all")
	check(fx._lights.nodes.size() == 4 and fx._lights.nodes.all(func(l: OmniLight3D) -> bool: return not l.shadow_enabled), "four lights, none with shadows")
	var worst := {"particles": 0, "lights": 0, "strands": 0}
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
	check(worst.particles <= 1500 and worst.lights <= 4 and worst.strands <= SpellFx.MAX_STRANDS and worst.particles > 500, "a storm of 800 results stays inside the caps: %s" % str(worst))
	check(_nodes(fx) == nodes, "and makes no new node")
	var closest := INF
	for i in range(1, pulses.size()): closest = minf(closest, pulses[i] - pulses[i - 1])
	check(pulses.size() >= 2 and closest >= 1.0 / 3.0, "the storm's light never pulses more than three times a second (closest %.2f s, %d pulses)" % [closest, pulses.size()])
	_run_for(fx, 3.0)
	check(_shown(fx._strands).is_empty() and fx._playing.is_empty(), "and everything is given back")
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
	check(fx.shown_temperature("amber", lab.model.targets.amber.temperature) == 20, "and the glow waits for the strand")
	fx.clear()
	lab.model.try_spend(lab.model.mana)
	var warm: int = lab.model.targets.amber.temperature
	lab._apply_cast("amber", true, Vector3.FORWARD)
	check(_kinds(fx) == ["strand"] and lab.model.targets.amber.temperature == warm, "a refused cast shows only its refusal")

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
	check(fx._waits.size() == 1 and fx._rings.nodes[0].visible and _param(fx._rings.nodes[0], "dots") == fx._waits[0].repeats_left, "the ring shows them")
	var left: int = fx._waits[0].repeats_left
	lab.workbench.step_beat()
	lab.workbench.step_beat()
	check(fx._waits.size() == 1 and fx._waits[0].repeats_left < left, "and loses a dot when a repeat fires")
	lab._save()
	fx.clear()
	lab._load()
	check(fx._playing.is_empty() and fx.stats().particles == 0 and fx._waits.size() == 1, "a load plays no burst: only the pending wait is there again")
	fx.advance(STEP)
	check(_shown(fx._strands).is_empty() and _shown(fx._lights).is_empty(), "and none follows a moment later")

	lab.workbench.cast()
	fx.clear()
	lab.model.try_spend(lab.model.mana)
	lab.workbench.step_beat()
	check(not _kinds(fx).has("light") and not _kinds(fx).has("wedge"), "a running spell that runs dry shows no transfer")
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
	for index in 5:
		var path: Array = SpellFx.path_points(eye + lab.HAND, STONE + Vector3(0, 0.6, 0), STONE + Vector3(0, 0.6, 0) - eye - lab.HAND, index, 5, 0.0)
		for i in 6:
			var at: Vector3 = SpellFx._bezier(path, i * 0.1) - eye
			var seen := Vector2(at.x, at.y) / (-at.z * tan(deg_to_rad(37.5)))  # -1..1 over the height of the view
			if absf(seen.x) < 0.33 * 16.0 / 9.0 and seen.y > -0.33: clear = false
	check(clear, "strands keep out of the middle of the view for the first half of their way")
	for id in LookRegistry.names():
		var built: Node3D = LookRegistry.create(id).build_fx()
		check(built is SpellFx, id + ": builds the shared effects")
		built.free()
	lab.queue_free()
	await process_frame

func _kinds(fx: SpellFx) -> Array:
	var kinds := {}
	for item in fx._playing:
		if item.node is Light3D: kinds["light"] = true
		elif item.node in fx._strands.nodes: kinds["strand"] = true
		elif item.node in fx._wedges.nodes: kinds["wedge"] = true
		else: kinds["glyph"] = true
	return kinds.keys()
