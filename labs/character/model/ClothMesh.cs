using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>A piece of cloth being cut: points that know where they lie on the average body and on this body.</summary>
public sealed class ClothMesh
{
    public struct Point
    {
        /// <summary>Place on the average body: every cut is made there, so a cut is the same for every shape.</summary>
        public Vector3 Home;
        /// <summary>The body's surface at this point and its outward direction.</summary>
        public Vector3 Skin, Out;
        public Bind Bind;
        /// <summary>The finished place of the cloth.</summary>
        public Vector3 At;
        /// <summary>Metres to the nearest cut edge, measured on the average body.</summary>
        public float Edge;
    }

    public readonly List<Point> Points = [];
    public readonly List<int> Triangles = [];

    public static Point Mix(in Point a, in Point b, float t) => new()
    {
        Home = Vector3.Lerp(a.Home, b.Home, t),
        Skin = Vector3.Lerp(a.Skin, b.Skin, t),
        Out = Vector3.Normalize(Vector3.Lerp(a.Out, b.Out, t)),
        At = Vector3.Lerp(a.At, b.At, t),
        Edge = a.Edge + (b.Edge - a.Edge) * t,
        Bind = Bind.Mix(a.Bind, b.Bind, t),
    };

    /// <summary>Keeps the part where the field is above 0, with a clean edge along 0.</summary>
    public ClothMesh Cut(Func<Vector3, float> field, bool isHem = true)
    {
        float[] value = [.. Points.Select(p => field(p.Home))];
        var result = new ClothMesh();
        var single = new Dictionary<int, int>();
        var between = new Dictionary<(int, int), int>();
        int Keep(int i)
        {
            if (!single.TryGetValue(i, out int at))
            {
                single[i] = at = result.Points.Count;
                result.Points.Add(isHem ? Points[i] with { Edge = Math.Min(Points[i].Edge, value[i]) } : Points[i]);
            }
            return at;
        }
        int Split(int i, int j)
        {
            (int a, int b) = i < j ? (i, j) : (j, i);
            if (!between.TryGetValue((a, b), out int at))
            {
                between[(a, b)] = at = result.Points.Count;
                Point p = Mix(Points[a], Points[b], value[a] / (value[a] - value[b]));
                result.Points.Add(isHem ? p with { Edge = 0 } : p);
            }
            return at;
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

    /// <summary>The points each point is joined to.</summary>
    public int[][] Neighbours()
    {
        var sets = new HashSet<int>[Points.Count];
        for (int i = 0; i < sets.Length; i++) sets[i] = [];
        for (int t = 0; t < Triangles.Count; t += 3)
            for (int k = 0; k < 3; k++)
            {
                int a = Triangles[t + k], b = Triangles[t + (k + 1) % 3];
                sets[a].Add(b);
                sets[b].Add(a);
            }
        return [.. sets.Select(s => s.ToArray())];
    }

    /// <summary>The open edges as chains of points, in the winding of the surface. A closed chain does not repeat its start.</summary>
    public List<(List<int> Chain, bool Closed)> Openings()
    {
        var edges = new HashSet<(int, int)>();
        for (int t = 0; t < Triangles.Count; t += 3)
            for (int k = 0; k < 3; k++) edges.Add((Triangles[t + k], Triangles[t + (k + 1) % 3]));
        var next = new Dictionary<int, int>();
        foreach ((int a, int b) in edges)
            if (!edges.Contains((b, a))) next[a] = b;
        var result = new List<(List<int>, bool)>();
        var starts = new HashSet<int>(next.Keys);
        starts.ExceptWith(next.Values);
        foreach (int start in starts.Concat(next.Keys.ToArray()))
        {
            if (!next.ContainsKey(start)) continue;
            var chain = new List<int> { start };
            int at = start;
            while (next.Remove(at, out int to) && to != start) { chain.Add(to); at = to; }
            if (chain.Count > 3) result.Add((chain, !starts.Contains(start)));
        }
        return result;
    }

    public void SetOut()
    {
        Vector3[] n = MeshPart.Normals(Points.Count, i => Points[i].At, Triangles);
        for (int i = 0; i < n.Length; i++) Points[i] = Points[i] with { Out = n[i] };
    }
}
