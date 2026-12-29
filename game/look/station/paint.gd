extends RefCounted
## The materials of the station look: every shader, the few textures it needs (all painted here in code) and the one wind.
const Kit = preload("res://look/station/mesh_kit.gd")
## Direction (x, z) and strength. Shaders get it from mat(), particles from particle(); nothing else decides a wind.
const WIND := Vector3(0.93, 0.37, 1.0)
const SHADERS := {
	"cells": preload("res://look/station/shaders/cells.gdshader"),
	"cloth": preload("res://look/station/shaders/cloth.gdshader"),
	"earth": preload("res://look/station/shaders/earth.gdshader"),
	"far": preload("res://look/station/shaders/far.gdshader"),
	"flame": preload("res://look/station/shaders/flame.gdshader"),
	"grass": preload("res://look/station/shaders/grass.gdshader"),
	"ground": preload("res://look/station/shaders/ground.gdshader"),
	"heat_skin": preload("res://look/station/shaders/heat_skin.gdshader"),
	"land": preload("res://look/station/shaders/land.gdshader"),
	"land_fading": preload("res://look/station/shaders/land_fading.gdshader"),
	"leaf": preload("res://look/station/shaders/leaf.gdshader"),
	"rock": preload("res://look/station/shaders/rock.gdshader"),
	"shingle": preload("res://look/station/shaders/shingle.gdshader"),
	"sky": preload("res://look/station/shaders/sky.gdshader"),
	"smoke": preload("res://look/station/shaders/smoke.gdshader"),
	"spark": preload("res://look/station/shaders/spark.gdshader"),
	"stone": preload("res://look/station/shaders/stone.gdshader"),
	"water": preload("res://look/station/shaders/water.gdshader"),
	"wood": preload("res://look/station/shaders/wood.gdshader"),
}
var noise := _noise_texture()
var _shared := {}
## What every material gets besides its own parameters, and the materials to tell when it changes.
var _common := {}
var _made: Array[ShaderMaterial] = []

func _init(common: Dictionary = {}) -> void:
	_common = {"noise_tex": noise, "wind": WIND}
	_common.merge(common)

## A new material of that shader. What all share (noise, wind, light of the sky) is filled in; params override or add the rest.
func mat(shader: String, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADERS[shader]
	for key in _common: m.set_shader_parameter(key, _common[key])
	for key in params: m.set_shader_parameter(key, params[key])
	_made.append(m)
	return m

## Gives a parameter to every material, made already or later; a shader that does not have it ignores it.
func give(key: String, value: Variant) -> void:
	_common[key] = value
	for m in _made: m.set_shader_parameter(key, value)

## The same material for every caller, for surfaces that are built again and again (the site's chunks).
func shared(shader: String, params: Dictionary = {}, key: String = "") -> ShaderMaterial:
	var name := shader if key == "" else key
	if not _shared.has(name): _shared[name] = mat(shader, params)
	return _shared[name]

## Something every caller shares, made the first time it is asked for.
func once(key: String, make: Callable) -> Variant:
	if not _shared.has(key): _shared[key] = make.call()
	return _shared[key]

static func _noise_texture() -> ImageTexture:
	var source := FastNoiseLite.new()
	source.seed = 3
	source.frequency = 0.014
	source.fractal_octaves = 5
	var image := source.get_seamless_image(512, 512)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

## A small particle source. kind is "smoke" (lit puffs) or "spark" (light core, coloured body). Everything drifts down the wind.
## o: amount, life, radius, speed, size (Vector2 of scales), grow, tint, params (shader), wind (how strongly it drifts), once.
func particles(kind: String, o: Dictionary) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = o.amount
	p.lifetime = o.life
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-4, -2, -4), Vector3(14, 12, 10))
	if o.get("once", false):
		p.one_shot = true
		p.explosiveness = 0.92
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = o.radius
	m.direction = Vector3.UP
	m.spread = o.get("spread", 14.0)
	m.initial_velocity_min = o.speed * 0.75
	m.initial_velocity_max = o.speed * 1.2
	m.gravity = Vector3(WIND.x, 0.1, WIND.y) * o.get("wind", 0.16) + Vector3(0, o.get("fall", 0.0), 0)
	m.damping_min = o.get("damping", 0.0)
	m.damping_max = m.damping_min
	m.angle_max = 360.0
	m.scale_min = o.size.x
	m.scale_max = o.size.y
	m.color = o.get("tint", Color.WHITE)
	var growth := Curve.new()
	growth.max_value = 4.0
	growth.add_point(Vector2(0, 0.5))
	growth.add_point(Vector2(1, o.get("grow", 1.0)))
	var growth_texture := CurveTexture.new()
	growth_texture.curve = growth
	m.scale_curve = growth_texture
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.12, 0.45, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	var fade_texture := GradientTexture1D.new()
	fade_texture.gradient = fade
	m.color_ramp = fade_texture
	if kind == "spark":
		m.turbulence_enabled = true
		m.turbulence_noise_strength = 1.2
	p.process_material = m
	var quad := QuadMesh.new()
	quad.material = mat(kind, o.get("params", {}))
	p.draw_pass_1 = quad
	return p

## The material a particle source draws with, so the light of the day can tint smoke.
static func particle_material(p: GPUParticles3D) -> ShaderMaterial:
	return (p.draw_pass_1 as QuadMesh).material

static func add(parent: Node3D, mesh: Mesh, material: Material, at: Transform3D = Transform3D.IDENTITY, shadow: bool = true) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.transform = at
	if not shadow: node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

static func add_many(parent: Node3D, mesh: Mesh, material: Material, transforms: Array, shadow: bool = true) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = transforms.size()
	var one := mesh.get_aabb()
	var box := AABB()
	for i in transforms.size():
		many.set_instance_transform(i, transforms[i])
		box = box.merge(transforms[i] * one) if i > 0 else transforms[i] * one
	var node := MultiMeshInstance3D.new()
	node.custom_aabb = box
	node.multimesh = many
	node.material_override = material
	if not shadow: node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node
