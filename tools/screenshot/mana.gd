extends "res://../tools/screenshot/driver.gd"
## Pictures of mana coming in from the world (see README.md); run it through run.sh with SHOT_DRIVER=mana. The player is set down at
## each place; sitting, breathing and casting go through the game's own keys. SHOT_ONLY picks from: open_walk, open_sit, open_deep,
## roots_far, roots, roots_sit, frost_station, frost_far, frost, frost_sit, above (the stain and the hill in third person), gauge_empty, gauge_grown. MAO_TIME_OF_DAY picks dusk or morning.
const ManaPlaces = preload("res://scripts/mana_places.gd")

## Title and menu are driver.gd's own pictures.
func _shell_states() -> void:
	pass

func _states() -> void:
	root.size = size
	await _frames(30)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	lab.hud.end_intro()
	var frost: Vector2 = ManaPlaces.ROWS.frost.at
	var roots: Vector2 = ManaPlaces.ROWS.roots.at
	if _any("open"):
		await _stand(Vector2(3.0, 9.0), Vector2(-4.0, 3.0), -0.05)
		lab.model.try_spend(62)
		lab._update_hud()
		await _wait(3.0)
		await _snap("open_walk")
		await _sit(9.0)
		await _snap("open_sit")
		await _wait(30.0)
		await _snap("open_deep")
	if _any("roots"):
		await _stand(Vector2(0.5, 3.5), roots, 0.02)
		await _wait(4.0)
		await _snap("roots_far")
		await _stand(roots + Vector2(3.6, -4.2), roots, -0.02)
		await _snap("roots")
		await _stand(roots + Vector2(1.6, -2.3), roots, 0.0)
		lab.model.try_spend(lab.model.mana / 2)
		lab._update_hud()
		await _sit(10.0)
		await _snap("roots_sit")
	if _any("above"):
		await _press(Controls.TOGGLE_VIEW)
		await _stand(frost + Vector2(1.5, 5.0), frost, -0.45)
		await _wait(1.0)
		await _snap("above")
		await _stand(Vector2(0.0, 4.0), frost, 0.0)
		await _wait(1.0)
		await _snap("above_far")
		await _press(Controls.TOGGLE_VIEW)
	if _any("frost"):
		await _stand(Vector2(0.0, 1.0), frost, 0.10)
		await _snap("frost_station")
		await _stand(frost + Vector2(6.0, 11.0), frost, 0.05)
		await _wait(4.0)
		await _snap("frost_far")
		await _stand(frost + Vector2(2.4, 5.6), frost, -0.10)
		await _snap("frost")
		await _stand(frost + Vector2(0.9, 2.5), frost, -0.02)
		lab.model.try_spend(lab.model.mana / 2)
		lab._update_hud()
		await _sit(10.0)
		await _snap("frost_sit")
	if _any("gauge"):
		await _stand(Vector2(3.0, 9.0), Vector2(-4.0, 3.0), -0.05)
		lab.model.try_spend(lab.model.mana)
		lab._update_hud()
		await _wait(2.5)
		await _snap("gauge_empty")
		# an hour of sitting, for the store it leaves behind
		for i in 40000: lab.model.absorb("open", 0, 2, true)
		lab._update_hud()
		lab.hud.gauge.grow()
		await _wait(0.4)
		await _snap("gauge_grown")

func _any(prefix: String) -> bool:
	return only.is_empty() or Array(only).any(func(name: String) -> bool: return name.begins_with(prefix))

## Feet on the ground at a place seen from above, facing another one.
func _stand(at: Vector2, toward: Vector2, pitch: float) -> void:
	lab.cultivation.drop()
	var skip: Array[RID] = [lab.player.get_rid()]
	lab.player.position = Vector3(at.x, lab._ground_height(Vector3(at.x, 9.0, at.y), skip, 0.0) + 1.0, at.y)
	lab.player.velocity = Vector3.ZERO
	lab.player.rotation.y = atan2(at.x - toward.x, at.y - toward.y)
	lab.camera.rotation.x = pitch
	await _wait(1.0)

func _sit(seconds: float) -> void:
	await _press(Controls.CULTIVATE)
	await _wait(seconds)
	if not lab.cultivation.seated: push_error("the player did not stay seated")
