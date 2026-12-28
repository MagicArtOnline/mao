extends SceneTree
## Runs contracts/parity/scenarios.json against a model that exposes
## cast / try_spend / snapshot / restore and writes normalized JSON.
## Usage: godot --headless --path <project> --script res://runner.gd -- \
##          --model=<res://... or /abs/model.gd> --scenarios=<file> --out=<file>
## The model may be the historical GDScript model or the world-lab C# bridge
## wrapper (res://core/magic_model.gd inside the generated .NET project).

func _init() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:
			args[a.get_slice("=", 0).substr(2)] = a.get_slice("=", 1)
	var text := FileAccess.get_file_as_string(args["scenarios"])
	var doc: Dictionary = _decode(JSON.parse_string(text))
	var out := {"backend": "", "scenarios": {}}
	for sc in doc.scenarios:
		var model = load(args["model"]).new()
		out.backend = model.backend_name() if model.has_method("backend_name") else "GDScript"
		out.scenarios[sc.name] = _run(model, sc)
	var f := FileAccess.open(args["out"], FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "", true))
	f.close()
	quit(0)

# JSON parsing makes every number a float. Integral floats become ints, as a
# saved game would hold them; {"$float": x} marks a number that must stay float.
func _decode(v: Variant) -> Variant:
	if v is Dictionary:
		if v.size() == 1 and v.has("$float"):
			var x: Variant = v["$float"]
			if x is String:
				return {"nan": NAN, "inf": INF}[x]
			return float(x)
		var d := {}
		for k in v: d[k] = _decode(v[k])
		return d
	if v is Array:
		var a := []
		for e in v: a.append(_decode(e))
		return a
	if v is float and floor(v) == v and absf(v) < 9e15:
		return int(v)
	return v

func _state(model) -> Dictionary:
	var s: Dictionary = model.snapshot()
	var targets := {}
	for id in s.targets:
		var t: Dictionary = s.targets[id]
		targets[id] = {"temperature": t.temperature, "capacity": t.capacity, "movable": t.movable}
	var state := {"version": s.version, "mana": s.mana, "cast_count": s.cast_count, "targets": targets}
	if s.has("zones") and not s.zones.is_empty():
		var zones := {}
		for id in s.zones:
			var z: Dictionary = s.zones[id]
			zones[id] = {"temperature": z.temperature, "capacity": z.capacity, "movable": z.movable}
		state["zones"] = zones
	return state

func _norm_rows(rows: Array) -> Array:
	var out := []
	for r in rows:
		var row := {"action": r.action, "status": r.status, "cost": r.cost}
		if r.has("energy"): row["energy"] = r.energy
		if r.has("impulse"): row["impulse"] = r.impulse
		out.append(row)
	return out

func _path_parent(root: Dictionary, path: String) -> Dictionary:
	var node := root
	var parts := path.split(".")
	for i in parts.size() - 1:
		node = node[parts[i]]
	return node

func _run(model, sc: Dictionary) -> Array:
	var log := []
	var slots := {}
	var idx := 0
	for step in sc.steps:
		var reps: int = step.get("repeat", 1)
		for _i in reps:
			var entry := {"step": idx, "op": step.op}
			idx += 1
			match step.op:
				"cast":
					entry["rows"] = _norm_rows(model.cast(step.actions, step.target, step.contact, step.get("reaction_valid", true)))
				"spend":
					entry["ok"] = model.try_spend(step.amount)
				"snapshot":
					slots[step.slot] = model.snapshot().duplicate(true)
					entry["snapshot"] = slots[step.slot].duplicate(true)
				"restore":
					var data: Dictionary
					if step.has("from"):
						data = slots[step["from"]].duplicate(true)
					else:
						data = step.data.duplicate(true)
					for p in step.get("remove", []):
						_path_parent(data, p).erase(p.get_slice(".", p.count(".")))
					var sets: Dictionary = step.get("set", {})
					for p in sets:
						_path_parent(data, p)[p.get_slice(".", p.count("."))] = sets[p]
					entry["ok"] = model.restore(data)
				"state":
					pass
			entry["state"] = _state(model)
			log.append(entry)
	return log
