extends RefCounted
## The open air round the player: wind by height and place, leaves, night insects, birds, the stream, the camp fire, the hut, and the tones
## of the strong places. How much of each belongs to a region is a row of PLACES.
const Ground = preload("res://sound/ground.gd")
const Land = preload("res://look/station/land.gd")
const ManaPlaces = preload("res://scripts/mana_places.gd")
## exposed: how much wind there is at least. leaves, insects, birds: 0 to 1.
const PLACES := {
	"hills": {"exposed": 0.10, "leaves": 0.65, "insects": 1.0, "birds": 1.0},
	"swamp": {"exposed": 0.0, "leaves": 0.35, "insects": 0.9, "birds": 0.35},
	"ridge": {"exposed": 0.55, "leaves": 0.15, "insects": 0.25, "birds": 0.3},
	"glass": {"exposed": 0.35, "leaves": 0.0, "insects": 0.0, "birds": 0.0},
}
## Metres above the station, and above the ground when flying, at which the wind is as strong as it gets.
const HIGH := 110.0
const ALOFT := 45.0
## Speeds between which moving is wind in the ears by itself; the slower one is faster than anybody runs.
const FAST := Vector2(8.0, 26.0)
## Seconds between birds, least and most, by the time of day.
const BIRDS := {"morning": Vector2(3.0, 9.0), "dusk": Vector2(14.0, 34.0)}
const OWLS := Vector2(45.0, 100.0)
const CREAKS := Vector2(9.0, 28.0)
const FAR := Vector2(16.0, 42.0)
const HUT_NEAR := 16.0
## Seconds between two looks at the place: it does not change faster than anybody walks.
const LOOK_AGAIN := 0.5

var _lab
var _voices
var _wait := 0.0
var _place: Dictionary = PLACES.hills
var _exposed := 0.0
var _above := 0.0
var _bird := 2.0
var _owl := 25.0
var _creak := 6.0
var _spots := {}

func _init(lab, voices) -> void:
	_lab = lab
	_voices = voices

## closed: 0 under the open sky .. 1 between walls or in rock (surroundings.gd).
func step(delta: float, closed: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = LOOK_AGAIN
		_look_round()
	var open := 1.0 - 0.75 * closed
	var windy := clampf(maxf(_exposed, inverse_lerp(FAST.x, FAST.y, _lab.player.velocity.length())), 0.0, 1.0) * open
	var night := 1.0 if _dusk() else 0.0
	_voices.hold("air", {
		"wind_low": {"sound": "wind_low", "level": lerpf(0.55, 0.95, windy) * open},
		"wind_high": {"sound": "wind_high", "level": smoothstep(0.12, 1.0, windy)},
		"leaves": {"sound": "leaves", "level": _place.leaves * _near_ground() * open},
		"insects": {"sound": "insects", "level": _place.insects * night * _near_ground() * open * (1.0 - 0.8 * _cold())},
	})
	_voices.hold("spots", _spots_now())
	_birds(delta, open)

func _dusk() -> bool: return _lab.look.time_of_day() != "morning"

func _near_ground() -> float: return 1.0 - smoothstep(6.0, 30.0, _above)

## The frozen place silences what lives around it.
func _cold() -> float:
	if not _lab._at_lab(): return 0.0
	var at: Vector3 = _lab.player.global_position
	return 1.0 - smoothstep(ManaPlaces.FROST_STAIN, ManaPlaces.ROWS.frost.felt * 0.5, Vector2(at.x, at.z).distance_to(ManaPlaces.ROWS.frost.at))

func _look_round() -> void:
	var at: Vector3 = _lab.player.global_position
	var stream := Ground.stream_of(_lab)
	var region := "hills"
	var ground := 0.0
	if stream != null:
		region = stream.RegionAt(at.x, at.z)
		ground = stream.HeightAt(at.x, at.z)
	_place = PLACES.get(region, PLACES.hills)
	_above = maxf(at.y - maxf(ground, 0.0) if _lab._at_lab() else at.y - ground, 0.0)
	_exposed = maxf(_place.exposed, maxf(at.y / HIGH, _above / ALOFT))

## What has a place of its own, all of it at the lab.
func _spots_now() -> Dictionary:
	if not _lab._at_lab() or not "land" in _lab.look: return {}
	if _spots.is_empty(): _find_spots()
	var z := clampf(_lab.player.global_position.z, Land.CENTER.y - Land.SIZE * 0.5, Land.CENTER.y + Land.SIZE * 0.5)
	_spots.stream.at = Vector3(Land.stream_x(z), Land.WATER_Y, z)
	return _spots

func _find_spots() -> void:
	var land: RefCounted = _lab.look.land
	_spots = {"stream": {"sound": "stream", "level": 1.0}, "camp_fire": {"sound": "camp_fire", "level": 1.0, "at": _on(land, Land.FIRE, 0.4)}}
	for id in ManaPlaces.ROWS: _spots["place_" + id] = {"sound": "place_" + id, "level": 1.0, "at": _on(land, ManaPlaces.ROWS[id].at, 1.0)}

static func _on(land: RefCounted, at: Vector2, up: float) -> Vector3:
	return Vector3(at.x, land.height(at.x, at.y) + up, at.y)

func _birds(delta: float, open: float) -> void:
	_bird -= delta
	_owl -= delta
	_creak -= delta
	var here: Vector3 = _lab.player.global_position
	var pause: Vector2 = BIRDS.dusk if _dusk() else BIRDS.morning
	_bird = minf(_bird, pause.y) # the morning may have come in between
	if _bird <= 0.0:
		_bird = _between(pause)
		if _voices.random.randf() < _place.birds * open: _voices.play("tit" if not _dusk() and _voices.random.randf() < 0.45 else "blackbird", here + _somewhere())
	if _owl <= 0.0:
		_owl = _between(OWLS)
		if _dusk() and _voices.random.randf() < _place.birds: _voices.play("owl", here + _somewhere() * 1.6)
	if _creak <= 0.0:
		_creak = _between(CREAKS)
		var hut := Vector3(Land.HUT.x, 1.4, Land.HUT.y)
		if _lab._at_lab() and "land" in _lab.look and here.distance_to(hut) < HUT_NEAR: _voices.play("hut_creak", hut)

func _between(span: Vector2) -> float: return _voices.random.randf_range(span.x, span.y)

func _somewhere() -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, _voices.random.randf() * TAU) * _between(FAR) + Vector3.UP * _voices.random.randf_range(3.0, 9.0)
