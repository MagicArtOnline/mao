extends SceneTree
## The generated land around the lab, headless: it is there wherever the player goes, in time and without holes; what runs in the
## background stays bounded; the lab keeps its place, its rules and its saves. The drawing itself is not judged here (a headless run
## draws nothing): see tools/screenshot. Times are printed, not promised: they are those of the machine the test runs on.
const World = preload("res://scenes/world.tscn")
const OpenLand = preload("res://scripts/open_land.gd")
const LabObjects = preload("res://scripts/lab_objects.gd")
## Much faster than the fastest flight of the lab (22 m/s), so the test is both shorter and harder than play.
const SPEED := 100.0
const MOST_NODES := 6000
var checks := 0
var failures := 0
var lab: Node3D
var stream: Node3D

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_test_choice()
	await _open()
	await _test_start()
	await _test_line()
	await _test_circles()
	await _test_far()
	await _test_saves()
	print("LAND ", stream.Stats())
	check(stream.Stats().failed == "", "no job failed")
	lab.queue_free()
	await process_frame
	await _test_closed()
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)

func _open() -> void:
	OpenLand.forced = "open"
	lab = World.instantiate()
	root.add_child(lab)
	stream = lab.open_land.stream
	await physics_frame

func _settle(seconds: float = 90.0) -> bool:
	var until := Time.get_ticks_msec() + seconds * 1000.0
	# at least once round, so that the stream knows where the player is now
	for i in 12: await physics_frame
	while not stream.Settled() and Time.get_ticks_msec() < until: await process_frame
	return stream.Settled()

## What lies under a place of the scene, from far above down; INF when there is nothing.
func _ground_under(x: float, z: float, from: float = 400.0) -> float:
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, from, z), Vector3(x, -400, z))
	query.exclude = [lab.player.get_rid()]
	var hit: Dictionary = lab.get_world_3d().direct_space_state.intersect_ray(query)
	return INF if hit.is_empty() else hit.position.y

func _test_choice() -> void:
	OpenLand.forced = "closed"
	check(OpenLand.requested() == "closed", "the closed scenery can be asked for")
	OpenLand.forced = "nowhere"
	check(OpenLand.requested() == OpenLand.DEFAULT, "an unknown name falls back to the default")

func _test_start() -> void:
	check(await _settle(), "the land around the station comes")
	check(stream.MissingAround(lab.player.position, 200.0) == 0, "every place within 200 m of the station is covered exactly once")
	check(absf(_ground_under(0, 1, 1.5)) < 0.01, "the lab floor is where it was")
	var gaps := 0
	var steps := 0.0
	var hole: Rect2 = lab.look.own_ground()
	for i in 400:
		var a := TAU * i / 400.0
		var way := Vector2(cos(a), sin(a))
		var edge := hole.get_center() + way * (hole.size.x * 0.5 / maxf(absf(way.x), absf(way.y)))
		var before := INF
		for off in [-1.5, -0.5, -0.05, 0.0, 0.05, 0.5, 1.5]:
			var y := _ground_under(edge.x + way.x * off, edge.y + way.y * off)
			if y == INF: gaps += 1
			elif before != INF: steps = maxf(steps, absf(y - before) - absf(off) * 1.2)
			before = y
	check(gaps == 0, "no gap to fall through where the station's ground meets the land (%d)" % gaps)
	check(steps < 0.45, "and no step a walker would stumble over (%.2f m)" % steps)

## Moves the player by hand at a steady height over the ground and looks at every physics frame whether there is land under them.
func _travel(place: Callable, metres: float) -> Dictionary:
	var player: CharacterBody3D = lab.player
	lab.mover.set_flying(player, true)
	var out := {"open": 0, "holes": 0, "most_nodes": 0, "held": 0, "frames": 0}
	var way := 0.0
	stream.ResetStats()
	while way < metres:
		var at: Vector3 = place.call(way)
		at.y = stream.HeightAt(at.x, at.z) + 6.0
		player.velocity = (at - player.position).limit_length(1.0) * SPEED
		out.frames += 1
		if stream.Holds(player.position, player.velocity): out.held += 1
		else:
			player.position = at
			way += SPEED / Engine.physics_ticks_per_second
		await physics_frame
		if _ground_under(player.position.x, player.position.z) == INF: out.open += 1
		if out.frames % 20 == 0:
			if stream.MissingAround(player.position, 48.0) != 0: out.holes += 1
			out.most_nodes = maxi(out.most_nodes, stream.Stats().nodes)
	var stats: Dictionary = stream.Stats()
	print("TRAVEL %d m at %d m/s: held %d of %d frames; hand-over mean %.2f ms, worst %.1f ms, over 4 ms in %d of %d frames; %.1f ms a job; %d jobs, %d cancelled; most nodes %d" %
		[metres, SPEED, out.held, out.frames, stats.mean_ms, stats.worst_ms, stats.late, stats.frames, stats.job_ms, stats.jobs, stats.cancelled, out.most_nodes])
	out.late = float(stats.late) / maxf(stats.frames, 1.0)
	return out

func _test_line() -> void:
	var out := await _travel(func(way: float) -> Vector3: return Vector3(way * 0.8, 0, 40.0 + way * 0.6), 3000.0)
	check(out.open == 0, "3 km in a straight line: ground under the player in every frame")
	check(out.holes == 0, "and the picture around them never has a hole")
	check(out.most_nodes < MOST_NODES, "the number of nodes is bounded")
	check(out.late < 0.05, "at most one frame in twenty takes longer than twice the budget (%.1f %%)" % (out.late * 100.0))
	check(stream.Stats().cancelled > 0, "jobs left behind are cancelled")
	check(await _settle(), "the queue settles")
	check(stream.MissingAround(lab.player.position, 200.0) == 0, "nothing is missing around the player afterwards")
	check(stream.Stats().cached < 40000, "what the generator remembers is bounded")

func _test_circles() -> void:
	var centre: Vector3 = lab.player.position
	var out := await _travel(func(way: float) -> Vector3: return centre + Vector3(sin(way / 120.0), 0, 1.0 - cos(way / 120.0)) * 120.0, 1500.0)
	check(out.open == 0 and out.holes == 0, "two circles: ground under the player and no hole")
	check(out.most_nodes < MOST_NODES, "and no more nodes than before")

func _test_far() -> void:
	var player: CharacterBody3D = lab.player
	lab.mover.set_flying(player, true)
	var before := {}
	for id in lab.objects: before[id] = lab.objects[id].global_transform
	# up to the place where the origin moves, on both axes at once
	var x := 7000.0
	var z := -7000.0
	player.position = Vector3(x, stream.HeightAt(x, z) + 3.0, z)
	check(await _settle() and lab.open_land.at_lab, "7 km out the scene still has its origin at the lab")
	var heights := []
	for i in 20: heights.append(stream.HeightAt(7600.0 + i * 3.7, -7600.0 - i * 2.9))
	player.position = Vector3(7600, heights[0] + 3.0, -7600)
	await physics_frame
	await physics_frame
	check(stream.Origin() == Vector2i(10000, -10000), "beyond 7.5 km the origin moves by whole steps")
	check(player.position.distance_to(Vector3(-2400, heights[0] + 3.0, 2400)) < 0.01, "the player moves with it")
	var worst := 0.0
	for i in 20: worst = maxf(worst, absf(stream.HeightAt(-2400.0 + i * 3.7, 2400.0 - i * 2.9) - heights[i]))
	check(worst < 0.002, "the land is the same after the move")
	check(await _settle() and stream.MissingAround(player.position, 200.0) == 0 and _ground_under(player.position.x, player.position.z) != INF, "and it is there")
	check(absf(_ground_under(player.position.x, player.position.z) - stream.HeightAt(player.position.x, player.position.z)) < 1.5, "what can be touched lies where the world has it")
	check(not lab.open_land.at_lab and not lab.terrain_view.is_visible_in_tree() and not lab.terrain_view.can_process(), "the lab is put away")
	var touchable := false
	for id in lab.objects: touchable = touchable or lab.workbench_env(id).contact
	check(not touchable, "and out of reach of every spell")
	var saved: Dictionary = lab._capture_world()
	check(saved.lab.player.is_equal_approx(lab.START), "a save made out here holds a place at the lab")
	for i in 30: await physics_frame
	# and home again on foot, as it were
	player.position = Vector3(-9990.0, 3.0, 10010.0)
	await physics_frame
	await physics_frame
	check(stream.Origin() == Vector2i.ZERO and lab.open_land.at_lab, "on the way back the origin returns")
	check(player.position.distance_to(Vector3(10, 3, 10)) < 0.5, "and so does the player, to the same place")
	for i in 60: await physics_frame
	var moved := 0.0
	for id in lab.objects: moved = maxf(moved, before[id].origin.distance_to(lab.objects[id].global_position))
	check(lab.terrain_view.is_visible_in_tree() and moved < 0.05, "the lab's things stand where they stood (%.3f m)" % moved)
	# whatever hangs is asleep until it is touched
	var lantern: RigidBody3D = lab.objects.lantern
	lantern.sleeping = false
	lantern.apply_central_impulse(Vector3(0, 0, 1.0))
	for i in 120: await physics_frame
	check(LabObjects.within_reach("lantern", lantern.position, lab.spawns), "a shoved lantern still hangs on its hook")
	check(lab._restore_world(saved), "that save loads")

func _test_saves() -> void:
	var player: CharacterBody3D = lab.player
	lab.mover.set_flying(player, true)
	var here: Dictionary = lab._capture_world()
	check(here.version == lab.SAVE_VERSION and here.lab.player.is_equal_approx(player.transform), "a save made at the lab holds the player's place, in the format it had")
	player.position = Vector3(9000, 300, 0)
	await physics_frame
	await physics_frame
	check(not lab.open_land.at_lab, "far away")
	check(lab._restore_world(here) and lab.open_land.at_lab and stream.Origin() == Vector2i.ZERO, "loading an older save from far away brings the lab back")
	check(player.transform.is_equal_approx(lab.START), "and the player to the start")
	lab.mover.set_flying(player, false)
	for i in 90: await physics_frame
	check(player.is_on_floor() and absf(player.position.y - 0.9) < 0.1, "who stands on the lab floor")

	player.position = Vector3(5000, stream.HeightAt(5000, 0) - 200.0, 0)
	for i in 40: await physics_frame
	check(player.position.length() < 3.0, "whoever falls out of the world comes back to the lab")

func _test_closed() -> void:
	OpenLand.forced = "closed"
	lab = World.instantiate()
	root.add_child(lab)
	await physics_frame
	await physics_frame
	check(lab.open_land == null and _ground_under(50, 20) != INF, "the closed scenery still has its own land around")
	lab.queue_free()
	OpenLand.forced = ""
	await process_frame
