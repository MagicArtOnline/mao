extends SceneTree
## The game screen (screens/), headless and through the real shell: opening, turning and leaving, with keys, mouse and gamepad.
const ShellScene = preload("res://shell/shell.tscn")
const Shell = preload("res://shell/shell.gd")
const GameScreen = preload("res://screens/game_screen.gd")
const PauseScreen = preload("res://shell/pause_screen.gd")
const Pages = preload("res://screens/pages.gd")
const Icons = preload("res://ui/icons.gd")
const Places = preload("res://scripts/mana_places.gd")
const Findings = preload("res://scripts/findings.gd")
const Text = preload("res://scripts/workbench_text.gd")
const LOAD_LIMIT := 90000
var checks := 0
var failures := 0
var shell: Shell

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_table_section()
	ProjectSettings.set_setting("mao/land/name", "closed")
	shell = ShellScene.instantiate()
	root.add_child(shell)
	await _frames(2)
	shell.start(false)
	var began := Time.get_ticks_msec()
	while shell.state != Shell.State.PLAYING and Time.get_ticks_msec() - began < LOAD_LIMIT: await process_frame
	await _learning_section()
	await _page_section()
	await _frame_section()
	shell.queue_free()
	await _frames(3)
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)

func _frames(n: int) -> void:
	for i in n: await process_frame

func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event)
	await _frames(2)

func _pad(button: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		root.push_input(event)
	await _frames(2)

func _top() -> Node:
	return shell.pages.back() if not shell.pages.is_empty() else null

func _section() -> String:
	return Pages.ROWS[_top().section].id if _top() is GameScreen else ""

func _deed_names() -> Array:
	return shell.world.model.deeds().map(func(d: Dictionary) -> String: return d.kind + ":" + d.subject)

func _learning_section() -> void:
	var world := shell.world
	var hud = world.hud
	check(world.model.growth().level == 1 and _deed_names().is_empty(), "a new game begins at level 1 with nothing learned, whatever the loading screen has drawn")
	world._apply_cast("amber", false, Vector3.FORWARD)
	check(_deed_names().is_empty(), "a refused cast teaches nothing")
	world._apply_cast("amber", true, Vector3.FORWARD)
	check(_deed_names() == ["heat:stone"] and hud.notes.get_child_count() == 1 and hud.level.share > 0.0, "the first heated stone is learned, noted at the side and moves the ring")
	world._apply_cast("slate", true, Vector3.FORWARD)
	check(world.model.deeds()[0].count == 2 and hud.notes.get_child_count() == 1, "a second stone counts, but is no news")
	world.last_target = "crate"
	world.last_contact = true
	world._look_closely()
	world.inspect.drop()
	check("read:wood" in _deed_names(), "feeling the warmth of wood is learned")
	world.player.global_position = Vector3(-8.0, 1.2, 12.0)
	for i in 20: await physics_frame
	check("place:roots" in _deed_names() and _deed_names().count("place:roots") == 1, "coming to the old roots finds the strong place")
	var growth: Dictionary = world.model.growth()
	check(growth.level > 1 and hud.gauge.max_mana == world.model.capacity() and world.model.capacity() == growth.first_store + growth.by_level, "a new level makes the store larger, and the gauge shows it")
	check(hud.cards.title() != "" or not hud.cards.waiting.is_empty(), "the place and the level are told large")
	check(world.unsaved, "what was learned is worth saving")
	var deeds: Array = world.model.deeds()
	check(world._save() and world._capture_state().model.version == 7, "it is saved")
	world._reset()
	check(world.model.growth().level == 1 and hud.level.level == 1 and hud.cards.waiting.is_empty() and hud.notes.get_child_count() == 0, "a reset begins again at level 1 and takes back the news")
	check(world._load() and world.model.deeds() == deeds and hud.level.level == growth.level and hud.gauge.max_mana == world.model.capacity(), "a load brings back every deed, the level and the store")
	var old: Dictionary = world._capture_state()
	old.model.erase("growth")
	old.model.version = 6 if old.model.has("absorption") else 5
	old.model.mana = 50
	check(world._restore_state(old) and world.model.growth().level == 1, "a save from before the levels opens at level 1")
	old.model.growth = {"deeds": {"heat:stone": {"count": 1, "when": "yesterday", "where": ""}}}
	check(not world._restore_state(old), "a damaged growth block is refused")
	world._reset()

func _page_section() -> void:
	var world := shell.world
	shell.open_screen("character")
	await _frames(3)
	var page: Control = _top().made.values()[0]
	var words := _words(page)
	check(str(world.model.growth().level) in words and "Nothing yet." in words, "the character page tells the level, and says so when nothing is learned")
	check(page.stage.find_children("*", "MeshInstance3D", true, false).size() > 1 and page.stage._view.own_world_3d, "the figure stands in a world of its own")
	var part: MeshInstance3D = page.stage.find_children("*", "Skeleton3D", true, false)[0].find_children("*", "MeshInstance3D", true, false)[0]
	check(part.get_surface_override_material(0) != part.mesh.surface_get_material(0), "with materials of its own, so the world's fading does not reach it")
	var before: float = page.stage.turn
	page.stage.grab_focus()
	Input.action_press("ui_right")
	await _frames(12)
	Input.action_release("ui_right")
	check(page.stage.turn > before, "the arrow keys turn it while the world stands still")
	var bones: Skeleton3D = page.stage.find_children("*", "Skeleton3D", true, false)[0]
	var hem := bones.find_bone("cape_arm_side_2")
	check(hem >= 0 and bones.get_bone_pose_rotation(hem).angle_to(bones.get_bone_rest(hem).basis.get_rotation_quaternion()) > 0.01, "his mantle hangs there too, and does not stand as it was made")
	shell.resume()
	world.learning.did("heat", "stone")
	shell.open_screen("character")
	await _frames(2)
	words = _words(_top())
	check(Findings.title("heat", "stone") in words and str(int(Time.get_date_dict_from_system().year)) in words, "what was learned stands in the list with its day")
	_top().turn_to(Pages.index_of("spells"))
	await _frames(2)
	var spells: Control = _top().made.values()[1]
	check(Text.t("spells_none") in _words(spells) and Text.t("spell_cost", [world.model.cost_of("heat")]) in _words(spells), "the page of spells shows the price of heat and that nothing is built yet")
	spells.find_child("push", true, false).grab_focus()
	await _frames(2)
	spells.find_child("spell_choose", true, false).pressed.emit()
	await _frames(2)
	check(shell.state == Shell.State.PLAYING and world.recipe == ["push"], "taking up a recipe leads back to the world with it in the hand")
	shell.open_screen("spells")
	_top().made.values()[0].find_child("keep-warm", true, false).grab_focus()
	await _frames(2)
	_top().find_child("spell_open", true, false).pressed.emit()
	await _frames(2)
	check(world.workbench.is_open and world.workbench.editor.state().nodes.size() > 5, "a worked example opens on the workbench")
	world.workbench.close()
	shell.open_screen("spells")
	await _frames(2)
	check(_top().find_child("bench", true, false) != null, "and is listed among the player's own from then on")
	shell.resume()
	world._reset()

## Everything the page says, in one string.
func _words(page: Node) -> String:
	return "\n".join(page.find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return l.is_visible_in_tree()).map(func(l: Label) -> String: return l.text))

func _table_section() -> void:
	var missing: Array = []
	for row in Pages.ROWS:
		if not Text.S.has("screen_" + row.id) or not Icons.has(row.icon) or not ResourceLoader.exists(row.page): missing.append(row.id)
	check(missing.is_empty(), "every section has a name, an icon and a page: missing " + str(missing))
	missing = []
	for kind in Findings.ICONS:
		if not Icons.has(Findings.ICONS[kind]) or not Text.S.has("found_" + kind) or not Text.S.has("deed_" + kind): missing.append(kind)
	for subject in ["stone", "wood", "metal", "clay", "cloth", "cut", "fill", "open", "station", "hills", "swamp", "ridge", "glass"] + Places.ROWS.keys():
		if not Text.S.has("subject_" + subject): missing.append(subject)
	check(missing.is_empty(), "every deed has a picture and words, every subject a name: missing " + str(missing))

func _frame_section() -> void:
	await _key(KEY_I)
	check(_section() == "character" and shell.state == Shell.State.PAUSED and Engine.time_scale == 0.0, "I opens the screen at Character and the world stands")
	check(not shell.world.hud.visible, "the display in play is away meanwhile")
	check(root.gui_get_focus_owner() != null, "the keyboard and the gamepad have a place to start")
	await _key(KEY_E)
	check(_section() == Pages.ROWS[1].id, "E turns to the section on the right")
	for i in Pages.ROWS.size() - 1: await _key(KEY_E)
	check(_section() == Pages.ROWS[0].id, "and round to the first after the last")
	await _pad(JOY_BUTTON_LEFT_SHOULDER)
	check(_section() == Pages.ROWS[-1].id, "the left shoulder button turns back")
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	check(_section() == Pages.ROWS[0].id, "the right one forward")
	var screen: GameScreen = _top()
	screen.tabs.tabs[Pages.index_of("spells")].pressed.emit()
	check(_section() == "spells" and screen.made.values().filter(func(p: Control) -> bool: return p.visible).size() == 1, "a click on a name opens it, and one page shows at a time")
	await _key(KEY_I)
	check(_section() == "character", "another section's key goes there")
	await _key(KEY_I)
	check(shell.state == Shell.State.PLAYING and shell.pages.is_empty() and Engine.time_scale == 1.0 and shell.world.hud.visible, "the open section's own key leads back to the world")
	await _key(KEY_B)
	check(_section() == "bag" and root.gui_get_focus_owner() == _top().page().cells[0], "B opens it at the bag, at the first thing")
	await _key(KEY_G)
	await _frames(2)
	check(shell.state == Shell.State.PLAYING and shell.world.model.belongings.count("spade") == 0, "and the key that puts a thing down leads back to the world and does it there")
	await _key(KEY_K)
	check(_section() == "spells", "K opens the screen at Spells")
	await _key(KEY_ESCAPE)
	check(shell.state == Shell.State.PLAYING, "Esc leads back to the world")
	await _key(KEY_ESCAPE)
	check(_top() is PauseScreen, "Esc in the world still opens the game menu")
	shell.open_screen("")
	await _frames(2)
	check(_section() == "spells" and shell.pages.size() == 2, "from the menu the screen opens at the section that was open last")
	await _key(KEY_ESCAPE)
	check(_top() is PauseScreen and _top().visible and shell.state == Shell.State.PAUSED, "and Esc leads back to the menu, not past it")
	shell.open_screen("character")
	_top().left_for.emit(shell.world.workbench.open)
	await _frames(2)
	check(shell.state == Shell.State.PLAYING and shell.world.workbench.is_open, "a page can leave for something in the world, which opens after the screen is gone")
	await _key(KEY_I)
	check(shell.state == Shell.State.PLAYING, "no screen opens over the workbench")
	shell.world.workbench.close()
