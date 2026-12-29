extends RefCounted
## The three picture presets, made of switches the engine and the looks already have. "high" is the picture as the active look makes it; the
## others only ever take away from it, so no preset turns on what a look left out for its cost (soft sun shadows, SDFGI).
## An experiment's numbers, not measured on every kind of graphics card.
##
## ssao, ssr, volumetric_fog: kept (true) or taken away. smooth: the look's own edge smoothing, else the cheap FXAA. shadow_map: pixels
## of the sun's shadow texture. shadow_reach: metres. land_reach: metres of generated land. detail: how early far meshes get simpler (engine default 1).
const PRESETS := {
	"low": {"ssao": false, "ssr": false, "volumetric_fog": false, "smooth": false, "shadow_map": 2048, "shadow_reach": 40.0, "land_reach": 900.0, "detail": 4.0},
	"medium": {"ssao": true, "ssr": false, "volumetric_fog": true, "smooth": true, "shadow_map": 4096, "shadow_reach": 55.0, "land_reach": 1400.0, "detail": 2.0},
	"high": {"ssao": true, "ssr": true, "volumetric_fog": true, "smooth": true, "shadow_map": 4096, "shadow_reach": INF, "land_reach": INF, "detail": 1.0},
}
const EFFECTS := ["ssao", "ssr", "volumetric_fog"]

## What the look had set, read once per world, so that every preset starts from it.
var _own := {}

## Call once when a new world stands.
func adopt(world: Node) -> void:
	_own = {"view": {"use_taa": world.get_viewport().use_taa, "msaa_3d": world.get_viewport().msaa_3d}}
	var environment := environment_of(world)
	if environment != null:
		for effect in EFFECTS: _own[effect] = environment.get(effect + "_enabled")
	var sun: DirectionalLight3D = world.environment_nodes.get("sun")
	if sun != null: _own.shadow_reach = sun.directional_shadow_max_distance
	if world.open_land != null: _own.land_reach = world.open_land.stream.Reach

func apply(world: Node, name: String) -> void:
	var preset: Dictionary = PRESETS[name]
	var environment := environment_of(world)
	if environment != null:
		for effect in EFFECTS: environment.set(effect + "_enabled", _own[effect] and preset[effect])
	var sun: DirectionalLight3D = world.environment_nodes.get("sun")
	if sun != null: sun.directional_shadow_max_distance = minf(_own.shadow_reach, preset.shadow_reach)
	if world.open_land != null: world.open_land.stream.Reach = minf(_own.land_reach, preset.land_reach)
	var view := world.get_viewport()
	view.use_taa = _own.view.use_taa and preset.smooth
	view.msaa_3d = _own.view.msaa_3d if preset.smooth else Viewport.MSAA_DISABLED
	view.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if preset.smooth else Viewport.SCREEN_SPACE_AA_FXAA
	view.mesh_lod_threshold = preset.detail
	RenderingServer.directional_shadow_atlas_set_size(preset.shadow_map, true)

static func environment_of(world: Node) -> Environment:
	for node in world.environment_nodes.get("nodes", []):
		if node is WorldEnvironment: return node.environment
	return null
