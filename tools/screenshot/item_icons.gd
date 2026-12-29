extends SceneTree
## Renders the picture of every kind of thing for the bag and the display in play (game/ui/items/): the real shapes with the station's
## surfaces, one light, one angle, no ground. Run it again after a change to game/look/item_shapes.gd:
##   SHOT_DRIVER=item_icons SHOT_RENDERER=forward_plus tools/screenshot/run.sh game/ui/items
const Belongings = preload("res://adapters/belongings.gd")
const Bridge = preload("res://adapters/MagicBridge.cs")
const ItemView = preload("res://look/item_view.gd")
const Station = preload("res://look/station.gd")
const Shapes = preload("res://look/item_shapes.gd")
const PIXELS := 192
## Drawn larger and made smaller, for clean edges.
const FINER := 4
## How a thing is turned for its picture, degrees; the others take USUAL.
const USUAL := Vector3(0, 25, 0)
const TURN := {"spade": Vector3(0, 28, -42), "branch": Vector3(0, 15, 32), "splinter": Vector3(0, 20, 52), "spent_splinter": Vector3(0, 20, 52), "slate": Vector3(38, 20, -6), "herb": Vector3(0, 10, -14), "lantern": Vector3(0, 12, 0), "earth": Vector3(8, 20, 0)}
const AMOUNT := {"earth": 3}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	Belongings.new(Bridge.new())
	var look := Station.new()
	var stage := SubViewport.new()
	stage.own_world_3d = true
	stage.transparent_bg = true
	stage.msaa_3d = Viewport.MSAA_4X
	stage.size = Vector2i.ONE * PIXELS * FINER
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(stage)
	_light(stage)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 18.0
	stage.add_child(camera)
	for kind: String in Belongings.kinds() + ["unknown"]:
		var thing := ItemView.node(look, kind, 0, AMOUNT.get(kind, 1), false)
		thing.basis = Basis.from_euler(TURN.get(kind, USUAL) * PI / 180.0)
		stage.add_child(thing)
		var box := _box(thing)
		var way := Vector3(0.0, 0.42, 1.0).normalized()
		var span := maxf(box.size.x, box.size.y * 0.97 + box.size.z * 0.3) * 1.1
		camera.look_at_from_position(box.get_center() + way * span * 0.5 / tan(deg_to_rad(9.0)), box.get_center())
		camera.near = 0.02
		for i in 4: await process_frame
		var image := stage.get_texture().get_image()
		image.convert(Image.FORMAT_RGBA8)
		image.fix_alpha_edges()
		image.resize(PIXELS, PIXELS, Image.INTERPOLATE_LANCZOS)
		image.save_png(OS.get_environment("SHOT_OUT").path_join(kind + ".png"))
		print("ICON ", kind)
		thing.free()
	quit(0)

func _box(thing: Node3D) -> AABB:
	var out := AABB()
	for mesh: MeshInstance3D in thing.get_children():
		var one := AABB()
		var vertices: PackedVector3Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for i in vertices.size(): one = AABB(thing.basis * vertices[i], Vector3.ZERO) if i == 0 else one.expand(thing.basis * vertices[i])
		out = one if out.size == Vector3.ZERO else out.merge(one)
	return out

func _light(stage: Node) -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.84, 0.95)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.25
	world.environment = env
	stage.add_child(world)
	for row in [[Vector3(-42, -38, 0), Color(1.0, 0.94, 0.84), 1.9], [Vector3(-18, 140, 0), Color(0.72, 0.82, 1.0), 1.3]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = row[0]
		light.light_color = row[1]
		light.light_energy = row[2]
		light.shadow_enabled = row[2] > 1.5
		stage.add_child(light)
