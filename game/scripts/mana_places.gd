extends RefCounted
## Where the strong places of the lab are, by the core's place id (MAO.Core ManaPlaces has their rates). Everywhere else is "open".
## They are lab scenery at the lab's own coordinates; look/strong_places.gd draws them. Every number is a lab value.
const OPEN := "open"
## Radius of the white circle round the shard, in metres.
const FROST_STAIN := 5.2
## at: middle as seen from above (x, z). full: metres within which the whole place is felt. reach: where it is no longer felt in the
## body. felt: how far off its pull still bends the mana that goes by, so that it can be found.
const ROWS := {
	"frost": {"at": Vector2(-4.0, -30.0), "full": 2.6, "reach": 7.0, "felt": 46.0},
	"roots": {"at": Vector2(-8.0, 12.0), "full": 2.8, "reach": 6.5, "felt": 26.0},
}

## The place that reaches the body here: {id, reach 0..100}. reach 0 is open ground.
static func here(from: Vector2) -> Dictionary:
	var best := {"id": OPEN, "reach": 0}
	for id in ROWS:
		var share := 1.0 - smoothstep(ROWS[id].full, ROWS[id].reach, from.distance_to(ROWS[id].at))
		if roundi(share * 100.0) > best.reach: best = {"id": id, "reach": roundi(share * 100.0)}
	return best

## The place whose pull is strongest from further off: {id, at, share 0..1}; share 0 where none is felt.
static func pull(from: Vector2) -> Dictionary:
	var best := {"id": OPEN, "at": from, "share": 0.0}
	for id in ROWS:
		var share: float = clampf(1.0 - from.distance_to(ROWS[id].at) / ROWS[id].felt, 0.0, 1.0)
		if share > best.share: best = {"id": id, "at": ROWS[id].at, "share": share}
	return best
