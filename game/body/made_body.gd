extends "res://body/body.gd"
## The body of a made character: a share code of the creator, shown by figure/CharacterView.cs. Any code of any person may be worn.
const CharacterView = preload("res://body/figure/CharacterView.cs")
const Person = preload("res://body/person.gd")

var _view := CharacterView.new()
var _surface: MeshInstance3D
var _seen := 1.0

func _init(person: String) -> void:
	add_child(_view)
	_view.OwnPose = false
	_surface = _view.Surface
	# it moves every frame and is close: distance culling and light baking have nothing to do here
	_surface.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	if not _view.Wear(person): _view.Wear(Person.DEFAULT)
	_view.Reshaped.connect(reshaped.emit)

func skeleton() -> Skeleton3D: return _view.Skeleton

## What is worn now, as a share code.
func person() -> String: return _view.Code

func wear(record: String) -> bool: return _view.Wear(record)

func wear_soon(record: String) -> bool: return _view.WearSoon(record)

func busy() -> bool: return _view.Busy

func look_along(way: Vector3) -> void:
	if _view.FaceMoves: _view.LookAlong(way)

func set_seen(share: float) -> void:
	if share != _seen: give({"seen": share})
	_seen = share
	_surface.visible = share > 0.0 or _only_shadow()
	_view.FaceMoves = _surface.visible and not _only_shadow()

func set_shadow_only(on: bool) -> void:
	_surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if on else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_view.FaceMoves = _surface.visible and not on

func give(values: Dictionary) -> void: _view.Give(values)

func triangles() -> int:
	var count := 0
	for i in _surface.mesh.get_surface_count(): count += _surface.mesh.surface_get_array_index_len(i) / 3
	return count

func _only_shadow() -> bool: return _surface.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

func _materials() -> Array:
	return range(_surface.mesh.get_surface_count()).map(func(i: int) -> Material: return _surface.get_surface_override_material(i))
