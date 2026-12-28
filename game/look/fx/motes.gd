extends MultiMeshInstance3D
## A fixed number of small pieces (dust, embers) drawn in one call. A piece is written once, when it appears; the vertex shader
## moves it from then on. There is no emitter node and no allocation after _init, so the capacity is a hard cap: when every slot
## is taken, a new piece is simply not made.
##
## The instance transform carries the piece's parameters in full floats (custom data is only half precision in Compatibility):
## x = velocity, y = (birth, life, size), z = (pull along world up, drag, seed), origin = where it starts.
var _death: PackedFloat32Array
var _cursor := 0
var _last_death := 0.0
## Measured on 4.8: Compatibility hands an instance colour to the shader already converted from sRGB, Forward+ hands it over raw.
var _convert := RenderingServer.get_current_rendering_method() != "gl_compatibility"

func _init(capacity: int, shader: Shader) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = quad
	multimesh.instance_count = capacity
	var material := ShaderMaterial.new()
	material.shader = shader
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
	_death.resize(capacity)
	clear()

func capacity() -> int:
	return _death.size()

func clear() -> void:
	_death.fill(0.0)
	_last_death = 0.0
	for i in capacity(): multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO))
	visible = false

## clock is the time now, birth when the piece appears (it may lie ahead: a landing that is still on its way).
func emit(clock: float, birth: float, at: Vector3, velocity: Vector3, life: float, size: float, tint: Color, pull: float, drag: float, seed_value: float) -> bool:
	for step in capacity():
		var i := (_cursor + step) % capacity()
		if _death[i] > clock: continue
		_cursor = (i + 1) % capacity()
		_death[i] = birth + life
		_last_death = maxf(_last_death, birth + life)
		multimesh.set_instance_transform(i, Transform3D(Basis(velocity, Vector3(birth, life, size), Vector3(pull, drag, seed_value)), at))
		multimesh.set_instance_color(i, tint.srgb_to_linear() if _convert else tint)
		visible = true
		return true
	return false

func live(now: float) -> int:
	var n := 0
	for death in _death:
		if death > now: n += 1
	return n

func advance(now: float) -> void:
	visible = _last_death > now
	if visible: material_override.set_shader_parameter("now", now)
