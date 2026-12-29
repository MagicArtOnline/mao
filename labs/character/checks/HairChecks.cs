using System.Globalization;
using System.Numerics;
using System.Text.RegularExpressions;
using MAO.CharacterLab.Model;

/// <summary>What can break in hair, beards, brows and lashes: a missing style, hair in the skin or over the eyes, too many triangles.</summary>
internal static partial class HairChecks
{
    /// <summary>Hair, beard, brows and lashes of one character together. With the largest clothes and body this stays under the limit for a whole character.</summary>
    private const int MostTriangles = 25_200, MostFar = 9_500;
    /// <summary>How deep a line of hair may lie in the skin, and which share of the points may be deeper (roots start in the skin).</summary>
    private const float Deep = 0.003f, DeepShare = 0.015f;

    [GeneratedRegex(@"\((\d\.\d+), (0\.\d{4})\)")]
    private static partial Regex Pair();

    /// <summary>Returns the most triangles any person's hair can have.</summary>
    public static int Run(string folder, BodyData body, HairData data, IReadOnlyList<(string Name, CharacterRecord Record)> heads, Action<string, bool, string> check, bool report)
    {
        foreach (string name in Schema.HairStyles.Skip(1)) check($"hair '{name}' was made", data.Find("hair", name) is not null, "missing in hair.bin");
        foreach (string name in Schema.Beards.Skip(2)) check($"beard '{name}' was made", data.Find("beard", name) is not null, "missing in hair.bin");
        foreach (string name in Schema.BrowShapes) check($"brows '{name}' were made", data.Find("brow", name) is not null, "missing in hair.bin");
        Hairline(Path.Combine(folder, "..", "tools", "blender", "head.py"), check);

        var all = new Hairdresser(body, data);
        var far = new Hairdresser(body, data) { Simpler = 2 };
        var fit = new HairFit(body);
        var nothing = new MeshPart();
        int Count(Hairdresser by, ShapedBody shaped, int hair, int beard, int brow) => by.Dress(shaped, nothing, Wearing(hair, beard, brow)).Triangles.Count / 3;
        ShapedBody average = Shaper.Build(body, new CharacterRecord());
        int none = Count(all, average, 0, 0, 0), noneFar = Count(far, average, 0, 0, 0);
        int[] hairs = [.. Schema.HairStyles.Select((_, i) => Count(all, average, i, 0, 0) - none)], beards = [.. Schema.Beards.Select((_, i) => Count(all, average, 0, i, 0) - none)];
        int brows = Schema.BrowShapes.Select((_, i) => Count(all, average, 0, 0, i)).Max();
        int heavy = Array.IndexOf([.. Schema.BrowShapes.Select((_, i) => Count(all, average, 0, 0, i))], brows);
        int most = (from h in Enumerable.Range(0, hairs.Length) from b in Enumerable.Range(0, beards.Length) select (h, b)).AsParallel().WithDegreeOfParallelism(4).Max(p => Count(all, average, p.h, p.b, heavy));
        int mostFar = Schema.HairStyles.Select((_, i) => Count(far, average, i, 0, 0)).Max() + Schema.Beards.Select((_, i) => Count(far, average, 0, i, 0) - noneFar).Max();
        check("triangles in the largest hair with the largest beard", most <= MostTriangles, $"{most}, limit {MostTriangles}");
        check("triangles in hair far away", mostFar <= MostFar, $"{mostFar}, limit {MostFar}");
        if (report) Console.WriteLine($"  hair {string.Join(' ', hairs)}; beards {string.Join(' ', beards)}; brows and lashes {brows}; far {mostFar}");

        foreach ((string name, CharacterRecord record) in heads)
        {
            ShapedBody shaped = Shaper.Build(body, record);
            var skin = new Skin(body, shaped);
            HairFit.Head head = fit.On(shaped, nothing);
            foreach (HairData.Style style in data.Styles)
            {
                Vector3[] at = head.Lay(style, 1, out _, out _);
                int deep = 0, eyes = 0, broken = 0;
                Parallel.For(0, at.Length, i =>
                {
                    if (!float.IsFinite(at[i].X + at[i].Y + at[i].Z)) Interlocked.Increment(ref broken);
                    else if (skin.Depth(at[i]) > Deep) Interlocked.Increment(ref deep);
                    if (style.Group == "hair" && BeforeEye(body, shaped, at[i])) Interlocked.Increment(ref eyes);
                });
                if (report && deep + eyes > 0) Console.WriteLine($"  {name}, {style.Group} {style.Name}: {deep} of {at.Length} deep, {eyes} before an eye");
                check($"{name}, {style.Group} {style.Name} stays out of the skin", broken == 0 && deep <= at.Length * DeepShare, $"{deep} of {at.Length} points, {broken} broken");
                check($"{name}, {style.Group} {style.Name} leaves the eyes free", eyes == 0, $"{eyes} points");
            }
            foreach (Lids.Lid lid in body.Lids.All)
            {
                (Vector3 centre, float radius) = BodyMeshes.Eye(body, shaped, lid.Left);
                check($"{name} lashes stand on the lid", lid.Roots.All(p => Vector3.Distance(shaped.Points[p], centre) is float d && d > radius * 0.8f && d < radius * 1.5f), "a root is off the eye");
            }
        }
        return most;
    }

    private static CharacterRecord Wearing(int hair, int beard, int brow) => new() { ["hair"] = hair, ["beard"] = beard, ["brow_shape"] = brow };

    /// <summary>The hairline is written down twice, for Blender and for the skin. Both must say the same.</summary>
    private static void Hairline(string script, Action<string, bool, string> check)
    {
        string text = File.ReadAllText(script);
        text = text[text.IndexOf("ways = [", StringComparison.Ordinal)..];
        MatchCollection pairs = Pair().Matches(text[..text.IndexOf(")]", StringComparison.Ordinal)] + ")");
        check("the hairline in head.py can be read", pairs.Count > 10, $"{pairs.Count} pairs");
        foreach (Match m in pairs)
        {
            float turn = float.Parse(m.Groups[1].Value, CultureInfo.InvariantCulture), height = float.Parse(m.Groups[2].Value, CultureInfo.InvariantCulture);
            if (turn > MathF.PI) continue;
            float here = 0.8f - FaceMap.Scalp(new Vector3(0.08f * MathF.Sin(turn), 0.8f, FaceMap.Skull.Z + 0.08f * MathF.Cos(turn)));
            check($"the hairline at {turn} is the same in Blender", Math.Abs(here - height) < 1e-4f, $"{here} and {height}");
        }
    }

    private static bool BeforeEye(BodyData body, ShapedBody shaped, Vector3 p)
    {
        foreach (bool left in new[] { true, false })
        {
            (Vector3 centre, float radius) = BodyMeshes.Eye(body, shaped, left);
            if (p.Z > centre.Z && Math.Abs(p.X - centre.X) < radius && Math.Abs(p.Y - centre.Y) < radius * 0.6f) return true;
        }
        return false;
    }

    /// <summary>Head and shoulders of one body, sorted into cells, to ask how deep a point lies.</summary>
    private sealed class Skin
    {
        private const float Cell = 0.012f;
        private readonly Dictionary<(int, int, int), List<int>> _near = [];
        private readonly Vector3[] _at, _normals;

        public Skin(BodyData body, ShapedBody shaped)
        {
            _at = shaped.Points;
            _normals = MeshPart.Normals(_at.Length, i => _at[i], body.SkinTriangles);
            foreach (int p in body.SkinTriangles.Distinct().Where(i => body.Reference[i].Y > 0.45f))
                (_near.TryGetValue(Key(_at[p]), out List<int>? list) ? list : _near[Key(_at[p])] = []).Add(p);
        }

        private static (int, int, int) Key(Vector3 p) => ((int)MathF.Floor(p.X / Cell), (int)MathF.Floor(p.Y / Cell), (int)MathF.Floor(p.Z / Cell));

        /// <summary>Metres below the plane of the nearest skin point; 0 outside and far from any skin.</summary>
        public float Depth(Vector3 p)
        {
            (int x, int y, int z) = Key(p);
            float best = Cell * Cell, depth = 0;
            for (int i = 0; i < 27; i++)
                if (_near.TryGetValue((x + i % 3 - 1, y + i / 3 % 3 - 1, z + i / 9 - 1), out List<int>? list))
                    foreach (int s in list)
                        if (Vector3.DistanceSquared(p, _at[s]) is float d && d < best) (best, depth) = (d, Vector3.Dot(_at[s] - p, _normals[s]));
            return Math.Max(0, depth);
        }
    }
}
