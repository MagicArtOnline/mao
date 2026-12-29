extends RefCounted
## Makes the settings true: hears which one changed and tells the engine, the window or the world. The values and their limits are in
## settings_book.gd.
const Quality = preload("res://shell/quality.gd")
const Buses = preload("res://sound/buses.gd")
## Frames a second while the player is in another window: enough to come back to, cheap on a laptop.
const AWAY_FPS := 15

var book
var keeper
var world: Node3D
## True while another window is in front.
var away := false: set = _set_away
var _quality := Quality.new()

func _init(settings_book, window_keeper) -> void:
	book = settings_book
	keeper = window_keeper
	book.changed.connect(apply)
	for id in ["window", "vsync", "frame_limit", "render_scale", "ui_scale", "volume_master", "volume_world", "volume_magic", "volume_interface", "mono"]: apply(id)

## A new world stands: everything about it is set before the player sees it.
func adopt(new_world: Node3D) -> void:
	world = new_world
	_quality.adopt(world)
	for id in ["quality", "brightness", "mouse_speed", "fov", "camera_shake", "reduce_flashes", "breath_sound"]: apply(id)
	if "view" in world and world.view != null and world.view.has_method("apply_settings"): world.view.apply_settings()

func release() -> void:
	world = null

func apply(id: String) -> void:
	var value: Variant = book.value(id)
	match id:
		"window": keeper.set_mode(value)
		"ui_scale": keeper.set_ui_scale(value)
		"vsync": if DisplayServer.get_name() != "headless": DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if value else DisplayServer.VSYNC_DISABLED)
		"frame_limit": _limit_frames()
		"render_scale": _scale_picture(value)
		"volume_master", "volume_world", "volume_magic", "volume_interface": Buses.set_volume(id.trim_prefix("volume_").capitalize(), value)
		"mono": Buses.set_mono(value)
	if not is_instance_valid(world): return
	match id:
		"quality": _quality.apply(world, value)
		"brightness": _brighten(value)
		"mouse_speed", "invert_y": world.mouse_turn = Vector2(1, -1 if book.value("invert_y") else 1) * world.MOUSE_TURN * book.value("mouse_speed")
		"fov": world.fx.feel.set_base_fov(value)
		"camera_shake": world.fx.feel.strength = value
		"reduce_flashes": world.fx.limiter.reduce = value
		"breath_sound": world.sound.spells.breath_heard = value
		"third_person", "view_distance", "right_shoulder": if "view" in world and world.view != null: world.view.apply_settings()

func _set_away(value: bool) -> void:
	away = value
	_limit_frames()

func _limit_frames() -> void:
	Engine.max_fps = AWAY_FPS if away else book.value("frame_limit")

## Below full size the picture is enlarged with FSR where the renderer has it; the interface is always drawn at full size.
func _scale_picture(scale: float) -> void:
	var view: Viewport = keeper.window
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if scale < 1.0 and RenderingServer.get_rendering_device() != null else Viewport.SCALING_3D_MODE_BILINEAR
	view.scaling_3d_scale = scale

func _brighten(value: float) -> void:
	var environment := Quality.environment_of(world)
	if environment == null: return
	if value != 1.0: environment.adjustment_enabled = true
	environment.adjustment_brightness = value
