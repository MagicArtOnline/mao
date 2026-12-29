extends RefCounted
## Turns what the magic model has already committed into plain events for the look (look/fx/spell_fx.gd). Read-only and one way:
## it is given result rows and readings after the fact, and nothing it returns reaches the model.
##
## An event is {kind, status, beat, target_id, source, target, normal, base, anchor, direction, energy, impulse, cost, band, material, reason}:
##   kind       "heat", "push" or "read"
##   status     "applied" or "refused" for an action, "known" or "unknown" for a reading
##   source     where the caster's mana leaves (the hand); anchor: where the caster stands
##   target     the contact point, with its surface normal; base: the ground under the object
##   direction  the way the force goes (unit length)
##   energy, impulse, cost   the committed amounts, zero for anything that was not applied
##   band       the coarse band the target has after the commit ("cool", "warm", "hot"): only for heat that was applied, where the glow shows it
##              to everybody anyway; "" otherwise
##   material   what the target is made of, as the body says ("stone" when it says nothing)
##   reason     why an action was refused, only as far as the player may know it: "mana", "contact", or "" when the reason is one
##              the safe trace also keeps to itself (core TraceProjection.SafeReason). A reading never says what it read.
const KNOWN_REASONS := {"InsufficientMana": "mana", "OutOfContact": "contact"}
const ACTIONS := ["heat", "push"]

## The rows and readings of one beat, in the order they happened: readings first, then actions.
## view: {beat, target_id, source, anchor, direction, aim} with aim a point ahead for a cast that had no target.
## place: Callable(target_id) -> {target, normal, base, band, material}, empty when the world has no body for that id.
## targets: {node id: target id} of the running spell's reads and actions; empty for a recipe cast, which has one target. A
## reading by any other node is a memory being recalled: nothing in the world was touched, so nothing is shown.
static func from_trace(trace: Dictionary, view: Dictionary, place: Callable, targets: Dictionary = {}) -> Array:
	var events: Array = []
	for read in trace.get("reads", []):
		if not targets.is_empty() and not targets.has(read.node): continue
		var event := _event("read", "unknown" if read.absent else "known", str(read.target), view, place)
		if not event.is_empty(): events.append(event)
	for row in trace.get("rows", []):
		if not row.get("action") is String or not row.action in ACTIONS: continue
		var applied: bool = row.status == "ok"
		var event := _event(row.action, "applied" if applied else "refused", str(targets.get(row.get("node", ""), view.target_id)), view, place)
		if event.is_empty(): continue
		if applied:
			event.energy = float(row.get("energy", 0))
			event.impulse = float(row.get("impulse", 0.0))
			event.cost = int(row.cost)
		else: event.reason = KNOWN_REASONS.get(str(row.get("code", "")), "")
		events.append(event)
	return events

static func _event(kind: String, status: String, target_id: String, view: Dictionary, place: Callable) -> Dictionary:
	var at: Dictionary = place.call(target_id)
	if at.is_empty():
		# Something that happened at a place this world does not have cannot be drawn truthfully. What did not happen can: it never arrives.
		if status in ["applied", "known"]: return {}
		at = {"target": view.aim, "normal": -view.direction, "base": view.aim}
	return {"kind": kind, "status": status, "beat": view.beat, "target_id": target_id, "source": view.source, "anchor": view.anchor, "target": at.target, "normal": at.normal, "base": at.base,
		"direction": view.direction, "energy": 0.0, "impulse": 0.0, "cost": 0, "band": str(at.get("band", "")) if kind == "heat" and status == "applied" else "", "material": str(at.get("material", "stone")), "reason": ""}
