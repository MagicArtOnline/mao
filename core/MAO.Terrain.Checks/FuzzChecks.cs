using System.Text;
using MAO.Terrain;

/// <summary>
/// Deterministic seeded fuzz for DeltaTerrain.ImportJson (issue 27): fixed seed, bounded iterations. Valid exports are mutated at
/// the text level (byte flips, cuts, token splices) and random text is thrown at the importer. Properties: no exception escapes,
/// the verdict is stable (a second importer says the same), a refused import leaves Export unchanged, and an accepted import
/// round-trips export -> import -> export byte for byte.
/// </summary>
static class FuzzChecks
{
    public const int Seed = 20261230;
    public const int Iterations = 20000;

    static readonly string[] Tokens =
    {
        "[", "]", "{", "}", ",", ":", "\"", "true", "false", "null", "0", "-1", "07", "1e999", "NaN", "9223372036854775807", "99999999999999999999",
        "1.5", "\\ud800", "\\u0000", "\"edits\"", "\"version\"", "\"baseline\"", "[7,2,8,false]", "[0,0,0,false]", "\t", " ", "\ufeff"
    };

    static string MutateText(string s, Random r)
    {
        var sb = new StringBuilder(s);
        for (var k = 1 + r.Next(4); k > 0; k--)
        {
            var at = sb.Length == 0 ? 0 : r.Next(sb.Length);
            switch (r.Next(8))
            {
                case 0: if (sb.Length > 0) sb[at] = (char)r.Next(32, 127); break;                 // flip a character
                case 1: sb.Insert(at, Tokens[r.Next(Tokens.Length)]); break;                      // splice a token in
                case 2: if (sb.Length > 0) sb.Remove(at, Math.Min(sb.Length - at, 1 + r.Next(8))); break; // delete a run
                case 3: sb.Length = at; break;                                                    // truncate
                case 4: sb.Insert(at, sb.ToString(at, Math.Min(sb.Length - at, 1 + r.Next(30)))); break; // repeat a run
                case 5: if (sb.Length > 0) sb[at] = (char)r.Next(0, 0x100); break;                // any low char, controls included
                default:                                                                          // change a digit to another digit (often still valid)
                    for (var j = 0; j < sb.Length; j++)
                    {
                        var p = (at + j) % sb.Length;
                        if (sb[p] >= '0' && sb[p] <= '9') { sb[p] = (char)('0' + r.Next(10)); break; }
                    }
                    break;
            }
        }
        return sb.ToString();
    }

    static string RandomText(Random r)
    {
        var sb = new StringBuilder();
        for (var n = r.Next(0, 40); n > 0; n--) sb.Append(Tokens[r.Next(Tokens.Length)]);
        return sb.ToString();
    }

    static DeltaTerrain Live(Random r)
    {
        var t = new DeltaTerrain(new FieldLabBaseline());
        for (var i = 0; i < 6; i++) t.Edit(new Cell(r.Next(16), 1 + r.Next(7), r.Next(16)), r.Next(2) == 0);
        return t;
    }

    public static (int Total, int Failed) Run(Action<bool, string> check)
    {
        var total = 0;
        var failed = 0;
        void C(bool ok, string label) { total++; if (!ok) failed++; check(ok, label); }
        var r = new Random(Seed);
        var bases = new List<string>();
        for (var i = 0; i < 12; i++) bases.Add(Live(r).ExportJson());
        bases.Add(new DeltaTerrain(new FieldLabBaseline()).ExportJson());
        int thrown = 0, unstable = 0, changed = 0, notRoundTrip = 0, accepted = 0, refused = 0;
        var statuses = new HashSet<ImportStatus>();
        string? firstBad = null;
        for (var it = 0; it < Iterations; it++)
        {
            var text = it % 10 == 9 ? RandomText(r) : MutateText(bases[it % bases.Count], r);
            try
            {
                var live = Live(new Random(it));
                var before = live.ExportJson();
                var verdict = live.ImportJson(text);
                var other = new DeltaTerrain(new FieldLabBaseline()).ImportJson(text);
                if (verdict.Status != other.Status) { unstable++; firstBad ??= $"#{it} unstable {Show(text)}"; }
                statuses.Add(verdict.Status);
                if (!verdict.Accepted)
                {
                    refused++;
                    if (live.ExportJson() != before) { changed++; firstBad ??= $"#{it} refusal changed the terrain {Show(text)}"; }
                    continue;
                }
                accepted++;
                var saved = live.ExportJson();
                var again = new DeltaTerrain(new FieldLabBaseline());
                if (!again.ImportJson(saved).Accepted || again.ExportJson() != saved) { notRoundTrip++; firstBad ??= $"#{it} round trip {Show(text)}"; }
            }
            catch (Exception ex) { thrown++; firstBad ??= $"#{it} {ex.GetType().Name}: {ex.Message} {Show(text)}"; }
        }
        C(thrown == 0, $"terrain fuzz: {Iterations} mutated and random texts (seed {Seed}), no exception escapes");
        C(unstable == 0, "terrain fuzz: the import verdict is stable");
        C(changed == 0, $"terrain fuzz: a refused import leaves Export unchanged ({refused} refusals)");
        C(notRoundTrip == 0, $"terrain fuzz: every accepted import ({accepted}) round-trips export -> import -> export byte-identically");
        C(accepted >= 300 && refused >= 5000 && statuses.Count >= 5, $"terrain fuzz is not vacuous: {accepted} accepted, {refused} refused over {statuses.Count} distinct statuses");
        if (firstBad != null) Console.WriteLine("  first failing text " + firstBad);
        return (total, failed);
    }

    static string Show(string s) => s.Length > 300 ? s.Substring(0, 300) + "..." : s;
}
