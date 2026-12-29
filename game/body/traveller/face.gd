extends Node
## The face lives by itself: it blinks, and the irises follow the eye bones, which the movement turns. A mood or a sound of speech is asked
## for with express() and comes and goes softly.
const LOOKS := ["blink", "happy", "focused", "surprised", "hurt", "effort", "aa", "ih", "ou", "ee", "oh", "mm"]
const BLINK := 0.16  # seconds for a whole one
const PAUSE := [2.2, 6.0]
const SPEED := 7.0  # how fast a mood comes, shares per second near its goal
const EYEBALL := 0.012  # metres an iris moves for one radian
const FARTHEST := Vector2(0.0055, 0.0030)

## Whether it blinks by itself.
var alive := true
var _surfaces: Array[MeshInstance3D]
var _skeleton: Skeleton3D
var _eyes: ShaderMaterial
var _wanted := {}
var _now := {}
var _clock := 0.0
var _next := 1.5
var _chance := RandomNumberGenerator.new()

func _init(surfaces: Array[MeshInstance3D], skeleton: Skeleton3D, eyes: ShaderMaterial) -> void:
	name = "face"
	_surfaces = surfaces
	_skeleton = skeleton
	_eyes = eyes

## 0 none .. 1 all of it.
func express(look: String, share: float) -> void:
	if look in LOOKS: _wanted[look] = clampf(share, 0.0, 1.0)

func shown(look: String) -> float: return _now.get(look, 0.0)

func _process(delta: float) -> void:
	_clock += delta
	if _clock > _next + BLINK:
		_clock = 0.0
		_next = _chance.randf_range(PAUSE[0], PAUSE[1])
	var closed := sin(PI * clampf((_clock - _next) / BLINK, 0.0, 1.0)) if alive else 0.0
	for look: String in _wanted:
		_now[look] = lerpf(_now.get(look, 0.0), _wanted[look], 1.0 - exp(-SPEED * delta))
		if look != "blink": _shape(look, _now[look])
	_shape("blink", maxf(closed, _now.get("blink", 0.0)))
	var left := _turned("eye_l")
	var right := _turned("eye_r")
	_eyes.set_shader_parameter("look", Vector4(left.x, left.y, right.x, right.y))

func _shape(look: String, share: float) -> void:
	for surface in _surfaces:
		var at := surface.find_blend_shape_by_name(look)
		if at >= 0: surface.set_blend_shape_value(at, share)

## Where an iris is for the turn its bone has in the head.
func _turned(bone: String) -> Vector2:
	var at := _skeleton.find_bone(bone)
	var way := _skeleton.get_bone_pose_rotation(at) * Vector3.BACK
	return (Vector2(atan2(way.x, way.z), asin(clampf(way.y, -1.0, 1.0))) * EYEBALL).clamp(-FARTHEST, FARTHEST)
