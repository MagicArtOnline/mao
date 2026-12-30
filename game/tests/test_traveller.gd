extends SceneTree
## The one person of the game (body/traveller): what his file holds, what he costs, and that face and levels do their work.
const Body = preload("res://body/traveller/traveller_body.gd")
const FILE := "res://body/traveller/traveller.glb"
const MOST := [45000, 15000, 5000]
const MATERIALS := ["cloth", "eyes", "hair", "skin"]
const MOST_BYTES := 25_000_000
var checks := 0
var failures := 0
var body: Body

func _initialize() -> void: call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame

func _run() -> void:
	body = Body.new()
	root.add_child(body)
	await _ticks(2)
	_levels()
	_bones()
	_shapes()
	await _face()
	_seen()
	body.queue_free()
	await _ticks(2)
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)

func _meshes() -> Array: return body.skeleton().find_children("*", "MeshInstance3D", true, false)

func _shown() -> Array: return _meshes().map(func(m): return m.visible)

func _levels() -> void:
	check(FileAccess.get_file_as_bytes(FILE).size() < MOST_BYTES or not FileAccess.file_exists(FILE), "the file is small")
	check(_meshes().size() == 3, "three levels of detail")
	for level in 3:
		var mesh: Mesh = _meshes()[level].mesh
		var count := 0
		var names := []
		for i in mesh.get_surface_count():
			count += mesh.surface_get_array_index_len(i) / 3
			names.append(mesh.surface_get_material(i).resource_name)
		names.sort()
		check(count > 1000 and count <= MOST[level], "level %d keeps its budget: %d" % [level, count])
		check(names == MATERIALS, "level %d has the four materials" % level)
	for i in 3:
		body.show_level(i)
		check(_shown().count(true) == 1 and _shown()[i], "only level %d is drawn" % i)
	check(Body.level_at(1.0) == 0 and Body.level_at(8.0) == 1 and Body.level_at(50.0) == 2, "the farther, the simpler")

func _bones() -> void:
	var bones := body.skeleton()
	for name in ["Root", "pelvis", "spine_03", "head", "hand_l", "hand_r", "foot_l", "ball_r", "index_03_l", "eye_l", "eye_r"]: check(bones.find_bone(name) >= 0, "a bone " + name)
	for chain: String in ["tail_front_%d_l", "tail_side_%d_r", "tail_back_%d_l", "hair_%d"]:
		for k in 3: check(bones.find_bone(chain % (k + 1)) >= 0, "a hanging bone " + chain % (k + 1))
	var straight := true
	for b in bones.get_bone_count(): straight = straight and bones.get_bone_global_rest(b).basis.is_equal_approx(Basis.IDENTITY)
	check(straight, "bones rest without rotation")
	var tall: float = bones.get_meta("height", 0.0)
	check(tall > 1.7 and tall < 1.95, "an adult's height: %.2f" % tall)

func _shapes() -> void:
	for level in 2:
		for look: String in body.face.LOOKS: check(_meshes()[level].find_blend_shape_by_name(look) >= 0, "level %d can look %s" % [level, look])
	var box: AABB = _meshes()[0].mesh.get_aabb()
	check(box.position.y > -0.02 and box.end.y < 2.0, "he stands on the ground")

func _shape(look: String) -> float:
	var near: MeshInstance3D = _meshes()[0]
	return near.get_blend_shape_value(near.find_blend_shape_by_name(look))

func _face() -> void:
	var face := body.face
	var widest := 0.0
	for i in 40:
		face._process(0.05)
		widest = maxf(widest, _shape("blink"))
	check(widest > 0.5 and _shape("blink") < 0.01, "he blinks and opens his eyes again")
	body.express("happy", 1.0)
	face._process(0.02)
	var first := _shape("happy")
	for i in 60: face._process(0.05)
	check(first > 0.0 and first < 0.5 and _shape("happy") > 0.95, "a mood comes softly")
	body.express("happy", 0.0)
	body.express("a look nobody drew", 1.0)
	for i in 60: face._process(0.05)
	check(_shape("happy") < 0.05, "and goes")
	var bones := body.skeleton()
	bones.set_bone_pose_rotation(bones.find_bone("eye_l"), Quaternion(Vector3.UP, 0.3))
	face._process(0.02)
	var look: Vector4 = body._materials["eyes"].get_shader_parameter("look")
	check(look.x > 0.002 and is_zero_approx(look.z), "an iris follows its bone")
	bones.reset_bone_poses()
	await _ticks(1)

func _seen() -> void:
	body.set_seen(0.0)
	body.show_level(0)
	check(not _shown().has(true), "nothing is drawn of one who is not seen")
	body.set_shadow_only(true)
	body.show_level(0)
	check(_shown()[0] and body.only_shadow(), "but his shadow is")
	body.set_shadow_only(false)
	body.set_seen(1.0)
	var folds: Texture2D = body._materials["cloth"].get_shader_parameter("folds")
	check(folds != null and folds.get_image().has_mipmaps(), "the clothes have their folds, which fade with distance")
	check(body.given("seen") == 1.0, "every material hears how much of him is seen")
