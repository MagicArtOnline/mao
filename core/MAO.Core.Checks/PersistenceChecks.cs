using System.Text.Json.Nodes;
using MAO.Core;

/// <summary>
/// DESIGN 10.2 on a running controller (the GS21 keep-warm loop): a snapshot taken at ANY beat, restored into a fresh model
/// (or into a model that has run on), continues byte for byte like an uninterrupted run; mana, cast counter, memory cells and
/// pending ticks are exact; restore never replays or debits; a refused or dormant restore leaves the live state as it was.
/// The scenarios GS28-GS30 pin the same rules as data; these checks sweep every interruption point and every refusal.
/// </summary>
static class PersistenceChecks
{
    static readonly Env On = new(true, true);

    static SpellGraph Controller()
    {
        var doc = JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "SCENARIOS.json")))!;
        foreach (var sc in doc["scenarios"]!.AsArray())
            if (sc!["id"]!.GetValue<string>() == "GS21") return GraphJson.Parse(sc["steps"]![0]!["ops"]![0]!["graph"])!;
        throw new InvalidOperationException("GS21 not found");
    }

    static string State(MagicModel m) => SnapshotJson.ToJson(m.Snapshot()).ToJsonString();
    static MagicSnapshot Parse(string json) => SnapshotJson.Parse(JsonNode.Parse(json))!;
    static string Rows(GraphTrace t) =>
        string.Join(";", t.Rows.Select(r => $"{r.Node}:{r.Status}:{r.ManaCost}:{r.HeatEnergy}")) + "|" +
        string.Join(";", t.Decisions.Select(d => $"{d.Node}:{d.Decision}"));

    /// <summary>The outside world (heat loss, a mana refill), applied identically to every run through the public restore path.</summary>
    static void World(MagicModel m, int beat)
    {
        if (beat != 5 && beat != 9) return;
        var s = m.Snapshot();
        var t = s.Targets.ToDictionary(kv => kv.Key, kv => kv.Value);
        var a = t["amber"];
        t["amber"] = new TargetState(beat == 5 ? 40 : 45, a.HeatCapacity, a.Movable);
        if (!m.TryRestore(new MagicSnapshot(s.Version, beat == 9 ? Math.Min(100, s.Mana + 6) : s.Mana, s.CastCount, t, s.Beat, s.NextInstanceId, s.Instances)))
            throw new InvalidOperationException("world step refused");
    }

    static MagicModel Start()
    {
        var m = new MagicModel();
        var s = m.Snapshot();
        var t = s.Targets.ToDictionary(kv => kv.Key, kv => kv.Value);
        t["amber"] = new TargetState(60, t["amber"].HeatCapacity, t["amber"].Movable);
        if (!m.TryRestore(new MagicSnapshot(1, 100, 0, t))) throw new InvalidOperationException("setup refused");
        return m;
    }

    const int Last = 15;

    public static bool Run()
    {
        var h = new Harness("GRAPH-PERSIST");
        var graph = Controller();

        // The uninterrupted reference: per-beat rows and state text.
        var whole = Start();
        var wholeRows = new List<string> { Rows(whole.Spawn(graph, "amber", On).Trace) };
        var wholeState = new List<string> { State(whole) };
        for (var b = 1; b <= Last; b++)
        {
            wholeRows.Add(Rows(whole.Advance(b, On)));
            World(whole, b);
            wholeState.Add(State(whole));
        }
        h.Check(wholeRows.Any(r => r.Contains("ha:Applied:2")) && wholeRows.Any(r => r.Contains("hb:Applied:2")),
            "the reference controller really heats through both branches (the sweep below is not vacuous)");
        var mid = 0;

        for (var k = 0; k <= Last; k++)
        {
            // Snapshot at beat k (text round trip, as a save file would), fresh model, continue.
            var text = k == 0 ? State0(graph) : wholeState[k];
            var fresh = new MagicModel();
            var restored = fresh.TryRestore(Parse(text));
            var exact = restored && State(fresh) == text && fresh.Beat == k;
            var active = fresh.Instances().Any(i => i.Status == InstanceStatus.Active);
            if (active) mid++;
            var okAll = exact;
            for (var b = k + 1; b <= Last && okAll; b++)
            {
                var rows = Rows(fresh.Advance(b, On));
                World(fresh, b);
                okAll = rows == wholeRows[b] && State(fresh) == wholeState[b];
            }
            h.Check(okAll && State(fresh) == wholeState[Last], $"snapshot at beat {k}, fresh model, continue: identical rows and state at every later beat");
        }
        h.Check(mid >= 10, "the sweep interrupted a running loop at least ten times");

        // Exactness at a mid-loop interruption: mana, counter, cells, ticks come back as they were; restore itself does nothing.
        var at = Start();
        at.Spawn(graph, "amber", On);
        for (var b = 1; b <= 6; b++) { at.Advance(b, On); World(at, b); }
        var snap = at.Snapshot();
        var into = new MagicModel();
        h.Check(into.TryRestore(Parse(State(at))) && into.Mana == at.Mana && into.CastCount == at.CastCount && into.CastCount == 1,
            "restore gives the exact mana and cast counter (no new count, no debit)");
        var ci = into.Instances()[0];
        var co = at.Instances()[0];
        h.Check(ci.Cells.Count == 1 && ci.Cells[0].Key == "mode" && ci.Cells[0].Value.Band == co.Cells[0].Value.Band &&
                ci.Cells[0].Value.Beat == co.Cells[0].Value.Beat && ci.Pending.Count == co.Pending.Count &&
                ci.Pending.Zip(co.Pending).All(p => p.First.To == p.Second.To && p.First.Due == p.Second.Due && p.First.Left == p.Second.Left) &&
                ci.Pending.Count(p => p.To == "wt.in" && p.Left >= 0) == 1,
            // D141: a reaction decided at this boundary is itself a pending delivery for the next one, so a save carries it beside the tick.
            "the remembered cell, the pending repeat tick and the deferred reactions come back exactly");
        var again = new MagicModel();
        h.Check(again.TryRestore(snap) && State(again) == State(at), "snapshot -> restore -> snapshot is byte equal (object round trip)");

        // F9 on the same model: it ran on past the snapshot, loading rolls it back; nothing is applied twice.
        var live = Start();
        live.Spawn(graph, "amber", On);
        for (var b = 1; b <= 3; b++) { live.Advance(b, On); World(live, b); }
        var keep = live.Snapshot();
        var keepText = State(live);
        for (var b = 4; b <= 8; b++) { live.Advance(b, On); World(live, b); }
        h.Check(State(live) != keepText, "the live model ran past the saved beat");
        h.Check(live.TryRestore(Parse(keepText)) && State(live) == keepText && live.Instances().Count == 1,
            "load into the same model rolls back to the saved beat with one instance, not two");
        var resumeRows = new List<string>();
        for (var b = 4; b <= Last; b++) { resumeRows.Add(Rows(live.Advance(b, On))); World(live, b); }
        h.Check(State(live) == wholeState[Last] && resumeRows.SequenceEqual(wholeRows.Skip(4)),
            "after the rollback the loop runs exactly the uninterrupted rows (no replay, no double debit)");
        h.Check(keep.Beat == 3, "the saved snapshot object itself is immutable");

        // Refusals: whole snapshot refused, live state unchanged, loop keeps running unaffected.
        var run = Start();
        run.Spawn(graph, "amber", On);
        for (var b = 1; b <= 5; b++) { run.Advance(b, On); World(run, b); }
        var good = State(run);
        var before = good;
        string R(string from, string to) { var t = good.Replace(from, to); return t == good ? throw new InvalidOperationException("no match: " + from) : t; }
        var bad = new (string, string)[]
        {
            ("snapshot version 4", R("\"version\":3", "\"version\":4")),
            ("mana above the pool", R("\"mana\":", "\"mana\":1") ),
            ("negative cast counter", R("\"cast_count\":1", "\"cast_count\":-1")),
            ("cast counter above its bound", R("\"cast_count\":1", "\"cast_count\":1000000001")),
            ("tick already due (not after the snapshot beat)", R("\"due\":6", "\"due\":5")),
            ("tick names an input the graph lacks", R("\"to\":\"wt.in\"", "\"to\":\"zz.in\"")),
            ("tick names a node output, not an input", R("\"to\":\"wt.in\"", "\"to\":\"wt.out\"")),
            ("repeat count above the wait's own repeat", R("\"left\":6", "\"left\":12")),
            ("instance id not below next_instance_id", R("\"next_instance_id\":2", "\"next_instance_id\":1")),
            ("negative beat", R("\"beat\":5,", "\"beat\":-1,")),
            ("status the file may not carry (done)", R("\"status\":\"active\"", "\"status\":\"done\"")),
            ("unknown status", R("\"status\":\"active\"", "\"status\":\"asleep\"")),
            ("active instance without any pending delivery", R("\"pending\":[{\"to\":\"wt.in\",\"due\":6,\"left\":6}]", "\"pending\":[]")),
            ("structurally broken graph (dangling edge)", R("\"to\":\"wt.in\"},{", "\"to\":\"nope.in\"},{")),
            ("cyclic graph (edge back into start)", R("\"edges\":[", "\"edges\":[{\"from\":\"ha.done\",\"to\":\"wt.in\"},")),
            ("cell naming a node-less cell", R("\"mode\":{", "\"gone\":{")),
            ("cell range not its band's", R("\"hi\":99", "\"hi\":120")),
        };
        foreach (var (label, text) in bad)
        {
            MagicSnapshot? parsed = null;
            try { parsed = SnapshotJson.Parse(JsonNode.Parse(text)); } catch (Exception) { }
            var refused = parsed is null || !run.TryRestore(parsed);
            h.Check(text != good && refused && State(run) == before, "refused, live model unchanged: " + label);
        }
        var v1WithRuntime = new MagicSnapshot(1, 100, 1, run.Snapshot().Targets, 5, 2, run.Snapshot().Instances);
        h.Check(!run.TryRestore(v1WithRuntime) && State(run) == before, "refused, live model unchanged: version 1 that carries a beat and instances");
        h.Check(!run.TryRestore(null) && State(run) == before, "refused, live model unchanged: no snapshot at all");
        var two = run.Spawn(graph, "slate", On);
        h.Check(two.Accepted && run.Instances().Count(i => i.Status == InstanceStatus.Active) == 2,
            "a refused restore leaves the model usable: a second spell can be cast next to the running one");

        // Instance limit on restore: five active instances in one snapshot are refused whole.
        var many = new MagicModel();
        many.Spawn(graph, "amber", On);
        var inst = many.Snapshot().Instances![0];
        var five = Enumerable.Range(1, 5).Select(i => new InstanceInfo(i, InstanceStatus.Active, GraphReason.None, "amber", inst.Graph, inst.Pending, inst.Cells)).ToArray();
        h.Check(!new MagicModel().TryRestore(new MagicSnapshot(3, 100, 5, many.Snapshot().Targets, 0, 6, five)), "five active instances in a snapshot are refused (bound 4)");

        // Dormant (OPEN-6): the world restores, the instance keeps its graph, cells and pending deliveries, does nothing.
        var d = Start();
        d.Spawn(graph, "amber", On);
        for (var b = 1; b <= 5; b++) { d.Advance(b, On); World(d, b); }
        var dtext = State(d);
        var old = dtext.Replace("\"kind\":\"heat@1\"", "\"kind\":\"heat@0\"");
        var dm = new MagicModel();
        var dormantOk = old != dtext && dm.TryRestore(Parse(old));
        var inst0 = dm.Instances()[0];
        h.Check(dormantOk && inst0.Status == InstanceStatus.Dormant && inst0.DormantReason == GraphReason.UnknownNodeVersion &&
                dm.Mana == d.Mana && dm.CastCount == 1 && dm.Beat == 5 && dm.Snapshot().Targets["amber"].Temperature == d.Snapshot().Targets["amber"].Temperature,
            "unsupported node version: the world restores exactly, the instance is dormant with its reason");
        var pendingBefore = d.Instances()[0].Pending.Select(p => $"{p.To}|{p.Due}|{p.Left}").ToArray();
        h.Check(pendingBefore.Length >= 1 && inst0.Pending.Select(p => $"{p.To}|{p.Due}|{p.Left}").SequenceEqual(pendingBefore),
            "a dormant instance keeps its pending deliveries on restore (nothing is lost for a later build)");
        var cellsBefore = inst0.Cells.Select(c => $"{c.Key}:{c.Value.Band}:{c.Value.Lo}:{c.Value.Hi}:{c.Value.Beat}").ToArray();
        var rowsDormant = Enumerable.Range(6, 4).Select(b => dm.Advance(b, On).Rows.Count).Sum();
        var asleep = dm.Instances()[0];
        h.Check(rowsDormant == 0 && dm.Mana == d.Mana && dm.CastCount == 1 && asleep.Pending.Count == pendingBefore.Length &&
                asleep.Cells.Select(c => $"{c.Key}:{c.Value.Band}:{c.Value.Lo}:{c.Value.Hi}:{c.Value.Beat}").SequenceEqual(cellsBefore),
            "a dormant instance produces no rows and no debit over four beats, and keeps its cells verbatim");
        var resaved = State(dm);
        var dm2 = new MagicModel();
        h.Check(dm2.TryRestore(Parse(resaved)) && State(dm2) == resaved && dm2.Instances()[0].Status == InstanceStatus.Dormant &&
                resaved.Contains("heat@0") && resaved.Contains("\"mode\""),
            "a dormant instance survives a second save and load unchanged (kept, not erased)");
        h.Check(dm2.Instances()[0].Pending.Count == pendingBefore.Length && resaved.Contains("\"pending\":[{"),
            "the second save still carries the pending deliveries (byte-equal canonical snapshot)");
        // A dormant instance's pending list is shape-checked: out-of-bounds entries refuse the whole snapshot, live state unchanged.
        var dormantBefore = State(dm2);
        var pendingText = "\"pending\":[{\"to\":\"wt.in\",\"due\":6,\"left\":6}]";
        h.Check(old.Contains(pendingText), "dormant fixture carries the expected pending entry");
        var badPending = new (string, string)[]
        {
            ("negative due", "{\"to\":\"wt.in\",\"due\":-1,\"left\":6}"),
            ("left below -1", "{\"to\":\"wt.in\",\"due\":6,\"left\":-2}"),
            ("to without a port", "{\"to\":\"wt\",\"due\":6,\"left\":6}"),
            ("to with an empty node", "{\"to\":\".in\",\"due\":6,\"left\":6}"),
            ("to far longer than any id.port", "{\"to\":\"" + new string('a', 5000) + ".in\",\"due\":6,\"left\":6}"),
            ("due beyond the beat bound", "{\"to\":\"wt.in\",\"due\":2000000000,\"left\":6}"),
            ("more than 64 deliveries", string.Join(",", Enumerable.Range(0, 65).Select(i => $"{{\"to\":\"wt.in\",\"due\":{6 + i % 5},\"left\":{i % 7}}}"))),
        };
        foreach (var (label, entries) in badPending)
        {
            var text = old.Replace(pendingText, "\"pending\":[" + entries + "]");
            MagicSnapshot? parsed = null;
            try { parsed = SnapshotJson.Parse(JsonNode.Parse(text)); } catch (Exception) { }
            h.Check(text != old && (parsed is null || !dm2.TryRestore(parsed)) && State(dm2) == dormantBefore,
                "dormant instance with a bad pending list is refused, live model unchanged: " + label);
        }
        // The graph of a dormant instance is bounded and judged like a live one (issue 22): it is retained and saved again, so a hostile
        // size or a lying reason must not get in through the dormant door. The live model stays as it was on every refusal.
        var dormantInfo = dm2.Instances()[0];
        var dormantState = State(dm2);
        bool DormantRefused(string label, SpellGraph g, GraphReason claimed)
        {
            var info = new InstanceInfo(1, InstanceStatus.Dormant, claimed, "amber", g, dormantInfo.Pending, dormantInfo.Cells);
            var snapDormant = new MagicSnapshot(3, 100, 1, dm2.Snapshot().Targets, 5, 2, new[] { info });
            var refused = !dm2.TryRestore(snapDormant) && State(dm2) == dormantState;
            h.Check(refused, "dormant instance refused, live model unchanged: " + label);
            return refused;
        }
        var baseNodes = dormantInfo.Graph.Nodes!.ToList();
        var baseEdges = dormantInfo.Graph.Edges!.ToList();
        SpellGraph With(IEnumerable<GraphNode?>? nodes = null, IEnumerable<GraphEdge?>? edges = null, string? schema = null) =>
            new(schema ?? dormantInfo.Graph.Schema, nodes ?? baseNodes, edges ?? baseEdges);
        var unknownVersion = GraphReason.UnknownNodeVersion;
        DormantRefused("MaxNodes + 1 nodes", With(Enumerable.Range(0, GraphLimits.MaxNodes + 1).Select(i => (GraphNode?)new GraphNode("n" + i, "heat@0"))), unknownVersion);
        DormantRefused("200000 nodes (audit probe)", With(Enumerable.Range(0, 200_000).Select(i => (GraphNode?)new GraphNode("n" + i, "heat@0"))), unknownVersion);
        DormantRefused("MaxEdges + 1 edges", With(edges: Enumerable.Range(0, GraphLimits.MaxEdges + 1).Select(i => (GraphEdge?)new GraphEdge("start.out", "wt.in"))), unknownVersion);
        DormantRefused("a node with 200000 params", With(baseNodes.Append(new GraphNode("big", "heat@0", Enumerable.Range(0, 200_000).ToDictionary(i => "k" + i, i => (object?)i)))), unknownVersion);
        DormantRefused("a 10-million-char kind", With(baseNodes.Append(new GraphNode("big", new string('k', 10_000_000) + "@1"))), unknownVersion);
        DormantRefused("a 10-million-char schema (UnknownSchema is a dormant reason, still bounded)", With(schema: new string('s', 10_000_000)), GraphReason.UnknownSchema);
        DormantRefused("a non-scalar param", With(baseNodes.Append(new GraphNode("big", "heat@0", new Dictionary<string, object?> { ["x"] = new object() }))), unknownVersion);
        DormantRefused("a bad node id", With(baseNodes.Append(new GraphNode("Bad Id", "heat@0"))), unknownVersion);
        DormantRefused("lying reason: claims UnknownNodeVersion but the graph is a cycle",
            With(new GraphNode?[] { new GraphNode("start", "start@1"), new GraphNode("a", "wait@1", new Dictionary<string, object?> { ["beats"] = 1 }),
                                    new GraphNode("b", "wait@1", new Dictionary<string, object?> { ["beats"] = 1 }) },
                 new GraphEdge?[] { new GraphEdge("a.out", "b.in"), new GraphEdge("b.out", "a.in") }), unknownVersion);
        DormantRefused("claims a reason that is not a dormant cause (Cycle)", dormantInfo.Graph, GraphReason.Cycle);
        DormantRefused("claims no reason at all", dormantInfo.Graph, GraphReason.None);
        h.Check(State(dm2) == dormantState && dm2.TryRestore(dm2.Snapshot()) && State(dm2) == dormantState,
            "a legitimate dormant instance (unknown node version) still restores unchanged after all those refusals");
        var dormantAtLimit = With(baseNodes.Append(new GraphNode("pad", "heat@0")).Take(GraphLimits.MaxNodes));
        h.Check(new MagicModel().TryRestore(new MagicSnapshot(3, 100, 1, dm2.Snapshot().Targets, 5, 2,
                new[] { new InstanceInfo(1, InstanceStatus.Dormant, unknownVersion, "amber", dormantAtLimit, dormantInfo.Pending, dormantInfo.Cells) })),
            "a dormant graph at the node limit restores");

        h.Check(dm2.Spawn(graph, "slate", On).InstanceId == 2 && dm2.Instances().Count == 2, "a new cast next to a dormant instance gets the next id");

        // Time that passed while saved is not completed: loading at beat 5 and advancing straight to beat 12 fires one tick, no burst.
        var jump = new MagicModel();
        jump.TryRestore(Parse(dtext));
        var burst = jump.Advance(12, On).Rows.Count(r => r.Action == SpellAction.Heat);
        h.Check(burst <= 1 && jump.CastCount == 1, "a jump in time after restore fires one tick, never a catch-up burst");
        return h.Report();
    }

    /// <summary>The snapshot right after the cast, before any beat (beat 0).</summary>
    static string State0(SpellGraph graph)
    {
        var m = Start();
        m.Spawn(graph, "amber", On);
        return State(m);
    }
}
