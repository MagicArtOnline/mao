extends SceneTree
const Model = preload("res://core/magic_model.gd")
const Lab = preload("res://game/lab.tscn")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, description: String) -> void:
	checks += 1
	if condition:
		print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func _run() -> void:
	var m = Model.new()
	var result: Array = m.cast(["heat"], "amber", true)
	check(result[0].status == "ok" and m.mana == 98 and m.targets.amber.temperature == 30, "heat transfers energy, debits once")
	m.cast(["heat"], "slate", true)
	check(m.targets.slate.temperature == 25, "different heat capacity yields different temperature")
	result = m.cast(["push"], "amber", false)
	check(result[0].status == "out of contact" and m.mana == 96, "no contact means no cost/effect")
	result = m.cast(["heat"], "missing", true)
	check(result[0].status == "no target" and m.mana == 96, "missing target never charged")
	result = m.cast(["heat", "push"], "bench", true)
	check(result[0].status == "ok" and result[1].status != "ok" and m.mana == 94 and m.targets.bench.temperature == 22, "independent valid branch works; failed branch is free")
	m.mana = 1
	result = m.cast(["heat", "push"], "amber", true)
	check(result[0].status == "insufficient mana" and result[1].status == "ok" and m.mana == 0, "funded branch works even when another is unfunded")
	result = m.cast(["push"], "amber", true)
	check(result[0].status == "insufficient mana" and m.mana == 0, "empty account cannot go negative")
	m.mana = 10
	result = m.cast(["push"], "amber", true, false)
	check(result[0].status != "ok" and m.mana == 10, "missing reaction anchor rejects push")
	result = m.cast(["unknown", "heat"], "amber", true)
	check(result[0].status == "unknown action" and result[1].status == "ok" and m.mana == 8, "unknown primitive does not block independent valid branch")
	result = m.cast(["heat", "heat"], "amber", true)
	check(result[0].status == "invalid recipe" and m.mana == 8, "duplicate branch rejected by bounded spike grammar")
	m.targets.amber.temperature = 200
	result = m.cast(["heat"], "amber", true)
	check(result[0].status == "thermal limit" and m.mana == 8, "thermal cap does not charge unused transfer")
	var saved: Dictionary = m.snapshot()
	var n = Model.new()
	check(n.restore(saved) and n.snapshot() == saved, "snapshot round trip exact")
	saved.mana = -1
	check(not n.restore(saved) and n.mana == 8, "bad snapshot rejected without mutation")
	saved = m.snapshot()
	saved.targets.amber.capacity = 999
	check(not n.restore(saved) and n.targets.amber.capacity == 2, "save cannot change material constants")
	var scene = Lab.instantiate()
	root.add_child(scene)
	await physics_frame
	await physics_frame
	check(scene.objects.size() == 3 and scene.player != null and scene.camera != null, "3D room and player initialize")
	scene.player.position = Vector3(-0.8, 0.95, -1.3)
	scene.camera.rotation.x = -0.55
	await physics_frame
	await physics_frame
	scene._aim()
	check(scene.last_target == "amber" and scene.last_contact, "camera ray acquires reachable physical body")
	scene.recipe = ["heat", "push"]
	var stone: RigidBody3D = scene.objects.amber
	var initial := stone.global_position
	result = scene._apply_cast(scene.last_target, scene.last_contact, Vector3.FORWARD)
	check(result.size() == 2 and result[0].status == "ok" and result[1].status == "ok" and scene.model.mana == 97, "scene adapter executes both branches")
	check(scene.recoil.z > 0.0, "push returns opposing reaction to player")
	for i in range(20):
		await physics_frame
	check(stone.global_position.z < initial.z - 0.05, "actual Godot rigid body moves from impulse")
	var live: Dictionary = scene._capture_state()
	scene._save()
	check(FileAccess.file_exists(scene.SAVE_FILE), "save writes disk file")
	scene._reset()
	check(scene.model.mana == 100 and scene.model.targets.amber.temperature == 20, "reset resets state")
	scene._load()
	check(scene.model.mana == 97 and scene.model.targets.amber.temperature == 30 and scene.model.cast_count == live.model.cast_count, "disk load restores mana, heat, and cast count without replay")
	check(stone.transform.is_equal_approx(live.bodies.amber.transform), "disk load restores body transform")
	check(stone.linear_velocity.is_equal_approx(live.bodies.amber.linear), "disk load restores velocity")
	var corrupt: Dictionary = scene._capture_state()
	corrupt.bodies.amber.linear = Vector3(INF, 0, 0)
	check(not scene._restore_state(corrupt) and scene.model.mana == 97, "invalid physics save rejected without changing live state")
	scene.queue_free()
	await process_frame
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)
