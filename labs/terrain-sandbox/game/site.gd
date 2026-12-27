extends Node3D
const Terrain = preload("res://core/terrain_model.gd")
const ChunkView = preload("res://game/chunk_view.gd")
const SAVE_FILE := "user://terrain-site-v1.save"
const SPAWN := Vector3(8.5, 2.95, 17.5)
const REACH := 5.0
var model = Terrain.new()
var view: Node3D
var player: CharacterBody3D
var camera: Camera3D
var marker: MeshInstance3D
var hud: Label
var hint: Label
var hit: Dictionary = {}
var requested := 0
var last_status := "Approach the ridge and excavate."

func _ready() -> void:
	_make_environment()
	view = ChunkView.new()
	add_child(view)
	_rebuild_all()
	_make_player()
	_make_marker()
	_make_hud()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _make_environment() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#223b48")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_energy = 0.85
	env.ambient_light_color = Color("#c3d9df")
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	add_child(sun)
	var platform := StaticBody3D.new()
	add_child(platform)
	platform.position = Vector3(8, 1.75, 18)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(16, 0.5, 4)
	collision.shape = shape
	platform.add_child(collision)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = shape.size
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#40515d")
	mesh.material_override = mat
	platform.add_child(mesh)

func _make_player() -> void:
	player = CharacterBody3D.new()
	add_child(player)
	player.position = SPAWN
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.8
	collider.shape = capsule
	player.add_child(collider)
	camera = Camera3D.new()
	camera.position.y = 0.55
	camera.current = true
	player.add_child(camera)

func _make_marker() -> void:
	marker = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 1.012
	marker.mesh = box
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.75, 0.25, 0.27)
	marker.material_override = mat
	add_child(marker)
	marker.visible = false

func _make_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(22, 20)
	hud.add_theme_font_size_override("font_size", 21)
	layer.add_child(hud)
	var help := Label.new()
	help.position = Vector2(22, 60)
	help.text = "WASD / mouse  move & look     Space  jump     LMB  excavate     RMB  fill\nF5  save     F9  load     R  reset site     Esc  release cursor"
	layer.add_child(help)
	hint = Label.new()
	layer.add_child(hint)
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	hint.offset_left = -420
	hint.offset_right = 420
	hint.offset_top = -84
	hint.offset_bottom = -25
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var cross := Label.new()
	cross.text = "+"
	layer.add_child(cross)
	cross.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	cross.add_theme_font_size_override("font_size", 24)
	for label in [hud, help, hint, cross]:
		label.add_theme_color_override("font_outline_color", Color("#15232c"))
		label.add_theme_constant_override("outline_size", 5)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		player.rotate_y(-event.relative.x * 0.0025)
		camera.rotation.x = clampf(camera.rotation.x - event.relative.y * 0.0025, -1.45, 1.45)
	elif event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and event.button_index == MOUSE_BUTTON_LEFT:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif event.button_index == MOUSE_BUTTON_LEFT: requested = -1
		elif event.button_index == MOUSE_BUTTON_RIGHT: requested = 1
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_F5: _save()
			KEY_F9: _load()
			KEY_R:
				model = Terrain.new()
				_rebuild_all()
				_respawn()
				last_status = "Site reset. Saved version kept."
			KEY_ESCAPE: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _physics_process(delta: float) -> void:
	var move := Vector3.ZERO
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if Input.is_physical_key_pressed(KEY_W): move.z -= 1
		if Input.is_physical_key_pressed(KEY_S): move.z += 1
		if Input.is_physical_key_pressed(KEY_A): move.x -= 1
		if Input.is_physical_key_pressed(KEY_D): move.x += 1
	move = player.transform.basis * move.normalized() * 4.0
	player.velocity.x = move.x
	player.velocity.z = move.z
	if player.is_on_floor():
		player.velocity.y = 5.0 if Input.is_physical_key_pressed(KEY_SPACE) else 0.0
	else:
		player.velocity.y -= 9.8 * delta
	player.move_and_slide()
	if player.position.y < -5.0:
		_respawn()
	_aim()
	if requested != 0:
		if hit.is_empty():
			last_status = "No terrain within reach."
		else:
			var cell := surface_cell(hit.position, hit.normal, requested == 1)
			var result := _edit_cell(cell, requested == 1)
			last_status = "%s  %s" % [result.status, cell]
		requested = 0
	hud.text = "MAO / EDITABLE TERRAIN LAB   •   %d changed voxels   •   4 chunks" % model.edit_count()
	hint.text = last_status

func _aim() -> void:
	var query := PhysicsRayQueryParameters3D.create(camera.global_position, camera.global_position - camera.global_basis.z * REACH)
	query.exclude = [player.get_rid()]
	var result := get_world_3d().direct_space_state.intersect_ray(query)
	hit = result if not result.is_empty() and result.collider.has_meta("terrain") else {}
	marker.visible = not hit.is_empty()
	if marker.visible:
		marker.position = Vector3(surface_cell(hit.position, hit.normal, false)) + Vector3.ONE * 0.5

static func surface_cell(at: Vector3, normal: Vector3, placing: bool) -> Vector3i:
	var point := at + normal * (0.01 if placing else -0.01)
	return Vector3i(floori(point.x), floori(point.y), floori(point.z))

func _edit_cell(cell: Vector3i, solid: bool) -> Dictionary:
	# Avoid placing intersecting colliders into the player capsule (conservative AABB).
	var player_box := AABB(player.position - Vector3(0.31, 0.91, 0.31), Vector3(0.62, 1.82, 0.62))
	if solid and player_box.intersects(AABB(Vector3(cell), Vector3.ONE)):
		return {"status": "placement blocked by player", "chunks": []}
	var result: Dictionary = model.edit(cell, solid)
	for chunk in result.chunks:
		view.rebuild(model, chunk)
	return result

func _rebuild_all() -> void:
	for chunk in model.all_chunks():
		view.rebuild(model, chunk)

func _respawn() -> void:
	player.transform = Transform3D(Basis.IDENTITY, SPAWN)
	player.velocity = Vector3.ZERO
	camera.rotation = Vector3.ZERO

func _save() -> bool:
	var file := FileAccess.open(SAVE_FILE + ".tmp", FileAccess.WRITE)
	if file == null:
		last_status = "Save open failed."; return false
	file.store_var(model.snapshot(), false)
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK or DirAccess.rename_absolute(ProjectSettings.globalize_path(SAVE_FILE + ".tmp"), ProjectSettings.globalize_path(SAVE_FILE)) != OK:
		last_status = "Save failed."; return false
	last_status = "Terrain edits saved."
	return true

func _load() -> bool:
	var file := FileAccess.open(SAVE_FILE, FileAccess.READ)
	if file == null or file.get_length() > 150000:
		last_status = "No valid save."; return false
	var data: Variant = file.get_var(false)
	var candidate = Terrain.new()
	if not data is Dictionary or not candidate.restore(data):
		last_status = "Invalid save; terrain unchanged."; return false
	model = candidate
	_rebuild_all()
	_respawn()
	last_status = "Terrain restored; player returned to platform."
	return true
