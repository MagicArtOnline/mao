extends "res://look/look.gd"
## Look #3 and the default: the measuring station. Simplified, designed shapes under believable light (D151): quiet world
## colours, no drawn outlines, strong colour only for fire, heat and magic. All procedural and original; no asset files.
## The parts are in look/station/: land, buildings, camp, plants (scenery), earth (the editable site), stones (the test stones, the
## bench and their heat), objects (the other things a spell can act on), daylight (sky, sun, air, times of day), sky_light
## (how much sky reaches a dug or closed place), paint (materials and the one wind), mesh_kit (geometry).
const Paint = preload("res://look/station/paint.gd")
const Land = preload("res://look/station/land.gd")
const LandDress = preload("res://look/station/land_dress.gd")
const Buildings = preload("res://look/station/buildings.gd")
const Camp = preload("res://look/station/camp.gd")
const Plants = preload("res://look/station/plants.gd")
const Earth = preload("res://look/station/earth.gd")
const Stones = preload("res://look/station/stones.gd")
const SkyLight = preload("res://look/station/sky_light.gd")
const Objects = preload("res://look/station/objects.gd")
const ItemSurfaces = preload("res://look/station/item_surfaces.gd")
const ManaPlaces = preload("res://scripts/mana_places.gd")
const Daylight = preload("res://look/station/daylight.gd")
## How much of the meadow is planted: the full picture, and the lighter Compatibility one.
const GRASS_FULL := 1.0
const GRASS_LIGHT := 0.65

const NO_FROST := Vector3(1.0e7, 1.0e7, 0.0)

var sky_light := SkyLight.new(Earth.SIZE, Earth.GROUND)
var paint := Paint.new({"sky_cells": sky_light.texture})
var land := Land.new()
var earth := Earth.new(paint, land)
var daylight: Daylight
var _solid := Callable()
## Lowest corner of the sky light's texture in the scene.
var _sky_corner := Vector3.ZERO
var _fx: SpellFx
## Hands values to the character's materials.
var _character := Callable()
## Scenery that is also a target, by id: the meshes its heat shows on.
var drawn := {}
## Small parts of that scenery that no heat shows on: panes, lamps, instruments.
var fittings := {}

func id() -> String: return "station"
func title() -> String: return "Measuring station (designed shapes, real light; procedural)"

func build_environment(host: Node3D, _camera_node: Node3D) -> Dictionary:
	daylight = Daylight.new()
	daylight.name = "daylight"
	daylight.build(paint, sky_light)
	host.add_child(daylight)
	set_time_of_day(wanted_time_of_day())
	return {"sun": daylight.sun, "nodes": [daylight, daylight.sun, daylight.world_environment]}

func dress_land(around: Callable) -> Object:
	land.around = around
	return LandDress.make(paint, GRASS_FULL if Daylight.full_quality() else GRASS_LIGHT)

func own_ground() -> Rect2:
	return Rect2(Land.CENTER - Vector2.ONE * Land.SIZE * 0.5, Vector2.ONE * Land.SIZE).grow(-Land.OVERLAP)

func show_site(here: bool) -> void:
	var corner := _sky_corner if here else Vector3.ONE * 1.0e7
	paint.give("sky_corner", corner)
	paint.give("frost", _frost() if here else NO_FROST)
	for give in _lit(): give.call({"sky_corner": corner})
	if daylight != null: daylight.show_site(here)

## Grass in the frozen stain is white: middle and radius of the circle.
func _frost() -> Vector3:
	return Vector3(ManaPlaces.ROWS.frost.at.x, ManaPlaces.ROWS.frost.at.y, ManaPlaces.FROST_STAIN)

func place_material(kind: String) -> Material:
	if kind != "leaf": return paint.mat(kind)
	return paint.mat("leaf", {"leaf_tex": Plants.Kit.leaf_texture(false), "dark": Color(0.19, 0.235, 0.165), "light": Color(0.40, 0.435, 0.31)})

func build_ground(host: Node3D) -> Dictionary:
	var out := {}
	for step in ground_steps(host): out.merge(step.call(), true)
	return out

func ground_steps(host: Node3D) -> Array[Callable]:
	paint.give("frost", _frost())
	var built := {"nodes": [], "triangles": 0, "props": 0, "grass": 0}
	var steps := land.build_steps(host, paint, built)
	steps.append(_build_scenery.bind(host, built))
	for strip in Plants.GRASS_STRIPS:
		steps.append(func() -> void: built.grass += built.plants.grass_strip(strip, GRASS_FULL if Daylight.full_quality() else GRASS_LIGHT))
	# every step is asked for its part of the result; it is whole after the last one
	var out: Array[Callable] = []
	for step in steps:
		out.append(func() -> Dictionary:
			step.call()
			return {"nodes": built.nodes, "stats": {"triangles": built.triangles, "props": built.props, "grass": built.grass}})
	return out

func _build_scenery(host: Node3D, built: Dictionary) -> void:
	var scenery := Node3D.new()
	scenery.name = "scenery"
	host.add_child(scenery)
	var buildings := Buildings.new(scenery, paint, land)
	buildings.hut()
	buildings.mast()
	var camp := Camp.new(scenery, paint, land)
	camp.build()
	drawn = {"wall": buildings.hut_work, "mast": buildings.mast_work, "rock": [camp.split_rock], "hearth": camp.hearth, "potside": [camp.pot]}
	fittings = {"wall": buildings.hut_fittings, "mast": buildings.mast_fittings}
	var plants := Plants.new(scenery, paint, land)
	plants.trees()
	if daylight != null: daylight.adopt([buildings, camp, plants], buildings.window)
	built.nodes.append(scenery)
	built.props = camp.prop_count
	built.plants = plants

func site_chunk(solid: Callable, x0: int, x1: int, z0: int, z1: int, size_y: int, original: Callable = Callable()) -> Dictionary:
	return earth.build(solid, original, x0, x1, z0, z1, size_y)

func prepare_site(solid: Callable, chunks: Array[Rect2i], size_y: int, original: Callable = Callable()) -> void:
	earth.prepare(solid, original, chunks, size_y)

func watch_site(solid: Callable, _size: Vector3i, corner: Vector3) -> void:
	_solid = solid
	_sky_corner = corner + sky_light.cells.Corner()
	paint.give("sky_corner", _sky_corner)
	sky_light.read(solid)
	_light_fx()

func build_fx() -> SpellFx:
	_fx = super.build_fx()
	_light_fx()
	return _fx

func dress_character(give: Callable) -> void:
	_character = give
	_light_fx()

## What is no part of the scenery but stands in its light.
func _lit() -> Array:
	var out := []
	if is_instance_valid(_fx): out.append(_fx.give)
	if _character.is_valid(): out.append(_character)
	return out

## Dust, vapour and people in a dug place are as dark as the place.
func _light_fx() -> void:
	if not _solid.is_valid(): return
	for give in _lit(): give.call({"sky_cells": sky_light.texture, "sky_corner": _sky_corner, "sky_known": true})

func site_changed(cells: Array) -> void:
	if _solid.is_valid(): sky_light.change(_solid, cells)

func cell_material() -> Material: return paint.shared("cells")

func build_prop(body: Node3D, prop_id: String, size: Vector3) -> Object:
	if prop_id in ["amber", "slate"]: return Stones.build(paint, body, prop_id, size)
	return Objects.build(paint, body, prop_id, size, drawn.get(prop_id, []))

func item_surface(name: String) -> Material: return ItemSurfaces.of(paint, name)

func warm_item(body: Node3D, meshes: Array, size: Vector3) -> Object: return ItemSurfaces.warm(paint, body, meshes, size)

func parts_of(prop_id: String, body: Node3D) -> Array:
	return super.parts_of(prop_id, body) + drawn.get(prop_id, []) + fittings.get(prop_id, [])

func site_margin() -> int: return Earth.MARGIN
func has_own_ground() -> bool: return true

## The number is ignored on purpose: the picture may not say more than the band does.
func apply_heat(handle: Object, body: Node3D, _temperature: int, band: String) -> void:
	if handle != null: (handle as Stones.Heat).show_band(body, band)

## The colour of loose ground, for whatever lifts it as dust: pale trodden earth, greener and darker where turf covers it.
func ground_tint(at: Vector3) -> Color:
	var bare := land.cover_at(at.x, at.z).a
	return Color(0.45, 0.42, 0.31).lerp(Color(0.55, 0.47, 0.38), bare)

func times_of_day() -> Array: return Daylight.TIMES.keys()
func time_of_day() -> String: return daylight.now if daylight != null else ""

func set_time_of_day(time: String) -> void:
	if daylight != null: daylight.show_time(time if Daylight.TIMES.has(time) else times_of_day()[0])

## The shared effects; what heat leaves on a surface is drawn by heat_skin.gdshader and the stones' own material.
func fx_tokens() -> FxTokens:
	var fx := FxTokens.new()
	fx.char_amount = 0.0
	return fx

## Cool dark ink and slightly greyer paper, so the interface sits back in the dusk and still reads in the morning.
func ui_tokens() -> UiTokens:
	var tokens := UiTokens.new()
	tokens.radius = 3
	tokens.ink = Color(0.071, 0.078, 0.098, 0.86)
	tokens.desk = Color("#16191f")
	tokens.raised = Color("#282c34")
	tokens.text = Color("#ece6d9")
	tokens.text_dim = Color("#b4ad9d")
	tokens.line = Color("#8a7551")
	tokens.accent = Color("#dcbc7e")
	tokens.paper = Color("#d8cfbb")
	tokens.paper_raised = Color("#e8e1d2")
	tokens.paper_dim = Color("#584e3f")
	tokens.mana = Color("#b483ea")
	tokens.grain = 0.6
	return tokens
