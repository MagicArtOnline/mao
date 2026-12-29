extends Node3D
## The world as somebody sees it who gives all their attention to one thing: everything else loses its colour, in a wave that starts at the
## thing, and the thing stays as it is and shows more of itself. Presentation only; nothing stops and nothing else is told about it.
##
## How it is done, and why (docs/LOOKS.md): Godot copies the finished solid world before it draws anything see-through. One pass over the
## screen paints that copy back in grey; then the meshes of the thing are drawn once more with the copy as it was. The depth test cuts them
## to what is visible, so there is no mask, no second view and no halo, and it works the same in both renderers.
##
## scripts/inspect.gd calls begin, show_state each frame while it is on, and finish.
const Rules = preload("res://scripts/focus_rules.gd")
const Daylight = preload("res://look/station/daylight.gd")
const GREY = preload("res://look/reading/grey_world.gdshader")
const SURFACE = preload("res://look/reading/read_surface.gdshader")
## The world is painted first, then the thing, then whatever is see-through, by its own order.
const WORLD_ORDER := -120
const THING_ORDER := -119
## The render layer of what the reading light may touch.
const LIT_LAYER := 1 << 19
const DRAIN := "mao_drain"
## Hidden things in this group are drawn once behind the loading screen, so that the first reading does not stutter (shell/warm_up.gd).
const WARM_UP := "warm_up"
const HUGE_BOX := AABB(Vector3.ONE * -1.0e6, Vector3.ONE * 2.0e6)

var veil := MeshInstance3D.new()
var lamp := OmniLight3D.new()
## Only ever drawn while loading: a speck with the shader that the read thing gets.
var sample := MeshInstance3D.new()
var parts: Array[MeshInstance3D] = []
var _body: Node3D
var _touch := Vector3.ZERO
var _middle := Vector3.ZERO
var _copies: Array[MeshInstance3D] = []
var _grey := ShaderMaterial.new()
var _surface := ShaderMaterial.new()

func _init() -> void:
	name = "grey_world"
	var sheet := QuadMesh.new()
	sheet.size = Vector2(2, 2)
	_grey.shader = GREY
	_grey.render_priority = WORLD_ORDER
	_grey.set_shader_parameter("far", Rules.WAVE_FAR)
	_surface.shader = SURFACE
	_surface.render_priority = THING_ORDER
	veil.mesh = sheet
	veil.material_override = _grey
	veil.custom_aabb = HUGE_BOX
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	veil.visible = false
	add_child(veil)
	sample.mesh = BoxMesh.new()
	sample.mesh.size = Vector3.ONE * 0.01
	sample.material_override = _surface
	sample.custom_aabb = HUGE_BOX
	sample.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sample.visible = false
	add_child(sample)
	for hidden in [veil, sample]: hidden.add_to_group(WARM_UP)
	lamp.light_cull_mask = LIT_LAYER
	lamp.light_color = Rules.LAMP_COLOR
	lamp.light_volumetric_fog_energy = 0.0
	lamp.light_specular = 0.35
	lamp.omni_attenuation = 0.6
	lamp.visible = false
	add_child(lamp)

## drawn: the meshes that show the thing. box: around it, in its own space. touch: the place looked at, in the world.
func begin(body: Node3D, drawn: Array, box: AABB, touch: Vector3, eye: Transform3D, band: String, tint: Color) -> void:
	finish()
	_body = body
	_touch = body.global_transform.affine_inverse() * touch
	_middle = box.get_center()
	for part: MeshInstance3D in drawn:
		parts.append(part)
		part.layers |= LIT_LAYER
		var copy := MeshInstance3D.new()
		copy.mesh = part.mesh
		copy.material_override = _surface
		copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.add_child(copy)
		_copies.append(copy)
	var far := maxf(eye.origin.distance_to(touch), 0.8)
	var way := (eye.origin - touch).normalized()
	lamp.global_position = touch + way.rotated(Vector3.UP, -deg_to_rad(Rules.LAMP_SIDE)).rotated(eye.basis.x.normalized(), -deg_to_rad(Rules.LAMP_UP)) * far
	lamp.omni_range = far + box.size.length() + 1.0
	var relief: Array = Rules.RELIEF.get(body.get_meta("material", "stone"), Rules.RELIEF.stone)
	_grey.set_shader_parameter("skirt", box.size[box.size.min_axis_index()] * 0.5)
	for row in [["relief", relief[0]], ["grain", relief[1]], ["lamp", lamp.global_position], ["rings", Rules.RINGS.get(band, 1)],
		["broken", band == ""], ["ring_size", Rules.RING_SIZE * far], ["ring_color", tint]]:
		_surface.set_shader_parameter(row[0], row[1])

## progress: how far the grey has come, 0..1. attention: how far the thing itself has come forward, 0..1. calm: no wave.
func show_state(progress: float, attention: float, calm: bool) -> void:
	if progress <= 0.0 or not is_instance_valid(_body):
		finish()
		return
	veil.visible = true
	lamp.visible = attention > 0.0
	lamp.light_energy = attention * (Rules.LAMP_ENERGY if Daylight.full_quality() else Rules.LAMP_ENERGY_COMPATIBILITY)
	_grey.set_shader_parameter("center", _body.global_transform * _middle)
	_grey.set_shader_parameter("reach", Rules.wave_reach(progress))
	_grey.set_shader_parameter("amount", smoothstep(0.0, 1.0, progress) if calm else progress)
	_grey.set_shader_parameter("even", 1.0 if calm else 0.0)
	for material in [_grey, _surface]: material.set_shader_parameter("undo", _undo())
	_surface.set_shader_parameter("amount", attention)
	_surface.set_shader_parameter("touch", touched())
	_spare(1.0)
	RenderingServer.global_shader_parameter_set(DRAIN, smoothstep(0.0, 1.0, progress))

## In the Compatibility renderer the copied picture has the exposure of the environment in it already and would get it a second time.
func _undo() -> float:
	var environment := get_world_3d().environment
	return 1.0 if environment == null or Daylight.full_quality() else 1.0 / environment.tonemap_exposure

## The touched place now, in the world: it moves with the thing.
func touched() -> Vector3:
	return _body.global_transform * _touch

## Everything back as it was.
func finish() -> void:
	if not veil.visible and parts.is_empty(): return
	_spare(0.0)
	for part in parts:
		if is_instance_valid(part): part.layers &= ~LIT_LAYER
	for copy in _copies:
		if is_instance_valid(copy): copy.queue_free()
	parts.clear()
	_copies.clear()
	_body = null
	veil.visible = false
	lamp.visible = false
	RenderingServer.global_shader_parameter_set(DRAIN, 0.0)

## The heat that lies over the thing as a see-through skin keeps its colour with it.
func _spare(keep: float) -> void:
	for part in parts:
		if is_instance_valid(part) and part.material_overlay is ShaderMaterial: part.material_overlay.set_shader_parameter("keep", keep)

func _exit_tree() -> void:
	finish()
