extends SceneTree
## Runs the language-neutral scenario (terrain-core-dotnet/scenarios/terrain-contract.json) against one backend and
## writes the normalized trace the comparator reads.
##   godot --headless --path <project> --script <this file> -- <backend.gd path> <scenario.json> <trace-out.json>
## The backend is loaded by absolute path so the same runner serves the hand-made sandbox project and this one.
var checks := 0
var failures := 0
var backend
var trace: Array = []
var timing: Array = []
var saved := {}

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if ok: print("PASS ", label)
	else:
		failures += 1
		print("FAIL ", label)

static func v3(a: Array) -> Vector3i:
	return Vector3i(int(a[0]), int(a[1]), int(a[2]))

static func vec(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))

func ray_text(z: Variant) -> String:
	return "miss" if z == null else "hit z=%.3f" % z

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		push_error("usage: -- <backend.gd> <scenario.json> <trace.json>")
		quit(2); return
	var scenario: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	backend = load(args[0]).new()
	backend.host = self
	print("BACKEND ", backend.NAME, " on Godot ", Engine.get_version_info().string)
	await backend.setup()
	var fails_before := 0
	var consistency_bad := 0
	var consistency_runs := 0
	var idx := 0
	for step in scenario.steps:
		var op: String = step.op
		var observed := ""
		var expected := ""
		var t0 := Time.get_ticks_usec()
		match op:
			"solid":
				observed = str(backend.is_solid(v3(step.cell))).to_lower()
				expected = str(step.expect).to_lower()
			"edit":
				observed = backend.edit(v3(step.cell), step.solid)
				expected = step.expect
			"edit_box":
				observed = backend.edit_box(v3(step.min), v3(step.max), step.solid)
				expected = step.expect
			"ray":
				expected = ray_text(float(step.expect.z)) if step.expect.hit else "miss"
				# Edits reach physics asynchronously on the plugin backends: poll until the expectation holds.
				var deadline := Time.get_ticks_msec() + 30000
				while true:
					observed = ray_text(backend.ray(vec(step.from), vec(step.to)))
					if observed == expected or Time.get_ticks_msec() > deadline: break
					await physics_frame
			"edit_count":
				observed = str(backend.edit_count())
				expected = str(int(step.expect))
			"export":
				observed = backend.export_json()
				saved[step.save_as] = observed
				expected = observed if backend.edit_count() == int(step.expect_edits) else "<edit count mismatch>"
			"export_equals":
				observed = str(backend.export_json() == saved[step.name]).to_lower()
				expected = "true"
			"new_session":
				await backend.new_session()
				observed = "ok"; expected = "ok"
			"import_saved":
				observed = _import_text(backend.import_data(JSON.parse_string(saved[step.name])))
				expected = _import_expect(step.expect)
			"import":
				var data: Variant
				if step.has("raw"):
					var j := JSON.new()
					data = j.data if j.parse(step.raw) == OK else null
				else:
					data = step.delta
				observed = _import_text(backend.import_data(data))
				expected = _import_expect(step.expect)
			"import_generated":
				var many := []
				for n in 16 * 7 * 16 + 1: many.append([1, 1, 1, true])
				observed = _import_text(backend.import_data({"version": 1, "baseline": "field-lab-v1", "edits": many}))
				expected = _import_expect(step.expect)
			_:
				push_error("unknown op " + op)
		await backend.settle()
		if not backend.REPORTS_REASONS and observed.begins_with("refused:") and expected.begins_with("refused:"):
			# Normalize: a backend that only returns bool cannot name the reason; the trace marks it "?".
			observed = "refused:?"; expected = "refused:?"
		if op == "ray": timing.append({"step": idx, "ms": (Time.get_ticks_usec() - t0) / 1000.0})
		trace.append(observed)
		if observed != expected:
			failures += 1; checks += 1
			print("FAIL step %d %s expected [%s] observed [%s] (%s)" % [idx, op, expected.left(80), observed.left(80), step.get("note", step.get("label", ""))])
		var bad: int = backend.consistency()
		if bad >= 0:
			consistency_runs += 1
			consistency_bad += bad
		idx += 1
	check(failures == fails_before, "%s: %d scenario steps match their expectations" % [backend.NAME, idx])
	if consistency_runs > 0:
		check(consistency_bad == 0, "%s: engine state equals the delta model after every step (%d full sweeps, %d mismatching cells)" % [backend.NAME, consistency_runs, consistency_bad])
	await backend.extra_checks(self)
	await backend.teardown()
	var out := FileAccess.open(args[2], FileAccess.WRITE)
	out.store_string(JSON.stringify({"backend": backend.NAME, "reports_reasons": backend.REPORTS_REASONS, "steps": trace, "ray_latency_ms": timing}))
	out.close()
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)

func _import_text(r: Dictionary) -> String:
	return "accepted:ok" if r.accepted else "refused:" + r.reason

func _import_expect(e: Dictionary) -> String:
	return "accepted:ok" if e.accepted else "refused:" + e.reason
