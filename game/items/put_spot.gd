extends RefCounted
## Where a thing is put down: in front of the character, on ground that is there, where the player can see it, never inside anything.
const Rules = preload("res://items/item_rules.gd")
## How far ahead is tried first, where his hands reach, and further off where that is not free or not seen; and to which side, in metres (1 is the side the camera looks past).
const AHEAD := [0.65, 0.9, 1.2, 1.35]
const ASIDE := [0.42, 0.75, -0.55, 0.0]
## Several are laid side by side, this far apart, in rows of so many.
const APART := 0.32
const IN_A_ROW := 4
const CHEST := 0.1
const FEET := -0.9
## The ground may be this much higher or lower than the feet, and no steeper than this (the upward part of its normal).
const LEVEL := 0.95
const FLAT := 0.55

## index: which of several. shape: its collision shape; lie: how it lies. Null where there is no room.
static func find(lab, shape: Shape3D, lie: Basis, index: int = 0) -> Variant:
	var player: Node3D = lab.player
	var third: bool = lab.view.amount > 0.0
	var side: float = lab.view.shoulder if third else 1.0
	var hidden: Variant = null
	for ahead: float in AHEAD:
		for aside: float in ASIDE:
			if not third: aside -= ASIDE[0]
			var row := index / IN_A_ROW
			var out := aside + APART * (index % IN_A_ROW) * (1.0 if aside >= 0.0 else -1.0)
			var spot: Variant = _lay(lab, player, player.global_basis * Vector3(out * side, 0, -(ahead + APART * row)), shape, lie)
			if spot == null: continue
			if _seen(lab, spot.origin): return spot
			if hidden == null: hidden = spot
	return hidden

static func _lay(lab, player: Node3D, way: Vector3, shape: Shape3D, lie: Basis) -> Variant:
	var free: Array[RID] = [player.get_rid()]
	var chest := player.global_position + Vector3.UP * CHEST
	if not lab._ray(chest, chest + way * 1.1, free).is_empty(): return null
	var under: Dictionary = lab._ray(chest + way, chest + way + Vector3.DOWN * 2.2, free)
	if under.is_empty() or under.normal.y < FLAT or absf(under.position.y - player.global_position.y - FEET) > LEVEL: return null
	var box := Transform3D(lie) * shape.get_debug_mesh().get_aabb()
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.exclude = free
	# a slope is met by an edge first, so it is lifted until nothing touches it; it falls the rest of the way
	for lift in 9:
		query.transform = Transform3D(lie, Vector3(chest.x + way.x, under.position.y - box.position.y + 0.02 + 0.05 * lift, chest.z + way.z))
		if player.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty(): return query.transform
	return null

## Neither the character nor anything else stands between the camera and the place.
static func _seen(lab, at: Vector3) -> bool:
	var none: Array[RID] = []
	var from: Vector3 = lab.camera.global_position
	if lab.view.amount == 0.0: none = [lab.player.get_rid()]
	var hit: Dictionary = lab._ray(from, at, none)
	return hit.is_empty() or hit.position.distance_to(at) < 0.3
