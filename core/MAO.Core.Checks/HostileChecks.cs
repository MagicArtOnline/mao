using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using MAO.Core;

/// <summary>
/// The shared hostile-input corpus (contracts/hostile/*.json, issue 28) for the graph and snapshot parsers. Each entry states a
/// verdict class (refused with a reason, or accepted and bounded) and this runner holds the C# side to it. A refusal must also
/// leave a live model exactly as it was, and no entry may throw. Verdict vocabulary: graph NotJson | GraphReason name;
/// snapshot NotJson | Shape | Restore | Ok.
/// </summary>
static class HostileChecks
{
    /// <summary>Builds the text of an entry: either its literal "text" or prefix + count x unit ("{i}" = 0-based index) + suffix.</summary>
    public static string TextOf(JsonNode entry)
    {
        if (entry["text"] is JsonValue t) return t.GetValue<string>();
        var g = entry["generate"]!;
        var sb = new StringBuilder(g["prefix"]!.GetValue<string>());
        var unit = g["unit"]!.GetValue<string>();
        var count = g["count"]!.GetValue<int>();
        var indexed = unit.Contains("{i}");
        for (var i = 0; i < count; i++) sb.Append(indexed ? unit.Replace("{i}", i.ToString()) : unit);
        return sb.Append(g["suffix"]!.GetValue<string>()).ToString();
    }

    public static JsonArray Load(string name)
    {
        var doc = JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "hostile", name)))!;
        if (doc["format"]!.GetValue<string>() != "mao.hostile/1") throw new InvalidOperationException("unknown corpus format in " + name);
        return doc["entries"]!.AsArray();
    }

    /// <summary>The verdict must be one of the entry's stated reasons ("reason", or any of "reason_any_of" where parsers legitimately differ).</summary>
    static bool Matches(JsonNode expect, string verdict)
    {
        var any = expect["reason_any_of"] is JsonArray a ? a.Select(x => x!.GetValue<string>()).ToArray() : new[] { expect["reason"]!.GetValue<string>() };
        return any.Contains(verdict);
    }

    static bool Accepted(string verdict) => verdict is "None" or "Ok";

    static string Canon(MagicModel m) => SnapshotJson.ToJson(m.Snapshot()).ToJsonString();

    /// <summary>A model with something to lose: a running keep-warm style graph, so a refused restore has state to damage.</summary>
    static MagicModel Live()
    {
        var m = new MagicModel();
        var ed = new GraphEditor();
        if (!EditorExamples.Build(ed, "keep-warm").Ok) throw new InvalidOperationException("example");
        m.Spawn(ed.ToSpellGraph(), "amber", new Env(true, true));
        m.Advance(1, new Env(true, true));
        m.Advance(2, new Env(true, true));
        return m;
    }

    public static string GraphVerdict(string text, out SpellGraph? graph)
    {
        graph = null;
        // Only the text-to-data step may refuse as NotJson: an unparseable text, a duplicate key (this parser refuses it with an
        // ArgumentException) or a string that is not valid UTF-16 (InvalidOperationException when read). The model is never wrapped.
        try { graph = GraphJson.Parse(JsonNode.Parse(text)); }
        catch (Exception ex) when (ex is JsonException or ArgumentException or InvalidOperationException or FormatException) { return "NotJson"; }
        return GraphValidator.Validate(graph).Reason.ToString();
    }

    public static string SnapshotVerdict(string text, MagicModel live)
    {
        MagicSnapshot? snap;
        try { snap = SnapshotJson.Parse(JsonNode.Parse(text)); }
        catch (Exception ex) when (ex is JsonException or ArgumentException or InvalidOperationException or FormatException) { return "NotJson"; }
        if (snap is null) return "Shape";
        return live.TryRestore(snap) ? "Ok" : "Restore";
    }

    public static bool Run()
    {
        var h = new Harness("HOSTILE-GRAPH-SNAPSHOT");
        var graphs = Load("graph.json");
        var snaps = Load("snapshot.json");
        h.Check(graphs.Count + snaps.Count >= 80, $"corpus holds {graphs.Count} graph and {snaps.Count} snapshot entries");
        var refusedSeen = 0;
        var acceptedSeen = 0;

        foreach (var e in graphs)
        {
            var id = e!["id"]!.GetValue<string>();
            string verdict;
            var live = Live();
            var before = Canon(live);
            try
            {
                verdict = GraphVerdict(TextOf(e), out var graph);
                // Whatever the verdict, handing the graph to the model must not throw and a refusal must not touch it.
                var spawn = live.Spawn(graph, "amber", new Env(true, true));
                var refused = !Accepted(verdict);
                if (refused && (spawn.Accepted || Canon(live) != before)) verdict += "+ModelChanged";
            }
            catch (Exception ex) { verdict = "THROW:" + ex.GetType().Name; }
            var ok = Matches(e["expect"]!, verdict);
            if (ok) { if (Accepted(verdict)) acceptedSeen++; else refusedSeen++; }
            h.Check(ok, $"graph {id}: {e["what"]!.GetValue<string>()} -> {verdict}");
        }

        foreach (var e in snaps)
        {
            var id = e!["id"]!.GetValue<string>();
            string verdict;
            var live = Live();
            var before = Canon(live);
            try
            {
                verdict = SnapshotVerdict(TextOf(e), live);
                if (verdict is not "Ok" && Canon(live) != before) verdict += "+LiveStateChanged";
                else if (verdict == "Ok")
                {
                    // Accepted means usable: it keeps running and saves again.
                    live.Advance(live.Beat + 1, new Env(true, true));
                    if (!new MagicModel().TryRestore(live.Snapshot())) verdict += "+NotResavable";
                }
            }
            catch (Exception ex) { verdict = "THROW:" + ex.GetType().Name; }
            var ok = Matches(e["expect"]!, verdict);
            if (ok) { if (Accepted(verdict)) acceptedSeen++; else refusedSeen++; }
            h.Check(ok, $"snapshot {id}: {e["what"]!.GetValue<string>()} -> {verdict}");
        }
        h.Check(refusedSeen >= 60 && acceptedSeen >= 3, $"the corpus exercises both classes ({refusedSeen} refused, {acceptedSeen} accepted)");
        return h.Report();
    }
}
