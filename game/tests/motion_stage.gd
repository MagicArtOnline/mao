extends Node3D
## A bare floor with one character on it, moved by the game's own mover and avatar from a written list of moves. The motion suite measures
## on it and tools/screenshot/motion.gd takes its pictures there, so both see the same thing.
const Avatar = preload("res://body/avatar.gd")
const Mover = preload("res://scripts/mover.gd")
const DELTA := 1.0 / 60.0
## The stairs: as high as in a house.
const STEP := 0.18
const STEPS := 9
const AHEAD := Vector3(0, 0, -1)
const STAIR_FRONT := 0.625
const STAIR_DEEP := 0.45

## Every move as [seconds, what is held or happens]. Keys: wish (x right, y jump, z back), run, slow, turn (degrees, at once), pitch (degrees),
## act, sit, fly, breath, read, push (velocity from outside), refused, hold, at (a place). Nothing given means nothing held.
const MOVES := {
	"idle": [[4.0, {}]],
	"idle_long": [[34.0, {}]],
	"walk": [[0.5, {}], [2.2, {"wish": AHEAD, "slow": true}], [0.8, {}]],
	"run": [[0.5, {}], [2.0, {"wish": AHEAD}], [0.9, {}]],
	"sprint": [[0.5, {}], [2.0, {"wish": AHEAD, "run": true}], [1.0, {}]],
	"turn": [[0.4, {}], [1.0, {"wish": AHEAD}], [1.2, {"wish": -AHEAD}], [0.6, {}]],
	"turn_sprint": [[0.4, {}], [1.0, {"wish": AHEAD, "run": true}], [1.2, {"wish": -AHEAD, "run": true}], [0.6, {}]],
	"weave": [[0.4, {}], [0.6, {"wish": AHEAD}], [0.6, {"wish": Vector3(1, 0, 0)}], [0.6, {"wish": -AHEAD}], [0.6, {"wish": Vector3(-1, 0, 0)}], [0.4, {}]],
	"jump": [[0.4, {}], [DELTA, {"wish": Vector3.UP}], [1.6, {}]],
	"jump_run": [[0.4, {}], [0.8, {"wish": AHEAD}], [DELTA, {"wish": AHEAD + Vector3.UP}], [1.5, {"wish": AHEAD}], [0.6, {}]],
	"fall": [[2.9, {"at": Vector3(0, 6.5, 0)}]],
	"slope": [[0.4, {"at": Vector3(8, 0.95, 4)}], [3.0, {"wish": AHEAD}], [0.6, {}]],
	"slope_down": [[0.5, {"at": Vector3(8, 5.16, -9)}], [0.1, {"turn": 180}], [2.8, {"wish": AHEAD}], [0.6, {}]],
	"steps": [[0.4, {"at": Vector3(-8, 0.95, 3)}], [2.4, {"wish": AHEAD}], [0.6, {}]],
	"steps_run": [[0.4, {"at": Vector3(-8, 0.95, 5)}], [1.6, {"wish": AHEAD, "run": true}], [0.6, {}]],
	"steps_down": [[0.4, {"at": Vector3(-8, 2.57, -4.4)}], [0.3, {"turn": 180}], [1.9, {"wish": AHEAD}], [0.6, {}]],
	"fly": [[0.4, {}], [1.2, {"fly": true}], [1.6, {"fly": true, "wish": AHEAD, "run": true}], [1.2, {"fly": true}], [1.2, {}]],
	"sit": [[0.5, {}], [2.4, {"sit": true}], [1.8, {}]],
	"breathe": [[0.1, {}], [9.0, {"sit": true}]],
	"heat": [[0.4, {}], [1.6, {"act": "heat"}]],
	"push": [[0.4, {}], [1.6, {"act": "push"}]],
	"both": [[0.4, {}], [1.8, {"act": "both"}]],
	"refused": [[0.4, {}], [1.4, {"act": "refused"}]],
	"heat_run": [[0.4, {}], [0.8, {"wish": AHEAD}], [1.4, {"wish": AHEAD, "act": "heat"}], [0.5, {}]],
	"dig": [[0.4, {}], [1.5, {"act": "cut", "pitch": -40}]],
	"fill": [[0.4, {}], [1.5, {"act": "fill", "pitch": -40}]],
	"pick_up": [[0.4, {}], [1.6, {"act": "pick_up", "pitch": -30}]],
	"put_down": [[0.4, {}], [1.5, {"act": "put_down", "pitch": -30}]],
	"hold": [[0.4, {}], [0.8, {"hold": "lantern"}], [1.4, {"hold": "lantern", "wish": AHEAD}], [0.6, {"hold": "lantern"}]],
	"read": [[0.4, {}], [1.6, {"read": true, "pitch": -20}], [0.8, {}]],
	"pushed": [[0.4, {}], [1.4, {"push": Vector3(0, 0, 6)}]],
	"look": [[0.4, {}], [0.7, {"turn": 50}], [0.7, {"turn": -100}], [0.7, {"turn": 130}], [0.8, {"pitch": 30}], [0.8, {"pitch": -40}]],
}

var player := CharacterBody3D.new()
var avatar
var mover := Mover.new()
var pitch := 0.0
var push := Vector3.ZERO
var time := 0.0

func _ready() -> void:
	_box(Vector3(200, 1, 200), Transform3D(Basis.IDENTITY, Vector3(0, -0.5, 0)))
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(22))
	_box(Vector3(4, 1, 24), Transform3D(tilt, Vector3(8, 4.03 - 0.0, -10.0)))
	for i in STEPS: _box(Vector3(4, STEP * (i + 1), STAIR_DEEP), Transform3D(Basis.IDENTITY, Vector3(-8, STEP * (i + 1) / 2.0, STAIR_FRONT - STAIR_DEEP * (i + 0.5))))
	_box(Vector3(4, STEP * STEPS, 6), Transform3D(Basis.IDENTITY, Vector3(-8, STEP * STEPS / 2.0, STAIR_FRONT - STAIR_DEEP * STEPS - 3.0)))
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.8
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	player.add_child(shape)
	add_child(player)
	player.position = Vector3(0, 0.95, 0)
	avatar = Avatar.new(player)
	player.add_child(avatar)

func _box(size: Vector3, at: Transform3D) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var drawn := MeshInstance3D.new()
	drawn.mesh = BoxMesh.new()
	drawn.mesh.size = size
	body.add_child(drawn)
	body.transform = at
	add_child(body)

## The height of the stairs under a point beside the middle of the floor.
static func stair_height(at: Vector3) -> float: return STEP * clampf(ceilf((STAIR_FRONT - at.z) / STAIR_DEEP), 0.0, STEPS)

static func seconds(move: String) -> float:
	var sum := 0.0
	for part in MOVES[move]: sum += part[0]
	return sum

## Stands the character at the start, at rest, before a move.
func home() -> void:
	mover = Mover.new()
	player.transform = Transform3D(Basis.IDENTITY, Vector3(0, 0.95, 0))
	player.velocity = Vector3.ZERO
	player.motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	pitch = 0.0
	push = Vector3.ZERO
	time = 0.0
	avatar.start_afresh()

## Plays a move; seen(frame) is called after every step.
func play(move: String, seen: Callable) -> void:
	home()
	var frame := 0
	for part in MOVES[move]:
		var held: Dictionary = part[1]
		if held.has("at"): player.position = held.at
		if held.has("turn"): player.rotation.y += deg_to_rad(held.turn)
		if held.has("pitch"): pitch = deg_to_rad(held.pitch)
		if held.has("act"): avatar.act(held.act)
		if held.has("push"):
			push = held.push
			avatar.shove(push)
		if held.has("at"): avatar.start_afresh()
		avatar.give(held.get("hold", ""))
		avatar.sit(held.get("sit", false))
		avatar.look_closely = held.get("read", false)
		if mover.flying != held.get("fly", false): mover.set_flying(player, held.get("fly", false))
		for i in maxi(1, roundi(part[0] / DELTA)):
			await get_tree().physics_frame
			step(held.get("wish", Vector3.ZERO) * (0.42 if held.get("slow", false) else 1.0), held.get("run", false))
			seen.call(frame)
			frame += 1

func step(wish: Vector3, run: bool) -> void:
	time += DELTA
	mover.step(player, player.basis * Basis(Vector3.RIGHT, pitch), wish, run, push, DELTA)
	push = push.move_toward(Vector3.ZERO, 8.0 * DELTA)
	avatar.advance(mover.flying, player.basis * Basis(Vector3.RIGHT, pitch) * Vector3.FORWARD, false, DELTA)
