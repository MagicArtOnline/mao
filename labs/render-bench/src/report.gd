extends RefCounted
## Builds, checks and writes the results. Holds no user name, machine name or full path by design:
## only values listed here are written.

const SCHEMA := "mao-render-bench/1"
const TOP := {
	"schema": TYPE_STRING, "status": TYPE_STRING, "valid_for_performance": TYPE_BOOL, "notes": TYPE_ARRAY,
	"when_utc": TYPE_STRING, "bench_version": TYPE_STRING, "engine": TYPE_STRING, "build": TYPE_STRING,
	"system": TYPE_DICTIONARY, "renderer": TYPE_DICTIONARY, "run": TYPE_DICTIONARY,
	"segments": TYPE_ARRAY, "terrain_edit": TYPE_DICTIONARY,
}
const SEGMENT := {
	"id": TYPE_STRING, "label": TYPE_STRING, "time_of_day": TYPE_STRING, "settings": TYPE_DICTIONARY,
	"frame_ms": TYPE_DICTIONARY, "gpu_ms": TYPE_DICTIONARY, "cpu_render_ms": TYPE_DICTIONARY,
	"draw_calls": TYPE_INT, "primitives": TYPE_INT, "video_mem_mb": TYPE_FLOAT, "texture_mem_mb": TYPE_FLOAT,
	"buffer_mem_mb": TYPE_FLOAT, "pipeline_compilations": TYPE_INT, "avg_ms_vs_base": TYPE_FLOAT,
}
const STATS := ["count", "avg", "p50", "p95", "p99", "worst_1pct_avg", "max"]
const RENDERER := ["method", "requested_driver", "driver", "fallback", "adapter", "adapter_type", "api_version", "driver_version"]
const STATUSES := ["complete", "aborted", "fallback_to_opengl"]


## Returns a list of problems; empty means valid. Works on fresh data and on parsed JSON (where ints are floats).
static func validate(r: Dictionary) -> PackedStringArray:
	var bad := PackedStringArray()
	_check(r, TOP, "", bad)
	if not bad.is_empty():
		return bad
	if r.schema != SCHEMA:
		bad.append("schema is " + str(r.schema))
	if not r.status in STATUSES:
		bad.append("unknown status " + str(r.status))
	for k in RENDERER:
		if not r.renderer.has(k):
			bad.append("renderer." + k + " missing")
	for k in ["render_resolution", "measure_seconds", "vsync"]:
		if not r.run.has(k):
			bad.append("run." + k + " missing")
	if r.status == "complete" and r.segments.is_empty():
		bad.append("complete run without segments")
	for i in r.segments.size():
		var s: Dictionary = r.segments[i]
		var where := "segments[%d]." % i
		_check(s, SEGMENT, where, bad)
		for part in ["frame_ms", "gpu_ms", "cpu_render_ms"]:
			for k in STATS:
				if not s.get(part, {}).has(k):
					bad.append(where + part + "." + k + " missing")
		var f: Dictionary = s.get("frame_ms", {})
		if f.has("p99") and not (f.p50 <= f.p95 and f.p95 <= f.p99 and f.p99 <= f.max):
			bad.append(where + "frame_ms percentiles out of order")
	if r.status == "complete":
		for k in ["edit_only", "edit_and_toggle", "median_frame_ms", "method"]:
			if not r.terrain_edit.has(k):
				bad.append("terrain_edit." + k + " missing")
	return bad


static func _check(d: Dictionary, spec: Dictionary, where: String, bad: PackedStringArray) -> void:
	for k in spec:
		if not d.has(k):
			bad.append(where + k + " missing")
			continue
		var t := typeof(d[k])
		var ok: bool = t == spec[k] or (t in [TYPE_INT, TYPE_FLOAT] and spec[k] in [TYPE_INT, TYPE_FLOAT])
		if not ok:
			bad.append(where + k + " has the wrong type")


## Words that would identify a person or a machine and therefore must not appear in the files.
static func private_words() -> PackedStringArray:
	var out := PackedStringArray()
	for k in ["USERNAME", "USER", "LOGNAME", "COMPUTERNAME", "HOSTNAME", "USERPROFILE", "HOME"]:
		var w := OS.get_environment(k)
		if w.length() >= 4 and not w.to_lower() in ["user", "root", "admin", "runner"]:
			out.append(w)
	out.append(OS.get_user_data_dir())
	out.append(OS.get_executable_path().get_base_dir())
	return out


static func leaks(text: String) -> PackedStringArray:
	var found := PackedStringArray()
	var low := text.to_lower().replace("\\\\", "\\")
	for w in private_words():
		if low.contains(w.to_lower()) or low.contains(w.to_lower().replace("\\", "/")):
			found.append("a private word of %d letters" % w.length())
	return found


static func table(r: Dictionary) -> String:
	var o := PackedStringArray()
	o.append("MAO render bench " + str(r.bench_version) + "   " + str(r.when_utc) + " UTC   status: " + str(r.status))
	for note in r.notes:
		o.append("NOTE: " + str(note))
	o.append("Graphics: %s (%s)  driver %s" % [r.renderer.adapter, r.renderer.adapter_type, r.renderer.driver_version])
	o.append("Renderer: %s on %s %s (asked for %s)" % [r.renderer.method, r.renderer.driver, r.renderer.api_version, r.renderer.requested_driver])
	o.append("System:   %s, %s, %s threads" % [r.system.get("os", "?"), r.system.get("cpu", "?"), str(r.system.get("cpu_threads", "?"))])
	o.append("Picture:  %s, vsync %s, %s s per segment, engine %s (%s)" % [r.run.render_resolution, r.run.vsync, str(r.run.measure_seconds), r.engine, r.build])
	o.append("")
	o.append("%-50s %8s %8s %8s %8s %9s %8s %7s %9s %8s" % ["segment (milliseconds)", "avg", "p95", "p99", "GPU avg", "vs base", "CPU avg", "draws", "prims", "VRAM MB"])
	o.append("-".repeat(132))
	for s in r.segments:
		o.append("%-50s %8.2f %8.2f %8.2f %8.2f %+9.2f %8.2f %7d %8.2fM %8.0f" % [s.label, s.frame_ms.avg, s.frame_ms.p95, s.frame_ms.p99,
			s.gpu_ms.avg, s.avg_ms_vs_base, s.cpu_render_ms.avg, s.draw_calls, s.primitives / 1e6, s.video_mem_mb])
	if r.terrain_edit.has("edit_only"):
		o.append("")
		o.append("Terrain edited while running, SDFGI on (median frame %.2f ms):" % r.terrain_edit.median_frame_ms)
		for k in [["edit_only", "edit only, bounce light left stale"], ["edit_and_toggle", "edit, then SDFGI off and on"]]:
			var e: Dictionary = r.terrain_edit[k[0]]
			o.append("  %-40s worst frame %7.2f ms   typical worst %7.2f ms   frames over 33 ms: %d" % [k[1], e.worst_ms, e.median_worst_ms, e.frames_over_33ms])
	o.append("")
	o.append("16.6 ms = 60 pictures a second. 'vs base' is the added average frame time. GPU avg is the engine's own viewport timer.")
	return "\n".join(o) + "\n"


## Writes both files into the first writable folder. Returns {ok, dir, json, txt, error}.
static func save(r: Dictionary, dirs: PackedStringArray) -> Dictionary:
	var problems := validate(r)
	var json := JSON.stringify(r, "  ", false)
	var txt := table(r)
	problems.append_array(leaks(json + txt))
	if not problems.is_empty():
		return {"ok": false, "error": "results refused: " + ", ".join(problems)}
	var stamp: String = str(r.when_utc).replace(":", "").replace("-", "").replace(" ", "-")
	var stem := "mao-bench-%s-%s" % [stamp, r.renderer.driver]
	for d in dirs:
		if DirAccess.make_dir_recursive_absolute(d) != OK:
			continue
		if _write(d.path_join(stem + ".json"), json) and _write(d.path_join(stem + ".txt"), txt.replace("\n", "\r\n")):
			return {"ok": true, "dir": ProjectSettings.globalize_path(d), "json": d.path_join(stem + ".json"), "txt": d.path_join(stem + ".txt"), "error": ""}
	return {"ok": false, "error": "no writable folder"}


static func _write(path: String, text: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	return FileAccess.get_file_as_bytes(path).size() == text.to_utf8_buffer().size()
