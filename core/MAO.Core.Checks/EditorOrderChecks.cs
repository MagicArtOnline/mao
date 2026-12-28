using System.Text.Json.Nodes;
using MAO.Core;

/// <summary>
/// GRAPH-EDITOR, configuration order and semantic identity (issue 50, D148, D149 for the no-hidden-fields rule).
/// Expectations come from the approved records: geometry, zoom, alias, drawing route and edge-array order are not part
/// of what a spell does; a declared consumer order is, and an authorized edit of it is a visible, undoable semantic edit.
/// </summary>
static class EditorOrderChecks
{
    static string Json(SpellGraph g) => GraphJson.ToJson(g).ToJsonString();

    /// <summary>GS12's recipe built from editor operations: heat declared before push, two mana in the pool.</summary>
    static GraphEditor HeatThenPush()
    {
        var e = new GraphEditor();
        e.AddNode("find@1", 0, 0, "f"); e.AddNode("heat@1", 0, 0, "heat"); e.AddNode("push@1", 0, 0, "push");
        e.Connect("f.target", "heat.target"); e.Connect("f.target", "push.target");
        e.Connect("start.out", "heat.in"); e.Connect("start.out", "push.in");
        return e;
    }

    /// <summary>The visible outcome of one cast with 2 mana: result nodes and statuses in order, mana left.</summary>
    static string Outcome(SpellGraph g, int mana = 2)
    {
        var snap = new MagicModel().Snapshot();
        var m = new MagicModel();
        m.TryRestore(new MagicSnapshot(1, mana, 0, new Dictionary<string, TargetState>(snap.Targets)));
        var r = m.Spawn(g, "amber", new Env(true));
        return string.Join(";", r.Trace.Rows.Select(x => x.Node + ":" + x.Status + ":" + x.ManaCost)) + "|mana " + m.Mana;
    }

    static string Trace(SpellGraph g, int beats)
    {
        var m = new MagicModel();
        var r = m.Spawn(g, "slate", new Env(true));
        var lines = new List<string>();
        void Add(int b, GraphTrace t)
        {
            foreach (var x in t.Reads) lines.Add($"{b} read {x.Node} {x.Band} {x.Lo} {x.Hi}");
            foreach (var x in t.Decisions) lines.Add($"{b} when {x.Node} {x.Decision}");
            foreach (var x in t.Rows) lines.Add($"{b} row {x.Node} {x.Status} {x.ManaCost} {x.HeatEnergy}");
        }
        Add(0, r.Trace);
        for (var b = 1; b <= beats; b++) Add(b, m.Advance(b, new Env(true)));
        return string.Join("\n", lines) + "\nmana " + m.Mana;
    }

    public static void Run(Harness h)
    {
        // ---- GE-ORD-01 geometry is outside identity
        var a = HeatThenPush();
        var fp = a.SemanticFingerprint();
        a.MoveNode("heat", 900, -40);
        a.AutoLayout();
        h.Check(a.SemanticFingerprint() == fp && Json(a.ToSpellGraph()) == Json(HeatThenPush().ToSpellGraph()),
            "GE-ORD-01 dragging a card and re-laying out the canvas changes neither the semantic fingerprint nor the graph");
        h.Check(Outcome(a.ToSpellGraph()) == Outcome(HeatThenPush().ToSpellGraph()), "GE-ORD-01 the same cast result after the drag");

        // ---- GE-ORD-02 edge-array order is not semantic (fingerprint and behaviour, on a graph with real fan-out)
        var kw = new GraphEditor(); EditorExamples.KeepWarm(kw);
        var g = kw.ToSpellGraph();
        var reversed = new SpellGraph(g.Schema, g.Nodes, g.Edges!.Reverse());
        var rotated = new SpellGraph(g.Schema, g.Nodes, g.Edges!.Skip(5).Concat(g.Edges!.Take(5)));
        h.Check(GraphIdentity.Fingerprint(g) == GraphIdentity.Fingerprint(reversed) && GraphIdentity.Fingerprint(g) == GraphIdentity.Fingerprint(rotated),
            "GE-ORD-02 reversing or rotating the edge array leaves the semantic fingerprint unchanged");
        h.Check(Trace(g, 12) == Trace(reversed, 12) && Trace(g, 12) == Trace(rotated, 12),
            "GE-ORD-02 the 13-beat trace (reads, decisions, rows) of keep-warm is identical for every edge-array order");
        var hf = HeatThenPush().ToSpellGraph();
        h.Check(Outcome(hf) == Outcome(new SpellGraph(hf.Schema, hf.Nodes, hf.Edges!.Reverse())), "GE-ORD-02 the GS12 result is identical with its edges reversed");

        // ---- GE-ORD-03 fingerprint is not an equivalence claim, and it does see what is semantic
        var b = HeatThenPush(); b.SetParam("f", "id", "slate");
        h.Check(b.SemanticFingerprint() != fp, "GE-ORD-03 a parameter edit changes the fingerprint");
        var c = HeatThenPush(); c.Disconnect("start.out", "push.in");
        h.Check(c.SemanticFingerprint() != fp, "GE-ORD-03 a connection edit changes the fingerprint");
        h.Check(fp.StartsWith("g1-") && fp.Length == 3 + 16 && GraphIdentity.Fingerprint(new SpellGraph("mao.spellgraph/1", null, null)) == "malformed",
            "GE-ORD-03 versioned fingerprint text, and a malformed graph has none: " + fp);

        // ---- GE-ORD-04 stable consumer ids and the explicit order the editor shows
        var o = HeatThenPush();
        var slots = o.ConfigOrder;
        h.Check(slots.Count == 2 && slots[0] == ("c1", "heat") && slots[1] == ("c2", "push"), "GE-ORD-04 consumers get stable ids and the order lists them: " + string.Join(",", slots));
        h.Check(o.Nodes.Where(n => n.ConsumerId is null).Select(n => n.Id).SequenceEqual(new[] { "start", "f" }), "GE-ORD-04 only action nodes are consumers (start and find are not)");
        o.AddNode("push@1", 0, 0, "push2");
        h.Check(o.ConfigOrder.Count == 3 && o.ConfigOrder[2] == ("c3", "push2"), "GE-ORD-04 a new consumer joins at the end without resetting the queue");
        o.RemoveNode("heat");
        o.AddNode("heat@1", 0, 0, "heat");
        h.Check(o.ConfigOrder.Select(s => s.ConsumerId).SequenceEqual(new[] { "c2", "c3", "c4" }), "GE-ORD-04 an id of a removed consumer is never reused: " + string.Join(",", o.ConfigOrder));
        h.Check(Json(o.ToSpellGraph()).IndexOf("\"push\"", StringComparison.Ordinal) < Json(o.ToSpellGraph()).IndexOf("\"heat\"", StringComparison.Ordinal),
            "GE-ORD-04 the graph the runtime reads follows the configuration order");

        // ---- GE-ORD-05 an authorized order edit changes behaviour, is a semantic edit, and is undoable (GS12 vs GS13)
        var p = HeatThenPush();
        var before = p.SemanticFingerprint();
        var heatFirst = Outcome(p.ToSpellGraph());
        h.Check(heatFirst == "heat:Applied:2;push:InsufficientMana:0|mana 0", "GE-ORD-05 heat declared first takes the last 2 mana (GS12): " + heatFirst);
        var mv = p.MoveConsumer("c2", 0);
        h.Check(mv.Ok && p.ConfigOrder[0] == ("c2", "push") && p.SemanticFingerprint() != before, "GE-ORD-05 moving a consumer is a visible semantic edit (fingerprint changes): " + mv.Text);
        var pushFirst = Outcome(p.ToSpellGraph());
        h.Check(pushFirst == "push:Applied:1;heat:InsufficientMana:0|mana 1", "GE-ORD-05 push first wins and heat is refused (GS13): " + pushFirst);
        var gs13 = JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "SCENARIOS.json")))!["scenarios"]!.AsArray().First(s => s!["id"]!.GetValue<string>() == "GS13")!;
        var gs13Nodes = gs13["steps"]![0]!["ops"]![0]!["graph"]!["nodes"]!.AsArray().Select(n => n!["id"]!.GetValue<string>());
        h.Check(p.ToSpellGraph().Nodes!.Select(n => n!.Id).SequenceEqual(gs13Nodes), "GE-ORD-05 the edited graph's node order equals GS13's");
        h.Check(p.Undo() && p.ConfigOrder[0] == ("c1", "heat") && p.SemanticFingerprint() == before && p.Redo() && p.ConfigOrder[0] == ("c2", "push"),
            "GE-ORD-05 undo and redo cover the order edit");
        var n0 = p.ConfigOrder.ToList();
        p.Redo(); p.MoveNode("heat", 5, 5); p.AutoLayout();
        h.Check(p.ConfigOrder.SequenceEqual(n0), "GE-ORD-05 dragging and automatic layout never touch the order");
        var steps = 0; while (p.Undo()) steps++;
        h.Check(steps == 8, "GE-ORD-05 the order edit is exactly one history step (8 edits, 8 undos): " + steps);
        void Refused(GraphEditResult r, GraphReason reason, string? where, string label) =>
            h.Check(!r.Ok && r.Reason == reason && r.Where == where, $"{label}: {r.Text}");
        var q = HeatThenPush(); var qfp = q.SemanticFingerprint();
        Refused(q.MoveConsumer("c9", 0), GraphReason.BadOrder, "c9", "GE-ORD-05 an unknown consumer");
        Refused(q.MoveConsumer("c1", 2), GraphReason.BadOrder, "c1", "GE-ORD-05 a position past the end");
        Refused(q.MoveConsumer("c1", -1), GraphReason.BadOrder, "c1", "GE-ORD-05 a negative position");
        var qEdges = q.Edges.Count;
        h.Check(q.MoveConsumer("c1", 0).Ok && q.SemanticFingerprint() == qfp && q.Undo() && q.Edges.Count == qEdges - 1,
            "GE-ORD-05 a move to the same place is accepted, changes nothing and is not a history step (the next undo reverts the last connection)");

        // ---- GE-ORD-06 persistence: versioned order, migration from the current format, hostile orders refused
        var s = HeatThenPush(); s.MoveConsumer("c2", 0);
        var saved = s.ToSpellGraph();
        var order = s.ConfigOrder.ToList();
        var back = new GraphEditor();
        h.Check(back.Load(GraphJson.Parse(JsonNode.Parse(Json(saved))), null, order).Ok && back.ConfigOrder.SequenceEqual(order) &&
                Json(back.ToSpellGraph()) == Json(saved), "GE-ORD-06 saved graph plus saved order load back to the same order and graph");
        var v1 = new GraphEditor();
        var legacyGraph = GraphJson.Parse(JsonNode.Parse(Json(HeatThenPush().ToSpellGraph())))!;
        h.Check(v1.Load(legacyGraph, null, null).Ok && v1.ConfigOrder.SequenceEqual(new[] { ("c1", "heat"), ("c2", "push") }) && GraphEditor.OrderVersion == 1,
            "GE-ORD-06 migration: a format without an order takes its array order (declaration order) as the explicit order");
        var diff = new GraphEditor();
        diff.Load(legacyGraph, null, new[] { ("c7", "push"), ("c8", "heat") });
        h.Check(diff.ConfigOrder[0] == ("c7", "push") && Json(diff.ToSpellGraph()).IndexOf("\"push\"", StringComparison.Ordinal) < Json(diff.ToSpellGraph()).IndexOf("\"heat\"", StringComparison.Ordinal),
            "GE-ORD-06 a saved explicit order wins over the file's array order, and ids from the file are kept");
        diff.AddNode("heat@1", 0, 0, "h3");
        h.Check(diff.ConfigOrder[2] == ("c9", "h3"), "GE-ORD-06 new ids continue after the highest loaded id: " + string.Join(",", diff.ConfigOrder));
        var keep = Json(diff.ToSpellGraph());
        Refused(diff.Load(legacyGraph, null, new[] { ("c1", "heat") }), GraphReason.BadOrder, null, "GE-ORD-06 an order that omits a consumer");
        Refused(diff.Load(legacyGraph, null, new[] { ("c1", "heat"), ("c1", "push") }), GraphReason.BadOrder, "c1", "GE-ORD-06 a repeated consumer id");
        Refused(diff.Load(legacyGraph, null, new[] { ("c1", "heat"), ("c2", "heat") }), GraphReason.BadOrder, "heat", "GE-ORD-06 one node listed twice");
        Refused(diff.Load(legacyGraph, null, new[] { ("c1", "heat"), ("c2", "ghost") }), GraphReason.BadOrder, "ghost", "GE-ORD-06 a node that is not in the graph");
        Refused(diff.Load(legacyGraph, null, new[] { ("c1", "heat"), ("c2", "f") }), GraphReason.BadOrder, "f", "GE-ORD-06 a node that is not a consumer");
        Refused(diff.Load(legacyGraph, null, new[] { ("Bad Id", "heat"), ("c2", "push") }), GraphReason.BadOrder, "Bad Id", "GE-ORD-06 a bad consumer id");
        h.Check(Json(diff.ToSpellGraph()) == keep && diff.ConfigOrder[0].ConsumerId == "c7", "GE-ORD-06 refused loads change nothing");

        // ---- GE-TRC safe trace projection
        var run = HeatThenPush();
        var model = new MagicModel();
        var cast = model.Spawn(run.ToSpellGraph(), "amber", new Env(true));
        var ctx = new TraceContext(cast.InstanceId, GraphIdentity.Fingerprint(run.ToSpellGraph()), 0, TraceDisclosure.Full);
        var es = TraceProjection.Project(cast.Trace, ctx);
        h.Check(es.Select(x => x.Kind).SequenceEqual(new[] { TraceKind.Request, TraceKind.Result, TraceKind.Request, TraceKind.Result }) &&
                es.Select(x => x.Sequence).SequenceEqual(new[] { 0, 1, 2, 3 }), "GE-TRC-01 each action row is a request and a distinct result, in a stable numbered order: " + string.Join(",", es.Select(x => x.Kind)));
        h.Check(es[1].State == "committed" && es[1].Fields["committed.cost"] == "2" && es[1].Fields.ContainsKey("committed.effect"), "GE-TRC-01 a committed result carries its cost and effect (from the same row)");
        var again = TraceProjection.Project(cast.Trace, ctx);
        h.Check(again.Select(x => x.Kind + x.Node + x.State).SequenceEqual(es.Select(x => x.Kind + x.Node + x.State)), "GE-TRC-01 projecting twice gives the same entries (stable order)");

        // multiple instances with the same node id are told apart (the runtime does not stamp rows yet: the context supplies the instance)
        var two = new MagicModel();
        var t1 = two.Spawn(run.ToSpellGraph(), "amber", new Env(true));
        var t2 = two.Spawn(run.ToSpellGraph(), "slate", new Env(true));
        var e1 = TraceProjection.Project(t1.Trace, new TraceContext(t1.InstanceId, "r", 0, TraceDisclosure.Full));
        var e2 = TraceProjection.Project(t2.Trace, new TraceContext(t2.InstanceId, "r", 0, TraceDisclosure.Full));
        h.Check(t1.InstanceId != t2.InstanceId && e1[0].Node == e2[0].Node && e1[0].Instance != e2[0].Instance &&
                e1.Concat(e2).Select(x => (x.Instance, x.Boundary, x.Sequence)).Distinct().Count() == e1.Count + e2.Count,
            "GE-TRC-02 two instances running the same node ids stay distinguishable by (instance, boundary, sequence)");
        var stamped = new GraphTrace(); stamped.Add(new GraphRow("heat", SpellAction.Heat, CastStatus.Applied, GraphReason.None, 2, 20) { Instance = 5 });
        h.Check(TraceProjection.Project(stamped, new TraceContext(1, "r", 0, TraceDisclosure.Full))[0].Instance == 5, "GE-TRC-02 an instance the runtime stamped on a row wins over the context's");

        // refused rows: known reasons stay, engine-only ones become a safe sentence, nothing refused shows a cost
        var refused = Outcome(run.ToSpellGraph());
        var poor = new MagicModel();
        poor.TryRestore(new MagicSnapshot(1, 2, 0, new Dictionary<string, TargetState>(poor.Snapshot().Targets)));
        var rf = TraceProjection.Project(poor.Spawn(run.ToSpellGraph(), "amber", new Env(true)).Trace, ctx);
        h.Check(rf[3].State == "rejected" && rf[3].Fields["knownReason"] == "not enough mana" && !rf[3].Fields.ContainsKey("committed.cost"), "GE-TRC-03 a refusal the operator can know (own mana) is stated; a refused result commits nothing: " + refused);
        var hid = new GraphTrace();
        hid.Add(new GraphRow("h", SpellAction.Heat, CastStatus.ThermalLimit));
        hid.Add(new GraphRow("p", SpellAction.Push, CastStatus.InvalidMovementOrReaction));
        hid.Add(new GraphRow("m", SpellAction.Remember, CastStatus.MemoryConflict));
        var safe = TraceProjection.Project(hid, ctx).Where(x => x.Kind == TraceKind.Result).Select(x => x.Fields["knownReason"]).ToList();
        h.Check(safe[0] == "condition not verified" && safe[1] == "condition not verified" && safe[2] == "two writers used one memory cell",
            "GE-TRC-03 a failure only the engine knew (thermal limit, anchor validity) is shown as 'condition not verified': " + string.Join("|", safe));
        var everything = string.Join(" ", TraceProjection.Project(hid, ctx).SelectMany(x => x.Fields.Values));
        h.Check(!everything.Contains("Thermal") && !everything.Contains("Invalid") && !everything.Contains("capacity"), "GE-TRC-03 no engine status name or hidden quantity appears in any visible field");

        // reads and decisions (GS03-05, GS23): observation with band and range, condition yes/no/unknown, read time apart from apply time
        var rd = new GraphTrace();
        rd.Add(new GraphRead("r", "amber", false, "warm", 30, 49));
        rd.Add(new GraphRead("r2", "slate", true, "", 0, 0));
        rd.Add(new GraphDecision("wh", GraphCondition.Unknown));
        rd.Add(new GraphDecision("wh2", GraphCondition.Yes));
        var re = TraceProjection.Project(rd, new TraceContext(3, "r", 4, TraceDisclosure.Full));
        h.Check(re.Select(x => x.Kind).SequenceEqual(new[] { TraceKind.Read, TraceKind.Read, TraceKind.Decision, TraceKind.Decision }) && re.All(x => x.Boundary == 4 && x.Instance == 3),
            "GE-TRC-04 reads and decisions are their own kinds at their own boundary");
        h.Check(re[0].Fields["observed.band"] == "warm" && re[0].Fields["observed.range"] == "30..49" && re[1].State == "nothing to read" && !re[1].Fields.ContainsKey("observed.range"),
            "GE-TRC-04 an observation shows band and range (never a point value); an absent one says nothing was read");
        h.Check(re[2].Fields["condition"] == "unknown" && re[3].Fields["condition"] == "yes", "GE-TRC-04 a decision shows yes, no or unknown");
        var applied = TraceProjection.Project(cast.Trace, new TraceContext(1, "r", 7, TraceDisclosure.Full));
        h.Check(applied.All(x => x.Boundary == 7) && re.All(x => x.Boundary != 7), "GE-TRC-04 the boundary is the beat the entry belongs to, so the read beat and the apply beat can differ");

        // hidden fields are absent, not blanked
        var hide = TraceDisclosure.Hiding(TraceFields.ObservedTarget, TraceFields.CommittedEffect, TraceFields.CommittedCost);
        var hidden = TraceProjection.Project(cast.Trace, new TraceContext(1, "r", 0, hide)).Concat(TraceProjection.Project(rd, new TraceContext(3, "r", 4, hide))).ToList();
        h.Check(hidden.All(x => !x.Fields.ContainsKey(TraceFields.ObservedTarget) && !x.Fields.ContainsKey(TraceFields.CommittedEffect) && !x.Fields.ContainsKey(TraceFields.CommittedCost)),
            "GE-TRC-05 fields marked hidden are absent from every entry");
        h.Check(re[0].Fields.ContainsKey(TraceFields.ObservedTarget) && TraceProjection.Project(rd, new TraceContext(3, "r", 4, hide))[0].Fields.ContainsKey("observed.band"),
            "GE-TRC-05 hiding one field leaves the rest (non-vacuous: the visible run does carry the target)");
        h.Check(!hidden.SelectMany(x => x.Fields.Values).Any(v => v == "amber" || v == "slate"), "GE-TRC-05 a hidden target id appears in no value either");
        var trimmed = TraceProjection.Project(cast.Trace, new TraceContext(1, "r", 0, hide));
        h.Check(trimmed.Count == es.Count && trimmed[1].State == "committed", "GE-TRC-05 hiding a field never hides the fact that something was applied");
    }
}
