extends "res://game/lab.gd"

const Terrain = preload("res://core/terrain_model.gd")
const ChunkView = preload("res://game/chunk_view.gd")
const Backend = preload("res://core/backend.gd")
const SiteWork = preload("res://core/site_work.gd")
const WORLD_SAVE := "user://world-lab-v1.save"
const TERRAIN_ORIGIN := Vector3(-8, -2, -18)
var terrain = Terrain.new()
var site_work = SiteWork.new()
var terrain_view: Node3D
var terrain_hit: Dictionary = {}
var tool := "spell"
var target_marker: MeshInstance3D

func _new_model() -> RefCounted:
	return Backend.new()

func _build_room() -> void:
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#284656")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#c4d6de")
	env.ambient_light_energy = 0.85
	environment.environment = env
	add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	add_child(sun)
	_box(Vector3(16, 0.4, 8), Vector3(0, -0.2, 2), Color("#40515d"))
	# The terrain site's original flat surface (y=2) meets the lab floor (y=0).
	terrain_view = ChunkView.new()
	add_child(terrain_view)
	terrain_view.position = TERRAIN_ORIGIN
	for chunk in terrain.all_chunks():
		terrain_view.rebuild(terrain, chunk)
	spawn_positions = {"amber": Vector3(-0.8, 0.45, -0.5), "slate": Vector3(0.8, 0.45, -0.5), "bench": Vector3(2.8, 0.5, 2)}
	_make_target("amber", Vector3(0.7, 0.7, 0.7), Color("#b4906a"), 2.0)
	_make_target("slate", Vector3(0.7, 0.7, 0.7), Color("#7297b3"), 4.0)
	_make_target("bench", Vector3(2.0, 1.0, 0.9), Color("#576e63"), 0.0)
	target_marker = MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * 1.015
	target_marker.mesh = cube
	var marker_material := StandardMaterial3D.new()
	marker_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	marker_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker_material.albedo_color = Color(1, 0.7, 0.3, 0.25)
	target_marker.material_override = marker_material
	add_child(target_marker)
	target_marker.visible = false

func _build_hud() -> void:
	super._build_hud()
	# Replace inherited guidance without duplicating the HUD implementation.
	var help: Label = hud.get_parent().get_child(1)
	help.text = "WASD / mouse  move & look     1  heat     2  push     3  heat+push     Q/E  toggle heat/push\n4  excavate*     5  fill*     LMB  execute     RMB  read     F5/F9  save/load     R  reset     Esc"
	_report("* Terrain tools are experiment-only, not unlocked starter spells.")
	_update_hud()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_1, KEY_2, KEY_3: tool = "spell"
			KEY_Q:
				_toggle_action("heat")
			KEY_E:
				_toggle_action("push")
			KEY_4: tool = "cut"
			KEY_5: tool = "fill"
			# Inherited input handles save/load/reset/recipe changes.
	super._input(event)

func _toggle_action(action: String) -> void:
	if not action in ["heat", "push"]: return
	tool = "spell"
	if action in recipe:
		recipe.erase(action)
	else:
		recipe.append(action)
	_update_hud()

func _aim() -> void:
	super._aim()
	terrain_hit = {}
	target_marker.visible = false
	if tool == "spell": return
	var origin := camera.global_position
	var query := PhysicsRayQueryParameters3D.create(origin, origin - camera.global_basis.z * Model.TOUCH_RANGE)
	query.exclude = [player.get_rid()]
	var found := get_world_3d().direct_space_state.intersect_ray(query)
	if not found.is_empty() and found.collider.has_meta("terrain"):
		terrain_hit = found
		var cell := _surface_cell(found.position, found.normal, tool == "fill")
		target_marker.global_position = TERRAIN_ORIGIN + Vector3(cell) + Vector3.ONE * 0.5
		target_marker.visible = true
		target_label.text = "%s • cell %s" % [tool.to_upper(), cell]
	else:
		target_label.text = "Approach an exposed terrain face"

func _surface_cell(at: Vector3, normal: Vector3, fill: bool) -> Vector3i:
	var point := at - TERRAIN_ORIGIN + normal * (0.01 if fill else -0.01)
	return Vector3i(floori(point.x), floori(point.y), floori(point.z))

func _apply_cast(id: String, contact: bool, direction: Vector3) -> Array:
	if tool == "spell":
		return super._apply_cast(id, contact, direction)
	if terrain_hit.is_empty():
		_report("No terrain within reach.")
		return [{"status": "out of contact", "cost": 0}]
	var result := _work(_surface_cell(terrain_hit.position, terrain_hit.normal, tool == "fill"), tool == "fill", true)
	_report("%s • %s • %d mana" % [tool, result.status, result.cost])
	_update_hud()
	return [result]

func _work(cell: Vector3i, fill: bool, contact: bool) -> Dictionary:
	var player_box := AABB(player.position - Vector3(0.31, 0.91, 0.31), Vector3(0.62, 1.82, 0.62))
	var cell_box := AABB(TERRAIN_ORIGIN + Vector3(cell), Vector3.ONE)
	var result: Dictionary = site_work.apply(model, terrain, cell, fill, contact, player_box.intersects(cell_box))
	for chunk in result.chunks:
		terrain_view.rebuild(terrain, chunk)
	return result

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if player.position.y < -8:
		player.transform = Transform3D(Basis.IDENTITY, Vector3(0, 0.95, 1))
		player.velocity = Vector3.ZERO
		recoil = Vector3.ZERO

func _update_hud() -> void:
	if hud == null: return
	var selected := " + ".join(PackedStringArray(recipe)).to_upper() if tool == "spell" else tool.to_upper() + "*"
	if selected.is_empty(): selected = "EMPTY RECIPE"
	hud.text = "MAO / WORLD LAB [%s]   •   Mana %d/%d   •   Material %d   •   [%s]" % [model.backend_name(), model.mana, Model.MAX_MANA, site_work.material, selected]

func _capture_world() -> Dictionary:
	return {"version": 1, "lab": super._capture_state(), "terrain": terrain.snapshot(), "material": site_work.material}

func _restore_world(data: Dictionary) -> bool:
	if data.get("version") != 1 or not data.get("lab") is Dictionary or not data.get("terrain") is Dictionary or not data.get("material") is int:
		return false
	var candidate = Terrain.new()
	if not candidate.restore(data.terrain): return false
	if data.material < 0 or data.material != site_work.expected_material(candidate.snapshot()): return false
	# Parent restore validates the entire lab snapshot before mutation, via _new_model().
	if not super._restore_state(data.lab): return false
	terrain = candidate
	site_work.material = data.material
	for chunk in terrain.all_chunks():
		terrain_view.rebuild(terrain, chunk)
	# A saved player could be inside restored terrain after a corrupt physics pose;
	# take the safe deterministic approach for this lab.
	player.transform = Transform3D(Basis.IDENTITY, Vector3(0, 0.95, 1))
	player.velocity = Vector3.ZERO
	recoil = Vector3.ZERO
	camera.rotation = Vector3.ZERO
	tool = "spell"
	_update_hud()
	return true

func _save() -> void:
	var file := FileAccess.open(WORLD_SAVE + ".tmp", FileAccess.WRITE)
	if file == null:
		_report("Save open failed."); return
	file.store_var(_capture_world(), false)
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK or DirAccess.rename_absolute(ProjectSettings.globalize_path(WORLD_SAVE + ".tmp"), ProjectSettings.globalize_path(WORLD_SAVE)) != OK:
		_report("Save failed."); return
	_report("World saved: mana, magic state, terrain, material.")

func _load() -> void:
	var file := FileAccess.open(WORLD_SAVE, FileAccess.READ)
	if file == null or file.get_length() > 200000:
		_report("No valid world save."); return
	var data: Variant = file.get_var(false)
	if data is Dictionary and _restore_world(data):
		_report("World loaded. Player returned to the lab.")
	else:
		_report("Invalid world save; live state unchanged.")

func _reset() -> void:
	terrain = Terrain.new()
	site_work = SiteWork.new()
	for chunk in terrain.all_chunks():
		terrain_view.rebuild(terrain, chunk)
	tool = "spell"
	super._reset()
