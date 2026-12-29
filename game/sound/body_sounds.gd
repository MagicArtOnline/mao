extends RefCounted
## The player's own sounds: feet, cloth, jumping, landing, sitting down. All quiet: they are always there.
const Ground = preload("res://sound/ground.gd")
const FEET := 0.9
## Steps are heard from this speed on; at RUN they are as loud as they get.
const SLOWEST := 0.5
const RUN := 7.0
const RUN_DB := 6.0
## The speed upwards that means a jump, seconds in the air that make a landing, and the speeds of the softest and the hardest one.
const JUMP := 2.0
const IN_AIR := 0.12
const FALL := Vector2(1.5, 13.0)
## From this speed on the whole weight is heard, not only the feet.
const HEAVY := 4.0
## Seconds after a start, a load or a reset in which the body settles; that is no event.
const SETTLE := 0.8

var _lab
var _voices
var _down := [true, true]
## The character says itself when a foot comes down; otherwise its gait is watched.
var _tells := false
var _air := 0.0
var _quiet := SETTLE
var _falling := 0.0
var _seated := false
var _grounded := true

func _init(lab, voices) -> void:
	_lab = lab
	_voices = voices
	_tells = lab.avatar.has_signal("footstep")
	if _tells: lab.avatar.connect("footstep", func(_left: bool, at: Vector3, _ground: Object, strength: float) -> void: footfall(at, strength))

func step(delta: float) -> void:
	var player: CharacterBody3D = _lab.player
	var grounded := player.is_on_floor()
	# it lasts until there is ground: the land may still be on its way
	if _quiet > 0.0 and grounded: _quiet -= delta
	if _grounded and not grounded and player.velocity.y > JUMP and not _lab.mover.flying: _jump()
	if grounded and not _grounded and _air > IN_AIR and _quiet <= 0.0: _land(_falling)
	if grounded: _air = 0.0
	else:
		_air += delta
		_falling = maxf(-player.velocity.y, 0.0)
	_grounded = grounded
	if not _tells: _watch_feet()
	if _lab.cultivation.seated != _seated:
		_seated = _lab.cultivation.seated
		_voices.play("sit" if _seated else "cloth", _waist(), 0.0 if _seated else 5.0)

## A load or a reset: whatever the body did before is over.
func drop() -> void:
	_down = [true, true]
	_air = 0.0
	_quiet = SETTLE
	_grounded = true
	_seated = _lab.cultivation.seated

## One foot meets the ground: where, and how hard, 0 to 1. The only place that turns a step into a sound.
func footfall(at: Vector3, strength: float) -> void:
	if _quiet > 0.0: return
	_voices.play("step_" + Ground.under(_lab, at), at, RUN_DB * (strength - 0.5) * 2.0)
	_voices.play("cloth", _waist(), 8.0 * strength - 4.0)

## The hands or arms move quickly: a cast, a tool.
func reach_out() -> void:
	_voices.play("cloth", _waist(), 5.0)

## When the feet come down, read from the character's gait.
func _watch_feet() -> void:
	var speed := Vector2(_lab.player.velocity.x, _lab.player.velocity.z).length()
	var walking: bool = _grounded and speed > SLOWEST and not _lab.mover.flying
	for side in 2:
		var down: bool = _lab.avatar.motion.FootDown(side == 0)
		if down and not _down[side] and walking: footfall(_lab.avatar.motion.FootAt(side == 0), clampf(speed / RUN, 0.15, 1.0))
		_down[side] = down

func _jump() -> void:
	_voices.play("step_" + Ground.under(_lab, _feet()), _feet(), 0.0)
	_voices.play("cloth", _waist(), 6.0)

func _land(speed: float) -> void:
	if speed < FALL.x: return
	var strength := clampf(inverse_lerp(FALL.x, FALL.y, speed), 0.0, 1.0)
	_voices.play("step_" + Ground.under(_lab, _feet()), _feet(), lerpf(2.0, 11.0, strength), lerpf(1.0, 0.88, strength))
	if speed > HEAVY: _voices.play("land", _feet(), lerpf(-9.0, 5.0, strength), lerpf(1.05, 0.85, strength))
	_down = [true, true]

func _feet() -> Vector3: return _lab.player.global_position + Vector3.DOWN * FEET
func _waist() -> Vector3: return _lab.player.global_position + Vector3.DOWN * 0.1
