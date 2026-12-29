extends RefCounted
## Loose things that knock, fall, roll and drop into the stream. A knock is a jump in a body's speed that gravity does not explain.
const Materials = preload("res://look/fx/materials.gd")
const Land = preload("res://look/station/land.gd")
const Ground = preload("res://sound/ground.gd")
const Table = preload("res://sound/sound_table.gd")
## Jumps of speed (metres a second) that are just heard, that are a hard knock, and that are as loud as it gets.
const LEAST := 0.7
const HARD := 2.6
const MOST := 7.0
## Seconds before the same thing is heard to knock again.
const REST := 0.11
## Speeds at which rolling is just heard and full.
const ROLLING := Vector2(0.35, 3.2)
const MOST_ROLLS := 3
## A thing this large, in metres, sounds as recorded; smaller ones higher.
const USUAL_SIZE := 0.5
## After everything has been put somewhere, bodies settle; that is no event.
const SETTLE := 0.8

var _lab
var _voices
var _quiet := SETTLE
var _before := {}   # id -> {speed: Vector3, y, rest}
var _pull: float = ProjectSettings.get_setting("physics/3d/default_gravity")

func _init(lab, voices) -> void:
	_lab = lab
	_voices = voices
	for id in lab.objects:
		var body: PhysicsBody3D = lab.objects[id]
		if not body is RigidBody3D: continue
		body.contact_monitor = true
		body.max_contacts_reported = maxi(body.max_contacts_reported, 2)
		_before[id] = {"speed": Vector3.ZERO, "y": 0.0, "rest": 0.0, "touched": false}

func drop() -> void:
	_quiet = SETTLE

func step(delta: float) -> void:
	_quiet = maxf(_quiet - delta, 0.0)
	var rolls := {}
	if _lab._at_lab():
		for id in _before: _listen(id, _lab.objects[id], delta, rolls)
	_voices.hold("rolls", _loudest(rolls))

func _listen(id: String, body: RigidBody3D, delta: float, rolls: Dictionary) -> void:
	var was: Dictionary = _before[id]
	var speed := body.linear_velocity
	var touches := body.get_contact_count() > 0
	var knock: float = (speed - was.speed - Vector3.DOWN * _pull * delta * float(not touches)).length()
	was.rest = maxf(was.rest - delta, 0.0)
	var material := Materials.name_of(body)
	# a push or a throw also changes the speed at once, but only what meets something knocks
	var meets: bool = touches or was.touched
	if _quiet == 0.0 and meets and knock > LEAST and was.rest == 0.0:
		var hard: bool = knock > HARD
		var share := clampf(inverse_lerp(LEAST, MOST, knock), 0.0, 1.0)
		if _voices.play("hit_%s_%s" % [material, "hard" if hard else "soft"], body.global_position, lerpf(-15.0, 3.0, sqrt(share)), _pitch(body)): was.rest = REST
	if _falls_in(was.y, body.global_position) and _quiet == 0.0: _voices.play("splash", body.global_position, lerpf(-10.0, 2.0, clampf(speed.length() / MOST, 0.0, 1.0)), _pitch(body))
	var level := clampf(inverse_lerp(ROLLING.x, ROLLING.y, Vector2(speed.x, speed.z).length()), 0.0, 1.0)
	if _quiet == 0.0 and touches and level > 0.0 and Table.ROWS.has("roll_" + material):
		rolls["roll:" + id] = {"sound": "roll_" + material, "level": sqrt(level), "at": body.global_position, "pitch": _pitch(body) * lerpf(0.75, 1.25, level)}
	was.speed = speed
	was.y = body.global_position.y
	was.touched = touches

func _falls_in(before: float, at: Vector3) -> bool:
	if not "land" in _lab.look: return false
	return before > Land.WATER_Y and at.y <= Land.WATER_Y and absf(at.x - Land.stream_x(at.z)) < Ground.WET

func _pitch(body: RigidBody3D) -> float:
	var size: AABB = _lab.fx.box_of(body)
	return clampf(pow(USUAL_SIZE / maxf(size.get_longest_axis_size(), 0.05), 0.4), 0.75, 1.5)

static func _loudest(rolls: Dictionary) -> Dictionary:
	var keys := rolls.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return rolls[a].level > rolls[b].level)
	var out := {}
	for key in keys.slice(0, MOST_ROLLS): out[key] = rolls[key]
	return out
