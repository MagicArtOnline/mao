extends RefCounted
## A push: air is squeezed at the hand and leaves as a pressure front that bends the view, rolls the ground's own dust ahead of it, lays
## the grass down and thumps into the object. It has no light and no colour of its own. Everything grows with the committed impulse.
const Stage = preload("res://look/fx/fx_stage.gd")
const Materials = preload("res://look/fx/materials.gd")
## The object already moves when the result is committed, so the front is quick: it leaves after SQUEEZE and runs for RUN seconds.
const SQUEEZE := 0.045
const RUN := 0.46
const USUAL_IMPULSE := 3.0
## Steepest ground line the dust follows, metres up for each metre along.
const MAX_RISE := 0.8
## Shader globals (project.godot) that tell grass and leaves about the front: (x, z, metres run, strength) and (direction x, z).
const BLOW := "mao_blow"
const BLOW_WAY := "mao_blow_way"
var stage: Stage
var _blow := {}

func _init(fx_stage: Stage) -> void:
	stage = fx_stage

func play(event: Dictionary, rng: RandomNumberGenerator) -> void:
	var size := Stage.scale_of(event.impulse, USUAL_IMPULSE)
	var direction: Vector3 = event.direction
	var level := Stage.flat(direction)
	var side := Stage.across(level)
	var gap: float = (event.target - event.source).length()
	var reach := gap + 2.1 * size
	stage.feel.gather(SQUEEZE)
	stage.feel.kick(0.62 * size, 1.0, SQUEEZE)
	_squeeze(event, size, rng)
	for i in 2: _front(event, size, gap, reach, i, rng)
	# the ground is seldom flat: everything along it follows the line from under the caster to under the object
	var foot := Vector3(event.source.x, event.anchor.y, event.source.z)
	var run_up := maxf(Vector2(event.base.x - foot.x, event.base.z - foot.z).length(), 0.5)
	var rise := clampf((event.base.y - foot.y) / run_up, -MAX_RISE, MAX_RISE)
	_roll(foot, level, size, reach, rise, run_up, rng)
	_blow = {"from": foot, "way": level, "born": stage.clock + SQUEEZE, "reach": reach + 1.5, "strength": size}
	var tint := stage.dust_at(event.base).lightened(0.30)
	# dust is lifted where the front passes, when it passes
	for i in mini(int(70 * size * stage.tokens.dust_amount), 120):
		var far := lerpf(0.7, reach, sqrt(rng.randf()))
		var lean := rng.randfn() * 0.26
		var way := (level + side * lean).normalized()
		var pace := _pace(far, reach)
		stage.puff(stage.clock + SQUEEZE + when(far, reach), foot + way * far + Vector3.UP * (0.05 + rise * minf(far, run_up)), way * pace * rng.randf_range(0.12, 0.34) + Vector3.UP * rng.randf_range(0.1, 0.55), rng.randf_range(0.5, 1.15), rng.randf_range(0.12, 0.30) * size, Stage.vary(tint, rng), -0.15, 2.4, rng.randf_range(0.45, 0.85), 1.6, rng)
	_thump(event, size, gap, reach, rng)
	# the same push on the caster: dust slides back past the feet, from the edges of the view
	var own := stage.dust_at(event.anchor)
	for i in mini(int(16 * size * stage.tokens.dust_amount), 24):
		var hand := 1.0 if i % 2 == 0 else -1.0
		stage.puff(stage.clock + SQUEEZE + rng.randf() * 0.06, event.anchor + side * hand * rng.randf_range(0.45, 0.8) + level * rng.randf_range(0.9, 1.5) + Vector3.UP * 0.04, -level * rng.randf_range(1.2, 2.6) * size + side * hand * 0.4 + Vector3.UP * rng.randf_range(0.1, 0.35), rng.randf_range(0.4, 0.8), rng.randf_range(0.06, 0.12), Stage.vary(own, rng), 0.0, 3.0, 0.4, 1.3, rng)

## Metres the front has run at a time after it left, and the reverse. Fast at first, then the air gives.
static func run(age: float, reach: float) -> float:
	return reach * (1.0 - pow(1.0 - clampf(age / RUN, 0.0, 1.0), 2.4))

static func when(far: float, reach: float) -> float:
	return RUN * (1.0 - pow(1.0 - clampf(far / reach, 0.0, 1.0), 1.0 / 2.4))

static func _pace(far: float, reach: float) -> float:
	return reach * 2.4 / RUN * pow(1.0 - clampf(far / reach, 0.0, 1.0), 1.4 / 2.4)

## The air between hand and target draws together for a moment: a shell that shrinks, with a breath of mana in it.
func _squeeze(event: Dictionary, size: float, rng: RandomNumberGenerator) -> void:
	var tokens := stage.tokens
	var hand: Vector3 = event.source + event.direction * 0.18
	stage.flare(func() -> Vector3: return hand, 0.0, SQUEEZE + 0.10, [tokens.mana, tokens.mana_edge], func(t: float) -> Dictionary:
		return {"size": 0.16 * size * (1.0 - 0.55 * smoothstep(0.0, 0.4, t)), "torn": 0.4, "core": 0.5, "strength": 0.8 * smoothstep(0.0, 0.15, t) * (1.0 - smoothstep(0.35, 1.0, t))}, rng)
	var shell := stage.take(stage.shocks, SQUEEZE + 0.02, true)
	Stage.tune(shell, {"direction": event.direction, "depth": -0.5, "body_color": tokens.vapour, "seed": rng.randf(), "center": hand})
	stage.start(shell, 0.0, SQUEEZE + 0.02, func(age: float) -> void:
		var t := age / (SQUEEZE + 0.02)
		Stage.tune(shell, {"radius": lerpf(0.34, 0.14, t) * size, "bend": 1.0 * smoothstep(0.0, 0.3, t), "vapour": 0.35, "flow": age}))

func _front(event: Dictionary, size: float, gap: float, reach: float, index: int, rng: RandomNumberGenerator) -> void:
	var lag := 0.055 * index
	var shell := stage.take(stage.shocks, SQUEEZE + lag + RUN, true)
	var weight := 1.0 - 0.45 * index
	var direction: Vector3 = event.direction
	Stage.tune(shell, {"direction": direction, "depth": 0.42, "body_color": stage.tokens.vapour, "seed": rng.randf()})
	stage.start(shell, SQUEEZE + lag, RUN, func(age: float) -> void:
		var far := run(age, reach)
		var fade := pow(1.0 - age / RUN, 1.1)
		# from the hand to the contact, then on along the push
		var at: Vector3 = event.source.lerp(event.target, minf(far / gap, 1.0)) + direction * maxf(far - gap, 0.0)
		Stage.tune(shell, {"center": at, "radius": (0.13 + 0.34 * far + 0.30 * maxf(far - gap, 0.0)) * sqrt(size) * (1.0 - 0.18 * index), "bend": weight * fade * minf(size, 1.5), "vapour": weight * fade * fade * 0.95, "flow": age * 3.0}))

## The front where it meets the ground.
func _roll(foot: Vector3, level: Vector3, size: float, reach: float, rise: float, run_up: float, rng: RandomNumberGenerator) -> void:
	var roll := stage.take(stage.fronts, SQUEEZE + RUN + 0.35, true)
	var tint := stage.dust_at(foot + level * reach * 0.5)
	Stage.tune(roll, {"origin": foot, "direction": level, "seed": rng.randf(), "body_color": tint.lightened(0.35), "spread": 0.80, "rise": rise, "run_up": run_up})
	roll.global_transform = Transform3D(Basis.from_scale(Vector3(reach * 2.4, 1.4 + 2.0 * absf(rise) * run_up, reach * 2.4)), foot)
	stage.start(roll, SQUEEZE, RUN + 0.35, func(age: float) -> void:
		Stage.tune(roll, {"front": run(age, reach), "strength": minf(1.2 + 0.4 * size, 2.0) * smoothstep(0.0, 0.05, age) * pow(1.0 - age / (RUN + 0.35), 1.3)}))

## The hit itself: matter jumps off the struck side, sideways along the surface, and a little of it comes back at the caster.
func _thump(event: Dictionary, size: float, gap: float, reach: float, rng: RandomNumberGenerator) -> void:
	var answer := Materials.of(event.material)
	var birth := stage.clock + SQUEEZE + when(gap, reach)
	var out: Vector3 = event.normal
	var chip_tint: Color = answer.chip
	var powder := chip_tint.lerp(stage.tokens.dust, 0.45).lightened(0.25)
	for i in int(20 * answer.dust * sqrt(size) * stage.tokens.dust_amount):
		var along := _around(out, rng)
		stage.puff(birth + rng.randf() * 0.03, event.target + out * 0.05 + along * rng.randf_range(0.02, 0.14), along * rng.randf_range(0.9, 2.4) * size + out * rng.randf_range(0.1, 0.6), rng.randf_range(0.35, 0.8), rng.randf_range(0.08, 0.17) * size, Stage.vary(powder, rng), -0.3, 4.0, 0.65, 1.5, rng)
	for i in int(answer.chips * sqrt(size)):
		var along := _around(out, rng)
		stage.chip(birth + rng.randf() * 0.02, event.target + out * 0.04 + along * 0.08, (along * rng.randf_range(0.6, 2.2) + out * rng.randf_range(0.5, 1.8) + Vector3.UP * rng.randf_range(0.4, 2.0)) * sqrt(size), rng.randf_range(0.6, 1.3), rng.randf_range(0.012, 0.030), Stage.vary(chip_tint, rng), event.base.y, rng)

static func _around(normal: Vector3, rng: RandomNumberGenerator) -> Vector3:
	var x := Stage.across(normal)
	return x.rotated(normal, rng.randf() * TAU)

## Tells the plants, every step while a front runs and once when it is over.
func advance() -> void:
	if _blow.is_empty(): return
	var age: float = stage.clock - _blow.born
	if age > RUN + 0.6:
		calm()
		return
	var from: Vector3 = _blow.from
	RenderingServer.global_shader_parameter_set(BLOW, Vector4(from.x, from.z, run(age, _blow.reach) + maxf(age - RUN, 0.0) * 1.5, 0.0 if age < 0.0 else _blow.strength * pow(1.0 - age / (RUN + 0.6), 0.8)))
	RenderingServer.global_shader_parameter_set(BLOW_WAY, Vector2(_blow.way.x, _blow.way.z))

func calm() -> void:
	_blow = {}
	RenderingServer.global_shader_parameter_set(BLOW, Vector4.ZERO)
