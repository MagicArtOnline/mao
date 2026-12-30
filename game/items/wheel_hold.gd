extends Node
## Holds the tool wheel open while its key is held: time runs slower, the mouse chooses instead of turning the view, letting go takes the
## tool. A short press changes between the last two. ui/tool_wheel.gd draws it.
const Controls = preload("res://scripts/controls.gd")
const Handling = preload("res://items/handling.gd")
const Rules = preload("res://items/item_rules.gd")
var _lab
var _open := false
## Real milliseconds at which the key went down.
var _since := 0

func _init(lab) -> void:
	_lab = lab
	name = "wheel_hold"

func is_open() -> bool: return _open

## True when the event belongs to the wheel and nobody else may read it.
func takes(event: InputEvent) -> bool:
	if not _open:
		if not Controls.pressed(event, Controls.TOOL_WHEEL) or (event is InputEventKey and event.echo): return false
		_begin()
		return true
	if event is InputEventMouseMotion:
		_lab.hud.wheel.point(event.screen_relative)
		return true
	if event.is_action_released(Controls.TOOL_WHEEL):
		_end(true)
		return true
	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT: _end(true)
		return true
	if Controls.pressed(event, Controls.RELEASE_CURSOR):
		_end(false)
		return true
	return false

func _begin() -> void:
	_open = true
	_since = Time.get_ticks_msec()
	var bag = _lab.model.belongings
	_lab.hud.wheel.open(Handling.TOOLS.map(func(kind: String) -> Dictionary: return {"kind": kind, "here": kind == "" or bag.count(kind) > 0}), _lab.handling.in_hand())
	Engine.time_scale = Rules.WHEEL_TIME

func _end(choose: bool) -> void:
	_open = false
	Engine.time_scale = 1.0
	var chosen: String = _lab.hud.wheel.chosen()
	var moved: bool = _lab.hud.wheel.was_moved()
	_lab.hud.wheel.close()
	if not choose: return
	if not moved and Time.get_ticks_msec() - _since < Rules.TAP_SECONDS * 1000.0: _lab.handling.swap()
	else: _lab.handling.take(chosen)

## A menu that opened over it, or a window that lost the keyboard: the wheel is gone, and nothing was chosen.
func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_EXIT_TREE] and _open:
		var scale := Engine.time_scale
		_end(false)
		if what == NOTIFICATION_PAUSED and scale == 0.0: Engine.time_scale = 0.0
