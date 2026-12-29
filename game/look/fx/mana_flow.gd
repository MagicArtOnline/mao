extends RefCounted
## Mana on its way from the world into a person: slow strands that rise from the ground and come out of the air, and motes between them.
## Near a strong place they come from there, and further off they still bend its way. How many and how bright follows the rate that the
## model takes in. It has its own nodes, so spells and strands never take each other's.
const Stage = preload("res://look/fx/fx_stage.gd")
## Grass and leaves lean towards the person (look/station/shaders/wind.gdshaderinc): (x, z, metres, strength).
const DRAW := "mao_draw"
const DRAW_REACH := 3.4
## No brighter than white even where a look glows: this is no spell.
const GAIN := 1.0
const STRANDS := 18
## Seconds a strand takes to arrive, and the seconds between two at the slowest and at the strongest rate.
const TRAVEL := Vector2(3.6, 5.4)
const PAUSE := Vector2(0.55, 0.24)
## Mana per second at which the picture is at its fullest.
const FULL_RATE := 3.4
## Metres from the person where strands begin, and how far off a strong place still sends its own.
const NEAR := Vector2(1.8, 5.0)
const FAR := 11.0
## Seconds between two drifting motes while nobody sits: only the bend towards a strong place is shown then.
const HINT_PAUSE := 0.55
const HINT_SPEED := 0.9
const WIDTH := Vector2(0.030, 0.065)
## Share of everything that is left with "reduce flashes" on.
const CALMER := 0.55

## One strand on its way: its node, its curve seen from the person, and its time.
class Strand:
	var node: MeshInstance3D
	var from: Vector3
	var lift: Vector3
	var bend: Vector3
	var age := 0.0
	var life := 0.0
	var width := 0.0
	var strength := 0.0

var stage: Stage
var strands: Array[Strand] = []
var _rng := RandomNumberGenerator.new()
var _next := 0.0
var _next_mote := 0.0

func _init(fx_stage: Stage) -> void:
	stage = fx_stage
	_rng.seed = 5
	var strip := Stage._grid(Stage.SEGMENTS, 1)
	for i in STRANDS:
		var strand := Strand.new()
		strand.node = stage.new_node(strip, preload("res://look/fx/thread.gdshader"), 3)
		strand.node.visible = false
		strands.append(strand)

func clear() -> void:
	for strand in strands:
		strand.life = 0.0
		strand.node.visible = false
	RenderingServer.global_shader_parameter_set(DRAW, Vector4.ZERO)

func on_the_way() -> int:
	return strands.filter(func(s: Strand) -> bool: return s.life > 0.0).size()

## now: chest, ground (height under the person), ahead (the way they face), calm 0..1 (seated), breath 0..1, inhaling, rate (mana per second),
## full, reach 0..1 (of a strong place, here), pull 0..1 and toward (the strong place felt from afar).
func advance(delta: float, now: Dictionary) -> void:
	var amount: float = sqrt(clampf(now.rate / FULL_RATE, 0.0, 1.0)) * (0.5 if now.full else 1.0)
	var weight := CALMER if stage.limiter.reduce else 1.0
	RenderingServer.global_shader_parameter_set(DRAW, Vector4(now.chest.x, now.chest.z, DRAW_REACH, now.calm * (0.25 + 0.75 * now.breath) * (0.55 + 0.45 * amount)))
	_next -= delta
	if _next <= 0.0 and now.calm > 0.6:
		# more of it comes with the breath in
		_next = lerpf(PAUSE.x, PAUSE.y, amount) * (0.8 if now.inhaling else 1.5) / weight
		_send(now, amount)
	_next_mote -= delta
	if _next_mote <= 0.0: _motes(now, amount, weight)
	for strand in strands:
		if strand.life <= 0.0: continue
		strand.age += delta
		if strand.age >= strand.life:
			strand.life = 0.0
			strand.node.visible = false
			continue
		_draw(strand, now, weight)

func _send(now: Dictionary, amount: float) -> void:
	var free := strands.filter(func(s: Strand) -> bool: return s.life <= 0.0)
	if free.is_empty(): return
	var strand: Strand = free[0]
	var way: Vector3 = Stage.flat(now.ahead).rotated(Vector3.UP, _rng.randfn(0.0, 0.85))
	var to_place := Vector3(now.toward.x - now.chest.x, 0.0, now.toward.z - now.chest.z)
	var far := to_place.length()
	var down: float = now.ground - now.chest.y
	var from_place: bool = far > 0.5 and _rng.randf() < now.pull * 0.45 + now.reach * 0.35
	if from_place:
		way = to_place / far
		strand.from = way.rotated(Vector3.UP, _rng.randfn(0.0, 0.10)) * minf(far, FAR) + Vector3.UP * (down + _rng.randf_range(0.15, 0.9))
	elif _rng.randf() < 0.62: strand.from = way * _rng.randf_range(NEAR.x, NEAR.y) + Vector3.UP * (down + 0.02)
	else: strand.from = way * _rng.randf_range(NEAR.y, NEAR.y * 1.6) + Vector3.UP * _rng.randf_range(0.5, 1.9)
	# off to one side first, then in: nothing in it is straight
	var side := way.cross(Vector3.UP) * _rng.randf_range(-1.0, 1.0)
	var lean: Vector3 = to_place / maxf(far, 0.01) * now.pull * (1.0 - now.reach) * 1.6
	strand.lift = strand.from * 0.72 + side * 0.7 + lean + Vector3.UP * _rng.randf_range(0.25, 0.8)
	strand.bend = strand.from.normalized() * 0.55 - side * 0.35 + lean * 0.3 + Vector3.UP * _rng.randf_range(0.0, 0.16)
	strand.age = 0.0
	strand.life = _rng.randf_range(TRAVEL.x, TRAVEL.y) * lerpf(1.1, 0.85, amount)
	strand.width = _rng.randf_range(WIDTH.x, WIDTH.y) * lerpf(0.8, 1.35, amount)
	strand.strength = lerpf(0.70, 1.0, amount) * _rng.randf_range(0.75, 1.0)
	Stage.tune(strand.node, {"seed": _rng.randf(), "gain": GAIN, "body_color": stage.tokens.mana.lerp(stage.tokens.mana_edge, _rng.randf() * 0.5)})

func _draw(strand: Strand, now: Dictionary, weight: float) -> void:
	var t := strand.age / strand.life
	var chest: Vector3 = now.chest
	strand.node.visible = true
	Stage.tune(strand.node, {"p0": chest + strand.from, "p1": chest + strand.lift, "p2": chest + strand.bend, "p3": chest,
		"head": smoothstep(-0.05, 0.80, t), "tail": smoothstep(0.28, 1.12, t), "flow": strand.age, "width": strand.width,
		"strength": strand.strength * weight * now.calm * (0.7 + 0.3 * now.breath) * smoothstep(0.0, 0.18, t) * (1.0 - smoothstep(0.80, 1.0, t))})

func _motes(now: Dictionary, amount: float, weight: float) -> void:
	var tint: Color = stage.tokens.mana.lightened(_rng.randf() * 0.35)
	if now.calm > 0.6:
		_next_mote = lerpf(0.34, 0.09, amount) / weight
		var way := Vector3(_rng.randfn(), 0.0, _rng.randfn()).normalized() * _rng.randf_range(0.8, 3.4)
		var from: Vector3 = Vector3(now.chest.x, now.ground + 0.05, now.chest.z) + way + Stage.flat(now.ahead) * 0.9
		var life := _rng.randf_range(1.8, 3.0)
		_mote(from, (now.chest - from) / life * 0.8, life, _rng.randf_range(0.006, 0.012), tint)
		return
	_next_mote = HINT_PAUSE / weight * lerpf(1.6, 0.5, now.pull)
	if now.pull <= 0.0: return
	# nobody sits: a few motes go by, and they all go one way
	var from: Vector3 = Vector3(now.chest.x, now.ground, now.chest.z) + Stage.flat(now.ahead).rotated(Vector3.UP, _rng.randfn(0.0, 0.6)) * _rng.randf_range(1.8, 5.5) + Vector3.UP * _rng.randf_range(0.2, 1.7)
	var toward := Vector3(now.toward.x - from.x, 0.0, now.toward.z - from.z)
	_mote(from, toward.limit_length(1.0) * HINT_SPEED * _rng.randf_range(0.7, 1.3) + Vector3.UP * 0.08, _rng.randf_range(2.2, 3.6), _rng.randf_range(0.005, 0.009) * lerpf(0.8, 1.4, now.pull), tint)

func _mote(from: Vector3, velocity: Vector3, life: float, size: float, tint: Color) -> void:
	stage.sparks.emit(stage.clock, stage.clock, from, velocity, life, size, tint, 0.0, 0.05, _rng.randf(), Color(-1.0, -1.0, 0.0, 0.10))
