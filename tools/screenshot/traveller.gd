extends SceneTree
## The one character by himself on a plain floor, several pictures on one sheet (see README.md); run it through run.sh with
## SHOT_DRIVER=traveller. SHOT_SIZE is the size of one picture. SHOT_ONLY: pose@view@light, comma separated. SHOT_NAME: the sheet's name.
const Avatar = preload("res://body/avatar.gd")
## degrees about the body, height looked at, distance, height of the camera, lens
const VIEWS := {
	"face": [0.0, 1.665, 1.5, 1.68, 14.0], "face34": [35.0, 1.665, 1.5, 1.68, 14.0], "face90": [90.0, 1.665, 1.5, 1.68, 14.0], "face-34": [-35.0, 1.665, 1.5, 1.68, 14.0],
	"head34": [35.0, 1.72, 1.9, 1.75, 18.0], "head0": [0.0, 1.72, 1.9, 1.75, 18.0], "head-34": [-35.0, 1.72, 1.9, 1.75, 18.0], "head90": [90.0, 1.72, 1.9, 1.75, 18.0], "head180": [180.0, 1.72, 1.9, 1.95, 18.0], "head140": [140.0, 1.72, 1.9, 1.95, 18.0],
	"bust": [25.0, 1.50, 2.2, 1.6, 25.0], "front": [0.0, 0.95, 5.0, 1.15, 24.0], "quarter": [35.0, 0.95, 5.0, 1.3, 24.0], "side": [90.0, 0.95, 5.0, 1.15, 24.0],
	"back": [180.0, 0.95, 5.0, 1.3, 24.0], "back34": [145.0, 0.95, 5.0, 1.6, 24.0], "behind": [172.0, 1.35, 3.0, 1.95, 60.0], "hand": [60.0, 0.95, 1.6, 1.1, 18.0], "boots": [35.0, 0.3, 2.4, 0.7, 20.0],
}
## where the sun comes from, its colour and power, colour of the shade, its power, the backdrop, exposure
const LIGHTS := {
	"day": [Vector3(0.6, 0.75, 0.65), Color(1.0, 0.92, 0.80), 2.5, Color(0.60, 0.68, 0.76), 0.60, Color(0.50, 0.56, 0.58), 1.0],
	"dusk": [Vector3(-0.80, 0.42, 0.35), Color(1.0, 0.74, 0.57), 1.5, Color(0.44, 0.47, 0.60), 0.66, Color(0.22, 0.22, 0.27), 1.3],
	"shade": [Vector3(0.3, 0.75, -0.65), Color(1.0, 0.92, 0.80), 2.5, Color(0.60, 0.68, 0.76), 0.60, Color(0.50, 0.56, 0.58), 1.0],
	"fire": [Vector3(0.3, 0.7, -0.6), Color(0.45, 0.55, 0.80), 0.25, Color(0.30, 0.31, 0.38), 0.5, Color(0.05, 0.055, 0.08), 1.3],
}
var size := Vector2i(480, 720)
var sun := DirectionalLight3D.new()
var fill := DirectionalLight3D.new()
var fire := OmniLight3D.new()
var environment := Environment.new()
var camera := Camera3D.new()
var player := CharacterBody3D.new()
var avatar: Node3D

func _initialize() -> void:
	print("RENDERER ", RenderingServer.get_current_rendering_method())
	var asked := OS.get_environment("SHOT_SIZE").split("x")
	if asked.size() == 2: size = Vector2i(int(asked[0]), int(asked[1]))
	if not (Avatar as GDScript).can_instantiate():
		quit(2)
		return
	call_deferred("_run")

func _run() -> void:
	RenderingServer.render_loop_enabled = false
	root.size = size
	root.msaa_3d = Viewport.MSAA_4X
	_stage()
	var names := OS.get_environment("SHOT_ONLY").split(",")
	for name_ in names:
		if not VIEWS.has(name_.get_slice("@", 1)):
			printerr("no such view: ", name_)
			quit(2)
			return
	var sheet := Image.create(size.x * names.size(), size.y, false, Image.FORMAT_RGB8)
	for i in names.size():
		var parts := (names[i] + "@@").split("@")
		_light(parts[2] if parts[2] != "" else "day")
		await _pose(parts[0])
		_look(VIEWS[parts[1]])
		RenderingServer.render_loop_enabled = true
		for f in 3: await process_frame
		RenderingServer.render_loop_enabled = false
		var picture := root.get_texture().get_image()
		picture.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(picture, Rect2i(Vector2i.ZERO, size), Vector2i(size.x * i, 0))
	var name := OS.get_environment("SHOT_NAME")
	sheet.save_png(OS.get_environment("SHOT_OUT").path_join((name if name != "" else "traveller") + ".png"))
	print("SHOT ", names, " triangles ", avatar.body.triangles())
	quit(0)

func _stage() -> void:
	var rich := RenderingServer.get_current_rendering_method() == "forward_plus"
	for light: Light3D in [sun, fire]: light.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.4
	sun.directional_shadow_max_distance = 12.0
	fill.light_specular = 0.0
	fire.position = Vector3(-0.8, 0.5, 1.3)
	fire.omni_range = 7.0
	fire.light_color = Color(1.0, 0.55, 0.25)
	environment.background_mode = Environment.BG_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_agx_contrast = 1.15
	environment.ssao_enabled = rich
	var air := WorldEnvironment.new()
	air.environment = environment
	var floor_ := MeshInstance3D.new()
	floor_.mesh = PlaneMesh.new()
	floor_.mesh.size = Vector2(60, 60)
	floor_.material_override = StandardMaterial3D.new()
	floor_.material_override.albedo_color = Color(0.36, 0.34, 0.28)
	var ground := StaticBody3D.new()
	ground.add_child(CollisionShape3D.new())
	ground.get_child(0).shape = WorldBoundaryShape3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.shape.radius = 0.3
	shape.shape.height = 1.8
	player.add_child(shape)
	avatar = Avatar.new(player)
	for node: Node in [sun, fill, fire, air, floor_, ground, player, avatar, camera]: root.add_child(node)

func _light(name: String) -> void:
	var row: Array = LIGHTS[name]
	var strength := 1.0 if environment.ssao_enabled else 0.6
	sun.look_at_from_position(row[0].normalized() * 6.0, Vector3.ZERO)
	sun.light_color = row[1]
	sun.light_energy = row[2] * strength
	fill.look_at_from_position(Vector3(-row[0].x, 0.75, -row[0].z), Vector3.ZERO)
	fill.light_color = row[3]
	fill.light_energy = 0.3 * strength
	fire.visible = name == "fire"
	fire.light_energy = 3.0 * strength
	environment.ambient_light_color = row[3]
	environment.ambient_light_energy = row[4]
	environment.background_color = row[5]
	environment.tonemap_exposure = row[6]

func _pose(name: String) -> void:
	player.position = Vector3(0, 0.9, 0)
	player.rotation.y = PI
	avatar.start_afresh()
	avatar.sit(name == "sit")
	var speed: float = {"walk": 1.8, "run": 5.5}.get(name, 0.0)
	avatar.body.face.alive = false
	for look: String in avatar.body.face.LOOKS: avatar.body.express(look, 1.0 if look == name else 0.0)
	for i in 80:
		player.velocity = Vector3(0, -0.5, speed)
		player.move_and_slide()
		if i == 66 and name in ["heat", "push"]: avatar.act(name)
		avatar.advance(false, Vector3.BACK, false, 1.0 / 60.0)
		await physics_frame

func _look(view: Array) -> void:
	var at := avatar.global_position + Vector3.UP * float(view[1])
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(view[0])) * float(view[2])
	camera.fov = view[4]
	camera.look_at_from_position(Vector3(at.x, avatar.global_position.y + view[3], at.z) + way, at)
	camera.make_current()
