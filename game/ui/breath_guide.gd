extends Control
## The breath of a seated player, round the crosshair: a soft disc that swells and sinks, and a thin ring that fills as they grow calm.
## Something to breathe along with or to look past; it asks for nothing. The edges of the view sink back with it (calm_veil.gdshader).
const LOW := 15.0
const HIGH := 34.0
const RING := 43.0
const SEGMENTS := 72
var tokens
var _shown := 0.0
var _level := 0.0
var _calm := 0.0
var _steady := 0.0
var _veil := ColorRect.new()

func _init(ui_tokens) -> void:
	tokens = ui_tokens
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var material := ShaderMaterial.new()
	material.shader = preload("res://ui/calm_veil.gdshader")
	material.set_shader_parameter("tint", tokens.desk.darkened(0.35))
	_veil.material = material
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.show_behind_parent = true
	add_child(_veil)
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

## shown 0..1 how far the player has settled, level 0..1 the breath, calm 0..1 the concentration, steady: the player's own breath is calm.
func set_breath(shown: float, level: float, calm: float, steady: bool) -> void:
	visible = shown > 0.0
	if not visible: return
	_shown = shown
	_level = level
	_calm = calm
	_steady = move_toward(_steady, 1.0 if steady else 0.0, 0.03)
	(_veil.material as ShaderMaterial).set_shader_parameter("amount", shown * (0.75 + 0.25 * level))
	queue_redraw()

func _draw() -> void:
	var middle := size * 0.5
	var tint: Color = tokens.mana.lightened(0.25)
	var radius := lerpf(LOW, HIGH, _level)
	draw_circle(middle, radius, Color(tint, 0.07 * _shown), true, -1.0, true)
	draw_arc(middle, radius, 0.0, TAU, SEGMENTS, Color(tint, lerpf(0.45, 0.85, _steady) * _shown), lerpf(1.5, 2.2, _steady), true)
	draw_arc(middle, RING, 0.0, TAU, SEGMENTS, Color(tokens.text, 0.13 * _shown), 1.0, true)
	if _calm > 0.0: draw_arc(middle, RING, -PI * 0.5, -PI * 0.5 + TAU * _calm, SEGMENTS, Color(tokens.text, (0.75 if _calm >= 1.0 else 0.45) * _shown), 1.5, true)
