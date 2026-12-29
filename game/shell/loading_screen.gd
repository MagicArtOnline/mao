extends "res://shell/menu_page.gd"
## What the player sees while the world is made: what is being done, how much of it is done, and something worth knowing meanwhile.
const Emblem = preload("res://shell/emblem.gd")
const Controls = preload("res://scripts/controls.gd")
## Text keys of the tips and the action whose key they name ("" none).
const TIPS := [["tip_look_closely", ""], ["tip_heat", Controls.RECIPE_HEAT], ["tip_push", Controls.RECIPE_PUSH], ["tip_dig", Controls.TOOL_CUT], ["tip_workbench", Controls.WORKBENCH_OPEN],
	["tip_fly", Controls.TOGGLE_FLY], ["tip_save", Controls.SAVE], ["tip_time", Controls.TIME_OF_DAY], ["tip_flashes", ""]]
const TIP_SECONDS := 6.0

var bar := ProgressBar.new()
var _step: Label
var _tip: Label
var _number := 0
var _since := 0.0

func _init(ui_tokens, start_at: int = 0) -> void:
	super(ui_tokens)
	name = "loading"
	_number = start_at
	var ground := ColorRect.new()
	ground.color = tokens.desk.darkened(0.25)
	fill(ground)
	var center := CenterContainer.new()
	fill(center)
	var column := box(center, 14)
	column.custom_minimum_size.x = 460
	var sign := Emblem.new(tokens, 120)
	sign.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(sign)
	_step = label(column, "", "BodyLabel")
	_step.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.step = 0.0
	bar.custom_minimum_size.y = 10
	column.add_child(bar)
	_tip = label(column, "", "HintLabel", true)
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip.custom_minimum_size.y = 44
	_show_tip()

## share: 0..1 of all the work. It never goes back.
func show_progress(share: float, step: String) -> void:
	bar.value = maxf(bar.value, share)
	_step.text = Text.t(step)

func _show_tip() -> void:
	var tip: Array = TIPS[_number % TIPS.size()]
	_tip.text = Text.t(tip[0], [Controls.label(tip[1])] if tip[1] != "" else [])

func _process(delta: float) -> void:
	_since += delta
	if _since < TIP_SECONDS: return
	_since = 0.0
	_number += 1
	_show_tip()

func back() -> void:
	pass
