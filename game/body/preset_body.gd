extends "res://body/body.gd"
## The stand-in until the character maker is part of the game: one finished character, made by tools/body-preset/bake.sh.
## To be replaced by a body that wears any record; see game/body/README.md.
const PRESET := preload("res://body/presets/traveller.scn")
var _skeleton: Skeleton3D
var _surface: MeshInstance3D

func _init() -> void:
	_skeleton = PRESET.instantiate()
	_surface = _skeleton.get_child(0)
	# it moves every frame and is close: distance culling and light baking have nothing to do here
	_surface.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(_skeleton)
	_skeleton.position.y = _skeleton.get_meta("lift", 0.0)

func skeleton() -> Skeleton3D: return _skeleton

func set_seen(share: float) -> void:
	for material in _materials(): material.set_shader_parameter("seen", share)
	_surface.visible = share > 0.0 or _surface.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

func set_shadow_only(on: bool) -> void:
	_surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if on else GeometryInstance3D.SHADOW_CASTING_SETTING_ON

func give(values: Dictionary) -> void:
	for material in _materials():
		for key in values: material.set_shader_parameter(key, values[key])

func triangles() -> int:
	var count := 0
	for i in _surface.mesh.get_surface_count(): count += _surface.mesh.surface_get_array_index_len(i) / 3
	return count

func _materials() -> Array:
	return range(_surface.mesh.get_surface_count()).map(func(i: int) -> Material: return _surface.mesh.surface_get_material(i))
