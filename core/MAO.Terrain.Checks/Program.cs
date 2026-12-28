using System.Globalization;
using System.Text;
using System.Text.Json;
using MAO.Terrain;

// Dependency-free executable acceptance suite; exits non-zero on failed checks.
// Usage: dotnet run -c Release -- [--scenario path] [--trace out.json]
var checks = 0;
var failures = 0;
void Check(bool ok, string label)
{
    checks++;
    Console.WriteLine($"{(ok ? "PASS" : "FAIL")} {label}");
    if (!ok) failures++;
}

string? scenarioPath = null, tracePath = null, baselineOut = null;
for (var i = 0; i < args.Length - 1; i++)
{
    if (args[i] == "--scenario") scenarioPath = args[i + 1];
    if (args[i] == "--trace") tracePath = args[i + 1];
    if (args[i] == "--write-baseline") baselineOut = args[i + 1];
}
scenarioPath ??= FindScenario();
if (args.Contains("--bench")) { ChangedSetChecks.Bench(); return 0; }

var baseline = new FieldLabBaseline();
Cell C(int x, int y, int z) => new Cell(x, y, z);

// ---- Model checks (port of terrain-sandbox/tests/test_terrain.gd model half; mesher/chunk checks have no meaning here) ----
{
    var t = new DeltaTerrain(baseline);
    Check(t.IsSolid(C(7, 3, 8)) && !t.IsSolid(C(7, 6, 8)), "initial bounded ridge");
    Check(t.Edit(C(-1, 2, 3), false).Status == EditStatus.OutsideSite, "out-of-bounds rejected");
    Check(t.Edit(C(1, 0, 1), false).Status == EditStatus.FoundationLocked, "foundation protected");
    Check(t.Edit(C(1, 6, 1), false).Status == EditStatus.NoChange && t.Revision == 0, "no-op does not bump revision");
    var r = t.Edit(C(7, 2, 8), false);
    Check(r.Status == EditStatus.Ok && !t.IsSolid(C(7, 2, 8)) && r.Changed.Count == 1, "subsurface excavation changes occupancy");
    Check(t.IsSolid(C(7, 3, 8)), "roof survives excavation");
    var copy = new DeltaTerrain(baseline);
    Check(copy.ImportJson(t.ExportJson()).Accepted && !copy.IsSolid(C(7, 2, 8)), "delta restores excavated cell");
    var bad = "{\"version\":1,\"baseline\":\"field-lab-v1\",\"edits\":[[0,0,0,false]]}";
    Check(!copy.ImportJson(bad).Accepted && copy.EditCount == 1 && !copy.IsSolid(C(7, 2, 8)), "malformed delta rejected without mutation");
    Check(copy.ImportJson("{\"version\":1,\"baseline\":\"other-site\",\"edits\":[]}").Status == ImportStatus.BaselineMismatch, "different baseline rejected");
    t.Edit(C(7, 2, 8), true);
    Check(t.EditCount == 0 && t.IsSolid(C(7, 2, 8)), "returning to baseline removes delta");
}
// ---- Validate: the same verdict as Edit, with no mutation (callers check their own preconditions between the two) ----
{
    var t = new DeltaTerrain(baseline);
    var probes = new[] { (C(-1, 2, 3), false), (C(1, 0, 1), false), (C(1, 6, 1), false), (C(7, 2, 8), false), (C(7, 2, 8), true), (C(1, 6, 1), true) };
    var agree = true;
    foreach (var (cell, solid) in probes)
    {
        var verdict = t.Validate(cell, solid);
        var edited = new DeltaTerrain(baseline).Edit(cell, solid).Status;
        if (verdict != edited) agree = false;
    }
    Check(agree && t.EditCount == 0 && t.Revision == 0, "Validate agrees with Edit for every status and never mutates");
}
// ---- Determinism and independence from any mesher ----
{
    var cells = new List<Cell>();
    for (var x = 4; x <= 11; x++) for (var z = 4; z <= 9; z++) cells.Add(C(x, 3, z));
    var a = new DeltaTerrain(baseline);
    foreach (var c in cells) a.Edit(c, false);
    var b = new DeltaTerrain(baseline);
    var rng = new Random(12345);
    foreach (var c in cells.OrderBy(_ => rng.Next())) b.Edit(c, false);
    Check(a.ExportJson() == b.ExportJson(), "export is independent of edit order (canonical ordering)");
    var viaBox = new DeltaTerrain(baseline);
    var bx = viaBox.EditBox(C(4, 3, 4), C(11, 3, 9), false);
    Check(bx.Status == EditStatus.Ok && viaBox.ExportJson() == a.ExportJson() && bx.Changed.Count == cells.Count, "box edit and per-cell edits give identical export");
    var typed = new DeltaTerrain(baseline);
    Check(typed.Import(a.Export()).Accepted && typed.ExportJson() == a.ExportJson(), "typed import equals JSON import");
    var json1 = a.ExportJson();
    var again = new DeltaTerrain(baseline);
    again.ImportJson(json1);
    Check(again.ExportJson() == json1, "export-import-export is byte-identical");
    Check(a.Export().Edits.Zip(a.Export().Edits.Skip(1), (p, q) => p.Cell.CompareTo(q.Cell) < 0).All(x => x), "exported edits strictly ascending");
}
// ---- Ray provider abstraction ----
{
    var t = new DeltaTerrain(baseline);
    var hit = t.Raycast(new Vec3(7.5, 2.5, 12), new Vec3(7.5, 2.5, 2));
    Check(hit.HasValue && Math.Abs(hit.Value.Position.Z - 11.0) < 1e-9 && hit.Value.Cell.Equals(C(7, 2, 10)) && hit.Value.Previous.Equals(C(7, 2, 11)), "grid ray: ridge face at z=11, cell and placement cell");
    Check(t.Raycast(new Vec3(7.5, 6.5, 12), new Vec3(7.5, 6.5, 2)) == null, "grid ray above the ridge misses");
    Check(t.Raycast(new Vec3(7.5, 3.5, 8.5), new Vec3(7.5, 3.5, 2)) == null, "ray starting inside solid ground and leaving it reports no hit");
    var fake = new FakeRays();
    var engine = new DeltaTerrain(baseline, fake);
    var eh = engine.Raycast(new Vec3(0, 0, 0), new Vec3(1, 1, 1));
    Check(fake.Calls == 1 && eh.HasValue && eh.Value.Cell.Equals(C(9, 9, 9)), "engine ray provider is used when supplied");
}
// ---- Ray hardening (issue 23): non-finite and huge input is a miss, a far start still finds the ground ----
{
    var t = new DeltaTerrain(baseline);
    var nan = double.NaN; var inf = double.PositiveInfinity;
    bool Misses(Vec3 a, Vec3 b) { try { return t.Raycast(a, b) == null; } catch (Exception) { return false; } }
    Check(Misses(new Vec3(nan, 2.5, 12), new Vec3(7.5, 2.5, 2)), "ray: NaN in the start is a miss, no exception");
    Check(Misses(new Vec3(7.5, 2.5, 12), new Vec3(7.5, nan, 2)), "ray: NaN in the end is a miss, no exception");
    Check(Misses(new Vec3(7.5, 2.5, inf), new Vec3(7.5, 2.5, 2)), "ray: +Infinity is a miss");
    Check(Misses(new Vec3(7.5, 2.5, 12), new Vec3(-inf, 2.5, 2)), "ray: -Infinity is a miss");
    Check(Misses(new Vec3(7.5, 2.5, 1e300), new Vec3(7.5, 2.5, 2)), "ray: 1e300 is a miss");
    Check(Misses(new Vec3(-1e300, 2.5, 5), new Vec3(1e300, 2.5, 5)), "ray: a segment spanning +/-1e300 is a miss (no overflow in the deltas)");
    Check(GridRay.Cast(c => true, new Vec3(nan, 0, 0), new Vec3(1, 1, 1)) == null && GridRay.Cast(c => true, new Vec3(0, 0, 1e300), new Vec3(1, 1, 1)) == null,
        "GridRay.Cast without a site box also refuses NaN and 1e300");
    var far = t.Raycast(new Vec3(7.5, 2.5, 1_000_000), new Vec3(7.5, 2.5, 2));
    Check(far.HasValue && Math.Abs(far.Value.Position.Z - 11.0) < 1e-6 && far.Value.Cell.Equals(C(7, 2, 10)) && far.Value.Previous.Equals(C(7, 2, 11)),
        "ray: a segment starting a million cells outside the site still hits the ridge face (clipped to the site)");
    Check(t.Raycast(new Vec3(7.5, 2.5, 1_000_000), new Vec3(7.5, 2.5, 500_000)) == null, "ray: a far segment that never reaches the site misses");
    Check(t.Raycast(new Vec3(-50, 20, -50), new Vec3(-10, 30, -10)) == null, "ray: a segment beside the site misses");
    var diag = t.Raycast(new Vec3(-4, 2.5, 8.5), new Vec3(12, 2.5, 8.5));
    Check(diag.HasValue && Math.Abs(diag.Value.Position.X - 3.0) < 1e-9 && diag.Value.Cell.Equals(C(3, 2, 8)), "ray: entering the site from outside along x flies over the low ground and hits the ridge face at x=3");
}
// ---- Import hardening (issue 24) ----
{
    var t = new DeltaTerrain(baseline);
    ImportResult? nullJson = null;
    try { nullJson = t.ImportJson(null!); } catch (Exception) { }
    Check(nullJson != null && nullJson.Status == ImportStatus.Malformed, "ImportJson(null) is Malformed, not an exception");
    ImportResult? nullDelta = null;
    try { nullDelta = t.Import(null!); } catch (Exception) { }
    Check(nullDelta != null && nullDelta.Status == ImportStatus.Malformed, "Import(null) is Malformed, not an exception");
    string Doc(string edits) => "{\"version\":1,\"baseline\":\"field-lab-v1\",\"edits\":" + edits + "}";
    Check(t.ImportJson(Doc("[[7,2,8,false]]")).Accepted, "a plain valid document is accepted (control)");
    Check(t.ImportJson(Doc("[[1e999,2,8,false]]")).Status == ImportStatus.Malformed, "1e999 is refused without an exception");
    Check(t.ImportJson(Doc("[[07,2,8,false]]")).Status == ImportStatus.Malformed, "a leading zero (07) is refused: strict number grammar");
    Check(t.ImportJson(Doc("[[-01,2,8,false]]")).Status == ImportStatus.Malformed, "-01 is refused");
    Check(t.ImportJson(Doc("[[0,0,0,false]]")).Status == ImportStatus.FoundationLocked && t.ImportJson(Doc("[[7,2,8,false]]")).Accepted,
        "a lone 0 is still a number");
    Check(t.ImportJson(Doc("[[7.0,2,8,false]]")).Accepted, "7.0 (a reader that cannot tell 7 from 7.0) is still accepted");
    Check(t.ImportJson("{\"version\":1e999,\"baseline\":\"field-lab-v1\",\"edits\":[]}").Status == ImportStatus.Malformed, "1e999 as the version is refused");
    var huge = Doc("[" + string.Join(",", Enumerable.Repeat("[7,2,8,false]", 200_000)) + "]");
    var before = t.ExportJson();
    var hugeResult = t.ImportJson(huge);
    Check(hugeResult.Status == ImportStatus.TooManyEdits && t.ExportJson() == before && hugeResult.Detail.Contains("text"),
        "a text far longer than any valid delta is refused by length before it is parsed, live edits unchanged");
    var spaced = Doc("[" + string.Join(", ", Enumerable.Repeat("[ 7, 2, 8, false ]", 1)) + "]");
    Check(t.ImportJson(spaced).Accepted, "ordinary whitespace is accepted");
    var odd = new SyntheticBaseline("site\n\"quoted\" back\\slash \u0001 tab\t end", 4, 4, 4, 1);
    var oddTerrain = new DeltaTerrain(odd);
    oddTerrain.Edit(C(1, 2, 1), true);
    var oddJson = oddTerrain.ExportJson();
    var oddBack = new DeltaTerrain(odd);
    Check(!oddJson.Any(ch => ch < ' ') && oddBack.ImportJson(oddJson).Accepted && oddBack.ExportJson() == oddJson,
        "a baseline id with newline, quote, backslash and control characters exports as valid JSON and round-trips");
    // MaxEdits is a product of three ints: on a baseline of 65536 x 1 x 65536 cells it wrapped to 0 and refused every edit.
    var wide = new DeltaTerrain(new SyntheticBaseline("wide", 65536, 1, 65536, 0));
    var wideResult = wide.ImportJson("{\"version\":1,\"baseline\":\"wide\",\"edits\":[[5,0,5,true]]}");
    Check(wideResult.Accepted && wide.EditCount == 1, "a site whose cell count passes int.MaxValue still has a positive edit cap (long arithmetic)");
    var wide2 = new DeltaTerrain(new SyntheticBaseline("wide2", 70000, 40000, 3000, 0));
    Check(wide2.ImportJson("{\"version\":1,\"baseline\":\"wide2\",\"edits\":[[5,0,5,true]]}").Accepted, "a site of 8.4e12 cells (beyond int and uint) accepts a valid edit");
}
// ---- Baseline contract and the changed set (issues 42 and 38) ----
BaselineChecks.Run(Check, BaselineChecks.Find(), baselineOut);
ChangedSetChecks.Run(Check);
// ---- Scenario file (language-neutral acceptance data) ----
var trace = new List<string>();
if (scenarioPath == null || !File.Exists(scenarioPath))
{
    Check(false, "scenario file found");
}
else
{
    using var doc = JsonDocument.Parse(File.ReadAllText(scenarioPath));
    var sizeOk = doc.RootElement.GetProperty("baseline").GetProperty("id").GetString() == baseline.Id;
    Check(sizeOk, "scenario names baseline " + baseline.Id);
    var t = new DeltaTerrain(baseline);
    var saved = new Dictionary<string, string>();
    var idx = 0;
    var scenarioFail = 0;
    foreach (var step in doc.RootElement.GetProperty("steps").EnumerateArray())
    {
        var op = step.GetProperty("op").GetString()!;
        string observed;
        string? expected = null;
        switch (op)
        {
            case "solid":
                observed = Bool(t.IsSolid(Cell3(step.GetProperty("cell"))));
                expected = Bool(step.GetProperty("expect").GetBoolean()); break;
            case "edit":
                observed = Snake(t.Edit(Cell3(step.GetProperty("cell")), step.GetProperty("solid").GetBoolean()).Status);
                expected = step.GetProperty("expect").GetString(); break;
            case "edit_box":
                observed = Snake(t.EditBox(Cell3(step.GetProperty("min")), Cell3(step.GetProperty("max")), step.GetProperty("solid").GetBoolean()).Status);
                expected = step.GetProperty("expect").GetString(); break;
            case "ray":
            {
                var f = Vec(step.GetProperty("from")); var to = Vec(step.GetProperty("to"));
                var h = t.Raycast(f, to);
                observed = RayText(h);
                var e = step.GetProperty("expect");
                expected = e.GetProperty("hit").GetBoolean() ? RayText(new RayHit(new Vec3(0, 0, e.GetProperty("z").GetDouble()), default, default)) : "miss";
                break;
            }
            case "edit_count":
                observed = t.EditCount.ToString(CultureInfo.InvariantCulture);
                expected = step.GetProperty("expect").GetInt32().ToString(CultureInfo.InvariantCulture); break;
            case "export":
                observed = t.ExportJson(); saved[step.GetProperty("save_as").GetString()!] = observed;
                expected = observed; // checked below through edit count
                if (t.EditCount != step.GetProperty("expect_edits").GetInt32()) expected = "<edit count mismatch>";
                break;
            case "export_equals":
                observed = Bool(t.ExportJson() == saved[step.GetProperty("name").GetString()!]);
                expected = "true"; break;
            case "new_session":
                t = new DeltaTerrain(baseline); observed = "ok"; expected = "ok"; break;
            case "import_saved":
                observed = ImportText(t.ImportJson(saved[step.GetProperty("name").GetString()!]));
                expected = ImportExpect(step.GetProperty("expect")); break;
            case "import":
            {
                var text = step.TryGetProperty("raw", out var raw) ? raw.GetString()! : step.GetProperty("delta").GetRawText();
                observed = ImportText(t.ImportJson(text));
                expected = ImportExpect(step.GetProperty("expect")); break;
            }
            case "import_generated":
            {
                var sb = new StringBuilder("{\"version\":1,\"baseline\":\"field-lab-v1\",\"edits\":[");
                for (var n = 0; n < 16 * 7 * 16 + 1; n++) sb.Append(n == 0 ? "" : ",").Append("[1,1,1,true]");
                observed = ImportText(t.ImportJson(sb.Append("]}").ToString()));
                expected = ImportExpect(step.GetProperty("expect")); break;
            }
            default: throw new InvalidOperationException("unknown op " + op);
        }
        trace.Add(observed);
        if (observed != expected)
        {
            scenarioFail++;
            Console.WriteLine($"  step {idx} {op}: expected {expected} observed {observed}");
        }
        idx++;
    }
    Check(scenarioFail == 0, $"scenario {idx} steps match their expectations");
}

if (tracePath != null)
{
    var sb = new StringBuilder("{\"backend\":\"csharp\",\"steps\":[");
    for (var i = 0; i < trace.Count; i++) sb.Append(i == 0 ? "" : ",").Append(JsonSerializer.Serialize(trace[i]));
    File.WriteAllText(tracePath, sb.Append("]}\n").ToString());
}
// ---- Hostile-input corpus (issue 28) and seeded fuzz (issue 27) ----
{
    var (hostileTotal, hostileFailed) = HostileChecks.Run(Check);
    Console.WriteLine($"HOSTILE-TERRAIN {hostileTotal - hostileFailed}/{hostileTotal} checks passed");
    var (fuzzTotal, fuzzFailed) = FuzzChecks.Run(Check);
    Console.WriteLine($"FUZZ-TERRAIN {fuzzTotal - fuzzFailed}/{fuzzTotal} checks passed");
}
Console.WriteLine($"RESULT {checks - failures}/{checks} checks passed");
return failures == 0 ? 0 : 1;

static string Bool(bool b) => b ? "true" : "false";
static Cell Cell3(JsonElement e) => new Cell(e[0].GetInt32(), e[1].GetInt32(), e[2].GetInt32());
static Vec3 Vec(JsonElement e) => new Vec3(e[0].GetDouble(), e[1].GetDouble(), e[2].GetDouble());
static string RayText(RayHit? h) => h.HasValue ? "hit z=" + h.Value.Position.Z.ToString("0.000", CultureInfo.InvariantCulture) : "miss";
static string ImportText(ImportResult r) => r.Accepted ? "accepted:ok" : "refused:" + Snake(r.Status);
static string ImportExpect(JsonElement e) => e.GetProperty("accepted").GetBoolean() ? "accepted:ok" : "refused:" + e.GetProperty("reason").GetString();
static string Snake(Enum e)
{
    var s = e.ToString();
    var sb = new StringBuilder();
    for (var i = 0; i < s.Length; i++)
    {
        if (i > 0 && char.IsUpper(s[i])) sb.Append('_');
        sb.Append(char.ToLowerInvariant(s[i]));
    }
    return sb.ToString();
}
static string? FindScenario()
{
    for (var d = new DirectoryInfo(AppContext.BaseDirectory); d != null; d = d.Parent)
    {
        var p = Path.Combine(d.FullName, "contracts", "terrain", "terrain-contract.json");
        if (File.Exists(p)) return p;
    }
    return null;
}

sealed class FakeRays : ITerrainRayProvider
{
    public int Calls;
    public RayHit? Raycast(Vec3 from, Vec3 to) { Calls++; return new RayHit(from, new Cell(9, 9, 9), new Cell(9, 9, 8)); }
}

sealed class SyntheticBaseline : ITerrainBaseline
{
    public string Id { get; }
    public int SizeX { get; }
    public int SizeY { get; }
    public int SizeZ { get; }
    public int LockedLayers { get; }
    public SyntheticBaseline(string id, int x, int y, int z, int locked) { Id = id; SizeX = x; SizeY = y; SizeZ = z; LockedLayers = locked; }
    public bool IsSolid(Cell cell) => false;
}
