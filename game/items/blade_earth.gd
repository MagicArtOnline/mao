extends RefCounted
## The earth that is seen when the spade works: clods and dust where the blade goes in, a load on the blade, crumbs that fall off it, and
## the fall where it is put down. It hides the moment in which the ground changes. Only a picture, and none of it with reduced effects.
const ItemView = preload("res://look/item_view.gd")
const Shapes = preload("res://look/item_shapes.gd")
const Materials = preload("res://look/fx/materials.gd")
const Rules = preload("res://items/item_rules.gd")
## The middle of the blade in the drawing of the spade, and how large the load on it is (across, high, along), in metres.
const BLADE := Vector3(0, -0.42, 0)
const LOAD := Vector3(0.15, 0.075, 0.21)
## Seconds of the work in which there is earth on the blade, and in which crumbs fall off it; how many a second.
const ON_BLADE := {"cut": [Rules.DIG_SECONDS, 0.64], "fill": [0.0, Rules.FILL_SECONDS + 0.05]}
const CRUMBS := {"cut": [0.30, 0.64, 26.0], "fill": [0.12, Rules.FILL_SECONDS + 0.05, 90.0]}
const SHRINK := 0.10
## Dust starts this much before the ground changes, so that it is there when it does.
const EARLY := 0.05
## New earth reaches about this far out of the ground: there it comes down. And so long after the change it is the earth that is looked at.
const GROWS := 0.85
const COVERS := 0.35
## A whole patch of ground changes when it is put on, in digging only the bite: how much wider the dust is, and how thick.
const WIDE := {"cut": 1.0, "fill": 1.7}
const THICK := {"cut": 0.7, "fill": 0.95}
const PUFFS := 22
const CLODS := 14

var _lab
var _rng := RandomNumberGenerator.new()
var _loads: Array[Node3D] = []
var _work := ""
var _age := 0.0
var _owed := 0.0
var _ground := 0.0
var _until := 0.0
var _clod := Color.BLACK

func _init(lab) -> void:
	_lab = lab
	_rng.seed = 5

## The spade as others see it, and the one before the eyes: each has its own load.
func on_spades(spades: Array[Node3D]) -> void:
	stop()
	_loads.clear()
	for spade in spades:
		var load_on_it := ItemView.node(_lab.look, "earth", 0, 1, false, false)
		load_on_it.visible = false
		spade.add_child(load_on_it)
		_loads.append(load_on_it)

func off_spades() -> void:
	stop()
	_loads.clear()

## at, out: the ground that is dug or put on, and the way out of it. wait: seconds until it changes.
func start(tool: String, at: Vector3, out: Vector3, wait: float) -> void:
	stop()
	if _lab.fx.limiter.reduce: return
	_work = tool
	_age = 0.0
	_owed = 0.0
	_ground = at.y - 0.1
	_until = _lab.fx.clock + wait + COVERS
	var loose: Color = _lab.fx.dust_at(at)
	_clod = Materials.of("earth").chip.darkened(0.22).lerp(loose, 0.12)
	# dug earth is damp and dark: its dust is not that of the dry path
	_burst(at + out * GROWS if tool == "fill" else at, out, loose.lerp(_clod, 0.72).lerp(Color(0.27, 0.27, 0.29), 0.7), maxf(wait - EARLY, 0.0))

## Whether the change of the ground is still being covered.
func flies() -> bool: return _lab.fx.clock < _until

func stop() -> void:
	_work = ""
	_until = 0.0
	for one in _loads:
		if is_instance_valid(one): one.visible = false

func _burst(at: Vector3, out: Vector3, tint: Color, wait: float) -> void:
	var fx = _lab.fx
	var birth: float = fx.clock + wait
	var side: Vector3 = fx.across(out)
	var up := side.cross(out).normalized()
	var wide: float = WIDE[_work]
	for i in int(PUFFS * fx.tokens.dust_amount):
		var turn := _rng.randf() * TAU
		var way := side * cos(turn) + up * sin(turn)
		fx.puff(birth + _rng.randf() * 0.05, at + way * _rng.randf_range(0.05, 0.5) * wide + out * 0.12, way * _rng.randf_range(0.1, 0.6) + out * _rng.randf_range(0.1, 0.5) + Vector3.UP * 0.2,
			_rng.randf_range(0.45, 0.95), _rng.randf_range(0.20, 0.36) * wide, fx.vary(tint, _rng), -0.2, 2.6, THICK[_work] * _rng.randf_range(0.8, 1.0), 1.0, _rng)
	for i in CLODS:
		var turn := _rng.randf() * TAU
		var way := side * cos(turn) + up * sin(turn)
		fx.chip(birth + 0.03 + _rng.randf() * 0.05, at + way * _rng.randf_range(0.05, 0.35) * wide + out * 0.08, way * _rng.randf_range(0.2, 0.9) + out * _rng.randf_range(0.2, 0.8) + Vector3.UP * _rng.randf_range(0.6, 1.8),
			_rng.randf_range(0.5, 1.0), _rng.randf_range(0.014, 0.036), fx.vary(_clod, _rng), _ground, _rng)

## After the spade has its place for this step. before_eyes: which of the two is seen.
func advance(before_eyes: bool, delta: float) -> void:
	if _work == "" or _loads.is_empty(): return
	_age += delta
	var on: Array = ON_BLADE[_work]
	var share := smoothstep(0.0, SHRINK * 0.5, _age - on[0] + 0.02) * (1.0 - smoothstep(on[1] - SHRINK, on[1], _age))
	for i in _loads.size():
		_loads[i].visible = share > 0.01 and before_eyes == (i == 1)
		if _loads[i].visible: _lay(_loads[i], share)
	var crumbs: Array = CRUMBS[_work]
	if _age >= crumbs[0] and _age < crumbs[1]: _crumble(_loads[int(before_eyes)], crumbs[2] * delta)
	if _age > maxf(on[1], crumbs[1]): _work = ""

## On the side of the blade that is up now.
func _lay(one: Node3D, share: float) -> void:
	var up := 1.0 if one.get_parent_node_3d().global_basis.z.y >= 0.0 else -1.0
	var whole := Shapes.size("earth")
	one.transform = Transform3D(Basis(Vector3.RIGHT * up * LOAD.x / whole.x, Vector3.BACK * up * LOAD.y / whole.y, Vector3.DOWN * LOAD.z / whole.z) * Basis.from_scale(Vector3.ONE * share), BLADE + Vector3.BACK * up * LOAD.y * 0.3)

func _crumble(from: Node3D, count: float) -> void:
	_owed += count
	while _owed >= 1.0:
		_owed -= 1.0
		var at: Vector3 = from.get_parent_node_3d().global_transform * (BLADE + Vector3(_rng.randf_range(-0.07, 0.07), _rng.randf_range(-0.12, 0.12), 0.0))
		_lab.fx.chip(_lab.fx.clock, at, Vector3(_rng.randfn() * 0.18, -0.2, _rng.randfn() * 0.18), _rng.randf_range(0.5, 0.9), _rng.randf_range(0.010, 0.026), _lab.fx.vary(_clod, _rng), _ground, _rng)
