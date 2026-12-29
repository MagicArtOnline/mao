extends RefCounted
## What magic sounds like. It hears only of what has already happened, as the pictures do (scripts/spell_events.gd), and keeps their times.
const HeatFx = preload("res://look/fx/heat_fx.gd")
const PushFx = preload("res://look/fx/push_fx.gd")
const Materials = preload("res://look/fx/materials.gd")
const Buses = preload("res://sound/buses.gd")
## How a landing sounds in each band the target has reached: which sound, decibels, pitch.
const LANDING := {"cool": ["heat_small", 0.0, 1.0], "warm": ["heat_large", -7.0, 1.15], "hot": ["heat_large", 0.0, 1.0]}
## A material steams audibly from this much on (look/fx/materials.gd), this long after the landing.
const STEAMS := 0.3
const STEAM_AFTER := 0.14
## Decibels for each doubling of the energy or the impulse, and the most either way.
const PER_DOUBLING := 3.0
const MOST := 6.0
## The fire of a thing: its pitch falls as the thing grows.
const FIRE_PITCH := Vector2(1.18, 0.9)
## Mana that comes in: per second when it is as strong as it gets, and what is heard of it by one who only stands still.
const FULL_RATE := 3.4
const AT_REST := 0.3

## Breathing guidance that can be heard; the player may turn it off (shell/settings_book.gd).
var breath_heard := true
var _lab
var _voices
## What still has to sound: [seconds left, sound, place, decibels, pitch].
var _coming: Array = []
var _calm := 0.0
var _store := 0
var _level := 1
var _breathing := ""
## What is looked at closely, or was a moment ago.
var _read := ""

func _init(lab, voices) -> void:
	_lab = lab
	_voices = voices
	drop()

func play(events: Array) -> void:
	for event in events:
		if event.status == "refused": refuse(event.source)
		elif event.kind == "heat": _heat(event)
		elif event.kind == "push": _push(event)

func refuse(at: Vector3) -> void:
	_voices.play("refused", at)

func step(delta: float) -> void:
	for row in _coming: row[0] -= delta
	for row in _coming.filter(func(r: Array) -> bool: return r[0] <= 0.0): _voices.play(row[1], row[2], row[3], row[4])
	_coming = _coming.filter(func(r: Array) -> bool: return r[0] > 0.0)
	_voices.hold("fires", _fires())
	_cultivate()

## A load or a reset: nothing that was on its way arrives, and what is full is not news.
func drop() -> void:
	_coming.clear()
	_store = _lab.model.capacity()
	_level = _lab.model.growth().level
	_calm = _lab.model.calm()

func _heat(event: Dictionary) -> void:
	var landing: Array = LANDING.get(event.band, LANDING.cool)
	var db := _louder(event.energy, HeatFx.USUAL_ENERGY)
	_voices.play("heat_gather", event.source)
	_coming.append([HeatFx.LANDS, landing[0], event.target, landing[1] + db, landing[2]])
	var steam: float = Materials.of(event.material).steam
	if event.band != "cool" and steam >= STEAMS: _coming.append([HeatFx.LANDS + STEAM_AFTER, "steam", event.target, 5.0 * (steam - 1.0), 1.0])

func _push(event: Dictionary) -> void:
	var db := _louder(event.impulse, PushFx.USUAL_IMPULSE)
	_voices.play("push", event.source, db)
	_voices.play("push_weight", event.source, db * 1.3)

static func _louder(amount: float, usual: float) -> float:
	return clampf(PER_DOUBLING * log(maxf(amount, 0.01) / usual) / log(2.0), -MOST, MOST)

## Everything that burns now, as loud as its flames are high. What is looked at closely is heard past the silent world.
func _fires() -> Dictionary:
	# until the world is all back, or the fire would be gone for a moment
	if _lab.inspect.id != "": _read = _lab.inspect.id
	elif _lab.inspect.amount == 0.0: _read = ""
	var out := {}
	for slot in _lab.fx.blaze.slots:
		if slot.level <= 0.0 or not is_instance_valid(_lab.objects.get(slot.id)): continue
		out["fire:" + slot.id] = {"sound": "fire_small", "level": slot.level, "at": _lab.objects[slot.id].to_global(slot.spot),
			"pitch": lerpf(FIRE_PITCH.x, FIRE_PITCH.y, clampf(slot.size, 0.0, 1.0)), "bus": Buses.WORLD if slot.id == _read else Buses.AIR}
	return out

func _cultivate() -> void:
	var sitting = _lab.cultivation
	var calm: float = _lab.model.calm()
	if calm >= 1.0 and _calm < 1.0: _voices.play_flat("ring_full")
	_calm = calm
	if _lab.model.capacity() > _store:
		# a new level has a sound of its own, with its words (interface_sounds.gd)
		var level: int = _lab.model.growth().level
		if level == _level: _voices.play_flat("store_grew")
		_level = level
	_store = _lab.model.capacity()
	var rate: float = _lab.model.flow(sitting.place.id, sitting.place.reach, sitting.posture) * sitting.TICKS_PER_SECOND
	var comes: bool = _lab.model.mana < _lab.model.capacity() and sitting.posture != sitting.Model.MOVING
	var level: float = sqrt(clampf(rate / FULL_RATE, 0.0, 1.0)) * lerpf(AT_REST, 1.0, sitting.seat) if comes else 0.0
	_voices.hold("mana", {"mana": {"sound": "mana_flow", "level": level}})
	_breathe("" if not sitting.seated or not breath_heard else "breath_in" if sitting.breath.inhaling else "breath_out")

## A breath that begins before the last one has ended takes over from it.
func _breathe(now: String) -> void:
	if now == _breathing: return
	if _breathing != "": _voices.hush(_breathing, 0.7)
	_breathing = now
	if now != "": _voices.play_flat(now)
