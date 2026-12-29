extends RefCounted
## The player's settings: one table (ROWS) of what there is, their values, and their own versioned file. It knows nothing of windows or
## worlds; settings_apply.gd makes the values true. To add a setting: a row here, its words in scripts/workbench_text.gd (set_<id> and
## set_<id>_hint), and a line in settings_apply.gd.
##
## Row: page; kind "toggle", "choice" (options: [[value, text key, text arguments?], ...]) or "range" (from, to, step, show: format of the number, times: what it
## is multiplied with to be read); default. next_world: true when it takes effect with the next world. owner: a script that keeps the value itself, with the names of its
## static functions to read and write it, and of its constants for the limits and the default; a row whose owner does not exist in this build is not there.
const Controls = preload("res://scripts/controls.gd")
const FxSettings := "res://look/fx/fx_settings.gd"
const ViewSettings := "res://view/view_settings.gd"
const FILE := "user://mao-settings.cfg"
const VERSION := 1
const PAGES := ["picture", "view", "sound", "comfort", "world"]
const ROWS := {
	"window": {"page": "picture", "kind": "choice", "default": "windowed", "options": [["windowed", "window_windowed"], ["borderless", "window_borderless"], ["fullscreen", "window_fullscreen"]]},
	"quality": {"page": "picture", "kind": "choice", "default": "high", "options": [["low", "quality_low"], ["medium", "quality_medium"], ["high", "quality_high"]]},
	"render_scale": {"page": "picture", "kind": "range", "default": 1.0, "from": 0.5, "to": 1.0, "step": 0.05, "times": 100.0, "show": "%d%%"},
	"vsync": {"page": "picture", "kind": "toggle", "default": true},
	"frame_limit": {"page": "picture", "kind": "choice", "default": 0, "options": [[0, "limit_none"], [30, "limit_fps", [30]], [60, "limit_fps", [60]], [90, "limit_fps", [90]], [120, "limit_fps", [120]], [144, "limit_fps", [144]], [240, "limit_fps", [240]]]},
	"brightness": {"page": "picture", "kind": "range", "default": 1.0, "from": 0.7, "to": 1.5, "step": 0.05, "times": 100.0, "show": "%d%%"},
	"mouse_speed": {"page": "view", "kind": "range", "default": 1.0, "from": 0.1, "to": 4.0, "step": 0.05, "times": 100.0, "show": "%d%%"},
	"invert_y": {"page": "view", "kind": "toggle", "default": false},
	"fov": {"page": "view", "kind": "range", "default": 75.0, "from": 55.0, "to": 95.0, "step": 1.0, "times": 1.0, "show": "%d°"},
	"third_person": {"page": "view", "kind": "toggle", "default": "THIRD_PERSON_BY_DEFAULT", "owner": ViewSettings, "read": "third_person", "write": "set_third_person"},
	"view_distance": {"page": "view", "kind": "range", "default": "USUAL_DISTANCE", "from": "MIN_DISTANCE", "to": "MAX_DISTANCE", "step": 0.1, "times": 1.0, "show": "%.1f m", "owner": ViewSettings, "read": "distance", "write": "set_distance"},
	"right_shoulder": {"page": "view", "kind": "toggle", "default": true, "owner": ViewSettings, "read": "right_shoulder", "write": "set_right_shoulder"},
	"volume_master": {"page": "sound", "kind": "range", "default": 1.0, "from": 0.0, "to": 1.0, "step": 0.05, "times": 100.0, "show": "%d%%"},
	"volume_world": {"page": "sound", "kind": "range", "default": 1.0, "from": 0.0, "to": 1.0, "step": 0.05, "times": 100.0, "show": "%d%%"},
	"volume_magic": {"page": "sound", "kind": "range", "default": 1.0, "from": 0.0, "to": 1.0, "step": 0.05, "times": 100.0, "show": "%d%%"},
	"volume_interface": {"page": "sound", "kind": "range", "default": 1.0, "from": 0.0, "to": 1.0, "step": 0.05, "times": 100.0, "show": "%d%%"},
	"breath_sound": {"page": "sound", "kind": "toggle", "default": true},
	"mono": {"page": "sound", "kind": "toggle", "default": false},
	"ui_scale": {"page": "comfort", "kind": "range", "default": 1.0, "from": 0.8, "to": 1.6, "step": 0.1, "times": 100.0, "show": "%d%%"},
	"reduce_flashes": {"page": "comfort", "kind": "toggle", "default": false, "owner": FxSettings, "read": "reduce_flashes", "write": "set_reduce_flashes", "env": "MAO_REDUCE_FLASHES"},
	"camera_shake": {"page": "comfort", "kind": "range", "default": 1.0, "from": 0.0, "to": 1.0, "step": 0.1, "times": 100.0, "show": "%d%%"},
	"land": {"page": "world", "kind": "choice", "default": "open", "options": [["open", "land_open"], ["closed", "land_closed"]], "next_world": true, "env": "MAO_LAND", "argument": "--land="},
}

signal changed(id: String)

## Where the window was, for window_keeper.gd: {size, position, screen, maximized}.
var place := {}
var _values := {}
## A file of a newer build is kept beside ours instead of being written over.
var _newer := 0
var _file: String

func _init(file: String = FILE) -> void:
	_file = file
	_read()

## The settings of a page that do something in this build and this start.
static func on_page(page: String) -> Array:
	return ROWS.keys().filter(func(id: String) -> bool: return ROWS[id].page == page and available(id))

## False when its owner is not in this build, or when the way the game was started has already decided it.
static func available(id: String) -> bool:
	var row: Dictionary = ROWS[id]
	if row.has("owner") and not ResourceLoader.exists(row.owner): return false
	if row.has("env") and OS.get_environment(row.env) != "": return false
	return not row.has("argument") or not Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with(row.argument))

static func default_of(id: String) -> Variant:
	var row: Dictionary = ROWS[id]
	return _constants(row.owner).get(row.default) if row.has("owner") and row.default is String else row.default

static func _constants(owner: String) -> Dictionary:
	return (load(owner) as GDScript).get_script_constant_map()

## The two ends of a range; an owner's limits are named constants of its script.
static func limits(id: String) -> Vector2:
	var row: Dictionary = ROWS[id]
	if row.from is String:
		var constants := _constants(row.owner)
		return Vector2(constants[row.from], constants[row.to])
	return Vector2(row.from, row.to)

func value(id: String) -> Variant:
	var row: Dictionary = ROWS[id]
	if row.has("owner"): return load(row.owner).call(row.read) if ResourceLoader.exists(row.owner) else default_of(id)
	return _values.get(id, row.default)

## Takes a value that fits the row; anything else changes nothing and gives false.
func set_value(id: String, wanted: Variant) -> bool:
	if not ROWS.has(id) or not fits(id, wanted): return false
	if value(id) == wanted: return true
	var row: Dictionary = ROWS[id]
	if row.has("owner"): load(row.owner).call(row.write, wanted)
	else: _values[id] = wanted
	changed.emit(id)
	return true

static func fits(id: String, wanted: Variant) -> bool:
	var row: Dictionary = ROWS[id]
	match row.kind:
		"toggle": return wanted is bool
		"choice": return row.options.any(func(option: Array) -> bool: return typeof(option[0]) == typeof(wanted) and option[0] == wanted)
	if not (wanted is float or wanted is int) or not is_finite(wanted): return false
	var ends := limits(id)
	return wanted >= ends.x - 0.0001 and wanted <= ends.y + 0.0001

func reset(page: String) -> void:
	for id in on_page(page): set_value(id, default_of(id))

# ------------------------------------------------------------------ the file

func _read() -> void:
	var config := ConfigFile.new()
	if config.load(_file) != OK: return
	var version: Variant = config.get_value("file", "version", 0)
	if not version is int or version < 1 or version > VERSION:
		_newer = version if version is int else 0
		push_warning("settings file of version %s is not used" % str(version))
		return
	for id in ROWS:
		if ROWS[id].has("owner") or not config.has_section_key("settings", id): continue
		var stored: Variant = config.get_value("settings", id)
		if fits(id, stored): _values[id] = stored
	var where: Variant = config.get_value("window", "place", {})
	if where is Dictionary: place = where
	var keys: Variant = config.get_value("controls", "keys", {})
	if keys is Dictionary: Controls.restore(keys)

func save() -> bool:
	if _newer > VERSION: DirAccess.rename_absolute(ProjectSettings.globalize_path(_file), ProjectSettings.globalize_path("%s.v%d" % [_file, _newer]))
	_newer = 0
	var config := ConfigFile.new()
	config.set_value("file", "version", VERSION)
	for id in _values: config.set_value("settings", id, _values[id])
	config.set_value("window", "place", place)
	config.set_value("controls", "keys", Controls.changed())
	if config.save(_file + ".tmp") == OK and DirAccess.rename_absolute(ProjectSettings.globalize_path(_file + ".tmp"), ProjectSettings.globalize_path(_file)) == OK: return true
	push_warning("could not store the settings")
	return false
