extends RefCounted
## What the player carries and what lies about (MAO.Core Belongings, DESIGN 3.9) behind plain GDScript names. Each model has its own; the
## bridge keeps the two together. Statuses are stable codes that scripts/workbench_text.gd turns into words; "ok" is success.
const ORDERS := ["kind", "weight", "count"]
## {id: row} of every kind, in the core's order: id, name_key, material, category, grams, stack, uses (throw, draw, dig, light), heaps.
static var _table := {}
var _bridge: RefCounted

func _init(bridge: RefCounted) -> void:
	_bridge = bridge
	if _table.is_empty():
		for row: Dictionary in bridge.ItemTable(): _table[row.id] = row

static func kinds() -> Array: return _table.keys()
static func kind(id: String) -> Dictionary: return _table.get(id, {})
static func can(id: String, use: String) -> bool: return use in kind(id).get("uses", [])

# ---- the bag: [{kind, count, grams, temperature}]; kind "" is something this version does not know
func rows() -> Array: return _bridge.BagRows()
func grams() -> int: return _bridge.BagGrams()
func limit() -> int: return _bridge.BagLimit()
func place_limit() -> int: return _bridge.BagPlaceLimit()
func count(id: String) -> int: return _bridge.BagCount(id)
func place_of(id: String) -> int: return _bridge.BagPlaceOf(id)
func split(place: int, amount: int) -> bool: return _bridge.BagSplit(place, amount)
func move(from: int, to: int) -> bool: return _bridge.BagMove(from, to)
func sort(order: String) -> void: _bridge.BagSort(order)

# ---- the world: {id: {kind, count, rooted}}
func things() -> Dictionary: return _bridge.Things()
func thing(id: String) -> Dictionary: return _bridge.Thing(id)
func count_everywhere(id: String) -> int: return _bridge.CountEverywhere(id)
func may_pick_up(id: String) -> String: return _bridge.MayPickUp(id)
## {status, kind, count}
func pick_up(id: String) -> Dictionary: return _bridge.PickUp(id)
## {status, ids}
func put_down(place: int, amount: int) -> Dictionary: return _bridge.PutDown(place, amount)

# ---- earth
func can_dig() -> bool: return _bridge.CanDig()
## "" when it went into the bag, else the id of the heap that did not fit.
func dig() -> String: return _bridge.Dig()
func fill() -> bool: return _bridge.Fill()
func bring_earth(amount: int) -> void: _bridge.BringEarth(amount)

# ---- hand, quick places, use, knowledge
func hand() -> String: return _bridge.Hand()
func hold(id: String) -> bool: return _bridge.Hold(id)
func quick() -> PackedStringArray: return _bridge.Quick()
func set_quick(place: int, id: String) -> bool: return _bridge.SetQuick(place, id)
func draw_splinter() -> String: return _bridge.DrawSplinter()
func splinter_mana() -> int: return _bridge.SplinterMana()
func learn(id: String) -> bool: return _bridge.Learn(id)
func knows(id: String) -> bool: return _bridge.Knows(id)

# ---- saving
func unexplained() -> Dictionary: return _bridge.Unexplained()
func snapshot() -> Dictionary: return _bridge.BelongingsSnapshot()
func restore(data: Dictionary) -> bool: return _bridge.RestoreBelongings(data)
