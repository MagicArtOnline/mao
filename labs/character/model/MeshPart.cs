using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>Up to four bones that move a point.</summary>
public readonly record struct Bind(int A, int B, int C, int D, float Wa, float Wb, float Wc, float Wd)
{
    public static Bind One(int bone) => new(bone, 0, 0, 0, 1, 0, 0, 0);

    public static Bind Mix(Bind x, Bind y, float t)
    {
        Span<(int Bone, float W)> all =
        [
            (x.A, x.Wa * (1 - t)), (x.B, x.Wb * (1 - t)), (x.C, x.Wc * (1 - t)), (x.D, x.Wd * (1 - t)),
            (y.A, y.Wa * t), (y.B, y.Wb * t), (y.C, y.Wc * t), (y.D, y.Wd * t),
        ];
        for (int i = 0; i < 8; i++)
            for (int j = i + 1; j < 8; j++)
                if (all[j].Bone == all[i].Bone) { all[i].W += all[j].W; all[j].W = 0; }
        all.Sort((p, q) => q.W.CompareTo(p.W));
        float sum = Math.Max(1e-6f, all[0].W + all[1].W + all[2].W + all[3].W);
        return new(all[0].Bone, all[1].Bone, all[2].Bone, all[3].Bone, all[0].W / sum, all[1].W / sum, all[2].W / sum, all[3].W / sum);
    }
}

/// <summary>One point of a finished surface. What Uv, Uv2, Paint and Place hold depends on the material (see shaders/).</summary>
public struct MeshPoint
{
    public Vector3 At, Normal;
    /// <summary>Which way strands run; only hair has it.</summary>
    public Vector3 Along;
    public Vector2 Uv, Uv2;
    public Vector4 Paint, Place;
    public Bind Bind;
}

/// <summary>A surface under construction: points and triangles, ready to hand to an engine.</summary>
public sealed class MeshPart
{
    public readonly List<MeshPoint> Points = [];
    public readonly List<int> Triangles = [];
    /// <summary>Fewer triangles over the same points, for a greater distance, each with its largest error in metres.</summary>
    public readonly List<(float Error, int[] Triangles)> Farther = [];

    public int Add(in MeshPoint p) { Points.Add(p); return Points.Count - 1; }

    public void Triangle(int a, int b, int c) { Triangles.Add(a); Triangles.Add(b); Triangles.Add(c); }

    public void Quad(int a, int b, int c, int d) { Triangle(a, b, c); Triangle(a, c, d); }

    public void Append(MeshPart other)
    {
        int first = Points.Count;
        Points.AddRange(other.Points);
        foreach (int t in other.Triangles) Triangles.Add(first + t);
    }

    /// <summary>Smooth normals from the triangles, weighted by area.</summary>
    public void SetNormals()
    {
        Vector3[] n = Normals(Points.Count, i => Points[i].At, Triangles);
        for (int i = 0; i < n.Length; i++) Points[i] = Points[i] with { Normal = n[i] };
    }

    public static Vector3[] Normals(int count, Func<int, Vector3> at, IReadOnlyList<int> triangles)
    {
        var sum = new Vector3[count];
        for (int t = 0; t < triangles.Count; t += 3)
        {
            int a = triangles[t], b = triangles[t + 1], c = triangles[t + 2];
            Vector3 face = Vector3.Cross(at(b) - at(a), at(c) - at(a));
            sum[a] += face; sum[b] += face; sum[c] += face;
        }
        for (int i = 0; i < count; i++) sum[i] = sum[i].LengthSquared() > 1e-20f ? Vector3.Normalize(sum[i]) : Vector3.UnitY;
        return sum;
    }
}
