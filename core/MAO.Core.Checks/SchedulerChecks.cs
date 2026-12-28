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

        const SchedulerProfile legacyProfile = SchedulerProfile.LegacySameBoundary;
        h.Check(new MagicModel().Scheduler == b && new MagicModel(legacyProfile).Scheduler == legacyProfile && new MagicModel(b).Scheduler == b,
            "the default model follows the approved boundary profile; the legacy profile is only ever asked for explicitly");

        // Direct casts have no sensing: the legacy golden is the same table in both profiles.
        var (total, bad, samples) = LegacyGolden.Verify(goldenPath, b);
        foreach (var s in samples) Console.WriteLine("  DIFF " + s);
        h.Check(total == 4480 && bad == 0, $"legacy golden under the boundary profile: {total - bad}/{total} rows equal");

        // The same sensed graph: legacy acts in the same boundary, the boundary profile one boundary later.
        var legacy = new MagicModel(legacyProfile);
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
        var legacyJump = new MagicModel(legacyProfile);
        legacyJump.Spawn(Graph(WaitHeat), "amber", On);
        h.Check(legacyJump.Advance(5, On).Status == AdvanceStatus.Advanced && legacyJump.Beat == 5 && legacyJump.Mana == 98,
            "the legacy profile still allows a forward jump (GS22 keeps its expectation)");

        // A save taken under one profile restores into the other; the pending request survives and fires once.
        var src = new MagicModel(b);
        src.Spawn(Graph(Sensed), "amber", On);
        var saved = src.Snapshot();
        var saveSensed = saved;
        var src0 = new MagicModel(b);
        src0.TryRestore(saved);
        var dst = new MagicModel(b);
        h.Check(dst.TryRestore(saved) && State(dst) == State(src), "a snapshot with a deferred request restores byte-equal");
        var d1 = dst.Advance(1, On);
        var s1 = src.Advance(1, On);
        h.Check(d1.Rows.Count == 1 && s1.Rows.Count == 1 && State(dst) == State(src) && dst.Mana == 99 && dst.Advance(1, On).Rows.Count == 0,
            "restored request executes exactly once, same result as the original, no replay of the cast");

        // Snapshot and profile (a temporary prototype choice, DESIGN 14): the profile is not part of a snapshot. The model that restores
        // governs from then on; the saved pending deliveries mean the same thing in both profiles (a due beat after the saved one), so
        // a restore across profiles is accepted and no state is rewritten. A refused restore changes nothing, in either direction.
        var oldWorld = new MagicModel(legacyProfile);
        oldWorld.Spawn(Graph(WaitHeat), "amber", On);
        oldWorld.Advance(1, On);
        var oldSave = oldWorld.Snapshot();
        var newWorld = new MagicModel(b);
        h.Check(newWorld.TryRestore(oldSave) && State(newWorld) == State(oldWorld) && newWorld.Scheduler == b,
            "a save made under the legacy profile restores into a boundary model byte-equal, and the receiver keeps its own profile");
        var heldBefore = State(newWorld);
        h.Check(newWorld.Advance(5, On).Status == AdvanceStatus.NotConsecutive && State(newWorld) == heldBefore,
            "after that restore the jump the legacy model would accept is refused and nothing changes (D147)");
        var fired = newWorld.Advance(2, On);
        var firedOld = oldWorld.Advance(2, On);
        h.Check(fired.Rows.Count == 1 && firedOld.Rows.Count == 1 && State(newWorld) == State(oldWorld) && newWorld.Mana == 98,
            "stepped to the due beat both profiles fire the saved wait exactly once and end in the same state");
        var toLegacy = new MagicModel(legacyProfile);
        h.Check(toLegacy.TryRestore(saveSensed) && State(toLegacy) == State(src0) && toLegacy.Scheduler == legacyProfile &&
                toLegacy.Advance(1, On).Rows.Count == 1 && toLegacy.Mana == 99,
            "a boundary save with a deferred request restores into a legacy model and the request fires once at its boundary");
        var crossJson = SnapshotJson.ToJson(oldSave).ToJsonString();
        var broken = SnapshotJson.Parse(JsonNode.Parse(crossJson.Replace("\"due\":2", "\"due\":1")));
        var liveB = new MagicModel(b);
        liveB.Spawn(Graph(Sensed), "slate", On);
        var liveBefore = State(liveB);
        var liveL = new MagicModel(legacyProfile);
        liveL.Spawn(Graph(Sensed), "slate", On);
        var liveLBefore = State(liveL);
        h.Check(!liveB.TryRestore(broken) && State(liveB) == liveBefore && !liveL.TryRestore(broken) && State(liveL) == liveLBefore,
            "a refused restore (a pending delivery not in the future) changes nothing, whichever profile receives it");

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
        var lm = new MagicModel(legacyProfile);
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
            if (sc!["scheduler"]?.GetValue<string>() == "boundary/1" || sc["initial"] is JsonObject { Count: > 0 }) continue;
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

        // The flip (owner decision 2026-12-28): which scenarios the approved clock contradicts, and that the successors have teeth.
        var scenarioPath = Path.Combine(AppContext.BaseDirectory, "SCENARIOS.json");
        string[] conflicting = { "GS03", "GS04", "GS08", "GS21", "GS22", "GS25", "GS26", "GS28" };
        static int Number(string id) => int.Parse(id.Substring(2).TrimEnd('R'));
        var oldUnderNew = new StringWriter();
        ScenarioRunner.Run(scenarioPath, oldUnderNew, null, id => Number(id) <= 30 && !id.EndsWith('R'), "boundary/1");
        var failedOld = oldUnderNew.ToString().Split('\n').Where(l => l.StartsWith("FAIL ")).Select(l => l.Split(' ')[1]).ToArray();
        h.Check(failedOld.OrderBy(x => x, StringComparer.Ordinal).SequenceEqual(conflicting),
            "GS01-GS30 run under the boundary profile: exactly GS03, 04, 08, 21, 22, 25, 26 and 28 fail, each contradicted by D141 or D147 (" + string.Join(",", failedOld) + ")");
        var succ = new StringWriter();
        var (sp, st) = ScenarioRunner.Run(scenarioPath, succ, null, id => id.EndsWith('R'));
        var backOld = new StringWriter();
        ScenarioRunner.Run(scenarioPath, backOld, null, id => id.EndsWith('R'), "legacy/0");
        var failedBack = backOld.ToString().Split('\n').Where(l => l.StartsWith("FAIL ")).Select(l => l.Split(' ')[1]).Count();
        h.Check(st == 8 && sp == 8 && failedBack == 8,
            $"the eight R successors pass under boundary/1 ({sp}/{st}) and every one of them fails when the scheduler is set back to legacy/0 ({failedBack}/8)");
        var stray = new StringWriter();
        var (legP, legT) = ScenarioRunner.Run(scenarioPath, stray, null, id => Number(id) <= 30 && !id.EndsWith('R'));
        h.Check(legT == 30 && legP == 30, $"GS01-GS30 as written (pinned to legacy/0) still meet every expectation: {legP}/{legT}");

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
