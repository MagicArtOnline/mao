extends "res://scripts/lab.gd"

const TerrainPort = preload("res://adapters/terrain_port.gd")
const SiteWork = preload("res://scripts/site_work.gd")
const OpenLand = preload("res://scripts/open_land.gd")
const CellPick = preload("res://scripts/cell_pick.gd")
const Rules = preload("res://items/item_rules.gd")
const WORLD_SAVE := preload("res://scripts/save_files.gd").WORLD
## Save versions. 1: the lab's private GDScript terrain snapshot (Vector3i-keyed dictionary). 2: our delta list as text.
## 1 is read and migrated; anything newer than 2 is refused by name. Saves are always written as 2. The lab state
## inside has its own version (lab.gd LAB_SAVE_VERSION): version 2 world saves written before it carry lab version 1.
const SAVE_VERSION := 2
const TERRAIN_ORIGIN := Vector3(-8, -2, -18)
const START := Transform3D(Basis.IDENTITY, Vector3(0, 0.95, 1))
## Below this the player has left a world without open land.
const LOST_PLAYER := -8.0
## Set before the node enters the tree to force a backend ("handmade", "voxeltools", "hybrid", "auto"); else
## env MAO_TERRAIN_BACKEND, else project setting mao/terrain/backend, else "auto" (Voxel Tools if the addon loads).
var requested_backend := ""
var terrain
var site_work = SiteWork.new(self)
var terrain_view: Node3D
var terrain_hit: Dictionary = {}
var tool := "spell"
var target_marker: MeshInstance3D
var environment_nodes: Dictionary = {}
var ground_info: Dictionary = {}
## The generated world around the lab (scripts/open_land.gd), or null with the closed scenery.
var open_land: RefCounted

func _ready() -> void:
	terrain = TerrainPort.create(_backend_to_ask_for())
	if terrain.fallback_reason != "": push_warning("Terrain backend: " + terrain.fallback_reason)
	super._ready()

## The addon draws its own cubes, so with "auto" a look that has its own surface for the ground gets the view that shows it.
func _backend_to_ask_for() -> String:
	var asked := TerrainPort.requested_name(requested_backend)
	return "handmade" if asked == "auto" and LookRegistry.create().has_own_ground() else asked

func _new_model() -> RefCounted:
	return Model.new()

func _room_steps() -> Array:
	return [["load_sky", _build_sky], ["load_site", _build_site], ["load_land", _open_land]] + look.ground_steps(self).map(_ground_step) + [["load_things", _build_targets], ["load_things", _build_marker]]

func _build_sky() -> void:
	# The look (look/) draws the sky, the ground and the props; the world only keeps the physics and the site.
	environment_nodes = look.build_environment(self, self)
	# The lab floor keeps its collision box (top at y=0); what it looks like is the look's.
	var floor_body := StaticBody3D.new()
	add_child(floor_body)
	floor_body.position = Vector3(0, -0.2, 2)
	_add_shape(floor_body, Vector3(16, 0.4, 8))

func _build_site() -> void:
	# The terrain site's original flat surface (y=2) meets the lab floor (y=0).
	terrain_view = terrain.make_view()
	if "look" in terrain_view: terrain_view.look = look
	add_child(terrain_view)
	terrain_view.position = TERRAIN_ORIGIN
	terrain_view.rebuild_all()
	look.watch_site(terrain.is_solid, TerrainPort.SIZE, TERRAIN_ORIGIN)
	terrain.changed.connect(look.site_changed)

func _open_land() -> void:
	open_land = OpenLand.create(self, look)

func _ground_step(step: Callable) -> Array:
	return ["load_land", func() -> void: ground_info.merge(step.call(), true)]

func _build_marker() -> void:
	target_marker = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 1.8
	target_marker.mesh = box
	var marker_material := ShaderMaterial.new()
	marker_material.shader = preload("res://scripts/cell_mark.gdshader")
	marker_material.render_priority = 1
	target_marker.material_override = marker_material
	target_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(target_marker)
	target_marker.visible = false

func _input(event: InputEvent) -> void:
	if _page_swallows(event) or tool_wheel.takes(event): return
	if (event is InputEventKey or event is InputEventAction) and event.is_pressed() and not event.is_echo():
		if Controls.pressed(event, Controls.RECIPE_HEAT) or Controls.pressed(event, Controls.RECIPE_PUSH) or Controls.pressed(event, Controls.RECIPE_BOTH):
			_put_spade_away()
		elif Controls.pressed(event, Controls.TOGGLE_HEAT): _toggle_action("heat")
		elif Controls.pressed(event, Controls.TOGGLE_PUSH): _toggle_action("push")
		elif Controls.pressed(event, Controls.TOOL_CUT): _take_spade("cut")
		elif Controls.pressed(event, Controls.TOOL_FILL): _take_spade("fill")
		# Inherited input handles save/load/reset/recipe changes.
	super._input(event)

## Digging and filling are what the spade in the hand does; without it there is only magic.
func _take_spade(work: String) -> void:
	if handling.take("spade"): tool = work

func _put_spade_away() -> void:
	tool = "spell"
	if handling.in_hand() == "spade": handling.take("")

## The hand changed some other way (the wheel, a spade that was put down).
func _update_hud() -> void:
	if handling != null:
		var spade: bool = handling.in_hand() == "spade"
		if spade != (tool != "spell"): tool = "cut" if spade else "spell"
	super._update_hud()

func take_recipe(actions: Array) -> void:
	tool = "spell"
	super.take_recipe(actions)

func _toggle_action(action: String) -> void:
	if not action in ["heat", "push"]: return
	_put_spade_away()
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
	# what the blade meets first on the way to the crosshair
	var eye := view.eye()
	var found := _ray(eye, eye + view.direction() * Rules.SPADE_REACH, [player.get_rid()])
	if not found.is_empty() and terrain.is_terrain_hit(found):
		var cell := _surface_cell(found.position, found.normal, tool == "fill")
		if cell == CellPick.NONE: return
		terrain_hit = found
		target_marker.global_position = TERRAIN_ORIGIN + Vector3(cell) + Vector3.ONE * 0.5
		# no working mark while somebody looks closely: it would lie in full colour on the grey ground; and none while the last deed is still to be seen
		target_marker.visible = inspect.amount == 0.0 and not terrain.held_back and not handling.held.earth.flies()

## Why the spade has nothing under the crosshair, in words: too far (a dig moves the ground back, out of reach), not earth, or nothing at all.
func _no_ground() -> String:
	if view.aimed.collider == null: return "spade_no_ground"
	if not terrain.is_terrain_hit({"collider": view.aimed.collider}): return "spade_not_earth"
	return "spade_not_earth" if view.aimed.distance <= Rules.SPADE_REACH else "spade_too_far"

func _aims_at_something() -> bool:
	if tool == "spell": return super._aims_at_something()
	return view.aimed.collider != null and view.aimed.distance <= Rules.SPADE_REACH

## The cell a hit on the terrain means: the nearest one to dig, or to fill (scripts/cell_pick.gd).
func _surface_cell(at: Vector3, normal: Vector3, fill: bool) -> Vector3i:
	return CellPick.pick(_ground_at, at - TERRAIN_ORIGIN, normal, fill)

## Solidity for picking: the site's cells, and around them the land up to the lab floor. That land is never dug: a touch on it
## picks a cell outside the site, which the terrain rules refuse.
func _ground_at(cell: Vector3i) -> bool:
	return terrain.is_solid(cell) if terrain.contains(cell) else cell.y < -int(TERRAIN_ORIGIN.y)

func _apply_cast(id: String, contact: bool, direction: Vector3) -> Array:
	if tool == "spell":
		return super._apply_cast(id, contact, direction)
	cultivation.stand()
	if terrain_hit.is_empty():
		_report(Text.t(_no_ground()), "refused")
		_show_refused()
		sound.spells.refuse(avatar.hand())
		EventLog.shared().record("terrain", {"outcome": "refused", "code": "no_terrain", "tool": tool})
		return [{"status": "out_of_contact", "cost": 0}]
	handling.soon.now()
	var at: Vector3 = terrain_hit.position
	var wait := Rules.DIG_SECONDS if tool == "cut" else Rules.FILL_SECONDS
	var result := _work(_surface_cell(at, terrain_hit.normal, tool == "fill"), tool == "fill", true, wait)
	var action := Text.t("action_" + tool)
	if result.status == "ok":
		avatar.act(tool)
		handling.held.work(tool)
		handling.held.earth.start(tool, at, terrain_hit.normal, wait)
		# the sound of filling begins with the earth on its way off the blade, that of digging with the blade in the ground
		handling.soon.after(wait if tool == "cut" else 0.0, sound.work.bind(tool, at))
		_report(Text.t("action_done", [action, result.cost]), "ok")
	else:
		_report(Text.t("refused_plain", [action, Text.reason(str(result.status))]), "refused")
		_show_refused()
		sound.spells.refuse(avatar.hand())
	if result.status == "ok":
		unsaved = true
		learning.did("shape", tool)
	EventLog.shared().record("terrain", {"outcome": "ok", "tool": tool, "cost": int(result.cost)} if result.status == "ok" else {"outcome": "refused", "code": str(result.status), "tool": tool})
	_update_hud()
	return [result]

## wait: seconds until the change is seen; it is decided at once.
func _work(cell: Vector3i, fill: bool, contact: bool, wait := 0.0) -> Dictionary:
	var player_box := AABB(player.position - Vector3(0.31, 0.91, 0.31), Vector3(0.62, 1.82, 0.62))
	var cell_box := AABB(TERRAIN_ORIGIN + Vector3(cell), Vector3.ONE)
	# The port keeps the view in step with whatever the terrain rules changed.
	terrain.held_back = wait > 0.0
	var result: Dictionary = site_work.apply(model, terrain, cell, fill, contact, player_box.intersects(cell_box))
	if result.status == "ok": handling.soon.after(wait, _show_work.bind(cell_box, result, _keep_clear(cell_box) if fill and wait > 0.0 else null))
	else: terrain.let_go()
	return result

## Where earth is about to lie nobody can walk in any more.
func _keep_clear(box: AABB) -> StaticBody3D:
	var out := StaticBody3D.new()
	out.set_meta("terrain", true)
	_add_shape(out, box.size)
	add_child(out)
	out.global_position = box.get_center()
	return out

## A clod that did not fit into the bag lies in the hole it came from, and what lost its ground falls.
func _show_work(box: AABB, result: Dictionary, guard: StaticBody3D) -> void:
	if guard != null: guard.free()
	terrain.let_go()
	if result.get("heap") == "": hud.gained("earth", 1, model.belongings.count("earth"))
	elif result.has("heap"): handling.loose.appear(result.heap, Transform3D(Basis.IDENTITY, box.get_center()))
	handling.loose.wake(box.get_center())

func _may_cast() -> bool: return not terrain.held_back

func _may_move() -> bool: return open_land == null or not open_land.hold(player, camera)

func _at_lab() -> bool: return open_land == null or open_land.at_lab

func land_here() -> String:
	return "" if _at_lab() else open_land.stream.RegionAt(player.global_position.x, player.global_position.z)

## Out of reach of everything in the lab while the scene is somewhere else.
func workbench_env(id: String) -> Dictionary:
	var env := super.workbench_env(id)
	if open_land != null and not open_land.at_lab: env.contact = false
	return env

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if player.position.y < LOST_PLAYER if open_land == null else open_land.fell_out(player):
		if open_land != null: open_land.return_to_lab()
		player.transform = START
		player.velocity = Vector3.ZERO
		recoil = Vector3.ZERO

## The prices are the lab's own (site_work.gd), so these two can be dimmed honestly.
func _available() -> Array:
	return [true, true, true, model.mana >= SiteWork.CUT_COST, model.belongings.count("earth") > 0 and model.mana >= SiteWork.FILL_COST]

func _material_shown() -> int:
	return -1 if tool == "spell" else model.belongings.count("earth")

func _reticle() -> int:
	if tool == "spell": return super._reticle()
	if _aims_at_something() and view.aimed.blocked: return Reticle.BLOCKED
	return Reticle.IDLE if terrain_hit.is_empty() else Reticle.CELL

func _prompts() -> Array:
	if tool == "spell" or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: return super._prompts()
	if _aims_at_something() and view.aimed.blocked: return [{"text": Text.t("something_between")}]
	if terrain_hit.is_empty(): return [{"text": Text.t(_no_ground())}]
	return [{"icon": "mouse_left", "text": Text.t("action_" + tool)}]

func _debug_rows() -> Array:
	var cell := "-" if terrain_hit.is_empty() else str(_surface_cell(terrain_hit.position, terrain_hit.normal, tool == "fill"))
	return super._debug_rows() + [["Terrain", terrain.backend_name()], ["Tool", tool], ["Cell", cell], ["Material", site_work.material]]

func _slot() -> int:
	if tool == "cut": return 3
	if tool == "fill": return 4
	return super._slot()

func _capture_world() -> Dictionary:
	# Terrain is our delta list as canonical text, whatever backend shows it. The view is never saved.
	var lab := super._capture_state()
	if open_land != null: lab.player = open_land.place_to_save(player, START)
	return {"version": SAVE_VERSION, "lab": lab, "terrain": terrain.export_json(), "material": terrain.material_balance()}

## Version 1 stored {"version","site","edits": {Vector3i: bool}}; the same edits as a delta list.
func _delta_from_v1(snapshot: Dictionary) -> String:
	var edits := []
	var stored: Variant = snapshot.get("edits")
	if not stored is Dictionary: return ""
	for cell in stored:
		if not cell is Vector3i or not stored[cell] is bool: return ""
		edits.append([cell.x, cell.y, cell.z, stored[cell]])
	return JSON.stringify({"version": snapshot.get("version"), "baseline": snapshot.get("site"), "edits": edits})

## Reads a world save of version 1 or 2; sets last_load_error to a reason when it refuses. All or nothing:
## the live terrain, mana and material are left exactly as they were on any refusal.
func _restore_world(data: Dictionary) -> bool:
	last_load_error = ""
	last_load_detail = ""
	var version: Variant = data.get("version")
	if not version is int or version < 1 or version > SAVE_VERSION:
		return _refuse("save_version_unsupported", str(version) if version is int else "")
	if not data.get("lab") is Dictionary or not data.get("material") is int:
		return _refuse("save_malformed")
	var text: String = ""
	if version == 1:
		if not data.get("terrain") is Dictionary:
			return _refuse("save_malformed")
		text = _delta_from_v1(data.terrain)
	else:
		if not data.get("terrain") is String:
			return _refuse("save_malformed")
		text = data.terrain
	handling.stop_and_show()
	var previous: String = terrain.export_json()
	var imported: Dictionary = terrain.import_json(text)
	if not imported.accepted:
		return _refuse("terrain_refused", str(imported.reason))
	if data.material < 0 or data.material != terrain.material_balance():
		terrain.import_json(previous)
		return _refuse("material_mismatch")
	# Parent restore validates the entire lab snapshot before mutation, via _new_model().
	if not super._restore_state(data.lab):
		terrain.import_json(previous)
		return false
	# a save from before there was a bag knows only how much was dug
	if not data.lab.has("belongings"):
		model.belongings.bring_earth(data.material)
		handling.start_afresh()
	if open_land != null: open_land.return_to_lab()
	# A saved player could be inside restored terrain after a corrupt physics pose;
	# take the safe deterministic approach for this lab.
	player.transform = START
	player.velocity = Vector3.ZERO
	recoil = Vector3.ZERO
	camera.rotation = Vector3.ZERO
	tool = "cut" if handling.in_hand() == "spade" else "spell"
	_update_hud()
	return true

## True when the file was written.
func _save() -> bool:
	var file := FileAccess.open(WORLD_SAVE + ".tmp", FileAccess.WRITE)
	if file == null:
		_report(Text.reason("save_open_failed"), "refused"); _log_io("save", "save_open_failed"); return false
	file.store_var(_capture_world(), false)
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK or DirAccess.rename_absolute(ProjectSettings.globalize_path(WORLD_SAVE + ".tmp"), ProjectSettings.globalize_path(WORLD_SAVE)) != OK:
		_report(Text.reason("save_write_failed"), "refused"); _log_io("save", "save_write_failed"); return false
	_report(Text.t("world_saved"), "ok")
	_log_io("save", "")
	unsaved = false
	return true

## True when the save was taken over; else last_load_error says why, and nothing has changed.
func _load() -> bool:
	last_load_error = "no_valid_save"
	last_load_detail = ""
	var file := FileAccess.open(WORLD_SAVE, FileAccess.READ)
	if file == null or file.get_length() > MAX_SAVE_BYTES:
		_report(Text.reason("no_valid_save"), "refused"); _log_io("load", "no_valid_save"); _note_refused(); return false
	last_load_error = "not_a_save"
	var data: Variant = file.get_var(false)
	if data is Dictionary and _restore_world(data):
		_report(Text.t("world_loaded"), "ok")
		_log_io("load", "")
		unsaved = false
		return true
	var code: String = last_load_error if last_load_error != "" else "not_a_save"
	_report(Text.t("world_load_refused", [Text.reason_with(code, last_load_detail)]), "refused")
	_log_io("load", code)
	_note_refused()
	return false

func _reset() -> void:
	handling.stop_and_show()
	if open_land != null: open_land.return_to_lab()
	terrain.reset()
	tool = "spell"
	super._reset()
