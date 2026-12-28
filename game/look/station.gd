extends "res://look/look.gd"
## Look #3 and the default: the measuring station. Simplified, designed shapes under believable light (D151): quiet world
## colours, no drawn outlines, strong colour only for fire, heat and magic. All procedural and original; no asset files.
## The parts are in look/station/: land, buildings, camp, plants (scenery), earth (the editable site), stones (the test stones, the
## bench and their heat), objects (the other things a spell can act on), daylight (sky, sun, air, times of day), paint (materials and the one wind), mesh_kit (geometry).
const Paint = preload("res://look/station/paint.gd")
const Land = preload("res://look/station/land.gd")
const Buildings = preload("res://look/station/buildings.gd")
const Camp = preload("res://look/station/camp.gd")
const Plants = preload("res://look/station/plants.gd")
const Earth = preload("res://look/station/earth.gd")
const Stones = preload("res://look/station/stones.gd")
const Objects = preload("res://look/station/objects.gd")
const Daylight = preload("res://look/station/daylight.gd")
## Grass clumps tried over the 64 m square: the full picture, and the lighter Compatibility one.
const GRASS_FULL := 90000
const GRASS_LIGHT := 45000

var paint := Paint.new()
var earth := Earth.new(paint)
var daylight: Daylight
var land: Land
## Scenery that is also a target, by id: the mesh its heat shows on.
var drawn := {}

func id() -> String: return "station"
func title() -> String: return "Measuring station (designed shapes, real light; procedural)"

func build_environment(host: Node3D, _camera_node: Node3D) -> Dictionary:
	daylight = Daylight.new()
	daylight.name = "daylight"
	daylight.build(paint)
	host.add_child(daylight)
	set_time_of_day(wanted_time_of_day())
	return {"sun": daylight.sun, "nodes": [daylight, daylight.sun, daylight.world_environment]}

func build_ground(host: Node3D) -> Dictionary:
	land = Land.new()
	var built := land.build(host, paint)
	var scenery := Node3D.new()
	scenery.name = "scenery"
	host.add_child(scenery)
	var buildings := Buildings.new(scenery, paint, land)
	buildings.hut()
	buildings.mast()
	var camp := Camp.new(scenery, paint, land)
	camp.build()
	drawn = {"wall": buildings.timber_work, "rock": camp.split_rock, "potside": camp.pot}
	var plants := Plants.new(scenery, paint, land)
	plants.trees()
	var grass := plants.grass(GRASS_FULL if Daylight.full_quality() else GRASS_LIGHT)
	if daylight != null: daylight.adopt([buildings, camp, plants], buildings.window)
	return {"nodes": built.nodes + [scenery], "stats": {"triangles": built.triangles, "props": camp.prop_count, "grass": grass}}

func site_chunk(solid: Callable, x0: int, x1: int, z0: int, z1: int, size_y: int, original: Callable = Callable()) -> Dictionary:
	return earth.build(solid, original, x0, x1, z0, z1, size_y)

func build_prop(body: Node3D, prop_id: String, size: Vector3) -> Object:
	if prop_id in ["amber", "slate"]: return Stones.build(paint, body, prop_id, size)
	return Objects.build(paint, body, prop_id, size, drawn.get(prop_id))

## The number is ignored on purpose: the picture may not say more than the band does.
func apply_heat(handle: Object, body: Node3D, _temperature: int, band: String) -> void:
	(handle as Stones.Heat).show_band(body, band)

## The colour of loose ground, for whatever lifts it as dust: pale trodden earth, greener and darker where turf covers it.
func ground_tint(at: Vector3) -> Color:
	var bare := land.cover_at(at.x, at.z).a if land != null else 1.0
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
