using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>
/// The edges of the eyelids, found on the body's own thin lash strips: four small grids of points, one along each lid. Eyes and
/// lashes are made from these points of the shaped body, so they follow every shape and place of either eye.
/// </summary>
public sealed class Lids
{
    /// <summary>One lid. Roots lie on the eyeball along the lid's edge, tips where the old lash strip ends; both run from the nose outwards.</summary>
    public sealed record Lid(bool Left, bool Upper, int[] Roots, int[] Tips);

    public readonly Lid[] All;

    public Lids(BodyData body)
    {
        var next = new Dictionary<int, HashSet<int>>();
        var quads = new Dictionary<int, HashSet<int>>();
        var edges = new Dictionary<(int, int), int>();
        for (int t = 0; t < body.LashTriangles.Length; t += 3)
            for (int k = 0; k < 3; k++)
            {
                int a = body.LashTriangles[t + k], b = body.LashTriangles[t + (k + 1) % 3];
                (int, int) edge = (Math.Min(a, b), Math.Max(a, b));
                edges[edge] = edges.GetValueOrDefault(edge) + 1;
                (quads.TryGetValue(a, out HashSet<int>? q) ? q : quads[a] = []).Add(t / 6);
            }
        foreach (((int a, int b), int uses) in edges)
        {
            if (uses != 1) continue;
            (next.TryGetValue(a, out HashSet<int>? x) ? x : next[a] = []).Add(b);
            (next.TryGetValue(b, out HashSet<int>? y) ? y : next[b] = []).Add(a);
        }
        var lids = new List<Lid>();
        while (next.Count > 0)
        {
            // walk round one grid, from corner to corner, which gives its four sides
            int start = next.Keys.First(p => quads[p].Count == 1), last = -1, at = start;
            var sides = new List<List<int>>();
            do
            {
                if (quads[at].Count == 1)
                {
                    if (sides.Count > 0) sides[^1].Add(at);
                    sides.Add([]);
                }
                sides[^1].Add(at);
                int to = next[at].First(p => p != last);
                (last, at) = (at, to);
            }
            while (at != start);
            sides[^1].Add(start);
            foreach (int p in sides.SelectMany(s => s)) next.Remove(p);
            var centre = new Vector3(Math.Sign(body.Reference[start].X) * FaceMap.EyeX, FaceMap.EyeHeight, 0.1245f);
            float Far(List<int> side) => side.Average(p => Vector3.Distance(body.Reference[p], centre));
            int[][] pair = [.. sides.OrderByDescending(s => s.Count).Take(2).OrderBy(Far).Select(s => s.OrderBy(p => Math.Abs(body.Reference[p].X)).ToArray())];
            lids.Add(new(centre.X > 0, pair[1].Average(p => body.Reference[p].Y) > FaceMap.EyeHeight, pair[0], pair[1]));
        }
        All = [.. lids];
    }

    public Lid Of(bool left, bool upper) => All.Single(l => l.Left == left && l.Upper == upper);

    /// <summary>A place along a row of points, t from 0 at the nose to 1.</summary>
    public static Vector3 Along(ShapedBody shaped, int[] row, float t)
    {
        float place = Math.Clamp(t, 0, 1) * (row.Length - 1);
        int i = Math.Min((int)place, row.Length - 2);
        return Vector3.Lerp(shaped.Points[row[i]], shaped.Points[row[i + 1]], place - i);
    }

    /// <summary>Height of a lid's edge over a place on the eye, all in eye radii seen from the front.</summary>
    public static float Height(ShapedBody shaped, Lid lid, Vector3 centre, float radius, float x)
    {
        float before = 0, height = 0;
        for (int i = 0; i < lid.Roots.Length; i++)
        {
            Vector3 p = (shaped.Points[lid.Roots[i]] - centre) / radius;
            if (i == 0 && Math.Sign(p.X - x) == (lid.Left ? 1 : -1)) return p.Y;
            if (i > 0 && (p.X - x) * (before - x) <= 0) return float.Lerp(height, p.Y, Math.Abs(p.X - before) < 1e-6f ? 0 : (x - before) / (p.X - before));
            (before, height) = (p.X, p.Y);
        }
        return height;
    }
}
