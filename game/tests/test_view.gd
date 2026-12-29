extends SceneTree
## First and third person: the key, the camera, aiming, and the character that is seen (view/, body/).
const Avatar = preload("res://body/avatar.gd")
const World = preload("res://scenes/world.tscn")
## The world with held keys that count without a captured mouse, which a headless run cannot have.
class Walked extends "res://scripts/world.gd":
	func _wish() -> Vector3:
		return Vector3(float(Controls.held(Controls.MOVE_RIGHT)), float(Controls.held(Controls.JUMP)), -float(Controls.held(Controls.MOVE_FORWARD)))
const Controls = preload("res://scripts/controls.gd")
const Settings = preload("res://view/view_settings.gd")
const View = preload("res://view/view.gd")
const Model = preload("res://adapters/magic_model.gd")
const Mover = preload("res://scripts/mover.gd")
const Reticle = preload("res://ui/reticle.gd")
const Book = preload("res://shell/settings_book.gd")
const OpenLand = preload("res://scripts/open_land.gd")
const MOST_TRIANGLES := 45000
const MOST_DRAWS := 5
var checks := 0
var failures := 0
var lab: Node

func _initialize() -> void:
	Settings.starts_in_third = false  # this suite places the camera at the eyes
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _ticks(n: int) -> void:
	for i in n: await physics_frame

func _run() -> void:
	OpenLand.forced = "closed"
	lab = World.instantiate()
	lab.set_script(Walked)
	root.add_child(lab)
	await _ticks(20)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _first_person()
	await _the_key()
	await _same_aim()
	await _reach()
	await _in_the_way()
	await _camera_and_walls()
	await _following()
	await _same_movement()
	await _the_body()
	await _feet()
	await _hands()
	await _seated()
	await _settings()
	lab.queue_free()
	await _ticks(2)
	await _far_away()
	Settings.set_third_person(false)
	lab.queue_free()
	await _ticks(2)
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)

# ------------------------------------------------------------------ helpers

func _key(code: Key, shift: bool, echo: bool = false, pressed: bool = true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.shift_pressed = shift
	event.echo = echo
	event.pressed = pressed
	root.push_input(event)

func _view(third: bool) -> void:
	Settings.set_third_person(third)
	lab.view.apply_settings()
	await _ticks(40)

func _stand(at: Vector3, yaw: float = 0.0) -> void:
	lab.player.position = at
	lab.player.velocity = Vector3.ZERO
	lab.player.rotation.y = yaw
	lab.camera.rotation = Vector3.ZERO
	await _ticks(30)

## Turns the look until the crosshair is on a point, as a player would.
func _look(point: Vector3) -> void:
	for i in 40:
		var way: Vector3 = point - lab.camera.global_position
		lab.player.rotation.y = atan2(-way.x, -way.z)
		lab.camera.rotation.x = atan2(way.y, Vector2(way.x, way.z).length())
		await physics_frame
	await _ticks(2)

## How far a point is from the line of the crosshair.
func _off(point: Vector3) -> float:
	var way: Vector3 = point - lab.camera.global_position
	return way.cross(-lab.camera.global_basis.z).length()

func _release() -> void:
	for action in [Controls.MOVE_FORWARD, Controls.MOVE_RIGHT, Controls.RUN, Controls.JUMP]: Input.action_release(action)

func _flat(v: Vector3) -> Vector3: return Vector3(v.x, 0, v.z)

func _wall(size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	lab.add_child(body)
	body.global_position = at
	return body

# ------------------------------------------------------------------ the parts

func _first_person() -> void:
	var newcomer := Avatar.new(lab.player)
	lab.player.add_child(newcomer)
	check(newcomer.hand().distance_to(lab.player.global_position) < 1.0, "the hand has a place before the first step")
	newcomer.free()
	Settings.starts_in_third = Settings.THIRD_PERSON_BY_DEFAULT
	check(View.new(lab).third_person(), "a player who never chose starts in third person")
	Settings.starts_in_third = false
	check(not lab.view.third_person(), "who chose first person starts in it")
	check(lab.camera.position.is_equal_approx(View.EYE), "the camera is at the eyes")
	check(lab.view.eye() == lab.camera.global_position and lab.view.direction() == -lab.camera.global_basis.z, "a look starts at the camera and goes where it points")
	check(lab.avatar.body.only_shadow(), "of the own body only the shadow is there")

func _the_key() -> void:
	_key(KEY_V, false)
	await _ticks(2)
	check(not lab.view.third_person(), "V alone does nothing")
	_key(KEY_V, true)
	await _ticks(2)
	check(lab.view.third_person(), "Shift+V goes to third person")
	for i in 20: _key(KEY_V, true, true)
	await _ticks(2)
	check(lab.view.third_person(), "holding the key does not switch again")
	_key(KEY_V, true, false, false)
	await _ticks(40)
	check(lab.view.amount == 1.0 and lab.camera.position.distance_to(View.EYE) > 1.0, "the camera has gone back")
	_key(KEY_V, true)
	await _ticks(40)
	check(lab.view.amount == 0.0 and lab.camera.position.is_equal_approx(View.EYE), "and Shift+V brings it to the eyes again")
	check(Controls.label(Controls.TOGGLE_VIEW) == "Shift+V", "the key is named Shift+V")
	# while running: no slower tick, no stop
	await _stand(Vector3(0, 0.95, 5), PI)
	Input.action_press(Controls.MOVE_FORWARD)
	Input.action_press(Controls.RUN)
	await _ticks(20)
	var slowest := INF
	var furthest := 0.0
	var last: Vector3 = lab.player.global_position
	for i in 50:
		if i == 5: _key(KEY_V, true)
		await physics_frame
		slowest = minf(slowest, _flat(lab.player.velocity).length())
		furthest = maxf(furthest, _flat(lab.player.global_position - last).length())
		last = lab.player.global_position
	check(lab.view.third_person(), "Shift+V works while running")
	check(absf(slowest - Mover.RUN_SPEED) < 0.05 and furthest < Mover.RUN_SPEED / 60.0 * 1.5, "and the run goes on without a step or a stop (slowest %.2f, longest %.3f)" % [slowest, furthest])
	_release()

func _same_aim() -> void:
	var same := 0
	var worst := 0.0
	var spots := [Vector3(0, 0.95, 1), Vector3(-1.5, 0.95, 0.5), Vector3(1.6, 0.95, 2.4)]
	var names := ["amber", "slate", "amber"]
	for i in spots.size():
		await _view(false)
		await _stand(spots[i])
		await _look(lab.objects[names[i]].global_position)
		var first: Dictionary = lab.view.aimed
		var contact: bool = lab.last_contact
		_key(KEY_V, true)
		await _ticks(40)
		var third: Dictionary = lab.view.aimed
		worst = maxf(worst, _off(first.point))
		if third.id == first.id and first.id == names[i] and lab.last_contact == contact: same += 1
		_key(KEY_V, true)
		await _ticks(40)
		check(lab.view.aimed.id == names[i] and _off(first.point) < 0.03, "going there and back leaves the crosshair on %s" % names[i])
	check(same == spots.size(), "the same thing is aimed at, in or out of reach, after a change of view")
	check(worst < 0.03, "and the crosshair is on the same point (%.3f m)" % worst)
	await _view(true)
	await _stand(spots[0])
	await _look(lab.objects.amber.global_position)
	var before: Vector3 = lab.view.aimed.point
	_key(KEY_X, false)
	await _ticks(40)
	check(lab.view.shoulder == -1.0 and lab.view.aimed.id == "amber" and _off(before) < 0.03, "the other shoulder looks at the same place")
	_key(KEY_X, false)
	await _ticks(40)

func _reach() -> void:
	var amber: Vector3 = lab.objects.amber.global_position
	await _view(true)
	await _stand(Vector3(amber.x, 0.95, amber.z + 1.7))
	await _look(amber)
	var aimed: Dictionary = lab.view.aimed
	check(aimed.id == "amber" and lab.last_contact and lab.camera.global_position.distance_to(aimed.point) > Model.TOUCH_RANGE, "reach counts from the character, not from the camera behind it")
	check(is_equal_approx(aimed.distance, aimed.from.distance_to(aimed.point)) and aimed.from.is_equal_approx(lab.player.global_transform * View.EYE), "the distance is the one from the eyes")
	check(aimed.direction.is_equal_approx((aimed.point - aimed.from).normalized()), "a push goes from the character to the point")
	await _stand(Vector3(amber.x, 0.95, amber.z + 4.5))
	await _look(amber)
	check(lab.last_target == "amber" and not lab.last_contact, "a thing too far for the character is out of reach")

func _in_the_way() -> void:
	var amber: Vector3 = lab.objects.amber.global_position
	await _view(true)
	await _stand(Vector3(amber.x, 0.95, amber.z + 1.7))
	# it covers the eyes but ends short of the shoulder the camera looks over
	var wall := _wall(Vector3(1.0, 2.4, 0.06), Vector3(amber.x - 0.32, 1.2, amber.z + 1.25))
	await _look(amber + Vector3(0.12, 0.1, 0))
	var aimed: Dictionary = lab.view.aimed
	check(aimed.id == "amber" and aimed.blocked and not aimed.in_reach and not lab.last_contact, "the camera sees past a wall, the hand does not reach past it")
	check(absf(aimed.block_point.z - wall.global_position.z) < 0.1, "the place in the way is on the wall")
	check(lab._reticle() == Reticle.BLOCKED and lab.hud.reticle.block.is_finite(), "the crosshair says so and marks the place")
	var mana: int = lab.model.mana
	var warm: int = lab.model.target("amber").temperature
	lab.cast_requested = true
	await _ticks(3)
	check(lab.model.mana == mana and lab.model.target("amber").temperature == warm, "a cast then does nothing")
	wall.free()
	await _ticks(3)
	check(lab.last_contact and not lab.hud.reticle.block.is_finite(), "without the wall the same aim reaches")

	# earth in front of earth: one collider, and still in the way
	lab.terrain.edit_box(Vector3i(8, 2, 9), Vector3i(12, 4, 15), false)
	lab.terrain.edit_box(Vector3i(9, 2, 14), Vector3i(9, 4, 14), true)
	await _ticks(30)
	await _stand(Vector3(1.5, 0.95, 1.2))
	check(lab.view.aimed.id == "" and lab.view.aimed.blocked and lab.view.aimed.block_point.z > -4.0, "a pillar of earth is in the way of the earth behind it")
	lab._reset()
	await _ticks(30)

func _camera_and_walls() -> void:
	await _view(true)
	lab.terrain.edit_box(Vector3i(8, 2, 5), Vector3i(8, 3, 15), false)
	await _ticks(30)
	var hut: Node3D = lab.objects.wall
	var places := {"beside the hut": hut.global_transform * Vector3(0.6, 0.0, 2.5) + Vector3.UP * 0.3, "in a tunnel": Vector3(0.5, 0.95, -10.0)}
	for name in places:
		await _stand(places[name])
		var inside := 0
		var jump := 0.0
		var last: float = lab.view.boom.distance
		for i in 240:
			lab.player.rotation.y += TAU / 240.0
			lab.camera.rotation.x = 0.5 * sin(i * 0.08)
			await physics_frame
			if not _free_at(lab.camera.global_position):
				inside += 1
			jump = maxf(jump, lab.view.boom.distance - last)
			last = lab.view.boom.distance
		check(inside == 0, "turning round %s the camera is never inside anything (%d)" % [name, inside])
		check(jump < 0.12, "and never jumps back (%.2f m in one step)" % jump)
	await _stand(places["in a tunnel"])
	await _ticks(60)
	check(lab.view.boom.distance > 0.9, "a tunnel one block wide still shows the character from behind (%.2f m)" % lab.view.boom.distance)
	var back := _wall(Vector3(4, 4, 0.3), lab.player.global_position + Vector3(0, 0, 0.5))
	await _ticks(60)
	check(lab.view.boom.distance < 0.35 and lab.avatar.body.given("seen") < 0.6, "with a wall behind, the character fades instead of filling the view")
	back.free()
	lab._reset()
	await _ticks(100)
	check(absf(lab.view.boom.distance - Settings.USUAL_DISTANCE) < 0.05 and lab.avatar.body.given("seen") == 1.0, "in the open the camera is back where it was")

func _free_at(at: Vector3) -> bool:
	var ball := PhysicsShapeQueryParameters3D.new()
	ball.shape = SphereShape3D.new()
	ball.shape.radius = 0.05
	ball.transform.origin = at
	ball.exclude = lab.view._not_in_the_way()  # small loose things do not move the camera
	return lab.get_world_3d().direct_space_state.intersect_shape(ball, 1).is_empty()

## The camera comes after a runner and goes down with a landing, by little, never into anything, and not at all for who wants it still.
func _following() -> void:
	await _view(true)
	var feel = lab.fx.feel
	var seen := {}
	for still in [false, true]:
		lab.fx.limiter.reduce = still
		await _stand(Vector3(0, 0.95, 5), PI)
		await _ticks(60)
		var aim: Vector3 = -lab.camera.global_basis.z
		var most := 0.0
		var wide: float = lab.camera.fov
		var step := 0.0
		var inside := 0
		var before: Vector3 = lab.view.follow.offset
		Input.action_press(Controls.MOVE_FORWARD)
		Input.action_press(Controls.RUN)
		for i in 130:
			if i == 45: Input.action_press(Controls.JUMP)
			if i == 50: Input.action_release(Controls.JUMP)
			if i == 110: _release()
			await physics_frame
			most = maxf(most, lab.view.follow.offset.length())
			wide = maxf(wide, lab.camera.fov)
			step = maxf(step, lab.view.follow.offset.distance_to(before))
			before = lab.view.follow.offset
			if not _free_at(lab.camera.global_position): inside += 1
		seen[still] = [most, wide, step, inside, aim.distance_to(-lab.camera.global_basis.z)]
		await _ticks(90)
		seen[still].append(lab.view.follow.offset.length() + absf(lab.view.follow.back))
	lab.fx.limiter.reduce = false
	check(seen[false][0] > 0.08 and seen[false][0] < 0.45, "the camera follows a run and a jump a little late (%.2f m)" % seen[false][0])
	check(seen[false][1] > seen[true][1] + 3.0, "a sprint is seen through a wider lens (%.0f, else %.0f degrees)" % [seen[false][1], seen[true][1]])
	check(seen[false][2] < 0.06, "without a jerk (%.3f m in one step)" % seen[false][2])
	check(seen[false][3] == 0 and seen[true][3] == 0, "and never into anything")
	check(seen[false][4] < 0.001, "it goes on pointing where it did")
	check(seen[false][5] < 0.01, "and comes back to its place")
	check(seen[true][0] == 0.0, "with reduced flashes it keeps still")

func _same_movement() -> void:
	var way := []
	for third in [false, true]:
		await _view(third)
		await _stand(Vector3(0, 0.95, 5), PI)
		Input.action_press(Controls.MOVE_FORWARD)
		await _ticks(30)
		Input.action_press(Controls.JUMP)
		await _ticks(20)
		_release()
		way.append(lab.player.global_position)
		await _ticks(40)
	check(way[0].distance_to(way[1]) < 0.01, "walking and jumping go exactly as far in both views")
	var shapes: Array = lab.player.get_children().filter(func(n: Node) -> bool: return n is CollisionShape3D)
	check(shapes.size() == 1 and is_equal_approx(shapes[0].shape.radius, 0.3) and is_equal_approx(shapes[0].shape.height, 1.8), "the character that is seen changes nothing about the shape that collides")

func _the_body() -> void:
	var skeleton: Skeleton3D = lab.avatar.body.skeleton()
	check(skeleton.find_bone("pelvis") >= 0 and skeleton.get_bone_count() >= 53, "the body has the 53 bones of the character")
	check(lab.avatar.body.triangles() <= MOST_TRIANGLES, "and at most %d triangles (%d)" % [MOST_TRIANGLES, lab.avatar.body.triangles()])
	check(lab.avatar.body.draws() <= MOST_DRAWS, "drawn in few pieces")
	check(not lab.avatar.body.wear(""), "a preset says that it cannot wear another record")
	# it turns to where it goes, and to the aim when it acts
	await _view(true)
	await _stand(Vector3(0, 0.95, 4), PI)
	Input.action_press(Controls.MOVE_RIGHT)
	await _ticks(40)
	var facing: Vector3 = lab.avatar.global_basis.z
	check(facing.dot(_flat(lab.player.velocity).normalized()) > 0.98, "a free character faces the way it walks")
	lab.avatar.act("heat")
	await _ticks(15)
	facing = lab.avatar.global_basis.z
	check(facing.dot(_flat(lab.view.direction()).normalized()) > 0.97, "one that casts faces the aim, also while it walks aside")
	_release()
	# every pose is a whole body: no bone is lost
	var whole := true
	lab._toggle_fly()
	Input.action_press(Controls.MOVE_FORWARD)
	Input.action_press(Controls.RUN)
	for i in 90:
		await physics_frame
		if i == 45: _release()
		for b in skeleton.get_bone_count(): whole = whole and skeleton.get_bone_global_pose(b).is_finite()
	check(whole, "poses are finite in flight")
	check(lab.avatar.motion.Flying > 0.95, "flight has its own pose")
	lab._toggle_fly()
	lab._reset()
	await _ticks(60)

## The ball of each foot in the world, as the skeleton shows it.
func _ball(side: String) -> Vector3:
	var skeleton: Skeleton3D = lab.avatar.body.skeleton()
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("ball_" + side)).origin

func _feet() -> void:
	for run in [false, true]:
		await _view(true)
		await _stand(Vector3(0, 0.95, 5), PI)
		Input.action_press(Controls.MOVE_FORWARD)
		if run: Input.action_press(Controls.RUN)
		await _ticks(35)
		var slid := 0.0
		var steps := 0
		var start := {}
		for i in 60:
			await physics_frame
			for side: String in ["l", "r"]:
				if not lab.avatar.motion.FootDown(side == "l"):
					start.erase(side)
					continue
				if not start.has(side):
					start[side] = _ball(side)
					steps += 1
				slid = maxf(slid, _flat(_ball(side) - start[side]).length())
		_release()
		check(steps >= 3 and slid < 0.09, "%s: a foot on the ground stays there (%d steps, %.3f m)" % ["running" if run else "walking", steps, slid])

func _hands() -> void:
	await _view(true)
	await _stand(Vector3(0, 0.95, 1))
	await _look(lab.objects.amber.global_position)
	for deed in ["heat", "push"]:
		var promised: Vector3 = lab.avatar.hand_at_release(deed, lab.view.direction())
		lab.avatar.act(deed)
		await _ticks(6)
		var there: Vector3 = lab.avatar.hand() if deed == "heat" else (lab.avatar.hand() + lab.avatar.hand(-1)) * 0.5
		check(promised.distance_to(there) < 0.16, "%s leaves from the hand that is seen (%.3f m)" % [deed, promised.distance_to(there)])
		var ahead: Vector3 = there - lab.avatar.chest()
		check(ahead.normalized().dot(lab.view.direction()) > 0.6, "which is held out towards the aim")
		await _ticks(140)
	check(lab.avatar.hand().y < lab.avatar.chest().y - 0.3, "afterwards the hand hangs again")
	await _view(false)
	check(lab._hand("heat", lab.view.direction()).is_equal_approx(lab.camera.global_transform * lab.HAND), "in first person the mana leaves where it always did")

func _seated() -> void:
	await _view(true)
	await _stand(Vector3(0, 0.95, 1))
	var high: float = lab.avatar.head().y
	lab.avatar.sit(true)
	await _ticks(70)
	check(lab.avatar.seated() == 1.0 and lab.avatar.head().y < high - 0.6, "it sits down")
	check(lab.camera.global_position.y < lab.player.global_position.y + View.EYE.y, "and the camera comes down with it")
	lab.avatar.breath = 0.0
	await _ticks(2)
	var empty: float = lab.avatar.hand(-1).y
	lab.avatar.breath = 1.0
	await _ticks(2)
	check(lab.avatar.hand(-1).y > empty + 0.002, "and breathes as it is told")
	lab.avatar.breath = -1.0
	Input.action_press(Controls.MOVE_FORWARD)
	await _ticks(60)
	_release()
	check(lab.avatar.seated() == 0.0, "walking gets it up")
	lab._reset()

func _settings() -> void:
	_player_page()
	Settings.set_distance(99.0)
	check(Settings.distance() == Settings.MAX_DISTANCE, "the distance has a limit")
	Settings.set_distance(Settings.USUAL_DISTANCE)
	Settings.set_third_person(true)
	check(View.new(lab).third_person(), "the view is remembered for the next start")
	check(not lab._capture_state().has("view"), "and is no part of a save")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _view(true)
	lab.view.move_closer(1)
	check(is_equal_approx(Settings.distance(), Settings.USUAL_DISTANCE - View.DISTANCE_STEP), "the wheel brings the camera closer")

## The settings and controls pages of the game menu (shell/).
func _player_page() -> void:
	var book := Book.new("user://test-view-settings.cfg")
	Settings.set_distance(Settings.MAX_DISTANCE)
	Settings.set_third_person(true)
	Settings.set_right_shoulder(false)
	check(["third_person", "view_distance", "right_shoulder"].all(func(id: String) -> bool: return id in Book.on_page("view")), "the settings page has the view's rows")
	check(book.value("view_distance") == Settings.MAX_DISTANCE and Book.limits("view_distance") == Vector2(Settings.MIN_DISTANCE, Settings.MAX_DISTANCE), "with the values and limits of the view")
	book.reset("view")
	check(Settings.distance() == Settings.USUAL_DISTANCE and Settings.third_person() == Settings.THIRD_PERSON_BY_DEFAULT and Settings.right_shoulder(), "and its reset brings the usual values, which are kept in one place")
	# another key for the view, and back
	check(Controls.taken_by({"key": KEY_V}, Controls.JUMP) == Controls.TOGGLE_VIEW, "V counts as taken, whatever is held with it")
	Controls.rebind(Controls.TOGGLE_VIEW, {"key": KEY_B, "shift": true})
	check(Controls.label(Controls.TOGGLE_VIEW) == "Shift+B" and Controls.changed().has(Controls.TOGGLE_VIEW), "the view can have another key with Shift")
	Settings.set_third_person(false)
	lab.view.apply_settings()
	_key(KEY_V, true)
	_key(KEY_B, false)
	check(not lab.view.third_person(), "the old key and the new one without Shift do nothing")
	_key(KEY_B, true)
	check(lab.view.third_person(), "the new one with Shift switches")
	var stored := Controls.changed()
	Controls.reset_keys()
	Controls.restore(stored)
	check(Controls.label(Controls.TOGGLE_VIEW) == "Shift+B", "it is remembered with its Shift")
	Controls.reset_keys()
	check(Controls.label(Controls.TOGGLE_VIEW) == "Shift+V", "and the table's key comes back")

## In the open land the scene moves by 10 km at once when the player is far out. Nothing that is seen may notice.
func _far_away() -> void:
	OpenLand.forced = "open"
	Settings.set_third_person(true)
	lab = World.instantiate()
	lab.set_script(Walked)
	root.add_child(lab)
	await _ticks(10)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	lab._toggle_fly()
	lab.player.position = Vector3(7470, 300, 0)
	lab.player.rotation.y = -PI / 2
	Input.action_press(Controls.MOVE_FORWARD)
	Input.action_press(Controls.RUN)
	await _ticks(60)
	var swept := 0.0
	var limb := 0.0
	var changed := 0.0
	var shifts := 0
	var last := {}
	for i in 400:
		await physics_frame
		var at: Vector3 = lab.player.global_position
		var now := {"camera": lab.camera.global_position - at, "hand": lab.avatar.hand() - at, "far": at.x, "arm": lab.view.boom.distance}
		if not last.is_empty():
			swept = maxf(swept, now.camera.distance_to(last.camera))
			limb = maxf(limb, now.hand.distance_to(last.hand))
			changed = maxf(changed, absf(now.arm - last.arm))
			if absf(now.far - last.far) > 1000.0: shifts += 1
		last = now
		if shifts > 0 and at.x > -2450.0: break
	_release()
	check(shifts == 1, "flying out, the scene moves by its 10 km")
	check(swept < 0.02 and changed < 0.02, "the camera moves with it and does not sweep (%.3f m)" % swept)
	check(limb < 0.1, "and so does the character (%.3f m)" % limb)
	OpenLand.forced = "closed"
