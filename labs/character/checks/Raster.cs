using System.Numerics;
using MAO.CharacterLab.Model;

/// <summary>Draws a posed character from eight sides without an engine and counts what must not be seen.</summary>
internal static class Raster
{
    private const int Wide = 200, High = 260;
    private const float Cell = 0.0082f;

    /// <summary>Pixels of skin that a garment should cover, and pixels where the body is but nothing is drawn.</summary>
    public static (int Skin, int Layers, int Holes, string Where) Look(BodyData body, CharacterMeshes made, Pose pose, MeshPart bare)
    {
        Vector3[] places = pose.Places();
        Vector3[] Moved(MeshPart part) => [.. part.Points.Select(p => pose.Move(p, places))];
        Vector3[] skin = Moved(made.Skin), cloth = Moved(made.Cloth), whole = Moved(bare);
        bool[] covered = [.. made.Skin.Points.Select(p => made.Outfit.Any(g => g.Covers(new(p.Place.X, p.Place.Y, p.Place.Z))))];
        // the parts of a garment that a later one covers
        bool[] under = [.. made.Cloth.Points.Select(p => made.Outfit.Any(g => g.Slot is Slot.Shirt or Slot.Coat && (int)(p.Paint.X * 8) < (int)g.Slot && g.Covers(new(p.Place.X, p.Place.Y, p.Place.Z))))];
        int layers = 0, seen = 0, holes = 0;
        var where = new Dictionary<string, int>();
        for (int side = 0; side < 8; side++)
        {
            float a = side * MathF.PI / 4;
            var right = new Vector3(MathF.Cos(a), 0, -MathF.Sin(a));
            var towards = new Vector3(MathF.Sin(a), 0, MathF.Cos(a));
            var depth = new float[Wide * High];
            var kind = new int[Wide * High];
            Array.Fill(depth, -9);
            Draw(skin, made.Skin.Triangles, right, towards, depth, kind, t => covered[t.A] && covered[t.B] && covered[t.C] ? 100 + t.A : 1);
            Draw(cloth, made.Cloth.Triangles, right, towards, depth, kind, t => under[t.A] && under[t.B] && under[t.C] ? -100 - t.A : 2);
            foreach (int k in kind)
                if (k <= -100)
                {
                    layers++;
                    Vector4 at = made.Cloth.Points[-k - 100].Place;
                    string key = $"layer({at.X:0.0},{at.Y:0.0},{at.Z:0.0})";
                    where[key] = where.GetValueOrDefault(key) + 1;
                }
                else if (k >= 100)
                {
                    seen++;
                    Vector4 at = made.Skin.Points[k - 100].Place;
                    string key = $"({at.X:0.0},{at.Y:0.0},{at.Z:0.0})";
                    where[key] = where.GetValueOrDefault(key) + 1;
                }
            var bareDepth = new float[Wide * High];
            var bareKind = new int[Wide * High];
            Array.Fill(bareDepth, -9);
            Draw(whole, bare.Triangles, right, towards, bareDepth, bareKind, t => 1 + t.A);
            for (int i = 0; i < kind.Length; i++) 
                if (kind[i] == 0 && Inside(bareKind, i))
                {
                    holes++;
                    Vector4 at = bare.Points[bareKind[i] - 1].Place;
                    string key = $"hole({at.X:0.00},{at.Y:0.00},{at.Z:0.00} from {side * 45})";
                    where[key] = where.GetValueOrDefault(key) + 1;
                }
        }
        return (seen, layers, holes, string.Join(" ", where.OrderByDescending(p => p.Value).Take(3).Select(p => $"{p.Key}x{p.Value}")));
    }

    /// <summary>In the body and not on its outline, where a tight garment may lie a few millimetres further in.</summary>
    private static bool Inside(int[] kind, int i)
    {
        for (int y = -1; y <= 1; y++)
            for (int x = -1; x <= 1; x++)
                if (i + y * Wide + x is var at && (at < 0 || at >= kind.Length || kind[at] == 0)) return false;
        return true;
    }

    private static void Draw(Vector3[] at, List<int> triangles, Vector3 right, Vector3 towards, float[] depth, int[] kind, Func<(int A, int B, int C), int> what)
    {
        for (int t = 0; t < triangles.Count; t += 3)
        {
            (int a, int b, int c) = (triangles[t], triangles[t + 1], triangles[t + 2]);
            (float ax, float ay) = Flat(at[a], right);
            (float bx, float by) = Flat(at[b], right);
            (float cx, float cy) = Flat(at[c], right);
            float area = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay);
            if (Math.Abs(area) < 1e-6f) continue;
            int x0 = Math.Max(0, (int)MathF.Ceiling(Math.Min(ax, Math.Min(bx, cx)))), x1 = Math.Min(Wide - 1, (int)Math.Max(ax, Math.Max(bx, cx)));
            int y0 = Math.Max(0, (int)MathF.Ceiling(Math.Min(ay, Math.Min(by, cy)))), y1 = Math.Min(High - 1, (int)Math.Max(ay, Math.Max(by, cy)));
            if (x0 > x1 || y0 > y1) continue;
            float da = Vector3.Dot(at[a], towards), db = Vector3.Dot(at[b], towards), dc = Vector3.Dot(at[c], towards);
            int name = what((a, b, c));
            for (int y = y0; y <= y1; y++)
                for (int x = x0; x <= x1; x++)
                {
                    float u = ((x - ax) * (cy - ay) - (cx - ax) * (y - ay)) / area, v = ((bx - ax) * (y - ay) - (x - ax) * (by - ay)) / area;
                    if (u < 0 || v < 0 || u + v > 1) continue;
                    float d = da + u * (db - da) + v * (dc - da);
                    int i = y * Wide + x;
                    if (d > depth[i]) { depth[i] = d; kind[i] = name; }
                }
        }
    }

    private static (float X, float Y) Flat(Vector3 p, Vector3 right) => (Vector3.Dot(p, right) / Cell + Wide / 2f, p.Y / Cell + 8);
}
