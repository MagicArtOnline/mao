extends RefCounted
## One limiter for every spell effect together. Single effects can each be harmless and still flash when they land on the same
## beat, so a bright pulse is something an effect asks for: at most one is granted per MIN_GAP seconds, everything else gets the
## slow, dim envelope. With "reduce flashes" on, nothing is ever granted.
const MIN_GAP := 1.0
var reduce := false
var _last := -INF

## True when the caller may show a bright pulse now. False: use the soft envelope.
func grant(now: float) -> bool:
	if reduce or now - _last < MIN_GAP: return false
	_last = now
	return true

func reset() -> void:
	_last = -INF

## The caller's clock was set back by seconds.
func shift(seconds: float) -> void:
	_last -= seconds

## Brightness 0..1 at age seconds after the start of a pulse. The soft one rises over a third of a second, which is no flash.
static func envelope(age: float, bright: bool) -> float:
	if age < 0.0: return 0.0
	var rise := 0.07 if bright else 0.35
	var fall := 0.6 if bright else 0.7
	var peak := 1.0 if bright else 0.3
	if age < rise: return peak * smoothstep(0.0, 1.0, age / rise)
	return peak * pow(maxf(0.0, 1.0 - (age - rise) / fall), 2.0)

## How long an envelope lasts.
static func length(bright: bool) -> float:
	return 0.67 if bright else 1.05
