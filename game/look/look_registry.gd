extends RefCounted
## Chooses the active look. One name decides: set forced (tests, the screenshot tool), else the environment variable
## MAO_LOOK, else the project setting mao/look/name, else DEFAULT. An unknown name falls back to DEFAULT with a warning.
const LOOKS := {
	"station": "res://look/station.gd",
	"voxel_placeholder": "res://look/voxel_placeholder.gd",
	"toon_soft": "res://look/toon_soft.gd",
}
## The look used when nothing asks for another one.
const DEFAULT := "station"
static var forced := ""

static func names() -> Array:
	return LOOKS.keys()

static func requested() -> String:
	if forced != "": return forced
	var env := OS.get_environment("MAO_LOOK")
	if env != "": return env
	return str(ProjectSettings.get_setting("mao/look/name", DEFAULT))

static func create(name: String = "") -> RefCounted:
	var wanted := name if name != "" else requested()
	if not LOOKS.has(wanted):
		push_warning("Unknown look '%s'; using %s" % [wanted, DEFAULT])
		wanted = DEFAULT
	return (load(LOOKS[wanted]) as GDScript).new()
