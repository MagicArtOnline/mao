extends Node3D
## What the player does with things: take one that lies about, put it down, throw it, use it, change the tool in the hand. The core decides
## each of them (MAO.Core Belongings); this asks it, moves the bodies along and shows what happened. The lab calls it; nothing here is a rule.
const Text = preload("res://scripts/workbench_text.gd")
const Controls = preload("res://scripts/controls.gd")
const EventLog = preload("res://scripts/event_log.gd")
const Belongings = preload("res://adapters/belongings.gd")
const Model = preload("res://adapters/magic_model.gd")
const LooseThings = preload("res://items/loose_things.gd")
const HeldTool = preload("res://items/held_tool.gd")
const Soon = preload("res://items/soon.gd")
const Carrying = preload("res://items/carrying.gd")
const Approach = preload("res://items/approach.gd")
const Shapes = preload("res://look/item_shapes.gd")
const Rules = preload("res://items/item_rules.gd")
const PutSpot = preload("res://items/put_spot.gd")
## What can be in the hand, in the order of the wheel; "" is the empty hand.
const TOOLS := ["", "spade", "lantern"]

var loose: LooseThings
var held: HeldTool
var soon := Soon.new()
var carrying: Carrying
var approach: Approach
var _lab
## What was in the hand before, for a tap of the wheel's key.
var _before := "spade"

func _init(lab) -> void:
	_lab = lab
	name = "handling"
	loose = LooseThings.new(lab)
	add_child(loose)
	add_child(soon)
	carrying = Carrying.new(lab)
	add_child(carrying)
	approach = Approach.new(lab, _gather)
	held = HeldTool.new(lab)
	lab.avatar.add_child(held)

func bag() -> Belongings: return _lab.model.belongings

static func title(kind: String) -> String: return Text.t(Belongings.kind(kind).name_key) if not Belongings.kind(kind).is_empty() else Text.t("item_unknown")

# ------------------------------------------------------------------ taking

## The loose or rooted thing that would be taken now: the one aimed at, else the nearest one in front of the character. "" for none.
func within_reach() -> String:
	if not _lab._at_lab(): return ""
	if loose.body(_lab.last_target) != null: return _lab.last_target if _lab.last_contact else ""
	var feet: Vector3 = _lab.player.global_position + Vector3.DOWN * 0.9
	var ahead: Vector3 = -_lab.player.global_basis.z
	var best := ""
	var least := Rules.NEAR
	for id: String in loose.ids():
		var way: Vector3 = loose.body(id).global_position - feet
		if absf(way.y) > 1.6: continue
		way.y *= 0.5
		var far := way.length()
		if far >= least or (far > 0.5 and Vector2(way.x, way.z).normalized().dot(Vector2(ahead.x, ahead.z)) < Rules.NEAR_COSINE): continue
		if not _open_way(id): continue
		best = id
		least = far
	return best

func _open_way(id: String) -> bool:
	var one := loose.body(id)
	var hit: Dictionary = _lab._ray(_lab.view.eye(), one.global_position + Vector3.UP * 0.05, [_lab.player.get_rid()])
	return hit.is_empty() or hit.collider == one or hit.position.distance_to(one.global_position) < 0.3

## Takes what is within reach. What lies too far for the hand he steps up to first, where he can.
func gather() -> void:
	if approach.on(): return
	var id := within_reach()
	if id == "":
		var far: bool = loose.body(_lab.last_target) != null
		return _refuse("gather", "out_of_contact" if far else "nothing_to_take")
	_lab.cultivation.stand()
	var may := bag().may_pick_up(id)
	if may != "ok": return _refuse("gather", may)
	if not approach.start(id): _gather(id)

func _gather(id: String) -> void:
	var from := loose.body(id).global_transform
	var kind: String = bag().thing(id).kind
	var rooted: bool = bag().thing(id).rooted
	var taken := bag().pick_up(id)
	if taken.status != "ok": return _refuse("gather", taken.status)
	if _lab.inspect.id == id: _lab.inspect.drop()
	loose.refresh(id)
	if rooted: from.origin += from.basis.y * Shapes.size(kind, true).y * 0.2
	_lab.avatar.act("pick_up", from.origin)
	carrying.take(kind, Shapes.variant(kind, id), from, taken.count, rooted)
	_changed()
	EventLog.shared().record("item", {"outcome": "ok", "tool": "gather"})

# ------------------------------------------------------------------ putting down, throwing, using

## Puts count things of a place of the bag on the ground in front of the character. True when it was done.
func put_down(place: int, count: int) -> bool:
	if not _lab._at_lab(): return _refuse("put", "put_down_far")
	var rows := bag().rows()
	if place < 0 or place >= rows.size(): return _refuse("put", "item_not_there")
	stop_and_show()
	var kind: String = rows[place].kind
	var shape := loose.shape_of(kind, count if kind == "earth" else 1)
	var first: Variant = PutSpot.find(_lab, shape, _lying(kind, 0))
	if first == null: return _refuse("put", "put_no_room")
	var result := bag().put_down(place, count)
	if result.status != "ok": return _refuse("put", result.status)
	var spots: Array[Transform3D] = []
	for i in result.ids.size():
		var spot: Variant = first if i == 0 else PutSpot.find(_lab, shape, _lying(kind, i), i)
		# where there is room for one only, they are piled up
		spots.append(spot if spot != null else first.translated(Vector3.UP * (Shapes.size(kind).y + 0.03) * i))
	var held_it := held.kind == kind and in_hand() == ""
	_lab.avatar.act("put_down", first.origin)
	for i in spots.size(): carrying.lay(kind, Shapes.variant(kind, result.ids[i]), spots[i], bag().thing(result.ids[i]).count, held_it)
	if not held_it: _lab.sound.items.out_of_bag(carrying.bag_at())
	soon.after(Rules.LAY_SECONDS if _lab.view.amount > 0.0 else Rules.LAY_FIRST, _lay.bind(result.ids, spots))
	_check_hand()
	_changed()
	return true

func _lay(ids: Array, spots: Array[Transform3D]) -> void:
	carrying.laid()
	for i in ids.size(): loose.appear(ids[i], spots[i])
	_lab.sound.items.set_down(loose.body(ids[0]))

## The turn a thing is laid down with: a spade lies on the ground and does not stand.
func _lying(kind: String, index: int) -> Basis:
	var turn: float = _lab.player.rotation.y + 0.5 + index * 1.3
	return Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, Rules.LAID.get(kind, 0.0))

## A quick slot's key: throws the thing, or draws the mana out of a splinter.
func use_quick(slot: int) -> bool:
	var kind := bag().quick()[slot]
	if kind == "": return _refuse("quick", "quick_empty")
	var place := bag().place_of(kind)
	if place < 0: return _refuse("quick", "quick_none_left", title(kind))
	return draw_mana() if Belongings.can(kind, "draw") else _throw(kind, place)

func _throw(kind: String, place: int) -> bool:
	if not _lab._at_lab(): return _refuse("throw", "put_down_far")
	approach.drop()
	var result := bag().put_down(place, 1)
	if result.status != "ok": return _refuse("throw", result.status)
	_lab.cultivation.stand()
	var direction: Vector3 = _lab.view.direction()
	var from: Vector3 = _lab._hand("push", direction) + direction * 0.15
	# out of the hand only as far as the way is free
	var eye: Vector3 = _lab.view.eye()
	var wall: Dictionary = _lab._ray(eye, from + direction * 0.2, [_lab.player.get_rid()])
	if not wall.is_empty(): from = wall.position + (eye - wall.position).normalized() * 0.25
	var meant: Vector3 = _lab.view.aimed.get("point", from + direction * 12.0)
	var way := (meant - from).normalized() if meant.distance_to(from) > 1.0 else direction
	var kilos: float = Belongings.kind(kind).grams / 1000.0
	# a little up, so that it lands where the crosshair is and not short of it
	var speed := minf(Rules.THROW, Rules.THROW_IMPULSE / maxf(kilos, 0.05))
	var seconds := minf(meant.distance_to(from) / speed, 0.9)
	loose.appear(result.ids[0], Transform3D(_lab.player.global_basis, from), way * speed + Vector3.UP * 4.9 * seconds, _lab.player.global_basis * Vector3(-7.0, 1.5, 0.0))
	_changed()
	return true

## Takes the mana out of one splinter.
func draw_mana() -> bool:
	var before: int = _lab.model.mana
	var status := bag().draw_splinter()
	if status != "ok": return _refuse("draw", status)
	_lab.avatar.act("heat")
	_lab.hud.toast(Text.t("splinter_drawn", [_lab.model.mana - before]), "ok")
	_changed()
	return true

# ------------------------------------------------------------------ the tool in the hand

func in_hand() -> String: return bag().hand()

## Takes a tool into the hand, or "" to put it away. False when it is not in the bag.
func take(kind: String) -> bool:
	var was := in_hand()
	if kind == was: return true
	approach.drop()
	if not bag().hold(kind): return _refuse("tool", "tool_not_in_bag", title(kind))
	_before = was
	held.show_tool(kind)
	_changed()
	return true

func swap() -> void:
	if not take(_before) and in_hand() != "": take("")

func _check_hand() -> void:
	held.show_tool(in_hand())

# ------------------------------------------------------------------

## Before anything reads or replaces the state of the world: no step is under way, and what was done is there to be seen.
func stop_and_show() -> void:
	approach.drop()
	soon.now()

## A load or a reset: the bodies and the hand are drawn anew from the core.
func start_afresh(places: Dictionary = {}) -> void:
	carrying.drop()
	held.earth.stop()
	loose.rebuild(places)
	_check_hand()

func _changed() -> void:
	_lab.unsaved = true
	_lab._update_hud()

func _refuse(action: String, code: String, detail: String = "") -> bool:
	_lab._report(Text.reason(code) if detail == "" else Text.t(code, [detail]), "refused")
	EventLog.shared().record("item", {"outcome": "refused", "code": code, "tool": action})
	return false

## The key that takes something, for the strip under the crosshair.
func prompt() -> Array:
	var id := within_reach()
	loose.mean(id)
	if id == "": return []
	var status := bag().may_pick_up(id)
	var what := title(bag().thing(id).kind)
	if status != "ok": return [{"text": Text.reason(status)}]
	return [{"key": Controls.label(Controls.GATHER), "text": Text.t("prompt_cut" if bag().thing(id).kind == "herb" and bag().thing(id).rooted else "prompt_take", [what.to_lower()])}]
