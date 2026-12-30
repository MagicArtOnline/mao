extends Node
## The sounds of the menus and pages. It finds the buttons by itself: whatever button or slider appears under the node it watches is heard.
## Several things often happen in one frame (a press that opens a page that takes the focus); only the most telling one sounds.
const Voices = preload("res://sound/voices.gd")
const RANKS := ["", "ui_hover", "ui_press", "ui_page", "ui_close", "ui_open", "bag_open", "ui_save", "ui_error"]
## The clearing at dusk behind the title.
const TITLE := {"title_wind": {"sound": "wind_low", "level": 0.6}, "title_insects": {"sound": "insects", "level": 0.6}, "title_fire": {"sound": "camp_fire", "level": 0.35}}

var voices := Voices.new(0, 6)
var _root: Node
var _wanted := ""

func _init(root: Node) -> void:
	name = "interface_sounds"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = root
	add_child(voices)

func _enter_tree() -> void:
	get_tree().node_added.connect(_meet)

func _exit_tree() -> void:
	get_tree().node_added.disconnect(_meet)

func say(sound: String) -> void:
	if RANKS.find(sound) > RANKS.find(_wanted): _wanted = sound

func title(on: bool) -> void:
	voices.hold("title", TITLE if on else {})

## The pages a world has of its own, and what it says about saving.
func adopt(world: Node) -> void:
	world.workbench.opened.connect(say.bind("ui_open"))
	world.workbench.closed.connect(say.bind("ui_close"))
	var help: Control = world.hud.help
	help.visibility_changed.connect(func() -> void: say("ui_open" if help.visible else "ui_close"))
	# with the words, not with the deed: a second card waits until the first has gone
	world.hud.notes.came.connect(voices.play_flat.bind("news_small"))
	world.hud.cards.came.connect(func(what: String) -> void: voices.play_flat("news_" + what))
	world.sound.told.connect(func(what: String) -> void: say("ui_error" if what == "refused_io" else "ui_save"))

func _process(_delta: float) -> void:
	if _wanted != "": voices.play_flat(_wanted)
	_wanted = ""

func _meet(node: Node) -> void:
	if not (node is BaseButton or node is Slider) or not _root.is_ancestor_of(node): return
	node.mouse_entered.connect(_pass_over.bind(node))
	node.focus_entered.connect(_pass_over.bind(node))
	if node is BaseButton: node.pressed.connect(say.bind("ui_press"))
	else: node.value_changed.connect(func(_to: float) -> void: say("ui_hover"))

func _pass_over(control: Control) -> void:
	if not (control is BaseButton and control.disabled): say("ui_hover")
