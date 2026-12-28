extends RefCounted
## Which cell a touch on the terrain means, whatever surface the active look has put over the cells. On a smooth surface a point
## can lie beside the cell it belongs to, so stepping along the normal is not enough: this takes the nearest cell of the wanted
## kind that is open to the other kind. Pure and deterministic; it reads cells through a callable and changes nothing.
const NONE := Vector3i(-1000, -1000, -1000)
## A surface never leaves its cell further than this (metres, one cell is one metre); beyond it nothing is being touched.
const REACH := 0.6
## How far to step off the surface first, so a point exactly on a cell's face belongs to one side.
const STEP := 0.01
const SIDES := [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.UP, Vector3i.DOWN, Vector3i.BACK, Vector3i.FORWARD]

## at and normal are in cell coordinates. solid(Vector3i) -> bool must also answer for the land around the site.
## empty: look for the empty cell to fill instead of the solid one to dig. Returns NONE when there is no such cell in reach.
static func pick(solid: Callable, at: Vector3, normal: Vector3, empty: bool) -> Vector3i:
	var point := at + normal * (STEP if empty else -STEP)
	var home := Vector3i(point.floor())
	var best := NONE
	var nearest := REACH
	for x in range(home.x - 1, home.x + 2):
		for y in range(home.y - 1, home.y + 2):
			for z in range(home.z - 1, home.z + 2):
				var cell := Vector3i(x, y, z)
				var middle := Vector3(cell) + Vector3.ONE * 0.5
				var away := ((point - middle).abs() - Vector3.ONE * 0.5).max(Vector3.ZERO).length()
				# of two equally near cells the one the surface faces away from (or towards, for filling) is meant
				away += 0.001 * (middle - point).dot(-normal if empty else normal)
				if away < nearest and solid.call(cell) != empty and _open(solid, cell, empty):
					nearest = away
					best = cell
	return best

static func _open(solid: Callable, cell: Vector3i, empty: bool) -> bool:
	for side: Vector3i in SIDES:
		if solid.call(cell + side) == empty: return true
	return false
