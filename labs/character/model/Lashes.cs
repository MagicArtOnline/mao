using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>Lashes: small curved cards of a few hairs along both lids, and the dark line where they grow. They belong to the hair surface.</summary>
public static class Lashes
{
    /// <summary>What the hair material reads from Paint.y.</summary>
    public const float Part = 0.75f;
    private const int Upper = 23, Lower = 17;

    public static void Add(MeshPart part, BodyData body, ShapedBody shaped, HairData.Tile tile, HairData.Tile full, float length)
    {
        Bind head = Bind.One(body.Bone("head"));
        float[] blinks = FaceShaper.BlinkShares(body.Face, shaped.Points, body.FaceFirst);
        foreach (Lids.Lid lid in body.Lids.All)
        {
            Hang At(float t) => Hang.On(body, lid, blinks, t);
            int count = lid.Upper ? Upper : Lower;
            for (int i = 0; i < count; i++)
            {
                float from = lid.Upper ? 0.14f : 0.34f, t = from + (0.97f - from) * (i + 0.5f) / count, chance = MathF.Abs(MathF.Sin(i * 12.9898f + 4)) * 43.7f % 1;
                // they grow from the front edge of the lid, a little before the eyeball
                Vector3 root = Lids.Along(shaped, lid.Roots, t), way = Vector3.Normalize(root - BodyMeshes.Eye(shaped, lid.Left).Centre);
                Vector3 along = Vector3.Normalize(Lids.Along(shaped, lid.Roots, t + 0.04f) - Lids.Along(shaped, lid.Roots, t - 0.04f));
                // longest towards the outer corner, and there they lean outwards
                float size = (lid.Upper ? 0.0068f + 0.0034f * MathF.Sin(MathF.Min(1, t * 1.15f) * 2.2f) : 0.0036f) * (0.45f + 0.9f * length) * (lid.Upper ? 0.8f + 0.4f * chance : 0.35f + 1.1f * chance);
                way = Vector3.Normalize(way + along * (0.9f * (t - 0.42f) + 0.5f * (chance - 0.5f)) + new Vector3(0, lid.Upper ? -0.15f : -0.45f, lid.Upper ? 0.70f : 0.40f));
                Vector3 up = new(0, lid.Upper ? 1 : -1, 0);
                Card(part, head, At(t), tile, root, way, up * (lid.Upper ? 0.95f : 0.40f), along, size, lid.Upper ? 0.0026f : 0.0011f, chance, lid.Upper ? 0 : 0.7f);
            }
            Line(part, head, At, full, shaped, lid);
        }
    }

    /// <summary>What a lash hangs on when the lid moves, written the way the hair material reads it.</summary>
    private readonly record struct Hang(float First, float Second, float Blink)
    {
        public static Hang On(BodyData body, Lids.Lid lid, float[] blinks, float t)
        {
            float place = Math.Clamp(t, 0, 1) * (lid.Roots.Length - 1);
            int i = Math.Min((int)place, lid.Roots.Length - 2), a = lid.Roots[i] - body.FaceFirst, b = lid.Roots[i + 1] - body.FaceFirst;
            float near = Math.Clamp(place - i, 0, 0.98f);
            return new(1 + a, b + near, float.Lerp(body.Face.AlongLids(a, blinks), body.Face.AlongLids(b, blinks), near) / 3);
        }
    }

    private static void Card(MeshPart part, Bind bind, Hang hang, HairData.Tile tile, Vector3 root, Vector3 way, Vector3 curl, Vector3 along, float size, float width, float chance, float thin)
    {
        const int steps = 3;
        int first = part.Points.Count;
        for (int k = 0; k <= steps; k++)
        {
            float t = k / (float)steps;
            Vector3 p = root + way * size * t + curl * size * t * t * 0.6f, dir = Vector3.Normalize(way + curl * t * 1.2f), n = Vector3.Normalize(Vector3.Cross(along, dir));
            foreach (float x in new[] { -0.5f, 0.5f })
                part.Add(new MeshPoint
                {
                    At = p + along * x * width * (1 + 0.25f * t), Normal = n, Along = dir, Bind = bind, Uv2 = new Vector2(hang.Second, 1 + thin),
                    Uv = new Vector2(float.Lerp(tile.From.X, tile.To.X, x + 0.5f), float.Lerp(tile.From.Y, tile.To.Y, 0.04f + 0.96f * t)), Paint = new Vector4(chance, Part, t, hang.Blink), Place = new Vector4(root, hang.First),
                });
        }
        for (int k = 0; k < steps; k++) part.Quad(first + 2 * k, first + 2 * k + 1, first + 2 * k + 3, first + 2 * k + 2);
    }

    /// <summary>The dark edge the lashes stand on.</summary>
    private static void Line(MeshPart part, Bind bind, Func<float, Hang> at, HairData.Tile full, ShapedBody shaped, Lids.Lid lid)
    {
        if (!lid.Upper) return;
        const int steps = 14;
        int first = part.Points.Count;
        var uv = new Vector2((full.From.X + full.To.X) * 0.5f, float.Lerp(full.From.Y, full.To.Y, 0.3f));
        for (int k = 0; k <= steps; k++)
        {
            float t = 0.14f + 0.86f * k / steps, thick = 0.00045f * MathF.Sin(MathF.PI * Math.Clamp(0.12f + 0.80f * k / steps, 0, 1));
            Vector3 low = Lids.Along(shaped, lid.Roots, t), high = Lids.Along(shaped, lid.Tips, t), root = low, way = Vector3.Normalize(high - low), along = Vector3.Normalize(Lids.Along(shaped, lid.Roots, t + 0.05f) - Lids.Along(shaped, lid.Roots, t - 0.05f));
            Hang hang = at(t);
            foreach (float x in new[] { 0f, 1f })
                part.Add(new MeshPoint { At = root + new Vector3(0, -0.0002f, 0) + (way * 0.6f + new Vector3(0, 0.45f, 0.5f)) * thick * x, Normal = Vector3.UnitZ, Along = along, Bind = bind, Uv = uv, Uv2 = new Vector2(hang.Second, 1), Paint = new Vector4(0.5f, Part, 0, hang.Blink), Place = new Vector4(root, hang.First) });
        }
        for (int k = 0; k < steps; k++) part.Quad(first + 2 * k, first + 2 * k + 1, first + 2 * k + 3, first + 2 * k + 2);
    }
}
