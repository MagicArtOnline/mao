extends RefCounted
## Heat, as it arrives: mana gathers at the hand, crosses as a body of light and turns to fire at the contact. How big the landing is
## follows two committed facts only: the energy, and the coarse band (cool, warm, hot) the target has reached. What stays is not here:
## the look's apply_heat keeps the glow of the material and blaze.gd the flames of a hot thing.
const Stage = preload("res://look/fx/fx_stage.gd")
const Materials = preload("res://look/fx/materials.gd")
const FlashLimiter = preload("res://look/fx/flash_limiter.gd")
## Seconds after the commit. The mana has landed at GATHER + TRAVEL, under a quarter of a second.
const GATHER := 0.08
const TRAVEL := 0.15
const SETTLE := 0.32
const LANDS := GATHER + TRAVEL
## The lab's ordinary amount: an effect of this size is drawn at scale 1.
const USUAL_ENERGY := 20.0
## What each band adds. burst and spread are metres, light a share of the token's energy.
const LEVELS := {
	"cool": {"sparks": 9, "speed": 1.9, "burst": 0.17, "spread": 0.20, "life": 0.9, "steam": 0, "smoke": 0, "haze": 0.0, "light": 0.45},
	"warm": {"sparks": 30, "speed": 3.2, "burst": 0.30, "spread": 0.36, "life": 1.4, "steam": 7, "smoke": 2, "haze": 0.6, "light": 0.8},
	"hot": {"sparks": 64, "speed": 4.6, "burst": 0.44, "spread": 0.52, "life": 1.8, "steam": 4, "smoke": 9, "haze": 1.0, "light": 1.2},
}
var stage: Stage

func _init(fx_stage: Stage) -> void:
	stage = fx_stage

func play(event: Dictionary, rng: RandomNumberGenerator) -> void:
	var size := Stage.scale_of(event.energy, USUAL_ENERGY)
	var level: Dictionary = LEVELS.get(event.band, LEVELS.cool)
	var answer := Materials.of(event.material)
	var spot := stage.anchor_to(event)
	var bright := stage.limiter.grant(stage.clock + LANDS)
	gather(event.source, GATHER, 0.75 + 0.12 * event.cost, rng)
	stage.feel.gather(GATHER)
	stage.feel.kick(0.16 * size, 1.0, GATHER)
	var path := _cross(event, spot, 0.8 + 0.1 * event.cost, rng)
	_land(event, spot, size, level, answer, bright, rng)
	_light(path, spot, size * level.light, bright)

## Mana drawn to the hand: a small body of light, and motes that fall into it.
func gather(hand: Vector3, seconds: float, amount: float, rng: RandomNumberGenerator, count: int = 9) -> void:
	var tokens := stage.tokens
	stage.flare(func() -> Vector3: return hand, 0.0, seconds + 0.16, [tokens.mana, tokens.mana_edge], func(t: float) -> Dictionary:
		var full := smoothstep(0.0, 0.35, t)
		return {"size": 0.13 * amount * lerpf(1.25, 0.75, full), "torn": 0.38, "core": full, "strength": smoothstep(0.0, 0.18, t) * (1.0 - smoothstep(0.55, 1.0, t))}, rng)
	for i in count:
		var from := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized() * rng.randf_range(0.08, 0.17) * amount
		var life := seconds * rng.randf_range(0.7, 1.3)
		stage.sparks.emit(stage.clock, stage.clock, hand + from, -from / life, life, rng.randf_range(0.004, 0.008), tokens.mana.lightened(rng.randf() * 0.4), 0.0, 0.01, rng.randf(), Color(-1.0, -1.0, 0.0, 0.012))

## The crossing. Returns the curve, for the light that travels with it.
func _cross(event: Dictionary, spot: Callable, thick: float, rng: RandomNumberGenerator) -> Array:
	var tokens := stage.tokens
	var path := path_points(event.source, event.target, rng.randf_range(-1.0, 1.0))
	var life := LANDS + SETTLE
	var stream := stage.take(stage.streams, life, true)
	dress(stream, tokens.heat, rng)
	Stage.tune(stream, {"p0": path[0], "p1": path[1], "p2": path[2], "width": tokens.stream_width * thick})
	stage.start(stream, 0.0, life, func(age: float) -> void:
		var t := clampf((age - GATHER) / TRAVEL, 0.0, 1.0)
		var after := clampf((age - LANDS * 0.94) / SETTLE, 0.0, 1.0)
		Stage.tune(stream, {"p3": spot.call(), "head": 0.10 * smoothstep(0.0, GATHER, age) + 0.90 * pow(t, 1.35), "tail": maxf(0.55 * smoothstep(0.35, 1.0, t), pow(after, 0.7)), "flow": age * 2.0, "turned": 0.85 * smoothstep(0.55, 1.0, t), "strength": 1.0 - smoothstep(0.1, 0.75, after)}))
	# the head is a small sun of its own, violet when it leaves and already fire when it arrives
	var head := func() -> Vector3: return Vector3.ZERO
	var node := stage.flare(head, GATHER * 0.8, LANDS - GATHER * 0.8, [tokens.mana, tokens.mana_edge], func(_t: float) -> Dictionary: return {}, rng)
	if node != null:
		stage.retime(node, func(age: float) -> void:
			var t := clampf((age - GATHER * 0.2) / TRAVEL, 0.0, 1.0)
			var gone := 0.10 + 0.90 * pow(t, 1.35)
			var turned := smoothstep(0.5, 1.0, t)
			Stage.tune(node, {"center": bezier(path, gone), "size": 0.13 * thick, "torn": 0.55, "core": 1.0, "turn": age * 14.0, "strength": 0.9 * smoothstep(0.0, 0.3, t + 0.1), "body_color": tokens.mana.lerp(tokens.heat, turned), "edge_color": tokens.mana_edge.lerp(tokens.heat_edge, turned)}))
	# what it loses on the way
	for i in 12:
		var share := (i + rng.randf()) / 12.0
		var at := bezier(path, 0.1 + 0.9 * share) + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.02
		stage.sparks.emit(stage.clock, stage.clock + GATHER + TRAVEL * pow(share, 0.74), at, (event.target - event.source).normalized() * 0.5 + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.22, rng.randf_range(0.18, 0.45), rng.randf_range(0.004, 0.008), tokens.mana.lerp(tokens.heat, smoothstep(0.45, 0.9, share)).lightened(0.2), -0.4, 2.0, rng.randf(), Color(-1.0, -1.0, 0.0, 0.02))
	return path

func _land(event: Dictionary, spot: Callable, size: float, level: Dictionary, answer: Dictionary, bright: bool, rng: RandomNumberGenerator) -> void:
	var tokens := stage.tokens
	var out: Vector3 = event.normal
	var burst: float = level.burst * sqrt(size)
	var colors := [tokens.heat, tokens.heat_edge]
	var full := 1.0 if bright else 0.45
	# a hard bright heart, gone in a blink, inside a torn ball of fire that opens and rises
	stage.flare(func() -> Vector3: return spot.call() + out * 0.03, LANDS - 0.02, 0.16 if bright else 0.4, colors, func(t: float) -> Dictionary:
		return {"size": burst * (0.55 + 0.35 * t), "torn": 0.35, "core": 1.0, "strength": full * smoothstep(0.0, 0.12 if bright else 0.5, t) * (1.0 - smoothstep(0.45, 1.0, t))}, rng)
	stage.flare(func() -> Vector3: return spot.call() + out * burst * 0.35 + Vector3.UP * burst * 0.2, LANDS, 0.42, colors, func(t: float) -> Dictionary:
		return {"size": burst * (0.7 + 0.9 * sqrt(t)), "torn": 0.9, "core": 1.0 - smoothstep(0.0, 0.35, t), "open": smoothstep(0.25, 1.0, t) * 0.8, "strength": (0.55 + 0.45 * full) * smoothstep(0.0, 0.10 if bright else 0.4, t) * pow(1.0 - t, 1.2)}, rng)
	_soak(event, size, level, answer, bright, rng)
	var birth := stage.clock + LANDS
	var from: Vector3 = spot.call()
	stage.spray(mini(int(level.sparks * answer.sparks * size), 130), birth, from, out, event.base.y, {"speed": level.speed * answer.speed * sqrt(size), "life": 0.55 + 0.35 * level.speed / 3.0, "size": 0.0075, "heat": 1.0, "wide": 0.95, "up": 1.6, "over": 0.10}, rng)
	for i in int(level.steam * answer.steam):
		var way := out * rng.randf_range(0.25, 0.7) + Vector3(rng.randfn() * 0.12, rng.randf_range(0.25, 0.6), rng.randfn() * 0.12)
		stage.puff(birth + rng.randf() * 0.35, from + out * 0.05 + _beside(out, rng) * level.spread * 0.5, way, rng.randf_range(0.7, 1.5), rng.randf_range(0.07, 0.13) * sqrt(size), tokens.steam, 0.25, 1.6, 0.34, 1.7, rng)
	for i in int(level.smoke * answer.smoke):
		var way := out * rng.randf_range(0.1, 0.45) + Vector3(rng.randfn() * 0.1, rng.randf_range(0.35, 0.8), rng.randfn() * 0.1)
		stage.puff(birth + 0.12 + rng.randf() * 0.5, from + out * 0.07 + Vector3.UP * 0.1, way, rng.randf_range(0.9, 1.9), rng.randf_range(0.09, 0.16) * sqrt(size), Stage.vary(tokens.smoke, rng), 0.35, 1.2, 0.42, 1.9, rng)
	if stage.bends and level.haze > 0.0:
		var haze := stage.take(stage.hazes, LANDS + level.life, false)
		if haze != null:
			Stage.tune(haze, {"seed": rng.randf(), "size": Vector2(0.24, 0.75) * (0.7 + level.burst) * size})
			stage.start(haze, LANDS, level.life, func(age: float) -> void: Stage.tune(haze, {"center": spot.call() + out * 0.06, "flow": age, "strength": level.haze * smoothstep(0.0, 0.2, age) * (1.0 - smoothstep(0.4, 1.0, age / level.life))}))

## Heat going into the surface from the contact.
func _soak(event: Dictionary, size: float, level: Dictionary, answer: Dictionary, bright: bool, rng: RandomNumberGenerator) -> void:
	var body = stage.bodies.get(event.target_id)
	if not is_instance_valid(body): return
	var tokens := stage.tokens
	var glow := stage.take(stage.glows, LANDS + level.life, true)
	Stage.tune(glow, {"body_color": tokens.heat, "edge_color": tokens.heat_edge, "touch": body.to_local(event.target), "cracks": answer.cracks, "seed": rng.randf(), "sweep": -1.0})
	stage.start(glow, LANDS * 0.96, level.life, func(age: float) -> void:
		if not is_instance_valid(body): glow.visible = false; return
		stage.enclose(glow, body)
		var t: float = age / level.life
		Stage.tune(glow, {"radius": level.spread * size * (0.35 + 0.65 * (1.0 - pow(1.0 - t, 3.0))), "char_amount": answer.char * tokens.char_amount * smoothstep(0.05, 0.35, t) * (1.0 - smoothstep(0.7, 1.0, t)),
			"strength": answer.glow * smoothstep(0.0, 0.06 if bright else 0.35, age) * pow(1.0 - t, 1.6) * (1.0 if bright else 0.75)}))

## The one light of a transfer: faint and violet with the head of the mana, then fire at the contact.
func _light(path: Array, spot: Callable, amount: float, bright: bool) -> void:
	var tokens := stage.tokens
	var life := LANDS + FlashLimiter.length(bright)
	var light: OmniLight3D = stage.take(stage.lights, life, bright)
	if light == null: return
	light.omni_range = tokens.light_range * clampf(amount, 0.6, 1.6)
	stage.start(light, 0.0, life, func(age: float) -> void:
		var arrived := smoothstep(LANDS * 0.9, LANDS + 0.05, age)
		var t := clampf((age - GATHER) / TRAVEL, 0.0, 1.0)
		light.position = (bezier(path, pow(t, 1.35)) if t < 1.0 else spot.call()) + (path[0] - path[3]).normalized() * 0.25 + Vector3.UP * 0.12
		light.light_color = tokens.mana.lerp(tokens.heat.lerp(tokens.core, 0.22), arrived)
		light.light_energy = tokens.light_energy * (0.26 * smoothstep(0.0, 0.2, age) * (1.0 - arrived) + amount * FlashLimiter.envelope(age - LANDS * 0.95, bright)))

func dress(stream: MeshInstance3D, turn: Color, rng: RandomNumberGenerator) -> void:
	Stage.tune(stream, {"body_color": stage.tokens.mana, "turn_color": turn, "core_color": stage.tokens.core, "seed": rng.randf(), "flow": 0.0, "head": 0.0, "tail": 0.0, "droop": 0.0, "fray": 0.0, "gaps": 0.0, "blunt": 0.0, "turned": 0.0, "strength": 0.0})

## A curve that leaves the hand low, keeps to the side and comes in to the target, so that the middle of the view stays clear.
static func path_points(from: Vector3, to: Vector3, loose: float, sweep: float = 1.0) -> Array:
	var toward := to - from
	var side := Stage.across(toward)
	var room := minf(toward.length(), 3.0) * 0.6 * sweep
	var wide := 0.34 + 0.05 * loose
	return [from, from + toward * 0.3 + (side * wide * 0.8 - Vector3.UP * 0.2) * room, from + toward * 0.68 + (side * wide + Vector3.UP * (0.08 + 0.04 * loose)) * room, to]

static func bezier(path: Array, t: float) -> Vector3:
	return (path[0] as Vector3).bezier_interpolate(path[1], path[2], path[3], t)

## Some way along a surface.
static func _beside(normal: Vector3, rng: RandomNumberGenerator) -> Vector3:
	var way := Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.6
	return way - normal * way.dot(normal)
