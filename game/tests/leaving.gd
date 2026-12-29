extends SceneTree
## Starts the game and leaves it one way, for tools/ci/clean_exit.sh, which looks at what the engine says at the very end. Not a suite.
## After "--": title, menu (from the game menu of a world), window (its close button, in a world), loading (the same while the
## world is still being read), or cut (the engine stops in the middle).
const Shell = preload("res://shell/shell.gd")
const ShellScene = preload("res://shell/shell.tscn")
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
		"cut": quit()
