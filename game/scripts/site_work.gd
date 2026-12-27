extends RefCounted
## Lab-only excavation mechanism, not a D64 starter power.
## One single-threaded transaction: validate, edit, debit, retain/reuse material.
const CUT_COST := 3
const FILL_COST := 2
var material: int = 0

func apply(magic: RefCounted, terrain: RefCounted, cell: Vector3i, fill: bool, contact: bool, blocked: bool = false) -> Dictionary:
	if not contact: return {"status": "out of contact", "chunks": [], "cost": 0}
	if fill and blocked: return {"status": "placement blocked", "chunks": [], "cost": 0}
	if not terrain.contains(cell): return {"status": "outside site", "chunks": [], "cost": 0}
	if cell.y == 0: return {"status": "foundation locked", "chunks": [], "cost": 0}
	if terrain.is_solid(cell) == fill: return {"status": "no change", "chunks": [], "cost": 0}
	if fill and material <= 0: return {"status": "no retained material", "chunks": [], "cost": 0}
	var cost: int = FILL_COST if fill else CUT_COST
	if magic.mana < cost: return {"status": "insufficient mana", "chunks": [], "cost": 0}
	var result: Dictionary = terrain.edit(cell, fill)
	if result.status != "ok":
		result["cost"] = 0
		return result
	# Synchronous model: no yield, event dispatch or parallel writer between edit/debit.
	if not magic.try_spend(cost):
		terrain.edit(cell, not fill)
		return {"status": "debit rejected; edit reverted", "chunks": [], "cost": 0}
	material += -1 if fill else 1
	result["cost"] = cost
	return result

func expected_material(snapshot: Dictionary) -> int:
	# One removed baseline cell yields one block; every added cell consumes one.
	var total := 0
	for solid in snapshot.edits.values():
		total += -1 if solid else 1
	return total
