extends "res://screens/page.gd"
## What the player can cast: a list on the left, the chosen spell on the right with what it does, what it costs, its steps, and the one thing
## to do with it. Building and changing spells belongs to the workbench, which this page opens.
const SpellBook = preload("res://screens/spells/spell_book.gd")
const Emblem = preload("res://screens/spells/emblem.gd")
const StepBook = preload("res://ui/step_book.gd")
const LIST_SHARE := 0.72

var _rows: Array = []
var _chosen := "heat"
var _list: VBoxContainer
var _detail: VBoxContainer

func build() -> void:
	var halves := row(self, 56)
	halves.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_list = _half(halves, LIST_SHARE, 2)
	_detail = _half(halves, 1.0, 8)

func _half(parent: Control, share: float, separation: int) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = share
	parent.add_child(scroll)
	var out := column(scroll, separation)
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return out

func shown() -> void:
	_rows = SpellBook.rows(world.workbench)
	if not _rows.any(func(row_data: Dictionary) -> bool: return row_data.id == _chosen): _chosen = _rows[0].id
	for old in _list.get_children(): old.free()
	var together := ButtonGroup.new()
	for group in SpellBook.GROUPS:
		label(_list, Text.t("spells_" + group), "SubheadLabel")
		var members := _rows.filter(func(row_data: Dictionary) -> bool: return row_data.group == group)
		for entry in members: _entry(entry, together)
		if members.is_empty():
			label(_list, Text.t("spells_none"), "BodyLabel", true)
			gap(_list, 6)
			_button(_list, "spell_build", world.workbench.open, "")
		if group != SpellBook.GROUPS[-1]: gap(_list, 14)
	_show_detail()

func _entry(entry: Dictionary, together: ButtonGroup) -> void:
	var button := Button.new()
	button.name = entry.id
	button.theme_type_variation = "RowButton"
	button.toggle_mode = true
	button.button_group = together
	button.button_pressed = entry.id == _chosen
	button.text = entry.title
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.icon = Icons.get_icon(entry.icon, 24, tokens.icon_stroke)
	button.add_theme_constant_override("h_separation", 14)
	# the page follows the pointer of the keyboard, so reading through the list needs no extra key
	button.focus_entered.connect(func() -> void: button.button_pressed = true)
	button.toggled.connect(func(on: bool) -> void:
		if on and _chosen != entry.id:
			_chosen = entry.id
			_show_detail())
	_list.add_child(button)
	if entry.id == _chosen: first = button

func _show_detail() -> void:
	for old in _detail.get_children():
		_detail.remove_child(old)
		old.queue_free()
	var spell: Dictionary = _rows.filter(func(entry: Dictionary) -> bool: return entry.id == _chosen)[0]
	var head := row(_detail, 20)
	head.add_child(Emblem.new(tokens, Icons.get_icon(spell.icon, 46, 1.6)))
	var names := column(head, 4)
	names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label(names, spell.title, "HeadingLabel")
	for words in _costs(spell): _line(names, "mana", words, tokens.mana.lightened(0.25))
	gap(_detail, 6)
	label(_detail, spell.about, "BodyLabel", true)
	gap(_detail, 8)
	_actions(spell)
	if spell.group != "recipes":
		gap(_detail, 14)
		label(_detail, Text.t("spell_steps"), "SubheadLabel")
		var steps := HFlowContainer.new()
		steps.add_theme_constant_override("h_separation", 26)
		steps.add_theme_constant_override("v_separation", 8)
		_detail.add_child(steps)
		var kinds := {}
		for kind in spell.steps: kinds[kind] = kinds.get(kind, 0) + 1
		for kind in kinds: _line(steps, StepBook.icon(kind), StepBook.title(kind) + (Text.t("spell_times", [kinds[kind]]) if kinds[kind] > 1 else ""), tokens.accent)
	_detail.modulate.a = 0.0
	tween().tween_property(_detail, "modulate:a", 1.0, 0.14)

## What a recipe takes is known; a spell pays each time it acts, and how often that is depends on what it finds.
func _costs(spell: Dictionary) -> Array:
	var each: Array = spell.acts.map(func(act: String) -> int: return world.model.cost_of(act))
	if each.is_empty(): return [Text.t("spell_free")]
	if spell.group == "recipes": return [Text.t("spell_cost", [each.reduce(func(sum: int, cost: int) -> int: return sum + cost)])]
	return range(each.size()).map(func(i: int) -> String: return Text.t("spell_cost_" + spell.acts[i], [each[i]]))

func _line(parent: Control, icon: String, words: String, color: Color) -> void:
	var line := row(parent, 9)
	var picture := TextureRect.new()
	picture.texture = Icons.get_icon(icon, 20, tokens.icon_stroke)
	picture.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	picture.modulate = color
	line.add_child(picture)
	label(line, words, "ValueLabel")

func _actions(spell: Dictionary) -> void:
	var bench: Control = world.workbench
	if spell.group == "recipes":
		var actions: Array = SpellBook.RECIPES[spell.id][0]
		if world.tool == "spell" and world.recipe == actions: _line(_detail, "ok", Text.t("spell_in_hand"), tokens.good)
		else: _button(_detail, "spell_choose", func() -> void: world.take_recipe(actions))
		return
	_button(_detail, "spell_open", func() -> void:
		if spell.id == "saved": bench.load_graph_file()
		elif spell.group == "examples": bench.lay_example(spell.id)
		bench.open())
	if spell.id != "bench" and SpellBook.has_work(bench): label(_detail, Text.t("spell_replaces"), "HintLabel", true)

func _button(parent: Control, words: String, then: Callable, role: String = "PrimaryButton") -> void:
	var button := Button.new()
	button.name = words
	button.text = Text.t(words)
	button.theme_type_variation = role
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.pressed.connect(func() -> void: left_for.emit(then))
	parent.add_child(button)
