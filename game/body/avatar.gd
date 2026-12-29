extends Node3D
## The player's character in the world: a body (body.gd) and its movement (motion/Motion.cs). It follows the player's collision shape and
## never moves it; nothing here is a rule of the game or part of a save.
##
## For other parts: sit(), seated(), breath, hand(), chest(), look_closely, act().
const MadeBody = preload("res://body/made_body.gd")
const Motion = preload("res://body/motion/Motion.cs")
## The player's collision shape ends this far under its middle (scripts/lab.gd).
const FEET := 0.9
## What act() can be asked for, by the names the spells and tools have; the numbers are Motion.Deed.
const DEEDS := {"heat": 1, "push": 2, "cut": 3, "fill": 4}

var body: MadeBody
var motion := Motion.new()
## -1: the character breathes by itself. 0..1: how full its chest is, for whoever leads the breath.
var breath := -1.0
var look_closely := false
var _player: CharacterBody3D

## person: the share code of who it is (person.gd).
func _init(player: CharacterBody3D, person: String) -> void:
	name = "avatar"
	_player = player
	top_level = true
	body = MadeBody.new(person)
	add_child(body)
	body.reshaped.connect(_take_skeleton)

func _ready() -> void:
	_take_skeleton()

func _take_skeleton() -> void:
	motion.Setup(body.skeleton(), _player)

## One physics step, after the player has moved. aim is where the player looks; face keeps the body turned to it.
func advance(flying: bool, aim: Vector3, face: bool, delta: float) -> void:
	motion.Breath = breath
	motion.LookClosely = look_closely
	motion.Advance(_player.global_position + Vector3.DOWN * FEET, _player.get_real_velocity(), _player.is_on_floor(), flying, aim, face, delta)
	global_transform = motion.Place
	body.look_along(aim)

## After a load or a reset: stand where the player is and face where they look.
func start_afresh() -> void:
	motion.StartAfresh()

## Plays what the hands do for a spell or a tool.
func act(deed: String) -> void:
	if DEEDS.has(deed): motion.Do(DEEDS[deed])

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
