extends RefCounted
## The breathing rhythm of cultivation. It swells and sinks by itself, slowly; the player may take it over by holding a key while they
## breathe in, and then it follows them. Any calm pace of their own is a steady breath. There is nothing to miss: a breath that is too
## short or too long only hands the rhythm back.
## Seconds of the rhythm by itself: about six breaths a minute, out longer than in.
const IN := 4.0
const OUT := 6.0
## Shortest and longest breath in and out that counts as calm.
const CALM_IN := Vector2(2.5, 7.0)
const CALM_OUT := Vector2(2.5, 9.0)

## How full the breath is, 0 to 1.
var level := 0.0
var inhaling := true
## True while the player leads and their last breath was calm.
var steady := false
var _led := false
var _held := false
var _age := 0.0
var _from := 0.0
## The player's own usual times, so that what they see keeps up with them.
var _spans := Vector2(IN, OUT)

func begin(held: bool) -> void:
	level = 0.0
	steady = false
	_spans = Vector2(IN, OUT)
	_held = held
	_led = held
	_turn(true)

func step(delta: float, held: bool) -> void:
	if held != _held: _by_hand(held)
	_held = held
	_age += delta
	var longest := CALM_IN.y if inhaling else CALM_OUT.y
	if _led and _age > longest:
		_led = false
		steady = false
		_turn(not inhaling)
	elif not _led and _age >= _span():
		var over := _age - _span()
		_turn(not inhaling)
		_age = over
	level = lerpf(_from, 1.0 if inhaling else 0.0, smoothstep(0.0, 1.0, _age / _span()))

func _span() -> float:
	if not _led: return IN if inhaling else OUT
	return _spans.x if inhaling else _spans.y

func _by_hand(held: bool) -> void:
	var shortest := CALM_IN.x if inhaling else CALM_OUT.x
	if _led:
		steady = _age >= shortest
		if steady and inhaling: _spans.x = _age
		elif steady: _spans.y = _age
		elif not held:
			# only a tap: the rhythm goes on by itself
			_led = false
			return
	elif not held: return
	_led = true
	_turn(held)

func _turn(inward: bool) -> void:
	inhaling = inward
	_age = 0.0
	_from = level
