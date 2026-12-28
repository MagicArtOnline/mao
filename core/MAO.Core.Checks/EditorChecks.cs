using System.Text.Json.Nodes;
using MAO.Core;

/// <summary>The spell workbench's model (core/MAO.Core/Graph/GraphEditor.cs), headless: no view, no engine.</summary>
static class EditorChecks
{
    static string Json(SpellGraph g) => GraphJson.ToJson(g).ToJsonString();

    public static bool Run()
    {
        var h = new Harness("GRAPH-EDITOR");

        // ---- palette
        var kinds = EditorCatalog.Kinds().Select(k => k.Kind).ToList();
        h.Check(kinds.SequenceEqual(new[] { "start@1", "const@1", "find@1", "read@1", "read@2", "compare@1", "when@1", "wait@1", "wait@2",
            "heat@1", "push@1", "channel@1", "anchor@1", "remember@2", "recall@1", "recall@2" }), "palette lists the registry's executable kinds (remember@1 is reserved and absent): " + string.Join(",", kinds));
        var allDefaultsOk = true;
        foreach (var k in EditorCatalog.Kinds())
        {
            var e = new GraphEditor();
            var r = k.Kind == "start@1" ? new GraphEditResult(GraphReason.None) : e.AddNode(k.Kind, 0, 0, "x");
            if (!r.Ok) { allDefaultsOk = false; continue; }
            // Only the node's own parameters are in question: BadParam would name it.
            var v = e.Validate();
            if (v.Reason == GraphReason.BadParam) allDefaultsOk = false;
        }
        h.Check(allDefaultsOk, "every palette kind added with its defaults passes the registry's parameter check (the spec table cannot drift)");
        h.Check(new GraphEditor().AddNode("remember@1").Reason == GraphReason.ReservedNodeKind &&
                new GraphEditor().AddNode("frob@1").Reason == GraphReason.UnknownNodeKind &&
                new GraphEditor().AddNode("heat@7").Reason == GraphReason.UnknownNodeVersion, "reserved, unknown kind and unknown version refused with their reasons");

        // ---- GS21 as editor operations
        var ed = new GraphEditor();
        var built = EditorExamples.KeepWarm(ed);
        var graph = ed.ToSpellGraph();
        h.Check(built.Ok && ed.Validate().Ok, "keep-warm controller built from editor operations validates: " + built.Text);
        var scenarios = JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "SCENARIOS.json")))!["scenarios"]!.AsArray();
        var gs21 = scenarios.First(s => s!["id"]!.GetValue<string>() == "GS21")!;
        var wanted = gs21["steps"]![0]!["ops"]![0]!["graph"]!.ToJsonString();
        h.Check(Json(graph) == JsonNode.Parse(wanted)!.ToJsonString(), "its serialisation equals GS21's graph exactly (nodes and edges, in order)");
        var copy = JsonNode.Parse(gs21.ToJsonString())!;
        copy["steps"]![0]!["ops"]![0]!["graph"] = JsonNode.Parse(Json(graph));
        var errors = new List<string>();
        ScenarioRunner.RunOne(copy, errors);
        foreach (var x in errors.Take(3)) Console.WriteLine("     " + x);
        h.Check(errors.Count == 0, "GS21 run with the editor's graph matches all 13 beats of the scenario");
        // non-vacuity helper: one wire moved must break the scenario
        var broken = new GraphEditor();
        EditorExamples.KeepWarm(broken);
        broken.SetInput("whi.cond", "c1.result");
        var copy2 = JsonNode.Parse(gs21.ToJsonString())!;
        copy2["steps"]![0]!["ops"]![0]!["graph"] = JsonNode.Parse(Json(broken.ToSpellGraph()));
        var errors2 = new List<string>();
        ScenarioRunner.RunOne(copy2, errors2);
        h.Check(broken.Validate().Ok && errors2.Count > 0, "a rewired controller still validates but no longer matches GS21 (the comparison can fail)");

        // ---- refusals with reasons
        var e2 = new GraphEditor();
        e2.AddNode("find@1", 0, 0, "f"); e2.AddNode("read@1", 0, 0, "r"); e2.AddNode("heat@1", 0, 0, "h"); e2.AddNode("wait@1", 0, 0, "w");
        e2.AddNode("const@1", 0, 0, "k"); e2.AddNode("compare@1", 0, 0, "c");
        void Refused(GraphEditResult r, GraphReason reason, string? where, string label) =>
            h.Check(!r.Ok && r.Reason == reason && r.Where == where, $"{label}: {r.Text}");
        var before = Json(e2.ToSpellGraph());
        Refused(e2.Connect("r.obs", "h.target"), GraphReason.TypeMismatch, "r.obs>h.target", "an observation into a target port");
        Refused(e2.Connect("f.target", "h.in"), GraphReason.TypeMismatch, "f.target>h.in", "a target into a flow port");
        Refused(e2.Connect("h.in", "w.in"), GraphReason.UnknownPort, "h.in>w.in", "an input used as a source");
        Refused(e2.Connect("f.target", "r.nope"), GraphReason.UnknownPort, "f.target>r.nope", "a port that does not exist");
        Refused(e2.Connect("f.target", "zz.target"), GraphReason.DanglingEdge, "f.target>zz.target", "a node that does not exist");
        Refused(e2.Connect("k.value", "c.lhs"), GraphReason.TypeMismatch, "k.value>c.lhs", "a temperature into an observation port");
        h.Check(e2.Connect("f.target", "h.target").Ok, "a matching connection is accepted");
        Refused(e2.Connect("f.target", "h.target"), GraphReason.MultipleInputs, "h.target", "a second source for one input");
        Refused(e2.AddNode("heat@1", 0, 0, "h"), GraphReason.DuplicateNodeId, "h", "a duplicate id");
        Refused(e2.AddNode("heat@1", 0, 0, "Bad Id"), GraphReason.BadNodeId, "Bad Id", "a bad id");
        Refused(e2.SetParam("w", "nope", 1L), GraphReason.BadParam, "w.nope", "a parameter the kind does not have");
        Refused(e2.RemoveNode("zz"), GraphReason.DanglingEdge, "zz", "removing a missing node");
        h.Check(Json(e2.ToSpellGraph()) == before.Replace("\"edges\":[]", "\"edges\":[{\"from\":\"f.target\",\"to\":\"h.target\"}]"),
            "refused operations changed nothing");
        var full = new GraphEditor();
        for (var i = full.Nodes.Count; i < GraphLimits.MaxNodes; i++) full.AddNode("anchor@1");
        Refused(full.AddNode("anchor@1"), GraphReason.TooManyNodes, null, "a 25th node");
        // SetInput: replace as one undo step, refusal leaves the old wire
        var e3 = new GraphEditor();
        e3.AddNode("find@1", 0, 0, "f1"); e3.AddNode("find@1", 0, 0, "f2"); e3.AddNode("heat@1", 0, 0, "h");
        e3.Connect("f1.target", "h.target");
        h.Check(e3.SetInput("h.target", "f2.target").Ok && e3.SourceOf("h.target") == "f2.target" && e3.Edges.Count == 1, "SetInput replaces the source");
        e3.Undo();
        h.Check(e3.SourceOf("h.target") == "f1.target" && e3.Edges.Count == 1, "one undo restores the previous source");
        h.Check(!e3.SetInput("h.target", "start.out").Ok && e3.SourceOf("h.target") == "f1.target", "a refused SetInput keeps the old wire");
        h.Check(e3.SetInput("h.target", null).Ok && e3.SourceOf("h.target") == null, "SetInput null clears the input");

        // ---- undo / redo
        var u = new GraphEditor();
        h.Check(!u.CanUndo && !u.CanRedo && !u.Undo() && !u.Redo(), "a fresh document has nothing to undo or redo");
        u.AddNode("heat@1", 5, 6, "h");
        u.AddNode("find@1", 0, 0, "f");
        u.Connect("f.target", "h.target");
        u.SetParam("f", "id", "amber");
        var full4 = Json(u.ToSpellGraph());
        u.MoveNode("h", 99, 98);
        h.Check(u.PositionOf("h") == (99, 98), "move changes the position");
        u.RemoveNode("f");
        h.Check(u.Nodes.Count == 2 && u.Edges.Count == 0, "removing a node removes its edges");
        u.Undo();
        h.Check(Json(u.ToSpellGraph()) == full4 && u.PositionOf("h") == (99, 98), "undo restores node, edge and params; a move is not an undo step");
        u.Undo(); u.Undo(); u.Undo(); u.Undo();
        h.Check(u.Nodes.Count == 1 && u.Nodes[0].Id == "start" && !u.CanUndo, "undo back to the start node, history exhausted");
        for (var i = 0; i < 4; i++) u.Redo();
        h.Check(Json(u.ToSpellGraph()) == full4 && u.CanRedo, "redo replays to the same document (the removal is still redoable)");
        u.Undo();
        u.AddNode("anchor@1");
        h.Check(!u.CanRedo, "a new edit clears the redo stack");
        var many = new GraphEditor();
        for (var i = 0; i < GraphEditor.MaxHistory + 50; i++) { many.SetParam("start", "x", 1L); many.AddNode("anchor@1"); many.RemoveNode("anchor"); }
        var steps = 0; while (many.Undo()) steps++;
        h.Check(steps == GraphEditor.MaxHistory, "history is bounded at " + GraphEditor.MaxHistory);

        // ---- validator reasons, verbatim
        var v1 = new GraphEditor();
        v1.AddNode("heat@1", 0, 0, "h");
        h.Check(GraphEditResult.Format(v1.Validate().Reason, v1.Validate().Where) == "MissingInput at h.in", "validator reason and place verbatim: " + GraphEditor.Describe(v1.Validate()));
        v1.Connect("start.out", "h.in");
        h.Check(GraphEditor.Describe(v1.Validate()) == "MissingInput at h.target", "next missing input named: " + GraphEditor.Describe(v1.Validate()));
        v1.AddNode("find@1", 0, 0, "f"); v1.Connect("f.target", "h.target");
        h.Check(v1.Validate().Ok && GraphEditor.Describe(v1.Validate()) == "ok", "a complete graph validates");
        v1.AddNode("wait@1", 0, 0, "w"); v1.SetParam("w", "beats", 0L);
        h.Check(GraphEditor.Describe(v1.Validate()) == "BadParam at w", "a bad parameter value is the validator's: " + GraphEditor.Describe(v1.Validate()));
        v1.SetParam("w", "beats", 1L);
        v1.AddNode("wait@1", 0, 0, "w2"); v1.Connect("w.out", "w2.in"); v1.Connect("w2.out", "w.in");
        h.Check(v1.Validate().Reason == GraphReason.Cycle, "a cycle is the validator's: " + GraphEditor.Describe(v1.Validate()));
        var v2 = new GraphEditor(); v2.RemoveNode("start");
        h.Check(v2.Validate().Reason == GraphReason.StartCount, "no start node: StartCount");

        // ---- round trip and load
        var rt = new GraphEditor();
        EditorExamples.KeepWarm(rt);
        var parsed = GraphJson.Parse(JsonNode.Parse(Json(rt.ToSpellGraph())))!;
        var lay = new Dictionary<string, (int X, int Y)>();
        foreach (var n in rt.Nodes) lay[n.Id] = rt.PositionOf(n.Id);
        var back = new GraphEditor();
        h.Check(back.Load(parsed, lay).Ok && Json(back.ToSpellGraph()) == Json(rt.ToSpellGraph()) && back.PositionOf("hb") == rt.PositionOf("hb"),
            "serialise, parse, load: same graph and layout");
        back.Undo();
        h.Check(back.Nodes.Count == 1, "loading is one undo step");
        var auto = new GraphEditor();
        auto.Load(parsed);
        h.Check(auto.PositionOf("ha").X > auto.PositionOf("wt").X && auto.PositionOf("wt").X > auto.PositionOf("start").X, "a graph without layout is laid out by depth");
        var snapshot = Json(auto.ToSpellGraph());
        GraphEditResult L(string nodes, string edges, string schema = "mao.spellgraph/1") =>
            auto.Load(GraphJson.Parse(JsonNode.Parse("{\"schema\":\"" + schema + "\",\"nodes\":[" + nodes + "],\"edges\":[" + edges + "]}")), null);
        Refused(L("{\"id\":\"start\",\"kind\":\"start@1\"}", "", "mao.spellgraph/2"), GraphReason.UnknownSchema, null, "load: a newer schema");
        Refused(L("{\"id\":\"x\",\"kind\":\"frob@1\"}", ""), GraphReason.UnknownNodeKind, "x", "load: an unknown kind");
        Refused(L("{\"id\":\"x\",\"kind\":\"remember@1\"}", ""), GraphReason.ReservedNodeKind, "x", "load: a reserved kind");
        Refused(L("{\"id\":\"x\",\"kind\":\"heat@1\",\"params\":{\"q\":1}}", ""), GraphReason.BadParam, "x.q", "load: a parameter outside the palette");
        Refused(L("{\"id\":\"start\",\"kind\":\"start@1\"},{\"id\":\"h\",\"kind\":\"heat@1\"}", "{\"from\":\"start.out\",\"to\":\"h.target\"}"),
            GraphReason.TypeMismatch, "start.out>h.target", "load: an edge with mismatched types");
        h.Check(Json(auto.ToSpellGraph()) == snapshot, "refused loads changed nothing");
        h.Check(L("{\"id\":\"start\",\"kind\":\"start@1\"},{\"id\":\"h\",\"kind\":\"heat@1\"}", "").Ok && auto.Validate().Reason == GraphReason.MissingInput,
            "a draft that fails a global rule loads, and the validator then names it");

        // ---- the local-rule invariant under random operations (seeded)
        var rnd = new Random(7);
        var fz = new GraphEditor();
        var fzOk = true;
        var names = EditorCatalog.Kinds().Select(k => k.Kind).Where(k => k != "start@1").ToArray();
        for (var i = 0; i < 4000 && fzOk; i++)
        {
            var ends = new List<string>();
            foreach (var n in fz.Nodes) { ends.Add(n.Id + ".out"); ends.Add(n.Id + ".in"); ends.Add(n.Id + ".target"); ends.Add(n.Id + ".obs"); ends.Add(n.Id + ".value"); ends.Add(n.Id + ".lhs"); ends.Add(n.Id + ".rhs"); ends.Add(n.Id + ".cond"); ends.Add(n.Id + ".done"); ends.Add(n.Id + ".yes"); }
            switch (rnd.Next(7))
            {
                case 0: fz.AddNode(names[rnd.Next(names.Length)]); break;
                case 1: if (fz.Nodes.Count > 0) fz.RemoveNode(fz.Nodes[rnd.Next(fz.Nodes.Count)].Id); break;
                case 2: case 3: if (ends.Count > 0) fz.Connect(ends[rnd.Next(ends.Count)], ends[rnd.Next(ends.Count)]); break;
                case 4: if (fz.Edges.Count > 0) { var e = fz.Edges[rnd.Next(fz.Edges.Count)]; fz.Disconnect(e.From, e.To); } break;
                case 5: fz.Undo(); break;
                default: fz.Redo(); break;
            }
            var r = fz.Validate().Reason;
            if (r is GraphReason.UnknownPort or GraphReason.TypeMismatch or GraphReason.MultipleInputs or GraphReason.DanglingEdge
                or GraphReason.Malformed or GraphReason.UnknownNodeKind or GraphReason.BadNodeId or GraphReason.DuplicateNodeId) fzOk = false;
        }
        h.Check(fzOk, "4000 random operations never leave a port, type, single-input or id fault for the validator to find");

        // ---- run through the core, a refused cast never debits
        var run = new GraphEditor();
        EditorExamples.HeatAfterWait(run);
        var m = new MagicModel();
        var cast = m.Spawn(run.ToSpellGraph(), "amber", new Env(true));
        m.Advance(1, new Env(true));
        var t2 = m.Advance(2, new Env(true));
        h.Check(cast.Accepted && t2.Rows.Count == 1 && t2.Rows[0].Node == "h" && t2.Rows[0].Status == CastStatus.Applied && m.Mana == 98,
            "the heat-after-wait example runs on the beat clock: one heat at beat 2, debited once");
        var bad = new GraphEditor(); bad.AddNode("heat@1", 0, 0, "h");
        var m2 = new MagicModel();
        var refused = m2.Spawn(bad.ToSpellGraph(), "amber", new Env(true));
        h.Check(!refused.Accepted && refused.Status == CastStatus.GraphInvalid && refused.Reason == GraphReason.MissingInput && m2.Mana == 100 && m2.CastCount == 0,
            "an invalid editor graph is refused by the core: reason MissingInput, mana and cast count untouched");
        EditorOrderChecks.Run(h);
        return h.Report();
    }
}
