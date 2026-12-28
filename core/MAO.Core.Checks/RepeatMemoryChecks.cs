using System.Text.Json.Nodes;
using MAO.Core;

/// <summary>
/// OPEN-5 (wait@2 repeat) and OPEN-7 (remember@2, recall@1): validator reasons and order, bounds, repetition on the beat
/// clock, snapshot version 3 and its refusals. Behaviour that the scenarios already pin (GS21-GS27) is not repeated here.
/// </summary>
static class RepeatMemoryChecks
{
    static readonly Env On = new(true, true);
    const string S = "\"schema\":\"mao.spellgraph/1\"";

    static SpellGraph G(string nodes, string edges = "") =>
        GraphJson.Parse(JsonNode.Parse("{" + S + ",\"nodes\":[" + nodes + "],\"edges\":[" + edges + "]}"))!;
    static string N(string id, string kind, string? p = null) =>
        $"{{\"id\":\"{id}\",\"kind\":\"{kind}\"" + (p is null ? "" : $",\"params\":{p}") + "}";
    static string E(string a, string b) => $"{{\"from\":\"{a}\",\"to\":\"{b}\"}}";
    static string J(params string[] x) => string.Join(",", x);

    static readonly string Start = N("start", "start@1");
    static readonly string Find = N("f", "find@1");

    /// <summary>start -> wait@2 (beats, repeat) -> heat, so every tick is one visible, debited heat.</summary>
    static SpellGraph Rep(string waitParams, string waitKind = "wait@2") =>
        G(J(Start, N("w", waitKind, waitParams), Find, N("h", "heat@1")),
          J(E("start.out", "w.in"), E("w.out", "h.in"), E("f.target", "h.target")));

    /// <summary>Remember the reading at the start and compare the recalled reading two beats later.</summary>
    static SpellGraph Mem(string cell = "seen") =>
        G(J(Start, Find, N("r", "read@1", "{\"property\":\"temperature\"}"), N("m", "remember@2", $"{{\"cell\":\"{cell}\"}}"),
            N("w", "wait@2", "{\"beats\":2,\"repeat\":1}"), N("rc", "recall@1", $"{{\"cell\":\"{cell}\"}}"),
            N("k", "const@1", "{\"type\":\"temperature\",\"value\":50}"), N("c", "compare@1", "{\"op\":\"lt\"}"), N("g", "when@1"), N("h", "heat@1")),
          J(E("start.out", "m.in"), E("start.out", "w.in"), E("w.out", "g.in"), E("g.yes", "h.in"), E("f.target", "r.target"),
            E("f.target", "h.target"), E("r.obs", "m.value"), E("rc.obs", "c.lhs"), E("k.value", "c.rhs"), E("c.result", "g.cond")));

    static string State(MagicModel m) => SnapshotJson.ToJson(m.Snapshot()).ToJsonString();
    static MagicSnapshot Parse(string json) => SnapshotJson.Parse(JsonNode.Parse(json))!;

    static string Rows(GraphTrace t) =>
        string.Join(";", t.Rows.Select(r => $"{r.Node}:{r.Status}:{r.ManaCost}")) + "|" +
        string.Join(";", t.Decisions.Select(d => $"{d.Node}:{d.Decision}"));

    public static bool Run()
    {
        var h = new Harness("GRAPH-REPEAT-MEMORY");
        void Expect(GraphReason reason, SpellGraph g, string label)
        {
            var v = GraphValidator.Validate(g);
            h.Check(v.Reason == reason, $"{label}: expect {reason}, got {v.Reason}");
        }

        // Validator: wait@2 and the repeat bound (OPEN-5).
        Expect(GraphReason.None, Rep("{\"beats\":1,\"repeat\":1}"), "wait@2 repeat 1 is valid");
        Expect(GraphReason.None, Rep("{\"beats\":10,\"repeat\":16}"), "wait@2 repeat 16 (the bound) is valid");
        Expect(GraphReason.TooManyRepeats, Rep("{\"beats\":1,\"repeat\":17}"), "repeat 17");
        Expect(GraphReason.BadParam, Rep("{\"beats\":1,\"repeat\":0}"), "repeat 0 is not a loop");
        Expect(GraphReason.BadParam, Rep("{\"beats\":1,\"repeat\":-3}"), "negative repeat");
        Expect(GraphReason.BadParam, Rep("{\"beats\":1,\"repeat\":\"3\"}"), "repeat as text");
        Expect(GraphReason.BadParam, Rep("{\"beats\":1,\"repeat\":2.5}"), "repeat as a fraction");
        Expect(GraphReason.BadParam, Rep("{\"beats\":1}"), "wait@2 without repeat");
        Expect(GraphReason.BadParam, Rep("{\"beats\":0,\"repeat\":2}"), "wait@2 with zero beats keeps its own bound");
        Expect(GraphReason.BadParam, Rep("{\"beats\":1,\"repeat\":2}", "wait@1"), "wait@1 with a stray repeat is refused, not ignored");
        Expect(GraphReason.None, Rep("{\"beats\":1}", "wait@1"), "wait@1 unchanged");
        Expect(GraphReason.UnknownNodeVersion, Rep("{\"beats\":1,\"repeat\":1}", "wait@3"), "wait@3 is unknown");
        Expect(GraphReason.TooManyRepeats, G(J(Start, N("a", "wait@2", "{\"beats\":1,\"repeat\":5}"), N("b", "wait@2", "{\"beats\":1,\"repeat\":4}")),
            E("start.out", "a.in") + "," + E("a.out", "b.in")), "nested 5 x 4 = 20 above the bound");
        Expect(GraphReason.None, G(J(Start, N("a", "wait@2", "{\"beats\":1,\"repeat\":4}"), N("b", "wait@2", "{\"beats\":1,\"repeat\":4}")),
            E("start.out", "a.in") + "," + E("a.out", "b.in")), "nested 4 x 4 = 16 is the bound");
        Expect(GraphReason.TooManyRepeats, G(J(Start, N("a", "wait@2", "{\"beats\":1,\"repeat\":2}"), N("b", "wait@2", "{\"beats\":1,\"repeat\":2}"),
            N("c", "wait@2", "{\"beats\":1,\"repeat\":5}")), J(E("start.out", "a.in"), E("a.out", "b.in"), E("b.out", "c.in"))), "chain of three 2 x 2 x 5");
        Expect(GraphReason.None, G(J(Start, N("a", "wait@2", "{\"beats\":1,\"repeat\":16}"), N("b", "wait@2", "{\"beats\":1,\"repeat\":16}")),
            E("start.out", "a.in") + "," + E("start.out", "b.in")), "parallel waits multiply nothing");
        Expect(GraphReason.BadParam, G(J(Start, N("w", "wait@2", "{\"beats\":1,\"repeat\":17}"), N("x", "wait@1", "{\"beats\":0}"))),
            "order: BadParam pass before TooManyRepeats");
        Expect(GraphReason.TooManyRepeats, G(N("w", "wait@2", "{\"beats\":1,\"repeat\":17}")), "order: TooManyRepeats before StartCount");

        // Validator: memory (OPEN-7).
        Expect(GraphReason.ReservedNodeKind, G(J(Start, N("m", "remember@1", "{\"cell\":\"c\"}"))), "remember@1 stays reserved");
        Expect(GraphReason.BadParam, G(J(Start, N("m", "remember@2"))), "remember@2 needs a cell");
        Expect(GraphReason.BadParam, G(J(Start, N("m", "remember@2", "{\"cell\":\"Bad Cell\"}"))), "cell name syntax");
        Expect(GraphReason.BadParam, G(J(Start, N("m", "remember@2", "{\"cell\":7}"))), "cell name must be text");
        Expect(GraphReason.BadParam, G(J(Start, N("r", "recall@1"))), "recall needs a cell");
        Expect(GraphReason.None, G(J(Start, N("r", "recall@1", "{\"cell\":\"c\"}"))), "recall alone is valid (reads absent)");
        string Cells(int n) => J(Enumerable.Range(0, n).Select(i => N("r" + i, "recall@1", $"{{\"cell\":\"c{i}\"}}")).ToArray());
        Expect(GraphReason.None, G(J(Start, Cells(4))), "four cells (the bound)");
        Expect(GraphReason.TooManyCells, G(J(Start, Cells(5))), "five cells");
        Expect(GraphReason.None, G(J(Start, Cells(2), N("again", "recall@1", "{\"cell\":\"c1\"}"))), "the same cell named twice counts once");
        Expect(GraphReason.MissingInput, G(J(Start, N("m", "remember@2", "{\"cell\":\"c\"}")), E("start.out", "m.in")), "remember@2 needs its value");
        Expect(GraphReason.TypeMismatch, G(J(Start, N("m", "remember@2", "{\"cell\":\"c\"}"), N("k", "const@1", "{\"type\":\"temperature\",\"value\":1}")),
            J(E("start.out", "m.in"), E("k.value", "m.value"))), "a temperature literal is not an observation");
        Expect(GraphReason.None, Mem(), "the memory graph used below is valid");

        // Runtime: a repeating wait fires exactly `repeat` times, `beats` apart, and every firing pays.
        var m = new MagicModel();
        m.Spawn(Rep("{\"beats\":2,\"repeat\":5}"), "amber", On);
        var fired = new List<int>();
        for (var b = 1; b <= 12; b++)
            if (m.Advance(b, On).Rows.Count == 1) fired.Add(b);
        h.Check(string.Join(",", fired) == "2,4,6,8,10" && m.Mana == 90 && m.Instances()[0].Status == InstanceStatus.Done,
            "wait@2 beats 2 repeat 5 fires at 2,4,6,8,10 and then the instance is done");
        m.TryGetTarget("amber", out var amber);
        h.Check(amber.Temperature == 70, "five heats of +10 on amber");

        // repeat 1 behaves like wait@1: same rows on the same beats, same final world.
        string Trace(string waitKind, string p)
        {
            var x = new MagicModel();
            var sb = new System.Text.StringBuilder(Rows(x.Spawn(Rep(p, waitKind), "slate", On).Trace));
            for (var b = 1; b <= 5; b++) sb.Append('/').Append(Rows(x.Advance(b, On)));
            x.TryGetTarget("slate", out var t);
            return sb + "|" + x.Mana + "|" + t.Temperature;
        }
        var once = Trace("wait@2", "{\"beats\":3,\"repeat\":1}");
        h.Check(once == Trace("wait@1", "{\"beats\":3}") && once.Contains("h:Applied:2"), "repeat 1 fires on the same beat as wait@1");

        // A repeating wait adds no instance and never fires in the beat of its own activation.
        m = new MagicModel();
        var t0 = m.Spawn(Rep("{\"beats\":1,\"repeat\":3}"), "amber", On);
        h.Check(t0.Trace.Rows.Count == 0 && m.Instances().Count == 1 && m.Instances()[0].Pending.Count == 1 &&
                m.Instances()[0].Pending[0].Left == 2 && m.Instances()[0].Pending[0].Due == 1, "first tick is one beat away, one pending delivery");

        // Memory: instances do not share cells; a no-contact reading is stored as absent and recalled as unknown (never 0).
        m = new MagicModel();
        m.Spawn(Mem(), "amber", new Env(false));
        var cell = m.Instances()[0].Cells.Single();
        h.Check(cell.Key == "seen" && cell.Value.Absent && cell.Value.Band == "absent", "a reading without contact is remembered as absent");
        var second = new MagicModel();
        second.Spawn(Mem(), "amber", On);
        second.Spawn(Mem(), "slate", On);
        h.Check(second.Instances().All(i => i.Cells.Single().Value.Band == "cold") && second.Instances().Count == 2, "each instance has its own cell");
        m.Advance(1, On); // D147: the boundaries are passed one by one
        var tr = m.Advance(2, On);
        h.Check(tr.Decisions.Count == 1 && tr.Decisions[0].Decision == GraphCondition.Unknown && tr.Rows.Count == 0 && m.Mana == 100,
            "recalling an absent value is unknown: no branch, no debit");

        // Snapshot versions: untouched for old graphs, 3 only when the new nodes need it.
        var plain = new MagicModel();
        plain.Spawn(Rep("{\"beats\":3}", "wait@1"), "amber", On);
        h.Check(plain.Snapshot().Version == 2, "a graph without wait@2 or memory still saves as version 2");
        var rep = new MagicModel();
        rep.Spawn(Rep("{\"beats\":1,\"repeat\":4}"), "amber", On);
        rep.Advance(1, On);
        var snap = rep.Snapshot();
        h.Check(snap.Version == 3 && snap.Instances![0].Pending[0].Left == 2, "a repeating instance saves as version 3 with its remaining count");
        var json = SnapshotJson.ToJson(snap).ToJsonString();
        h.Check(json.Contains("\"left\":2") && SnapshotJson.ToJson(Parse(json)).ToJsonString() == json, "version 3 text round trip is byte equal");

        // Resume equals uninterrupted run (same state at every beat).
        var whole = new MagicModel();
        whole.Spawn(Mem(), "amber", On);
        var resumed = new MagicModel();
        resumed.Spawn(Mem(), "amber", On);
        resumed.Advance(1, On);
        var back = new MagicModel();
        h.Check(back.TryRestore(Parse(SnapshotJson.ToJson(resumed.Snapshot()).ToJsonString())), "mid-loop version 3 snapshot restores");
        whole.Advance(1, On);
        h.Check(State(back) == State(whole), "restored state equals the live state");
        whole.Advance(2, On);
        back.Advance(2, On);
        h.Check(State(back) == State(whole) && back.Mana == 98, "after the due beat both models are byte equal");

        // Version 3 refusals: each leaves the live model unchanged.
        var live = new MagicModel();
        live.Spawn(Mem(), "amber", On);
        var good = SnapshotJson.ToJson(live.Snapshot()).ToJsonString();
        h.Check(good.Contains("\"version\":3") && good.Contains("\"cells\":{\"seen\":"), "memory instance saves as version 3 with cells");
        var before = State(live);
        var bad = new (string, string)[]
        {
            ("version 4", good.Replace("\"version\":3", "\"version\":4")),
            ("cell in a version 2 snapshot", good.Replace("\"version\":3", "\"version\":2")),
            ("tick count above repeat - 1", good.Replace("\"left\":0", "\"left\":1")),
            ("negative left", good.Replace("\"left\":0", "\"left\":-2")),
            ("left on a non-wait input", good.Replace("\"to\":\"w.in\"", "\"to\":\"g.in\"")),
            ("cell band not in the table", good.Replace("\"band\":\"cold\"", "\"band\":\"lukewarm\"")),
            ("cell range not matching its band", good.Replace("\"hi\":49", "\"hi\":59")),
            ("cell taken after the snapshot", good.Replace("\"beat\":0}}", "\"beat\":5}}")),
            ("cell the graph never names", good.Replace("\"seen\":{\"band\"", "\"other\":{\"band\"")),
            ("cell name syntax", good.Replace("\"seen\":{\"band\"", "\"Se En\":{\"band\"")),
        };
        foreach (var (label, text) in bad)
        {
            var parsed = SnapshotJson.Parse(JsonNode.Parse(text));
            h.Check(text != good && (parsed is null || !live.TryRestore(parsed)) && State(live) == before, "refused, live model unchanged: " + label);
        }
        // A version 2 snapshot of a graph with wait@2 may not carry ticks.
        var v2tick = good.Replace("\"version\":3", "\"version\":2").Replace("\"cells\":{\"seen\":{\"band\":\"cold\",\"lo\":0,\"hi\":49,\"beat\":0}},", "");
        var v2parsed = SnapshotJson.Parse(JsonNode.Parse(v2tick));
        h.Check(!good.Equals(v2tick) && v2parsed is not null && !new MagicModel().TryRestore(v2parsed),
            "version 2 with a repeat tick is refused (version 2 keeps its meaning)");
        // Several deliveries to one input: legal in version 3 only.
        var inst = live.Snapshot().Instances![0];
        var twice = new InstanceInfo(inst.Id, InstanceStatus.Active, GraphReason.None, inst.TargetId, inst.Graph,
            new[] { new Delivery("g.in", 4), new Delivery("g.in", 5), new Delivery("w.in", 3, 0) }, inst.Cells);
        var s3 = new MagicSnapshot(3, 100, 1, live.Snapshot().Targets, 0, 2, new[] { twice });
        var s2 = new MagicSnapshot(2, 100, 1, live.Snapshot().Targets, 0, 2, new[]
        {
            new InstanceInfo(inst.Id, InstanceStatus.Active, GraphReason.None, inst.TargetId, inst.Graph,
                new[] { new Delivery("g.in", 4), new Delivery("g.in", 5) })
        });
        h.Check(new MagicModel().TryRestore(s3) && !new MagicModel().TryRestore(s2), "two deliveries to one input: version 3 yes, version 2 no");
        var dup = new InstanceInfo(inst.Id, InstanceStatus.Active, GraphReason.None, inst.TargetId, inst.Graph,
            new[] { new Delivery("g.in", 4), new Delivery("g.in", 4) });
        h.Check(!new MagicModel().TryRestore(new MagicSnapshot(3, 100, 1, live.Snapshot().Targets, 0, 2, new[] { dup })),
            "the same delivery twice is refused even in version 3");

        // Determinism: the same loop twice is byte equal.
        string Loop()
        {
            var x = new MagicModel();
            var sb = new System.Text.StringBuilder(Rows(x.Spawn(Mem(), "amber", On).Trace));
            for (var b = 1; b <= 4; b++) sb.Append('/').Append(Rows(x.Advance(b, On)));
            return sb + State(x);
        }
        h.Check(Loop() == Loop() && Loop().Contains("h:Applied:2"), "same repeating graph twice: byte-equal result");
        return h.Report();
    }
}
