extends RefCounted
## The Look contract: everything the player SEES, behind one small interface. The game logic, the magic bridge, the Terrain
## port and the world scripts never name a concrete look; they ask the active one (look/look_registry.gd). A look only
## consumes state (a solidity callable, a temperature, a mana count) and returns or adds visuals. It never changes any state
## and never decides anything. Add a look by extending this script and listing it in look_registry.gd (see docs/LOOKS.md).
##
## Methods return nothing or empty by default so a minimal look still runs; test_looks.gd checks that every registered look
## returns non-empty visuals for each of them.

const UiTokens = preload("res://ui/ui_tokens.gd")
const FxTokens = preload("res://look/fx/fx_tokens.gd")
const SpellFx = preload("res://look/fx/spell_fx.gd")

## Registry name, e.g. "voxel_placeholder".
func id() -> String: return "base"

## One line for humans, shown by the screenshot tool.
func title() -> String: return "base look"

## Adds the sky, light and environment to host. Returns {"sun": DirectionalLight3D, "nodes": Array of nodes added}.
## camera_node is what far things (sun disc) follow.
func build_environment(_host: Node3D, _camera_node: Node3D) -> Dictionary: return {}

## Adds the ground around and under the lab (the floor look, decorative landscape). Never editable, never saved.
## Returns {"nodes": Array, "stats": Dictionary}. The lab floor collision is the world's, not the look's.
func build_ground(_host: Node3D) -> Dictionary: return {}

## The same work as build_ground in pieces, for a loading screen that must keep moving: Callables to call in order, each returning its part
## of build_ground's result. A look whose ground takes more than a moment overrides it.
func ground_steps(host: Node3D) -> Array[Callable]: return [build_ground.bind(host)]

## Dresses the generated land around the lab: an object that implements ILandDress (land/ILandDress.cs). Null for a look that cannot;
## the world then keeps the look's own closed scenery. around(x, z) is the height of that land in the scene. Called before build_ground.
func dress_land(_around: Callable) -> Object: return null

## The rectangle seen from above (x, z) that build_ground covers itself when there is generated land around it.
func own_ground() -> Rect2: return Rect2()

## The player's character stands in this look's light: give(values) hands shader values to all of its materials. The bodies understand
## sky_known, sky_cells and sky_corner (look/station/shaders/sky_light.gdshaderinc). Default: nothing to say.
func dress_character(_give: Callable) -> void: pass

## Whether the lab is where the scene shows it. It is not while the player is so far away that the scene's origin has moved.
func show_site(_here: bool) -> void: pass

## Turns one chunk of the editable site into a mesh. solid(Vector3i) -> bool answers from the Terrain port; the chunk covers
## columns x0..x1-1, z0..z1-1 and layers 0..size_y-1. Returns {"mesh": ArrayMesh or null, "faces": int}. What is seen is what is
## touched: the mesh is the collision too, whether it follows the cell faces or rounds them. A look that rounds them must keep
## every solid cell visible and solid, keep every empty cell open, and stay within CellPick.REACH of the cells.
## Optional keys: "shapes", the same surface as ready collision shapes (an Array of Shape3D, of which unchanged ones may be handed over again); "dressing", a Node3D of loose things on the chunk (grass,
## clods) that must not hold a collider. original(Vector3i) -> bool, when valid, says whether the cell was solid before anybody
## edited the site, so a look can tell a fresh cut or loose fill from old ground.
func site_chunk(_solid: Callable, _x0: int, _x1: int, _z0: int, _z1: int, _size_y: int, _original: Callable = Callable()) -> Dictionary: return {"mesh": null, "faces": 0}

## Told before several chunks are built one after the other (Rect2i of columns each), so a look may work on them at the same time.
## It may do nothing: site_chunk has to give the same answer either way.
func prepare_site(_solid: Callable, _chunks: Array[Rect2i], _size_y: int, _original: Callable = Callable()) -> void: pass

## How many cells away from an edit site_chunk can change; chunks nearer than that are built again.
func site_margin() -> int: return 1

## True when the look's ground is more than cubes, so that a terrain backend which draws its own should not be picked by default.
func has_own_ground() -> bool: return false

## The editable site as the look may read it: solid(Vector3i) -> bool from the Terrain port, its size in cells and the world position
## of its low corner. Called once, when the site stands; site_changed then follows every change, whatever terrain backend draws it.
func watch_site(_solid: Callable, _size: Vector3i, _corner: Vector3) -> void: pass

## These cells (Vector3i) may have changed. For what a look works out from the cells besides their mesh, such as light.
func site_changed(_cells: Array) -> void: pass

## What a terrain backend that draws plain cells itself should draw them with; null leaves the backend's own.
func cell_material() -> Material: return null

## The look's own material for the shared scenery of the strong places (look/strong_places.gd): "wood" (colour in the vertices), "rock" or
## "leaf" (leaf cards, colours as mesh_kit.gd writes them). Null takes a plain one.
func place_material(_kind: String) -> Material: return null

## Builds a prop under body: a physics body that already has the lab's own shapes and the meta "material" (stone, wood, metal, clay
## or cloth). The ids are those of scripts/lab_objects.gd; for one it does not know a look can fall back on plain_props.gd. Returns a
## handle that apply_heat receives. size is the box around the body.
func build_prop(_body: Node3D, _id: String, _size: Vector3) -> Object: return null

## The look's own surface for the things that can be picked up: a name of look/item_view.gd PLAIN. Null takes the plain one there.
func item_surface(_name: String) -> Material: return null

## Makes the heat of such a thing visible: a handle for apply_heat, or null where the look shows none on them. meshes hang under body.
func warm_item(_body: Node3D, _meshes: Array, _size: Vector3) -> Object: return null

## The meshes that show the thing with this id, so that it can stay in colour while the rest goes grey. Default: whatever hangs under its body.
func parts_of(_id: String, body: Node3D) -> Array:
	return body.find_children("*", "MeshInstance3D", true, false)

## Shows a stone's heat. temperature is the model's, band the coarse category "cool" | "warm" | "hot" (the lab's own, the same
## one the read-out uses). Called every physics frame; cheap and idempotent.
func apply_heat(_handle: Object, _body: Node3D, _temperature: int, _band: String) -> void: pass

## A look's own extra answer to a push, on top of the shared effect: grass that bends, water that rings. at is the ground under the
## object, direction the way the force goes (unit length), strength the committed impulse. Default: nothing more.
func push_burst(_host: Node, _at: Vector3, _direction: Vector3 = Vector3.ZERO, _strength: float = 0.0) -> void: pass

## Colours and weights of the shared spell effects (look/fx/fx_tokens.gd); a look changes them on its own copy.
func fx_tokens() -> FxTokens: return FxTokens.new()

## The colour of loose ground at a world position: what a push lifts as dust. Default: the token's one colour.
func ground_tint(_at: Vector3) -> Color: return fx_tokens().dust

## The node that draws committed spell results. Every look shares one (look/fx/spell_fx.gd); override only to replace it whole.
func build_fx() -> SpellFx: return SpellFx.new(fx_tokens(), ground_tint)

## The times of day this look can show, first one the default; empty when it has only one. Purely visual: not saved, no rule reads it.
func times_of_day() -> Array: return []
func time_of_day() -> String: return ""
func set_time_of_day(_time: String) -> void: pass

## Moves to the next time of day and returns its name, "" when the look has only one.
func next_time_of_day() -> String:
	var times := times_of_day()
	if times.is_empty(): return ""
	set_time_of_day(times[(times.find(time_of_day()) + 1) % times.size()])
	return time_of_day()

## The time of day to start with: environment variable MAO_TIME_OF_DAY, else project setting mao/look/time_of_day, else "".
static func wanted_time_of_day() -> String:
	var env := OS.get_environment("MAO_TIME_OF_DAY")
	return env if env != "" else str(ProjectSettings.get_setting("mao/look/time_of_day", ""))

## How the interface is dressed over this look: the tokens (ui/ui_tokens.gd) the shared HUD and workbench are drawn from. A look
## changes colours, radius, line weight or grain on its own copy; it never builds its own HUD.
func ui_tokens() -> UiTokens: return UiTokens.new()
