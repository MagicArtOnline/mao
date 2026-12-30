extends Node
## What is seen and heard of a deed waits here until the hands are there. What the deed did is decided before that, so a save, a load, a
## reset or the end of the game loses nothing: now() shows whatever still waits.
## [seconds left, what to show]
var _waiting: Array[Array] = []

func _init() -> void:
	name = "soon"

func after(seconds: float, show: Callable) -> void:
	if seconds <= 0.0: show.call()
	else: _waiting.append([seconds, show])

func now() -> void:
	var all := _waiting
	_waiting = []
	for one in all: one[1].call()

func _physics_process(delta: float) -> void:
	for one in _waiting.duplicate():
		one[0] -= delta
		# showing one may have shown the others
		if one[0] > 0.0 or not one in _waiting: continue
		_waiting.erase(one)
		one[1].call()
