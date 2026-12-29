extends Control
## The HUD over the world, assembled from the small controls in this folder and drawn from a look's tokens. It shows what it
## is handed and nothing else: it reads no model, keeps no game state and decides no rule. The lab (scripts/lab.gd) tells it
## the state, what is aimed at and what happened.
const BreathGuide = preload("res://ui/breath_guide.gd")
const Controls = preload("res://scripts/controls.gd")
const Text = preload("res://scripts/workbench_text.gd")
const Icons = preload("res://ui/icons.gd")
const ThemeBuilder = preload("res://ui/theme_builder.gd")
const FindingNotes = preload("res://ui/finding_notes.gd")
const LevelRing = preload("res://ui/level_ring.gd")
const TitleCard = preload("res://ui/title_card.gd")
const DebugOverlay = preload("res://ui/debug_overlay.gd")
const HelpPanel = preload("res://ui/help_panel.gd")
const InspectPanel = preload("res://ui/inspect_panel.gd")
const KeyPrompts = preload("res://ui/key_prompts.gd")
const ManaGauge = preload("res://ui/mana_gauge.gd")
const NameTag = preload("res://ui/name_tag.gd")
const Reticle = preload("res://ui/reticle.gd")
const SpellSlot = preload("res://ui/spell_slot.gd")
const GainNotes = preload("res://ui/gain_notes.gd")
const ItemPictures = preload("res://ui/item_pictures.gd")
const ToolRow = preload("res://ui/tool_row.gd")
const ToolWheel = preload("res://ui/tool_wheel.gd")
const ToastStack = preload("res://ui/toast_stack.gd")
## Icon, name and key of the slots, in the order of the lab's slot numbers.
const SLOTS := [["heat", "action_heat", Controls.RECIPE_HEAT], ["push", "action_push", Controls.RECIPE_PUSH], ["both", "action_both", Controls.RECIPE_BOTH], ["dig", "action_cut", Controls.TOOL_CUT], ["fill", "action_fill", Controls.TOOL_FILL]]
const INTRO_SECONDS := 10.0
## Distance of the two lower corners from the edge of the picture.
const EDGE := Vector2(30, 26)
const SLOT_GAP := 14
## How far the slots step back while the player sits.
const SEATED_FADE := 0.75
## How far the strip of keys stands beside the character in third person.
const PROMPT_ASIDE := 175.0

var tokens
var gauge: ManaGauge
var level: LevelRing
var notes: FindingNotes
var cards: TitleCard
var slots: Array = []
var toasts: ToastStack
var reticle: Reticle
var prompts: KeyPrompts
var breath_guide: BreathGuide
var help: HelpPanel
var debug: DebugOverlay
var inspect_panel: InspectPanel
var material_chip: PanelContainer
## The tool in the hand and the quick things, over the slots.
var tools: ToolRow
var wheel: ToolWheel
var gains: GainNotes
var _material_count: Label
var _slot_row: HBoxContainer
var _intro: KeyPrompts
var _intro_left := INTRO_SECONDS
var _tag_layer: Control
var _tags := {}

func _init(ui_tokens) -> void:
	tokens = ui_tokens
	name = "hud"
	theme = ThemeBuilder.build(tokens, ThemeBuilder.INK)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tag_layer = _layer(self)
	reticle = Reticle.new(tokens)
	add_child(reticle)
	reticle.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	breath_guide = BreathGuide.new(tokens)
	add_child(breath_guide)
	breath_guide.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	prompts = KeyPrompts.new(tokens)
	_pin(prompts, Control.PRESET_CENTER, Vector2(0, 74))
	_build_corners()
	wheel = ToolWheel.new(tokens)
	add_child(wheel)
	wheel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cards = TitleCard.new(tokens)
	add_child(cards)
	cards.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_intro = KeyPrompts.new(tokens)
	_pin(_intro, Control.PRESET_TOP_RIGHT, Vector2(-EDGE.x, EDGE.y))
	inspect_panel = InspectPanel.new(tokens)
	add_child(inspect_panel)
	inspect_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	debug = DebugOverlay.new(tokens, Text.t("debug_title", [Controls.label(Controls.DEBUG)]))
	add_child(debug)
	debug.position = Vector2(20, 20)
	_show_keys()

## The player has changed keys: everything that names one is written again.
func refresh_keys() -> void:
	for i in slots.size(): slots[i].set_key(Controls.label(SLOTS[i][2]))
	tools.refresh_keys()
	help.queue_free()
	_show_keys()

func _show_keys() -> void:
	_intro.show_prompts([{"key": Controls.label(Controls.SCREEN_CHARACTER), "text": Text.t("screen_character")}, {"key": Controls.label(Controls.SCREEN_BAG), "text": Text.t("screen_bag")}, {"key": Controls.label(Controls.HELP), "text": Text.t("help_title")}, {"key": Controls.label(Controls.WORKBENCH_OPEN), "text": Text.t("workbench")}])
	help = HelpPanel.new(tokens)
	add_child(help)

func _layer(parent: Control) -> Control:
	var layer := Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(layer)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return layer

## Keeps a self-sizing control centred on (or held in the corner of) an anchor point.
func _pin(control: Control, preset: int, offset: Vector2) -> void:
	add_child(control)
	control.set_anchors_preset(preset)
	control.grow_horizontal = Control.GROW_DIRECTION_BEGIN if preset == Control.PRESET_TOP_RIGHT else Control.GROW_DIRECTION_BOTH
	control.grow_vertical = Control.GROW_DIRECTION_END if preset == Control.PRESET_TOP_RIGHT else Control.GROW_DIRECTION_BOTH
	control.offset_left = offset.x
	control.offset_right = offset.x
	control.offset_top = offset.y
	control.offset_bottom = offset.y

## The two lower corners, so that the figure in the middle stays free. Left, what the character is: the level, the mana, and over them what was
## just found. Right, what the hands can do: the slots, over them what the last deed did; the material count hangs off their left end.
func _build_corners() -> void:
	var left := _corner(BoxContainer.ALIGNMENT_BEGIN)
	gains = GainNotes.new(tokens)
	left.add_child(gains)
	notes = FindingNotes.new(tokens)
	notes.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left.add_child(notes)
	var self_row := HBoxContainer.new()
	self_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	self_row.add_theme_constant_override("separation", 12)
	left.add_child(self_row)
	level = LevelRing.new(tokens)
	self_row.add_child(level)
	gauge = ManaGauge.new(tokens)
	gauge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	self_row.add_child(gauge)
	var right := _corner(BoxContainer.ALIGNMENT_END)
	toasts = ToastStack.new(tokens)
	right.add_child(toasts)
	tools = ToolRow.new(tokens)
	tools.size_flags_horizontal = Control.SIZE_SHRINK_END
	tools.add_theme_constant_override("separation", SLOT_GAP)
	# clear of the name that stands over the chosen slot
	var above := MarginContainer.new()
	above.mouse_filter = Control.MOUSE_FILTER_IGNORE
	above.add_theme_constant_override("margin_bottom", 22)
	above.add_child(tools)
	right.add_child(above)
	_slot_row = HBoxContainer.new()
	_slot_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slot_row.size_flags_horizontal = Control.SIZE_SHRINK_END
	_slot_row.add_theme_constant_override("separation", SLOT_GAP)
	right.add_child(_slot_row)
	for row in SLOTS:
		var slot := SpellSlot.new(tokens, row[0], Controls.label(row[2]), Text.t(row[1]))
		_slot_row.add_child(slot)
		slots.append(slot)
	material_chip = PanelContainer.new()
	material_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	material_chip.add_theme_stylebox_override("panel", ThemeBuilder.plate(tokens, tokens.ink, Color(tokens.line, 0.6), 9, 5))
	var chip := HBoxContainer.new()
	material_chip.add_child(chip)
	var icon := TextureRect.new()
	icon.texture = ItemPictures.of("earth")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(26, 20)
	chip.add_child(icon)
	_material_count = Label.new()
	_material_count.theme_type_variation = "StrongLabel"
	chip.add_child(_material_count)
	material_chip.visible = false
	add_child(material_chip)
	_slot_row.item_rect_changed.connect(_place_chip)
	right.resized.connect(_place_chip)

## A column that grows up from a lower corner.
func _corner(side: int) -> VBoxContainer:
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for edge in ["left", "right"]: margin.add_theme_constant_override("margin_" + edge, int(EDGE.x))
	margin.add_theme_constant_override("margin_bottom", int(EDGE.y))
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.alignment = BoxContainer.ALIGNMENT_END
	stack.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if side == BoxContainer.ALIGNMENT_BEGIN else Control.SIZE_SHRINK_END
	stack.add_theme_constant_override("separation", 16)
	margin.add_child(stack)
	return stack

func _place_chip() -> void:
	var row := _slot_row.get_global_rect()
	material_chip.position = Vector2(row.position.x - material_chip.size.x - 16, row.position.y + (row.size.y - material_chip.size.y) / 2.0) - global_position

## state: {mana, max_mana, slot (-1 none), available: [bool per slot], material: int, or -1 when it does not apply now, things: see tool_row.gd}.
func set_state(state: Dictionary) -> void:
	gauge.set_mana(state.mana, state.max_mana)
	for i in slots.size(): slots[i].set_state(i == state.slot, state.available[i])
	material_chip.visible = state.material >= 0
	_material_count.text = str(maxi(state.material, 0))
	if state.has("things"): tools.show_things(state.things)
	_place_chip.call_deferred()

## Something went into the bag: count of it now, in_all that are there.
func gained(kind: String, count: int, in_all: int) -> void:
	gains.gained(kind, count, in_all)

## The breath of a seated player (ui/breath_guide.gd); what they cannot use while they sit steps back.
func show_breath(shown: float, level: float, calm: float, steady: bool) -> void:
	breath_guide.set_breath(shown, level, calm, steady)
	for one in [_slot_row, tools]: one.modulate.a = 1.0 - SEATED_FADE * shown

## Marks the place where something stands in the way of the character's hand, a point in the world; Vector3.INF for no mark.
func set_block(place: Vector3, camera: Camera3D) -> void:
	var seen := place.is_finite() and not camera.is_position_behind(place)
	reticle.set_block(camera.unproject_position(place) - get_viewport_rect().size * 0.5 if seen else Vector2.INF)

## In third person the strip of keys stands beside the character, not over it. side: 1 the camera looks over the right shoulder, -1 the left,
## 0 first person.
func set_side(side: float) -> void:
	prompts.offset_left = PROMPT_ASIDE * side
	prompts.offset_right = prompts.offset_left

## What the player is looking at: a Reticle state and the prompts that apply right now (KeyPrompts.offer).
func set_aim(reticle_state: int, prompt_list: Array) -> void:
	reticle.set_state(reticle_state)
	prompts.offer([] if help.visible else prompt_list)

## While something is looked at closely its panel speaks for it: crosshair, prompts and name tags step back.
## amount: 0 play, 1 all attention on the thing.
func set_inspecting(amount: float) -> void:
	for control in [reticle, prompts, _tag_layer, breath_guide, cards]: control.modulate.a = 1.0 - amount

## tags: {id: {title, note, at (screen point)}}; a tag that is no longer listed fades out.
func set_tags(tags: Dictionary) -> void:
	for id in tags:
		if not _tags.has(id):
			_tags[id] = NameTag.new(tokens, tags[id].title)
			_tag_layer.add_child(_tags[id])
		var at: Vector2 = tags[id].at
		_tags[id].show_at(Vector2(clampf(at.x, 80, size.x - 80), clampf(at.y, 80, size.y - 180)), tags[id].note)
	for id in _tags:
		if not tags.has(id): _tags[id].fade_out()

func visible_tags() -> Array:
	return _tags.keys().filter(func(id: String) -> bool: return _tags[id].is_wanted())

## A short message; kind is "ok", "refused" or "info".
func toast(text: String, kind: String = "info") -> void:
	toasts.push(text, kind)

## Something was found or done for the first time. A great one is told large in the middle, the others small at the side.
func discovered(icon: String, caption: String, title: String, experience: int, great: bool) -> void:
	if great: cards.push(caption, title, Text.t("gain_long", [experience]), tokens.accent, "great")
	else: notes.push(icon, caption, title, experience)

func level_reached(new_level: int, store: int) -> void:
	gauge.grow()
	cards.push(Text.t("level_up"), Text.t("level_n", [new_level]), Text.t("level_store", [store]), tokens.mana, "level")

## What was told belongs to a moment that is gone (a load, a reset).
func forget_news() -> void:
	notes.clear()
	gains.clear()
	cards.clear()

## An action was refused: the gauge and the crosshair answer at once, the toast says why.
func refuse() -> void:
	gauge.flash()
	reticle.refuse()

func toggle_help() -> void:
	help.visible = not help.visible
	end_intro()

func toggle_debug() -> void:
	debug.visible = not debug.visible

func end_intro() -> void:
	_intro_left = minf(_intro_left, 0.6)

func _process(delta: float) -> void:
	if _intro_left <= 0.0: return
	_intro_left -= delta
	_intro.modulate.a = clampf(_intro_left / 0.6, 0.0, 1.0)
	_intro.visible = _intro_left > 0.0
