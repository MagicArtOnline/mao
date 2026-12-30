extends RefCounted
## What the hands and the bag do with things: one is taken up, it goes into the bag, it comes out again and is set down.
const Materials = preload("res://look/fx/materials.gd")
const ThingSounds = preload("res://sound/thing_sounds.gd")
## How much quieter than a fall a thing is that somebody sets down, and the bag when something only comes out of it, in decibels.
const SET_DOWN := -9.0
const OUT_OF_BAG := -4.0

var _voices

func _init(voices) -> void:
	_voices = voices

## plant: it is cut off, not lifted.
func taken(plant: bool, at: Vector3) -> void:
	_voices.play("take_plant" if plant else "take", at)

func stowed(at: Vector3) -> void:
	_voices.play("stow", at)

func out_of_bag(bag: Vector3) -> void:
	_voices.play("stow", bag, OUT_OF_BAG)

func set_down(body: RigidBody3D) -> void:
	_voices.play(ThingSounds.knock(Materials.name_of(body), false), body.global_position, SET_DOWN)
