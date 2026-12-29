extends TextureRect
## The player's figure on the page: the same body the world shows (body/body.gd), a second one in a small world of its own with its own light. It stands,
## breathes and can be turned, with the mouse, the arrow keys or the right stick. Everything here runs on real time, as the game's is held.
const Motion = preload("res://body/motion/Motion.cs")
const GROUND = preload("res://screens/character/figure_ground.gdshader")
## Where the figure looks when the page opens, and how fast it turns by key or stick.
const REST_TURN := 0.42
const TURN_SPEED := 2.4
const DRAG := 0.009
## Share of the distance to the wished angle that is left after a second: the figure follows softly.
const SOFTNESS := 0.0004
const EYE := Vector3(0.0, 1.10, 4.7)
const LOOK_AT := Vector3(0.0, 0.90, 0.0)
const OPENING := 25.5

var turn := REST_TURN
var _wished := REST_TURN
var _view := SubViewport.new()
var _table := Node3D.new()
var _motion := Motion.new()
var _last := 0

func _init(body_script: Script, mana: Color) -> void:
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_HSIZE
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_view)
	texture = _view.get_texture()
	_light(mana)
	var camera := Camera3D.new()
	camera.fov = OPENING
	_view.add_child(camera)
	camera.look_at_from_position(EYE, LOOK_AT)
	_view.add_child(_table)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.mesh.size = Vector2(2.6, 2.6)
	ground.material_override = ShaderMaterial.new()
	ground.material_override.shader = GROUND
	ground.material_override.set_shader_parameter("light", mana)
	_table.add_child(ground)
	# the ring at the feet is brighter while the keys turn the figure
	for on in [true, false]: (focus_entered if on else focus_exited).connect(ground.material_override.set_shader_parameter.bind("strength", 1.0 if on else 0.6))
	ground.material_override.set_shader_parameter("strength", 0.6)
	var body: Node3D = body_script.new()
	_table.add_child(body)
	_own_materials(body)
	# the movement asks a physics body where it stands; this one never moves
	var stand := CharacterBody3D.new()
	_view.add_child(stand)
	var set_up := func() -> void: _motion.Setup(body.skeleton(), stand)
	if body.has_signal("reshaped"): body.reshaped.connect(set_up)
	set_up.call_deferred()

## The world changes its figure's materials (it fades near the camera and takes the light of its place); this figure must not change with them.
static func _own_materials(body: Node) -> void:
	for part in body.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null: continue
		for i in part.mesh.get_surface_count():
			var own: Material = part.get_active_material(i)
			if own == null: continue
			own = own.duplicate()
			if own is ShaderMaterial: own.set_shader_parameter("seen", 1.0)
			part.set_surface_override_material(i, own)

func _light(mana: Color) -> void:
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	air.environment.background_mode = Environment.BG_COLOR
	air.environment.background_color = Color(0, 0, 0, 0)
	air.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.environment.ambient_light_color = Color(0.62, 0.68, 0.86)
	air.environment.ambient_light_energy = 0.36
	air.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_view.add_child(air)
	# a warm lamp in front, the sky from the other side, and mana as the edge that lifts the figure off the dark
	for row in [[Vector3(-38, -42, 0), Color(1.0, 0.88, 0.72), 0.44, true], [Vector3(-12, 62, 0), Color(0.60, 0.72, 1.0), 0.28, false], [Vector3(-20, 155, 0), mana.lightened(0.35), 1.0, false]]:
		var lamp := DirectionalLight3D.new()
		lamp.rotation_degrees = row[0]
		lamp.light_color = row[1]
		lamp.light_energy = row[2]
		lamp.shadow_enabled = row[3]
		lamp.directional_shadow_max_distance = 8.0
		_view.add_child(lamp)

func _ready() -> void:
	resized.connect(_fit)
	_fit()

## As many pixels as the place has on the screen, whatever the size of the interface.
func _fit() -> void:
	_view.size = Vector2i((size * get_viewport().get_screen_transform().get_scale()).max(Vector2(8, 8)))

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT: _wished += event.relative.x * DRAG
	elif event.is_action("ui_left") or event.is_action("ui_right"): accept_event()

func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var step := minf((now - _last) / 1e6, 0.05) if _last > 0 else 0.016
	_last = now
	if not is_visible_in_tree(): return
	var push := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
	if absf(push) < 0.2: push = 0.0
	if has_focus(): push += Input.get_axis("ui_left", "ui_right")
	_wished += push * TURN_SPEED * step
	turn = lerpf(turn, _wished, 1.0 - pow(SOFTNESS, step))
	_table.rotation.y = turn
	_motion.Advance(Vector3.ZERO, Vector3.ZERO, true, false, Vector3.BACK, false, step)
	_motion.Hang(step)
