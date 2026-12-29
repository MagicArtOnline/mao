extends SceneTree
## The game screen (screens/), headless and through the real shell: opening, turning and leaving, with keys, mouse and gamepad.
const ShellScene = preload("res://shell/shell.tscn")
const Shell = preload("res://shell/shell.gd")
const GameScreen = preload("res://screens/game_screen.gd")
const PauseScreen = preload("res://shell/pause_screen.gd")
const Pages = preload("res://screens/pages.gd")
const Icons = preload("res://ui/icons.gd")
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

func _table_section() -> void:
	var missing: Array = []
	for row in Pages.ROWS:
		if not Text.S.has("screen_" + row.id) or not Icons.has(row.icon) or not ResourceLoader.exists(row.page): missing.append(row.id)
	check(missing.is_empty(), "every section has a name, an icon and a page: missing " + str(missing))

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
