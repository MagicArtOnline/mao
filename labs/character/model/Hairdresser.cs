using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>
/// Hair as designed shapes, one surface for the whole head. Three ways: thin layers lifted off the scalp (cropped and coily
/// hair, beard), flat tapered locks that lie over each other (straight and wavy hair), and round cords (locs).
/// </summary>
public sealed class Hairdresser
{
    /// <summary>What the hair material reads from Paint.y.</summary>
    private const float Fine = 0.1f, Coil = 0.35f, Lock = 0.6f, Cord = 0.85f;
    private const int Turns = 48, Rows = 40;

    private readonly BodyData _body;
    private readonly int[] _scalp, _jaw;
    private readonly Vector3[] _roots;
    private readonly (int A, int B, int C, float U, float V)[] _rootPlace;

    public Hairdresser(BodyData body)
    {
        _body = body;
        bool Ear(int i) => body.Paint[4 * i + 2] > 70;
        int[] Where(Func<Vector3, bool> keep) => [.. body.SkinTriangles.Chunk(3).Where(t => t.Any(i => keep(body.Reference[i])) && !t.Any(Ear)).SelectMany(t => t)];
        _scalp = Where(p => p.Y > 0.60f && Math.Abs(p.X) < 0.11f && FaceMap.Scalp(p) > 0);
        _jaw = Where(p => FaceMap.Beard(p) > 0.02f);
        (_roots, _rootPlace) = Spread(0.0085f);
    }

    /// <summary>Points spread evenly over the scalp, always the same ones, so a style looks the same everywhere.</summary>
    private (Vector3[], (int, int, int, float, float)[]) Spread(float apart)
    {
        var random = new Random(4711);
        var at = new List<Vector3>();
        var place = new List<(int, int, int, float, float)>();
        float[] sum = new float[_scalp.Length / 3];
        float total = 0;
        for (int t = 0; t < sum.Length; t++)
        {
            Vector3 a = _body.Reference[_scalp[3 * t]], b = _body.Reference[_scalp[3 * t + 1]], c = _body.Reference[_scalp[3 * t + 2]];
            sum[t] = total += Vector3.Cross(b - a, c - a).Length();
        }
        for (int tries = 0; tries < 9000; tries++)
        {
            int t = Math.Abs(Array.BinarySearch(sum, random.NextSingle() * total));
            t = Math.Min(t, sum.Length - 1);
            float u = random.NextSingle(), v = random.NextSingle();
            if (u + v > 1) (u, v) = (1 - u, 1 - v);
            (int a, int b, int c) = (_scalp[3 * t], _scalp[3 * t + 1], _scalp[3 * t + 2]);
            Vector3 p = Vector3.Lerp(_body.Reference[a], _body.Reference[b], u) + v * (_body.Reference[c] - _body.Reference[a]);
            if (FaceMap.Scalp(p) < 0.002f || at.Any(q => Vector3.DistanceSquared(p, q) < apart * apart)) continue;
            at.Add(p);
            place.Add((a, b, c, u, v));
        }
        return ([.. at], [.. place]);
    }

    public MeshPart Dress(ShapedBody shaped, MeshPart cloth, CharacterRecord r)
    {
        var part = new MeshPart();
        float length = r.Unit("hair_length"), volume = r.Unit("hair_volume");
        var head = new HeadMap(_body, shaped, _scalp, cloth);
        switch (r["hair"])
        {
            case 1: Layers(part, shaped, head, _scalp, FaceMap.Scalp, 0.003f + 0.010f * length, 9, Fine, 1); break;
            case 2: SidePart(part, shaped, head, length, volume); break;
            case 3: Loose(part, shaped, head, length, volume); break;
            case 4: TiedBack(part, shaped, head, length, volume); break;
            case 5: Layers(part, shaped, head, _scalp, FaceMap.Scalp, 0.030f + 0.050f * length, 12, Coil, 0.7f + 0.6f * volume); break;
            case 6: Layers(part, shaped, head, _scalp, FaceMap.Scalp, 0.008f + 0.016f * length, 9, Coil, 0.8f); break;
            case 7: Locs(part, shaped, head, length, volume); break;
        }
        if (r["beard"] == 2) Layers(part, shaped, head, _jaw, p => (FaceMap.Beard(p) - 0.3f) * 0.02f, 0.0065f, 7, r["hair"] is 5 or 6 or 7 ? Coil : Fine, 1);
        return part;
    }

    // --- layers ------------------------------------------------------------------------------------------------------

    private void Layers(MeshPart part, ShapedBody shaped, HeadMap head, int[] triangles, Func<Vector3, float> field, float height, int layers, float kind, float round)
    {
        var patch = new ClothMesh();
        var index = new Dictionary<int, int>();
        Vector3[] normals = head.Normals;
        foreach (int i in triangles)
        {
            if (!index.TryGetValue(i, out int at))
            {
                index[i] = at = patch.Points.Count;
                patch.Points.Add(new ClothMesh.Point { Home = _body.Reference[i], Skin = shaped.Points[i], At = shaped.Points[i], Out = normals[i], Bind = BodyMeshes.BindOf(_body, i), Edge = 1 });
            }
            patch.Triangles.Add(at);
        }
        patch = patch.Cut(field);
        bool big = height > 0.028f;
        for (int layer = 0; layer < layers; layer++)
        {
            float h = (layer + 0.4f) / (layers - 0.6f);
            if (big) h = 0.35f + 0.65f * h;
            int first = part.Points.Count;
            foreach (ClothMesh.Point p in patch.Points)
            {
                Vector3 away = Vector3.Normalize(p.At - head.Centre), dir = Vector3.Normalize(Vector3.Lerp(p.Out, away, big ? 0.75f : 0.15f));
                float grow = FaceMap.Smooth(-0.002f, big ? 0.045f : 0.018f, p.Edge), lift = height * h * (0.25f + 0.75f * grow);
                if (big) lift *= round * (1 + 0.10f * MathF.Sin(p.Home.X * 71 + 1) * MathF.Sin(p.Home.Y * 63) * MathF.Sin(p.Home.Z * 67 + 2)) * (0.86f + 0.24f * FaceMap.Smooth(0.70f, 0.80f, p.Home.Y));
                Vector3 comb = kind == Fine && triangles == _scalp ? Comb(p.Home) * lift * 0.9f : kind == Fine ? -Vector3.UnitY * lift * 0.7f : default;
                part.Add(new MeshPoint
                {
                    At = p.At + dir * (lift + 0.0004f) + comb, Normal = Vector3.Normalize(Vector3.Lerp(p.Out, away, big ? 0.7f : 0)), Bind = p.Bind,
                    Uv = new Vector2(p.Edge, h), Uv2 = new Vector2(lift, h), Paint = new Vector4(0.5f, kind, h, 1), Place = new Vector4(p.Home, height),
                });
            }
            foreach (int t in patch.Triangles) part.Triangles.Add(first + t);
        }
    }

    /// <summary>Which way short hair lies: forward on top, down at the sides and back, turning round the crown.</summary>
    private static Vector3 Comb(Vector3 p)
    {
        float top = FaceMap.Smooth(0.79f, 0.83f, p.Y), back = FaceMap.Smooth(0.03f, -0.02f, p.Z);
        return Vector3.Normalize(new Vector3(0.25f * top, -0.9f + 0.6f * top * (1 - back), 0.9f * top * (1 - back) - 0.15f));
    }

    // --- locks -------------------------------------------------------------------------------------------------------

    private readonly record struct Style(float Width, float Tip, float Ridge, int Steps, float Kind, float Wave, float Hold = 0);

    /// <summary>Grows one lock from a root. "Wish" gives the direction at a place, "clear" how far it lies off the head,
    /// and Style.Hold how strongly it is kept down on it.</summary>
    private void Grow(MeshPart part, HeadMap head, int root, float length, in Style style, float clear, Func<Vector3, float, Vector3> wish)
    {
        (int a, int b, int c, float u, float v) = _rootPlace[root];
        Vector3 Blend(Func<int, Vector3> at) => Vector3.Lerp(at(a), at(b), u) + v * (at(c) - at(a));
        Vector3 p = Blend(i => head.Points[i]), n = Vector3.Normalize(Blend(i => head.Normals[i]));
        float seed = Hash(root, 1), step = length / style.Steps;
        Vector3 dir = Vector3.Normalize(wish(p, 0) + n * 0.35f);
        var path = new Vector3[style.Steps + 1];
        path[0] = p + n * 0.0005f;
        for (int k = 1; k <= style.Steps; k++)
        {
            float t = k / (float)style.Steps;
            Vector3 want = wish(p, t);
            if (want == default) want = dir;
            dir = Vector3.Normalize(Vector3.Lerp(dir, Vector3.Normalize(want), 0.55f));
            float off = clear * FaceMap.Smooth(0, 0.35f, t) + 0.002f;
            p = head.Push(head.Settle(p + dir * step, off, style.Hold * (1 - 0.6f * t)), off);
            Vector3 moved = p - path[k - 1];
            if (moved.LengthSquared() > 1e-10f) dir = Vector3.Normalize(moved);
            path[k] = p;
        }
        Ribbon(part, head, path, style, seed, _roots[root]);
    }

    private void Ribbon(MeshPart part, HeadMap head, Vector3[] path, in Style style, float seed, Vector3 home)
    {
        int first = part.Points.Count, n = path.Length, across = style.Kind == Cord ? 6 : 3;
        float along = 0;
        for (int k = 0; k < n; k++)
        {
            float t = k / (n - 1f);
            Vector3 way = Vector3.Normalize(path[Math.Min(k + 1, n - 1)] - path[Math.Max(k - 1, 0)]), outward = head.Outward(path[k]);
            Vector3 side = Vector3.Cross(way, outward);
            side = side.LengthSquared() < 1e-6f ? Vector3.UnitX : Vector3.Normalize(side);
            Vector3 up = Vector3.Cross(side, way);
            if (k > 0) along += Vector3.Distance(path[k], path[k - 1]);
            float width = style.Width * (style.Kind == Cord ? 1 - 0.35f * t * t : FaceMap.Smooth(-0.35f, 0.18f, t) * (1 - (1 - style.Tip) * t * t));
            Vector3 centre = path[k] + side * MathF.Sin(along * 62 + seed * 6.3f) * style.Wave * t;
            Bind bind = head.BindAt(centre);
            for (int s = 0; s < across; s++)
            {
                float w = s / (across - 1f), x = 2 * w - 1;
                Vector3 at, normal;
                if (style.Kind == Cord)
                {
                    float angle = w * MathF.Tau;
                    normal = side * MathF.Cos(angle) + up * MathF.Sin(angle);
                    at = centre + normal * width * 0.5f * (1 + 0.10f * MathF.Sin(along * 300 + seed * 9));
                }
                else
                {
                    // a flat arch: its edges bend towards the head and slip under the next lock
                    float rise = 1 - x * x;
                    at = centre + side * x * width * 0.5f + up * (rise - 0.5f) * width * style.Ridge;
                    normal = Vector3.Normalize(up + side * x * 1.5f * style.Ridge * 2);
                }
                part.Add(new MeshPoint { At = at, Normal = normal, Bind = bind, Uv = new Vector2(w, t), Uv2 = new Vector2(along, seed), Paint = new Vector4(seed, style.Kind, t, 1), Place = new Vector4(home, width) });
            }
        }
        for (int k = 0; k + 1 < n; k++)
            for (int s = 0; s + 1 < across; s++)
            {
                int i = first + k * across + s;
                part.Quad(i, i + 1, i + across + 1, i + across);
            }
    }

    private static float Hash(int i, int k)
    {
        uint h = (uint)i * 374761393u + (uint)k * 668265263u;
        h = (h ^ (h >> 13)) * 1274126177u;
        return ((h ^ (h >> 16)) & 0xFFFF) / 65535f;
    }

    /// <summary>A thin even layer under locks, so that no scalp shines through.</summary>
    private void Under(MeshPart part, ShapedBody shaped, HeadMap head, float height) => Layers(part, shaped, head, _scalp, FaceMap.Scalp, height, 3, Fine, 1);

    private void SidePart(MeshPart part, ShapedBody shaped, HeadMap head, float length, float volume)
    {
        Under(part, shaped, head, 0.005f);
        const float line = 0.030f;
        for (int i = 0; i < _roots.Length; i++)
        {
            Vector3 home = _roots[i];
            float h = Hash(i, 2), top = FaceMap.Smooth(0.775f, 0.812f, home.Y), front = FaceMap.Smooth(0.04f, 0.12f, home.Z);
            if (top < 0.25f && i % 4 == 0) continue;
            float away = home.X > line ? 1 : -1;
            float size = (0.020f + 0.012f * length) * (1 - top) + (0.045f + 0.060f * length) * top * (away > 0 ? 0.62f : 1);
            float lift = (0.004f + (0.004f + 0.014f * volume) * top * (0.55f + 0.45f * front)) * (0.7f + 0.6f * h);
            Grow(part, head, i, size * (0.85f + 0.3f * h), new Style(0.015f + 0.008f * top, 0.35f, 0.11f, top > 0.3f ? 7 : 4, Lock, 0.0012f, 0.8f), lift, (p, t) =>
            {
                // over the top away from the parting and a little back; at the sides down and back
                Vector3 over = new(away * (1 - 0.25f * front), -0.95f * t + 0.25f * front * (1 - t), -0.42f - 0.35f * front * t + (h - 0.5f) * 0.3f);
                Vector3 down = new(0, -1, -0.42f + (h - 0.5f) * 0.3f);
                return Vector3.Lerp(down, over, top);
            });
        }
    }

    private void Loose(MeshPart part, ShapedBody shaped, HeadMap head, float length, float volume)
    {
        Under(part, shaped, head, 0.005f);
        const float line = 0.010f;
        for (int i = 0; i < _roots.Length; i++)
        {
            Vector3 home = _roots[i];
            float h = Hash(i, 2), high = FaceMap.Smooth(0.70f, 0.845f, home.Y), front = FaceMap.Smooth(0.03f, 0.10f, home.Z);
            if (high < 0.45f && i % 3 == 0) continue;
            float away = home.X > line ? 1 : -1;
            // every lock ends near the same height, so the length is what is left from the root down to there
            float end = 0.655f - 0.075f * length, size = Math.Max(0.03f, home.Y - end + 0.045f * high) * (0.93f + 0.14f * h);
            float lift = 0.004f + (0.006f + 0.020f * volume) * (0.35f + 0.65f * high) * (0.7f + 0.6f * h);
            Grow(part, head, i, size, new Style(0.021f, 0.45f, 0.17f, 10, Lock, 0.0035f, 0.55f), lift, (p, t) =>
            {
                float fall = FaceMap.Smooth(0.05f, 0.42f, t);
                Vector3 over = new(away, 0.1f, -0.35f - 0.35f * front), down = new(-away * 0.16f * FaceMap.Smooth(0.45f, 0.8f, t), -1, -0.30f * front - 0.05f + (h - 0.5f) * 0.12f);
                return Vector3.Lerp(over, down, Math.Max(fall, 1 - high));
            });
        }
    }

    private void TiedBack(MeshPart part, ShapedBody shaped, HeadMap head, float length, float volume)
    {
        Under(part, shaped, head, 0.005f);
        Vector3 knot = head.Surface(new Vector3(0, 0.16f, -1), 0.014f);
        for (int i = 0; i < _roots.Length; i++)
        {
            Vector3 home = _roots[i], from = head.Surface(home - FaceMap.Skull, 0);
            float h = Hash(i, 2), way = Vector3.Distance(from, knot);
            if (way < 0.02f || (way < 0.07f && i % 2 == 0)) continue;
            float lift = 0.0035f + (0.003f + 0.012f * volume) * FaceMap.Smooth(0.02f, 0.12f, way) * (0.6f + 0.8f * h);
            Grow(part, head, i, way * 1.22f, new Style(0.016f, 0.55f, 0.16f, 8, Lock, 0.0006f, 0.7f), lift, (p, _) => Vector3.Distance(p, knot) < 0.012f ? default : knot - p);
        }
        // the band, then the tail
        var random = new Random(12);
        Vector3 back = head.Outward(knot), side = Vector3.Normalize(Vector3.Cross(Vector3.UnitY, back)), start = knot + back * 0.004f;
        int tails = 34;
        for (int i = 0; i < tails; i++)
        {
            float a = i * 2.39996f, ring = MathF.Sqrt((i + 0.5f) / tails), h = random.NextSingle(), size = (0.10f + 0.20f * length) * (0.80f + 0.3f * h);
            const int steps = 9;
            var path = new Vector3[steps + 1];
            for (int k = 0; k <= steps; k++)
            {
                float t = k / (float)steps, belly = MathF.Sin(MathF.Min(1, t * 1.15f) * MathF.PI * 0.86f + 0.12f), wide = ring * (0.007f + (0.012f + 0.016f * volume) * belly);
                float drop = size * (t - 0.18f * MathF.Sin(t * MathF.PI));
                Vector3 axis = start + back * (0.030f * MathF.Sin(MathF.Min(1, t * 2.2f) * MathF.PI / 2)) - Vector3.UnitY * drop;
                Vector3 p = axis + (side * MathF.Cos(a) + back * MathF.Sin(a) * 0.7f) * wide;
                path[k] = t < 0.25f ? p : head.Push(p, 0.004f + 0.006f * h);
            }
            Ribbon(part, head, path, new Style(0.019f, 0.25f, 0.18f, steps, Lock, 0.003f), h, new Vector3(0, 0.75f, -0.05f));
        }
    }

    private void Locs(MeshPart part, ShapedBody shaped, HeadMap head, float length, float volume)
    {
        Layers(part, shaped, head, _scalp, FaceMap.Scalp, 0.004f, 3, Coil, 1);
        for (int i = 0; i < _roots.Length; i++)
        {
            Vector3 home = _roots[i];
            // the roots are sorted by chance, so taking the first ones that keep apart gives an even head
            bool close = false;
            for (int j = 0; j < i && !close; j++) close = Taken(j) && Vector3.DistanceSquared(_roots[j], home) < 0.0135f * 0.0135f;
            if (close || !Taken(i)) continue;
            float h = Hash(i, 2), high = FaceMap.Smooth(0.70f, 0.845f, home.Y), front = FaceMap.Smooth(0.03f, 0.10f, home.Z), away = home.X + (h - 0.5f) * 0.02f > 0 ? 1 : -1;
            float end = 0.680f - 0.10f * length, size = Math.Max(0.045f, home.Y - end + 0.05f * high) * (0.88f + 0.22f * h);
            Grow(part, head, i, size, new Style(0.0100f, 1, 0, 11, Cord, 0.0016f, 0.85f), 0.006f + (0.006f + 0.022f * volume) * (0.3f + 0.7f * high) * (0.5f + h), (p, t) =>
            {
                float fall = FaceMap.Smooth(0.10f, 0.5f, t);
                Vector3 over = new(away * 0.8f, 0.25f, -0.55f - 0.55f * front), down = new(-away * 0.12f * FaceMap.Smooth(0.45f, 0.8f, t), -1, -0.30f * front + (h - 0.5f) * 0.16f);
                return Vector3.Lerp(over, down, Math.Max(fall, 1 - high));
            });
        }
        bool Taken(int i) => i < 700;
    }

    /// <summary>How far the head, neck and clothes reach in every direction: what hair may not enter.</summary>
    private sealed class HeadMap
    {
        public readonly Vector3 Centre;
        public readonly Vector3[] Points, Normals;
        private readonly float[,] _round = new float[Rows, Turns], _tube = new float[Rows, Turns];
        private readonly float _low, _high, _axis;
        private readonly Bind _head, _neck, _chest;
        private readonly float _neckY, _chestY;

        public HeadMap(BodyData body, ShapedBody shaped, int[] scalp, MeshPart cloth)
        {
            Points = shaped.Points;
            Normals = MeshPart.Normals(body.SkinCount, i => shaped.Points[i], body.SkinTriangles);
            Vector3 shift = default;
            foreach (int i in scalp) shift += shaped.Points[i] - body.Reference[i];
            Centre = FaceMap.Skull + shift / scalp.Length;
            _neckY = shaped.Points[body.Joint("neck_01")].Y;
            _chestY = _neckY - 0.06f;
            _axis = shaped.Points[body.Joint("neck_01")].Z + 0.01f;
            (_low, _high) = (_neckY - 0.12f, Centre.Y + 0.12f);
            (_head, _neck, _chest) = (Bind.One(body.Bone("head")), Bind.One(body.Bone("neck_01")), Bind.One(body.Bone("spine_03")));
            // triangles are larger than cells, so their middles count too
            for (int t = 0; t < body.SkinTriangles.Length; t += 3)
            {
                Vector3 a = Points[body.SkinTriangles[t]], b = Points[body.SkinTriangles[t + 1]], c = Points[body.SkinTriangles[t + 2]];
                if (a.Y < _low) continue;
                foreach (Vector3 p in (ReadOnlySpan<Vector3>)[a, b, c, (a + b) / 2, (b + c) / 2, (a + c) / 2, (a + b + c) / 3]) Mark(p);
            }
            foreach (MeshPoint p in cloth.Points) if (p.At.Y > _low) Mark(p.At);
            Fill(_round);
            Fill(_tube);
        }

        private void Mark(Vector3 p)
        {
            Vector3 d = p - Centre;
            float r = d.Length();
            if (r < 0.17f)
            {
                (int row, int turn) = ((int)Math.Clamp((MathF.Asin(d.Y / r) / MathF.PI + 0.5f) * Rows, 0, Rows - 1), (int)(Around(d) * Turns) % Turns);
                _round[row, turn] = Math.Max(_round[row, turn], r);
            }
            var flat = new Vector3(p.X, 0, p.Z - _axis);
            int high = (int)Math.Clamp((p.Y - _low) / (_high - _low) * Rows, 0, Rows - 1), side = (int)(Around(flat) * Turns) % Turns;
            _tube[high, side] = Math.Max(_tube[high, side], Math.Min(flat.Length(), 0.16f));
        }

        private static float Around(Vector3 d) => (MathF.Atan2(d.X, d.Z) / MathF.Tau + 1) % 1;

        /// <summary>Empty cells take the mean of their neighbours.</summary>
        private static void Fill(float[,] map)
        {
            for (int round = 0; round < 6; round++)
            {
                var copy = (float[,])map.Clone();
                for (int y = 0; y < Rows; y++)
                    for (int x = 0; x < Turns; x++)
                    {
                        if (copy[y, x] > 0) continue;
                        float sum = 0;
                        int n = 0;
                        for (int dy = -1; dy <= 1; dy++)
                            for (int dx = -1; dx <= 1; dx++)
                                if (y + dy is >= 0 and < Rows && copy[y + dy, (x + dx + Turns) % Turns] is var v and > 0) { sum += v; n++; }
                        if (n > 0) map[y, x] = sum / n;
                    }
            }
        }

        private static float Read(float[,] map, float row, float turn)
        {
            row = Math.Clamp(row - 0.5f, 0, Rows - 1.001f);
            turn = (turn - 0.5f + Turns) % Turns;
            int y = (int)row, x = (int)turn % Turns, z = (x + 1) % Turns;
            float v = row - y, u = turn - MathF.Floor(turn);
            return (map[y, x] * (1 - u) + map[y, z] * u) * (1 - v) + (map[y + 1, x] * (1 - u) + map[y + 1, z] * u) * v;
        }

        /// <summary>Moves a point out of the head or neck until it lies "clear" metres above it.</summary>
        public Vector3 Push(Vector3 p, float clear)
        {
            Vector3 d = p - Centre;
            float r = d.Length(), lower = FaceMap.Smooth(-0.015f, -0.055f, d.Y);
            Vector3 round = p, tube = p;
            float need = Read(_round, (MathF.Asin(Math.Clamp(d.Y / r, -1, 1)) / MathF.PI + 0.5f) * Rows, Around(d) * Turns) + clear;
            if (r < need) round = Centre + d * (need / r);
            var flat = new Vector3(p.X, 0, p.Z - _axis);
            float wide = Math.Max(1e-4f, flat.Length()), reach = Read(_tube, (p.Y - _low) / (_high - _low) * Rows, Around(flat) * Turns) + clear;
            if (wide < reach) tube = new Vector3(p.X * reach / wide, p.Y, _axis + flat.Z * reach / wide);
            return Vector3.Lerp(round, tube, lower);
        }

        /// <summary>Brings a point that floats above the head back towards it.</summary>
        public Vector3 Settle(Vector3 p, float clear, float hold)
        {
            Vector3 d = p - Centre;
            hold *= FaceMap.Smooth(-0.075f, -0.02f, d.Y);
            return hold <= 0 ? p : Vector3.Lerp(p, Surface(d, clear), hold);
        }

        public Vector3 Surface(Vector3 way, float clear)
        {
            way = Vector3.Normalize(way);
            return Centre + way * (Read(_round, (MathF.Asin(way.Y) / MathF.PI + 0.5f) * Rows, Around(way) * Turns) + clear);
        }

        public Vector3 Outward(Vector3 p)
        {
            Vector3 d = p - Centre;
            d.Y *= FaceMap.Smooth(-0.09f, 0.01f, d.Y);
            return d.LengthSquared() < 1e-8f ? Vector3.UnitY : Vector3.Normalize(d);
        }

        public Bind BindAt(Vector3 p)
        {
            float neck = FaceMap.Smooth(Centre.Y - 0.05f, _neckY + 0.02f, p.Y), chest = FaceMap.Smooth(_neckY + 0.02f, _chestY, p.Y);
            return neck <= 0 ? _head : Bind.Mix(Bind.Mix(_head, _neck, neck), _chest, chest);
        }
    }
}
