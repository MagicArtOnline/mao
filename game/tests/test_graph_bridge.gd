extends SceneTree
## Magic Graph v1 through the C# bridge (marshalling only; the logic is covered by MAO.Core.Checks).
var checks := 0
var failures := 0

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

const GRAPH_WAIT_HEAT := '{"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1"},{"id":"w","kind":"wait@1","params":{"beats":2}},{"id":"h","kind":"heat@1"}],"edges":[{"from":"start.out","to":"w.in"},{"from":"w.out","to":"h.in"},{"from":"f.target","to":"h.target"}]}'
const GRAPH_BAD := '{"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"h","kind":"heat@1"}],"edges":[{"from":"start.out","to":"h.in"}]}'

const GRAPH_REPEAT := '{"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1"},{"id":"w","kind":"wait@2","params":{"beats":1,"repeat":3}},{"id":"h","kind":"heat@1"}],"edges":[{"from":"start.out","to":"w.in"},{"from":"w.out","to":"h.in"},{"from":"f.target","to":"h.target"}]}'
const GRAPH_TOO_MANY := '{"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1"},{"id":"w","kind":"wait@2","params":{"beats":1,"repeat":17}},{"id":"h","kind":"heat@1"}],"edges":[{"from":"start.out","to":"w.in"},{"from":"w.out","to":"h.in"},{"from":"f.target","to":"h.target"}]}'
const GRAPH_CONFLICT := '{"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1"},{"id":"r","kind":"read@1","params":{"property":"temperature"}},{"id":"m1","kind":"remember@2","params":{"cell":"c"}},{"id":"m2","kind":"remember@2","params":{"cell":"c"}}],"edges":[{"from":"start.out","to":"m1.in"},{"from":"start.out","to":"m2.in"},{"from":"f.target","to":"r.target"},{"from":"r.obs","to":"m1.value"},{"from":"r.obs","to":"m2.value"}]}'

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
	check(conflict.accepted and conflict.rows.size() == 2 and conflict.rows[0].status == "memory conflict"
		and conflict.rows[1].status == "memory conflict" and conflict.rows[0].cost == 0 and rep.mana == 94,
		"two writers to one cell: both refused with a readable status, nothing debited")
	print("RESULT %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)
