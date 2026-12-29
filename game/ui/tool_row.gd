extends HBoxContainer
## Bottom right: the tool in the hand, then the two quick things. The same plates as the spells, with room between the two groups.
const Controls = preload("res://scripts/controls.gd")
const ItemSlot = preload("res://ui/item_slot.gd")
const QUICK_KEYS := [Controls.QUICK_1, Controls.QUICK_2]
var tool: ItemSlot
var quick: Array[ItemSlot] = []

func _init(tokens) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 9)
	tool = ItemSlot.new(tokens, Controls.label(Controls.TOOL_WHEEL), "hand")
	add_child(tool)
	var gap := Control.new()
	gap.custom_minimum_size.x = 8
	add_child(gap)
	for action in QUICK_KEYS:
		quick.append(ItemSlot.new(tokens, Controls.label(action), "throw"))
		add_child(quick.back())

func refresh_keys() -> void:
	tool.set_key(Controls.label(Controls.TOOL_WHEEL))
	for i in quick.size(): quick[i].set_key(Controls.label(QUICK_KEYS[i]))

## things: {tool: kind, quick: [[kind, count], ...]}.
func show_things(things: Dictionary) -> void:
	tool.hold(things.tool, 1)
	for i in quick.size(): quick[i].hold(things.quick[i][0], things.quick[i][1])
