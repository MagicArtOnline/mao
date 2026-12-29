extends RefCounted
## Where the one save of the world is, for those who need to know without loading the world (the title screen).
const WORLD := "user://world-lab-v1.save"
const MAX_BYTES := 200000  # lab.gd MAX_SAVE_BYTES

static func exists() -> bool:
	return FileAccess.file_exists(WORLD)

## When it was written, in the player's own time: "2026-12-29 15:20".
static func when() -> String:
	var zone: int = Time.get_time_zone_from_system().bias * 60
	return Time.get_datetime_string_from_unix_time(FileAccess.get_modified_time(WORLD) + zone, true).left(16)

## Who the player is in the saved world, before anything of it is loaded; "" when the save does not say. Nothing is judged here.
static func person() -> String:
	var file := FileAccess.open(WORLD, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES: return ""
	var data: Variant = file.get_var(false)
	var code: Variant = data.get("person", "") if data is Dictionary else ""
	return code if code is String else ""
