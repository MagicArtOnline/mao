extends "res://screens/page.gd"
## Who the player is: the figure, the level and the way to the next, the mana store and what made it larger, and everything found or done for the
## first time. Health, stamina and the like are not part of the game yet, so they are not here; the room round the figure is theirs.
const Findings = preload("res://scripts/findings.gd")
const FigureStage = preload("res://screens/character/figure_stage.gd")
const StoreBar = preload("res://screens/character/store_bar.gd")
const ExperienceLine = preload("res://screens/character/experience_line.gd")
const FIGURE_SHARE := 0.82
const MARK := 9.0

var stage: FigureStage
var _level: Label
var _way: Label
var _line: ExperienceLine
var _store: Label
var _bar: StoreBar
var _parts: Array[Label] = []
var _count: Label
var _list: VBoxContainer
var _scroll: ScrollContainer

func build() -> void:
	var halves := row(self, 24)
	halves.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage = FigureStage.new(world.avatar.body.get_script(), tokens.mana)
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage.size_flags_stretch_ratio = FIGURE_SHARE
	halves.add_child(stage)
	first = stage
	var side := column(halves, 6)
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build_level(side)
	gap(side, 6)
	_build_store(side)
	gap(side, 4)
	_build_list(side)

func _build_level(side: Control) -> void:
	var head := row(side, 18)
	_level = label(head, "", "FigureLabel")
	_level.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var way := column(head, 2)
	way.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	way.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label(way, Text.t("character_level"), "SubheadLabel")
	_line = ExperienceLine.new(tokens)
	way.add_child(_line)
	_way = label(way, "", "BodyLabel")

func _build_store(side: Control) -> void:
	var head := row(side, 10)
	label(head, Text.t("character_store"), "SubheadLabel").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_store = label(head, "", "ValueLabel")
	_bar = StoreBar.new(tokens)
	side.add_child(_bar)
	var marks := HFlowContainer.new()
	marks.add_theme_constant_override("h_separation", 20)
	side.add_child(marks)
	for i in 3:
		var pair := row(marks, 7)
		var mark := ColorRect.new()
		mark.color = StoreBar.tint(tokens, i)
		mark.custom_minimum_size = Vector2(MARK, MARK)
		mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pair.add_child(mark)
		_parts.append(label(pair, "", "BodyLabel"))

func _build_list(side: Control) -> void:
	var head := row(side, 10)
	label(head, Text.t("character_found"), "SubheadLabel").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count = label(head, "", "ValueLabel")
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.focus_mode = Control.FOCUS_ALL
	side.add_child(_scroll)
	_list = column(_scroll, 0)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL

func shown() -> void:
	var growth: Dictionary = world.model.growth()
	_level.text = str(growth.level)
	_line.share = float(growth.into) / growth.needed
	_line.queue_redraw()
	_way.text = Text.t("character_way", [growth.needed - growth.into, growth.level + 1])
	_store.text = Text.t("character_mana", [world.model.mana, world.model.capacity()])
	_bar.show_parts([growth.first_store, growth.by_level, growth.by_training])
	for i in 3: _parts[i].text = Text.t(["store_first", "store_level", "store_training"][i], [[growth.first_store, growth.by_level, growth.by_training][i]])
	var deeds: Array = world.model.deeds()
	deeds.reverse()
	_count.text = str(deeds.size()) if not deeds.is_empty() else ""
	for old in _list.get_children(): old.free()
	for deed in deeds: _deed(deed)
	if deeds.is_empty(): label(_list, Text.t("character_nothing"), "BodyLabel", true)

func _deed(deed: Dictionary) -> void:
	var line := MarginContainer.new()
	for edge in ["top", "bottom"]: line.add_theme_constant_override("margin_" + edge, 5)
	line.add_theme_constant_override("margin_right", 14)
	line.draw.connect(func() -> void: line.draw_line(Vector2(0, line.size.y), Vector2(line.size.x - 14, line.size.y), Color(tokens.text, 0.10), 1.0))
	_list.add_child(line)
	var parts := row(line, 14)
	var picture := TextureRect.new()
	picture.texture = Icons.get_icon(Findings.icon(deed.kind), 22, tokens.icon_stroke)
	picture.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	picture.modulate = tokens.accent
	parts.add_child(picture)
	var words := column(parts, -1)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label(words, Findings.title(deed.kind, deed.subject), "ValueLabel")
	var where := Text.t("found_where", [Findings.place(deed.where), _day(deed.when)]) if not deed.kind in Findings.GREAT else _day(deed.when)
	label(words, where + (Text.t("found_again", [deed.count]) if deed.count > 1 else ""), "HintLabel")
	label(parts, Text.t("gain", [deed.experience]), "ValueLabel").add_theme_color_override("font_color", tokens.accent)

## The day of a moment at the player's own place, in words.
static func _day(when: int) -> String:
	var shift: int = Time.get_time_zone_from_system().bias * 60
	var day := Time.get_datetime_dict_from_unix_time(when + shift)
	return Text.t("day", [day.day, Text.t("month_%d" % day.month), day.year])

func hints() -> Array:
	return [{"icon": "mouse_left", "text": Text.t("hint_turn_figure")}]
