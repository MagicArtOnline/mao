using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>Belts and what hangs from them, made to lie on the clothes already worn.</summary>
public static class Leatherwork
{
    public const float BeltHeight = 0.165f;
    private const int Around = 44;

    /// <summary>A strap round the waist with a buckle in front and its end hanging down beside it.</summary>
    public static MeshPart Belt(Dresser dresser, MeshPart cloth, bool pouch)
    {
        const float high = 0.034f, thick = 0.0042f;
        var ring = dresser.Gird(cloth, BeltHeight, high / 2, Around);
        var part = new MeshPart();
        (float Up, float Off)[] rows = [(-0.44f, -0.8f), (-0.5f, 0.5f), (-0.42f, 1), (0.42f, 1), (0.5f, 0.5f), (0.44f, -0.8f)];
        float along = 0;
        for (int c = 0; c <= Around; c++)
        {
            var p = ring[c % Around];
            if (c > 0) along += Vector3.Distance(p.At, ring[c - 1].At);
            foreach ((float up, float off) in rows)
                part.Add(new MeshPoint { At = p.At + Vector3.UnitY * up * high + p.Out * (off * thick + 0.0015f), Bind = p.Bind, Uv = new Vector2(up * high, along), Uv2 = new Vector2((0.5f - MathF.Abs(up)) * high, 1), Paint = Trims.Paint(Slot.Belt), Place = new Vector4(p.Home, 1) });
        }
        for (int c = 0; c < Around; c++)
            for (int k = 0; k + 1 < rows.Length; k++)
                part.Quad(c * rows.Length + k, (c + 1) * rows.Length + k, (c + 1) * rows.Length + k + 1, c * rows.Length + k + 1);
        part.SetNormals();
        Buckle(part, ring[0], high, thick);
        End(part, ring[1], high * 0.86f, thick);
        if (pouch) Pouch(part, ring[Around - 8], high);
        return part;
    }

    /// <summary>Holds a cloak at the throat: two discs and a cord between them.</summary>
    public static void Clasp(MeshPart part, SewnCloth cloth)
    {
        SewnCloth.Point End(int side) => cloth.Points.Where(p => p.Part == ClothPart.Plain && p.At.X * side > 0).OrderByDescending(p => p.At.Z + 1.2f * p.At.Y - 1.5f * Math.Abs(p.At.X) - 4 * p.Edge).First();
        SewnCloth.Point left = End(1), right = End(-1);
        Vector3 front = Vector3.Normalize(left.Out + right.Out + Vector3.UnitZ * 2);
        foreach (SewnCloth.Point p in new[] { left, right })
            Bar(part, p.At + front * 0.004f, p.At + front * 0.008f, Vector3.UnitY, 0.013f, p.Home, p.Bind, true);
        Bar(part, left.At + front * 0.006f, right.At + front * 0.006f, front, 0.0025f, left.Home, left.Bind);
    }

    private static void Buckle(MeshPart part, (Vector3 At, Vector3 Out, Vector3 Home, Bind Bind) at, float high, float thick)
    {
        float w = 0.018f, h = high * 0.60f, bar = 0.0026f;
        Vector3 o = at.At + at.Out * (thick + 0.004f), x = Vector3.UnitX, y = Vector3.UnitY;
        Vector3[] corner = [o - x * w - y * h, o + x * w - y * h, o + x * w + y * h, o - x * w + y * h];
        for (int k = 0; k < 4; k++) Bar(part, corner[k], corner[(k + 1) % 4], at.Out, bar, at.Home, at.Bind);
        Bar(part, o - x * w * 0.4f, o + x * w + at.Out * 0.002f, at.Out, bar * 0.7f, at.Home, at.Bind);
    }

    /// <summary>A round metal bar.</summary>
    private static void Bar(MeshPart part, Vector3 a, Vector3 b, Vector3 front, float r, Vector3 home, Bind bind, bool capped = false)
    {
        Vector3 way = Vector3.Normalize(b - a), aside = Vector3.Normalize(Vector3.Cross(way, front));
        int first = part.Points.Count;
        foreach (Vector3 end in new[] { a - way * (capped ? 0 : r * 0.7f), b + way * (capped ? 0 : r * 0.7f) })
            for (int s = 0; s < 6; s++)
            {
                Vector3 ray = aside * MathF.Cos(s * MathF.Tau / 6) + front * MathF.Sin(s * MathF.Tau / 6);
                part.Add(new MeshPoint { At = end + ray * r, Normal = ray, Bind = bind, Uv = new Vector2(3, 3), Uv2 = new Vector2(1, 1), Paint = Trims.Paint(Slot.Button), Place = new Vector4(home, 1) });
            }
        for (int s = 0; s < 6; s++) part.Quad(first + s, first + (s + 1) % 6, first + 6 + (s + 1) % 6, first + 6 + s);
        if (!capped) return;
        for (int s = 0; s < 6; s++) part.Add(part.Points[first + 6 + s] with { Normal = way });
        for (int s = 1; s < 5; s++) part.Triangle(first + 12, first + 12 + s, first + 13 + s);
    }

    /// <summary>The end of the strap, tucked behind the belt and hanging a little out.</summary>
    private static void End(MeshPart part, (Vector3 At, Vector3 Out, Vector3 Home, Bind Bind) at, float wide, float thick)
    {
        const int steps = 7;
        const float down = 0.15f;
        int first = part.Points.Count;
        Vector3 x = Vector3.Normalize(Vector3.Cross(Vector3.UnitY, at.Out));
        for (int side = 0; side < 2; side++)
            for (int s = 0; s < steps; s++)
            {
                float t = s / (steps - 1f), half = wide / 2 * (s == steps - 1 ? 0.55f : 1);
                Vector3 middle = at.At - Vector3.UnitY * down * t + x * 0.012f * t + at.Out * (thick * (1 + 0.5f * side) + 0.0045f + 0.008f * MathF.Sin(t * MathF.PI * 0.8f));
                foreach (int k in new[] { -1, 1 })
                    part.Add(new MeshPoint { At = middle + x * half * k, Normal = at.Out * (side == 1 ? 1 : -1), Bind = at.Bind, Uv = new Vector2(half * k, down * t), Uv2 = new Vector2(k * k * 0.004f, 1), Paint = Trims.Paint(Slot.Belt), Place = new Vector4(at.Home, 1) });
            }
        for (int s = 0; s + 1 < steps; s++)
        {
            int back = first + 2 * s, front = back + 2 * steps;
            part.Quad(front + 2, front + 3, front + 1, front);
            part.Quad(back, back + 1, back + 3, back + 2);
            part.Quad(front + 1, front + 3, back + 3, back + 1);
            part.Quad(front + 2, front, back, back + 2);
        }
    }

    /// <summary>A soft bag with a flap and a button, on two loops at the hip.</summary>
    private static void Pouch(MeshPart part, (Vector3 At, Vector3 Out, Vector3 Home, Bind Bind) at, float high)
    {
        Vector3 up = Vector3.UnitY, x = Vector3.Normalize(Vector3.Cross(up, at.Out)), top = at.At + at.Out * 0.007f + up * high * 0.55f;
        const int sides = 16;
        // height, half width, depth; the bag is fullest low down
        (float Down, float Wide, float Deep)[] bag = [(0.000f, 0.046f, 0.010f), (0.020f, 0.050f, 0.024f), (0.050f, 0.054f, 0.034f), (0.082f, 0.056f, 0.040f), (0.108f, 0.050f, 0.034f), (0.122f, 0.036f, 0.020f), (0.126f, 0.004f, 0.004f)];
        Shell(bag, 1, 0);
        (float, float, float)[] flap = [(-0.003f, 0.030f, 0.004f), (-0.004f, 0.049f, 0.013f), (0.018f, 0.0525f, 0.028f), (0.046f, 0.0555f, 0.0370f), (0.064f, 0.050f, 0.0405f), (0.074f, 0.032f, 0.0415f), (0.073f, 0.030f, 0.036f)];
        Shell(flap, 0.5f, 0.25f);
        Vector3 pin = top - up * 0.058f + at.Out * 0.0425f;
        int first = part.Points.Count;
        for (int ring = 0; ring < 3; ring++)
            for (int s = 0; s < 8; s++)
            {
                Vector3 ray = x * MathF.Cos(s * MathF.Tau / 8) + up * MathF.Sin(s * MathF.Tau / 8);
                part.Add(new MeshPoint { At = pin + ray * 0.007f * (1 - ring * 0.5f) + at.Out * 0.0035f * MathF.Sin(ring * 0.8f), Normal = Vector3.Normalize(ray * (1 - ring * 0.45f) + at.Out * (0.3f + ring)), Bind = at.Bind, Uv = new Vector2(3, 3), Uv2 = new Vector2(1, 1), Paint = Trims.Paint(Slot.Button), Place = new Vector4(at.Home, 1) });
            }
        for (int ring = 0; ring < 2; ring++)
            for (int s = 0; s < 8; s++) part.Quad(first + ring * 8 + s, first + ring * 8 + (s + 1) % 8, first + (ring + 1) * 8 + (s + 1) % 8, first + (ring + 1) * 8 + s);

        void Shell((float Down, float Wide, float Deep)[] rows, float round, float shift)
        {
            int start = part.Points.Count;
            var own = new List<int>();
            foreach ((float down, float wide, float deep) in rows)
                for (int s = 0; s <= sides; s++)
                {
                    float a = (s / (float)sides - 0.5f) * MathF.PI;
                    // a rounded box: flat at the back, where it lies on the hip
                    float side = MathF.Sign(MathF.Sin(a)) * MathF.Pow(MathF.Abs(MathF.Sin(a)), 0.75f), out_ = MathF.Pow(MathF.Max(0, MathF.Cos(a)), 0.42f);
                    part.Add(new MeshPoint { At = top - up * down + x * side * wide + at.Out * (out_ * deep - 0.004f), Bind = at.Bind, Uv = new Vector2(side * wide + shift, down), Uv2 = new Vector2(round < 1 ? Math.Max(0, 0.074f - down) * 0.4f + 0.001f : 0.03f, 1), Paint = Trims.Paint(Slot.Belt), Place = new Vector4(at.Home, 1) });
                }
            for (int k = 0; k + 1 < rows.Length; k++)
                for (int s = 0; s < sides; s++)
                {
                    int a = start + k * (sides + 1) + s, b = a + sides + 1;
                    own.AddRange([a, b, b + 1, a, b + 1, a + 1]);
                }
            Vector3[] normals = MeshPart.Normals(part.Points.Count, i => part.Points[i].At, own);
            for (int i = start; i < part.Points.Count; i++) part.Points[i] = part.Points[i] with { Normal = normals[i] };
            part.Triangles.AddRange(own);
        }
    }
}
