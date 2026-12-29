extends SubViewport
## A small stage with its own light and one thing on it: for the pictures of the bag (tools/screenshot/item_icons.gd) and for the turning
## thing on the bag page. Nothing of the world is seen on it.
const ItemView = preload("res://look/item_view.gd")
const FOV := 18.0
## Seen from a little above.
const FROM := Vector3(0.0, 0.42, 1.0)
const LIGHTS := [[Vector3(-42, -38, 0), Color(1.0, 0.94, 0.84), 1.9], [Vector3(-18, 140, 0), Color(0.72, 0.82, 1.0), 1.3]]
## How a thing is held up to the eye, degrees; the others take USUAL.
const USUAL := Vector3(0, 25, 0)
const TURN := {"spade": Vector3(0, 28, -42), "branch": Vector3(0, 15, 32), "splinter": Vector3(0, 20, 52), "spent_splinter": Vector3(0, 20, 52),
	"slate": Vector3(38, 20, -6), "herb": Vector3(0, 10, -14), "lantern": Vector3(0, 12, 0), "earth": Vector3(8, 20, 0)}
const AMOUNT := {"earth": 3}
var _camera := Camera3D.new()
var _thing: Node3D
var _turning := false

func _init(pixels: Vector2i) -> void:
	own_world_3d = true
	transparent_bg = true
	msaa_3d = Viewport.MSAA_4X
	size = pixels
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_CLEAR_COLOR
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color(0.78, 0.84, 0.95)
	world.environment.ambient_light_energy = 0.75
	world.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	world.environment.tonemap_exposure = 1.25
	add_child(world)
	for row in LIGHTS:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = row[0]
		light.light_color = row[1]
		light.light_energy = row[2]
		light.shadow_enabled = row[2] > 1.5
		add_child(light)
	_camera.fov = FOV
	_camera.near = 0.02
	add_child(_camera)
	size_changed.connect(_frame)

## Puts a kind of thing on the stage. turning: leave room for it at every angle about the upright axis.
func show_thing(look: RefCounted, kind: String, turning := false) -> void:
	if _thing != null: _thing.queue_free()
	_thing = ItemView.node(look, kind, 0, AMOUNT.get(kind, 1), false)
	_thing.basis = Basis.from_euler(TURN.get(kind, USUAL) * PI / 180.0)
	add_child(_thing)
	_turning = turning
	_frame()

## The camera as near as the whole thing allows.
func _frame() -> void:
	if _thing == null: return
	var box := _box()
	var wide := box.size.x
	if _turning: wide = 2.0 * maxf(Vector2(box.position.x, box.position.z).length(), Vector2(box.end.x, box.end.z).length())
	var span := maxf(wide * size.y / size.x, box.size.y * 0.97 + box.size.z * 0.3) * 1.1
	_camera.look_at_from_position(box.get_center() + FROM.normalized() * span * 0.5 / tan(deg_to_rad(FOV * 0.5)), box.get_center())

func turn(angle: float) -> void:
	if _thing != null: _thing.basis = Basis(Vector3.UP, angle) * _thing.basis

func _box() -> AABB:
	var out := AABB()
	for mesh: MeshInstance3D in _thing.get_children():
		var one := AABB()
		var vertices: PackedVector3Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for i in vertices.size(): one = AABB(_thing.basis * vertices[i], Vector3.ZERO) if i == 0 else one.expand(_thing.basis * vertices[i])
		out = one if out.size == Vector3.ZERO else out.merge(one)
	return out
