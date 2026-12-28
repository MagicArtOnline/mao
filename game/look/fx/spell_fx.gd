extends "res://look/fx/fx_stage.gd"
## The shared spell effects. It is handed plain events of things that have already happened (scripts/spell_events.gd) and plain
## facts that hold now (pending waits, the band of each object), and draws them. It reads no model, decides nothing and returns
## nothing to the game. The parts: fx_stage.gd (pools, clock, particles), heat_fx.gd, push_fx.gd, blaze.gd (what is hot now); here
## are the refusals, the readings and the waiting rings.
const HeatFx = preload("res://look/fx/heat_fx.gd")
const PushFx = preload("res://look/fx/push_fx.gd")
const Blaze = preload("res://look/fx/blaze.gd")
## One waiting ring per running spell; the core allows four.
const MAX_RINGS := 4
const MAX_LIGHTS := MAX_CAST_LIGHTS + Blaze.MAX_LIT
## How long a stone takes to show the new heat once the mana is in it.
const WARM_UP := 0.35
## Seconds until a refused cast fizzles out.
const FIZZLE := 0.22

var heat: HeatFx
var push: PushFx
var blaze: Blaze
var _rings: Array = []
var _waits: Array = []
var _serial := 0
var _shown := {}
var _held := {}

func _init(fx_tokens: FxTokens = null, ground_tint: Callable = Callable()) -> void:
	super(fx_tokens, ground_tint)
	heat = HeatFx.new(self)
	push = PushFx.new(self)
	blaze = Blaze.new(self)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	for i in MAX_RINGS:
		_rings.append(new_node(quad, preload("res://look/fx/wait_ring.gdshader"), 5))
		_rings[i].visible = false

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
				"heat":
					_held[event.target_id] = {"from": float(_shown.get(event.target_id, 20)), "lands": clock + HeatFx.LANDS}
					if is_instance_valid(bodies.get(event.target_id)): blaze.touched(event.target_id, bodies[event.target_id].to_local(event.target), bodies[event.target_id].global_basis.inverse() * (event.normal as Vector3))
					heat.play(event, rng)
				"push": push.play(event, rng)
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

## The band an object is drawn with now ("cool", "warm", "hot"): a hot one burns (blaze.gd). State, like the waits.
func show_band(id: String, band: String) -> void:
	blaze.show(id, band)

## Drops everything on screen and everything on its way: a load or a reset is a new moment, not a replay.
func clear() -> void:
	_stop_all()
	blaze.clear()
	push.calm()
	_waits.clear()
	_place_rings()
	_held.clear()
	_shown.clear()
	limiter.reset()
	feel.reset()
	clock = 0.0

## Live numbers, for the debug overlay and the tests.
func stats() -> Dictionary:
	var shining := (lights.nodes + blaze.slots.map(func(s) -> Node3D: return s.light)).filter(func(l: Node3D) -> bool: return l != null and l.visible)
	return {"streams": streams.used(clock), "flares": flares.used(clock), "glows": glows.used(clock), "shocks": shocks.used(clock), "hazes": hazes.used(clock), "fronts": fronts.used(clock),
		"lights": shining.size(), "particles": sparks.live(clock) + dust.live(clock), "rings": _waits.size(), "blazes": blaze.lit(),
		"brightest": lights.nodes.reduce(func(most: float, l: OmniLight3D) -> float: return maxf(most, l.light_energy) if l.visible else most, 0.0)}

func advance(delta: float) -> void:
	super(delta)
	push.advance()
	blaze.advance(delta)
	_place_rings()

func _rebase() -> void:
	super()
	_held.clear()

func _exit_tree() -> void:
	push.calm()

# ------------------------------------------------------------------ refusals and readings

## Mana that was not taken. It gathers and comes apart: the body stops well short of the target, loses its colour and drops, and all that is left at
## the place aimed at is a few dull specks and a grey breath. No light, no glow, no heat: it cannot be mistaken for a weak success. Why
## is told by its shape: "mana" is broken clots that hardly leave the hand, "contact" reaches out and opens on nothing, anything
## else is stopped flat.
func _refusal(event: Dictionary, rng: RandomNumberGenerator) -> void:
	var toward: Vector3 = event.target - event.source
	var far := maxf(toward.length(), 0.1)
	var reach: float = {"mana": 0.45, "contact": 0.95}.get(event.reason, 0.75)
	var stop: Vector3 = event.source + toward * minf(0.62, 1.5 / far) + across(toward) * 0.10 - Vector3.UP * 0.10
	heat.gather(event.source, 0.06, 0.55, rng, 4)
	var stream := take(streams, 0.75, true)
	heat.dress(stream, tokens.refused, rng)
	var path := HeatFx.path_points(event.source, stop, rng.randf_range(-1.0, 1.0), 0.4)
	tune(stream, {"p0": path[0], "p1": path[1], "p2": path[2], "p3": path[3], "width": tokens.stream_width * 0.72, "gaps": 1.0 if event.reason == "mana" else 0.0})
	start(stream, 0.0, 0.72, func(age: float) -> void:
		var out := smoothstep(0.0, FIZZLE, age)
		var fallen := maxf(age - 0.26, 0.0) / 0.46
		var grey := smoothstep(0.12, 0.28, age)
		tune(stream, {"head": reach * out * (1.0 - 0.4 * fallen * fallen), "tail": reach * 0.55 * smoothstep(0.1, 0.5, age), "flow": age, "turned": 1.2 * grey, "core_color": tokens.core.lerp(tokens.refused, grey), "droop": 0.35 * fallen * fallen,
			"blunt": smoothstep(0.14, 0.2, age) if event.reason == "" else 0.0, "fray": smoothstep(0.16, 0.34, age) if event.reason == "contact" else 0.0, "strength": 0.85 * (1.0 - smoothstep(0.35, 0.70, age))}))
	var place: Vector3 = event.target + event.normal * 0.06
	var end := HeatFx.bezier(path, reach)
	for i in 5: puff(clock + FIZZLE + rng.randf() * 0.1, end + _any_way(rng) * 0.05, _any_way(rng) * 0.25 + Vector3.UP * 0.12, rng.randf_range(0.4, 0.8), rng.randf_range(0.04, 0.08), vary(tokens.refused, rng), 0.1, 2.0, 0.45, 1.5, rng)
	for i in 5: puff(clock + FIZZLE + rng.randf() * 0.08, place + _any_way(rng) * 0.03, event.normal * 0.2 + _any_way(rng) * 0.12 + Vector3.UP * 0.1, rng.randf_range(0.4, 0.75), rng.randf_range(0.08, 0.14), vary(tokens.refused.lightened(0.35), rng), 0.1, 2.0, 0.7, 1.6, rng)
	spray(9, clock + FIZZLE, place, event.normal, event.base.y, {"speed": 0.8, "life": 0.55, "size": 0.007, "heat": 0.42, "wide": 1.2, "up": 0.5, "trail": 0.03}, rng)

## A reading by touch: one soft band of pale light passes over the thing, and a few motes bring the answer back. When nothing could be
## read, nothing passes over anything: a grey breath at the hand, and no motes return.
func _sense(event: Dictionary, rng: RandomNumberGenerator) -> void:
	var hand: Vector3 = event.source
	if event.status != "known":
		for i in 4: puff(clock + rng.randf() * 0.1, hand + (event.target - hand).limit_length(0.5) + _any_way(rng) * 0.05, _any_way(rng) * 0.15 + Vector3.UP * 0.08, rng.randf_range(0.4, 0.7), rng.randf_range(0.04, 0.07), vary(tokens.refused, rng), 0.05, 2.0, 0.4, 1.5, rng)
		return
	var body = bodies.get(event.target_id)
	if is_instance_valid(body):
		var glow := take(glows, 0.6, true)
		var way: Vector3 = (body.global_transform.basis.inverse() * ((event.target - hand).normalized() + Vector3.UP * 0.35)).normalized()
		tune(glow, {"body_color": tokens.sense, "edge_color": tokens.sense, "toward": way, "char_amount": 0.0, "seed": rng.randf(), "sweep": 0.0, "strength": 0.0})
		start(glow, 0.0, 0.55, func(age: float) -> void:
			if not is_instance_valid(body): glow.visible = false; return
			enclose(glow, body)
			tune(glow, {"sweep": age / 0.5, "strength": 0.42 * smoothstep(0.0, 0.06, age) * (1.0 - smoothstep(0.42, 0.55, age))}))
	var path := HeatFx.path_points(hand, event.target, 0.0, 0.7)
	for i in 10:
		var life := rng.randf_range(0.30, 0.45)
		var from := HeatFx.bezier(path, rng.randf_range(0.72, 1.0)) + _any_way(rng) * 0.05
		sparks.emit(clock, clock + 0.22 + rng.randf() * 0.12, from, (hand - from) / life * 0.9, life, rng.randf_range(0.004, 0.007), tokens.sense, 0.0, 0.01, rng.randf(), Color(-1.0, -1.0, 0.0, 0.008))

func _place_rings() -> void:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var side := camera.global_basis.x if camera != null else Vector3.RIGHT
	for i in MAX_RINGS:
		var ring: MeshInstance3D = _rings[i]
		ring.visible = i < _waits.size() and is_instance_valid(bodies.get(_waits[i].target))
		if not ring.visible: continue
		var wait: Dictionary = _waits[i]
		var at: Vector3 = bodies[wait.target].global_position - side * (0.62 + 0.4 * i) + Vector3.UP * 0.12
		tune(ring, {"center": at, "size": 0.2, "body_color": tokens.mana, "notches": clampi(wait.beats_left, 0, 10), "dots": clampi(wait.repeats_left, 0, 16), "strength": 0.95})
