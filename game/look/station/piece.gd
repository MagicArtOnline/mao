extends RefCounted
## A part of the station's scenery: it builds under root and leaves behind what the time of day changes.
const Kit = preload("res://look/station/mesh_kit.gd")
const Paint = preload("res://look/station/paint.gd")
const Land = preload("res://look/station/land.gd")
var root: Node3D
var paint: Paint
var land: Land
## Warm lights: {"light": Light3D, "dusk": energy, "morning": energy, "flicker": 0..1}.
var lights: Array = []
## Smoke materials, tinted with the sky.
var smoke: Array = []
## Things that turn: {"node": Node3D, "spin": radians per second} or {"node": Node3D, "vane": base yaw}.
var moving: Array = []
var prop_count := 0

func _init(a_root: Node3D, a_paint: Paint, a_land: Land) -> void:
	root = a_root
	paint = a_paint
	land = a_land

func ground(p: Vector2, lift: float = 0.0) -> Vector3:
	return Vector3(p.x, land.height(p.x, p.y) + lift, p.y)

func add(mesh: Mesh, material: Material, at: Transform3D = Transform3D.IDENTITY, shadow: bool = true, parent: Node3D = null) -> MeshInstance3D:
	return Paint.add(parent if parent != null else root, mesh, material, at, shadow)

func light(at: Vector3, tint: Color, reach: float, dusk: float, morning: float, flicker: float = 0.0, shadows: bool = false) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.light_color = tint
	lamp.omni_range = reach
	lamp.shadow_enabled = shadows
	lamp.shadow_bias = 0.06
	lamp.position = at
	lamp.light_energy = dusk
	lamp.light_volumetric_fog_energy = 0.45
	root.add_child(lamp)
	lights.append({"light": lamp, "dusk": dusk, "morning": morning, "flicker": flicker})
	return lamp

func puffs(at: Vector3, o: Dictionary) -> void:
	var p := paint.particles("smoke", o)
	p.preprocess = o.life
	p.position = at
	root.add_child(p)
	smoke.append(Paint.particle_material(p))

func metal(rough: float = 0.42, amount: float = 0.75) -> ShaderMaterial:
	return paint.mat("wood", {"grain": 0.0, "rough": rough, "metal": amount})
