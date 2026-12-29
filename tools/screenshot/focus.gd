extends "driver.gd"
## Pictures of names and of the close look (SHOT_DRIVER=focus): each thing before and while it is read, steps of the wave, a reading out of
## reach, calm effects, a raised brightness, the dug tunnel, and the generated land. MAO_TIME_OF_DAY chooses dusk or morning, SHOT_VIEW=third looks over the shoulder. Same public paths as driver.gd; only the player and the passage
## are put in place directly.

## Name: [thing, where the player stands from it (x, z), aim offset].
const VIEWS := {
	"stone": ["amber", Vector2(0.3, 1.7), Vector3.ZERO],
	"crate": ["crate", Vector2(0.6, 1.6), Vector3.ZERO],
	"jar": ["jar", Vector2(-0.4, 1.4), Vector3.ZERO],
	"lantern": ["lantern", Vector2(-1.3, 1.1), Vector3.ZERO],
	"bench": ["bench", Vector2(-0.2, 2.1), Vector3(0, 0.3, 0)],
	"boulder": ["boulder", Vector2(-0.9, 1.4), Vector3.ZERO],
	"rock": ["outcrop_10", Vector2(1.6, 1.6), Vector3(0, 0.1, 0)],
	"hut": ["wall", Vector2(-0.6, 4.6), Vector3(-1.0, 1.5, 1.0)],
	"fence": ["rail_2", Vector2(-1.0, 2.0), Vector3(-0.2, 0.7, 0)],
}
const WAVE_STEPS := {"wave_1": 0.25, "wave_2": 0.45, "wave_3": 0.7}

## Title and menu are driver.gd's own pictures.
func _shell_states() -> void:
	pass

func _stand(at: Vector3) -> void:
	lab.player.global_position = at
	lab.player.velocity = Vector3.ZERO
	await _wait(0.4)

func _at(id: String, offset: Vector2) -> Vector3:
	var thing: Vector3 = lab.objects[id].global_position
	var place := Vector3(thing.x + offset.x, 3.0, thing.z + offset.y)
	var leave_out: Array[RID] = [lab.player.get_rid()]
	place.y = lab._ground_height(place, leave_out, 0.0) + 0.95
	return place

## Over the shoulder the camera moves with the turn, so the turn is corrected a few times.
func _look_at_point(point: Vector3) -> void:
	for i in 6 if lab.view.third_person() else 1: await super._look_at_point(point)

func _any(names: Array) -> bool:
	return names.any(_wanted)

func _states() -> void:
	root.size = size
	await _frames(30)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if OS.get_environment("SHOT_VIEW") == "third":
		await _press(Controls.TOGGLE_VIEW)
		await _wait(0.8)
	for view in VIEWS:
		if not _any([view + "_before", view + "_read"]): continue
		var row: Array = VIEWS[view]
		await _stand(_at(row[0], row[1]))
		await _look_at_point(lab.objects[row[0]].global_position + row[2])
		await _wait(0.6)
		await _snap(view + "_before")
		await _click(1.2, MOUSE_BUTTON_RIGHT)
		await _snap(view + "_read")
		await _click(0.9, MOUSE_BUTTON_RIGHT)
	if _any(WAVE_STEPS.keys() + ["wave_back"]):
		await _stand(_at("amber", Vector2(-0.6, 2.4)))
		await _look_at_point(lab.objects.amber.global_position)
		await _wait(0.5)
		for step in WAVE_STEPS:
			await _click(WAVE_STEPS[step], MOUSE_BUTTON_RIGHT)
			await _snap(step, 2)
			await _click(1.2, MOUSE_BUTTON_RIGHT)
	if _any(["hot_before", "hot_read", "far_read", "calm_step"]):
		await _stand(_at("slate", Vector2(-0.4, 1.7)))
		await _look_at_point(lab.objects.slate.global_position)
		await _press(Controls.RECIPE_HEAT)
		for i in 9: await _click(0.25)
		await _wait(3.0)
		await _snap("hot_before")
		await _click(1.2, MOUSE_BUTTON_RIGHT)
		await _snap("hot_read")
		await _click(1.0, MOUSE_BUTTON_RIGHT)
		# the hot stone stays behind while another thing is read from out of reach
		await _stand(_at("amber", Vector2(-1.4, 4.0)))
		await _look_at_point(lab.objects.amber.global_position)
		await _click(1.2, MOUSE_BUTTON_RIGHT)
		await _snap("far_read")
		await _click(1.0, MOUSE_BUTTON_RIGHT)
		await _press(Controls.REDUCE_FLASHES)
		await _click(0.3, MOUSE_BUTTON_RIGHT)
		await _snap("calm_step", 2)
		await _click(1.0, MOUSE_BUTTON_RIGHT)
		await _press(Controls.REDUCE_FLASHES)
	if _any(["bright_before", "bright_read"]):
		# the brightness of the settings page must not change what the reading gives back
		var environment: Environment = lab.get_world_3d().environment
		environment.adjustment_enabled = true
		environment.adjustment_brightness = 1.25
		await _stand(_at("crate", Vector2(0.6, 1.6)))
		await _look_at_point(lab.objects.crate.global_position)
		await _wait(0.6)
		await _snap("bright_before")
		await _click(1.2, MOUSE_BUTTON_RIGHT)
		await _snap("bright_read")
		await _click(0.9, MOUSE_BUTTON_RIGHT)
		environment.adjustment_brightness = 1.0
	if _any(["tunnel_before", "tunnel_read"]): await _tunnel()
	if lab.open_land != null and _any(["land_before", "land_read"]): await _land()

## A passage two cells wide and high under the turf, with the crate and the jar at its dark end.
func _tunnel() -> void:
	lab.terrain.edit_box(Vector3i(7, 1, 3), Vector3i(8, 2, 13), false)
	await _wait(0.6)
	lab._put("crate", Transform3D(Basis(Vector3.UP, 0.5), Vector3(0.25, -0.7, -11.6)))
	lab._put("jar", Transform3D(Basis.IDENTITY, Vector3(-0.35, -0.7, -11.2)))
	await _stand(Vector3(0.0, 0.0, -9.6))
	await _look_at_point(lab.objects.crate.global_position)
	await _wait(0.6)
	await _snap("tunnel_before")
	await _click(1.2, MOUSE_BUTTON_RIGHT)
	await _snap("tunnel_read")
	await _click(0.9, MOUSE_BUTTON_RIGHT)

## The jar carried out to the swamp, for the generated ground, its water and its plants.
func _land() -> void:
	var stream: Node3D = lab.open_land.stream
	var middle: Vector2 = stream.OpeningLands().swamp
	var here := middle * 0.86
	var ahead := middle.normalized()
	stream.Budget = 300.0  # a picture has no frame rate
	lab.mover.set_flying(lab.player, true)
	await _stand(Vector3(here.x, stream.HeightAt(here.x, here.y) + 1.2, here.y))
	var began := Time.get_ticks_msec()
	while not stream.Settled() and Time.get_ticks_msec() - began < 60000: await process_frame
	var spot := here + ahead * 1.6
	# the lab brings back what lies as low as the swamp, so here that is where the jar belongs
	lab.objects.jar.freeze = true
	lab.spawns.jar = Transform3D(Basis.IDENTITY, Vector3(spot.x, stream.HeightAt(spot.x, spot.y) + 0.75, spot.y))
	lab._put("jar", lab.spawns.jar)
	await _wait(0.5)
	await _look_at_point(lab.objects.jar.global_position)
	await _wait(0.5)
	await _snap("land_before")
	await _click(1.2, MOUSE_BUTTON_RIGHT)
	await _snap("land_read")
