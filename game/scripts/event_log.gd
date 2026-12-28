extends RefCounted
## A local, opt-in event log for lab sessions. OFF unless you turn it on; it never sends anything anywhere: there is no
## network code in this file and none is reachable from it. When on, it appends one JSON object per line to a file in
## the game's own user data folder (user://mao-lab-events.jsonl), keeps that file under a size cap and rotates it once.
##
## Turn it on with the environment variable MAO_LAB_LOG=1, or the command-line user argument  -- --mao-log  (after the
## "--" that separates game arguments). Nothing else enables it.
##
## What a line holds: a sequence number, an event name, and small fields chosen by the caller: outcome ("ok" or
## "refused"), a stable refusal code, a beat number, an instance number, a node count. It never holds file paths, user or
## machine names, text the player typed, graph contents or timestamps. A caller that tries to pass a long free-text
## value gets it dropped (see _clean): only short code-shaped strings and numbers get through.
##
## Lab experiment: the format is mao.lablog/1 and has no stability promise beyond that.
const FORMAT := "mao.lablog/1"
const DEFAULT_PATH := "user://mao-lab-events.jsonl"
const MAX_BYTES := 262144
const MAX_VALUE_LENGTH := 40

static var _shared: RefCounted = null

var enabled := false
var path := DEFAULT_PATH
var max_bytes := MAX_BYTES
var seq := 0
var dropped := 0

## The log the lab writes to. Created once, from the environment and the command line.
static func shared() -> RefCounted:
	if _shared == null:
		_shared = load("res://scripts/event_log.gd").new()
		_shared.enabled = _requested()
	return _shared

## Tests (and nothing else) replace the shared log with a configured one.
static func use(log: RefCounted) -> void:
	_shared = log

static func _requested() -> bool:
	if OS.get_environment("MAO_LAB_LOG") in ["1", "true", "yes"]: return true
	return "--mao-log" in OS.get_cmdline_user_args()

## Record one event. fields: String / int / float / bool values only; anything else, and any string that is not short and
## code-shaped, is dropped and counted, never written. Does nothing when the log is off.
func record(event: String, fields: Dictionary = {}) -> void:
	if not enabled: return
	var line := {"v": FORMAT, "seq": seq, "event": event}
	seq += 1
	for key in fields:
		var value: Variant = _clean(fields[key])
		if value == null:
			dropped += 1
		else:
			line[str(key)] = value
	_append(JSON.stringify(line))

## Only numbers, booleans and short strings made of letters, digits, underscore, dot, dash and ">" (ids like "h.target>c.in"
## and codes). Spaces and slashes are not allowed, so a sentence or a path cannot pass.
static func _clean(value: Variant) -> Variant:
	if value is bool or value is int: return value
	if value is float: return value if is_finite(value) else null
	if value is String or value is StringName:
		var text := str(value)
		if text.length() > MAX_VALUE_LENGTH: return null
		for i in text.length():
			var c := text.unicode_at(i)
			var ok := (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c in [95, 46, 45, 62, 64]
			if not ok: return null
		return text
	return null

func _append(line: String) -> void:
	var size := 0
	if FileAccess.file_exists(path):
		var existing := FileAccess.open(path, FileAccess.READ)
		if existing != null:
			size = existing.get_length()
			existing.close()
	if size + line.length() + 1 > max_bytes:
		_rotate()
	var file := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if file == null: return
	file.seek_end()
	file.store_line(line)
	file.close()

## Keep one previous file: <path>.1 is replaced by the full file, and a fresh file starts. Total disk use stays under
## twice max_bytes.
func _rotate() -> void:
	var old := path + ".1"
	if FileAccess.file_exists(old): DirAccess.remove_absolute(ProjectSettings.globalize_path(old))
	DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(old))
