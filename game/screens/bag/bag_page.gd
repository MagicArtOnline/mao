extends "res://screens/page.gd"
## The bag: kinds of things to choose from, the places of the bag, and the chosen thing on the right (thing_detail.gd). The core holds what is in
## it (adapters/belongings.gd); this shows it anew after every change.
const Belongings = preload("res://adapters/belongings.gd")
const BagCell = preload("res://screens/bag/bag_cell.gd")
const ThingDetail = preload("res://screens/bag/thing_detail.gd")
const WeightLine = preload("res://screens/bag/weight_line.gd")
const CATEGORIES := ["all", "stuff", "plants", "magic", "tools"]
const GAP := 6

var category := "all"
var chosen := 0
var detail: ThingDetail
var cells: Array[BagCell] = []
var _names := {}
var _scroll := ScrollContainer.new()
var _grid := GridContainer.new()
var _none: Label
var _carried: Label
var _line: WeightLine
var _sort: Button
var _order := 0

func build() -> void:
	var page := row(self, 30)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var left := column(page, 12)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build_categories(left)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	left.add_child(_scroll)
	var inside := column(_scroll, 8)
	inside.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_none = label(inside, "", "QuoteLabel")
	_grid.add_theme_constant_override("h_separation", GAP)
	_grid.add_theme_constant_override("v_separation", GAP)
	inside.add_child(_grid)
	_scroll.resized.connect(_fit)
	_build_foot(left)
	detail = ThingDetail.new(tokens, world.fx.limiter.reduce)
	page.add_child(detail)
	resized.connect(func() -> void: detail.custom_minimum_size.x = minf(ThingDetail.WIDTH, size.x * 0.46))
	detail.put_down.connect(_put_down)
	detail.split_off.connect(_split_off)
	detail.hold.connect(_hold)
	detail.draw_mana.connect(func() -> void: left_for.emit(world.handling.draw_mana))
	detail.set_quick.connect(_set_quick)

func _build_categories(parent: Node) -> void:
	var line := HFlowContainer.new()
	line.add_theme_constant_override("h_separation", 2)
	parent.add_child(line)
	var group := ButtonGroup.new()
	for id: String in CATEGORIES:
		var one := Button.new()
		one.theme_type_variation = "RowButton"
		one.toggle_mode = true
		one.button_group = group
		one.pressed.connect(show_category.bind(id))
		line.add_child(one)
		_names[id] = one

func _build_foot(parent: Node) -> void:
	var foot := HFlowContainer.new()
	foot.add_theme_constant_override("h_separation", 12)
	parent.add_child(foot)
	label(foot, Text.t("bag_carried"), "HintLabel")
	_line = WeightLine.new(tokens)
	foot.add_child(_line)
	_carried = label(foot, "", "BodyLabel")
	_carried.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sort = Button.new()
	_sort.pressed.connect(_sort_now)
	foot.add_child(_sort)

func bag() -> Belongings: return world.model.belongings

func shown() -> void:
	refresh()
	first = _cell_of(chosen) if _cell_of(chosen) != null else _names[category]

func hints() -> Array:
	if detail == null or not detail.visible: return []
	var out := [{"key": Controls.label(Controls.GATHER), "text": Text.t("bag_put_down")}]
	if _quick_use(): out.append({"key": Controls.label(Controls.QUICK_1) + " " + Controls.label(Controls.QUICK_2), "text": Text.t("bag_quick")})
	return out

# ------------------------------------------------------------------ showing

func _belongs(one: Dictionary, id: String) -> bool:
	return id == "all" or Belongings.kind(one.kind).get("category", "").to_lower() == id

func refresh() -> void:
	var rows := bag().rows()
	for id: String in _names:
		var many := rows.filter(_belongs.bind(id)).size()
		_names[id].text = "%s  %d" % [Text.t("bag_" + id), many] if many > 0 else Text.t("bag_" + id)
		_names[id].set_pressed_no_signal(id == category)
	var fitting := range(rows.size()).filter(func(i: int) -> bool: return _belongs(rows[i], category))
	if not chosen in fitting: chosen = fitting[mini(maxi(fitting.find_custom(func(i: int) -> bool: return i >= chosen), 0), fitting.size() - 1)] if not fitting.is_empty() else -1
	for old in _grid.get_children():
		_grid.remove_child(old)
		old.queue_free()
	cells.clear()
	for i: int in fitting: _add_cell(i, rows[i])
	_none.visible = fitting.is_empty()
	_none.text = Text.t("bag_empty" if rows.is_empty() else "bag_nothing")
	_fit()
	_line.set_share(float(bag().grams()) / bag().limit())
	_carried.text = Text.t("bag_of", [ThingDetail.weight(bag().grams()), ThingDetail.weight(bag().limit())])
	_sort.text = Text.t("bag_sort_ask", [Text.t("bag_by_" + Belongings.ORDERS[_order])])
	_show_chosen()

func _add_cell(place: int, one: Dictionary) -> void:
	var cell := BagCell.new(tokens, place, one)
	cell.set_pressed_no_signal(place == chosen)
	cell.in_hand = one.kind != "" and bag().hand() == one.kind
	var slot := bag().quick().find(one.kind) if one.kind != "" else -1
	if slot >= 0: cell.quick_key = Controls.label(ThingDetail.QUICK_KEYS[slot])
	cell.tooltip_text = world.handling.title(one.kind)
	cell.pressed.connect(_choose.bind(place))
	cell.focus_entered.connect(_choose.bind(place))
	cell.dropped.connect(_move)
	_grid.add_child(cell)
	cells.append(cell)

## As many columns as there is room for, and faint places for what still fits into the bag.
func _fit() -> void:
	var columns := maxi(int((_scroll.size.x + GAP - 10) / (BagCell.SIDE + GAP)), 1)
	_grid.columns = columns
	for old in _grid.get_children():
		if old.disabled:
			_grid.remove_child(old)
			old.queue_free()
	if category != "all": return
	var wanted := mini(maxi(columns * int((_scroll.size.y + GAP) / (BagCell.SIDE + GAP)), ceili(float(cells.size()) / columns) * columns), bag().place_limit())
	for i in range(cells.size(), wanted): _grid.add_child(BagCell.new(tokens, -1))

func _show_chosen() -> void:
	var rows := bag().rows()
	var one: Dictionary = rows[chosen] if chosen >= 0 and chosen < rows.size() else {}
	detail.show_row(one, world.look, {
		"hand": bag().hand(), "quick": bag().quick(), "knows": not one.is_empty() and bag().knows(one.kind), "splinter_mana": bag().splinter_mana(),
		"band": world._heat_category(one.temperature) if not one.is_empty() else "", "room": rows.size() < bag().place_limit(),
		"why_not_down": "" if world._at_lab() else Text.reason("put_down_far")})
	hints_changed.emit()

func _cell_of(place: int) -> BagCell:
	for cell in cells:
		if cell.place == place: return cell
	return null

func _choose(place: int) -> void:
	chosen = place
	for cell in cells:
		cell.set_pressed_no_signal(cell.place == place)
		cell.queue_redraw()
	_show_chosen()

func show_category(id: String) -> void:
	category = id
	refresh()

func _process(_delta: float) -> void:
	var seconds := real_delta()
	if is_visible_in_tree() and detail.visible: detail.view.advance(seconds)

# ------------------------------------------------------------------ changing

func _changed() -> void:
	world.unsaved = true
	world._update_hud()
	refresh()
	# a button on the right keeps the focus; a cell was made anew
	if get_viewport().gui_get_focus_owner() == null and _cell_of(chosen) != null: _cell_of(chosen).grab_focus()

func _put_down(amount: int) -> void:
	left_for.emit(world.handling.put_down.bind(chosen, amount))

func _split_off(amount: int) -> void:
	if bag().split(chosen, amount): _changed()

func _move(from: int, onto: int) -> void:
	if not bag().move(from, onto): return
	chosen = mini(onto, bag().rows().size() - 1)
	_changed()

func _sort_now() -> void:
	bag().sort(Belongings.ORDERS[_order])
	_order = (_order + 1) % Belongings.ORDERS.size()
	chosen = 0
	world.unsaved = true
	refresh()

func _hold(kind: String) -> void:
	world.handling.take("" if bag().hand() == kind else kind)
	_changed()

func _quick_use() -> bool:
	var rows := bag().rows()
	return chosen >= 0 and chosen < rows.size() and (Belongings.can(rows[chosen].kind, "throw") or Belongings.can(rows[chosen].kind, "draw"))

func _set_quick(slot: int) -> void:
	if not _quick_use(): return
	var kind: String = bag().rows()[chosen].kind
	bag().set_quick(slot, "" if bag().quick()[slot] == kind else kind)
	_changed()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not detail.visible: return
	if Controls.pressed(event, Controls.QUICK_1): _set_quick(0)
	elif Controls.pressed(event, Controls.QUICK_2): _set_quick(1)
	elif Controls.pressed(event, Controls.GATHER) and detail._down.visible and not detail._down.disabled: _put_down(detail.amount)
	else: return
	accept_event()
