extends Node3D
## Sky, sun and air of the station at each time of day, and the slow life of the scene (firelight, cups, vane).
## Purely visual: nothing here is saved or read by a rule. Forward+ gets volumetric fog, ambient occlusion, indirect light and
## contact shadows; the Compatibility renderer has none of those, so it gets denser distance fog and a stronger sky fill.
const Paint = preload("res://look/station/paint.gd")
const SkyLight = preload("res://look/station/sky_light.gd")
const TIMES := {
	"dusk": {
		"sun_from": Vector3(-0.80, 0.27, -0.52), "sun": Color(1.0, 0.74, 0.57), "sun_energy": 1.5, "sun_fog": 1.0,
		"shade": Color(0.44, 0.47, 0.60), "ambient": 0.66, "fill": 0.36, "exposure": 1.3, "fog": Color(0.45, 0.445, 0.50), "fog_energy": 0.60, "fog_density": 0.0030, "air": 0.0045, "mist": 0.06,
		"window": 2.6, "smoke": Color(0.52, 0.52, 0.55),
		"sky": {"zenith": Color(0.155, 0.205, 0.335), "horizon": Color(0.49, 0.46, 0.49), "band": Color(0.90, 0.62, 0.45),
			"cloud_lit": Color(0.80, 0.57, 0.49), "cloud_dark": Color(0.295, 0.295, 0.395), "low": Color(0.30, 0.30, 0.36),
			"sun_tint": Color(1.0, 0.64, 0.42), "sun_glow": 0.75, "energy": 0.68, "stars": 0.6, "cover": 0.50},
	},
	"morning": {
		"sun_from": Vector3(0.42, 0.58, 0.70), "sun": Color(1.0, 0.92, 0.80), "sun_energy": 2.5, "sun_fog": 0.8,
		"shade": Color(0.60, 0.68, 0.76), "ambient": 0.60, "fill": 0.30, "exposure": 1.0, "fog": Color(0.70, 0.77, 0.80), "fog_energy": 0.9, "fog_density": 0.0021, "air": 0.0035, "mist": 0.045,
		"window": 0.35, "smoke": Color(0.78, 0.79, 0.80),
		"sky": {"zenith": Color(0.355, 0.50, 0.645), "horizon": Color(0.735, 0.80, 0.82), "band": Color(0.90, 0.86, 0.77),
			"cloud_lit": Color(0.95, 0.935, 0.90), "cloud_dark": Color(0.63, 0.685, 0.75), "low": Color(0.52, 0.55, 0.53),
			"sun_tint": Color(1.0, 0.92, 0.78), "sun_glow": 0.6, "energy": 1.0, "stars": 0.0, "cover": 0.50},
	},
}
var paint: Paint
var sky_light: SkyLight
var environment := Environment.new()
var world_environment := WorldEnvironment.new()
var sun := DirectionalLight3D.new()
## The open sky opposite the sun: without it whatever turns away from the sun is flat. No shadow, no highlight.
var fill := DirectionalLight3D.new()
var rich := false
var now := ""
var _sky: ShaderMaterial
var _mist: FogVolume
var _lights: Array = []
var _smoke: Array = []
var _moving: Array = []
var _window: StandardMaterial3D
var _clock := 0.0
var _viewport_before := {}

## Compatibility adds light up in display values, where the same energies come out much brighter.
static func strength() -> float:
	return 1.0 if full_quality() else 0.6

## The renderer that is really running, not the one asked for: Godot falls back to Compatibility without failing.
static func full_quality() -> bool:
	return RenderingServer.get_current_rendering_method() == "forward_plus" and RenderingServer.get_rendering_device() != null

func build(a_paint: Paint, a_sky_light: SkyLight) -> void:
	paint = a_paint
	sky_light = a_sky_light
	rich = full_quality()
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.4
	sun.directional_shadow_max_distance = 70.0
	sun.directional_shadow_blend_splits = true
	add_child(sun)
	fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	fill.light_specular = 0.0
	fill.light_volumetric_fog_energy = 0.0
	add_child(fill)
	_sky = paint.mat("sky")
	var sky := Sky.new()
	sky.sky_material = _sky
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	# Godot applies the ambient energy only to the plain colour, not to the sky's share, so the two are mixed.
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_sky_contribution = 0.35
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_agx_contrast = 1.15  # the default crushes the shadows this look wants to keep open
	environment.fog_enabled = true
	environment.fog_aerial_perspective = 0.55
	environment.fog_sky_affect = 0.0
	environment.fog_sun_scatter = 0.12
	environment.glow_enabled = true
	environment.glow_intensity = 0.55
	environment.glow_bloom = 0.02
	environment.glow_hdr_threshold = 1.1
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	if rich: _enrich()
	world_environment.environment = environment
	add_child(world_environment)

func _enrich() -> void:
	environment.ssao_enabled = true
	environment.ssao_radius = 1.1
	environment.ssao_intensity = 2.0
	environment.ssil_enabled = true
	environment.ssil_radius = 4.0
	environment.ssil_intensity = 0.9
	environment.ssr_enabled = true
	environment.ssr_max_steps = 48
	# Off unless asked for: it keeps lighting a hole as if the earth were still there until it is switched off and on.
	environment.sdfgi_enabled = bool(ProjectSettings.get_setting("mao/look/sdfgi", false))
	environment.sdfgi_use_occlusion = true
	environment.volumetric_fog_enabled = true
	environment.volumetric_fog_length = 90.0
	environment.volumetric_fog_detail_spread = 2.0
	environment.volumetric_fog_anisotropy = 0.55
	environment.volumetric_fog_sky_affect = 0.0
	environment.volumetric_fog_albedo = Color(0.90, 0.92, 1.0)
	environment.volumetric_fog_ambient_inject = 0.12
	sun.light_angular_distance = 0.7
	_mist = FogVolume.new()
	_mist.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	_mist.size = Vector3(9, 2.0, 62)
	_mist.position = Vector3(-14.4, -0.1, -7)
	var material := FogMaterial.new()
	material.albedo = Color(0.92, 0.95, 1.0)
	material.edge_fade = 0.9
	material.height_falloff = 1.2
	_mist.material = material
	add_child(_mist)

## Takes over what the scenery left for the time of day: lights, smoke, panes and moving parts.
func adopt(pieces: Array, window: StandardMaterial3D) -> void:
	_window = window
	for piece in pieces:
		_lights.append_array(piece.lights)
		_smoke.append_array(piece.smoke)
		_moving.append_array(piece.moving)
	for row in _lights: row.light.shadow_contact_shadows_allow = rich
	if now != "": show_time(now)

func show_time(time: String) -> void:
	now = time
	var t: Dictionary = TIMES[time]
	var from: Vector3 = t.sun_from.normalized()
	sun.transform = Transform3D(Basis.looking_at(-from), from * 40.0)
	sun.light_color = t.sun
	sun.light_energy = t.sun_energy * strength()
	sun.light_volumetric_fog_energy = t.sun_fog
	for key in t.sky: _sky.set_shader_parameter(key, t.sky[key])
	_sky.set_shader_parameter("sun_dir", from)
	var across := Vector3(-from.x, 0.75, -from.z).normalized()
	fill.basis = Basis.looking_at(-across)
	fill.light_color = t.shade
	fill.light_energy = t.fill
	# the shaders take the fill back where the earth keeps the sky out
	paint.give("sky_fill_from", across)
	paint.give("sky_fill_color", t.shade)
	paint.give("sky_fill_energy", t.fill)
	environment.ambient_light_color = t.shade
	environment.ambient_light_energy = t.ambient
	environment.tonemap_exposure = t.exposure
	environment.fog_light_color = t.fog
	environment.fog_light_energy = t.fog_energy
	environment.fog_density = t.fog_density * (0.75 if rich else 1.35)
	environment.volumetric_fog_density = t.air
	if _mist != null: (_mist.material as FogMaterial).density = t.mist
	for material: ShaderMaterial in _smoke: material.set_shader_parameter("base", t.smoke)
	if _window != null: _window.emission_energy_multiplier = t.window
	for row in _lights:
		row.light.light_energy = row[time] * strength()
		row.light.visible = row[time] > 0.0

func _process(delta: float) -> void:
	_clock += delta
	sky_light.advance(delta)
	for row in _moving:
		if row.has("spin"): row.node.rotation.y += delta * row.spin
		else: row.node.rotation.y = row.vane + sin(_clock * 0.9) * 0.14
	for row in _lights:
		if row.flicker > 0.0 and now != "": row.light.light_energy = row[now] * strength() * (1.0 + row.flicker * (0.10 * sin(_clock * 9.0) + 0.07 * sin(_clock * 23.0 + 1.0)))

## Edge smoothing belongs to the picture this look makes, so it is set with it and handed back with it.
func _enter_tree() -> void:
	var view := get_viewport()
	_viewport_before = {"use_taa": view.use_taa, "msaa_3d": view.msaa_3d}
	if full_quality(): view.use_taa = true
	else: view.msaa_3d = Viewport.MSAA_2X

func _exit_tree() -> void:
	for key in _viewport_before: get_viewport().set(key, _viewport_before[key])
