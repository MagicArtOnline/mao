extends RefCounted
## Decides which one thing the player is really looking at. It is told every step what is under the crosshair ("" nothing) and
## answers with the one whose name may be shown: after a steady look, and a moment longer when the crosshair slips off the edge.
const Rules = preload("res://scripts/focus_rules.gd")

## The thing that is looked at, "" for none.
var id := ""
var _next := ""
var _steady := 0.0
var _away := 0.0

func update(delta: float, under: String) -> String:
	if under == id:
		_next = ""
		_away = 0.0
		return id
	_away += delta
	# another thing ends it at once, nothing at all only after a moment
	if under != "" or _away >= Rules.LINGER: id = ""
	if under != _next:
		_next = under
		_steady = 0.0
	_steady += delta
	if _next != "" and _steady >= Rules.DWELL: id = _next
	return id

func clear() -> void:
	id = ""
	_next = ""
	_steady = 0.0
	_away = 0.0
