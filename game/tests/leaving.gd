extends SceneTree
## Starts the game and leaves it one way, for tools/ci/clean_exit.sh, which looks at what the engine says at the very end. Not a suite.
## After "--": title, menu (from the game menu of a world), window (its close button, in a world), loading (the same while the
## world is still being read), cut (the engine stops in the middle), or deed (saved and left from
## the game menu while a dig is decided and not yet seen).
const Shell = preload("res://shell/shell.gd")
const ShellScene = preload("res://shell/shell.tscn")
const World = preload("res://scripts/world.gd")
const Text = preload("res://scripts/workbench_text.gd")
const OpenLand = preload("res://scripts/open_land.gd")

func _initialize() -> void: call_deferred("_run")

func _run() -> void:
	OpenLand.forced = "closed"
	var shell: Shell = ShellScene.instantiate()
	root.add_child(shell)
	await create_timer(0.7).timeout
	var way: String = OS.get_cmdline_user_args()[0]
	if way != "title":
		shell.start(false)
		if way != "loading":
			while shell.state == Shell.State.LOADING: await process_frame
			await create_timer(0.7).timeout
	print("LEAVING ", way)
	match way:
		"title": shell.pages.back().entries.menu_quit.pressed.emit()
		"menu":
			shell.open_pause()
			await create_timer(0.3, true, false, true).timeout
			shell.world.unsaved = true
			shell.pages.back().entries.menu_quit.pressed.emit()
			shell.pages.back().find_children("*", "Button", true, false)[1].pressed.emit()
		"window", "loading": root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
		"deed":
			var world: Node = shell.world
			world._work(Vector3i(7, 2, 10), false, true, 0.2)
			world.handling.put_down(world.model.belongings.place_of("lantern"), 1)
			world._work(Vector3i(8, 2, 10), false, true, 0.2)
			world.unsaved = true
			var text: String = world.terrain.export_json()
			shell.open_pause()
			await create_timer(0.3, true, false, true).timeout
			if not world.terrain.held_back: return quit(3)
			shell.pages.back().entries.menu_quit.pressed.emit()
			for button: Button in shell.pages.back().find_children("*", "Button", true, false):
				if button.text == Text.t("answer_save_leave"): button.pressed.emit()
			var file := FileAccess.open(World.WORLD_SAVE, FileAccess.READ)
			if file == null: return quit(4)
			var saved: Dictionary = file.get_var(false)
			if saved.terrain != text or saved.lab.places.is_empty(): quit(5)
		"cut": quit()
