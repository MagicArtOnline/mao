extends SceneTree
## The sky light of the station look (look/station/sky_light.gd), headless: open places are fully lit, closed ones are dark, an edit
## changes only what it can reach and comes back exactly, the picture follows within half a second without a jump, and the same
## holds in the lab on every terrain backend that is installed. How it LOOKS is not tested here: see tools/screenshot.
const SkyLight = preload("res://look/station/sky_light.gd")
const LookRegistry = preload("res://look/look_registry.gd")
const Port = preload("res://adapters/terrain_port.gd")
const World = preload("res://scenes/world.tscn")
const SIZE := Vector3i(16, 8, 16)
const GROUND := 2
var checks := 0
var failures := 0
## The site of the plain checks: solid cells. A block of earth, 6 high, over everything but a rim of open ground.
var cells := {}

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func _initialize() -> void:
	call_deferred("_run")

func _solid(cell: Vector3i) -> bool: return cells.has(cell)

func _fill(low: Vector3i, high: Vector3i) -> Array:
	return _each(low, high, func(c: Vector3i) -> void: cells[c] = true)

func _dig(low: Vector3i, high: Vector3i) -> Array:
	return _each(low, high, func(c: Vector3i) -> void: cells.erase(c))

func _each(low: Vector3i, high: Vector3i, what: Callable) -> Array:
	var all := []
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			for z in range(low.z, high.z + 1):
				what.call(Vector3i(x, y, z))
				all.append(Vector3i(x, y, z))
	return all

func _block(height: int = 6) -> SkyLight:
	cells.clear()
	_fill(Vector3i.ZERO, Vector3i(15, 1, 15))
	_fill(Vector3i(2, 2, 2), Vector3i(13, height - 1, 13))
	return _fresh()

func _fresh() -> SkyLight:
	var sky := SkyLight.new(SIZE, GROUND)
	sky.read(_solid)
	return sky

func _finish(sky: SkyLight) -> void:
	while sky.advance(0.05): pass

func _same(a: SkyLight, b: SkyLight) -> bool:
	for x in SIZE.x:
		for y in SIZE.y:
			for z in SIZE.z:
				if a.cells.Light(Vector3i(x, y, z)) != b.cells.Light(Vector3i(x, y, z)): return false
	return a.cells.Target() == b.cells.Target() and a.cells.Shown() == b.cells.Shown()

## The light the texture holds at a point of the site (metres from its low corner), filtered as a plain texture read would.
func _shown(sky: SkyLight, at: Vector3) -> float:
	var bytes: PackedByteArray = sky.cells.Shown()
	var texels: Vector3i = sky.cells.Texels()
	var p: Vector3 = (at - sky.cells.Corner()) * 2.0 - Vector3.ONE * 0.5
	var low := Vector3i(p.floor())
	var part := p - Vector3(low)
	var sum := 0.0
	var weight := 0.0
	for i in 8:
		var side := Vector3i(i & 1, (i >> 1) & 1, (i >> 2) & 1)
		var place: int = sky.cells.ByteOf((low + side).clamp(Vector3i.ZERO, texels - Vector3i.ONE))
		var w := (part.x if side.x else 1.0 - part.x) * (part.y if side.y else 1.0 - part.y) * (part.z if side.z else 1.0 - part.z)
		sum += w * bytes[place]
		weight += w * bytes[place + 1]
	return sum / weight if weight > 0.0 else 0.0

func _levels() -> void:
	cells.clear()
	_fill(Vector3i.ZERO, Vector3i(15, 1, 15))
	var flat := _fresh()
	var open := true
	for x in SIZE.x:
		for z in SIZE.z:
			for y in range(2, 8): open = open and flat.cells.Light(Vector3i(x, y, z)) == 1.0
	check(open and _shown(flat, Vector3(8, 2.0, 8)) == 1.0, "under the open sky everything has the full light")
	var sky := _block()
	var room := _dig(Vector3i(6, 2, 6), Vector3i(8, 3, 8))
	sky.change(_solid, room)
	_finish(sky)
	var dark := true
	for cell in room: dark = dark and sky.cells.Light(cell) == 0.0
	check(dark and _shown(sky, Vector3(7.5, 2.5, 7.5)) == 0.0, "a closed room has none")
	var last := 1.0
	var gradual := true
	var depths := []
	for y in range(5, 1, -1):
		sky.change(_solid, _dig(Vector3i(4, y, 4), Vector3i(4, y, 4)))
		var now: float = sky.cells.Light(Vector3i(4, y, 4))
		gradual = gradual and now < last and now > 0.0
		last = now
		depths.append(snappedf(now, 0.01))
	print("shaft, one to four deep: ", depths)
	check(gradual and depths[0] > 0.6 and depths[3] < 0.25, "a shaft gets darker with every cell it goes down")

func _round_trip() -> void:
	var sky := _block()
	_finish(sky)
	sky.change(_solid, _dig(Vector3i(6, 2, 6), Vector3i(8, 3, 8)))
	_finish(sky)
	var closed := _fresh()
	var lid := Vector3i(7, 5, 7)
	sky.change(_solid, _dig(lid, lid))
	check(sky.cells.Light(Vector3i(7, 3, 7)) == 0.0, "one of two layers of roof gone: still closed")
	var below := Vector3i(7, 4, 7)
	sky.change(_solid, _dig(below, below))
	_finish(sky)
	check(sky.cells.Light(Vector3i(7, 3, 7)) > 0.1 and sky.cells.Light(Vector3i(6, 2, 6)) > 0.0 and sky.cells.Light(Vector3i(7, 3, 7)) > sky.cells.Light(Vector3i(6, 2, 6)), "opening the roof lights the room, most under the hole")
	sky.change(_solid, _fill(below, lid))
	_finish(sky)
	check(_same(sky, closed), "closing it brings back exactly the darkness from before")
	# any order of edits gives what working everything out from nothing gives
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var equal := true
	for i in 60:
		var low := Vector3i(rng.randi_range(0, 14), rng.randi_range(1, 6), rng.randi_range(0, 14))
		var high := low + Vector3i(rng.randi() % 2, rng.randi() % 2, rng.randi() % 2)
		sky.change(_solid, _dig(low, high) if rng.randf() < 0.65 else _fill(low, high))
		if i % 6 == 5:
			_finish(sky)
			equal = equal and _same(sky, _fresh())
	check(equal, "sixty edits in a row end where a fresh reading of the cells does")
	var many := _dig(Vector3i(2, 2, 2), Vector3i(13, 5, 13))
	sky.change(_solid, many)
	_finish(sky)
	check(many.size() > 500 and _same(sky, _fresh()), "so does a change of the whole site at once")

func _bounded() -> void:
	var sky := _block()
	var before: PackedByteArray = sky.cells.Target()
	var cell := Vector3i(3, 5, 3)
	sky.change(_solid, _dig(cell, cell))
	var far := 0
	var after: PackedByteArray = sky.cells.Target()
	var texels: Vector3i = sky.cells.Texels()
	for x in texels.x:
		for y in texels.y:
			for z in texels.z:
				var byte: int = sky.cells.ByteOf(Vector3i(x, y, z))
				if before[byte] == after[byte]: continue
				var middle := (Vector3(x, y, z) + Vector3.ONE * 0.5) / 2.0 + sky.cells.Corner()
				if middle.distance_to(Vector3(cell) + Vector3.ONE * 0.5) > 2.0: far += 1
	check(sky.cells.Recomputed > 0 and sky.cells.Recomputed < 40 and far == 0, "a shallow cut works out only the cells around it (%d)" % sky.cells.Recomputed)
	sky.change(_solid, [cell, Vector3i(99, 0, 0)])
	check(sky.cells.Recomputed == 0, "cells that did not change, or are not in the site, cost nothing")
	var most: int = 0
	for y in range(5, 1, -1):
		for x in range(6, 9):
			sky.change(_solid, _dig(Vector3i(x, y, 7), Vector3i(x, y, 7)))
			most = maxi(most, sky.cells.Recomputed)
	check(most < SIZE.x * SIZE.y * SIZE.z / 4, "a deep one stays far below the whole site (at most %d)" % most)
	# what it costs on this machine: a number to read, not a promise and not a check
	var times := []
	for i in 200:
		var at := Vector3i(3 + i % 10, 2 + (i / 10) % 4, 4 + (i * 7) % 9)
		sky.change(_solid, _fill(at, at) if not _solid(at) else _dig(at, at))
		times.append(sky.last_usec)
		sky.advance(1.0 / 60.0)
	times.sort()
	var start := Time.get_ticks_usec()
	sky.advance(1.0 / 60.0)
	var fade := Time.get_ticks_usec() - start
	var whole := _fresh().last_usec
	print("MEASURED on this machine only, CPU of the calculation: one edit median %.2f ms, 95%% %.2f, worst %.2f; one step of the fade %.2f ms; whole site %.1f ms" % [times[100] / 1000.0, times[190] / 1000.0, times[-1] / 1000.0, fade / 1000.0, whole / 1000.0])

func _fade() -> void:
	var sky := _block()
	sky.change(_solid, _dig(Vector3i(6, 2, 6), Vector3i(8, 4, 8)))
	_finish(sky)
	var place := Vector3(7.5, 3.5, 7.5)
	sky.change(_solid, _dig(Vector3i(7, 5, 7), Vector3i(7, 5, 7)))
	check(_shown(sky, place) == 0.0 and not sky.settled(), "an edit does not make the light jump")
	var last := 0.0
	var steady := true
	var most := 0.0
	var time := 0.0
	while not sky.settled():
		sky.advance(1.0 / 60.0)
		time += 1.0 / 60.0
		var now: float = _shown(sky, place)
		steady = steady and now >= last
		most = maxf(most, now - last)
		last = now
	var end := last
	check(steady and most < 0.12 and end > 0.15, "it rises evenly, by at most %.2f a frame" % most)
	check(time <= 0.5, "and has settled after %.2f s" % time)
	# a second edit in the middle of the first one's fade goes on from what is shown
	sky.change(_solid, _fill(Vector3i(7, 5, 7), Vector3i(7, 5, 7)))
	for i in 8: sky.advance(1.0 / 60.0)
	var halfway: float = _shown(sky, place)
	sky.change(_solid, _dig(Vector3i(7, 5, 7), Vector3i(7, 5, 7)))
	check(halfway > 0.0 and halfway < end and _shown(sky, place) == halfway, "an edit during a fade goes on from there")
	_finish(sky)
	check(_shown(sky, place) == end, "and ends in the same light")

func _smooth() -> void:
	# the same hollow in the middle of a chunk and across the seam at 8: the light may not know the difference
	var lights := []
	for x in [4, 7]:
		_block()
		_dig(Vector3i(x, 3, 6), Vector3i(x + 1, 5, 9))
		var sky := _fresh()
		var row := []
		for i in 40: row.append(_shown(sky, Vector3(x + 0.05 + i * 0.0475, 3.4, 6.05 + i * 0.09)))
		lights.append(row)
	var apart := 0.0
	for i in 40: apart = maxf(apart, absf(lights[0][i] - lights[1][i]))
	check(apart < 0.08, "a hollow across a chunk seam is lit as one inside a chunk")
	_block()
	_dig(Vector3i(6, 2, 7), Vector3i(9, 3, 7))
	_dig(Vector3i(6, 4, 7), Vector3i(6, 5, 7))
	var tunnel := _fresh()
	var step := 0.0
	var before: float = _shown(tunnel, Vector3(6.1, 2.6, 7.5))
	for i in range(1, 380):
		var now: float = _shown(tunnel, Vector3(6.1 + i * 0.01, 2.6, 7.5))
		step = maxf(step, absf(now - before))
		before = now
	check(step < 0.02, "along a passage the light changes by less than %.3f per centimetre: no steps, no seam" % 0.02)
	# a pit of one cell is round to the eye: equally far from its middle, equally dark
	_block(5)
	_dig(Vector3i(7, 2, 7), Vector3i(7, 4, 7))
	var pit := _fresh()
	var low := 1.0
	var high := 0.0
	for i in 16:
		var value: float = _shown(pit, Vector3(7.5, 5.1, 7.5) + Vector3(0.7, 0, 0).rotated(Vector3.UP, TAU * i / 16))
		low = minf(low, value)
		high = maxf(high, value)
	check(high - low < 0.04, "around a pit the light is round, not square (%.3f)" % (high - low))

## What cannot be seen may not show: earth is the same whether or not there is a hollow behind it.
func _nothing_hidden() -> void:
	_block()
	var plain := _fresh()
	_dig(Vector3i(3, 3, 3), Vector3i(5, 4, 5))   # one cell of earth on every side
	_dig(Vector3i(12, 4, 12), Vector3i(12, 4, 12))
	var hollow := _fresh()
	var same := true
	var without: PackedByteArray = plain.cells.Shown()
	var with: PackedByteArray = hollow.cells.Shown()
	for byte in range(0, without.size(), 2):
		if without[byte + 1] != 0: same = same and without[byte] == with[byte] and with[byte + 1] == 255
	check(same, "a closed hollow leaves no trace in the light outside")
	# two places that touch only along an edge are not joined
	_block()
	_dig(Vector3i(5, 2, 5), Vector3i(5, 5, 5))
	var shaft := _fresh()
	_dig(Vector3i(6, 2, 6), Vector3i(6, 2, 6))
	var both := _fresh()
	check(both.cells.Light(Vector3i(6, 2, 6)) == 0.0 and _shown(both, Vector3(6.3, 2.3, 6.3)) == 0.0 and _shown(both, Vector3(5.75, 2.75, 5.75)) == _shown(shaft, Vector3(5.75, 2.75, 5.75)), "nor does one that touches an open shaft along an edge")

func _materials(node: Node, found: Dictionary) -> Dictionary:
	for thing in ([node.material_override] if node is GeometryInstance3D else []) + ([node.mesh.surface_get_material(0)] if node is MeshInstance3D and node.mesh != null and node.mesh.get_surface_count() > 0 else []):
		if thing is ShaderMaterial: found[thing.shader.resource_path.get_file()] = thing
	for child in node.get_children(): _materials(child, found)
	return found

func _in_the_lab(backend: String) -> void:
	LookRegistry.forced = "station"
	var lab = World.instantiate()
	lab.requested_backend = backend
	root.add_child(lab)
	await process_frame
	var tag := backend + ": "
	var sky: SkyLight = lab.look.sky_light
	var start := sky.cells.Target()
	check(lab.terrain.backend_name() == backend and sky.cells.Light(Vector3i(1, 2, 14)) == 1.0, tag + "the yard is open")
	for step in [Vector3i(7, 2, 10), Vector3i(7, 2, 9), Vector3i(7, 2, 8), Vector3i(7, 2, 7)]: lab.terrain.edit(step, false)
	var inside: float = sky.cells.Light(Vector3i(7, 2, 7))
	check(inside > 0.0 and inside < 0.3 and inside < sky.cells.Light(Vector3i(7, 2, 9)), tag + "a passage dug through the port gets darker inwards (%.2f)" % inside)
	lab.terrain.edit(Vector3i(7, 2, 10), true)
	check(sky.cells.Light(Vector3i(7, 2, 7)) == 0.0, tag + "closing its mouth makes it dark")
	var saved: String = JSON.stringify(lab._capture_world())
	sky.advance(1.0)
	check(sky.settled() and JSON.stringify(lab._capture_world()) == saved, tag + "none of it is saved")
	for i in 40: await process_frame
	lab.terrain.reset()
	check(sky.cells.Target() == start, tag + "a reset brings back the first light")
	var drawn := _materials(lab, {})
	var lit := true
	var ground: Material = lab.look.cell_material() if backend != "handmade" else drawn.get("earth.gdshader")
	for material in [ground, drawn.get("stone.gdshader"), drawn.get("wood.gdshader"), drawn.get("grass.gdshader"), drawn.get("rock.gdshader")]:
		lit = lit and material != null and material.get_shader_parameter("sky_cells") == sky.texture and material.get_shader_parameter("sky_corner") == lab.TERRAIN_ORIGIN + sky.cells.Corner()
	check(lit, tag + "ground, stones, bench, grass and clods read the same light")
	if backend != "handmade": check(lab.terrain_view.terrain == null or lab.terrain_view.terrain.material_override == ground, tag + "the plugin draws its cells with the look's material")
	lab.queue_free()
	await process_frame
	await process_frame

func _run() -> void:
	_levels()
	_round_trip()
	_bounded()
	_fade()
	_smooth()
	_nothing_hidden()
	await _in_the_lab("handmade")
	for backend in ["voxeltools", "hybrid"]:
		if Port.voxel_addon_present(): await _in_the_lab(backend)
		else: print("SKIP backend %s: addon not installed (see game/README.md)" % backend)
	LookRegistry.forced = ""
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)
