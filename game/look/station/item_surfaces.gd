extends RefCounted
## The station's own surfaces for small things that are picked up (look/item_view.gd), and how their heat shows.
const Paint = preload("res://look/station/paint.gd")
const Objects = preload("res://look/station/objects.gd")
const ROCK := {
	"stone": {"base": Color(0.43, 0.42, 0.40), "vein": Color(0.56, 0.54, 0.50), "layered": 0.25},
	"slate": {"base": Color(0.235, 0.27, 0.32), "vein": Color(0.36, 0.40, 0.45), "layered": 1.0},
	"clay": {"base": Color(0.50, 0.30, 0.205), "vein": Color(0.60, 0.385, 0.27), "layered": 0.0},
	"earth": {"base": Color(0.255, 0.18, 0.125), "vein": Color(0.36, 0.265, 0.185), "layered": 0.0},
	"spent_crystal": {"base": Color(0.27, 0.285, 0.32), "vein": Color(0.42, 0.44, 0.48), "layered": 0.4},
}
const DRAWN := {
	"wood": {}, "leaf": {"grain": 0.0, "rough": 0.8}, "iron": {"grain": 0.0, "rough": 0.5, "metal": 0.55}, "cloth": {"grain": 0.0, "rough": 0.97},
}

## Null for what the plain surfaces show as well.
static func of(paint: Paint, name: String) -> Material:
	if ROCK.has(name): return paint.shared("stone", ROCK[name], "item " + name)
	if DRAWN.has(name): return paint.shared("wood", DRAWN[name], "item " + name)
	return null

static func warm(paint: Paint, body: Node3D, meshes: Array, size: Vector3) -> Objects.Warm:
	return Objects.warm(paint, meshes, body.get_meta("material", ""), size)
