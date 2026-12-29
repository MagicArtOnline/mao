extends "res://shell/menu_page.gd"
## The game screen: one frame over the standing world for everything the player has and is. The sections are rows of pages.gd, each with a
## page of its own (page.gd). The frame draws the veil, the names of the sections and the line of keys; it knows nothing of what is on a page.
## Keys: Q and E (gamepad: shoulders) turn the section, Esc or a section's own key leads out.
const Controls = preload("res://scripts/controls.gd")
const Pages = preload("res://screens/pages.gd")
const Page = preload("res://screens/page.gd")
const ScreenTheme = preload("res://screens/screen_theme.gd")
const SectionTabs = preload("res://screens/section_tabs.gd")
const KeyLine = preload("res://screens/key_line.gd")
const VEIL = preload("res://screens/veil.gdshader")
## Units a page is laid out in at most; on a wider window the veil goes on and the page stays in the middle.
const WIDEST := 1360.0
const SIDE := 44.0
const TOP := 26
const OPEN_SECONDS := 0.18
const TURN_SECONDS := 0.16
const TURN_SHIFT := 22.0

signal section_shown(id: String)
## The player goes back to the world to do something there; then does it.
signal left_for(then: Callable)

var world: Node3D
var section := -1
## The pages made so far, by section.
var made := {}
var tabs: SectionTabs
var _over_menu: bool
var _asked: int
var _stage := Control.new()
var _keys: KeyLine
var _column: VBoxContainer
var _turn: Tween

func _init(ui_tokens, for_world: Node3D, first_section: String, over_menu: bool = false) -> void:
	super(ui_tokens)
	name = "game_screen"
	world = for_world
	_over_menu = over_menu
	_asked = Pages.index_of(first_section)
	var veil := ColorRect.new()
	veil.material = ShaderMaterial.new()
	veil.material.shader = VEIL
	veil.material.set_shader_parameter("ink", tokens.desk.darkened(0.45))
	fill(veil)
	_column = VBoxContainer.new()
	_column.theme = ScreenTheme.build(tokens)
	_column.add_theme_constant_override("separation", 14)
	add_child(_column)
	tabs = SectionTabs.new(tokens, Pages.ROWS)
	tabs.chosen.connect(turn_to)
	_column.add_child(tabs)
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_column.add_child(_stage)
	_keys = KeyLine.new(tokens)
	_column.add_child(_keys)

func _ready() -> void:
	resized.connect(_fit)
	_fit()
	turn_to(_asked)
	modulate.a = 0.0
	create_tween().set_ignore_time_scale(true).tween_property(self, "modulate:a", 1.0, OPEN_SECONDS)

func _fit() -> void:
	var width := minf(size.x - SIDE * 2.0, WIDEST)
	_column.position = Vector2((size.x - width) * 0.5, TOP)
	_column.size = Vector2(width, size.y - TOP - 16.0)

func page() -> Page:
	return made.get(section)

func turn_to(index: int) -> void:
	index = posmod(index, Pages.ROWS.size())
	if index == section: return
	var way := signf(index - section) if section >= 0 else 0.0
	if page() != null: page().hide()
	section = index
	if not made.has(index): _make(index)
	tabs.open(index)
	var now := page()
	now.show()
	now.shown()
	_say_keys()
	first = now.first if now.first != null else tabs.tabs[index]
	if section_shown.get_connections().size() > 0: section_shown.emit(Pages.ROWS[index].id)
	grab_first()
	if _turn != null: _turn.kill()
	now.modulate.a = 0.0
	now.position.x = TURN_SHIFT * way
	_turn = now.tween().set_parallel()
	_turn.tween_property(now, "modulate:a", 1.0, TURN_SECONDS)
	_turn.tween_property(now, "position:x", 0.0, TURN_SECONDS)

func _make(index: int) -> void:
	var fresh: Page = load(Pages.ROWS[index].page).new()
	fresh.name = Pages.ROWS[index].id
	fresh.tokens = tokens
	fresh.world = world
	made[index] = fresh
	_stage.add_child(fresh)
	fresh.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fresh.left_for.connect(func(then: Callable) -> void: left_for.emit(then))
	fresh.hints_changed.connect(_say_keys)
	fresh.build()

func _say_keys() -> void:
	_keys.show_keys(page().hints(), [{"key": Controls.label(Controls.RELEASE_CURSOR), "text": Text.t("hint_menu" if _over_menu else "hint_world")}])

func back() -> void:
	if page() != null and page().end_own(): return
	closed.emit()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or get_viewport().gui_get_focus_owner() is LineEdit: return
	var asked := Pages.asked_by(event)
	if asked != "":
		if Pages.index_of(asked) == section: closed.emit()
		else: turn_to(Pages.index_of(asked))
	elif _turns(event, Controls.SCREEN_PREVIOUS, JOY_BUTTON_LEFT_SHOULDER): turn_to(section - 1)
	elif _turns(event, Controls.SCREEN_NEXT, JOY_BUTTON_RIGHT_SHOULDER): turn_to(section + 1)
	else: return
	accept_event()

static func _turns(event: InputEvent, action: String, button: JoyButton) -> bool:
	return Controls.pressed(event, action) or (event is InputEventJoypadButton and event.pressed and event.button_index == button)
