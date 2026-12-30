extends SceneTree
## The frame of the game (shell/), headless: boot to title, loading, game menu, leaving, settings, keys and window. What it looks like is
## for tools/screenshot; how a real mouse and a real window behave cannot be seen here, only what the shell asks of them.
const ShellScene = preload("res://shell/shell.tscn")
const Shell = preload("res://shell/shell.gd")
const Book = preload("res://shell/settings_book.gd")
const Keeper = preload("res://shell/window_keeper.gd")
const Quality = preload("res://shell/quality.gd")
const Question = preload("res://shell/question.gd")
const PauseScreen = preload("res://shell/pause_screen.gd")
const TitleScreen = preload("res://shell/title_screen.gd")
const Controls = preload("res://scripts/controls.gd")
const SaveFiles = preload("res://scripts/save_files.gd")
const Text = preload("res://scripts/workbench_text.gd")
const LOAD_LIMIT := 90000
const FILE := "user://test-settings.cfg"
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
	_settings_section()
	_keys_section()
	_window_section()
	await _title_section()
	await _load_section()
	await _pause_section()
	await _leave_section()
	await _again_section()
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

func _until_loaded() -> void:
	var began := Time.get_ticks_msec()
	while shell.state == Shell.State.LOADING and Time.get_ticks_msec() - began < LOAD_LIMIT: await process_frame

func _top() -> Node:
	return shell.pages.back() if not shell.pages.is_empty() else null

## Presses an answer of the open question by its text.
func _answer(key: String) -> void:
	for button in _top().find_children("*", "Button", true, false):
		if button.text == Text.t(key):
			button.pressed.emit()
			break
	await _frames(2)

func _settings_section() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	var book := Book.new(FILE)
	check(Book.ROWS.keys().all(func(id): return Book.ROWS[id].has("owner") or Book.fits(id, Book.ROWS[id].default)), "every default fits its own row")
	check(Book.ROWS.keys().all(func(id): return Text.S.has("set_" + id) and Text.S.has("set_%s_hint" % id)), "every setting has its words")
	check(book.set_value("fov", 90.0) and book.value("fov") == 90.0, "a value in range is taken")
	check(not book.set_value("fov", 400.0) and not book.set_value("fov", "wide") and not book.set_value("fov", NAN) and not book.set_value("window", "sideways") and book.value("fov") == 90.0, "a value that does not fit changes nothing")
	book.place.size = Vector2i(1300, 800)
	check(book.save() and Book.new(FILE).value("fov") == 90.0 and Book.new(FILE).place.size == Vector2i(1300, 800), "settings and the window's place come back from the file")
	var config := ConfigFile.new()
	config.load(FILE)
	config.set_value("settings", "brightness", 77.0)
	config.set_value("settings", "quality", 3)
	config.save(FILE)
	book = Book.new(FILE)
	check(book.value("brightness") == 1.0 and book.value("quality") == "high" and book.value("fov") == 90.0, "damaged values fall back alone, the others stay")
	config.set_value("file", "version", Book.VERSION + 1)
	config.save(FILE)
	book = Book.new(FILE)
	check(book.value("fov") == Book.ROWS.fov.default, "the file of a newer build is not read")
	book.save()
	check(FileAccess.file_exists("%s.v%d" % [FILE, Book.VERSION + 1]) and Book.new(FILE).value("fov") == Book.ROWS.fov.default, "and is kept beside the new one, not lost")
	check(Quality.PRESETS.keys() == Book.ROWS.quality.options.map(func(o): return o[0]), "every quality choice has its preset")

func _keys_section() -> void:
	Controls.install()
	var other := Controls.rebind(Controls.MOVE_FORWARD, {"key": KEY_O})
	check(other == "" and Controls.label(Controls.MOVE_FORWARD) == "O" and Controls.changed().keys() == [Controls.MOVE_FORWARD], "a free key is taken over and is the only change")
	other = Controls.rebind(Controls.MOVE_FORWARD, {"key": KEY_S})
	check(other == Controls.MOVE_BACK and Controls.binding(Controls.MOVE_BACK).key == KEY_O, "a taken key is swapped, so no action loses its key")
	check(Controls.rebind(Controls.RELEASE_CURSOR, {"key": KEY_P}) == "" and Controls.binding(Controls.RELEASE_CURSOR).key == KEY_ESCAPE, "Esc cannot be moved")
	Controls.rebind(Controls.JUMP, {"key": KEY_ESCAPE})
	check(Controls.binding(Controls.JUMP).key == KEY_SPACE, "and nothing can be moved onto Esc")
	Controls.rebind(Controls.JUMP, {"key": KEY_J, "shift": true})
	check(Controls.binding(Controls.JUMP) == {"key": KEY_J, "shift": true} and Controls.label(Controls.JUMP) == "Shift+J", "a combination keeps its modifier")
	var book := Book.new(FILE)
	book.save()
	Controls.reset_keys()
	check(Controls.changed().is_empty(), "defaults bring every key back")
	Book.new(FILE)
	check(Controls.binding(Controls.JUMP).key == KEY_J and Controls.binding(Controls.MOVE_FORWARD).key == KEY_S, "the player's keys come back from the settings file")
	Controls.restore({Controls.JUMP: {"key": KEY_W}, "nonsense": 4})
	check(Controls.changed().is_empty(), "stored keys that collide are not used")

func _window_section() -> void:
	var two := [Rect2i(0, 0, 1920, 1040), Rect2i(1920, 0, 2560, 1400)]
	var kept := {"size": Vector2i(1200, 700), "position": Vector2i(2100, 90), "screen": 1, "maximized": false}
	check(Keeper.recover(kept, two, 0).position == Vector2i(2100, 90), "a window comes back where it was")
	var spot := Keeper.recover(kept, two.slice(0, 1), 0)
	check(spot.screen == 0 and two[0].encloses(Rect2i(spot.position, spot.size)), "a window whose screen is gone comes to one that is there")
	spot = Keeper.recover({"size": Vector2i(9000, 20), "position": Vector2i(-5000, 4000), "screen": 0}, two, 0)
	check(two[0].encloses(Rect2i(spot.position, spot.size)) and spot.size.y >= Keeper.SMALLEST.y, "a place outside every screen and a mad size are put right")
	check(two[0].encloses(Rect2i(Keeper.recover({}, two, 0).position, Keeper.recover({}, two, 0).size)), "a first window fits on the screen")
	var fits := true
	var sharp := true
	for size in [Vector2(960, 540), Vector2(1280, 720), Vector2(1366, 768), Vector2(1024, 768), Vector2(1920, 1080), Vector2(1920, 1200), Vector2(2560, 1080), Vector2(3440, 1440), Vector2(3840, 2160)]:
		for scale in [0.8, 1.0, 1.6]:
			var total: float = Keeper.factor(size, scale, Keeper.ROOM) * minf(size.x / Keeper.DESIGN.x, size.y / Keeper.DESIGN.y)
			fits = fits and size.x / total >= Keeper.ROOM.x - 0.01 and size.y / total >= Keeper.ROOM.y - 0.01
			sharp = sharp and (scale < 1.0 or total >= Keeper.READABLE - 0.001)
	check(fits, "every menu has room at every size, shape and interface scale")
	check(sharp, "text is never smaller than drawn unless the player asks for it")

func _title_section() -> void:
	shell = ShellScene.instantiate()
	root.add_child(shell)
	await _frames(3)
	check(shell.state == Shell.State.TITLE and _top() is TitleScreen and shell.world == null, "the game starts at the title, without a world")
	check(not _top().entries.has("menu_continue"), "without a save there is no Continue")
	check(root.gui_get_focus_owner() == _top().entries.menu_new, "the keyboard starts on the first entry")
	await _key(KEY_ESCAPE)
	check(_top() is TitleScreen, "Esc does not leave the title")
	_top().entries.menu_settings.grab_focus()
	await _key(KEY_ENTER)
	var rows: Dictionary = _top().rows
	check(rows.keys() == Book.on_page("picture") and root.gui_get_focus_owner() != null, "the settings show the rows of their table")
	rows.frame_limit.control.item_selected.emit(2)
	check(Engine.max_fps == 60, "a setting takes effect at once")
	_top().book.set_value("volume_world", 0.0)
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("World")), "the sound settings too")
	_top().book.reset("sound")
	_top().book.reset("picture")
	check(Engine.max_fps == 0, "and the defaults do too")
	await _key(KEY_ESCAPE)
	check(_top() is TitleScreen and root.gui_get_focus_owner() == _top().entries.menu_settings, "Esc goes back, to the entry it came from")
	_top().entries.menu_credits.pressed.emit()
	await _frames(2)
	check(_top().find_children("*", "TextEdit", true, false)[0].text == Engine.get_license_text(), "the licences page carries the engine's notice")
	_top().first.grab_focus()
	await _key(KEY_TAB)
	check(root.gui_get_focus_owner() != _top().first, "Tab leads out of the long licence text")
	_top().back()
	await _frames(2)
	_top().entries.menu_controls.pressed.emit()
	await _frames(2)
	var page: Node = _top()
	page.wait_for(Controls.JUMP)
	await _key(KEY_ESCAPE)
	check(page == _top() and page.waiting == "" and Controls.binding(Controls.JUMP).key == KEY_SPACE, "Esc while a key is awaited keeps the old key and the page")
	page.wait_for(Controls.JUMP)
	await _key(KEY_K)
	check(Controls.binding(Controls.JUMP).key == KEY_K and page.keys[Controls.JUMP].text == "K", "the next key pressed is the new one")
	Controls.reset_keys()
	page.back()
	await _frames(2)

func _load_section() -> void:
	var told: Array = []
	_top().entries.menu_new.pressed.emit()
	check(shell.state == Shell.State.LOADING and shell.loading.is_inside_tree() and not shell.mouse_held, "New world shows the loading screen, the mouse stays free")
	shell._loader.progress.connect(func(share: float, step: String) -> void: told.append([share, step]))
	await _until_loaded()
	check(shell.state == Shell.State.PLAYING and shell.mouse_held and not paused, "then the player plays and the mouse is held")
	var forward := true
	for i in range(1, told.size()): forward = forward and told[i][0] >= told[i - 1][0] - 0.0001
	check(forward and absf(told.back()[0] - 1.0) < 0.001, "the bar only goes forward and ends full")
	check(told.map(func(t): return t[1]).has("load_warm") and not shell.world.open_land.hold(shell.world.player, shell.world.camera) and shell.world.open_land.stream.Arrived() >= 0.1, "the spells were warmed up and the land around the player is there")
	await _frames(3)
	check(shell.world.model.beat() < 30 and shell.world.fx.blaze.lit() == 0 and not shell.world.unsaved, "the warm-up left nothing behind")
	check(shell.world.objects.keys().all(func(id): return shell.world.objects[id].is_inside_tree()) and shell.world.player.global_position.distance_to(shell.world.START.origin) < 1.0, "the player stands at the start")

func _pause_section() -> void:
	var world: Node = shell.world
	await _key(KEY_F1)
	check(world.hud.help.visible, "F1 opens the help page")
	await _key(KEY_ESCAPE)
	check(not world.hud.help.visible and shell.state == Shell.State.PLAYING, "Esc closes what is open before it opens the menu")
	await _key(KEY_TAB)
	check(world.workbench.is_open, "Tab opens the workbench")
	await _key(KEY_ESCAPE)
	check(not world.workbench.is_open and shell.state == Shell.State.PLAYING, "Esc closes the workbench first too")
	await _key(KEY_ESCAPE)
	check(shell.state == Shell.State.PAUSED and _top() is PauseScreen and paused and not shell.mouse_held, "then Esc opens the menu, frees the mouse and stops the world")
	var stone: RigidBody3D = world.objects.values()[0]
	var at := stone.position
	var clock: float = world.fx.clock
	world.player.velocity = Vector3(3, 0, 0)
	var player_at: Vector3 = world.player.position
	for i in 20: await physics_frame
	check(stone.position == at and world.player.position == player_at and world.fx.clock == clock and Engine.time_scale == 0.0, "nothing in the world moves while the menu is open")
	world.player.velocity = Vector3.ZERO
	check(_top().entries.menu_load.disabled, "nothing to load yet")
	_top().entries.menu_settings.pressed.emit()
	await _frames(2)
	shell.book.set_value("fov", 90.0)
	shell.book.set_value("mouse_speed", 2.0)
	shell.book.set_value("invert_y", true)
	shell.book.set_value("quality", "low")
	var environment := Quality.environment_of(world)
	check(is_equal_approx(world.camera.fov, 90.0) and world.mouse_turn.is_equal_approx(Vector2(2, -2) * world.MOUSE_TURN) and not environment.ssao_enabled and world.open_land.stream.Reach == 900.0, "settings reach the running world")
	shell.book.set_value("quality", "high")
	check(world.open_land.stream.Reach == 1900.0, "high is the picture as the look makes it")
	shell.book.reset("view")
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)
	check(shell.state == Shell.State.PLAYING and not paused and Engine.time_scale == 1.0 and shell.mouse_held, "Esc in the menu goes on with the game")
	shell.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(shell.state == Shell.State.PAUSED and not shell.mouse_held and Engine.max_fps == shell.Apply.AWAY_FPS, "leaving the window pauses and frees the mouse")
	shell.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await _frames(2)
	check(shell.state == Shell.State.PAUSED and not shell.mouse_held, "coming back does not grab the mouse")
	Input.action_press(Controls.JUMP)
	_top().entries.menu_resume.pressed.emit()
	check(shell.state == Shell.State.PLAYING and not world.cast_requested and not Input.is_action_pressed(Controls.JUMP), "resuming casts nothing and forgets held keys")
	await _frames(2)
	var said: Array = []
	var hear := func(sound: String, _placed: bool) -> void: said.append(sound)
	# the menu has only just been heard, and no sound starts twice in one moment
	await create_timer(0.1).timeout
	shell.sounds.voices.started.connect(hear)
	shell.open_screen("")
	await _frames(3)
	check(said == ["ui_open"], "the game screen opens with one sound %s" % [said])
	said.clear()
	_top().turn_to(_top().section + 1)
	await _frames(3)
	check(said == ["ui_page"], "and turning to another page is heard as a page %s" % [said])
	shell.resume()
	# until the sounds before it have died away
	await create_timer(1.0).timeout
	said.clear()
	shell.open_screen("bag")
	await _frames(3)
	check(said == ["bag_open"], "the bag's own key is heard as the bag %s" % [said])
	shell.sounds.voices.started.disconnect(hear)
	shell.resume()
	await _frames(2)

func _leave_section() -> void:
	var world: Node = shell.world
	world._apply_cast("amber", true, Vector3.FORWARD)
	check(world.unsaved, "a cast is an unsaved change")
	shell.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await _frames(2)
	check(_top() is Question and shell.world == world and not shell._leaving, "closing the window asks before anything is lost")
	shell.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await _frames(1)
	check(shell.pages.size() == 2, "and asks only once")
	await _key(KEY_ESCAPE)
	check(_top() is PauseScreen and shell.world == world, "Esc is no")
	_top().entries.menu_to_title.pressed.emit()
	await _frames(2)
	await _answer("answer_save_leave")
	check(shell.state == Shell.State.TITLE and SaveFiles.exists() and _top().entries.has("menu_continue"), "save and leave writes the world and Continue appears")
	check(not is_instance_valid(world) and not paused and Engine.time_scale == 1.0, "the world is gone and time runs")

## The same several times over, with the closed scenery, which is quicker.
func _again_section() -> void:
	shell.book.set_value("land", "closed")
	var nodes: Array = []
	var orphans: Array = []
	for i in 3:
		shell.start(i > 0)
		await _until_loaded()
		if i == 1: check(shell.world.model.target("amber").temperature > 20 and not shell.world.unsaved, "Continue brings the saved world back")
		if i == 0: check(shell.state == Shell.State.PLAYING and shell.world.open_land == null, "the closed land is taken at the next start")
		await _frames(5)
		shell.open_pause()
		await _frames(2)
		_top().entries.menu_to_title.pressed.emit()
		await create_timer(0.5).timeout # the loading screen has faded out by then
		await _frames(3)
		nodes.append(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		orphans.append(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(nodes[0] == nodes[1] and nodes[1] == nodes[2] and orphans[0] == orphans[2], "start, title, start again leaves nothing behind (%s, orphans %s)" % [nodes, orphans])
	var file := FileAccess.open(SaveFiles.WORLD, FileAccess.WRITE)
	file.store_string("this is no save")
	file.close()
	var before := FileAccess.get_md5(SaveFiles.WORLD)
	shell.start(true)
	await _until_loaded()
	await _frames(2)
	check(shell.state == Shell.State.TITLE and _top() is Question and shell.world == null, "a damaged save leads back to the title with the reason")
	check(FileAccess.get_md5(SaveFiles.WORLD) == before, "and is not written over")
	await _key(KEY_ESCAPE)
	shell.start(false)
	shell.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _until_loaded()
	check(shell.state == Shell.State.PAUSED and not shell.mouse_held, "a player who looked elsewhere while it loaded finds the game paused")
