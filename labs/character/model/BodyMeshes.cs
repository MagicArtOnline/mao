using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>The surfaces that belong to the body itself: skin, underwear, eyes and lashes.</summary>
public static class BodyMeshes
{
    public const int EyeLeftBone = 0, EyeRightBone = 1;

    /// <summary>Extra bones after the body's own: the two eyes, so a gaze can be shown.</summary>
    public static readonly string[] ExtraBones = ["eye_l", "eye_r"];

    public static Bind BindOf(BodyData body, int p) => new(
        body.BoneIndex[4 * p], body.BoneIndex[4 * p + 1], body.BoneIndex[4 * p + 2], body.BoneIndex[4 * p + 3],
        body.BoneWeight[4 * p], body.BoneWeight[4 * p + 1], body.BoneWeight[4 * p + 2], body.BoneWeight[4 * p + 3]);

    /// <summary>The skin without the triangles that clothes hide. Normals come from the whole skin, so no seam shows.</summary>
    public static MeshPart Skin(BodyData body, ShapedBody shaped, Func<Vector3, bool> hidden)
    {
        var part = new MeshPart();
        Vector3[] normals = MeshPart.Normals(body.SkinCount, i => shaped.Points[i], body.SkinTriangles);
        var cover = new bool[body.SkinCount];
        for (int i = 0; i < cover.Length; i++)
        {
            cover[i] = hidden(body.Reference[i]);
            Vector3 home = body.Reference[i];
            part.Add(new MeshPoint
            {
                At = shaped.Points[i],
                Normal = normals[i],
                Uv = new Vector2(FaceMap.Scalp(home), FaceMap.Beard(home)),
                Paint = new Vector4(body.Paint[4 * i], body.Paint[4 * i + 1], body.Paint[4 * i + 2], body.Region[3 * i]) / 255f,
                Place = new Vector4(home, body.Paint[4 * i + 3] / 255f),
                Bind = BindOf(body, i),
            });
        }
        for (int t = 0; t < body.SkinTriangles.Length; t += 3)
        {
            int a = body.SkinTriangles[t], b = body.SkinTriangles[t + 1], c = body.SkinTriangles[t + 2];
            if (!(cover[a] && cover[b] && cover[c])) part.Triangle(a, b, c);
        }
        return Compact(part);
    }

    /// <summary>The lash strips. Uv = place along the lid and from lid to tips, Uv2.x = 1 on the upper lid.</summary>
    public static MeshPart Lashes(BodyData body, ShapedBody shaped)
    {
        const float root = 0.0152f;
        var part = new MeshPart();
        var index = new Dictionary<int, int>();
        foreach (int p in body.LashTriangles)
        {
            if (!index.TryGetValue(p, out int i))
            {
                Vector3 home = body.Reference[p] with { X = Math.Abs(body.Reference[p].X) }, d = home - new Vector3(FaceMap.EyeX, FaceMap.EyeHeight, 0.1245f);
                bool upper = d.Y > -0.0005f;
                float turn = MathF.Atan2(Math.Abs(d.Y) * 1.6f + 0.004f, d.X) / MathF.PI;
                index[p] = i = part.Add(new MeshPoint
                {
                    At = shaped.Points[p], Uv = new Vector2(1 - turn, Math.Clamp((d.Length() - root) / (upper ? 0.0060f : 0.0046f), 0, 1)), Uv2 = new Vector2(upper ? 1 : 0, 0),
                    Place = new Vector4(body.Reference[p], 1), Bind = Bind.One(body.Bone("head")),
                });
            }
            part.Triangles.Add(i);
        }
        part.SetNormals();
        return part;
    }

    public static (Vector3 Centre, float Radius) Eye(BodyData body, ShapedBody shaped, bool left)
    {
        int[] ring = left ? body.EyeLeft : body.EyeRight;
        Vector3 centre = default;
        foreach (int p in ring) centre += shaped.Points[p];
        centre /= ring.Length;
        return (centre, ring.Average(p => Vector3.Distance(centre, shaped.Points[p])));
    }

    /// <summary>Two eyeballs with a raised clear front. Uv is the place on the front in eye radii, Uv2.x says which eye.</summary>
    public static MeshPart Eyes(BodyData body, ShapedBody shaped)
    {
        const int rings = 15, sides = 28;
        var part = new MeshPart();
        foreach (bool left in new[] { true, false })
        {
            (Vector3 centre, float radius) = Eye(body, shaped, left);
            int first = part.Points.Count;
            for (int r = 0; r <= rings; r++)
            {
                // rings close together at the front, where the iris is
                float bend = MathF.Pow(r / (float)rings, 1.35f) * MathF.PI * 0.62f;
                for (int s = 0; s < sides; s++)
                {
                    float turn = s * MathF.Tau / sides;
                    var way = new Vector3(MathF.Sin(bend) * MathF.Cos(turn), MathF.Sin(bend) * MathF.Sin(turn), MathF.Cos(bend));
                    float across = MathF.Sin(bend);
                    float bulge = 1 + 0.055f * MathF.Pow(Math.Max(0, 1 - across * across / 0.27f), 1.2f);
                    part.Add(new MeshPoint
                    {
                        At = centre + way * radius * bulge,
                        Uv = new Vector2(way.X, way.Y),
                        Uv2 = new Vector2(left ? 0 : 1, 0),
                        Place = new Vector4(way, 1),
                        Bind = Bind.One(body.Bones.Length + (left ? EyeLeftBone : EyeRightBone)),
                    });
                }
            }
            for (int r = 0; r < rings; r++)
                for (int s = 0; s < sides; s++)
                {
                    int next = (s + 1) % sides;
                    part.Quad(first + r * sides + s, first + (r + 1) * sides + s, first + (r + 1) * sides + next, first + r * sides + next);
                }
        }
        part.SetNormals();
        return part;
    }

    /// <summary>Drops points that no triangle uses.</summary>
    public static MeshPart Compact(MeshPart part)
    {
        var result = new MeshPart();
        var index = new int[part.Points.Count];
        Array.Fill(index, -1);
        foreach (int p in part.Triangles)
        {
            if (index[p] < 0) index[p] = result.Add(part.Points[p]);
            result.Triangles.Add(index[p]);
        }
        return result;
    }
}
