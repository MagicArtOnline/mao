extends SceneTree
## Magic Graph v1 through the C# bridge (marshalling only; the logic is covered by MAO.Core.Checks).
var checks := 0
var finished := 0
var failures := 0

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

const GRAPH_WAIT_HEAT := '{"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1"},{"id":"w","kind":"wait@1","params":{"beats":2}},{"id":"h","kind":"heat@1"}],"edges":[{"from":"start.out","to":"w.in"},{"from":"w.out","to":"h.in"},{"from":"f.target","to":"h.target"}]}'
# GS03's graph: a gate on a fresh read of the target, a push on yes, a heat on no.
const GRAPH_SENSED := '{"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1"},{"id":"r","kind":"read@1","params":{"property":"temperature"}},{"id":"k","kind":"const@1","params":{"type":"temperature","value":50}},{"id":"c","kind":"compare@1","params":{"op":"lt"}},{"id":"g","kind":"when@1"},{"id":"push","kind":"push@1"},{"id":"heat","kind":"heat@1"}],"edges":[{"from":"f.target","to":"r.target"},{"from":"r.obs","to":"c.lhs"},{"from":"k.value","to":"c.rhs"},{"from":"c.result","to":"g.cond"},{"from":"start.out","to":"g.in"},{"from":"g.yes","to":"push.in"},{"from":"f.target","to":"push.target"},{"from":"g.no","to":"heat.in"},{"from":"f.target","to":"heat.target"}]}'
const GRAPH_BAD := '{"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"h","kind":"heat@1"}],"edges":[{"from":"start.out","to":"h.in"}]}'

const GRAPH_REPEAT := '{"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1"},{"id":"w","kind":"wait@2","params":{"beats":1,"repeat":3}},{"id":"h","kind":"heat@1"}],"edges":[{"from":"start.out","to":"w.in"},{"from":"w.out","to":"h.in"},{"from":"f.target","to":"h.target"}]}'
const GRAPH_TOO_MANY := '{"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1"},{"id":"w","kind":"wait@2","params":{"beats":1,"repeat":17}},{"id":"h","kind":"heat@1"}],"edges":[{"from":"start.out","to":"w.in"},{"from":"w.out","to":"h.in"},{"from":"f.target","to":"h.target"}]}'
const GRAPH_CONFLICT := '{"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1"},{"id":"r","kind":"read@1","params":{"property":"temperature"}},{"id":"m1","kind":"remember@2","params":{"cell":"c"}},{"id":"m2","kind":"remember@2","params":{"cell":"c"}}],"edges":[{"from":"start.out","to":"m1.in"},{"from":"start.out","to":"m2.in"},{"from":"f.target","to":"r.target"},{"from":"r.obs","to":"m1.value"},{"from":"r.obs","to":"m2.value"}]}'
const GRAPH_MEMORY := '{"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1"},{"id":"r","kind":"read@1","params":{"property":"temperature"}},{"id":"m","kind":"remember@2","params":{"cell":"seen"}},{"id":"w","kind":"wait@2","params":{"beats":2,"repeat":1}},{"id":"h","kind":"heat@1"}],"edges":[{"from":"start.out","to":"m.in"},{"from":"start.out","to":"w.in"},{"from":"w.out","to":"h.in"},{"from":"f.target","to":"r.target"},{"from":"f.target","to":"h.target"},{"from":"r.obs","to":"m.value"}]}'

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var model = load("res://adapters/magic_model.gd").new()
	# Json.parse_string yields floats for numbers: "beats": 2 arrives as 2.0 and must still be accepted.
	var graph: Dictionary = JSON.parse_string(GRAPH_WAIT_HEAT)
	var cast: Dictionary = model.cast_graph(graph, "amber", true)
	check(cast.accepted and cast.instance == 1 and cast.rows.is_empty() and model.mana == 100 and model.cast_count == 1,
		"graph with a wait is accepted, nothing applied at beat 0 (JSON floats read as integers)")
	var early: Dictionary = model.advance(1, true)
	check(early.rows.is_empty() and model.beat() == 1 and model.mana == 100, "beat 1: nothing due, nothing debited")
	var due: Dictionary = model.advance(2, true)
	check(due.rows.size() == 1 and due.rows[0].node == "h" and due.rows[0].status == "ok" and due.rows[0].cost == 2
		and due.rows[0].energy == 20 and model.mana == 98 and model.targets.amber.temperature == 30,
		"beat 2: the heat fires once and is debited")
	check(model.advance(3, true).rows.is_empty() and model.mana == 98, "beat 3: no second firing")
	var bad: Dictionary = model.cast_graph(JSON.parse_string(GRAPH_BAD), "amber", true)
	check(not bad.accepted and bad.reason == "MissingInput" and bad.rows[0].status == "graph invalid"
		and model.cast_count == 1 and model.mana == 98, "invalid graph is refused with its reason, nothing counted")
	var junk: Dictionary = model.cast_graph({"nodes": 5}, "amber", true)
	check(not junk.accepted and junk.reason == "UnknownSchema" and model.cast_count == 1, "junk dictionary is refused, not a crash")
	# The bridge follows the approved boundary clock (D141, D147): a decision made from a fresh reading is requested for the next
	# boundary, and time cannot be jumped.
	var sensed = load("res://adapters/magic_model.gd").new()
	var gate: Dictionary = sensed.cast_graph(JSON.parse_string(GRAPH_SENSED), "amber", true)
	check(gate.accepted and gate.rows.is_empty() and gate.decisions.size() == 1 and gate.decisions[0].decision == "yes" and sensed.mana == 100,
		"a push decided from a fresh read is not executed in the boundary of the reading (D141)")
	var jump: Dictionary = sensed.advance(3, true)
	check(jump.advance == "NotConsecutive" and jump.rows.is_empty() and sensed.beat() == 0 and sensed.mana == 100 and sensed.active_instances() == 1,
		"a jump of three boundaries is refused and changes nothing (D147)")
	var landed: Dictionary = sensed.advance(1, true)
	check(landed.advance == "Advanced" and landed.rows.size() == 1 and landed.rows[0].action == "push" and sensed.mana == 99 and sensed.active_instances() == 0,
		"the next boundary executes the push once, without a new decision")
	check(sensed.advance(1, true).advance == "NotForward" and sensed.mana == 99, "the boundary just passed is never replayed")
	# A save taken while a reaction is requested carries it; the loaded model executes it once at its boundary (D141, DESIGN 14).
	var saved_gate = load("res://adapters/magic_model.gd").new()
	saved_gate.cast_graph(JSON.parse_string(GRAPH_SENSED), "amber", true)
	var gate_save: Dictionary = bytes_to_var(var_to_bytes(saved_gate.snapshot()))
	var loaded_gate = load("res://adapters/magic_model.gd").new()
	check(loaded_gate.restore(gate_save) and loaded_gate.snapshot() == gate_save and loaded_gate.mana == 100 and loaded_gate.active_instances() == 1,
		"a save with a requested reaction restores exactly: nothing executed, nothing debited by the load")
	var after_load: Dictionary = loaded_gate.advance(1, true)
	check(after_load.rows.size() == 1 and after_load.rows[0].action == "push" and loaded_gate.mana == 99 and loaded_gate.advance(2, true).rows.is_empty(),
		"the loaded model executes the requested push exactly once at its boundary")
	var legacy: Array = model.cast(["heat", "push"], "slate", true, true)
	check(legacy[0].status == "ok" and legacy[1].status == "ok" and model.mana == 95, "legacy cast still works next to graph casts")
	var late: Dictionary = model.advance(4, false)
	check(late.rows.is_empty(), "advance with no active instance changes nothing")
	# Repeat and memory nodes reach the core as plain data (JSON floats for repeat/beats arrive as integers).
	var rep = load("res://adapters/magic_model.gd").new()
	var many: Dictionary = rep.cast_graph(JSON.parse_string(GRAPH_TOO_MANY), "slate", true)
	check(not many.accepted and many.reason == "TooManyRepeats" and rep.cast_count == 0 and rep.mana == 100,
		"repeat above the bound is refused with its reason, nothing counted")
	check(rep.cast_graph(JSON.parse_string(GRAPH_REPEAT), "slate", true).accepted, "wait@2 with repeat 3 is accepted")
	var fired := 0
	for b in range(1, 6):
		fired += rep.advance(b, true).rows.size()
	check(fired == 3 and rep.mana == 94 and rep.targets.slate.temperature == 35, "repeat 3 heats exactly three times, each debited")
	var conflict: Dictionary = rep.cast_graph(JSON.parse_string(GRAPH_CONFLICT), "slate", true)
	finished += 1
	check(conflict.accepted and conflict.rows.size() == 2 and conflict.rows[0].status == "memory conflict"
		and conflict.rows[1].status == "memory conflict" and conflict.rows[0].cost == 0 and rep.mana == 94,
		"two writers to one cell: both refused with a readable status, nothing debited")
	# ---- snapshot of a running spell (DESIGN 10; the lab save carries this dictionary) ----
	_persistence()
	_thermal()
	# A script error ends a function early and the run would still print a passing count: count the end of each part.
	check(finished == 3, "every part of this suite ran to its end")
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)

# ---- thermal zones and typed observations (D145): the bridge passes on exactly what the runtime produced ----
func _read_graph(kind: String, zone: String) -> Dictionary:
	return JSON.parse_string('{"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1","params":{"id":"%s"}},{"id":"r","kind":"%s","params":{"property":"temperature"}},{"id":"k","kind":"const@1","params":{"type":"temperature","value":50}},{"id":"c","kind":"compare@1","params":{"op":"lt"}},{"id":"g","kind":"when@1"}],"edges":[{"from":"f.target","to":"r.target"},{"from":"r.obs","to":"c.lhs"},{"from":"k.value","to":"c.rhs"},{"from":"c.result","to":"g.cond"},{"from":"start.out","to":"g.in"}]}' % [zone, kind])

func _thermal() -> void:
	var m = _fresh()
	var typed: Dictionary = m.cast_graph(_read_graph("read@2", "potside"), "amber", true)
	var r: Dictionary = typed.reads[0]
	check(typed.accepted and r.region == "potside" and r.method == "touch.band3" and r.sampled_at == 0 and r.valid_for == 3
		and r.band == "cold" and r.lo == 0 and r.hi == 49 and not r.absent and r.reason == "" and r.because == "",
		"a typed read reaches the adapter with its zone, method, sample boundary, validity and range")
	var no_exact := true
	for k in r: if str(r[k]) == "20": no_exact = false
	check(no_exact, "the exact temperature is in none of the observation fields")
	var inside: Dictionary = m.cast_graph(_read_graph("read@2", "water"), "amber", true).reads[0]
	check(inside.absent and inside.reason == "NotAccessible" and inside.because == "cannot be reached by touch" and inside.region == "water",
		"the interior zone is unknown with its reason and the plain words for it")
	var lost: Dictionary = m.cast_graph(_read_graph("read@2", "potside"), "amber", false).reads[0]
	check(lost.absent and lost.reason == "NoContact" and lost.because == "no contact", "no contact is unknown with its reason")
	var old: Dictionary = m.cast_graph(_read_graph("read@1", "potside"), "amber", true).reads[0]
	check(not old.has("method") and not old.has("region") and old.band == "cold", "a legacy read keeps exactly its old keys")
	# One zone is heated; the model records that zone only, in a version 3 snapshot, and restores it.
	var h = JSON.parse_string('{"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1","params":{"id":"potside"}},{"id":"h","kind":"heat@1"}],"edges":[{"from":"start.out","to":"h.in"},{"from":"f.target","to":"h.target"}]}')
	var heated: Dictionary = m.cast_graph(h, "amber", true)
	check(heated.rows[0].status == "ok" and m.zones.keys() == ["potside"] and m.zones.potside.temperature == 26 and not m.targets.has("potside")
		and m.targets.values().all(func(t: Dictionary) -> bool: return t.temperature == 20) and m.snapshot().targets.size() == 3 and not m.snapshot().has("bodies"),
		"a heat lands on one zone: 20 + 20 / 3, the other zones and the bodies are not recorded or changed")
	var water = JSON.parse_string('{"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1","params":{"id":"water"}},{"id":"h","kind":"heat@1"}],"edges":[{"from":"start.out","to":"h.in"},{"from":"f.target","to":"h.target"}]}')
	var mana: int = m.mana
	var refused: Dictionary = m.cast_graph(water, "amber", true)
	check(refused.rows[0].status == "not accessible" and refused.rows[0].code == "ZoneNotAccessible" and m.mana == mana and not m.zones.has("water"),
		"a heat on the interior zone is refused by name and debits nothing")
	var snap: Dictionary = m.snapshot()
	check(snap.version == 3 and snap.zones.potside.temperature == 26 and snap.zones.potside.capacity == 3, "the snapshot carries the changed zone as version 3")
	var twin = _fresh()
	check(twin.restore(snap) and twin.zones == m.zones and twin.snapshot() == snap, "the zone restores to the same snapshot")
	var bad: Dictionary = snap.duplicate(true)
	bad.zones.potside.capacity = 99
	check(not twin.restore(bad) and twin.snapshot() == snap, "a zone with another capacity is refused and the live state is unchanged")
	bad = snap.duplicate(true)
	bad.version = 1
	check(not twin.restore(bad) and twin.snapshot() == snap, "a zone in a version 1 snapshot is refused")
	# A typed memory cell keeps what it says about itself across a save.
	var cellg = JSON.parse_string('{"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1","params":{"id":"potside"}},{"id":"r","kind":"read@2","params":{"property":"temperature"}},{"id":"m","kind":"remember@2","params":{"cell":"c"}},{"id":"w","kind":"wait@1","params":{"beats":5}},{"id":"h","kind":"heat@1"}],"edges":[{"from":"start.out","to":"m.in"},{"from":"f.target","to":"r.target"},{"from":"r.obs","to":"m.value"},{"from":"m.done","to":"w.in"},{"from":"w.out","to":"h.in"},{"from":"f.target","to":"h.target"}]}')
	var keep = _fresh()
	keep.cast_graph(cellg, "amber", true)
	keep.advance(1, true)
	var ksnap: Dictionary = keep.snapshot()
	var cell: Dictionary = ksnap.instances[0].cells.c
	check(ksnap.version == 3 and cell.region == "potside" and cell.method == "touch.band3" and cell.valid_for == 3 and not cell.has("reason"),
		"a typed cell is saved with its zone, method and validity")
	var again = _fresh()
	check(again.restore(ksnap) and again.snapshot() == ksnap, "the typed cell restores to the same snapshot")
	var bad_cell: Dictionary = ksnap.duplicate(true)
	bad_cell.instances[0].cells.c.method = "x-ray"
	check(not again.restore(bad_cell) and again.snapshot() == ksnap, "a typed cell with an unknown method is refused whole")
	finished += 1

func _fresh():
	return load("res://adapters/magic_model.gd").new()

func _rows(trace: Dictionary) -> String:
	var out := []
	for r in trace.rows: out.append("%s:%s:%d" % [r.node, r.status, r.cost])
	return ",".join(out)

func _persistence() -> void:
	var idle = _fresh()
	check(idle.snapshot().keys() == ["version", "mana", "cast_count", "targets"] and idle.snapshot().version == 1,
		"a model with no running spell still snapshots as the old version 1 shape")
	# The uninterrupted reference and the interrupted run share the same casts and beats.
	var whole = _fresh()
	whole.cast_graph(JSON.parse_string(GRAPH_REPEAT), "slate", true)
	var wrows := []
	for b in range(1, 6): wrows.append(_rows(whole.advance(b, true)))
	var part = _fresh()
	part.cast_graph(JSON.parse_string(GRAPH_REPEAT), "slate", true)
	part.advance(1, true)
	var snap: Dictionary = part.snapshot()
	check(snap.version == 3 and snap.beat == 1 and snap.next_instance_id == 2 and snap.instances.size() == 1
		and snap.instances[0].status == "active" and snap.instances[0].pending.size() == 1
		and snap.instances[0].pending[0].to == "w.in",
		"a running repeat spell snapshots as version 3 with its instance and pending tick")
	check(snap.instances[0].pending[0].left == 1 and snap.instances[0].pending[0].due == 2 and snap.instances[0].context.target == "slate",
		"the tick carries its remaining count, due beat and the instance its target")
	# A save file is var_to_bytes data: the same dictionary must survive that round trip.
	var loaded: Dictionary = bytes_to_var(var_to_bytes(snap))
	var back = _fresh()
	check(back.restore(loaded), "the snapshot restores into a fresh model after a bytes round trip")
	check(back.mana == part.mana and back.cast_count == 1 and back.beat() == 1 and back.active_instances() == 1
		and back.snapshot() == snap, "restored model: same mana, counter, beat, instance; snapshot equals the saved one")
	var brows := []
	for b in range(2, 6): brows.append(_rows(back.advance(b, true)))
	check(brows == wrows.slice(1) and back.mana == whole.mana and back.cast_count == whole.cast_count
		and back.targets == whole.targets and back.snapshot() == whole.snapshot(),
		"after the restore the loop gives exactly the uninterrupted rows (no replay, no double debit)")
	check(back.mana == 94 and back.targets.slate.temperature == 35, "three ticks in total, each debited once")
	# F9 on the same model that ran on: rolled back to the saved beat, one instance.
	part.advance(2, true)
	check(part.restore(loaded) and part.beat() == 1 and part.mana == 98 and part.active_instances() == 1 and part.cast_count == 1,
		"restore into the model that already ran on rolls it back (one instance, one cast)")
	# Memory cells and a dormant instance.
	var mem = _fresh()
	mem.cast_graph(JSON.parse_string(GRAPH_MEMORY), "amber", true)
	var msnap: Dictionary = mem.snapshot()
	check(msnap.instances[0].cells.has("seen") and msnap.instances[0].cells.seen.band == "cold" and msnap.version == 3,
		"a remembered cell is part of the snapshot")
	var mback = _fresh()
	check(mback.restore(bytes_to_var(var_to_bytes(msnap))) and mback.snapshot() == msnap, "memory cell snapshot round trip is equal")
	var old: Dictionary = msnap.duplicate(true)
	old.instances[0].graph.nodes[5].kind = "heat@0"
	var dormant = _fresh()
	check(dormant.restore(old) and dormant.active_instances() == 0 and dormant.mana == 100 and dormant.snapshot().instances[0].status == "dormant"
		and dormant.snapshot().instances[0].reason == "UnknownNodeVersion" and dormant.snapshot().instances[0].cells.has("seen"),
		"an unsupported node version restores the world and keeps the instance dormant with its cell")
	check(_rows(dormant.advance(1, true)) == "" and _rows(dormant.advance(2, true)) == "" and dormant.mana == 100,
		"a dormant instance never acts")
	# Refusals: the whole snapshot, the live model untouched.
	var live = _fresh()
	live.cast_graph(JSON.parse_string(GRAPH_REPEAT), "slate", true)
	live.advance(1, true)
	var before: Dictionary = live.snapshot()
	var variants := {}
	var v: Dictionary
	v = before.duplicate(true); v.version = 4; variants["version 4"] = v
	v = before.duplicate(true); v.mana = 101; variants["mana above the pool"] = v
	v = before.duplicate(true); v.instances[0].pending[0].due = 1; variants["tick not in the future"] = v
	v = before.duplicate(true); v.instances[0].pending[0].left = 9; variants["tick count above repeat"] = v
	v = before.duplicate(true); v.instances[0].pending[0].to = "zz.in"; variants["tick on a missing input"] = v
	v = before.duplicate(true); v.instances[0].cells = {"ghost": {"band": "cold", "lo": 0, "hi": 49, "beat": 0}}; variants["cell the graph never names"] = v
	v = before.duplicate(true); v.instances[0].graph.edges.append({"from": "h.done", "to": "w.in"}); variants["cyclic graph"] = v
	v = before.duplicate(true); v.instances[0].pending = []; variants["active without pending"] = v
	v = before.duplicate(true); v.instances[0].status = "sleeping"; variants["unknown status"] = v
	v = before.duplicate(true); v.instances = "none"; variants["instances not a list"] = v
	v = before.duplicate(true); v.instances[0].graph = 5; variants["graph not a dictionary"] = v
	v = before.duplicate(true); v.instances[0].pending[0].due = "2"; variants["due as text"] = v
	v = before.duplicate(true); v.erase("beat"); variants["missing beat"] = v
	v = before.duplicate(true); v.instances[0].id = 7; variants["instance id not below next_instance_id"] = v
	v = before.duplicate(true); v.version = 1; variants["version 1 that carries runtime state"] = v
	for label in variants:
		check(not live.restore(variants[label]) and live.snapshot() == before and live.active_instances() == 1 and live.mana == 98,
			"refused, live model unchanged: " + label)
	check(live.restore(before), "the untouched snapshot is still accepted (the refusals above are the field's doing)")
	finished += 1
