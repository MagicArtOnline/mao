extends RefCounted
## The small motion of the view that makes a cast feel performed: a slight draw-in while the mana gathers, a kick when it leaves, and
## the closer look while the player inspects something. It only touches the lens (offset and field of view), never where the camera
## points, so aim, saves and the player's own mouse are untouched. With "reduce flashes" on it holds the view still.
const DRAW_IN := 0.9       # degrees of field of view while gathering
const KICK_BACK := 3.2     # degrees at a full kick
const KICK_LIFT := 0.022   # metres at a full kick
const KICK_SECONDS := 0.34
const FOLLOW := 18.0
const CALM_DEGREES := 6.0  # closer while seated
const BREATH_LIFT := 0.012 # metres the view rises with a full breath

var camera: Camera3D: set = _set_camera
var still := false
## 0..1, the player's own setting: how much of the kick is shown.
var strength := 1.0
## 0..1 from scripts/inspect.gd: how far the player has leaned in on something.
var closer := 0.0
var closer_degrees := 6.0
## 0..1 from scripts/cultivation.gd: how far the player has settled, and how full their breath is.
var calm := 0.0
var breath := 0.0
## Degrees from view/follow.gd: a wider lens at a sprint.
var wider := 0.0
var _fov := 75.0
var _draw := 0.0
var _kick := 0.0
var _age := INF
var _side := 1.0

func _set_camera(value: Camera3D) -> void:
	camera = value
	if camera != null: _fov = camera.fov

## The field of view everything here starts from and returns to.
func set_base_fov(degrees: float) -> void:
	_fov = degrees
	if is_instance_valid(camera): camera.fov = degrees

## Mana is being drawn: seconds until it leaves.
func gather(seconds: float) -> void:
	_draw = seconds

## The cast is out. strength 0..1; side -1 or 1 tilts the kick a little that way; delay: seconds from now.
func kick(strength: float, side: float = 1.0, delay: float = 0.0) -> void:
	_kick = clampf(strength, 0.0, 1.0)
	_side = side
	_age = -delay

func reset() -> void:
	_draw = 0.0
	_age = INF
	advance(0.0)

func advance(delta: float) -> void:
	_draw = maxf(_draw - delta, 0.0)
	_age += delta
	if camera == null or not is_instance_valid(camera): return
	var push := 0.0 if still else _kick * strength * envelope(_age)
	var drawn := 0.0 if still or _draw <= 0.0 else DRAW_IN
	var lens := _fov - drawn + push * KICK_BACK + wider - (0.0 if still else closer * closer_degrees + calm * CALM_DEGREES)
	# the closer look has its own easing; only the small motions are smoothed here
	camera.fov = lens if delta <= 0.0 or closer > 0.0 else lerpf(camera.fov, lens, 1.0 - exp(-FOLLOW * delta * 2.0))
	camera.v_offset = push * KICK_LIFT + (0.0 if still else breath * BREATH_LIFT)
	camera.h_offset = push * KICK_LIFT * 0.35 * _side

## One push and one settle: out in a twentieth of a second, back with a small overshoot, then nothing.
static func envelope(age: float) -> float:
	if age < 0.0 or age >= KICK_SECONDS: return 0.0
	if age < 0.05: return smoothstep(0.0, 1.0, age / 0.05)
	var t := (age - 0.05) / (KICK_SECONDS - 0.05)
	return pow(1.0 - t, 2.0) * cos(t * PI * 1.25)
