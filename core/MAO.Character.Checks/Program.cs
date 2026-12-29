using System.Globalization;
using System.Numerics;
using System.Text;
using MAO.Character;

CultureInfo.CurrentCulture = CultureInfo.InvariantCulture;
string file = args.FirstOrDefault(a => a.EndsWith(".bin")) ?? Find();
bool report = args.Contains("--report");
var body = new BodyData(File.ReadAllBytes(file), File.ReadAllBytes(Path.Combine(Path.GetDirectoryName(file)!, "face.bin")));
if (Array.IndexOf(args, "--forms") is >= 0 and var formsAt) { FormExport.Write(args[formsAt + 1], body); return 0; }
var tailor = new Wardrobe(body, new ClothesData(File.ReadAllBytes(Path.Combine(Path.GetDirectoryName(file)!, "clothes.bin"))));
var hair = new HairData(File.ReadAllBytes(Path.Combine(Path.GetDirectoryName(file)!, "hair.bin")));
var hairdresser = new Hairdresser(body, hair);
int passed = 0;
var failures = new List<string>();

void Check(string name, bool good, string detail = "")
{
    if (good) passed++;
    else failures.Add($"{name}: {detail}");
}

void Refused(string name, string says, Action act)
{
    try { act(); failures.Add($"{name}: was accepted"); }
    catch (RecordException e) { Check(name, e.Message.Contains(says, StringComparison.OrdinalIgnoreCase), $"message was '{e.Message}'"); }
}

static string Find()
{
    for (DirectoryInfo? d = new(AppContext.BaseDirectory); d is not null; d = d.Parent)
        if (File.Exists(Path.Combine(d.FullName, "game", "body", "data", "body.bin"))) return Path.Combine(d.FullName, "game", "body", "data", "body.bin");
    throw new FileNotFoundException("game/body/data/body.bin");
}

// --- the record ------------------------------------------------------------------------------------------------------

var people = Enumerable.Range(0, People.All.Count).Select(i => (Name: People.All[i].Name, Record: People.Person(i))).ToList();
var random = Enumerable.Range(1, 200).Select(seed => (Name: $"random {seed}", Record: Randomiser.Next(new CharacterRecord(), seed))).ToList();
int longest = 0;
foreach ((string name, CharacterRecord record) in people.Concat(random))
{
    string code = RecordFormat.ToCode(record), json = RecordFormat.ToJson(record);
    longest = Math.Max(longest, code.Length);
    Check($"{name} code round trip", RecordFormat.ToCode(RecordFormat.FromCode(code)) == code && RecordFormat.ToJson(RecordFormat.FromCode(code)) == json);
    Check($"{name} json round trip", RecordFormat.ToJson(RecordFormat.FromJson(json)) == json);
}
Check("same seed, same person", RecordFormat.ToCode(Randomiser.Next(new(), 5)) == RecordFormat.ToCode(random[4].Record));
Check("200 different people", random.Select(r => RecordFormat.ToCode(r.Record)).Distinct().Count() == 200);
CharacterRecord before = people[1].Record, onlyHair = Randomiser.Next(before, 9, "Hair");
Check("one group changes only itself", Schema.Fields.All(f => f.Group == "Hair" || before[f.Key] == onlyHair[f.Key]) && RecordFormat.ToCode(before) != RecordFormat.ToCode(onlyHair));

var full = new CharacterRecord();
for (int i = 0; i < CharacterRecord.MaxMarks; i++) full.AddMark(new(MarkKind.Tattoo, i, i, 200, 0, 200, i, i % 4, 200));
full.SetDrawing(Enumerable.Range(0, 8).Select(i => new PenLine(1 + i, [.. Enumerable.Range(0, 20).Select(k => (k * 13, 255 - i * 30))])));
string fullCode = RecordFormat.ToCode(full);
Check("fullest record round trip", RecordFormat.ToCode(RecordFormat.FromCode(fullCode)) == fullCode);
Check("fullest code is small", fullCode.Length < 1200, $"{fullCode.Length} characters");

string good = RecordFormat.ToCode(people[0].Record), goodJson = RecordFormat.ToJson(people[0].Record);
Refused("unknown code version", "MAOC9", () => RecordFormat.FromCode("MAOC9." + good[6..]));
Refused("unknown json version", "mao.lab.character/9", () => RecordFormat.FromJson(goodJson.Replace(RecordFormat.Name, "mao.lab.character/9")));
Refused("not a code", "", () => RecordFormat.FromCode("hello"));
Refused("empty", "", () => RecordFormat.FromCode(""));
Refused("changed character", "", () => RecordFormat.FromCode(good[..20] + (good[20] == 'A' ? 'B' : 'A') + good[21..]));
Refused("cut off", "", () => RecordFormat.FromCode(good[..^7]));
Refused("too long", "", () => RecordFormat.FromCode(good + new string('A', RecordFormat.MaxText)));
Refused("broken json", "", () => RecordFormat.FromJson("{"));
Refused("unknown json entry", "wings", () => RecordFormat.FromJson(goodJson.Insert(goodJson.IndexOf("\"body_type\"", StringComparison.Ordinal), "\"wings\": 1, ")));
Refused("value outside", "height", () => new CharacterRecord()["height"] = 201);
Refused("ninth mark", "8", () => full.Copy().AddMark(full.Marks[0]));
Refused("pen outside", "", () => new CharacterRecord().SetDrawing([new PenLine(4, [(0, 300)])]));

// --- the rows of the schema and the older codes ----------------------------------------------------------------------

Check("numbers and names are unique", Schema.Fields.Select(f => f.Id).Distinct().Count() == Schema.Fields.Count && Schema.Fields.Select(f => f.Key).Distinct().Count() == Schema.Fields.Count);
Check("every entry has a page", Schema.Fields.All(f => Schema.Parts.Any(p => p.Name == f.Group)) && Schema.Parts.All(p => p.Name == "Marks" || Schema.Fields.Any(f => f.Group == p.Name)));
Check("every pull is an entry", Pulls.Body.Concat(Pulls.Face).All(p => Schema.Has(p.Key)) && Pulls.Clashes.All(c => Schema.Has(c.One) && Schema.Has(c.Other)));
Check("every handle pulls an entry", Schema.Handles.SelectMany(h => new[] { h.Out, h.Up, h.Forward }).Where(k => k != "").All(k => Schema.Has(k.TrimStart('-'))));
Check("no shape of children or of private parts is in the data", !body.Shapes.Any(n => new[] { "child", "baby", "genital", "pelvis", "bulge" }.Any(n.Contains)));
string plain = RecordFormat.ToCode(new CharacterRecord()), oneChange = RecordFormat.ToCode(With("eye_height:140"));
Check("the average person has a very short code", plain.Length <= 14, plain);
Check("one change costs a few letters", oneChange.Length <= plain.Length + 6, oneChange);
Refused("an entry from the future", "newer", () => RecordFormat.FromCode(Coded([0xF1, 89, 100, 0, 0, 0])));
foreach (string v1 in Old.Codes)
{
    CharacterRecord opened = RecordFormat.FromCode(v1);
    Check("an old code opens and is written anew", RecordFormat.ToCode(RecordFormat.FromCode(RecordFormat.ToCode(opened))) == RecordFormat.ToCode(opened) && RecordFormat.ToCode(opened).StartsWith(RecordFormat.CodeStart));
    Refused("a damaged old code", "", () => RecordFormat.FromCode(v1[..30] + (v1[30] == 'A' ? 'B' : 'A') + v1[31..]));
}
// starting faces, resting looks, stances and cuts of clothes came later: an old record has none, everything else must be the same
CharacterRecord AsBefore(int preset)
{
    CharacterRecord record = People.Person(preset);
    foreach (Field f in Schema.Fields.Where(f => f.Id is >= 700 and <= 711 or >= 800 and <= 805)) record[f.Key] = f.Default;
    // the student got a cloak and longer trousers since
    if (preset == 8) (record["coat_length"], record["legs_length"]) = (140, new CharacterRecord()["legs_length"]);
    return record;
}
foreach ((int preset, int at) in new[] { (2, 0), (8, 1), (11, 2) })
    Check($"old code of {People.All[preset].Name} is that person", RecordFormat.ToCode(RecordFormat.FromCode(Old.Codes[at])) == RecordFormat.ToCode(AsBefore(preset)));
Check("old json opens", RecordFormat.ToCode(RecordFormat.FromJson(Old.Json)) == RecordFormat.ToCode(AsBefore(4)));
Refused("old json with a gap", "missing", () => RecordFormat.FromJson(Old.Json.Replace("\"tone\":140,", "")));
foreach ((int metres, int stored) in new[] { (155, 0), (172, 100), (195, 200) }) Check($"old height {metres}", Math.Abs(Schema.Metres(RecordV1.Today("height", stored)) * 100 - metres) < 0.2f);
CharacterRecord sides = With("eye_size:120");
sides.SetSide(Schema.Fields[Schema.Index("eye_size")], true, 60);
Check("one side alone", sides["eye_size"] == 120 && sides.RightOf(Schema.Fields[Schema.Index("eye_size")]) == 60);
sides.SetSide(Schema.Fields[Schema.Index("eye_size")], false, 90);
Check("the other side stays", sides["eye_size"] == 90 && sides.RightOf(Schema.Fields[Schema.Index("eye_size")]) == 60);
CharacterRecord kept = Randomiser.Next(before, 9, null, new HashSet<string> { "Nose", "Coat" });
Check("locked pages stay", Schema.Fields.All(f => f.Group is not ("Nose" or "Coat") || before[f.Key] == kept[f.Key]) && before["eye_size"] != kept["eye_size"]);

var noise = new Random(3);
int odd = 0;
for (int i = 0; i < 3000; i++)
{
    var text = new StringBuilder(good);
    for (int k = 0; k <= i % 4; k++) text[noise.Next(text.Length)] = (char)noise.Next(32, 127);
    try { RecordFormat.FromCode(text.ToString()); }
    catch (RecordException) { }
    catch (Exception) { odd++; }
}
Check("damaged codes never crash", odd == 0, $"{odd} other errors");

var history = new History(people[0].Record);
CharacterRecord work = people[0].Record.Copy();
for (int v = 0; v <= 200; v += 10) { work["height"] = v; history.Push(work, "height"); }
work["tone"] = 7;
history.Push(work, "tone");
Check("a pull is one step", history.Undo()["tone"] == people[0].Record["tone"] && history.Undo()["height"] == people[0].Record["height"] && !history.CanUndo);
Check("redo", history.Redo()["height"] == 200 && history.Redo()["tone"] == 7 && !history.CanRedo);

// --- bodies ----------------------------------------------------------------------------------------------------------

static string Coded(byte[] values)
{
    // the same frame as RecordFormat writes, around chosen bytes
    ushort crc = 0xFFFF;
    foreach (byte b in values)
    {
        crc ^= (ushort)(b << 8);
        for (int i = 0; i < 8; i++) crc = (ushort)((crc & 0x8000) != 0 ? crc << 1 ^ 0x1021 : crc << 1);
    }
    return RecordFormat.CodeStart + Convert.ToBase64String([.. values, (byte)(crc >> 8), (byte)crc]).TrimEnd('=').Replace('+', '-').Replace('/', '_');
}

CharacterRecord With(string changes)
{
    var r = new CharacterRecord();
    foreach (string pair in changes.Split(' ', StringSplitOptions.RemoveEmptyEntries)) r[pair.Split(':')[0]] = int.Parse(pair.Split(':')[1]);
    return r;
}
static string Each(int muscle, int weight) => $"torso_muscle:{muscle} arm_muscle:{muscle} leg_muscle:{muscle} torso_weight:{weight} arm_weight:{weight} leg_weight:{weight} ";
var extremes = new List<(string Name, string Changes)>();
foreach (int type in new[] { 0, 200 })
    foreach (int age in new[] { 0, 200 })
        foreach ((string build, int m, int w) in new[] { ("thin", 0, 0), ("strong", 200, 60), ("heavy", 0, 200), ("strong and heavy", 200, 200) })
            extremes.Add(($"{(type == 0 ? "feminine" : "masculine")} {(age == 0 ? "young" : "old")} {build}", $"body_type:{type} age:{age} height:{(m + w) / 2} {Each(m, w)}"));
extremes.Add(("widest", $"body_type:0 {Each(100, 200)}hips:200 bust:200 belly:200 waist:200 shoulders:200 neck:200 hands:200 height:0"));
extremes.Add(("narrowest", $"body_type:200 {Each(20, 0)}hips:0 bust:0 belly:0 waist:0 shoulders:0 neck:0 hands:0 height:200 legs:200"));

// every slider of the face at both ends, all together and one by one with its neighbours
string[] faceKeys = [.. Schema.Fields.Where(f => f.Kind != FieldKind.Choice && Schema.Parts.Any(p => p.Name == f.Group && p.Section == "Face")).Select(f => f.Key)];
var faces = new List<(string Name, string Changes)>();
foreach ((string name, int first, int second) in new[] { ("all low face", 0, 0), ("all high face", 200, 200), ("mixed face", 0, 200), ("other mixed face", 200, 0) })
    faces.Add((name, string.Join(' ', faceKeys.Select((k, i) => $"{k}:{(i % 2 == 0 ? first : second)}"))));

foreach ((string name, CharacterRecord record) in people.Concat(random).Concat(extremes.Select(e => (e.Name, With(e.Changes)))))
{
    ShapedBody shaped = Shaper.Build(body, record);
    float chin = body.SkinPoints.Where(i => Math.Abs(body.Reference[i].X) < 0.01f && body.Reference[i].Z > 0.11f && body.Reference[i].Y is > 0.60f and < 0.66f).Min(i => shaped.Points[i].Y);
    float heads = shaped.Height / (shaped.Height - chin);
    Check($"{name} body", shaped.Points.All(p => float.IsFinite(p.X + p.Y + p.Z)) && shaped.Height is >= Schema.ShortestMetres - 0.01f and <= Schema.TallestMetres + 0.01f, $"{shaped.Height:0.00} m");
    Check($"{name} is an adult", heads is > 6.2f and < 9.2f, $"{heads:0.0} heads tall");
}
for (int t = 0; t < body.SkinTriangles.Length; t += 3)
{
    Vector3 p = (body.Reference[body.SkinTriangles[t]] + body.Reference[body.SkinTriangles[t + 1]] + body.Reference[body.SkinTriangles[t + 2]]) / 3;
    bool arm = body.Region[3 * body.SkinTriangles[t]] > 100;
    if (!arm && (p.Y is > -0.04f and < 0.06f || (p.Y is > 0.34f and < 0.38f && p.Z > 0.05f))) { Check("no skin is modelled under the underwear", false, $"{p}"); break; }
}

var plan = new BodyPlan(body);
var edges = new Dictionary<(int, int), int>();
for (int t = 0; t < body.SkinTriangles.Length; t++)
{
    int a = body.SkinTriangles[t], b = body.SkinTriangles[t % 3 == 2 ? t - 2 : t + 1];
    if (plan.Arm(body.Reference[a]) > 0.15f) edges[(Math.Min(a, b), Math.Max(a, b))] = edges.GetValueOrDefault((Math.Min(a, b), Math.Max(a, b))) + 1;
}
int open = edges.Count(e => e.Value == 1 && plan.Arm(body.Reference[e.Key.Item1]) > 0.2f && plan.Arm(body.Reference[e.Key.Item2]) > 0.2f);
Check("arms and hands have no holes", open == 0, $"{open} open edges");

Check("no hair field below the head", body.SkinPoints.All(i => body.Reference[i].Y > 0.55f || (FaceMap.Scalp(body.Reference[i]) < -0.05f && FaceMap.Beard(body.Reference[i]) <= 0)));

// every shape control must do something that can be seen, on its own part of the body, and on its own side
Vector3[] Raw(CharacterRecord r) => FaceShaper.Build(body, r, body.Shape(Shaper.Weights(r, []))).Points;
var controls = Schema.Fields.Where(f => f.Kind == FieldKind.Slider && (Schema.PartOf(f.Group).Section is "Body" or "Face") && f.Key != "height").ToList();
foreach (Field f in controls)
{
    var (low, high) = (new CharacterRecord { [f.Key] = 0 }, new CharacterRecord { [f.Key] = f.Max });
    if (f.Key.StartsWith("face_") && f.Key.Length == 6) foreach (string other in new[] { "face_a", "face_b", "face_c" }) if (other != f.Key) high[other] = 60;
    if (f.Key is "face_mix" or "face_strength") foreach (CharacterRecord r in new[] { low, high }) (r["face_one"], r["face_two"]) = (4, 9);
    Vector3[] a = Raw(low), b = Raw(high);
    float biggest = 0, elsewhere = 0, otherSide = 0;
    foreach (int i in body.SkinPoints)
    {
        float moved = Vector3.Distance(a[i], b[i]);
        biggest = Math.Max(biggest, moved);
        if (body.Reference[i].Y < 0.50f) elsewhere = Math.Max(elsewhere, moved);
        if (body.Reference[i].X > 0.012f) otherSide = Math.Max(otherSide, moved);
    }
    if (report) Console.WriteLine($"  {f.Id} {f.Key}: moves {biggest * 1000:0.0} mm");
    Check($"{f.Key} can be seen", biggest > (f.Group is "Eyes" or "Mouth" or "Nose" ? 0.0015f : 0.004f), $"moves {biggest * 1000:0.0} mm");
    if (Schema.PartOf(f.Group).Section == "Face") Check($"{f.Key} leaves the body alone", elsewhere < 0.002f, $"moves the body {elsewhere * 1000:0.0} mm");
    if (f.IsRight) Check($"{f.Key} leaves the left side alone", otherSide < 0.0012f, $"moves it {otherSide * 1000:0.0} mm");
}
foreach (int cm in new[] { 145, 160, 172, 190, 210 })
    foreach (int type in new[] { 0, 200 })
    {
        ShapedBody b = Shaper.Build(body, With($"body_type:{type} height:{Schema.HeightOf(cm / 100f)}"));
        Check($"{cm} cm is {cm} cm", Math.Abs(b.Height * 100 - cm) < 0.7f, $"{b.Height * 100:0.0} cm");
    }

// the ends of the body sliders must be plain to see, and muscle and weight must not undo each other
(float Belly, float Thigh, float Arm) Girth(int type, int muscle, int weight)
{
    ShapedBody b = Shaper.Build(body, With($"body_type:{type} {Each(muscle, weight)}"));
    // the mean distance of a band of skin from its own middle
    float Around(Func<Vector3, bool> band)
    {
        Vector3[] at = [.. body.SkinPoints.Where(i => band(body.Reference[i])).Select(i => b.Points[i])];
        Vector3 middle = at.Aggregate(Vector3.Zero, (a, p) => a + p) / at.Length;
        return at.Average(p => Vector3.Distance(p, middle));
    }
    return (Around(p => p.Y is > 0.17f and < 0.24f && plan.Arm(p) < 0), Around(p => p.Y is > -0.22f and < -0.17f && p.X > 0), Around(p => p.X > 0 && plan.Arm(p) is > 0.10f and < 0.15f));
}
foreach (int type in new[] { 0, 200 })
{
    var thin = Girth(type, 60, 0);
    var middle = Girth(type, 100, 90);
    var heavy = Girth(type, 60, 200);
    var strong = Girth(type, 200, 90);
    string all = $"belly {thin.Belly:0.000} {middle.Belly:0.000} {heavy.Belly:0.000}, thigh {thin.Thigh:0.000} {middle.Thigh:0.000} {heavy.Thigh:0.000} strong {strong.Thigh:0.000}, arm {thin.Arm:0.000} {middle.Arm:0.000} {heavy.Arm:0.000} strong {strong.Arm:0.000}";
    Console.WriteLine($"body type {type}: {all}");
    Check($"body type {type} heavy is heavy", heavy.Belly > 1.25f * middle.Belly && heavy.Thigh > 1.12f * middle.Thigh, all);
    Check($"body type {type} thin is thin", thin.Belly < 0.95f * middle.Belly && thin.Arm < 0.90f * middle.Arm, all);
    Check($"body type {type} strong is strong", strong.Arm > 1.15f * middle.Arm && strong.Belly < 1.08f * middle.Belly, all);
    float weightSoft = Girth(type, 0, 200).Belly - Girth(type, 0, 60).Belly, weightStrong = Girth(type, 200, 200).Belly - Girth(type, 200, 60).Belly;
    float muscleThin = Girth(type, 200, 0).Arm - Girth(type, 60, 0).Arm, muscleHeavy = Girth(type, 200, 200).Arm - Girth(type, 60, 200).Arm;
    Check($"body type {type} weight does the same on any muscle", weightStrong / weightSoft is > 0.75f and < 1.33f, $"{weightSoft:0.000} soft, {weightStrong:0.000} strong");
    Check($"body type {type} muscle does the same at any weight", muscleHeavy / muscleThin is > 0.75f and < 1.33f, $"{muscleThin:0.000} thin, {muscleHeavy:0.000} heavy");
}

// --- clothes ---------------------------------------------------------------------------------------------------------

var outfits = new (string Name, string Changes)[]
{
    ("close", "top:1 top_fit:0 legs_on:1 legs_fit:0 boots:1 boots_height:0 top_length:0 top_sleeve:200 legs_length:200"),
    ("loose", "top:2 top_fit:200 legs_on:1 legs_fit:200 boots:1 boots_height:200 top_length:100 top_sleeve:200"),
    ("robe", "top:2 top_fit:100 top_length:200 legs_on:0 boots:1 boots_height:40"),
    ("robe over tall boots", "top:2 top_fit:60 top_length:200 legs_on:1 boots:1 boots_height:200"),
    ("coat", "coat:1 coat_fit:60 coat_length:110 coat_sleeve:200 top:1 top_sleeve:200 top_length:30 legs_on:1"),
    ("bare arms", "top:1 top_sleeve:0 top_collar:0 legs_on:1 legs_length:0 boots:0"),
    ("jumper and skirt", "top:1 top_cut:1 top_sleeve:200 legs_on:1 legs_cut:1 legs_length:170 boots:1 boots_cut:1"),
    ("cloak", "coat:1 coat_cut:1 coat_length:140 top:2 pouch:1 top_length:30 top_sleeve:200 legs_on:1 boots:1 boots_height:90"),
};
float steepest = 0, deepest = 0;
/// Standing: no hand inside a skirt or coat, and no step in its outline from the waist to the hem.
void Hang(string name, CharacterMeshes made, Pose pose)
{
    Vector3[] places = pose.Places();
    Vector3[] at = [.. made.Cloth.Points.Select(p => pose.Move(p, places))];
    bool Wanted(int i) => (int)(made.Cloth.Points[i].Paint.X * 8) is (int)Slot.Shirt or (int)Slot.Coat && made.Cloth.Points[i].Place is var h && plan.Arm(new(h.X, h.Y, h.Z)) < 0 && h.Y < 0.3f;
    // where the cloth crosses level planes 1 cm apart
    var level = new Dictionary<int, List<Vector3>>();
    float top = float.MinValue, low = float.MaxValue;
    for (int t = 0; t < made.Cloth.Triangles.Count; t++)
    {
        int a = made.Cloth.Triangles[t], b = made.Cloth.Triangles[t % 3 == 2 ? t - 2 : t + 1];
        if (!Wanted(a) || !Wanted(b)) continue;
        if (made.Cloth.Points[a].Place.Y < 0.14f) (top, low) = (Math.Max(top, at[a].Y), Math.Min(low, at[a].Y));
        for (int y = (int)MathF.Ceiling(Math.Min(at[a].Y, at[b].Y) * 100); y <= Math.Max(at[a].Y, at[b].Y) * 100 && at[a].Y != at[b].Y; y++)
        {
            if (!level.TryGetValue(y, out List<Vector3>? row)) level[y] = row = [];
            row.Add(Vector3.Lerp(at[a], at[b], (y / 100f - at[a].Y) / (at[b].Y - at[a].Y)));
        }
    }
    if (level.Count == 0) return;
    float inside = 0;
    foreach (MeshPoint p in made.Skin.Points)
    {
        if (plan.Arm(new(p.Place.X, p.Place.Y, p.Place.Z)) < plan.ArmLength) continue;
        Vector3 hand = pose.Move(p, places);
        if (!level.TryGetValue((int)MathF.Round(hand.Y * 100), out List<Vector3>? row)) continue;
        foreach (Vector3 q in row)
            if (q.X * hand.X > 0 && Math.Abs(q.Z - hand.Z) < 0.010f) inside = Math.Max(inside, Math.Abs(q.X) - Math.Abs(hand.X));
    }
    deepest = Math.Max(deepest, inside);
    Check($"{name} hands hang free", inside < Limits.HandInCloth, $"a hand is {inside * 1000:0} mm inside");
    // the outline from the front, from the waist to just above the hem, over 4 cm
    float step = 0;
    float Reach(int y) => level.TryGetValue(y, out List<Vector3>? row) ? row.Max(q => Math.Abs(q.X)) : 0;
    for (int y = (int)(top * 100) - 4; y > low * 100 + 3; y--) if (Reach(y + 4) > 0 && Reach(y) > 0) step = Math.Max(step, (Reach(y) - Reach(y + 4)) / 0.04f);
    steepest = Math.Max(steepest, step);
    Check($"{name} outline has no shelf", step < Limits.OutlineSlope, $"steps out {step:0.00} m per metre down");
}
(string Name, CharacterRecord Record)[] headed = [.. extremes.Select(e => (e.Name, With(e.Changes))), .. faces.Select(f => (f.Name, With(f.Changes))), .. random.Take(10)];
bool onlyClothes = args.Contains("--clothes");
if (!onlyClothes) FaceChecks.Run(Path.Combine(Path.GetDirectoryName(file)!, "..", "shaders"), body, headed, (name, good, detail) => Check(name, good, detail), report);
if (args.Contains("--face")) { foreach (string f in failures) Console.WriteLine("FAIL " + f); Console.WriteLine($"face only: {passed} passed, {failures.Count} failed"); return failures.Count == 0 ? 0 : 1; }
int hairMost = onlyClothes ? 0 : HairChecks.Run(Path.GetDirectoryName(file)!, body, hair, headed, (name, good, detail) => Check(name, good, detail), report);
if (args.Contains("--hair")) { foreach (string f in failures) Console.WriteLine("FAIL " + f); Console.WriteLine($"hair only: {passed} passed, {failures.Count} failed"); return failures.Count == 0 ? 0 : 1; }
// over the limit the light head is drawn; what clothes cover of the body is already left out
int lightSkin(CharacterMeshes made) => BodyMeshes.Skin(body, made.Body, p => made.Outfit.Any(g => g.Hides(p)), light: true).Triangles.Count / 3;
string largest = "";
int mostOther = 0;
int most = 0, mostHair = 0, worstSkin = 0, worstHoles = 0, worstLayers = 0;
void Look(string name, CharacterRecord record, params (Motion Motion, float Time)[] poses)
{
    CharacterMeshes made = CharacterMeshes.Build(body, tailor, hairdresser, record);
    if (made.Triangles > most) largest = $"{name}: skin {made.Skin.Triangles.Count / 3}, cloth {made.Cloth.Triangles.Count / 3}, hair {made.Hair.Triangles.Count / 3}";
    most = Math.Max(most, made.Triangles);
    mostOther = Math.Max(mostOther, (made.Cloth.Triangles.Count + made.Eyes.Triangles.Count) / 3 + lightSkin(made));
    mostHair = Math.Max(mostHair, made.Hair.Triangles.Count / 3);
    Check($"{name} mesh", new[] { made.Skin, made.Eyes, made.Cloth, made.Hair }.All(m => m.Points.All(p => float.IsFinite(p.At.X + p.At.Y + p.At.Z + p.Normal.X + p.Normal.Y + p.Normal.Z)) && m.Triangles.All(i => i < m.Points.Count)));
    Check($"{name} underwear", made.Outfit[0].Slot == Slot.Underwear);
    MeshPart bare = BodyMeshes.Skin(body, made.Body, _ => false);
    var pose = new Pose(body, made.Body, made.Cloth, record);
    foreach ((Motion motion, float time) in poses)
    {
        pose.Set(motion, time);
        // under a cloak the hands are meant to be inside
        if (motion == Motion.Idle && Wardrobe.Choice(Slot.Coat, record) != "cloak") Hang(name, made, pose);
        (int skin, int layers, int holes, string where) = Raster.Look(body, made, pose, bare);
        worstSkin = Math.Max(worstSkin, skin);
        worstLayers = Math.Max(worstLayers, layers);
        worstHoles = Math.Max(worstHoles, holes);
        if (report && skin + layers + holes > 0) Console.WriteLine($"  {name}, {motion} {time}: skin {skin}, layers {layers}, holes {holes} {where}");
        Check($"{name}, {motion} {time} covers", skin <= Limits.SkinPixels && layers <= Limits.LayerPixels && holes <= Limits.HolePixels, $"{skin} pixels of skin, {layers} of a covered layer, {holes} of nothing; {where}");
    }
}
foreach ((string name, string changes) in extremes)
    foreach ((string outfit, string clothes) in outfits)
        Look($"{name}, {outfit}", With($"{changes} {clothes} hair:{(name.Length + outfit.Length) % Schema.HairStyles.Length} beard:{name.Length % Schema.Beards.Length}"), (Motion.Idle, 0), (Motion.Walk, 0), (Motion.Walk, 0.25f), (Motion.Walk, 0.6f));
// every shape control of the body alone, at both ends, dressed
foreach (Field f in Schema.Fields.Where(f => f.Kind == FieldKind.Slider && !f.IsRight && Schema.PartOf(f.Group).Section == "Body"))
    foreach (int v in new[] { 0, Schema.SliderMax })
        Look($"{f.Key} at {v}", With($"{f.Key}:{v} {outfits[v == 0 ? 0 : 1].Changes}"), (Motion.Idle, 0), (Motion.Walk, 0.25f));
foreach ((string name, CharacterRecord record) in people) Look(name, record, (Motion.Idle, 0), (Motion.Walk, 0.1f), (Motion.Walk, 0.25f), (Motion.Walk, 0.35f), (Motion.Walk, 0.75f));
if (!onlyClothes) foreach ((string name, CharacterRecord record) in random) Look(name, record, (Motion.Idle, 0));
Check("triangles in one character", most <= Limits.Triangles, $"{most}, {largest}");
Check("triangles in the largest clothes with the largest hair and beard", mostOther + hairMost <= Limits.Triangles, $"{mostOther} and {hairMost}");

foreach (string f in failures.Take(args.Contains("--all") ? int.MaxValue : 40)) Console.WriteLine("FAIL " + f);
Console.WriteLine($"most triangles {most} (limit {Limits.Triangles}; {largest}), most hair {mostHair}, any clothes with any hair and beard {mostOther + hairMost}, 4 surfaces; longest code {longest} characters, fullest {fullCode.Length}; steepest outline {steepest:0.00}, deepest hand {deepest * 1000:0} mm; worst view: {worstSkin} pixels of covered skin, {worstLayers} of a covered layer, {worstHoles} of nothing, in 8 views");
Console.WriteLine($"character-checks: {passed} passed, {failures.Count} failed");
return failures.Count == 0 ? 0 : 1;

/// <summary>Written by the first version. They must open for ever.</summary>
internal static class Old
{
    public static readonly string[] Codes =
    [
        "MAOC1.bpZGZFpkWmRaZGRkZGRkZGQoZLR6ZEZkZGRkgmSYTmRkZJiYZJFkZGQ8AKhuUABQPFoAAABkZGQGZGQAADwAZAIBD7laAgMKBQAyAblQAQsLADIBWsNaPAMCAgMAMgE8A1AAAE2w",
        "MAOC1.vmQPRi1BLUYtZGRkZGRkZGS0ZGQ3oGRkZGRkTmQ3imRkZEY3ZGRkZK88AB5QUDxQPFoIBABkZGQClmQJADwAZAABHrlaAwAABQAyAblQAQoLADIBjMNaPAECAwMAMgE8A1AAACiG",
        "MAOC1.c4xuZGRkWmRaZGRkZGRkZGRktGRkij5kgmRkRmRkir4-ZGRzZIpkZGQ8AGyMUABQWloCAABkZGQCPGQBADwyZAICULlaAQIFAwIyAblQAQMLADIAbsNaPAMEBwMAMgGMA1AAAKA6",
        "MAOC1.WLQKqH6nbqF9MkhqbGqEVoqXhDFzKUZKhk1fSkRwUFlToUpNbGImVltTA7pjVltgNngJAAFaJY0Ga0IJAEIAfQIBGr5fAAIKBwCCAaxPAQYJAAcBhshOXAICAAQAXgE3A54AAIEg",
    ];
    public const string Json = """{"format":"mao.lab.character/1","values":{"height":78,"body_type":60,"age":22,"torso_muscle":150,"torso_weight":60,"arm_muscle":165,"arm_weight":60,"leg_muscle":150,"leg_weight":65,"shoulders":100,"hips":100,"waist":100,"bust":100,"belly":100,"legs":100,"neck":100,"hands":100,"face_a":40,"face_b":180,"face_c":100,"face_width":78,"face_length":100,"brow_height":100,"brow_angle":100,"brow_ridge":100,"eye_size":138,"eye_tilt":145,"eye_spacing":100,"eye_fold":100,"nose_width":130,"nose_length":100,"nose_bridge":62,"nose_tip":100,"mouth_width":100,"lips":145,"jaw":100,"chin":70,"cheekbones":168,"cheeks":100,"ears":100,"ears_out":100,"uneven":60,"uneven_kind":0,"tone":140,"undertone":100,"flush":80,"freckles":0,"shine":80,"lines":60,"lip_colour":90,"iris_left":0,"iris_right":0,"iris_pattern":0,"iris_light":100,"iris_ring":100,"lashes":100,"hair":7,"hair_length":100,"hair_volume":100,"hair_colour":0,"hair_roots":0,"hair_root_length":60,"grey":0,"brows":100,"beard":0,"top":1,"top_length":30,"top_sleeve":0,"top_fit":40,"top_collar":0,"top_fabric":0,"top_dye":5,"top_dye2":5,"top_pattern":0,"top_wear":50,"legs_on":1,"legs_length":185,"legs_fit":60,"legs_fabric":1,"legs_dye":7,"legs_dye2":11,"legs_pattern":0,"legs_wear":50,"coat":0,"coat_length":110,"coat_sleeve":195,"coat_fit":90,"coat_open":60,"coat_collar":3,"coat_fabric":4,"coat_dye":7,"coat_dye2":3,"coat_pattern":0,"coat_wear":50,"boots":1,"boots_height":30,"boots_dye":3,"boots_wear":80},"marks":[[0,5,0,94,125,71,0,0,31],[1,0,3,86,133,71,24,0,71]],"drawing":[]}""";
}

internal static class Limits
{
    /// <summary>One character close up, all surfaces, without simpler versions for distance.</summary>
    public const int Triangles = 80_000;
    /// <summary>How fast an outline may widen on the way down, in metres per metre, and how far a standing hand may be in cloth.</summary>
    public const float OutlineSlope = 0.7f, HandInCloth = 0.004f;
    /// <summary>
    /// Allowed in all eight views together, at 8 mm a pixel. Chosen after measuring: the worst case today is 16, 0 and 25;
    /// the rest is room for rounding on other systems. They catch faults that appear, they do not prove a perfect fit.
    /// </summary>
    public const int SkinPixels = 20, HolePixels = 4, LayerPixels = 30;
}
