extends Node3D
## The player's character in the world: a body (body.gd) and its movement (motion/Motion.cs). It follows the player's collision shape and
## never moves it; nothing here is a rule of the game or part of a save.
##
## For other parts: sit(), seated(), breath, hand(), chest(), look_closely, act(), give(), shove(), and the signal footstep.
const Body = preload("res://body/traveller/traveller_body.gd")
const Motion = preload("res://body/motion/Motion.cs")
const Reactions = preload("res://body/reactions.gd")
## The player's collision shape ends this far under its middle (scripts/lab.gd).
const FEET := 0.9
## What act() can be asked for, by the names the spells and tools have; the numbers are Motion.Deed.
const DEEDS := {"heat": 1, "push": 2, "cut": 3, "fill": 4, "both": 5, "refused": 6, "pick_up": 7, "put_down": 8}
## Ways to carry a thing, for give().
const LANTERN := "lantern"
const TOOL := "tool"

## A foot came down. left: which one. ground: the thing it stands on (a collider, or null). strength: 0.15 a shuffle .. 1 a hard landing.
signal footstep(left: bool, at: Vector3, ground: Object, strength: float)

var body: Body
var motion := Motion.new()
var _reactions: Reactions
## -1: the character breathes by itself. 0..1: how full its chest is, for whoever leads the breath.
var breath := -1.0
var look_closely := false
var _player: CharacterBody3D
var _held := ""
var _thing: Node3D

func _init(player: CharacterBody3D) -> void:
	name = "avatar"
	_player = player
	top_level = true
	body = Body.new()
	add_child(body)
	_reactions = Reactions.new(body)
	body.reshaped.connect(_take_skeleton)

func _ready() -> void:
	global_position = _player.global_position + Vector3.DOWN * FEET
	_take_skeleton()

func _take_skeleton() -> void:
	motion.Setup(body.skeleton(), _player)

## One physics step, after the player has moved. aim is where the player looks; face_it keeps the body turned to it.
func advance(flying: bool, aim: Vector3, face_it: bool, delta: float) -> void:
	motion.Breath = breath
	motion.LookClosely = look_closely
	motion.Advance(_player.global_position + Vector3.DOWN * FEET, _player.get_real_velocity(), _player.is_on_floor(), flying, aim, face_it, delta)
	global_transform = motion.Place
	motion.Hang(delta)
	_reactions.advance(delta)
	if is_instance_valid(_thing): _thing.global_transform = motion.Grip(_held == LANTERN)
	for left: bool in [true, false]:
		var step: Vector4 = motion.TakeStep(left)
		if step.w > 0.0: _tell_step(left, Vector3(step.x, step.y, step.z), step.w)

## After a load or a reset: stand where the player is and face where they look.
func start_afresh() -> void:
	motion.StartAfresh()

## Plays what the hands do for a spell or a tool, turned to the aim, or to a place in the world.
func act(deed: String, at := Vector3.INF) -> void:
	if not DEEDS.has(deed): return
	motion.At = at
	motion.Do(DEEDS[deed])
	_reactions.deed(deed)

## Gives a thing into a hand: LANTERN into the left, held up, TOOL into the right; "" takes it back. The node, if there is one, is moved with
## the hand from now on (its y out of the fist, its z along the fingers) and stays the child and the property of whoever gave it.
func give(kind: String, thing: Node3D = null) -> void:
	_held = kind
	_thing = thing if kind != "" else null
	motion.Hold(kind != "", kind == LANTERN)

## He is pushed with this speed (m/s); only the picture.
func shove(speed: Vector3) -> void:
	motion.Shove(speed)

func _tell_step(left: bool, at: Vector3, strength: float) -> void:
	_reactions.landed(strength)
	if footstep.get_connections().is_empty(): return
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.2, at + Vector3.DOWN * 0.3, 0xFFFFFFFF, [_player.get_rid()])
	footstep.emit(left, at, get_world_3d().direct_space_state.intersect_ray(query).get("collider"), strength)

## Where the hand will be when what act() starts now leaves it. In the world.
func hand_at_release(deed: String, aim: Vector3) -> Vector3:
	return motion.HandAtRelease(DEEDS.get(deed, 1), aim)

## Sits down cross-legged, or gets up; moving gets up too. Only the picture: the player's shape stays as it is.
func sit(on: bool) -> void:
	motion.Sit(on)

## 0 standing .. 1 seated.
func seated() -> float: return motion.Seated

## The middle of a palm: side 1 the right hand, which casts, -1 the left.
func hand(side: int = 1) -> Vector3: return motion.Hand(side < 0)

func chest() -> Vector3: return motion.Chest()
func head() -> Vector3: return motion.Head()
