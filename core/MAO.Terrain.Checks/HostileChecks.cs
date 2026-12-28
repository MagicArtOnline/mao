using System.Text;
using System.Text.Json.Nodes;
using MAO.Terrain;

/// <summary>
/// The shared hostile-input corpus (contracts/hostile/terrain-import.json, issue 28) for DeltaTerrain.ImportJson. Each entry states a
/// verdict class and the ImportStatus it must produce; a refusal must leave the live terrain exactly as it was and nothing may throw.
/// </summary>
static class HostileChecks
{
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

    static string? Corpus()
    {
        for (var d = new DirectoryInfo(AppContext.BaseDirectory); d != null; d = d.Parent)
        {
            var p = Path.Combine(d.FullName, "contracts", "hostile", "terrain-import.json");
            if (File.Exists(p)) return p;
        }
        return null;
    }

    /// <summary>The terrain before each import: a few edits, so a refusal has something to damage.</summary>
    static DeltaTerrain Live()
    {
        var t = new DeltaTerrain(new FieldLabBaseline());
        t.Edit(new Cell(7, 2, 8), false);
        t.Edit(new Cell(2, 1, 2), false);
        return t;
    }

    public static (int Total, int Failed) Run(Action<bool, string> check)
    {
        var path = Corpus();
        var total = 0;
        var failed = 0;
        void C(bool ok, string label) { total++; if (!ok) failed++; check(ok, label); }
        if (path is null) { C(false, "hostile corpus contracts/hostile/terrain-import.json not found"); return (total, failed); }
        var doc = JsonNode.Parse(File.ReadAllText(path))!;
        C(doc["format"]!.GetValue<string>() == "mao.hostile/1", "terrain corpus has the known format");
        var entries = doc["entries"]!.AsArray();
        C(entries.Count >= 40, $"terrain corpus holds {entries.Count} entries");
        var refused = 0;
        var accepted = 0;
        foreach (var e in entries)
        {
            var id = e!["id"]!.GetValue<string>();
            var expect = e["expect"]!;
            var any = expect["reason_any_of"] is JsonArray a ? a.Select(x => x!.GetValue<string>()).ToArray() : new[] { expect["reason"]!.GetValue<string>() };
            string verdict;
            var t = Live();
            var before = t.ExportJson();
            try
            {
                var r = t.ImportJson(TextOf(e));
                verdict = r.Status.ToString();
                if (!r.Accepted && t.ExportJson() != before) verdict += "+LiveStateChanged";
                if (r.Accepted)
                {
                    var saved = t.ExportJson();
                    var again = new DeltaTerrain(new FieldLabBaseline());
                    if (!again.ImportJson(saved).Accepted || again.ExportJson() != saved) verdict += "+NotResavable";
                }
            }
            catch (Exception ex) { verdict = "THROW:" + ex.GetType().Name; }
            var ok = any.Contains(verdict);
            if (ok) { if (verdict == "Ok") accepted++; else refused++; }
            C(ok, $"terrain {id}: {e["what"]!.GetValue<string>()} -> {verdict}");
        }
        C(refused >= 30 && accepted >= 2, $"the terrain corpus exercises both classes ({refused} refused, {accepted} accepted)");
        return (total, failed);
    }
}
