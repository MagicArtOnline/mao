extends Node
## The frame of the game: title, loading, play, game menu, leaving. It alone decides which of these the player is in, starts and frees the
## world, stops its time (set_paused), holds and frees the mouse, and lets nobody leave with unsaved changes unasked.
## Command line, after "--": --play goes straight into a new world, --continue into the saved one.
const Text = preload("res://scripts/workbench_text.gd")
const Controls = preload("res://scripts/controls.gd")
const SaveFiles = preload("res://scripts/save_files.gd")
const LookRegistry = preload("res://look/look_registry.gd")
const Book = preload("res://shell/settings_book.gd")
const Apply = preload("res://shell/settings_apply.gd")
const Keeper = preload("res://shell/window_keeper.gd")
const Loader = preload("res://shell/world_loader.gd")
const MenuTheme = preload("res://shell/menu_theme.gd")
const MenuPage = preload("res://shell/menu_page.gd")
const TitleScreen = preload("res://shell/title_screen.gd")
const PauseScreen = preload("res://shell/pause_screen.gd")
const LoadingScreen = preload("res://shell/loading_screen.gd")
const SettingsPage = preload("res://shell/settings_page.gd")
const ControlsPage = preload("res://shell/controls_page.gd")
const CreditsPage = preload("res://shell/credits_page.gd")
const GameScreen = preload("res://screens/game_screen.gd")
const Question = preload("res://shell/question.gd")
const Buses = preload("res://sound/buses.gd")
const InterfaceSounds = preload("res://sound/interface_sounds.gd")
enum State {TITLE, LOADING, PLAYING, PAUSED}
## Above everything a world draws (its workbench is on 20).
const MENU_LAYER := 50
const LOADING_LAYER := 100
const FADE := 0.35

var state := State.TITLE
var world: Node3D
var book: Book
var keeper: Keeper
var apply: Apply
var sounds := InterfaceSounds.new(self)
## The open pages, the topmost last.
var pages: Array[MenuPage] = []
var loading: LoadingScreen
## Whether the mouse should be held now. The headless display has no mouse to hold, so this is what a test can ask.
var mouse_held := false
var _tokens
var _theme: Theme
var _menus := CanvasLayer.new()
var _over := CanvasLayer.new()
var _loader: Loader
## What had the keyboard before each open page.
var _focus_before: Array[Control] = []
var _tip := 0
## The section of the game screen that was open last.
var _section := ""
var _leaving := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().auto_accept_quit = false
	Controls.install()
	_tokens = LookRegistry.create().ui_tokens()
	_theme = MenuTheme.build(_tokens)
	_menus.layer = MENU_LAYER
	_over.layer = LOADING_LAYER
	add_child(sounds)
	add_child(_menus)
	add_child(_over)
	book = Book.new()
	keeper = Keeper.new(get_window(), book.place)
	apply = Apply.new(book, keeper)
	var asked := OS.get_cmdline_user_args()
	if "--play" in asked: start(false)
	elif "--continue" in asked and SaveFiles.exists(): start(true)
	else: show_title()

func _exit_tree() -> void:
	set_paused(false)
	Engine.max_fps = 0
	# everything below this node has left and fallen silent by now
	Buses.settle()

# ------------------------------------------------------------------ the world: start, stop, stand still

func start(resume: bool) -> void:
	if state == State.LOADING: return
	_close_pages()
	_end_world()
	state = State.LOADING
	if Book.available("land"): ProjectSettings.set_setting("mao/land/name", book.value("land"))
	loading = LoadingScreen.new(_tokens, _tip)
	_tip += 1
	loading.theme = _theme
	_over.add_child(loading)
	_loader = Loader.new()
	add_child(_loader)
	_loader.progress.connect(loading.show_progress)
	_loader.finished.connect(_on_loaded)
	_loader.start(self, resume, _adopt)

## Between building and showing: the settings are in place before the first frame is drawn.
func _adopt(made: Node3D) -> void:
	world = made
	apply.adopt(world)
	sounds.adopt(world)
	world.learning.awake = true
	world.menu_wanted.connect(open_pause)
	world.screen_wanted.connect(open_screen)
	_watch_guests()

func _on_loaded(made: Node3D, refused: String) -> void:
	_loader.queue_free()
	_loader = null
	if made == null or refused != "":
		loading.queue_free()
		_end_world()
		show_title()
		if made == null: ask("ask_no_world", Text.t("ask_no_world_words"), [])
		else: ask("ask_no_load", Text.t("ask_no_load_words", [Text.reason(refused)]), [])
		return
	_fade_out(loading)
	sounds.title(false)
	state = State.PLAYING
	if apply.away: open_pause()
	else: _play_on()

func _fade_out(screen: Control) -> void:
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tween := screen.create_tween()
	tween.tween_property(screen, "modulate:a", 0.0, FADE)
	tween.tween_callback(screen.queue_free)

## The one place that stops and starts the world's time. The tree's pause stops every script and the physics of the world; shaders keep
## moving through a pause, so the engine's clock is stopped with it.
func set_paused(on: bool) -> void:
	get_tree().paused = on
	Engine.time_scale = 0.0 if on else 1.0

func _play_on() -> void:
	state = State.PLAYING
	Controls.let_go()
	world.hud.show()
	world.set_process_input(true)
	set_paused(false)
	hold_mouse(not world.workbench.is_open)

func _end_world() -> void:
	set_paused(false)
	hold_mouse(false)
	if world == null: return
	apply.release()
	keeper.guests.clear()
	world.queue_free()
	world = null

func hold_mouse(on: bool) -> void:
	mouse_held = on
	if DisplayServer.get_name() != "headless": Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE

## The workbench and the F1 page need more room than the rest: while one is open, the interface is drawn as small as it needs.
func _watch_guests() -> void:
	keeper.guests.clear()
	var bench: Control = world.workbench
	keeper.guests[bench] = bench.get_node("margin").get_combined_minimum_size
	var help: Control = world.hud.help
	keeper.guests[help] = func() -> Vector2: return help.get_child(1).get_combined_minimum_size() + Vector2.ONE * MenuPage.MARGIN
	for guest: Control in keeper.guests:
		if not guest.visibility_changed.is_connected(keeper.fit): guest.visibility_changed.connect(keeper.fit)

# ------------------------------------------------------------------ pages

func show_title() -> void:
	state = State.TITLE
	sounds.title(true)
	_close_pages()
	_push(TitleScreen.new(_tokens, SaveFiles.when() if SaveFiles.exists() else "", {"resume": start.bind(true), "new": _new_world, "settings": _open_settings,
		"controls": _open_controls, "credits": func() -> void: _push(CreditsPage.new(_tokens)), "quit": leave.bind(_quit)}))

func open_pause() -> void:
	if state != State.PLAYING: return
	_stop_play()
	_push(PauseScreen.new(_tokens, SaveFiles.exists(), {"resume": resume, "screen": open_screen.bind(""), "save": _save, "load": _ask_load, "settings": _open_settings, "controls": _open_controls,
		"to_title": leave.bind(_to_title), "quit": leave.bind(_quit)}))

## The game screen (screens/) at a section, over the standing world or over the game menu. No section: the one that was open last.
func open_screen(section: String) -> void:
	if not state in [State.PLAYING, State.PAUSED]: return
	if state == State.PLAYING: _stop_play()
	var screen := GameScreen.new(_tokens, world, section if section != "" else _section, not pages.is_empty())
	screen.section_shown.connect(func(shown: String) -> void:
		_section = shown
		sounds.say("ui_page"))
	screen.left_for.connect(func(then: Callable) -> void:
		resume()
		then.call())
	if section == "bag": sounds.say("bag_open")
	_push(screen)

func _stop_play() -> void:
	# the key that opens a page must not reach that page
	get_viewport().set_input_as_handled()
	state = State.PAUSED
	set_paused(true)
	world.hud.hide()
	hold_mouse(false)

func resume() -> void:
	if state != State.PAUSED: return
	sounds.say("ui_close")
	_close_pages()
	_play_on()

func ask(heading: String, words: String, answers: Array) -> void:
	_push(Question.new(_tokens, Text.t(heading), words, answers))

func _open_settings() -> void:
	_push(SettingsPage.new(_tokens, book, state == State.PAUSED))
	pages.back().closed.connect(book.save)

func _open_controls() -> void:
	var page := ControlsPage.new(_tokens)
	page.keys_changed.connect(_on_keys_changed)
	_push(page)

func _on_keys_changed() -> void:
	book.save()
	if world == null: return
	world.hud.refresh_keys()
	_watch_guests()

func _push(page: MenuPage) -> void:
	_focus_before.append(get_viewport().gui_get_focus_owner())
	if not pages.is_empty() and not page is Question: pages.back().hide()
	page.theme = _theme
	page.closed.connect(_on_closed.bind(page))
	pages.append(page)
	_menus.add_child(page)
	page.grab_first()
	if not page is TitleScreen: sounds.say("ui_open")

## The game menu is left by Esc as well as by Resume; every other page uncovers the one below it.
func _on_closed(page: MenuPage) -> void:
	if page is PauseScreen: return resume()
	if pages.is_empty() or page != pages.back(): return
	pages.pop_back()
	sounds.say("ui_close")
	page.queue_free()
	var before: Control = _focus_before.pop_back()
	if pages.is_empty():
		if state == State.PAUSED: _play_on()
		return
	pages.back().show()
	if is_instance_valid(before) and before.is_visible_in_tree(): before.grab_focus()
	else: pages.back().grab_first()

func _close_pages() -> void:
	for page in pages:
		page.hide()
		page.queue_free()
	pages.clear()
	_focus_before.clear()

# ------------------------------------------------------------------ what the entries do

func _new_world() -> void:
	if SaveFiles.exists(): ask("ask_new", Text.t("ask_new_words"), [["answer_new", start.bind(false)]])
	else: start(false)

func _save() -> void:
	var good: bool = world._save()
	pages.back().say(Text.t("menu_saved") if good else Text.reason("save_write_failed"), good)
	pages.back().can_load(SaveFiles.exists())

func _ask_load() -> void:
	if world.unsaved: ask("ask_load", Text.t("ask_load_words"), [["answer_load", _load]])
	else: _load()

func _load() -> void:
	if world._load(): resume()
	else: pages.back().say(Text.t("lab_load_refused", [Text.reason_with(world.last_load_error, world.last_load_detail)]), false)

## Goes on to then (the title, the desktop) at once when nothing is lost by it, else asks first.
func leave(then: Callable) -> void:
	if world == null or not world.unsaved: then.call()
	else: ask("ask_unsaved", Text.t("ask_unsaved_words"), [["answer_save_leave", _save_and.bind(then)], ["answer_leave", then]])

func _save_and(then: Callable) -> void:
	if world._save(): then.call()
	else: ask("ask_not_saved", Text.reason("save_write_failed"), [["answer_leave", then]])

func _to_title() -> void:
	_end_world()
	show_title()

func _quit() -> void:
	if _leaving: return
	_leaving = true
	keeper.remember()
	book.save()
	if _loader != null: await _loader.give_up()
	_close_pages()
	_end_world()
	# the world takes its land's threads down with it; that is done before the engine goes
	await get_tree().process_frame
	get_tree().quit()

# ------------------------------------------------------------------ keys and the window

func _input(event: InputEvent) -> void:
	if Controls.pressed(event, Controls.FULLSCREEN):
		_toggle_fullscreen()
		get_viewport().set_input_as_handled()
	elif not pages.is_empty() and event.is_action_pressed("ui_cancel"):
		pages.back().back()
		get_viewport().set_input_as_handled()

## Between a window and the kind of full screen the player had last.
func _toggle_fullscreen() -> void:
	var now: String = book.value("window")
	if now != "windowed": keeper.place.full = now
	book.set_value("window", keeper.place.get("full", "borderless") if now == "windowed" else "windowed")
	book.save()

func _notification(what: int) -> void:
	if apply == null: return
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			apply.away = true
			open_pause()
		NOTIFICATION_APPLICATION_FOCUS_IN: apply.away = false
		NOTIFICATION_WM_CLOSE_REQUEST: _on_close_request()

func _on_close_request() -> void:
	if state == State.LOADING:
		_quit()
		return
	open_pause()
	if pages.is_empty() or not pages.back() is Question: leave(_quit)
