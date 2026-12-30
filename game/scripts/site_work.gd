extends RefCounted
## Lab-only excavation mechanism, not a D64 starter power.
## One single-threaded transaction: judge by the terrain rules, check mana and the bag, edit, debit, move the earth.
## What is dug out is earth among the player's belongings (MAO.Core, DESIGN 3.9): in the bag, or in a heap beside them when it is full.
## The terrain rules (bounds, foundation, no-op) live in MAO.Terrain, asked through the port's probe():
## nothing here copies them. A refused edit never reaches the debit.
const CUT_COST := 3
const FILL_COST := 2
var _host: Node
## Everything ever dug out and not put back, wherever it lies now.
var material: int:
	get: return _host.model.belongings.count_everywhere("earth")

func _init(host: Node) -> void:
	_host = host

## Statuses are stable snake_case codes ("outside_site", "out_of_contact", "insufficient_mana"): the port's own names
## for terrain verdicts and this file's for the lab's rules. scripts/workbench_text.gd turns them into player text.
func apply(magic: RefCounted, terrain: RefCounted, cell: Vector3i, fill: bool, contact: bool, blocked: bool = false) -> Dictionary:
	if not contact: return {"status": "out_of_contact", "changed": [], "cost": 0}
	if fill and blocked: return {"status": "placement_blocked", "changed": [], "cost": 0}
	var verdict: String = terrain.probe(cell, fill)
	if verdict != "ok": return {"status": verdict, "changed": [], "cost": 0}
	var belongings = magic.belongings
	if fill and belongings.count("earth") <= 0: return {"status": "no_retained_material", "changed": [], "cost": 0}
	if not fill and not belongings.can_dig(): return {"status": "too_many_things", "changed": [], "cost": 0}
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
	if fill: belongings.fill()
	else: result["heap"] = belongings.dig()
	result["cost"] = cost
	return result
