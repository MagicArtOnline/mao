extends RefCounted
## Lab-only excavation mechanism, not a D64 starter power.
## One single-threaded transaction: judge by the terrain rules, check mana, edit, debit, retain/reuse material.
## The terrain rules (bounds, foundation, no-op) live in MAO.Terrain, asked through the port's probe():
## nothing here copies them. A refused edit never reaches the debit.
const CUT_COST := 3
const FILL_COST := 2
var material: int = 0

## The lab's player-facing wording of the port's status names ("outside_site" is shown as "outside site").
static func _words(status: String) -> String:
	return status.replace("_", " ")

func apply(magic: RefCounted, terrain: RefCounted, cell: Vector3i, fill: bool, contact: bool, blocked: bool = false) -> Dictionary:
	if not contact: return {"status": "out of contact", "changed": [], "cost": 0}
	if fill and blocked: return {"status": "placement blocked", "changed": [], "cost": 0}
	var verdict: String = terrain.probe(cell, fill)
	if verdict != "ok": return {"status": _words(verdict), "changed": [], "cost": 0}
	if fill and material <= 0: return {"status": "no retained material", "changed": [], "cost": 0}
	var cost: int = FILL_COST if fill else CUT_COST
	if magic.mana < cost: return {"status": "insufficient mana", "changed": [], "cost": 0}
	var result: Dictionary = terrain.edit(cell, fill)
	if result.status != "ok":
		result["status"] = _words(result.status)
		result["cost"] = 0
		return result
	# Synchronous model: no yield, event dispatch or parallel writer between edit/debit.
	if not magic.try_spend(cost):
		terrain.edit(cell, not fill)
		return {"status": "debit rejected; edit reverted", "changed": [], "cost": 0}
	material += -1 if fill else 1
	result["cost"] = cost
	return result
