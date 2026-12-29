extends RefCounted
## How the player likes to look at the world: first or third person, how far behind, over which shoulder. Kept in user:// with the other
## display settings (look/fx/fx_settings.gd); never part of a save, and no rule reads it.
const FILE := "user://mao-display.cfg"
const SECTION := "view"
## What a player who never chose gets (D161).
const THIRD_PERSON_BY_DEFAULT := true
## The same for tests and pictures that place the camera by hand: they set it to false, and no player's file is touched.
static var starts_in_third := THIRD_PERSON_BY_DEFAULT
## Metres from the shoulder to the camera.
const MIN_DISTANCE := 1.0
const MAX_DISTANCE := 4.5
const USUAL_DISTANCE := 2.8

static func third_person() -> bool: return _read("third_person", starts_in_third)
static func set_third_person(on: bool) -> void: _write("third_person", on)

static func distance() -> float: return clampf(_read("distance", USUAL_DISTANCE), MIN_DISTANCE, MAX_DISTANCE)
static func set_distance(metres: float) -> void: _write("distance", clampf(metres, MIN_DISTANCE, MAX_DISTANCE))

static func right_shoulder() -> bool: return _read("right_shoulder", true)
static func set_right_shoulder(on: bool) -> void: _write("right_shoulder", on)

static func _read(key: String, otherwise: Variant) -> Variant:
	var config := ConfigFile.new()
	if config.load(FILE) != OK: return otherwise
	var value: Variant = config.get_value(SECTION, key, otherwise)
	return value if typeof(value) == typeof(otherwise) else otherwise

static func _write(key: String, value: Variant) -> void:
	var config := ConfigFile.new()
	config.load(FILE)  # keeps whatever else is stored; a missing file is simply created
	config.set_value(SECTION, key, value)
	if config.save(FILE) != OK: push_warning("could not store the view setting '%s'" % key)
