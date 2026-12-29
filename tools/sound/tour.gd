extends SceneTree
## A walk through the game that is recorded: what comes out of the Master bus goes into a WAV file, with a list of what was done and which
## sounds began when. For the ear, and for tools/sound/listen.py, which measures it. Real time, about three minutes, without a window:
##
##   TOUR_OUT=/some/folder XDG_DATA_HOME="$(mktemp -d)" godot-mono --headless --path game --script "$PWD/tools/sound/tour.gd"
const ShellScene = preload("res://shell/shell.tscn")
const Shell = preload("res://shell/shell.gd")
const Mover = preload("res://scripts/mover.gd")
const Settings = preload("res://view/view_settings.gd")
const STEP_LIMIT := 14.0

## A mouse cannot be captured without a window, so the way to go is set here instead of read from the keys.
class Walker extends Mover:
	var wish := Vector3.ZERO
	var hurry := false
	func step(body: CharacterBody3D, view: Basis, _wish: Vector3, _run: bool, push: Vector3, delta: float) -> void:
		super.step(body, view, wish, hurry, push, delta)

var shell
var lab
var walker := Walker.new()
var _record := AudioEffectRecord.new()
## Ten minutes of nothing whose position is the time of the recording.
var _tape := AudioStreamPlayer.new()
var _log: Array = []

func _initialize() -> void: call_deferred("_run")

func _run() -> void:
	Settings.set_third_person(true)
	shell = ShellScene.instantiate()
	root.add_child(shell)
	await _wait(0.2)
	AudioServer.add_bus_effect(0, _record)
	_record.set_recording_active(true)
	var nothing := AudioStreamWAV.new()
	nothing.mix_rate = 8000
	var empty := PackedByteArray()
	empty.resize(8000 * 600)
	nothing.data = empty
	_tape.stream = nothing
	_tape.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child(_tape)
	_tape.play()
	shell.sounds.voices.started.connect(_heard)
	await _menus()
	await _on_foot()
	await _fire_and_force()
	await _closer_look()
	await _water_and_wood()
	await _camp()
	await _breath()
	await _high_up()
	await _frost()
	await _morning()
	await _pause()
	_finish()

func _finish() -> void:
	_record.set_recording_active(false)
	var folder := OS.get_environment("TOUR_OUT")
	_record.get_recording().save_to_wav(folder.path_join("tour.wav"))
	var file := FileAccess.open(folder.path_join("tour.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(_log, "\t"))
	file.close()
	quit(0)

# ------------------------------------------------------------------ the parts

func _menus() -> void:
	_say("title: wind, night insects, a far camp fire")
	await _wait(5.0)
	var title = shell.pages.back()
	for id in title.entries:
		title.entries[id].mouse_entered.emit()
		await _wait(0.35)
	_say("settings open and close")
	title.entries.menu_settings.pressed.emit()
	await _wait(1.2)
	shell.pages.back().back()
	await _wait(1.2)
	_say("a new world starts")
	shell.start(false)
	while shell.state == Shell.State.LOADING: await process_frame
	lab = shell.world
	lab.mover = walker
	lab.sound.voices.started.connect(_heard)
	_say("in the world, standing: wind, leaves, insects")
	await _wait(5.0)

func _on_foot() -> void:
	_say("walking on grass")
	await _go(Vector2(1.0, 6.0))
	_say("running")
	await _go(Vector2(-2.0, -1.0), true)
	_say("two jumps")
	for i in 2:
		walker.wish.y = 1.0
		await _wait(0.1)
		walker.wish.y = 0.0
		await _wait(1.4)

func _fire_and_force() -> void:
	await _go(Vector2(-3.1, 0.9))
	_say("heat on the wooden crate until it takes fire")
	for i in 9:
		if lab._heat_category(lab.model.target("crate").temperature) != "hot": await _cast(["heat"], "crate", 1.8)
	_say("(it is %s, mana %d)" % [lab._heat_category(lab.model.target("crate").temperature), lab.model.mana])
	_say("the crate burns")
	await _wait(3.0)
	await _go(Vector2(-4.2, 1.2))
	_say("push against the cask: it knocks and rolls")
	await _cast(["push"], "barrel", 3.0)
	_say("a cast at nothing is refused")
	lab.camera.rotation.x = 0.9
	await _wait(0.4)
	lab.recipe = ["heat"]
	lab.cast_requested = true
	await _wait(1.5)
	_say("heat on the clay jar and a push")
	await _go(Vector2(3.4, 3.4))
	await _cast(["heat"], "jar", 1.6)
	await _cast(["push"], "jar", 2.5)
	_say("earth is cut; filling the same place is refused")
	await _go(Vector2(0.0, 1.2))
	await _go(Vector2(0.0, -5.0))
	for tool in ["cut", "fill"]:
		lab.tool = tool
		await _look(Vector3(0.0, 0.0, -6.8))
		lab.cast_requested = true
		await _wait(1.3)
	lab.tool = "spell"
	await _go(Vector2(0.0, 1.2), true)

func _closer_look() -> void:
	await _go(Vector2(-2.9, 0.9))
	await _look(lab.objects.crate.global_position)
	_say("the burning crate is read: the world falls silent, only its fire stays")
	lab.read_requested = true
	await _wait(5.0)
	_say("back in the world")
	lab.inspect.stop()
	await _wait(2.5)

func _water_and_wood() -> void:
	_say("to the plank bridge: wood under the feet, the stream below")
	await _go(Vector2(-8.0, -1.0), true)
	await _go(Vector2(-9.7, -0.8))
	await _go(Vector2(-9.7, 1.6))
	await _go(Vector2(-14.2, 1.6))
	_say("through the water")
	await _go(Vector2(-13.8, 4.4))
	await _go(Vector2(-9.8, 4.6))
	await _wait(1.0)
	await _go(Vector2(-9.8, -1.0))

func _camp() -> void:
	_say("to the camp fire")
	await _go(Vector2(-3.0, -5.0), true)
	await _go(Vector2(8.6, -7.6), true)
	await _wait(4.0)
	_say("at the hut")
	await _go(Vector2(12.6, -11.6))
	lab.sound.air._creak = 0.5
	await _wait(3.0)

func _breath() -> void:
	_say("to the old roots, a strong place with a tone of its own")
	await _go(Vector2(8.0, -9.0), true)
	await _go(Vector2(6.8, 3.0), true)
	await _go(Vector2(2.0, 5.0), true)
	await _go(Vector2(-7.6, 11.0), true)
	await _wait(2.0)
	_say("sitting down, breathing with the ring, mana comes in")
	lab.cultivation.sit()
	await _wait(26.0)
	_say("standing up")
	lab.cultivation.stand()
	await _wait(1.5)

func _high_up() -> void:
	_say("flying up: the wind grows, the ground falls silent")
	walker.set_flying(lab.player, true)
	walker.wish = Vector3(0, 1, 0)
	walker.hurry = true
	await _wait(3.5)
	walker.wish = Vector3.ZERO
	await _wait(3.0)
	lab.player.global_position.y = _ground(lab.player.global_position) + 7.0
	_say("a fall from six metres")
	walker.set_flying(lab.player, false)
	await _wait(3.0)

func _frost() -> void:
	_say("to the frozen place: snow under the feet, its tone, no insects")
	await _go(Vector2(-7.4, -1.0), true)
	await _go(Vector2(-9.2, -4.0), true)
	await _go(Vector2(-8.8, -19.0), true)
	await _go(Vector2(-4.0, -28.0))
	await _wait(5.0)

func _morning() -> void:
	_say("morning, away from the frost: birds instead of insects")
	await _go(Vector2(-8.8, -19.0), true)
	lab.look.next_time_of_day()
	await _go(Vector2(-9.2, -4.0), true)
	await _wait(12.0)

func _pause() -> void:
	_say("saved")
	lab._save()
	await _wait(1.5)
	_say("the game menu: the world stops")
	shell.open_pause()
	await _wait(2.0)
	_say("and goes on")
	shell.resume()
	await _wait(3.0)

# ------------------------------------------------------------------ helpers

func _wait(seconds: float) -> void:
	await create_timer(seconds, true, false, true).timeout

## Seconds of the recording, not of the clock: without a sound card the two drift apart while the machine is busy.
func _now() -> float: return _tape.get_playback_position() + AudioServer.get_time_since_last_mix()

func _say(what: String) -> void:
	print("%6.1f  %s" % [_now(), what])
	_log.append({"at": _now(), "part": what})

func _heard(sound: String, _placed: bool) -> void:
	_log.append({"at": _now(), "sound": sound})

func _ground(at: Vector3) -> float:
	return lab._ground_height(at + Vector3.UP * 4.0, [lab.player.get_rid()] as Array[RID], 0.0)

## Walks in a straight line; whoever is stuck is set down at the end of the way.
func _go(to: Vector2, run: bool = false) -> void:
	walker.hurry = run
	var began := _now()
	while true:
		var here: Vector3 = lab.player.global_position
		var way := Vector3(to.x - here.x, 0, to.y - here.z)
		if way.length() < 0.35: break
		if _now() - began > STEP_LIMIT:
			_say("(stuck at %s on the way to %s)" % [here, to])
			lab.player.global_position = Vector3(to.x, _ground(Vector3(to.x, here.y + 2.0, to.y)) + 0.95, to.y)
			break
		lab.player.rotation.y = lerp_angle(lab.player.rotation.y, atan2(-way.x, -way.z), 0.2)
		lab.camera.rotation.x = lerpf(lab.camera.rotation.x, -0.1, 0.2)
		# a step in the ground is jumped
		var held_up: bool = _now() - began > 0.6 and lab.player.get_real_velocity().length() < 0.8
		walker.wish = Vector3(0, float(held_up), -1)
		await physics_frame
	walker.wish = Vector3.ZERO
	await _wait(0.4)

func _look(at: Vector3) -> void:
	for i in 40:
		var way: Vector3 = at - lab.camera.global_position
		var turn: Vector3 = lab.player.global_basis.inverse() * way
		lab.player.rotate_y(atan2(-turn.x, -turn.z) * 0.3)
		lab.camera.rotation.x = lerpf(lab.camera.rotation.x, atan2(way.y, Vector2(way.x, way.z).length()), 0.3)
		lab.view.place()
		await physics_frame

func _cast(recipe: Array, id: String, then: float) -> void:
	await _look(lab.objects[id].global_position)
	if lab.last_target != id or not lab.last_contact: _say("(meant %s, aims at '%s', in reach %s)" % [id, lab.last_target, lab.last_contact])
	lab.recipe = recipe
	lab.cast_requested = true
	await _wait(then)
