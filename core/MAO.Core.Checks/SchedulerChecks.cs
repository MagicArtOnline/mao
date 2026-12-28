using System.Text.Json.Nodes;
using MAO.Core;

/// <summary>
/// Boundary scheduler and atomic execution units (D141, D144, D147): checks the scenario file cannot express, namely
/// profile equivalence, byte-level non-mutation on a refused advance and refused partial casts, and determinism.
/// The scenarios GS31-GS39 carry the expected timings.
/// </summary>
static class SchedulerChecks
{
    static readonly Env On = new(true, true);

    static SpellGraph Graph(string json) => GraphJson.Parse(JsonNode.Parse(json))!;

    static string State(MagicModel m) => SnapshotJson.ToJson(m.Snapshot()).ToJsonString();

    const string Sensed = """
        {"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1"},
         {"id":"r","kind":"read@1","params":{"property":"temperature"}},{"id":"k","kind":"const@1","params":{"type":"temperature","value":50}},
         {"id":"c","kind":"compare@1","params":{"op":"lt"}},{"id":"g","kind":"when@1"},{"id":"p","kind":"push@1"}],
         "edges":[{"from":"f.target","to":"r.target"},{"from":"r.obs","to":"c.lhs"},{"from":"k.value","to":"c.rhs"},
                  {"from":"c.result","to":"g.cond"},{"from":"start.out","to":"g.in"},{"from":"g.yes","to":"p.in"},{"from":"f.target","to":"p.target"}]}
        """;

    const string WaitHeat = """
        {"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1"},
         {"id":"w","kind":"wait@1","params":{"beats":2}},{"id":"h","kind":"heat@1"}],
         "edges":[{"from":"start.out","to":"w.in"},{"from":"w.out","to":"h.in"},{"from":"f.target","to":"h.target"}]}
        """;

    const string PartialGraph = """
        {"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1"},
         {"id":"h","kind":"heat@1"},{"id":"p","kind":"push@1"}],
         "edges":[{"from":"start.out","to":"h.in"},{"from":"start.out","to":"p.in"},{"from":"f.target","to":"h.target"}]}
        """;

    public static bool Run(string goldenPath)
    {
        var h = new Harness("SCHEDULER");
        var b = SchedulerProfile.Boundary1;

        h.Check(new MagicModel().Scheduler == SchedulerProfile.LegacySameBoundary && new MagicModel(b).Scheduler == b,
            "the default model keeps the legacy profile; the boundary profile is opt-in");

        // Direct casts have no sensing: the legacy golden is the same table in both profiles.
        var (total, bad, samples) = LegacyGolden.Verify(goldenPath, b);
        foreach (var s in samples) Console.WriteLine("  DIFF " + s);
        h.Check(total == 4480 && bad == 0, $"legacy golden under the boundary profile: {total - bad}/{total} rows equal");

        // The same sensed graph: legacy acts in the same boundary, the boundary profile one boundary later.
        var legacy = new MagicModel();
        var lr = legacy.Spawn(Graph(Sensed), "amber", On);
        var boundary = new MagicModel(b);
        var br = boundary.Spawn(Graph(Sensed), "amber", On);
        h.Check(lr.Trace.Rows.Count == 1 && br.Trace.Rows.Count == 0 && br.Trace.Decisions.Count == 1 &&
                boundary.Mana == 100 && legacy.Mana == 99, "new sensing: the push is requested for the next boundary, not executed in this one");
        var pend = boundary.Instances()[0].Pending;
        h.Check(pend.Count == 1 && pend[0].To == "p.in" && pend[0].Due == 1, "the request is a pending delivery due at boundary n+1");
        var t1 = boundary.Advance(1, On);
        h.Check(t1.Rows.Count == 1 && t1.Rows[0].Status == CastStatus.Applied && t1.Decisions.Count == 0 && t1.Reads.Count == 0 &&
                boundary.Mana == 99, "boundary n+1 executes it without measuring again");

        // A refused advance changes nothing, byte for byte; a repeat of a boundary is never replayed.
        var m = new MagicModel(b);
        m.Spawn(Graph(WaitHeat), "amber", On);
        var before = State(m);
        foreach (var (beat, want) in new[] { (2, AdvanceStatus.NotConsecutive), (100, AdvanceStatus.NotConsecutive),
                     (0, AdvanceStatus.NotForward), (-5, AdvanceStatus.NotForward), (int.MaxValue, AdvanceStatus.BeyondLimit) })
        {
            var t = m.Advance(beat, On);
            h.Check(t.Status == want && t.Rows.Count == 0 && t.Decisions.Count == 0 && t.Reads.Count == 0 && State(m) == before && m.Beat == 0,
                $"Advance({beat}) from 0 is {want} and changes nothing");
        }
        h.Check(m.Advance(1, On).Status == AdvanceStatus.Advanced && m.Advance(2, On).Rows.Count == 1 && m.Mana == 98, "consecutive advances apply the due heat once");
        var after = State(m);
        h.Check(m.Advance(2, On).Status == AdvanceStatus.NotForward && m.Advance(1, On).Status == AdvanceStatus.NotForward && State(m) == after && m.Mana == 98,
            "re-reaching a passed boundary applies nothing a second time");

        // Beyond the limit: refused in both profiles, nothing changes.
        foreach (var p in new[] { SchedulerProfile.LegacySameBoundary, b })
        {
            var edge = new MagicModel(p);
            h.Check(edge.TryRestore(new MagicSnapshot(MagicModel.SnapshotVersion, 100, 0, edge.Snapshot().Targets, MagicModel.MaxBeat, 1, Array.Empty<InstanceInfo>())),
                $"setup at the last boundary ({p})");
            var s0 = State(edge);
            h.Check(edge.Advance(MagicModel.MaxBeat, On).Status == AdvanceStatus.NotForward && State(edge) == s0, $"the last boundary is not replayed ({p})");
        }
        var legacyJump = new MagicModel();
        legacyJump.Spawn(Graph(WaitHeat), "amber", On);
        h.Check(legacyJump.Advance(5, On).Status == AdvanceStatus.Advanced && legacyJump.Beat == 5 && legacyJump.Mana == 98,
            "the legacy profile still allows a forward jump (GS22 keeps its expectation)");

        // A save taken under one profile restores into the other; the pending request survives and fires once.
        var src = new MagicModel(b);
        src.Spawn(Graph(Sensed), "amber", On);
        var saved = src.Snapshot();
        var dst = new MagicModel(b);
        h.Check(dst.TryRestore(saved) && State(dst) == State(src), "a snapshot with a deferred request restores byte-equal");
        var d1 = dst.Advance(1, On);
        var s1 = src.Advance(1, On);
        h.Check(d1.Rows.Count == 1 && s1.Rows.Count == 1 && State(dst) == State(src) && dst.Mana == 99 && dst.Advance(1, On).Rows.Count == 0,
            "restored request executes exactly once, same result as the original, no replay of the cast");

        // D144 partial cast.
        var pm = new MagicModel(b);
        var pr = pm.Spawn(Graph(PartialGraph), "amber", On);
        h.Check(pr.Accepted && pr.RejectedBranches.Count == 1 && pr.RejectedBranches[0] == "p" && pr.Trace.Rows.Count == 2 &&
                pr.Trace.Rows[0].Status == CastStatus.GraphInvalid && pr.Trace.Rows[0].Reason == GraphReason.MissingInput && pr.Trace.Rows[0].Node == "p" &&
                pr.Trace.Rows[1].Status == CastStatus.Applied && pm.CastCount == 1 && pm.Mana == 98,
            "boundary profile: the isolated defective branch is refused and reported, the valid branch runs, one cast counted");
        var saveP = pm.Snapshot();
        var back = new MagicModel(b);
        h.Check(back.TryRestore(saveP) && State(back) == State(pm), "what is saved is the eligible closure only, and it restores");
        var lm = new MagicModel();
        var lp = lm.Spawn(Graph(PartialGraph), "amber", On);
        h.Check(!lp.Accepted && lp.Reason == GraphReason.MissingInput && lp.RejectedBranches.Count == 0 && lm.CastCount == 0 && lm.Mana == 100,
            "legacy profile: the same graph is still refused whole");

        // Every graph the scenario file expects to be refused whole under the legacy profile is refused with the same
        // reason under the boundary profile, because each holds no separable branch that would do anything.
        var doc = JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "SCENARIOS.json")))!;
        var compared = 0;
        var diff = new List<string>();
        foreach (var sc in doc["scenarios"]!.AsArray())
        {
            if (sc!["scheduler"] is not null || sc["initial"] is JsonObject { Count: > 0 }) continue;
            foreach (var step in sc["steps"]!.AsArray())
                foreach (var op in step!["ops"]!.AsArray())
                {
                    if (op!["op"]!.GetValue<string>() != "cast" || op["expect"]?["accepted"]?.GetValue<bool>() != false) continue;
                    var want = op["expect"]!["reason"]!.GetValue<string>();
                    var bm = new MagicModel(b);
                    var before2 = State(bm);
                    var r = bm.Spawn(GraphJson.Parse(op["graph"]), op["context"]?["target"]?.GetValue<string>(), On);
                    var got = r.Status == CastStatus.GraphInvalid ? r.Reason.ToString() : r.Status.ToString();
                    compared++;
                    if (r.Accepted || got != want || State(bm) != before2) diff.Add($"{sc["id"]}: want {want} got {(r.Accepted ? "accepted" : got)}");
                }
        }
        h.Check(compared >= 25 && diff.Count == 0, $"{compared} legacy refusals stay whole refusals with the same reason ({string.Join("; ", diff)})");

        // Determinism: the same calls give the same bytes.
        string Run1()
        {
            var x = new MagicModel(b);
            x.Spawn(Graph(Sensed), "amber", On); x.Spawn(Graph(PartialGraph), "slate", On); x.Spawn(Graph(WaitHeat), "bench", On);
            for (var beat = 1; beat <= 4; beat++) x.Advance(beat, On);
            return State(x);
        }
        h.Check(Run1() == Run1(), "boundary profile is deterministic");
        return h.Report();
    }
}
