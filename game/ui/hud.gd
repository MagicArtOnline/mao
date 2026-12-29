extends Control
## The HUD over the world, assembled from the small controls in this folder and drawn from a look's tokens. It shows what it
## is handed and nothing else: it reads no model, keeps no game state and decides no rule. The lab (scripts/lab.gd) tells it
## the state, what is aimed at and what happened.
const BreathGuide = preload("res://ui/breath_guide.gd")
const Controls = preload("res://scripts/controls.gd")
const Text = preload("res://scripts/workbench_text.gd")
const Icons = preload("res://ui/icons.gd")
const ThemeBuilder = preload("res://ui/theme_builder.gd")
const DebugOverlay = preload("res://ui/debug_overlay.gd")
const HelpPanel = preload("res://ui/help_panel.gd")
const InspectPanel = preload("res://ui/inspect_panel.gd")
const KeyPrompts = preload("res://ui/key_prompts.gd")
const ManaGauge = preload("res://ui/mana_gauge.gd")
const NameTag = preload("res://ui/name_tag.gd")
const Reticle = preload("res://ui/reticle.gd")
const SpellSlot = preload("res://ui/spell_slot.gd")
const GainNotes = preload("res://ui/gain_notes.gd")
const ToolRow = preload("res://ui/tool_row.gd")
const ToolWheel = preload("res://ui/tool_wheel.gd")
const ToastStack = preload("res://ui/toast_stack.gd")
## Icon, name and key of the slots, in the order of the lab's slot numbers.
const SLOTS := [["heat", "action_heat", Controls.RECIPE_HEAT], ["push", "action_push", Controls.RECIPE_PUSH], ["both", "action_both", Controls.RECIPE_BOTH], ["dig", "action_cut", Controls.TOOL_CUT], ["fill", "action_fill", Controls.TOOL_FILL]]
const INTRO_SECONDS := 10.0
## How far the slots step back while the player sits.
const SEATED_FADE := 0.75
const PROMPT_ASIDE := 175.0

var tokens
var gauge: ManaGauge
var slots: Array = []
var toasts: ToastStack
var reticle: Reticle
var prompts: KeyPrompts
var breath_guide: BreathGuide
var help: HelpPanel
var debug: DebugOverlay
var inspect_panel: InspectPanel
var material_chip: PanelContainer
## Bottom right: the tool in the hand and the quick things.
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
	_build_cluster()
	_intro = KeyPrompts.new(tokens)
	_pin(_intro, Control.PRESET_BOTTOM_RIGHT, Vector2(-30, -118))
	tools = ToolRow.new(tokens)
	_pin(tools, Control.PRESET_BOTTOM_RIGHT, Vector2(-30, -41))
	gains = GainNotes.new(tokens)
	add_child(gains)
	gains.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	gains.offset_left = 30
	gains.offset_top = -40
	gains.offset_bottom = 220
	wheel = ToolWheel.new(tokens)
	add_child(wheel)
	wheel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
	_intro.show_prompts([{"key": Controls.label(Controls.SCREEN_BAG), "text": Text.t("screen_bag")}, {"key": Controls.label(Controls.HELP), "text": Text.t("help_title")}, {"key": Controls.label(Controls.WORKBENCH_OPEN), "text": Text.t("workbench")}])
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
	control.grow_horizontal = Control.GROW_DIRECTION_BEGIN if preset == Control.PRESET_BOTTOM_RIGHT else Control.GROW_DIRECTION_BOTH
	control.grow_vertical = Control.GROW_DIRECTION_BEGIN if preset == Control.PRESET_BOTTOM_RIGHT else Control.GROW_DIRECTION_BOTH
	control.offset_left = offset.x
	control.offset_right = offset.x
	control.offset_top = offset.y
	control.offset_bottom = offset.y

## Bottom centre: messages, the mana gauge, then the slots; the material count hangs off the right end of the slots.
func _build_cluster() -> void:
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_bottom", 30)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.alignment = BoxContainer.ALIGNMENT_END
	stack.add_theme_constant_override("separation", 9)
	margin.add_child(stack)
	toasts = ToastStack.new(tokens)
	stack.add_child(toasts)
	gauge = ManaGauge.new(tokens)
	gauge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	stack.add_child(gauge)
	_slot_row = HBoxContainer.new()
	_slot_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slot_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_slot_row.add_theme_constant_override("separation", 9)
	stack.add_child(_slot_row)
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
	icon.texture = preload("res://ui/item_pictures.gd").of("earth")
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
	margin.resized.connect(_place_chip)

func _place_chip() -> void:
	var row := _slot_row.get_global_rect()
	material_chip.position = Vector2(row.end.x + 14, row.position.y + (row.size.y - material_chip.size.y) / 2.0) - global_position

## state: {mana, max_mana, slot (-1 none), available: [bool per slot], material: int, or -1 when it does not apply now, things: see
## tool_row.gd}.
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
	for row in [_slot_row, tools]: row.modulate.a = 1.0 - SEATED_FADE * shown

## Marks the place where something stands in the way of the character's hand, a point in the world; Vector3.INF for no mark.
func set_block(place: Vector3, camera: Camera3D) -> void:
	var seen := place.is_finite() and not camera.is_position_behind(place)
	reticle.set_block(camera.unproject_position(place) - get_viewport_rect().size * 0.5 if seen else Vector2.INF)

## In third person the strip of keys stands beside the character, not over it. side: 1 the camera looks over the right shoulder, -1 the left, 0 first person.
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
	for control in [reticle, prompts, _tag_layer, breath_guide]: control.modulate.a = 1.0 - amount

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
