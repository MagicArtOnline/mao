extends RefCounted
## Forgives a small miss: when nothing a spell can act on is under the crosshair, the one that lies a hair beside it is meant. A pebble
## three metres away is only a few pixels wide. The rays see what the eye sees, so nothing is ever found through a wall.
const Rules = preload("res://scripts/focus_rules.gd")

## The physics hit on the nearest thing with the meta "target_id" within the tolerance of the view direction, or {}. preferred is the thing
## that was meant a moment ago: it wins, so that two things side by side do not take turns.
static func find(camera: Camera3D, length: float, exclude: Array[RID], preferred: String = "") -> Dictionary:
	var best := {}
	var from := camera.global_position
	for ring: float in [0.5, 1.0]:
		for i in Rules.TOLERANCE_RAYS:
			var side := camera.global_basis.x.rotated(camera.global_basis.z.normalized(), TAU * i / Rules.TOLERANCE_RAYS)
			var way := (-camera.global_basis.z).rotated(side.normalized(), deg_to_rad(Rules.TOLERANCE) * ring)
			var hit := camera.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way * length, 0xFFFFFFFF, exclude))
			if hit.is_empty() or not hit.collider.has_meta("target_id"): continue
			if hit.collider.get_meta("target_id") == preferred: return hit
			if best.is_empty(): best = hit
		if not best.is_empty() and preferred == "": return best
	return best
