extends RefCounted
## How far from the head the third-person camera can be. It asks the physics world what is in the way and changes smoothly: coming in
## early for what is beside its path, at once for what is in its path, and going out again slowly.
## The camera only slides along the line of the crosshair, so what is aimed at stays where it is.
const RADIUS := 0.13
## Things this far beside the camera already pull it in a little, so that turning into a wall is a movement and not a jump.
const FEELERS := [Vector2(-0.4, 0), Vector2(0.4, 0), Vector2(-0.2, 0), Vector2(0.2, 0), Vector2(0, 0.3)]
const FEELER_WEIGHT := 0.6
const PULL_IN := 14.0
const LET_OUT := 3.2
## And never faster than this (m/s), however far back it has to go.
const LET_OUT_MOST := 5.0
const WAIT := 0.25
const SIDE_RATE := 10.0
## Where it is narrow the camera comes nearer to the middle, as far as the head still leaves the crosshair free, if that lets it stay
## further back. ENOUGH is the distance (m) that needs no such help; a full shoulder is worth SIDE_WORTH metres of distance.
const SIDES := [1.0, 0.7, 0.45]
const ENOUGH := 0.95
const SIDE_WORTH := 0.35

var distance := 0.0
## The share of the way to the shoulder that is free.
var side := 1.0
var _clear_for := INF
var _shape := SphereShape3D.new()
var _query := PhysicsShapeQueryParameters3D.new()

func _init() -> void:
	_shape.radius = RADIUS
	_query.shape = _shape

## eye: the head. shoulder: from the eye to where the line of the crosshair starts. view: the way the camera looks. wanted: metres.
func advance(space: PhysicsDirectSpaceState3D, exclude: Array[RID], eye: Vector3, shoulder: Vector3, view: Basis, wanted: float, delta: float) -> void:
	_query.exclude = exclude
	var back := view.z
	var free := _best_side(space, eye, shoulder, back * wanted)
	side = minf(free, lerpf(side, free, 1.0 - exp(-SIDE_RATE * delta)))
	var from := eye + shoulder * side
	var hard := _free(space, from, back * wanted) * wanted
	var soft := hard
	for feeler: Vector2 in FEELERS:
		var to := from + back * wanted + view.x * feeler.x + view.y * feeler.y
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, to, 0xFFFFFFFF, exclude))
		if hit.is_empty(): continue
		var there := maxf((hit.position - from).dot(back) - RADIUS, 0.0)
		soft = minf(soft, lerpf(wanted, there, FEELER_WEIGHT))
	if soft < distance - 0.01:
		_clear_for = 0.0
		distance = lerpf(distance, soft, 1.0 - exp(-PULL_IN * delta))
	else:
		_clear_for += delta
		if _clear_for > WAIT: distance = minf(lerpf(distance, soft, 1.0 - exp(-LET_OUT * delta)), distance + LET_OUT_MOST * delta)
	distance = minf(distance, hard)

func _best_side(space: PhysicsDirectSpaceState3D, eye: Vector3, shoulder: Vector3, way: Vector3) -> float:
	var free := _free(space, eye, shoulder)
	var best := 0.0
	var most := -1.0
	for share: float in SIDES:
		var tried := minf(share, free)
		var far := _free(space, eye + shoulder * tried, way) * way.length()
		var worth := minf(far, ENOUGH) + tried * SIDE_WORTH
		if worth > most:
			most = worth
			best = tried
		if far >= ENOUGH: break
	return best

## The part of a way from the eye that the camera's place can go without coming into anything.
func reach(space: PhysicsDirectSpaceState3D, exclude: Array[RID], eye: Vector3, way: Vector3) -> Vector3:
	_query.exclude = exclude
	return way * _free(space, eye, way)

## Forgets the past, as after a jump of the scene or a change of view.
func reset(wanted: float) -> void:
	distance = wanted
	_clear_for = INF

func _free(space: PhysicsDirectSpaceState3D, from: Vector3, way: Vector3) -> float:
	if way.length_squared() < 0.0001: return 1.0
	_query.transform = Transform3D(Basis.IDENTITY, from)
	_query.motion = way
	var share: float = space.cast_motion(_query)[0]
	# a ball that already touches something when it starts may pass through it; a line does not
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way, 0xFFFFFFFF, _query.exclude))
	if hit.is_empty(): return share
	return minf(share, maxf(from.distance_to(hit.position) - RADIUS, 0.0) / way.length())
