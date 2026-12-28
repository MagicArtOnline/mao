using System.Text.Json.Nodes;
using MAO.Core;

/// <summary>Runtime, snapshot and determinism checks that the scenario file does not cover.</summary>
static class GraphChecks
{
    static readonly Env On = new(true, true);

    static SpellGraph Graph(string json) => GraphJson.Parse(JsonNode.Parse(json))!;

    const string WaitHeat = """
        {"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1"},
         {"id":"w","kind":"wait@1","params":{"beats":3}},{"id":"h","kind":"heat@1"}],
         "edges":[{"from":"start.out","to":"w.in"},{"from":"w.out","to":"h.in"},{"from":"f.target","to":"h.target"}]}
        """;

    const string BadGraph = """
        {"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"h","kind":"heat@1"}],
         "edges":[{"from":"start.out","to":"h.in"}]}
        """;

    static string Rows(GraphTrace t) =>
        string.Join(";", t.Rows.Select(r => $"{r.Node}:{r.Status}:{r.Reason}:{r.ManaCost}:{r.HeatEnergy}:{r.Impulse}")) + "|" +
        string.Join(";", t.Decisions.Select(d => $"{d.Node}:{d.Decision}")) + "|" +
        string.Join(";", t.Reads.Select(r => $"{r.Node}:{r.Target}:{r.Band}:{r.Lo}:{r.Hi}:{r.Absent}"));

    static string State(MagicModel m) => SnapshotJson.ToJson(m.Snapshot()).ToJsonString();

    static MagicSnapshot Parse(string json) => SnapshotJson.Parse(JsonNode.Parse(json))!;

    public static bool Run()
    {
        var h = new Harness("GRAPH-RUNTIME");

        // A rejected graph changes nothing: mana, CastCount, instances, beat.
        var m = new MagicModel();
        var before = State(m);
        var bad = m.Spawn(Graph(BadGraph), "amber", On);
        h.Check(!bad.Accepted && bad.Status == CastStatus.GraphInvalid && bad.Reason == GraphReason.MissingInput &&
                bad.Trace.Rows.Count == 1 && bad.Trace.Rows[0].Node is null &&
                m.Mana == 100 && m.CastCount == 0 && m.Instances().Count == 0 && State(m) == before,
            "rejected graph: no debit, no count, no instance");
        h.Check(!m.Spawn(null, "amber", On).Accepted && m.CastCount == 0, "null graph is refused as Malformed without a count");

        // Active-instance bound.
        m = new MagicModel();
        var accepted = 0;
        for (var i = 0; i < 4; i++) accepted += m.Spawn(Graph(WaitHeat), "amber", On).Accepted ? 1 : 0;
        var fifth = m.Spawn(Graph(WaitHeat), "amber", On);
        h.Check(accepted == 4 && !fifth.Accepted && fifth.Status == CastStatus.TooManyInstances && m.CastCount == 4 &&
                m.Instances().Count == 4, "fifth active instance refused, nothing counted or created");
        var legacy = m.Cast(new[] { SpellAction.Heat }, "amber", true);
        h.Check(legacy[0].Status == CastStatus.Applied && m.CastCount == 5, "legacy Cast still works while four instances are active");
        // D147: boundaries are passed one by one, so the four waits (due at beat 3) fire at the third consecutive Advance.
        var stepsFired = new List<int>();
        for (var b = 1; b <= 3; b++) stepsFired.Add(m.Advance(b, On).Rows.Count);
        h.Check(m.Instances().All(i => i.Status == InstanceStatus.Done) && m.Mana == 100 - 2 - 4 * 2 && stepsFired.SequenceEqual(new[] { 0, 0, 4 }),
            "four waits all fire at their due beat, in order, each debited");

        // Advance never moves backwards and is idempotent for the same beat.
        m = new MagicModel();
        m.Spawn(Graph(WaitHeat), "amber", On);
        var t1 = m.Advance(1, On);
        var again = m.Advance(1, On);
        var back = m.Advance(0, On);
        h.Check(t1.Rows.Count == 0 && again.Rows.Count == 0 && back.Rows.Count == 0 && again.Status == AdvanceStatus.NotForward && m.Beat == 1,
            "same or earlier beat changes nothing");

        // Read trace: band and range, never the exact value [D50][D67].
        var readGraph = Graph("""
            {"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1"},
             {"id":"r","kind":"read@1","params":{"property":"temperature"}},{"id":"k","kind":"const@1","params":{"type":"temperature","value":50}},
             {"id":"c","kind":"compare@1","params":{"op":"lt"}},{"id":"g","kind":"when@1"}],
             "edges":[{"from":"f.target","to":"r.target"},{"from":"r.obs","to":"c.lhs"},{"from":"k.value","to":"c.rhs"},
                      {"from":"c.result","to":"g.cond"},{"from":"start.out","to":"g.in"}]}
            """);
        m = new MagicModel();
        var tr = m.Spawn(readGraph, "amber", On).Trace;
        h.Check(tr.Reads.Count == 1 && tr.Reads[0].Band == "cold" && tr.Reads[0].Lo == 0 && tr.Reads[0].Hi == 49 &&
                tr.Reads[0].Target == "amber" && tr.Decisions.Count == 1 && tr.Decisions[0].Decision == GraphCondition.Yes &&
                tr.Rows.Count == 0, "trace carries the read observation and the when decision");
        tr = m.Spawn(readGraph, "amber", new Env(false)).Trace;
        h.Check(tr.Reads[0].Absent && tr.Decisions[0].Decision == GraphCondition.Unknown, "no contact: no observation, compare is unknown");
        tr = m.Spawn(readGraph, "ghost", On).Trace;
        h.Check(tr.Reads[0].Absent && tr.Decisions[0].Decision == GraphCondition.Unknown, "missing body: no observation, unknown, never 0");
        tr = m.Spawn(readGraph, null, On).Trace;
        h.Check(tr.Reads[0].Absent && tr.Reads[0].Target is null, "no target at all: absent observation");

        // Snapshot v2: round trip with a pending delivery, restore twice, no mutation on bad data.
        m = new MagicModel();
        m.Spawn(Graph(WaitHeat), "slate", On);
        m.Advance(1, On);
        var saved = m.Snapshot();
        h.Check(saved.Version == 2 && saved.Beat == 1 && saved.Instances!.Count == 1 && saved.Instances[0].Pending[0].Due == 3,
            "snapshot with a pending delivery is version 2");
        var json = SnapshotJson.ToJson(saved).ToJsonString();
        var copy = new MagicModel();
        h.Check(copy.TryRestore(saved) && State(copy) == State(m) && copy.TryRestore(saved) && State(copy) == State(m),
            "restore twice gives the same state");
        h.Check(State(copy) == json, "snapshot text round trip is byte equal");
        var skipped = State(copy);
        h.Check(copy.Advance(3, On).Status == AdvanceStatus.NotConsecutive && State(copy) == skipped, "a restored wait is not reached by a jump: refused, state unchanged (D147)");
        copy.Advance(2, On);
        copy.Advance(3, On);
        h.Check(copy.Mana == 98 && copy.CastCount == 1 && copy.Instances()[0].Status == InstanceStatus.Done &&
                copy.TryGetTarget("slate", out var slate) && slate.Temperature == 25, "restored wait fires exactly once, no replay of the cast");
        var mid = new MagicModel();
        mid.TryRestore(saved);
        var midState = State(mid);
        var corrupt = new[]
        {
            ("pending names a missing node", json.Replace("\"to\":\"h.in\"", "\"to\":\"zz.in\"")),
            ("pending names a missing port", json.Replace("\"to\":\"h.in\"", "\"to\":\"h.nope\"")),
            ("pending targets a data input", json.Replace("\"to\":\"h.in\"", "\"to\":\"h.target\"")),
            ("pending due not in the future", json.Replace("\"due\":3", "\"due\":1")),
            ("active without pending", json.Replace("\"pending\":[{\"to\":\"h.in\",\"due\":3}]", "\"pending\":[]")),
            ("duplicate instance id", json.Replace("\"instances\":[", "\"instances\":[" + Instance(json) + ",")),
            ("instance id not below next id", json.Replace("\"next_instance_id\":2", "\"next_instance_id\":1")),
            ("done instance in a save", json.Replace("\"status\":\"active\"", "\"status\":\"done\"")),
            ("saved graph with a cycle", json.Replace("{\"from\":\"f.target\",\"to\":\"h.target\"}", "{\"from\":\"f.target\",\"to\":\"h.target\"},{\"from\":\"h.done\",\"to\":\"h.in\"}")),
            ("negative beat", json.Replace("\"beat\":1", "\"beat\":-1")),
        };
        foreach (var (label, text) in corrupt)
        {
            var parsed = SnapshotJson.Parse(JsonNode.Parse(text));
            h.Check(text != json && parsed is not null && !mid.TryRestore(parsed), "corrupt save parsed but refused: " + label);
            h.Check(State(mid) == midState, "  ... and the live model is unchanged");
        }
        h.Check(!mid.TryRestore(new MagicSnapshot(1, 50, 0, saved.Targets, 4, 1, null)), "version 1 with a beat is refused");
        h.Check(!mid.TryRestore(new MagicSnapshot(2, 50, 0, saved.Targets)) && State(mid) == midState,
            "version 2 without an instance list is refused (parity 'restore version 2')");
        var ok = Parse(json.Replace("\"kind\":\"heat@1\"", "\"kind\":\"heat@2\""));
        var dormantTarget = new MagicModel();
        h.Check(dormantTarget.TryRestore(ok) && dormantTarget.Instances()[0].Status == InstanceStatus.Dormant &&
                dormantTarget.Instances()[0].DormantReason == GraphReason.UnknownNodeVersion &&
                dormantTarget.Instances()[0].Pending.Count == 1, "unsupported node version restores as dormant and keeps its pending delivery");
        var dormantSaved = dormantTarget.Snapshot();
        var again2 = new MagicModel();
        h.Check(dormantSaved.Version == 2 && dormantSaved.Instances!.Count == 1 && again2.TryRestore(dormantSaved) &&
                State(again2) == State(dormantTarget), "a dormant instance is kept verbatim across another save");
        dormantTarget.Advance(10, On);
        h.Check(dormantTarget.Mana == 100 && dormantTarget.Instances()[0].Status == InstanceStatus.Dormant, "dormant instance produces nothing");
        var reserved = new MagicModel();
        h.Check(reserved.TryRestore(Parse(json.Replace("\"kind\":\"heat@1\"", "\"kind\":\"remember@1\""))) &&
                reserved.Instances()[0].DormantReason == GraphReason.ReservedNodeKind, "reserved kind in a save goes dormant");

        // No snapshot change for the legacy shape: parity relies on it.
        var plain = new MagicModel();
        plain.Cast(new[] { SpellAction.Heat, SpellAction.Push }, "amber", true);
        var ps = plain.Snapshot();
        h.Check(ps.Version == 1 && ps.Instances is null && ps.Beat == 0, "after legacy casts the snapshot is still version 1");
        plain.Advance(1, On);
        h.Check(plain.Snapshot().Version == 2 && plain.Snapshot().Instances!.Count == 0, "a model past beat 0 saves as version 2");

        // Determinism: same graph from equal snapshots gives byte-equal results.
        string Run()
        {
            var x = new MagicModel();
            x.TryRestore(Parse(json));
            var sb = new System.Text.StringBuilder();
            sb.Append(Rows(x.Spawn(readGraph, "slate", On).Trace));
            for (var b = 2; b <= 5; b++) sb.Append('/').Append(Rows(x.Advance(b, On)));
            sb.Append(State(x));
            return sb.ToString();
        }
        h.Check(Run() == Run() && Run().Length > 50, "same graph from equal snapshots: byte-equal results");

        // Declaration order, not edge order.
        var order1 = Graph("""{"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1"},{"id":"a","kind":"push@1"},{"id":"b","kind":"heat@1"}],"edges":[{"from":"start.out","to":"b.in"},{"from":"start.out","to":"a.in"},{"from":"f.target","to":"b.target"},{"from":"f.target","to":"a.target"}]}""");
        var rows = new MagicModel().Spawn(order1, "amber", On).Trace.Rows;
        h.Check(rows.Count == 2 && rows[0].Node == "a" && rows[1].Node == "b", "rows follow node declaration order, not edge order");

        // The graph canonical text keeps array order.
        var canon = GraphJson.ToJson(order1).ToJsonString();
        h.Check(canon.IndexOf("\"a\"", StringComparison.Ordinal) < canon.IndexOf("\"b\"", StringComparison.Ordinal) &&
                GraphJson.ToJson(Graph(canon)).ToJsonString() == canon, "graph JSON round trip is byte-stable and unsorted");

        // The registry's kind list is a copy: nothing a caller does to it reaches the shared registry (issue 25).
        var names1 = NodeRegistry.KindNames();
        var count1 = names1.Count;
        var mutated = false;
        try { ((IList<string>)names1).Add("zzz"); mutated = true; } catch (NotSupportedException) { }
        try { ((IList<string>)names1)[0] = "zzz"; mutated = true; } catch (NotSupportedException) { }
        try { if (names1 is List<string> raw) { raw.Clear(); mutated = true; } } catch (Exception) { }
        var names2 = NodeRegistry.KindNames();
        h.Check(!mutated && names2.Count == count1 && count1 > 0 && !names2.Contains("zzz") && names2[0] == "start" && !ReferenceEquals(names1, names2),
            "NodeRegistry.KindNames cannot be mutated through a cast, and a second call is unaffected");

        // OPEN-3 order: (instance id, node index); requests with an equal key keep their arrival order (a stable sort), so the beat is
        // deterministic even if two requests of one node ever existed. 40 equal keys are past the size where an unstable sort reorders.
        GraphInstance Inst(int id) => new(id, Graph(WaitHeat), "amber");
        var i1 = Inst(1); var i2 = Inst(2);
        var reqs = new List<PlannedRequest>();
        for (var k = 0; k < 40; k++) reqs.Add(new PlannedRequest(k % 2 == 0 ? i2 : i1, 3, new CellValue(false, "cold", 0, 49, k)));
        reqs.Add(new PlannedRequest(i2, 1)); reqs.Add(new PlannedRequest(i1, 9)); reqs.Add(new PlannedRequest(i1, 0));
        GraphRuntime.OrderRequests(reqs);
        var keysOk = true;
        for (var k = 1; k < reqs.Count; k++)
            if (reqs[k - 1].Instance.Id > reqs[k].Instance.Id || (reqs[k - 1].Instance.Id == reqs[k].Instance.Id && reqs[k - 1].Node > reqs[k].Node)) keysOk = false;
        var sameKey = reqs.Where(r => r.Instance.Id == 2 && r.Node == 3).Select(r => r.Value!.Beat).ToList();
        var oddKey = reqs.Where(r => r.Instance.Id == 1 && r.Node == 3).Select(r => r.Value!.Beat).ToList();
        h.Check(keysOk && sameKey.SequenceEqual(Enumerable.Range(0, 20).Select(x => x * 2)) && oddKey.SequenceEqual(Enumerable.Range(0, 20).Select(x => x * 2 + 1)),
            "request order is (instance id, node index) and stable for equal keys");
        return h.Report();
    }

    /// <summary>The first instance object of a snapshot text, for building a duplicate id.</summary>
    static string Instance(string json)
    {
        var start = json.IndexOf("\"instances\":[", StringComparison.Ordinal) + "\"instances\":[".Length;
        var depth = 0;
        for (var i = start; i < json.Length; i++)
        {
            if (json[i] == '{') depth++;
            else if (json[i] == '}' && --depth == 0) return json[start..(i + 1)];
        }
        throw new InvalidOperationException();
    }
}
