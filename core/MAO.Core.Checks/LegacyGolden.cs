using System.Globalization;
using System.Text;
using MAO.Core;

/// <summary>
/// Golden table of the legacy MagicModel.Cast behaviour. The table file (legacy-golden.txt) was captured
/// from the implementation that existed BEFORE the graph-backed Cast (IMPLEMENTATION-PLAN "Tests to add
/// first" #3). Regenerating it with --emit-legacy-golden is only meaningful against that old code; a
/// regenerated file from a changed Cast would prove nothing.
/// </summary>
static class LegacyGolden
{
    static readonly (string Name, SpellAction[]? Actions)[] Recipes =
    {
        ("H", new[] { SpellAction.Heat }),
        ("P", new[] { SpellAction.Push }),
        ("HP", new[] { SpellAction.Heat, SpellAction.Push }),
        ("PH", new[] { SpellAction.Push, SpellAction.Heat }),
        ("HH", new[] { SpellAction.Heat, SpellAction.Heat }),
        ("PP", new[] { SpellAction.Push, SpellAction.Push }),
        ("null", null),
        ("empty", Array.Empty<SpellAction>()),
        ("HPH", new[] { SpellAction.Heat, SpellAction.Push, SpellAction.Heat }),
        ("UH", new[] { SpellAction.Unknown, SpellAction.Heat }),
        ("HU", new[] { SpellAction.Heat, SpellAction.Unknown }),
        ("U", new[] { SpellAction.Unknown }),
        ("UU", new[] { SpellAction.Unknown, SpellAction.Unknown }),
        ("7P", new[] { (SpellAction)7, SpellAction.Push }),
    };

    static readonly string?[] Targets = { "amber", "slate", "bench", null, "ghost" };

    // (mana, temperature of all three bodies, cast count)
    static IEnumerable<(int Mana, int Temp, int Count)> Setups()
    {
        foreach (var mana in new[] { 100, 3, 2, 1, 0 })
            foreach (var temp in new[] { 20, 195, 200 })
                yield return (mana, temp, 0);
        yield return (100, 20, MagicModel.MaxCastCount);
    }

    static MagicModel Make(int mana, int temp, int count, SchedulerProfile profile)
    {
        var m = new MagicModel(profile);
        var t = new Dictionary<string, TargetState>
        {
            ["amber"] = new(temp, 2, true), ["slate"] = new(temp, 4, true), ["bench"] = new(temp, 10, false)
        };
        if (!m.TryRestore(new MagicSnapshot(1, mana, count, t))) throw new InvalidOperationException("setup");
        return m;
    }

    static string F(float v) => v.ToString("0.###", CultureInfo.InvariantCulture);

    public static IEnumerable<(string Key, string Value)> Rows(SchedulerProfile profile = SchedulerProfile.LegacySameBoundary)
    {
        foreach (var (mana, temp, count) in Setups())
        foreach (var (name, actions) in Recipes)
        foreach (var target in Targets)
        foreach (var contact in new[] { true, false })
        foreach (var reaction in new[] { true, false })
        {
            var m = Make(mana, temp, count, profile);
            var results = m.Cast(actions, target, contact, reaction);
            var sb = new StringBuilder();
            foreach (var r in results)
                sb.Append($"{(int)r.Action}:{r.Status}:{r.ManaCost}:{r.HeatEnergy}:{F(r.Impulse)};");
            sb.Append($"|{m.Mana},{m.CastCount}");
            foreach (var id in new[] { "amber", "slate", "bench" })
            {
                m.TryGetTarget(id, out var s);
                sb.Append($",{s.Temperature}");
            }
            yield return ($"{name}|{target ?? "-"}|{(contact ? 1 : 0)}{(reaction ? 1 : 0)}|{mana},{temp},{count}", sb.ToString());
        }
    }

    public static void Emit(string path)
    {
        var sb = new StringBuilder();
        foreach (var (k, v) in Rows()) sb.Append(k).Append('\t').Append(v).Append('\n');
        File.WriteAllText(path, sb.ToString());
    }

    /// <summary>Returns (rows compared, rows that differ, first differences).</summary>
    public static (int Total, int Bad, List<string> Samples) Verify(string path, SchedulerProfile profile = SchedulerProfile.LegacySameBoundary)
    {
        var expected = new Dictionary<string, string>();
        foreach (var line in File.ReadAllLines(path))
        {
            var tab = line.IndexOf('\t');
            expected[line[..tab]] = line[(tab + 1)..];
        }
        int total = 0, bad = 0;
        var samples = new List<string>();
        foreach (var (k, v) in Rows(profile))
        {
            total++;
            if (!expected.TryGetValue(k, out var e) || e != v)
            {
                bad++;
                if (samples.Count < 5) samples.Add($"{k}: want {(expected.TryGetValue(k, out var w) ? w : "<missing>")} got {v}");
            }
        }
        if (expected.Count != total) { bad++; samples.Add($"row count {expected.Count} in file vs {total} generated"); }
        return (total, bad, samples);
    }
}
