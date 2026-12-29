using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>The surfaces that belong to the body itself: skin, underwear and eyes.</summary>
public static class BodyMeshes
{
    public const int EyeLeftBone = 0, EyeRightBone = 1;

    /// <summary>Extra bones after the body's own: the two eyes, so a gaze can be shown.</summary>
    public static readonly string[] ExtraBones = ["eye_l", "eye_r"];

    public static Bind BindOf(BodyData body, int p) => new(
        body.BoneIndex[4 * p], body.BoneIndex[4 * p + 1], body.BoneIndex[4 * p + 2], body.BoneIndex[4 * p + 3],
        body.BoneWeight[4 * p], body.BoneWeight[4 * p + 1], body.BoneWeight[4 * p + 2], body.BoneWeight[4 * p + 3]);

    /// <summary>The skin without the triangles that clothes hide. Normals come from the whole skin, so no seam shows.</summary>
    public static MeshPart Skin(BodyData body, ShapedBody shaped, Func<Vector3, bool> hidden, float[]? brows = null, bool light = false)
    {
        var part = new MeshPart();
        float[] blinks = FaceShaper.BlinkShares(body.Face, shaped.Points, body.FaceFirst);
        Vector3[] normals = Normals(body, shaped);
        var index = new int[shaped.Points.Length];
        var cover = new bool[shaped.Points.Length];
        foreach (int i in body.SkinPoints)
        {
            Vector3 home = body.Reference[i];
            int face = i - body.FaceFirst;
            byte kind = face < 0 ? (byte)0 : body.Face.Kind[face];
            cover[i] = hidden(home);
            index[i] = part.Add(new MeshPoint
            {
                At = shaped.Points[i],
                Normal = normals[i],
                Uv = kind == 0 ? new Vector2(FaceMap.Scalp(home), FaceMap.Beard(home) - (face >= 0 && brows is { Length: > 0 } ? brows[face] : 0)) : new Vector2(-1, 0),
                Uv2 = new Vector2(Math.Max(face, -1), kind > 0 || face < 0 ? kind : -body.Face.AlongLids(face, blinks)),
                Paint = new Vector4(body.Paint[4 * i], body.Paint[4 * i + 1], body.Paint[4 * i + 2], body.Region[3 * i]) / 255f,
                Place = new Vector4(home, body.Paint[4 * i + 3] / 255f),
                Bind = BindOf(body, i),
            });
        }
        int[] all = light ? [.. body.Face.BodyTriangles, .. body.Face.Light] : body.SkinTriangles;
        for (int t = 0; t < all.Length; t += 3)
        {
            int a = all[t], b = all[t + 1], c = all[t + 2];
            if (!(cover[a] && cover[b] && cover[c])) part.Triangle(index[a], index[b], index[c]);
        }
        foreach ((float size, int[] triangles) in new[] { (MiddleSize, body.Face.Middle), (FarSize, body.Face.Far) })
            part.Farther.Add((size, [.. body.Face.BodyTriangles.Concat(triangles).Chunk(3).Where(t => !t.All(p => cover[p])).SelectMany(t => t).Select(p => index[p])]));
        return Compact(part);
    }

    /// <summary>Light on the skin, from the whole head and not from the triangles that are drawn at some distance.</summary>
    public static Vector3[] Normals(BodyData body, ShapedBody shaped) =>
        MeshPart.Normals(shaped.Points.Length, i => shaped.Points[i], [.. body.Face.BodyTriangles, .. body.Face.Full]);

    public static (Vector3 Centre, float Radius) Eye(ShapedBody shaped, bool left)
    {
        Vector4 eye = shaped.Eyes[left ? 0 : 1];
        return (eye.AsVector3(), eye.W);
    }

    /// <summary>Two eyeballs with a raised clear front. Uv is the place on the front in eye radii, Uv2.x says
    /// which eye, Place the direction from its centre.</summary>
    public static MeshPart Eyes(BodyData body, ShapedBody shaped)
    {
        const int rings = 15, sides = 28;
        var part = new MeshPart();
        foreach (bool left in new[] { true, false })
        {
            (Vector3 centre, float radius) = Eye(shaped, left);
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
                        Place = new Vector4(way, 0),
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

    /// <summary>How far off, in metres of error the engine may accept, the simpler heads take over.</summary>
    private const float MiddleSize = 0.0009f, FarSize = 0.004f;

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
        foreach ((float size, int[] triangles) in part.Farther) result.Farther.Add((size, [.. triangles.Select(p => index[p])]));
        return result;
    }
}
