extends RefCounted
## The player's "reduce flashes" setting. First match wins: the environment variable MAO_REDUCE_FLASHES (0 or 1), the player's
## own choice kept in user://, then the project setting mao/fx/reduce_flashes. It is a display setting and never part of a save.
const FILE := "user://mao-display.cfg"
const SECTION := "effects"
const KEY := "reduce_flashes"

static func reduce_flashes() -> bool:
	var env := OS.get_environment("MAO_REDUCE_FLASHES")
	if env != "": return env != "0"
	var config := ConfigFile.new()
	if config.load(FILE) == OK and config.has_section_key(SECTION, KEY) and config.get_value(SECTION, KEY) is bool: return config.get_value(SECTION, KEY)
	return bool(ProjectSettings.get_setting("mao/fx/reduce_flashes", false))

static func set_reduce_flashes(on: bool) -> void:
	var config := ConfigFile.new()
	config.load(FILE)  # keeps whatever else is stored; a missing file is simply created
	config.set_value(SECTION, KEY, on)
	if config.save(FILE) != OK: push_warning("could not store the reduce-flashes setting")
