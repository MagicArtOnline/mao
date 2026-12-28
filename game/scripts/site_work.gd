extends RefCounted
## Lab-only excavation mechanism, not a D64 starter power.
## One single-threaded transaction: judge by the terrain rules, check mana, edit, debit, retain/reuse material.
## The terrain rules (bounds, foundation, no-op) live in MAO.Terrain, asked through the port's probe():
## nothing here copies them. A refused edit never reaches the debit.
const CUT_COST := 3
const FILL_COST := 2
var material: int = 0

## Statuses are stable snake_case codes ("outside_site", "out_of_contact", "insufficient_mana"): the port's own names
## for terrain verdicts and this file's for the lab's rules. scripts/workbench_text.gd turns them into player text.
func apply(magic: RefCounted, terrain: RefCounted, cell: Vector3i, fill: bool, contact: bool, blocked: bool = false) -> Dictionary:
	if not contact: return {"status": "out_of_contact", "changed": [], "cost": 0}
	if fill and blocked: return {"status": "placement_blocked", "changed": [], "cost": 0}
	var verdict: String = terrain.probe(cell, fill)
	if verdict != "ok": return {"status": verdict, "changed": [], "cost": 0}
	if fill and material <= 0: return {"status": "no_retained_material", "changed": [], "cost": 0}
	var cost: int = FILL_COST if fill else CUT_COST
	if magic.mana < cost: return {"status": "insufficient_mana", "changed": [], "cost": 0}
	var result: Dictionary = terrain.edit(cell, fill)
	if result.status != "ok":
		result["cost"] = 0
		return result
	# Synchronous model: no yield, event dispatch or parallel writer between edit/debit.
	if not magic.try_spend(cost):
		terrain.edit(cell, not fill)
		return {"status": "debit_rejected", "changed": [], "cost": 0}
	material += -1 if fill else 1
	result["cost"] = cost
	return result
