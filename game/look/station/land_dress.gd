extends RefCounted
## Makes what LandDress.cs needs to dress generated land: the materials of the ground and the water, and a mesh for every shape that
## regions.gd names, simpler with every level of detail.
const Regions = preload("res://look/station/regions.gd")
const Paint = preload("res://look/station/paint.gd")
const Plants = preload("res://look/station/plants.gd")
const Kit = preload("res://look/station/mesh_kit.gd")
const LandDress = preload("res://look/station/LandDress.cs")
## The levels of detail that get things at all; beyond them the ground alone is drawn.
const LEVELS := 4

var _paint: Paint
var _kinds: Array = []

## amount: 1 for the full meadow, less for a lighter one.
static func make(paint: Paint, amount: float) -> LandDress:
	return new()._make(paint, amount)

func _make(paint: Paint, amount: float) -> LandDress:
	_paint = paint
	var grass := [
		_kind(paint.once("near_clump", Plants.blade_clump.bind(7, 2)), paint.shared("grass", {"fade": Plants.NEAR_GRASS}, "grass_near"), false, Plants.NEAR_GRASS.y + 6.0, true),
		_kind(paint.once("far_clump", Plants.blade_clump.bind(6, 1)), paint.shared("grass", {"fade": Plants.FAR_GRASS}, "grass_far"), false, Plants.FAR_GRASS.y + 12.0, true)]
	var shapes := {"conifer": _conifer(), "bush": _bush(Color(0.20, 0.235, 0.15), Color(0.42, 0.435, 0.29)), "marsh_bush": _bush(Color(0.15, 0.155, 0.085), Color(0.345, 0.335, 0.17)),
		"drowned": _drowned(), "boulder": _boulder(), "slate": _slate(), "shards": _shards()}
	var dress := LandDress.new()
	dress.Setup(_ground("land"), _ground("land_fading"), paint.shared("water"), _kinds, Regions.GROUNDS, Regions.REGIONS, shapes, grass, amount, Vector2(Paint.WIND.x, Paint.WIND.y))
	return dress

## Returns the number of the kind.
func _kind(mesh: Mesh, material: Material, shadow: bool, reach: float = 0.0, custom: bool = false) -> int:
	_kinds.append({"mesh": mesh, "material": material, "shadow": shadow, "reach": reach, "custom": custom})
	return _kinds.size() - 1

func _ground(shader: String) -> ShaderMaterial:
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	var traits := PackedVector3Array()
	for row in Regions.GROUNDS:
		low.append(Vector3(row.low.r, row.low.g, row.low.b))
		high.append(Vector3(row.high.r, row.high.g, row.high.b))
		traits.append(Vector3(row.rough, row.strata, row.relief))
	return _paint.mat(shader, {"low": low, "high": high, "traits": traits})

# Every shape is a list per level of detail of the kinds that make it up.

func _conifer() -> Array:
	var needle := _paint.mat("leaf", {"leaf_tex": Kit.leaf_texture(true), "dark": Color(0.15, 0.195, 0.155), "light": Color(0.36, 0.415, 0.28), "sway": 0.10})
	var trunk := Kit.new(1)
	trunk.tube(PackedVector3Array([Vector3(0, -0.4, 0), Vector3(0, 2.0, 0), Vector3(0, 5.6, 0)]), PackedFloat32Array([0.17, 0.12, 0.03]), 6, Color("5a483b"))
	var simple := _kind(Plants.conifer_mesh(72, 8, 7.0, 5.0, 1), needle, false)
	return [[_kind(Plants.conifer_mesh(70, 19, 11.0, 6.0, 2), needle, true), _kind(trunk.mesh(), _paint.shared("wood"), false)], [_kind(Plants.conifer_mesh(70, 12, 8.0, 5.0, 1), needle, false)], [simple], [simple]]

func _bush(dark: Color, light: Color) -> Array:
	var leaf := _paint.mat("leaf", {"leaf_tex": _paint.once("broad_leaf", Kit.leaf_texture.bind(false)), "dark": dark, "light": light, "sway": 0.16})
	var out := []
	for detail in [[40, 0.30], [12, 0.52]]:
		var kit := Kit.new(61)
		for q in [Vector3(0, 0.30, 0), Vector3(0.45, 0.20, 0.12), Vector3(-0.38, 0.22, 0.2), Vector3(0.05, 0.18, -0.42)]:
			kit.clump(q, Vector3(0.46, 0.34, 0.44), Vector3(0, 0.1, 0), detail[0], detail[1], 0.25)
		out.append([_kind(kit.mesh(), leaf, false)])
	return out + [[], []]

## A tree the water has killed: a bent grey trunk with a few broken arms, and moss hanging from them.
func _drowned() -> Array:
	var out := []
	for sides in [8, 5, 3]:
		var kit := Kit.new(83)
		var bark := Color("5b5449")
		var spine := PackedVector3Array([Vector3(0, -0.5, 0), Vector3(0.12, 1.2, 0.05), Vector3(0.05, 2.6, 0.22), Vector3(0.42, 3.9, 0.3), Vector3(0.5, 5.2, 0.12)])
		kit.tube(spine, PackedFloat32Array([0.46, 0.24, 0.19, 0.13, 0.05]), sides, bark, 0.06 if sides > 3 else 0.0)
		var arms := [[1.75, 0.4, 1.5], [2.6, 2.5, 1.9], [3.3, 4.3, 1.6], [4.0, 5.6, 1.2], [4.4, 1.5, 0.9]]
		for arm in arms.slice(0, 5 if sides > 3 else 3):
			var k := clampi(int(arm[0] / 1.3), 0, 3)
			var from: Vector3 = spine[k].lerp(spine[k + 1], clampf(arm[0] / 1.3 - k, 0.0, 1.0))
			var out_way := Vector3(cos(arm[1]), 0.25, sin(arm[1]))
			var elbow: Vector3 = from + out_way * arm[2] * 0.55
			var tip: Vector3 = from + out_way * arm[2] + Vector3(0, 0.55, 0)
			kit.tube(PackedVector3Array([from, elbow, tip]), PackedFloat32Array([0.10, 0.06, 0.02]), maxi(3, sides - 3), bark)
			for i in (3 if sides > 5 else 1):
				var at := from.lerp(elbow, 0.45 + 0.3 * i)
				_strip(kit, at, kit.rng.randf_range(0.5, 1.1), 0.10 if sides > 5 else 0.22, kit.rng.randf() * TAU)
		out.append([_kind(kit.mesh(), _paint.shared("wood"), sides == 8)])
	return out + [out[2]]

## A ragged ribbon of moss hanging from a branch, seen from both sides.
static func _strip(kit: Kit, at: Vector3, length: float, width: float, turn: float) -> void:
	var side := Vector3(cos(turn), 0, sin(turn)) * width
	var face := Vector3(-sin(turn), 0.3, cos(turn)).normalized()
	for way in [1.0, -1.0]:
		var ids := []
		for corner in [at - side, at + side, at + Vector3(side.x * 0.3, -length, side.z * 0.3)]: ids.append(kit.vert(corner, face * way, Vector2.ZERO, Color("6d6b48")))
		kit.tri(ids[0], ids[1], ids[2])

func _boulder() -> Array:
	var stone := _paint.mat("rock")
	var out := []
	for detail in [2, 1]:
		var kit := Kit.new(41)
		kit.rock(Transform3D(Basis.from_scale(Vector3.ONE * 0.62), Vector3(0, 0.25, 0)), kit.stone_planes(), detail, 14.0, 0.03)
		out.append([_kind(kit.mesh(), stone, detail == 2)])
	return out + [out[1], []]

## Upright plates of dark slate, leaning on each other the way the crest runs.
func _slate() -> Array:
	var stone := _paint.mat("rock", {"base": Color(0.29, 0.305, 0.335), "moss": 0.35})
	var kit := Kit.new(47)
	for plate in [[Vector3(0, 0, 0), 0.17, 1.9, 0.62, 0.10], [Vector3(0.28, 0, 0.35), 0.13, 1.35, 0.5, 0.22], [Vector3(-0.30, 0, -0.25), 0.15, 1.05, 0.55, -0.06], [Vector3(0.52, 0, -0.2), 0.10, 0.7, 0.4, 0.34]]:
		_prism(kit, Transform3D(Basis(Vector3.FORWARD, plate[4]) * Basis(Vector3.UP, kit.rng.randf_range(-0.2, 0.2)), plate[0]), Vector2(plate[1], plate[3]), plate[2], 4, 0.55)
	var kind := _kind(kit.mesh(), stone, true)
	return [[kind], [kind], [kind], [kind]]

## A burst of dark glass, pointed and polished.
func _shards() -> Array:
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.055, 0.10, 0.10)
	glass.roughness = 0.12
	glass.metallic_specular = 0.8
	var kit := Kit.new(53)
	for i in 6:
		var a := i * 2.4
		var tilt := 0.12 + 0.13 * i
		var turn := Basis(Vector3(-sin(a), 0, cos(a)).normalized(), -tilt)
		_prism(kit, Transform3D(turn, Vector3(cos(a), 0, sin(a)) * 0.10 * i), Vector2.ONE * (0.24 - 0.022 * i), 2.1 - 0.24 * i, 5, 0.12)
	var kind := _kind(kit.mesh(), glass, true)
	return [[kind], [kind], [kind], []]

## A flat-sided column that narrows to top (a share of its foot), with a slanting end.
static func _prism(kit: Kit, at: Transform3D, half: Vector2, tall: float, sides: int, top: float) -> void:
	var low := []
	var high := []
	for i in sides:
		var a := TAU * (i + 0.5) / sides
		var foot := Vector2(cos(a) * half.x, sin(a) * half.y) * 1.3
		low.append(at * Vector3(foot.x, -0.4, foot.y))
		high.append(at * Vector3(foot.x * top, tall * (1.0 + 0.16 * sin(a)), foot.y * top))
	var middle := at * Vector3(0, tall * 1.02, 0)
	for i in sides:
		var j := (i + 1) % sides
		var out: Vector3 = ((low[i] + low[j]) * 0.5 - at.origin) * Vector3(1, 0, 1)
		var normal: Vector3 = (high[i] - low[i]).cross(low[j] - low[i]).normalized()
		if normal.dot(out) < 0.0: normal = -normal
		var ids := [kit.vert(low[i], normal, Vector2.ZERO, Color(0.2, 0, 0)), kit.vert(low[j], normal, Vector2.ZERO, Color(0.2, 0, 0)),
			kit.vert(high[j], normal, Vector2.ZERO, Color(0.75, 1, 0)), kit.vert(high[i], normal, Vector2.ZERO, Color(0.75, 1, 0))]
		kit.quad(ids[0], ids[1], ids[2], ids[3])
		var lid: Vector3 = (high[j] - middle).cross(high[i] - middle).normalized()
		if lid.dot(at.basis.y) < 0.0: lid = -lid
		kit.tri(kit.vert(high[i], lid, Vector2.ZERO, Color(0.6, 1, 0)), kit.vert(high[j], lid, Vector2.ZERO, Color(0.6, 1, 0)), kit.vert(middle, lid, Vector2.ZERO, Color(0.4, 1, 0)))
