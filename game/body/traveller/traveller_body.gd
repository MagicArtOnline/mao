extends "res://body/body.gd"
## The one person of the game, made by art/traveller. The scene holds the skeleton and the meshes; the materials are given here.
const FIGURE := preload("res://body/traveller/traveller.glb")
## Half the height of the view in metres up to which the near and the middle level are shown.
const LEVELS := [4.5, 12.0]
const FOLDS := preload("res://body/traveller/cloth_folds.png")
const SHADERS := {
	"skin": preload("res://body/traveller/shaders/skin.gdshader"), "eyes": preload("res://body/traveller/shaders/eyes.gdshader"),
	"hair": preload("res://body/traveller/shaders/hair.gdshader"), "cloth": preload("res://body/traveller/shaders/cloth.gdshader"),
}
const Face = preload("res://body/traveller/face.gd")
var face: Face
var _skeleton: Skeleton3D
var _surfaces: Array[MeshInstance3D] = []
var _materials := {}
var _seen := 1.0

func _init() -> void:
	var figure := FIGURE.instantiate()
	add_child(figure)
	_skeleton = figure.find_children("*", "Skeleton3D", true, false)[0]
	for surface: MeshInstance3D in figure.find_children("*", "MeshInstance3D", true, false):
		_surfaces.append(surface)
		var about: Dictionary = surface.get_meta("extras", {})
		for key in about: _skeleton.set_meta(key, about[key])
		# it moves every frame and is close: distance culling and light baking have nothing to do here
		surface.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		for i in surface.mesh.get_surface_count():
			surface.set_surface_override_material(i, _material(surface.mesh.surface_get_material(i).resource_name))

	face = Face.new(_surfaces, _skeleton, _materials["eyes"])
	add_child(face)

func _material(name_: String) -> ShaderMaterial:
	if not _materials.has(name_):
		var made := ShaderMaterial.new()
		made.shader = SHADERS[name_]
		if name_ == "cloth": made.set_shader_parameter("folds", FOLDS)
		_materials[name_] = made
	return _materials[name_]

func skeleton() -> Skeleton3D: return _skeleton

func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null: show_level(level_at(camera.global_position.distance_to(_skeleton.global_position + Vector3.UP) * tan(deg_to_rad(camera.fov) / 2.0)))

## Which of the levels does for a view that shows this many metres from its middle to its edge.
static func level_at(reach: float) -> int: return 0 if reach < LEVELS[0] else 1 if reach < LEVELS[1] else 2

func show_level(level: int) -> void:
	for i in _surfaces.size(): _surfaces[i].visible = i == level and (_seen > 0.0 or only_shadow())

func set_seen(share: float) -> void:
	_seen = share
	give({"seen": share})

func set_shadow_only(on: bool) -> void:
	for surface in _surfaces: surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if on else GeometryInstance3D.SHADOW_CASTING_SETTING_ON

func only_shadow() -> bool: return _surfaces[0].cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

func give(values: Dictionary) -> void:
	for material: ShaderMaterial in _materials.values():
		for key in values: material.set_shader_parameter(key, values[key])

func given(value: String) -> Variant: return _materials.values()[0].get_shader_parameter(value)

func triangles() -> int:
	var count := 0
	for i in draws(): count += _surfaces[0].mesh.surface_get_array_index_len(i) / 3
	return count

func draws() -> int: return _surfaces[0].mesh.get_surface_count()

## A look of the face by its name (see face.gd), 0 none .. 1 all of it.
func express(look: String, share: float) -> void: face.express(look, share)
