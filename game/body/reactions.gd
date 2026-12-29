extends RefCounted
## When the face shows something: it sets for a spell, winces when one is refused, tightens when the ground comes hard. How a look is drawn
## and how softly it comes is the body's own matter (body.gd express).
const HELD := 0.45                  # s until it goes again
const LOOKS := {"heat": "focused", "push": "focused", "both": "effort", "cut": "focused", "fill": "focused", "refused": "hurt"}
const HARD := 0.8                   # a landing of this strength shows

var _body: Node3D
var _look := ""
var _left := 0.0

func _init(body: Node3D) -> void: _body = body

func deed(name: String) -> void: _show(LOOKS.get(name, ""))

func landed(strength: float) -> void:
	if strength >= HARD: _show("effort")

func advance(delta: float) -> void:
	if _look == "": return
	_left -= delta
	if _left <= 0.0: _show("")

func _show(look: String) -> void:
	if _look != "" and _look != look: _body.express(_look, 0.0)
	_look = look
	_left = HELD
	if look != "": _body.express(look, 1.0)
