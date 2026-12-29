extends SceneTree
## Renders the picture of every kind of thing for the bag and the display in play (game/ui/items/): the real shapes with the station's
## surfaces, one light, one angle, no ground. Run it again after a change to game/look/item_shapes.gd:
##   SHOT_DRIVER=item_icons SHOT_RENDERER=forward_plus tools/screenshot/run.sh game/ui/items
const Belongings = preload("res://adapters/belongings.gd")
const Bridge = preload("res://adapters/MagicBridge.cs")
const Station = preload("res://look/station.gd")
const ItemStage = preload("res://look/item_stage.gd")
const PIXELS := 192
## Drawn larger and made smaller, for clean edges.
const FINER := 4

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	Belongings.new(Bridge.new())
	var look := Station.new()
	var stage := ItemStage.new(Vector2i.ONE * PIXELS * FINER)
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(stage)
	for kind: String in Belongings.kinds() + ["unknown"]:
		stage.show_thing(look, kind)
		for i in 4: await process_frame
		var image := stage.get_texture().get_image()
		image.convert(Image.FORMAT_RGBA8)
		image.fix_alpha_edges()
		image.resize(PIXELS, PIXELS, Image.INTERPOLATE_LANCZOS)
		image.save_png(OS.get_environment("SHOT_OUT").path_join(kind + ".png"))
		print("ICON ", kind)
	quit(0)
