extends SubViewportContainer
## The chosen thing itself, turning slowly; the mouse turns it by hand.
const ItemStage = preload("res://look/item_stage.gd")
const TURN_SPEED := 0.45
const HAND_SPEED := 0.012
var stage: ItemStage
var _by_hand := 0.0
var _still: bool

## still: quiet effects are on, so it only turns by hand.
func _init(size_now: Vector2i, still: bool) -> void:
	_still = still
	stretch = true
	custom_minimum_size.y = size_now.y
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	stage = ItemStage.new(size_now)
	add_child(stage)

func advance(seconds: float) -> void:
	_by_hand = maxf(_by_hand - seconds, 0.0)
	if not _still and _by_hand == 0.0: stage.turn(seconds * TURN_SPEED)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		stage.turn(event.relative.x * HAND_SPEED)
		_by_hand = 1.5
