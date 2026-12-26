extends RefCounted
## Fail visibly if the .NET adapter cannot load. Never silently fall back.
var bridge = preload("res://MagicBridge.cs").new()
var mana: int:
	get: return bridge.GetMana()
var cast_count: int:
	get: return bridge.GetCastCount()
var targets: Dictionary:
	get: return bridge.GetTargets()
func backend_name() -> String:
	return bridge.BackendName()
func cast(actions: Array, target_id: String, contact: bool, reaction_valid: bool = true) -> Array:
	return bridge.Cast(actions, target_id, contact, reaction_valid)
func try_spend(amount: int) -> bool:
	return bridge.TrySpend(amount)
func snapshot() -> Dictionary:
	return bridge.Snapshot()
func restore(data: Dictionary) -> bool:
	return bridge.Restore(data)
