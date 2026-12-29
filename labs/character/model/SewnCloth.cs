using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>A garment on its way to the picture: the pieces it is sewn from. Points of two pieces that meet in a seam share a number.</summary>
public sealed class SewnCloth
{
    public struct Point
    {
        public Vector3 Home, At, Out;
        public Vector2 Sheeted;
        public float Edge, Seam;
        public Bind Bind;
        public int Whole;
        public byte Part;
    }

    public readonly List<Point> Points = [];
    public readonly List<int> Triangles = [];
    public int Wholes { get; private set; }

    public static SewnCloth Of(GarmentData data, Vector3[] at)
    {
        var cloth = new SewnCloth { Wholes = data.Whole.Max() + 1 };
        for (int i = 0; i < at.Length; i++)
            cloth.Points.Add(new Point { Home = data.Home[i], At = at[i], Sheeted = data.Sheeted[i], Edge = data.Edge[i], Seam = data.Seam[i], Bind = data.Bind[i], Whole = data.Whole[i], Part = data.Part[i] });
        foreach (ushort t in data.Triangles) cloth.Triangles.Add(t);
        return cloth;
    }

    /// <summary>Keeps the part where the field is above 0. The new edge becomes a hem unless it is only a division.</summary>
    public SewnCloth Cut(Func<Vector3, float> field, bool isHem = true)
    {
        float[] value = [.. Points.Select(p => field(p.Home))];
        if (value.All(v => v > 0)) return this;
        var result = new SewnCloth { Wholes = Wholes };
        var single = new Dictionary<int, int>();
        var between = new Dictionary<(int, int), int>();
        var seams = new Dictionary<(int, int), int>();
        int Keep(int i)
        {
            if (single.TryGetValue(i, out int at)) return at;
            result.Points.Add(isHem ? Points[i] with { Edge = Math.Min(Points[i].Edge, value[i]) } : Points[i]);
            return single[i] = result.Points.Count - 1;
        }
        int Split(int i, int j)
        {
            (int a, int b) = i < j ? (i, j) : (j, i);
            if (between.TryGetValue((a, b), out int at)) return at;
            Point p = Points[a], q = Points[b];
            (int, int) pair = p.Whole < q.Whole ? (p.Whole, q.Whole) : (q.Whole, p.Whole);
            if (!seams.TryGetValue(pair, out int whole)) seams[pair] = whole = result.Wholes++;
            float t = value[a] / (value[a] - value[b]);
            result.Points.Add(new Point
            {
                Home = Vector3.Lerp(p.Home, q.Home, t), At = Vector3.Lerp(p.At, q.At, t), Out = Vector3.Normalize(Vector3.Lerp(p.Out, q.Out, t)), Sheeted = Vector2.Lerp(p.Sheeted, q.Sheeted, t),
                Edge = isHem ? 0 : p.Edge + (q.Edge - p.Edge) * t, Seam = p.Seam + (q.Seam - p.Seam) * t, Bind = Bind.Mix(p.Bind, q.Bind, t), Whole = whole, Part = p.Part,
            });
            return between[(a, b)] = result.Points.Count - 1;
        }
        Span<int> ring = stackalloc int[4];
        for (int t = 0; t < Triangles.Count; t += 3)
        {
            int n = 0;
            for (int k = 0; k < 3; k++)
            {
                int i = Triangles[t + k], j = Triangles[t + (k + 1) % 3];
                if (value[i] > 0) ring[n++] = Keep(i);
                if (value[i] > 0 != value[j] > 0) ring[n++] = Split(i, j);
            }
            for (int k = 1; k + 1 < n; k++) { result.Triangles.Add(ring[0]); result.Triangles.Add(ring[k]); result.Triangles.Add(ring[k + 1]); }
        }
        return result;
    }

    /// <summary>The open edges as rings or runs of points, in the winding of the surface. Seams are not open.</summary>
    public List<(List<int> Chain, bool Closed)> Openings()
    {
        var edges = new Dictionary<(int, int), int>();
        for (int t = 0; t < Triangles.Count; t++)
        {
            int a = Triangles[t], b = Triangles[t % 3 == 2 ? t - 2 : t + 1];
            edges[(Points[a].Whole, Points[b].Whole)] = a;
        }
        var next = new Dictionary<int, (int To, int Point)>();
        foreach (((int a, int b), int point) in edges)
            if (!edges.ContainsKey((b, a))) next[a] = (b, point);
        var ends = new HashSet<int>(next.Keys);
        ends.ExceptWith(next.Values.Select(v => v.To));
        var result = new List<(List<int>, bool)>();
        foreach (int start in ends.Concat(next.Keys.ToArray()))
        {
            var chain = new List<int>();
            int at = start;
            while (next.Remove(at, out (int To, int Point) step)) { chain.Add(step.Point); at = step.To; if (at == start) break; }
            if (chain.Count > 3) result.Add((chain, at == start));
        }
        return result;
    }

    /// <summary>Outward directions, smooth across seams.</summary>
    public void SetOut()
    {
        var sum = new Vector3[Wholes];
        for (int t = 0; t < Triangles.Count; t += 3)
        {
            Point a = Points[Triangles[t]], b = Points[Triangles[t + 1]], c = Points[Triangles[t + 2]];
            Vector3 face = Vector3.Cross(b.At - a.At, c.At - a.At);
            sum[a.Whole] += face; sum[b.Whole] += face; sum[c.Whole] += face;
        }
        for (int i = 0; i < Points.Count; i++)
            Points[i] = Points[i] with { Out = sum[Points[i].Whole] is var s && s.LengthSquared() > 1e-20f ? Vector3.Normalize(s) : Vector3.UnitY };
    }
}
