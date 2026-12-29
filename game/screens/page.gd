extends Control
## One section of the game screen. The frame (game_screen.gd) makes it when it is first looked at, sets world and tokens, puts it in the
## tree and calls build() once; shown() comes every time the section is turned to. The world stands still meanwhile: Engine.time_scale is
## 0, so a page moves things with tween() or real_delta(), never with the delta of _process.
const Text = preload("res://scripts/workbench_text.gd")
const Controls = preload("res://scripts/controls.gd")
const Icons = preload("res://ui/icons.gd")
const ThemeBuilder = preload("res://ui/theme_builder.gd")

## Ask the frame to close and then run something in the world.
signal left_for(then: Callable)
## The hints changed.
signal hints_changed
var tokens
var world: Node3D
## Where the keyboard and the gamepad start.
var first: Control
var _last_tick := 0

func build() -> void: pass
func shown() -> void: pass

## Keys of this page alone, for the line at the bottom: [{key or icon, text}].
func hints() -> Array: return []

## Esc: end something of the page's own first (a card that is open). True when there was something.
func end_own() -> bool: return false

# ------------------------------------------------------------------ helpers

func tween() -> Tween:
	return create_tween().set_ignore_time_scale(true).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)

## Real seconds since the last call. Call it once a frame.
func real_delta() -> float:
	var now := Time.get_ticks_usec()
	var out := minf((now - _last_tick) / 1e6, 0.1) if _last_tick > 0 else 0.0
	_last_tick = now
	return out

func label(parent: Node, text: String, role: String = "", wrap: bool = false) -> Label:
	var out := Label.new()
	out.text = text
	out.theme_type_variation = role
	if wrap: out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(out)
	return out

func column(parent: Node, separation: int = 8) -> VBoxContainer:
	var out := VBoxContainer.new()
	out.add_theme_constant_override("separation", separation)
	parent.add_child(out)
	return out

func row(parent: Node, separation: int = 8) -> HBoxContainer:
	var out := HBoxContainer.new()
	out.add_theme_constant_override("separation", separation)
	parent.add_child(out)
	return out

func gap(parent: Node, height: float) -> void:
	var space := Control.new()
	space.custom_minimum_size.y = height
	parent.add_child(space)
