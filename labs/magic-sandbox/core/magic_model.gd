extends RefCounted
## Experimental pure-data model. No scene, physics, input or renderer references.
## Numbers are lab-only, not game balance. Branches are independent and atomic.
const VERSION := 1
const MAX_MANA := 100
const HEAT_COST := 2
const PUSH_COST := 1
const HEAT_ENERGY := 20
const MAX_TEMP := 200
const PUSH_IMPULSE := 3.0
const TOUCH_RANGE := 2.4 # lab proxy for physical contact; not a ranged spell
const DEFAULT_TARGETS := {
	"amber": {"temperature": 20, "capacity": 2, "movable": true},
	"slate": {"temperature": 20, "capacity": 4, "movable": true},
	"bench": {"temperature": 20, "capacity": 10, "movable": false},
}
var mana: int = MAX_MANA
var targets: Dictionary = DEFAULT_TARGETS.duplicate(true)
var cast_count: int = 0

func cast(actions: Array, target_id: String, contact: bool, reaction_valid: bool = true) -> Array:
	var results: Array = []
	# No unbounded work or ambiguous duplicate branches in this prototype.
	if actions.is_empty() or actions.size() > 2 or (actions.size() == 2 and actions[0] == actions[1]):
		return [{"action": "recipe", "status": "invalid recipe", "cost": 0}]
	cast_count += 1
	for action in actions:
		var row := {"action": action, "status": "ok", "cost": 0}
		if not action in ["heat", "push"]:
			row.status = "unknown action"
		elif not targets.has(target_id):
			row.status = "no target"
		elif not contact:
			row.status = "out of contact"
		else:
			var target: Dictionary = targets[target_id]
			var cost: int = HEAT_COST if action == "heat" else PUSH_COST
			if action == "push" and (not target.movable or not reaction_valid):
				row.status = "no valid movement/reaction"
			elif action == "heat" and target.temperature + HEAT_ENERGY / target.capacity > MAX_TEMP:
				row.status = "thermal limit"
			elif mana < cost:
				row.status = "insufficient mana"
			else:
				mana -= cost
				row.cost = cost
				if action == "heat":
					target.temperature += HEAT_ENERGY / target.capacity
					row["energy"] = HEAT_ENERGY
				else:
					row["impulse"] = PUSH_IMPULSE
		results.append(row)
	return results

# Synchronous lab-only debit for an already validated world operation.
func try_spend(amount: int) -> bool:
	if amount <= 0 or amount > mana:
		return false
	mana -= amount
	return true

func snapshot() -> Dictionary:
	return {"version": VERSION, "mana": mana, "cast_count": cast_count, "targets": targets.duplicate(true)}

func restore(data: Dictionary) -> bool:
	# Reject malformed or incompatible saves without touching the live model.
	if not _valid_int(data.get("version"), VERSION, VERSION) or not _valid_int(data.get("mana"), 0, MAX_MANA) or not _valid_int(data.get("cast_count"), 0, 1000000000):
		return false
	var saved: Variant = data.get("targets")
	if not saved is Dictionary or saved.size() != DEFAULT_TARGETS.size():
		return false
	var next: Dictionary = DEFAULT_TARGETS.duplicate(true)
	for id in DEFAULT_TARGETS:
		var row: Variant = saved.get(id)
		if not row is Dictionary or not _valid_int(row.get("temperature"), 20, MAX_TEMP):
			return false
		# Compare only like types: a mistyped field is a rejection, not a script error.
		if not _valid_int(row.get("capacity"), next[id].capacity, next[id].capacity) or not row.get("movable") is bool or row.get("movable") != next[id].movable:
			return false
		next[id].temperature = int(row.temperature)
	mana = int(data.mana)
	cast_count = int(data.cast_count)
	targets = next
	return true

static func _valid_int(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= low and value <= high and floor(float(value)) == float(value)
