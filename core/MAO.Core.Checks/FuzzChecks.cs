using System.Text.Json;
using System.Text.Json.Nodes;
using MAO.Core;

/// <summary>
/// Deterministic seeded fuzz (issue 27). Fixed seeds and bounded iteration counts, so the run is identical everywhere and stays
/// within seconds. Valid graphs and snapshots are mutated at the JSON tree and the properties below must hold for every mutant:
/// no exception escapes; a verdict is stable (asked twice, same answer); every accepted graph round-trips through export and
/// import byte for byte; a refused restore leaves the live model exactly as it was; an accepted snapshot keeps running and
/// snapshot -> restore -> snapshot is a fixpoint. Any failing mutant prints its seed index and text so it can be replayed.
/// </summary>
static class FuzzChecks
{
    public const int GraphSeed = 20261228;
    public const int SnapshotSeed = 20261229;
    public const int GraphIterations = 6000;
    public const int SnapshotIterations = 6000;
    static readonly Env On = new(true, true);

    static readonly object?[] Pool =
    {
        null, true, false, 0, -1, 1, 2, 3, 10, 11, 16, 17, 64, 65, 2147483647, 2147483648L, 1000000000, 1000000001, 1.5, -0.0,
        "", "a", "start", "start@1", "heat@1", "heat@2", "wait@1", "wait@2", "find@1", "when@1", "Bad Id", "mao.spellgraph/1", "mao.spellgraph/2",
        "start.out", "h.in", "w.in", "f.target", "x.y", "amber", "slate", "ghost", "active", "dormant", "done", "cold", "\ud800", "7", "NaN",
        new string('x', 65)
    };

    static JsonNode? PoolNode(Random r)
    {
        var v = Pool[r.Next(Pool.Length)];
        return v switch
        {
            null => null,
            bool b => JsonValue.Create(b),
            int i => JsonValue.Create(i),
            long l => JsonValue.Create(l),
            double d => JsonValue.Create(d),
            string s => JsonValue.Create(s),
            _ => null
        };
    }

    static void Collect(JsonNode? n, List<JsonNode> all)
    {
        if (n is null) return;
        all.Add(n);
        if (n is JsonObject o) foreach (var kv in o) Collect(kv.Value, all);
        else if (n is JsonArray a) foreach (var x in a) Collect(x, all);
    }

    /// <summary>One structural mutation somewhere in the tree.</summary>
    static void Mutate(JsonNode root, Random r)
    {
        var all = new List<JsonNode>();
        Collect(root, all);
        var target = all[r.Next(all.Count)];
        switch (r.Next(8))
        {
            case 0 when target is JsonObject o && o.Count > 0:   // replace one member value
                o[o.ElementAt(r.Next(o.Count)).Key] = PoolNode(r);
                break;
            case 1 when target is JsonArray a && a.Count > 0:    // replace one element
                a[r.Next(a.Count)] = PoolNode(r);
                break;
            case 2 when target is JsonObject o && o.Count > 0:   // delete a member
                o.Remove(o.ElementAt(r.Next(o.Count)).Key);
                break;
            case 3 when target is JsonArray a && a.Count > 0:    // delete an element
                a.RemoveAt(r.Next(a.Count));
                break;
            case 4 when target is JsonArray a && a.Count > 0:    // duplicate an element (copies are deep)
                a.Add(JsonNode.Parse(a[r.Next(a.Count)]?.ToJsonString() ?? "null"));
                break;
            case 5 when target is JsonArray a && a.Count > 1:    // swap two elements
                var i = r.Next(a.Count); var j = r.Next(a.Count);
                var x = a[i]?.ToJsonString() ?? "null"; var y = a[j]?.ToJsonString() ?? "null";
                a[i] = JsonNode.Parse(y); a[j] = JsonNode.Parse(x);
                break;
            case 6 when target is JsonObject o:                   // add an unknown member
                o["k" + r.Next(5)] = PoolNode(r);
                break;
            case 7 when target is JsonValue:                      // retype a leaf in place via its parent
                Replace(root, target, PoolNode(r));
                break;
        }
    }

    static void Replace(JsonNode root, JsonNode target, JsonNode? with)
    {
        var parent = target.Parent;
        if (parent is JsonObject o) { foreach (var kv in o.ToArray()) if (ReferenceEquals(kv.Value, target)) { o[kv.Key] = with; return; } }
        else if (parent is JsonArray a) { var i = a.IndexOf(target); if (i >= 0) a[i] = with; }
    }

    static string Canon(MagicModel m) => SnapshotJson.ToJson(m.Snapshot()).ToJsonString();

    static JsonNode Clone(JsonNode n) => JsonNode.Parse(n.ToJsonString())!;

    static JsonNode ExampleGraph(string name)
    {
        var ed = new GraphEditor();
        if (!EditorExamples.Build(ed, name).Ok) throw new InvalidOperationException(name);
        return JsonNode.Parse(GraphJson.ToJson(ed.ToSpellGraph()).ToJsonString())!;
    }

    /// <summary>A running model after a few beats, saved as snapshot JSON (version 3 for keep-warm, 2 for heat-after-wait, 5 when the target is a newer body).</summary>
    static JsonNode RunningSnapshot(string example, int beats, string target = "amber", int sitting = 0)
    {
        var ed = new GraphEditor();
        EditorExamples.Build(ed, example);
        var m = new MagicModel();
        m.Spawn(ed.ToSpellGraph(), target, On);
        for (var b = 1; b <= beats; b++) m.Advance(b, On);
        for (var k = 0; k < sitting; k++) m.Absorb("frost", 50, Posture.Focused, true);
        return JsonNode.Parse(SnapshotJson.ToJson(m.Snapshot()).ToJsonString())!;
    }

    public static bool Run()
    {
        var h = new Harness("FUZZ");
        var started = DateTime.UtcNow;
        GraphFuzz(h);
        SnapshotFuzz(h);
        Console.WriteLine($"  fuzz elapsed {(DateTime.UtcNow - started).TotalSeconds:F1}s");
        return h.Report();
    }

    static void GraphFuzz(Harness h)
    {
        var bases = new[] { ExampleGraph("heat-after-wait"), ExampleGraph("keep-warm") };
        foreach (var b in bases) h.Check(GraphValidator.Validate(GraphJson.Parse(Clone(b))).Ok, "fuzz base graph is valid");
        var r = new Random(GraphSeed);
        int badBounds = 0, valid = 0, refused = 0, thrown = 0, unstable = 0, notRoundTrip = 0, notResumable = 0, notFixpoint = 0;
        var reasons = new HashSet<GraphReason>();
        string? firstBad = null;
        for (var it = 0; it < GraphIterations; it++)
        {
            var doc = Clone(bases[it % bases.Length]);
            for (var k = 1 + r.Next(3); k > 0; k--) Mutate(doc, r);
            var text = doc.ToJsonString();
            try
            {
                var g = GraphJson.Parse(JsonNode.Parse(text));
                var v1 = GraphValidator.Validate(g);
                var v2 = GraphValidator.Validate(g);
                if (v1.Reason != v2.Reason || v1.Where != v2.Where) { unstable++; firstBad ??= $"#{it} unstable {text}"; }
                if (!v1.Ok) { refused++; reasons.Add(v1.Reason); continue; }
                valid++;
                // An independent oracle for "accepted": the bounds the validator is meant to enforce hold for every graph it lets through.
                if (!AcceptedGraphWithinBounds(g!)) { badBounds++; firstBad ??= $"#{it} accepted but out of bounds {text}"; }
                // Export/import is byte identical for every accepted graph.
                var out1 = GraphJson.ToJson(g!).ToJsonString();
                var back = GraphJson.Parse(JsonNode.Parse(out1));
                if (!GraphValidator.Validate(back).Ok || GraphJson.ToJson(back!).ToJsonString() != out1) { notRoundTrip++; firstBad ??= $"#{it} round trip {text}"; }
                // A valid graph runs, saves, and the save restores to the same state.
                var m = new MagicModel();
                if (!m.Spawn(g, "amber", On).Accepted) { notResumable++; firstBad ??= $"#{it} valid graph refused by Spawn {text}"; continue; }
                for (var b = 1; b <= 40; b++) m.Advance(b, On);
                var snap = m.Snapshot();
                var fresh = new MagicModel();
                if (!fresh.TryRestore(snap)) { notResumable++; firstBad ??= $"#{it} own snapshot refused {text}"; continue; }
                if (Canon(fresh) != Canon(m)) { notFixpoint++; firstBad ??= $"#{it} snapshot not idempotent {text}"; }
            }
            catch (Exception ex) { thrown++; firstBad ??= $"#{it} {ex.GetType().Name}: {ex.Message} {ex.StackTrace?.Split('\n')[0]} {ex.StackTrace?.Split('\n').ElementAtOrDefault(1)} {text}"; }
        }
        h.Check(thrown == 0, $"graph fuzz: {GraphIterations} mutants (seed {GraphSeed}), no exception escapes");
        h.Check(unstable == 0, "graph fuzz: the validator verdict is stable (same graph, same reason and place)");
        h.Check(notRoundTrip == 0, $"graph fuzz: every accepted graph ({valid}) round-trips through export and import byte-identically");
        h.Check(notResumable == 0 && notFixpoint == 0, "graph fuzz: an accepted graph spawns, runs 40 beats, and restore(snapshot(m)).snapshot == snapshot(m)");
        h.Check(badBounds == 0, "graph fuzz: every accepted graph is within the documented bounds (own oracle: ids unique and well formed, one start, node/edge/param/text limits)");
        h.Check(valid >= 200 && refused >= 1000 && reasons.Count >= 8,
            $"graph fuzz is not vacuous: {valid} valid, {refused} refused over {reasons.Count} distinct reasons");
        if (firstBad is not null) Console.WriteLine("  first failing mutant " + firstBad);
    }

    static bool AcceptedGraphWithinBounds(SpellGraph g)
    {
        var nodes = g.Nodes!; var edges = g.Edges!;
        if (g.Schema != SpellGraph.CurrentSchema || nodes.Count is < 1 or > GraphLimits.MaxNodes || edges.Count > GraphLimits.MaxEdges) return false;
        var ids = new HashSet<string>(StringComparer.Ordinal);
        var starts = 0;
        foreach (var n in nodes)
        {
            var id = n!.Id!;
            if (id.Length is < 1 or > GraphLimits.MaxIdLength || id[0] < 'a' || id[0] > 'z' || !ids.Add(id)) return false;
            if (id.Any(c => !(c is >= 'a' and <= 'z' || c is >= '0' and <= '9' || c == '_'))) return false;
            if (n.Kind!.Length > GraphLimits.MaxTextLength || n.Params.Count > GraphLimits.MaxParamsPerNode) return false;
            if (n.Kind == "start@1") starts++;
            foreach (var p in n.Params)
                if (p.Key.Length > GraphLimits.MaxTextLength || (p.Value is string s && s.Length > GraphLimits.MaxTextLength) ||
                    !(p.Value is null or string or bool or int or long)) return false;
        }
        if (starts != 1) return false;
        foreach (var e in edges)
        {
            var from = e!.From!; var to = e.To!;
            if (from.Length > GraphLimits.MaxTextLength || to.Length > GraphLimits.MaxTextLength) return false;
            if (!ids.Contains(from.Split('.')[0]) || !ids.Contains(to.Split('.')[0])) return false;
        }
        return true;
    }

    static bool AcceptedSnapshotWithinBounds(MagicModel m)
    {
        var s = m.Snapshot();
        if (s.Mana < 0 || s.Mana > m.Capacity || m.Capacity is < MagicModel.MaxMana or > MagicModel.MaxMana + Tunables.MaxCapacityGain || s.CastCount is < 0 or > MagicModel.MaxCastCount || s.Beat is < 0 or > MagicModel.MaxBeat || s.NextInstanceId < 1) return false;
        if (s.Targets.Count != 3 || s.Targets.Values.Any(t => t.Temperature is < 20 or > MagicModel.MaxTemperature)) return false;
        // Bodies beyond the first three (DESIGN 3.7) appear in version 5 only, changed ones only, with the catalogue's own constants.
        // Version 6 may carry them beside its absorption block (DESIGN 3.8), which no other version has.
        if ((s.Version == 6) != (s.Absorption is not null) || (s.Version < 6 && (s.Version == 5) != (s.Bodies.Count > 0))) return false;
        foreach (var b in s.Bodies)
            if (!LabBodies.TryGet(b.Key, out var body) || body.InEverySnapshot || b.Value.HeatCapacity != body.HeatCapacity || b.Value.Movable != body.Movable ||
                b.Value.Temperature is <= 20 or > MagicModel.MaxTemperature) return false;
        var ids = new HashSet<int>();
        foreach (var i in s.Instances ?? Array.Empty<InstanceInfo>())
            if (i.Id < 1 || i.Id >= s.NextInstanceId || !ids.Add(i.Id) || i.Cells.Count > GraphLimits.MaxCells || i.Pending.Count > GraphLimits.MaxPendingPerInstance) return false;
        return ids.Count <= GraphLimits.MaxActiveInstances + GraphLimits.MaxRetainedDone;
    }

    static void SnapshotFuzz(Harness h)
    {
        var bases = new[] { RunningSnapshot("keep-warm", 5), RunningSnapshot("heat-after-wait", 1), RunningSnapshot("keep-warm", 9), RunningSnapshot("keep-warm", 5, "barrel"), RunningSnapshot("keep-warm", 5, sitting: 20), RunningSnapshot("keep-warm", 5, "barrel", 500) };
        foreach (var b in bases) h.Check(new MagicModel().TryRestore(SnapshotJson.Parse(b)), "fuzz base snapshot restores");
        var r = new Random(SnapshotSeed);
        int outOfBounds = 0, accepted = 0, refused = 0, thrown = 0, unstable = 0, changed = 0, notFixpoint = 0, stuck = 0;
        string? firstBad = null;
        var liveText = Canon(Running());
        for (var it = 0; it < SnapshotIterations; it++)
        {
            var doc = Clone(bases[it % bases.Length]);
            for (var k = 1 + r.Next(3); k > 0; k--) Mutate(doc, r);
            var text = doc.ToJsonString();
            try
            {
                var snap = SnapshotJson.Parse(JsonNode.Parse(text));
                if (snap is null) { refused++; continue; }
                var live = Running();
                var ok = live.TryRestore(snap);
                var ok2 = new MagicModel().TryRestore(snap);
                if (ok != ok2) { unstable++; firstBad ??= $"#{it} verdict differs by model {text}"; }
                if (!ok)
                {
                    refused++;
                    if (Canon(live) != liveText) { changed++; firstBad ??= $"#{it} refusal changed the live model {text}"; }
                    continue;
                }
                accepted++;
                if (!AcceptedSnapshotWithinBounds(live)) { outOfBounds++; firstBad ??= $"#{it} accepted but out of bounds {text}"; }
                var saved = Canon(live);
                var again = new MagicModel();
                if (!again.TryRestore(SnapshotJson.Parse(JsonNode.Parse(saved))) || Canon(again) != saved) { notFixpoint++; firstBad ??= $"#{it} not a fixpoint {text}"; }
                var from = live.Beat;
                for (var b = from + 1; b <= from + 20; b++) live.Advance(b, On);
                var next = Canon(live);
                var third = new MagicModel();
                if (!third.TryRestore(SnapshotJson.Parse(JsonNode.Parse(next))) || Canon(third) != next) { stuck++; firstBad ??= $"#{it} run-on state does not re-save {text}"; }
            }
            catch (Exception ex) { thrown++; firstBad ??= $"#{it} {ex.GetType().Name}: {ex.Message} {ex.StackTrace?.Split('\n')[0]} {ex.StackTrace?.Split('\n').ElementAtOrDefault(1)} {text}"; }
        }
        h.Check(thrown == 0, $"snapshot fuzz: {SnapshotIterations} mutants (seed {SnapshotSeed}), no exception escapes");
        h.Check(unstable == 0, "snapshot fuzz: a verdict does not depend on the model it is offered to");
        h.Check(changed == 0, $"snapshot fuzz: a refused restore leaves the live model unchanged ({refused} refusals)");
        h.Check(notFixpoint == 0 && stuck == 0, $"snapshot fuzz: an accepted snapshot ({accepted}) is a fixpoint and keeps running for 20 beats");
        h.Check(outOfBounds == 0, "snapshot fuzz: every accepted snapshot is within the documented bounds (own oracle: mana, counter, beat, temperatures, ids, cells, pending)");
        h.Check(accepted >= 200 && refused >= 1000, $"snapshot fuzz is not vacuous: {accepted} accepted, {refused} refused");
        if (firstBad is not null) Console.WriteLine("  first failing mutant " + firstBad);
    }

    static MagicModel Running()
    {
        var ed = new GraphEditor();
        EditorExamples.Build(ed, "keep-warm");
        var m = new MagicModel();
        m.Spawn(ed.ToSpellGraph(), "slate", On);
        for (var b = 1; b <= 3; b++) m.Advance(b, On);
        return m;
    }
}
