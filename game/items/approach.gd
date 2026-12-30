extends RefCounted
## The step the character takes by himself to a thing that is a little too far for his hand. Whatever the player wants ends it at once: who
## walks on has the thing from where he is, who does something else leaves it.
const Rules = preload("res://items/item_rules.gd")
const Mover = preload("res://scripts/mover.gd")
const FEET := 0.9
var _lab
## Takes a thing: called with its id when he is there.
var _take: Callable
var _id := ""
var _left := 0.0

func _init(lab, take: Callable) -> void:
	_lab = lab
	_take = take

func on() -> bool: return _id != ""
func drop() -> void: _id = ""

## False when he needs no step, or cannot take one.
func start(id: String) -> bool:
	var way := _way_to(id)
	var far := way.length() - Rules.ARM
	if _lab.view.amount == 0.0 or far <= 0.0 or _lab._wish() != Vector3.ZERO or _lab.mover.flying or not _lab.player.is_on_floor(): return false
	if not _free(way.normalized() * far): return false
	_id = id
	_left = far / (Mover.WALK_SPEED * Rules.STEP_PACE) + 0.1
	return true

## What the player's body is to walk: what they want, and while they want nothing the step.
func wish(wanted: Vector3, delta: float) -> Vector3:
	if on() and _busy(): drop()
	if not on(): return wanted
	var way := _way_to(_id)
	_left -= delta
	if wanted != Vector3.ZERO or way.length() <= Rules.ARM or _left <= 0.0:
		var id := _id
		drop()
		if way.is_finite(): _take.call(id)
		return wanted
	return _lab.player.basis.inverse() * way.normalized() * Rules.STEP_PACE

## He was told to do something else meanwhile.
func _busy() -> bool:
	return _lab.mover.flying or _lab.cultivation.seated or _lab.inspect.active() or not _lab.view.third_person()

func _way_to(id: String) -> Vector3:
	var body: PhysicsBody3D = _lab.handling.loose.body(id)
	return (body.global_position - _lab.player.global_position) * Vector3(1, 0, 1) if body != null else Vector3.INF

## Nothing stands in the way, and there is ground all along it.
func _free(way: Vector3) -> bool:
	var player: CharacterBody3D = _lab.player
	if player.test_move(player.global_transform.translated(Vector3.UP * Rules.STEP_OVER), way): return false
	var me: Array[RID] = [player.get_rid()]
	for share in [0.5, 1.0]:
		var over: Vector3 = player.global_position + way * share
		var feet: float = over.y - FEET
		if absf(_lab._ground_height(over, me, feet - 9.0) - feet) > Rules.STEP_OVER: return false
	return true
