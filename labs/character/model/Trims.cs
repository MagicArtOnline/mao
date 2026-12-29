using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>What is added to a garment after it was put on: turned edges, collars, buttons, belts.</summary>
public static class Trims
{
    /// <summary>What the cloth material reads from the point colour: the slot, second colour, inside of the cloth.</summary>
    public static Vector4 Paint(Slot slot, float second = 0, float inside = 0) => new(((int)slot + 0.5f) / 8f, second, inside, 1);

    /// <summary>What a part of a garment is made of: soles and laces differ from the leather between them.</summary>
    private static Slot Made(Slot slot, byte part) => part switch { ClothPart.Sole => Slot.Sole, ClothPart.Cord => Slot.Belt, _ => slot };

    public static MeshPart Surface(SewnCloth cloth, Slot slot)
    {
        var part = new MeshPart();
        foreach (SewnCloth.Point p in cloth.Points)
            part.Add(new MeshPoint { At = p.At, Normal = p.Out, Bind = p.Bind, Uv = p.Sheeted, Uv2 = new Vector2(p.Edge, p.Seam), Paint = Paint(Made(slot, p.Part)), Place = new Vector4(p.Home, 1) });
        part.Triangles.AddRange(cloth.Triangles);
        return part;
    }

    /// <summary>Turns an open edge over into the garment, so that it has a rounded, thick border and a dark inside.</summary>
    public static void Turn(MeshPart part, SewnCloth cloth, List<int> chain, bool closed, Slot slot, float thick)
    {
        (float Deep, float Back, float Dark)[] rows = [(0, 0, 0), (0.30f, -0.42f, 0), (0.85f, -0.30f, 0.15f), (1.1f, 0.6f, 0.45f), (1.2f, 5, 1)];
        int first = part.Points.Count, n = chain.Count;
        for (int c = 0; c < n; c++)
        {
            SewnCloth.Point p = cloth.Points[chain[c]];
            Vector3 along = cloth.Points[chain[closed ? (c + 1) % n : Math.Min(c + 1, n - 1)]].At - cloth.Points[chain[closed ? (c + n - 1) % n : Math.Max(c - 1, 0)]].At;
            Vector3 cross = Vector3.Cross(p.Out, along), inward = cross.LengthSquared() > 1e-14f ? Vector3.Normalize(cross) : Vector3.UnitY;
            for (int k = 0; k < rows.Length; k++)
            {
                (float deep, float back, float dark) = rows[k];
                Vector3 normal = k switch { 0 => p.Out, 1 => p.Out * 0.4f - inward, 2 => -p.Out * 0.5f - inward, _ => -p.Out };
                part.Add(new MeshPoint
                {
                    At = p.At - p.Out * thick * deep + inward * thick * back, Bind = p.Bind, Uv = p.Sheeted, Uv2 = new Vector2(0.0005f, 1),
                    Normal = Vector3.Normalize(normal), Paint = Paint(slot, 0, dark), Place = new Vector4(p.Home, 1),
                });
            }
        }
        for (int c = 0; c + (closed ? 0 : 1) < n; c++)
            for (int k = 0; k + 1 < rows.Length; k++)
            {
                int d = (c + 1) % n, a = first + c * rows.Length + k, b = first + d * rows.Length + k;
                part.Quad(b, a, a + 1, b + 1);
            }
    }

    /// <summary>Height, distance outwards, and how much of the front point each row of a collar takes.</summary>
    private static (float Up, float Off, float Point)[] Rows(int kind) => kind switch
    {
        0 => [(0, 0.0008f, 0), (0.004f, 0.0030f, 0), (0.010f, 0.0022f, 0), (0.013f, -0.0005f, 0), (0.010f, -0.0035f, 0)],
        1 => [(0, 0.001f, 0), (0.012f, 0.002f, 0), (0.028f, 0.0015f, 0), (0.0305f, -0.0005f, 0), (0.028f, -0.003f, 0), (0.008f, -0.003f, 0)],
        2 => [(0, 0.001f, 0), (0.020f, 0.003f, 0), (0.042f, 0.004f, 0), (0.062f, 0.006f, 0), (0.0650f, 0.003f, 0), (0.060f, 0.0002f, 0), (0.020f, -0.002f, 0)],
        _ => [(0.004f, -0.002f, 0), (0.024f, 0.000f, 0), (0.035f, 0.002f, 0), (0.0385f, 0.006f, 0), (0.034f, 0.011f, 0.05f), (0.018f, 0.018f, 0.35f), (0.000f, 0.024f, 0.75f), (-0.014f, 0.028f, 1), (-0.0165f, 0.0262f, 1.02f), (-0.012f, 0.0225f, 0.95f)],
    };

    /// <summary>Raises a collar from the neck opening: rib, band, high or folded down. It leans in until it lies on the neck.</summary>
    public static void Collar(MeshPart part, SewnCloth cloth, List<int> chain, Slot slot, int kind, int neckBone, bool openFront, Neck neck)
    {
        List<SewnCloth.Point> ring = [.. chain.Select(i => cloth.Points[i]).Where(p => p.Home.Y > 0.44f && Math.Abs(p.Home.X) < 0.12f)];
        if (ring.Count < 8) return;
        ring = [.. ring.OrderBy(p => (neck.Turn(p.At) + MathF.Tau) % MathF.Tau)];
        ring = Finer(ring, !openFront);
        // a shirt's band meets in front, and only the fall of a folded collar is parted
        if (!openFront) ring.Add(ring[0]);
        int whole = openFront ? 99 : kind == 3 ? 4 : 99;
        (float Up, float Off, float Point)[] rows = Rows(kind);
        float grow = slot == Slot.Coat ? 1.3f : 1, room = slot == Slot.Coat ? 0.012f : 0.0045f, along = 0;
        int first = part.Points.Count, wide = rows.Length;
        for (int c = 0; c < ring.Count; c++)
        {
            SewnCloth.Point p = ring[c];
            if (c > 0) along += Vector3.Distance(p.At, ring[c - 1].At);
            float turn = neck.Turn(p.At), front = FaceMap.Smooth(1.3f, 0.12f, MathF.Abs(turn));
            // the corner at the front is cut round
            float end = openFront ? FaceMap.Smooth(0.02f, 0.22f, MathF.Abs(turn)) : 1;
            foreach ((float up, float off, float tip) in rows)
            {
                float lift = up * grow * (kind is 1 or 2 ? 0.55f + 0.45f * end : 1);
                Vector3 at = neck.Beside(p.At, lift, off * grow, room);
                Vector3 outward = neck.Way(turn);
                at += (Vector3.UnitY * -0.024f + outward * 0.010f) * tip * front * grow;
                // the two ends of a folded collar part in front
                at.X += Math.Sign(p.At.X) * tip * 0.012f * FaceMap.Smooth(0.5f, 0.05f, MathF.Abs(turn));
                part.Add(new MeshPoint
                {
                    At = at, Bind = Bind.Mix(p.Bind, Bind.One(neckBone), Math.Clamp(lift * 9, 0, 0.55f)), Uv = new Vector2(along, up),
                    Uv2 = new Vector2(Math.Min(0.02f, MathF.Abs(up - rows[^3].Up) + 0.001f), 1), Paint = Paint(slot, 0.6f), Place = new Vector4(p.Home, 1),
                });
            }
        }
        var own = new List<int>();
        for (int c = 0; c + 1 < ring.Count; c++)
            for (int k = 0; k + 1 < wide; k++)
            {
                if (c == ring.Count - 2 && k >= whole) continue;
                int a = first + c * wide + k, b = a + wide;
                // the fall of a folded collar shows its other side
                if (kind == 3) (a, b) = (b, a);
                if (Vector3.Distance(part.Points[a].At, part.Points[b].At) < 0.06f) own.AddRange([a, b, b + 1, a, b + 1, a + 1]);
            }
        SetOwn(part, first, own);
    }

    /// <summary>The ring with a point between every two, on a smooth curve: a collar shows its corners more than the cloth below it.</summary>
    private static List<SewnCloth.Point> Finer(List<SewnCloth.Point> ring, bool closed)
    {
        int n = ring.Count;
        var fine = new List<SewnCloth.Point>();
        for (int c = 0; c < n; c++)
        {
            fine.Add(ring[c]);
            if (c == n - 1 && !closed) break;
            SewnCloth.Point a = ring[c], b = ring[(c + 1) % n];
            Vector3 before = ring[closed ? (c + n - 1) % n : Math.Max(c - 1, 0)].At, after = ring[closed ? (c + 2) % n : Math.Min(c + 2, n - 1)].At;
            Vector3 at = 0.5625f * (a.At + b.At) - 0.0625f * (before + after);
            fine.Add(a with { At = at, Home = 0.5f * (a.Home + b.Home), Bind = Bind.Mix(a.Bind, b.Bind, 0.5f) });
        }
        return fine;
    }

    /// <summary>Adds triangles whose points belong only to them, with their own normals.</summary>
    private static void SetOwn(MeshPart part, int first, List<int> own)
    {
        Vector3[] normals = MeshPart.Normals(part.Points.Count, i => part.Points[i].At, own);
        for (int i = first; i < part.Points.Count; i++) part.Points[i] = part.Points[i] with { Normal = normals[i] };
        part.Triangles.AddRange(own);
    }

    /// <summary>A round button lying on the cloth nearest to a place of the average body.</summary>
    public static void Button(MeshPart part, SewnCloth cloth, Vector3 home, float size, Slot slot = Slot.Button)
    {
        SewnCloth.Point at = cloth.Points.MinBy(p => Vector3.DistanceSquared(p.Home, home) + (p.Out.Z < 0 ? 1 : 0));
        if (Vector3.Distance(at.Home, home) > 0.03f) return;
        const int sides = 10;
        Vector3 right = Vector3.Normalize(Vector3.Cross(Vector3.UnitY, at.Out)), up = Vector3.Cross(at.Out, right);
        // moved from the nearest point of the cloth to the wanted place, along the cloth
        Vector3 centre = at.At + at.Out * 0.0015f + right * (home.X - at.Home.X) + up * (home.Y - at.Home.Y);
        int first = part.Points.Count;
        foreach ((float r, float h, float slope) in new[] { (1f, 0f, 1f), (0.95f, 0.32f, 0.7f), (0.74f, 0.42f, 0.1f), (0f, 0.26f, 0f) })
            for (int s = 0; s < sides; s++)
            {
                float a = s * MathF.Tau / sides;
                Vector3 ray = right * MathF.Cos(a) + up * MathF.Sin(a);
                part.Add(new MeshPoint { At = centre + ray * r * size + at.Out * h * size, Normal = Vector3.Normalize(ray * slope + at.Out * (1 - slope * 0.6f)), Bind = at.Bind, Uv = new Vector2(MathF.Cos(a), MathF.Sin(a)) * r, Uv2 = new Vector2(1, 1), Paint = Paint(slot), Place = new Vector4(at.Home, 1) });
            }
        for (int ring = 0; ring < 3; ring++)
            for (int s = 0; s < sides; s++)
                part.Quad(first + ring * sides + s, first + ring * sides + (s + 1) % sides, first + (ring + 1) * sides + (s + 1) % sides, first + (ring + 1) * sides + s);
    }
}
