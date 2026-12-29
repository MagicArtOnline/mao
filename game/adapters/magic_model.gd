extends RefCounted
## The lab's magic model: a thin GDScript wrapper over the C# MAO.Core bridge.
## Lives at res://adapters/magic_model.gd. Fails visibly if the .NET
## adapter cannot load; there is no GDScript fallback model.
## The shared lab scripts read these two numbers from the model script. MAX_MANA is
## checked against MAO.Core in tests/test_world.gd; TOUCH_RANGE is a lab-only proxy.
const MAX_MANA := 100
const TOUCH_RANGE := 2.4
## What the body does while mana reaches it, in the core's order (MAO.Core Posture).
enum { MOVING, RESTING, FOCUSED }
const Belongings = preload("res://adapters/belongings.gd")
var bridge = preload("res://adapters/MagicBridge.cs").new()
## The bag, the tools and what lies about (DESIGN 3.9). Not part of snapshot(): it has its own.
var belongings := Belongings.new(bridge)
var mana: int:
	get: return bridge.GetMana()
var cast_count: int:
	get: return bridge.GetCastCount()
## Every body of the core's catalogue (DESIGN 3.7): {id: {temperature, capacity, movable}}.
var targets: Dictionary:
	get: return bridge.GetTargets()
## Thermal zones a heat has changed (D145, DESIGN 3.6): {id: {temperature, capacity, movable}}, empty until one is heated.
var zones: Dictionary:
	get: return bridge.GetZones()
## One body or thermal zone in the same row shape, untouched zones too; empty for an unknown id. Cheaper than reading all targets.
func target(id: String) -> Dictionary:
	return bridge.GetTarget(id)
func backend_name() -> String:
	return bridge.BackendName()
## What one "heat" or "push" takes from the store.
func cost_of(action: String) -> int:
	return bridge.CostOf(action)
## The untrained store.
func max_mana() -> int:
	return bridge.MaxMana()
## The most mana this store holds now, training included (DESIGN 3.8).
func capacity() -> int:
	return bridge.Capacity()
## One tick of the world's mana reaching the body: {grains, mana, grew}. place: a row of scripts/mana_places.gd, reach: 0 to 100.
func absorb(place: String, reach: int, posture: int, steady_breath: bool = false) -> Dictionary:
	return bridge.Absorb(place, reach, posture, steady_breath)
## Display only: mana per tick a place would bring; how much of the next mana is in; how deep the concentration is.
func flow(place: String, reach: int, posture: int) -> float:
	return bridge.Flow(place, reach, posture)
func remainder() -> float:
	return bridge.RemainderShare()
func calm() -> float:
	return bridge.CalmShare()
## The character did something it can learn from (DESIGN 3.10): {experience, first, levels, store}.
func learn(kind: String, subject: String, when: int, where: String) -> Dictionary:
	return bridge.Learn(kind, subject, when, where)
## {level, experience, into, needed, first_store, by_level, by_training}.
func growth() -> Dictionary:
	return bridge.Growth()
## [{kind, subject, count, when, where, experience}], in the order of the first times.
func deeds() -> Array:
	return bridge.Deeds()
func cast(actions: Array, target_id: String, contact: bool, reaction_valid: bool = true) -> Array:
	return bridge.Cast(actions, target_id, contact, reaction_valid)
func try_spend(amount: int) -> bool:
	return bridge.TrySpend(amount)
func snapshot() -> Dictionary:
	return bridge.Snapshot()
func restore(data: Dictionary) -> bool:
	return bridge.Restore(data)
## Magic Graph v1 (additive; cast() above is the legacy compatibility path).
func cast_graph(graph: Dictionary, target_id: String, contact: bool, reaction_valid: bool = true) -> Dictionary:
	return bridge.CastGraph(graph, target_id, contact, reaction_valid)
func advance(beat: int, contact: bool, reaction_valid: bool = true) -> Dictionary:
	return bridge.Advance(beat, contact, reaction_valid)
func beat() -> int:
	return bridge.GetBeat()
func active_instances() -> int:
	return bridge.ActiveInstances()
## Instances that are not done (active or dormant): [{id, status, target, reason, pending}], read-only.
func instances() -> Array:
	return bridge.Instances()
## Display only: what running spells wait for, [{instance, target, beats_left, repeats_left}] (repeats_left -1: happens once).
func waits() -> Array:
	return bridge.Waits()
## Display only: {node: target} for the reads and actions of a running or just finished instance.
func node_targets(instance: int) -> Dictionary:
	return bridge.NodeTargets(instance)
