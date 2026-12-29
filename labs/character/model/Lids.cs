using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>The edges of the eyelids: rows of skin points from the nose outwards. Eyes and lashes are made from them, so they follow every shape.</summary>
public sealed class Lids
{
    /// <summary>One lid. "Edge" lies on the eyeball, lashes grow from "Roots" on the front rim of the lid, "Tips" lie further out on the lid.</summary>
    public sealed record Lid(bool Left, bool Upper, int[] Edge, int[] Roots, int[] Tips);

    public readonly Lid[] All;

    public Lids(BodyData body)
    {
        All =
        [
            .. from left in new[] { true, false }
               from upper in new[] { true, false }
               let row = body.Face.LidColumns.Where(c => c.Left == left && c.Upper == upper).OrderBy(c => Math.Abs(body.Face.Home[c.Edge].X)).ToArray()
               select new Lid(left, upper, [.. row.Select(c => body.FaceFirst + c.Edge)], [.. row.Select(c => body.FaceFirst + c.Lash)], [.. row.Select(c => body.FaceFirst + c.Out)]),
        ];
    }

    public Lid Of(bool left, bool upper) => All.Single(l => l.Left == left && l.Upper == upper);

    /// <summary>A place along a row of points, t from 0 at the nose to 1.</summary>
    public static Vector3 Along(ShapedBody shaped, int[] row, float t)
    {
        float place = Math.Clamp(t, 0, 1) * (row.Length - 1);
        int i = Math.Min((int)place, row.Length - 2);
        return Vector3.Lerp(shaped.Points[row[i]], shaped.Points[row[i + 1]], place - i);
    }

    /// <summary>Height of a lid's edge over a place on the eye, all in eye radii seen from the front. The edge runs from the nose outwards.</summary>
    public static float Height(ReadOnlySpan<Vector3> edge, Vector3 centre, float radius, float x)
    {
        Vector3 last = (edge[0] - centre) / radius;
        bool outwards = edge[^1].X > edge[0].X;
        if (x < last.X == outwards) return last.Y;
        for (int i = 1; i < edge.Length; i++)
        {
            Vector3 p = (edge[i] - centre) / radius;
            if ((p.X - x) * (last.X - x) <= 0) return float.Lerp(last.Y, p.Y, Math.Abs(p.X - last.X) < 1e-6f ? 0 : (x - last.X) / (p.X - last.X));
            last = p;
        }
        return last.Y;
    }
}
