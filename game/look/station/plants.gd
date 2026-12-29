extends "res://look/station/piece.gd"
## What grows: two kinds of tree (leaning broadleaves near the station, conifers in the middle distance), bushes and dry grass.
## Everything reads the one wind. Nothing stands in the play space, and tall crowns keep clear of it.
## The meadow and the forest are scattered square by square: what stands on a square depends on its place and the seed alone, so
## squares can be made in any order, on any thread, for any part of the world (meadow_rows, forest_rows).
const ManaPlaces = preload("res://scripts/mana_places.gd")
const TILE := 16.0
## Metres round the shard and round the old trunk where nothing grows, and the share of the meadow that still stands in the frost,
## where it is thickest: at the edge.
const PLACE_CLEAR := 1.0
const FROST_LEFT := 0.55
const GRASS_STRIPS := int(Land.SIZE / TILE)
## Squares of forest: small ones that swap to simpler trees with the distance, big ones too far away for more than the simplest.
const GROVE := 32.0
const FOREST := 96.0
const FOREST_REACH := 300.0
## Metres from the viewer to the middle of a grove at which its trees become simpler.
const FULL_TREES := 42.0
const PLAIN_TREES := 92.0
## Where each layer of grass begins to thin out and where it is gone, in metres from the viewer.
const NEAR_GRASS := Vector2(6.0, 15.0)
const FAR_GRASS := Vector2(16.0, 38.0)
## Clumps tried per square metre: by the yard and far from it in the near layer, and in the far layer.
const NEAR_CLUMPS := Vector2(50.0, 26.0)
const FAR_CLUMPS := 9.5

func _tree_meshes(seed_value: int, tall: float, lean: float) -> Array:
	var b := Kit.new(seed_value)
	var l := Kit.new(seed_value + 100)
	var bark := Color("6a5444")
	var pts := PackedVector3Array()
	var rad := PackedFloat32Array()
	for i in 9:
		var t := i / 8.0
		pts.append(Vector3(lean * t * t * tall * 0.5 + sin(t * 4.0 + seed_value) * 0.13, -0.3 + t * tall * 0.82, cos(t * 3.0 + seed_value) * 0.12 * t))
		rad.append(lerpf(0.23, 0.07, pow(t, 0.8)) + 0.24 * exp(-t * 11.0))
	b.tube(pts, rad, 11, bark, 0.13)
	var crown := Vector3(lean * tall * 0.42, tall * 0.92, 0)
	var ends := [pts[8] + Vector3(0.1, 0.25, 0)]
	var n := 7
	for i in n:
		var t := lerpf(0.46, 0.92, i / float(n - 1))
		var k := int(t * 8.0)
		var from := pts[k].lerp(pts[mini(k + 1, 8)], t * 8.0 - k)
		var a := i * 2.4 + seed_value
		var reach := lerpf(tall * 0.36, tall * 0.16, i / float(n - 1)) * b.rng.randf_range(0.85, 1.15)
		var dir := Vector3(cos(a), 0, sin(a) * 0.95)
		var mid := from + dir * reach * 0.5 + Vector3.UP * reach * 0.22 + Vector3(lean * 0.3, 0, 0)
		var end := from + dir * reach + Vector3.UP * reach * 0.62 + Vector3(lean * 0.8, 0, 0)
		b.tube(PackedVector3Array([from, mid, end]), PackedFloat32Array([0.085, 0.06, 0.028]), 7, bark, 0.08)
		ends.append(end)
	for e in ends:
		var s := l.rng.randf_range(0.80, 1.12) * tall / 5.4
		l.clump(e + Vector3(0, 0.12, 0), Vector3(1.05, 0.60, 1.0) * s, crown, 105, 0.50 * tall / 5.4, 0.55)
		for q in 2:
			var o := Vector3(l.rng.randf_range(-1, 1), l.rng.randf_range(-0.15, 0.55), l.rng.randf_range(-1, 1)) * 0.95 * s
			l.clump(e + o, Vector3(0.58, 0.36, 0.55) * s, crown, 34, 0.42 * tall / 5.4, 0.7)
	return [b.mesh(), l.mesh()]


## A conifer of so many layers with so many boughs in the lowest and highest one. folds: 2 for boughs that droop, 1 for flat ones.
## Fewer boughs are wider ones, so the outline and the weight of the tree stay the same.
static func conifer_mesh(seed_value: int, layers: int, low: float, high: float, folds: int) -> ArrayMesh:
	var b := Kit.new(seed_value)
	for i in layers:
		var t := i / float(layers - 1)
		var y := lerpf(0.9, 5.7, pow(t, 0.9))
		var reach := lerpf(1.60, 0.34, pow(t, 0.95)) * b.rng.randf_range(0.88, 1.12)
		var count := int(lerpf(low, high, t))
		for k in count:
			var a := TAU * k / count + i * 1.1 + b.rng.randf_range(-0.2, 0.2)
			var out := Vector3(cos(a), 0, sin(a))
			var side := Vector3(-sin(a), 0, cos(a))
			var r := reach * b.rng.randf_range(0.85, 1.12)
			var p0 := Vector3(0, y + 0.10, 0)
			# fewer layers hang lower, so no sky shows between them
			var droop := maxf(r * 0.42, 4.8 / layers * 1.5 * lerpf(1.0, 0.7, t)) if folds == 1 else r * 0.42
			var w := r * 0.36 * lerpf(1.0, 11.0 / low, 0.75)
			var nn := (out * 0.75 + Vector3.UP * 0.62).normalized()
			var lit := clampf(0.22 + 0.5 * t + b.rng.randf() * 0.12, 0, 1)
			var ids := []
			for q in folds + 1:
				var f := q / float(folds)
				var p := p0 + out * r * f + Vector3(0, -droop * pow(f, 1.6 if folds > 1 else 1.0), 0)
				for s in [-1.0, 1.0]:
					var drop := Vector3(0, -absf(w) * 0.22, 0)
					ids.append(b.vert(p + side * s * w + drop, (nn + side * s * 0.35).normalized(), Vector2(0.5 + 0.5 * s, lerpf(1.0, 0.03, f)), Color(lit * lerpf(0.45, 1.15, f), 0.5, 0.3 * t + 0.25 * f)))
			for q in folds: b.idx.append_array([ids[q * 2], ids[q * 2 + 1], ids[q * 2 + 3], ids[q * 2], ids[q * 2 + 3], ids[q * 2 + 2]])
	return b.mesh()

## blades: how many; bends: pieces per blade under its tip.
static func blade_clump(blades: int, bends: int) -> ArrayMesh:
	var b := Kit.new(5)
	for k in blades:
		var a := k * 2.399
		var out := Vector3(cos(a), 0, sin(a))
		var root := out * 0.42 * sqrt(k / float(blades) + 0.05)
		var tall := b.rng.randf_range(0.62, 1.05)
		var bend := b.rng.randf_range(0.12, 0.42)
		var ids := []
		for q in bends + 2:
			var t := q / float(bends + 1)
			var p := root + out * bend * t * t + Vector3.UP * tall * (t - 0.12 * t * t)
			ids.append(b.vert(p, out, Vector2(-1, t), Color.WHITE))
			if q <= bends: ids.append(b.vert(p, out, Vector2(1, t), Color.WHITE))
		for q in bends: b.idx.append_array([ids[q * 2], ids[q * 2 + 1], ids[q * 2 + 3], ids[q * 2], ids[q * 2 + 3], ids[q * 2 + 2]])
		b.idx.append_array([ids[bends * 2], ids[bends * 2 + 1], ids[bends * 2 + 2]])
	return b.mesh()


func trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var bark := paint.mat("wood")
	var leaves := Kit.leaf_texture(false)
	var leaf := paint.mat("leaf", {"leaf_tex": leaves, "dark": Color(0.215, 0.255, 0.16), "light": Color(0.43, 0.45, 0.29)})
	var kinds := [_tree_meshes(3, 5.6, 0.16), _tree_meshes(8, 6.6, 0.10), _tree_meshes(14, 4.7, 0.22)]
	var stems := [[], [], []]
	for spot in [[-17.6, -13.5, 1], [-18.4, -6.0, 0], [-17.4, 5.6, 1], [-9.0, -25.5, 1], [-13.4, -23.0, 0], [18.8, -19.0, 1], [19.0, -9.6, 0], [16.6, 2.6, 2],
			[11.4, -25.5, 0], [-3.4, 13.8, 2], [9.8, 14.2, 1], [-11.5, 15.0, 0], [20.5, 8.0, 0], [24.0, -14.0, 1]]:
		var at := Transform3D(Basis(Vector3.UP, rng.randf_range(-0.5, 0.5)).scaled(Vector3.ONE * rng.randf_range(0.92, 1.18)), ground(Vector2(spot[0], spot[1])))
		stems[spot[2]].append(at)
		add(kinds[spot[2]][1], leaf, at)
	for i in 3: Paint.add_many(root, kinds[i][0], bark, stems[i])
	var bush := Kit.new(61)
	for q in [Vector3(0, 0.30, 0), Vector3(0.45, 0.20, 0.12), Vector3(-0.38, 0.22, 0.2), Vector3(0.05, 0.18, -0.42)]:
		bush.clump(q, Vector3(0.46, 0.34, 0.44), Vector3(0, 0.1, 0), 58, 0.30, 0.25)
	var bushes := []
	for p in [Vector2(11.0, -15.6), Vector2(17.6, -12.0), Vector2(18.2, -13.0), Vector2(-13.0, -13.6), Vector2(-9.6, -13.2), Vector2(2.6, -20.6), Vector2(7.6, -20.4), Vector2(-7.4, -21.0),
			Vector2(-9.8, 7.8), Vector2(11.6, 6.8), Vector2(12.3, 6.0), Vector2(-17.0, -1.0), Vector2(14.6, -4.6), Vector2(4.2, 9.6), Vector2(-4.0, 9.8)]:
		bushes.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.5)), ground(p)))
	Paint.add_many(root, bush.mesh(), paint.mat("leaf", {"leaf_tex": leaves, "dark": Color(0.20, 0.235, 0.15), "light": Color(0.42, 0.435, 0.29), "sway": 0.16}), bushes)
	_forest(bark)

## The conifers of one square of the world: open ground near the station, thinner with the distance, clearings by noise.
func forest_rows(square: Rect2, seed_value: int = 7) -> Array:
	var rng := _dice(square, seed_value)
	var nearest := maxf((Land.CENTER.clamp(square.position, square.end) - Land.CENTER).length(), 27.0)
	var trees := []
	var tries := 146.0 / (nearest * nearest) * square.get_area()
	for i in int(tries) + (1 if rng.randf() < fmod(tries, 1.0) else 0):
		var p := square.position + Vector2(rng.randf(), rng.randf()) * square.size
		var keep := rng.randf()
		var turn := rng.randf() * TAU
		var s := rng.randf_range(0.85, 1.7)
		var tall := rng.randf_range(0.95, 1.35)
		var r := p.distance_to(Land.CENTER)
		if r < 27.0 or r > FOREST_REACH or not _own(p) or keep > nearest * nearest / (r * r): continue
		if land.noise(p.x * 0.45 + 300.0, p.y * 0.45) < 0.02 + 0.12 * Land.opening(p.x, p.y): continue
		if absf(p.x - Land.stream_x(p.y)) < 5.0 and r < 60.0: continue
		if r > 90.0: s *= 1.25
		trees.append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3(s, s * tall, s)), Vector3(p.x, land.far_height(p.x, p.y) - 0.3, p.y)))
	return trees

## Generated land brings its own trees; the station then plants only its own square.
func _own(p: Vector2) -> bool:
	return not land.around.is_valid() or maxf(absf(p.x - Land.CENTER.x), absf(p.y - Land.CENTER.y)) < Land.SIZE * 0.5

static func _dice(square: Rect2, seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, Vector2i(square.position.round()), Vector2i(square.size.round())])
	return rng

func _forest(bark: ShaderMaterial) -> void:
	var needle := paint.mat("leaf", {"leaf_tex": Kit.leaf_texture(true), "dark": Color(0.15, 0.195, 0.155), "light": Color(0.36, 0.415, 0.28), "sway": 0.10})
	var trunk := Kit.new(1)
	trunk.tube(PackedVector3Array([Vector3(0, -0.4, 0), Vector3(0, 2.0, 0), Vector3(0, 5.6, 0)]), PackedFloat32Array([0.17, 0.12, 0.03]), 6, Color("5a483b"))
	var stem := trunk.mesh()
	var full := [conifer_mesh(70, 19, 11.0, 6.0, 2), conifer_mesh(71, 19, 11.0, 6.0, 2)]
	var plain := [conifer_mesh(70, 12, 8.0, 5.0, 1), conifer_mesh(71, 12, 8.0, 5.0, 1)]
	var simple := conifer_mesh(72, 8, 7.0, 5.0, 1)
	var reach := 1 if land.around.is_valid() else int(ceil(FOREST_REACH / FOREST))
	for j in range(-reach, reach + 1):
		for i in range(-reach, reach + 1):
			var square := Rect2(Land.CENTER + (Vector2(i, j) - Vector2.ONE * 0.5) * FOREST, Vector2.ONE * FOREST)
			if absi(i) + absi(j) > 1:
				var trees := forest_rows(square)
				if not trees.is_empty(): Paint.add_many(root, simple, needle, trees, false)
				continue
			var per := int(FOREST / GROVE)
			for k in per * per:
				var trees := forest_rows(Rect2(square.position + Vector2(k % per, k / per) * GROVE, Vector2.ONE * GROVE))
				if trees.is_empty(): continue
				var kind := posmod(i + j + k, 2)
				var near := [Paint.add_many(root, full[kind], needle, trees, false), Paint.add_many(root, stem, bark, trees, false), Paint.add_many(root, plain[kind], needle, trees)]
				near[2].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				var middle := Paint.add_many(root, plain[kind], needle, trees, false)
				var back := Paint.add_many(root, simple, needle, trees, false)
				# one box for all of them, so that each step begins exactly where the last one ends
				var box: AABB = near[0].custom_aabb
				for node: MultiMeshInstance3D in near + [middle, back]: node.custom_aabb = box
				for node: MultiMeshInstance3D in near: node.visibility_range_end = FULL_TREES
				middle.visibility_range_begin = FULL_TREES
				middle.visibility_range_end = PLAIN_TREES
				back.visibility_range_begin = PLAIN_TREES

## A calm meadow over the finely drawn land. amount: 1 for the full picture, less for a lighter one.
func grass(amount: float) -> int:
	var planted := 0
	for strip in GRASS_STRIPS: planted += grass_strip(strip, amount)
	return planted

## One strip of the grass, so that a loading screen can move between them.
func grass_strip(strip: int, amount: float) -> int:
	var planted := 0
	var across := GRASS_STRIPS
	for i in range(strip * across, (strip + 1) * across):
		var square := Rect2(Land.CENTER - Vector2.ONE * Land.SIZE * 0.5 + Vector2(i % across, i / across) * TILE, Vector2.ONE * TILE)
		# the near layer in quarters: it is gone after a few steps, so less of it is drawn in vain
		for quarter in 4: planted += _plant(Rect2(square.position + Vector2(quarter % 2, quarter / 2) * TILE * 0.5, square.size * 0.5), amount, true)
		planted += _plant(square, amount, false)
	return planted

func _plant(square: Rect2, amount: float, near: bool) -> int:
	var rows := meadow_rows(square, amount, near)
	if rows.is_empty(): return 0
	var low := INF
	var high := -INF
	for i in range(7, rows.size(), 16):
		low = minf(low, rows[i])
		high = maxf(high, rows[i])
	var box := AABB(Vector3(square.position.x, low, square.position.y), Vector3(square.size.x, high - low + 1.0, square.size.y)).grow(0.5)
	fields(root, paint, rows if near else PackedFloat32Array(), PackedFloat32Array() if near else rows, box)
	return rows.size() / 16

## The clumps on one square of meadow: thicker towards the yard in the layer near the viewer, even in the layer that carries into
## the distance; none in water, on trodden earth, in the hut or on the site (earth.gd plants that).
func meadow_rows(square: Rect2, amount: float, near: bool, seed_value: int = 12) -> PackedFloat32Array:
	var rng := _dice(square, seed_value + (1 if near else 0))
	var rows := PackedFloat32Array()
	var hut := Transform3D(Basis(Vector3.UP, Land.HUT_YAW), Vector3(Land.HUT.x, 0, Land.HUT.y)).affine_inverse()
	var most := (NEAR_CLUMPS.x if near else FAR_CLUMPS) * amount
	for i in int(most * square.get_area()):
		var p := square.position + Vector2(rng.randf(), rng.randf()) * square.size
		var dice := [rng.randf(), rng.randf(), rng.randf(), rng.randf(), rng.randf()]
		if Land.SITE.has_point(p): continue
		if near and dice[0] * NEAR_CLUMPS.x > lerpf(NEAR_CLUMPS.x, NEAR_CLUMPS.y, smoothstep(2.0, 22.0, Land.away(p.x, p.y))): continue
		var cover := land.cover_at(p.x, p.y)
		if dice[1] < cover.a * 1.2 + cover.g * 2.0: continue
		if _on_strong_place(p, dice[4]): continue
		var bank := absf(p.x - Land.stream_x(p.y))
		if bank < 1.75: continue
		var in_hut := hut * Vector3(p.x, 0, p.y)
		if absf(in_hut.x) < 2.3 and absf(in_hut.z) < 1.9: continue
		var patch := land.noise(p.x * 2.6 + 20.0, p.y * 2.6)
		var tall := clampf(0.24 + patch * 0.34 - 0.05 + 0.15 * dice[2], 0.09, 0.50) * (1.0 - 0.5 * smoothstep(0.0, 0.8, cover.a))
		var reed := bank < 2.6 and patch > 0.05
		if reed: tall = lerpf(0.55, 0.95, dice[2])
		# low beside and in the play space, so nothing there is hidden
		tall = minf(tall, 0.11 + 0.06 * dice[3] + 0.20 * Land.away(p.x, p.y))
		var dry := clampf(0.5 + land.noise(p.x * 0.9, p.y * 0.9 + 90.0) + 0.36 * (dice[4] - 0.5), 0.0, 1.0)
		rows.append_array(clump_row(Vector3(p.x, land.height(p.x, p.y) - 0.015, p.y), tall, rng.randf() * TAU, dry, rng.randf(), 1.5 if reed else rng.randf_range(0.85, 1.2)))
	return rows

static func _on_strong_place(p: Vector2, dice: float) -> bool:
	for id in ManaPlaces.ROWS:
		if p.distance_to(ManaPlaces.ROWS[id].at) < PLACE_CLEAR: return true
	var out := p.distance_to(ManaPlaces.ROWS.frost.at) / ManaPlaces.FROST_STAIN
	return out < 1.0 and dice > FROST_LEFT * smoothstep(0.62, 1.0, out)

## One clump of a grass field: twelve floats of transform, then what the grass shader reads (dryness, random, width, height).
static func clump_row(at: Vector3, tall: float, turn: float, dry: float, random: float, width: float) -> PackedFloat32Array:
	var spread := tall * 0.75 + 0.12
	var c := cos(turn) * spread
	var s := sin(turn) * spread
	return PackedFloat32Array([c, 0.0, s, at.x, 0.0, tall, 0.0, at.y, -s, 0.0, c, at.z, dry, random, width, tall])

## The two layers of one patch of grass: "near" only around the viewer, "far" thinning out with the distance (grass.gdshader).
static func fields(node: Node3D, a_paint: Paint, near: PackedFloat32Array, far: PackedFloat32Array, box: AABB = AABB()) -> void:
	if not near.is_empty(): node.add_child(_field(a_paint.once("near_clump", blade_clump.bind(7, 2)), near, a_paint.shared("grass", {"fade": NEAR_GRASS}, "grass_near"), NEAR_GRASS.y + TILE * 0.36, box))
	if not far.is_empty(): node.add_child(_field(a_paint.once("far_clump", blade_clump.bind(6, 1)), far, a_paint.shared("grass", {"fade": FAR_GRASS}, "grass_far"), FAR_GRASS.y + TILE * 0.72, box))

static func _field(clump: Mesh, rows: PackedFloat32Array, material: Material, reach: float, box: AABB) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = clump
	many.instance_count = rows.size() / 16
	many.buffer = rows
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.custom_aabb = box
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# taken from the middle of the square: its last clump has shrunk to nothing before it goes, so nothing pops
	node.visibility_range_end = reach
	return node
