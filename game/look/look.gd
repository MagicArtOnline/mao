extends RefCounted
## The Look contract: everything the player SEES, behind one small interface. The game logic, the magic bridge, the Terrain
## port and the world scripts never name a concrete look; they ask the active one (look/look_registry.gd). A look only
## consumes state (a solidity callable, a temperature, a mana count) and returns or adds visuals. It never changes any state
## and never decides anything. Add a look by extending this script and listing it in look_registry.gd (see docs/LOOKS.md).
##
## Methods return nothing or empty by default so a minimal look still runs; test_looks.gd checks that every registered look
## returns non-empty visuals for each of them.

const UiTokens = preload("res://ui/ui_tokens.gd")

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

## Turns one chunk of the editable site into a mesh. solid(Vector3i) -> bool answers from the Terrain port; the chunk covers
## columns x0..x1-1, z0..z1-1 and layers 0..size_y-1. Returns {"mesh": ArrayMesh or null, "faces": int}. The same mesh is used
## for collision, so it must follow the exposed cell faces (a look may soften shading and colour, not the cells).
## Optional keys: "drawn", a mesh shown in place of "mesh" (never used for collision); "dressing", a Node3D of loose things on the
## chunk (grass, clods) that must not hold a collider. original(Vector3i) -> bool, when valid, says whether the cell was solid
## before anybody edited the site, so a look can tell a fresh cut or loose fill from old ground.
func site_chunk(_solid: Callable, _x0: int, _x1: int, _z0: int, _z1: int, _size_y: int, _original: Callable = Callable()) -> Dictionary: return {"mesh": null, "faces": 0}

## Builds a prop ("amber", "slate", "bench") under body (a physics body whose shape is the lab's own). Returns a handle that
## apply_heat receives. size is the collision box.
func build_prop(_body: Node3D, _id: String, _size: Vector3) -> Object: return null

## Shows a stone's heat. temperature is the model's, band the coarse category "cool" | "warm" | "hot" (the lab's own, the same
## one the read-out uses). Called every physics frame; cheap and idempotent.
func apply_heat(_handle: Object, _body: Node3D, _temperature: int, _band: String) -> void: pass

## A short burst where a push happened (at is a world position).
func push_burst(_host: Node, _at: Vector3) -> void: pass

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
