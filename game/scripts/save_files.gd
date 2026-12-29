extends RefCounted
## Where the one save of the world is, for those who need to know without loading the world (the title screen).
const WORLD := "user://world-lab-v1.save"

static func exists() -> bool:
	return FileAccess.file_exists(WORLD)

## When it was written, in the player's own time: "2026-12-29 15:20".
static func when() -> String:
	var zone: int = Time.get_time_zone_from_system().bias * 60
	return Time.get_datetime_string_from_unix_time(FileAccess.get_modified_time(WORLD) + zone, true).left(16)
