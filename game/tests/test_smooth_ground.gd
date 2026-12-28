extends SceneTree
## The smooth ground of the station look, headless. The cells are the truth and the surface is drawn over them, so this suite holds
## what the surface promises: it is closed, also across chunk seams; the eye and the hand get the same one; every solid cell can be
## touched and every empty one is open, however thin; a touch means the right cell; a passage two cells high can be walked; an
## edit rebuilds a bounded amount; the light of the sky fits the surface. It says nothing about beauty: see tools/screenshot for that.
const World = preload("res://scenes/world.tscn")
const LookRegistry = preload("res://look/look_registry.gd")
const CellPick = preload("res://scripts/cell_pick.gd")
const ChunkView = preload("res://scripts/chunk_view.gd")
const Port = preload("res://adapters/terrain_port.gd")
const SIDES := [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.UP, Vector3i.DOWN, Vector3i.BACK, Vector3i.FORWARD]
## Most triangles one chunk may have, however it is dug.
const CHUNK_TRIANGLES := 16000
## The middle of a cell, a few millimetres off the surface's lattice: a ray exactly along the shared edge of two triangles may slip
## between them by rounding, which no hand or eye ever does.
const MIDDLE := Vector3(0.507, 0.511, 0.496)
var checks := 0
var failures := 0
var lab: Node3D
var origin: Vector3

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func _initialize() -> void:
	call_deferred("_run")

func _solid(cell: Vector3i) -> bool:
	return lab._ground_at(cell)

## The sky light the ground shader reads at the points of the surface inside a box: {"least", "mean", "step"}, step the largest
## change along one edge. A headless run has no shaders, so this repeats sky_light.gdshaderinc (sky_at) on the same texels.
func _sky(box: AABB) -> Dictionary:
	var bytes: PackedByteArray = lab.look.sky_light.cells.Target()
	var texels: Vector3i = lab.look.sky_light.cells.Texels()
	var out := {"least": 1.0, "mean": 0.0, "step": 0.0}
	var points := 0
	for chunk in lab.terrain_view.meshes:
		var arrays: Array = lab.terrain_view.meshes[chunk].mesh.surface_get_arrays(0)
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var found := {}
		for i in arrays[Mesh.ARRAY_VERTEX].size():
			if not box.has_point(arrays[Mesh.ARRAY_VERTEX][i]): continue
			found[i] = _sky_at(arrays[Mesh.ARRAY_VERTEX][i] + arrays[Mesh.ARRAY_NORMAL][i] * 0.4, bytes, texels)
			points += 1
			out.mean += found[i]
			out.least = minf(out.least, found[i])
		for i in range(0, index.size(), 3):
			if found.has(index[i]) and found.has(index[i + 1]): out.step = maxf(out.step, absf(found[index[i]] - found[index[i + 1]]))
	out.mean /= maxi(points, 1)
	return out

func _sky_at(at: Vector3, bytes: PackedByteArray, texels: Vector3i) -> float:
	var t: Vector3 = (at - lab.look.sky_light.cells.Corner()) * 2.0
	var rim := t.min(Vector3(texels) - t)
	if minf(minf(rim.x, rim.y), rim.z) <= 0.0: return 1.0
	var cell := Vector3i(t.floor())
	var part := t - t.floor() - Vector3.ONE * 0.5
	var low := (Vector3.ONE * 0.5 - part) * (Vector3.ONE * 0.5 - part) * 0.5
	var high := (Vector3.ONE * 0.5 + part) * (Vector3.ONE * 0.5 + part) * 0.5
	var weights := [low, Vector3.ONE - low - high, high]
	var sum := Vector2.ZERO
	for x in 3:
		for y in 3:
			for z in 3:
				var p := (cell + Vector3i(x - 1, y - 1, z - 1)).clamp(Vector3i.ZERO, texels - Vector3i.ONE)
				var byte: int = ((p.y * texels.z + p.z) * texels.x + p.x) * 2
				sum += Vector2(bytes[byte], bytes[byte + 1]) / 255.0 * weights[x].x * weights[y].y * weights[z].z
	var light := pow(clampf(sum.x / sum.y, 0.0, 1.0), 0.7) if sum.y > 0.004 else 0.0
	return lerpf(1.0, light, clampf(minf(rim.x, rim.z) / 2.0, 0.0, 1.0))

func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from + origin, to + origin)
	query.exclude = [lab.player.get_rid()]
	var hit := lab.get_world_3d().direct_space_state.intersect_ray(query)
	return hit if not hit.is_empty() and lab.terrain_view.is_terrain_hit(hit) else {}

## Edges that do not have exactly two triangles, away from the open rim of the site; corners are compared bit by bit.
func _open_edges() -> int:
	var uses := {}
	for chunk in lab.terrain_view.meshes:
		var faces: PackedVector3Array = lab.terrain_view.touch_faces(chunk)
		for i in range(0, faces.size(), 3):
			if faces[i] == faces[i + 1] or faces[i + 1] == faces[i + 2] or faces[i] == faces[i + 2]: continue
			for k in 3:
				var a := faces[i + k]
				var b := faces[i + (k + 1) % 3]
				var key := [a, b] if a < b else [b, a]
				uses[key] = uses.get(key, 0) + (1 if a < b else -1)
	var open := 0
	for key: Array in uses:
		if uses[key] == 0: continue
		var rim := true
		for p: Vector3 in key: rim = rim and (p.x < 0.3 or p.z < 0.3 or p.x > Port.SIZE.x - 0.3 or p.z > Port.SIZE.z - 0.3 or p.y < 0.6)
		if not rim: open += 1
	return open

## Straight from every empty cell to every solid neighbour: [touching pairs, pairs with no surface between, wrong cell to dig,
## wrong cell to fill].
func _pairs() -> Array:
	var seen := [0, 0, 0, 0]
	for x in Port.SIZE.x:
		for y in range(1, Port.SIZE.y):
			for z in Port.SIZE.z:
				var here := Vector3i(x, y, z)
				if lab.terrain.is_solid(here): continue
				for side: Vector3i in SIDES:
					var next := here + side
					if not lab.terrain.contains(next) or not lab.terrain.is_solid(next): continue
					seen[0] += 1
					var hit := _ray(Vector3(here) + MIDDLE, Vector3(next) + MIDDLE)
					if hit.is_empty():
						seen[1] += 1
						continue
					var at: Vector3 = hit.position - origin
					if CellPick.pick(_solid, at, hit.normal, false) != next: seen[2] += 1
					if CellPick.pick(_solid, at, hit.normal, true) != here: seen[3] += 1
	return seen

## Many eyes, many angles: every touch must give a dug cell that is solid and open to the air and a filled cell that is empty and
## rests on something, both within reach of the point touched, and the same again when asked again.
func _angles(count: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var hits := 0
	var wrong := 0
	for i in count:
		var to := Vector3(rng.randf_range(1, 15), rng.randf_range(1.2, 5), rng.randf_range(1, 15))
		var from := to + Vector3(rng.randfn(), rng.randf_range(-0.2, 1.2), rng.randfn()).normalized() * 9.0
		var hit := _ray(from, to + (to - from) * 0.5)
		if hit.is_empty(): continue
		hits += 1
		var at: Vector3 = hit.position - origin
		for empty in [false, true]:
			var cell: Vector3i = CellPick.pick(_solid, at, hit.normal, empty)
			var good: bool = cell != CellPick.NONE and _solid(cell) != empty and cell == CellPick.pick(_solid, at, hit.normal, empty)
			if good:
				var away: Vector3 = (at - Vector3(cell) - Vector3.ONE * 0.5).abs() - Vector3.ONE * 0.5
				good = away.max(Vector3.ZERO).length() <= CellPick.REACH + 0.02
				good = good and SIDES.any(func(s: Vector3i) -> bool: return _solid(cell + s) == empty)
			if not good: wrong += 1
	return [hits, wrong]

func _settle() -> void:
	for i in 3: await physics_frame

func _survey(what: String) -> void:
	await _settle()
	var open := _open_edges()
	check(open == 0, "%s: the surface is closed, seams included (%d open edges)" % [what, open])
	var pairs := _pairs()
	check(pairs[0] > 300 and pairs[1] == 0, "%s: a surface lies between every empty cell and its solid neighbours (%d of %d missing)" % [what, pairs[1], pairs[0]])
	check(pairs[2] == 0 and pairs[3] == 0, "%s: touched straight on, the cell behind is dug and the cell before is filled (%d, %d wrong)" % [what, pairs[2], pairs[3]])
	var angles := _angles(1500)
	check(angles[0] > 700 and angles[1] == 0, "%s: from any angle a touch means a real, open cell at the point touched (%d of %d wrong)" % [what, angles[1], angles[0]])

func _cells(cells: Array, solid: bool) -> void:
	for cell in cells: lab.terrain.edit(cell, solid)

func _run() -> void:
	LookRegistry.forced = "station"
	lab = World.instantiate()
	root.add_child(lab)
	origin = lab.TERRAIN_ORIGIN
	await _settle()
	check(lab.terrain.backend_name() == "handmade", "with nothing asked for, a look with its own ground gets the view that shows it")
	var view = lab.terrain_view
	var same := true
	for chunk in view.meshes:
		var drawn: Array = view.meshes[chunk].mesh.surface_get_arrays(0)
		var felt: PackedVector3Array = view.touch_faces(chunk)
		same = same and felt.size() == drawn[Mesh.ARRAY_INDEX].size() and felt.size() > 1000
		var seen := {}
		for i in range(0, drawn[Mesh.ARRAY_INDEX].size(), 3): seen[[0, 1, 2].map(func(k: int) -> Vector3: return drawn[Mesh.ARRAY_VERTEX][drawn[Mesh.ARRAY_INDEX][i + k]])] = true
		for i in range(0, felt.size(), 3): same = same and seen.has([felt[i], felt[i + 1], felt[i + 2]])
	check(same, "what is seen is what is touched")
	await _survey("untouched")

	# the light of the sky comes from the cells, the surface from their average: they have to agree where one leaves the other
	var open_ground := _sky(AABB(Vector3.ZERO, Vector3(Port.SIZE)))
	var passage: Array = []
	for z in range(6, 12): passage.append_array([Vector3i(8, 2, z), Vector3i(8, 3, z)])
	_cells(passage, false)
	var end := AABB(Vector3(7.7, 1.7, 6.0), Vector3(1.6, 2.0, 1.0))
	var dug := _sky(AABB(Vector3.ZERO, Vector3(Port.SIZE)))
	var dark: float = _sky(end).mean
	var mouth: float = _sky(AABB(Vector3(7.7, 1.7, 10.0), Vector3(1.6, 2.0, 1.0))).mean
	check(open_ground.least > 0.95 and maxf(open_ground.step, dug.step) < 0.25, "no dark speckles where the surface leaves the cells (darkest %.2f on open ground, largest step %.2f)" % [open_ground.least, maxf(open_ground.step, dug.step)])
	check(mouth > 0.8 and dark < 0.5, "a passage darkens inwards (%.2f to %.2f)" % [mouth, dark])
	var pit: Array = []
	for y in range(2, 5): pit.append_array([Vector3i(6, y, 6), Vector3i(6, y, 7), Vector3i(6, y, 8)])
	_cells(pit, false)
	var beside: float = _sky(end).mean
	check(absf(beside - dark) < 0.03, "no sky shines through a wall one metre thick (%.2f, then %.2f)" % [dark, beside])
	_cells([Vector3i(8, 4, 7)], false)
	var lit: float = _sky(end).mean
	check(lit > dark + 0.05, "a hole in the roof lets the sky in (%.2f, then %.2f)" % [dark, lit])
	_cells([Vector3i(8, 4, 7)], true)
	_cells(pit, true)
	_cells(passage, true)

	# a trench, a tunnel right through across the seams, an overhang, a heap, a lone block, a thin wall
	_cells(range(3, 7).map(func(x: int) -> Vector3i: return Vector3i(x, 1, 12)), false)
	for z in range(3, 11): _cells([Vector3i(7, 2, z), Vector3i(7, 3, z)], false)
	_cells([Vector3i(10, 2, 10), Vector3i(11, 2, 10), Vector3i(10, 2, 9)], false)
	_cells([Vector3i(1, 2, 14), Vector3i(2, 2, 14), Vector3i(2, 3, 14)], true)
	_cells([Vector3i(13, 5, 13)], true)
	_cells([Vector3i(14, 2, 1), Vector3i(14, 3, 1), Vector3i(14, 2, 2), Vector3i(14, 3, 2)], true)
	await _survey("dug and filled")

	# walk the tunnel with the player's own body
	var player: CharacterBody3D = lab.player
	player.set_physics_process(false)
	player.global_position = origin + Vector3(7.5, 3.1, 12.5)
	var under := true
	for i in 260:
		player.velocity = Vector3(0, -3.0, -4.0)
		player.move_and_slide()
		await physics_frame
		var now := player.global_position - origin
		if now.z > 5.0 and now.z < 9.0: under = under and now.y < 3.2
	var reached: float = player.global_position.z - origin.z
	check(reached < 2.0 and under, "the player walks through a tunnel one cell wide and two high (stopped at z %.1f)" % reached)

	# a sponge: a third of everything at random, the worst case for thin walls and lone cells
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var most := 0
	for x in Port.SIZE.x:
		for y in range(1, 6):
			for z in Port.SIZE.z:
				if rng.randf() < 0.33: lab.terrain.edit(Vector3i(x, y, z), not lab.terrain.is_solid(Vector3i(x, y, z)))
	await _survey("a random sponge")
	for chunk in view.shapes: most = maxi(most, view.touch_faces(chunk).size() / 3)
	check(most <= CHUNK_TRIANGLES, "even a sponge stays under %d triangles a chunk (%d)" % [CHUNK_TRIANGLES, most])

	# an edit builds only what it can change, and leaves the rest as a full build would make it
	var margin: int = lab.look.site_margin()
	var bounded := true
	for x in Port.SIZE.x:
		for z in Port.SIZE.z: bounded = bounded and ChunkView.affected_chunks(Vector3i(x, 2, z), margin).size() <= 4
	check(bounded and ChunkView.affected_chunks(Vector3i(3, 2, 3), margin).size() == 1 and ChunkView.affected_chunks(Vector3i(6, 2, 3), margin).size() == 2, "an edit rebuilds the chunks it can reach, four at most")
	var fresh := true
	for chunk in view.meshes:
		var solid := func(p: Vector3i) -> bool: return lab.terrain.is_solid(p)
		var first := func(p: Vector3i) -> bool: return lab.terrain.baseline_solid(p)
		var again: Dictionary = LookRegistry.create("station").site_chunk(solid, chunk.x * 8, chunk.x * 8 + 8, chunk.y * 8, chunk.y * 8 + 8, Port.SIZE.y, first)
		fresh = fresh and again.mesh.get_faces() == view.meshes[chunk].mesh.get_faces()
		var felt := PackedVector3Array()
		for shape in again.shapes: felt.append_array(shape.get_faces())
		fresh = fresh and felt == view.touch_faces(chunk)
		again.dressing.free()
	check(fresh, "after many edits the surface, seen and touched, is exactly what a fresh build of the same cells gives")
	# the best of ten, because other work on the machine can only make an edit look slower than it is
	var best := INF
	for i in 10:
		var began := Time.get_ticks_usec()
		lab.terrain.edit(Vector3i(7, 3, 7), i % 2 == 0)
		best = minf(best, (Time.get_ticks_usec() - began) / 1000.0)
	check(best < 150.0, "an edit at the worst corner is not wildly slow here (%.0f ms, four chunks)" % best)
	LookRegistry.forced = ""
	lab.queue_free()
	await process_frame
	await process_frame
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)
