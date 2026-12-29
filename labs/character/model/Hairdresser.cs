using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>Turns the strips of a chosen style, beard and brows into one surface on a shaped head.</summary>
public sealed class Hairdresser(BodyData body, HairData data)
{
    /// <summary>What the hair material reads from Paint.y.</summary>
    private const float HairPart = 0f, BeardPart = 0.5f, BrowPart = 1f;
    private const int Around = 5;
    /// <summary>Hair and beard together. A pair with more loses some of its finer strips, spread evenly.</summary>
    public const int MostTriangles = 23_500;

    private readonly HairFit _fit = new(body);

    /// <summary>Strips that remain at a distance: 0 all, 1 without the finest, 2 only the closed layer, made wider and with fewer points.</summary>
    public int Simpler { get; init; }

    public MeshPart Dress(ShapedBody shaped, MeshPart cloth, CharacterRecord r)
    {
        var part = new MeshPart();
        HairFit.Head head = _fit.On(shaped, cloth);
        // a coily head has a coily beard
        int tile = Array.FindIndex(data.Tiles, t => t.Name == "small coils");
        HairData.Style? hair = HairOf(data, r), beard = r["beard"] > 1 ? data.Find("beard", Schema.Beards[r["beard"]]) : null;
        if (beard is not null && hair is { Swell: true }) beard = Coily(beard, tile);
        HairData.Strip[] strips = [.. hair?.Strips ?? [], .. beard?.Strips ?? []];
        float drop = Math.Max(0, strips.Sum(Triangles) - MostTriangles) / Math.Max(1f, strips.Where(s => s.Rank > 0).Sum(Triangles));
        if (hair is not null) Lay(part, head, hair, drop, r.Unit("hair_length"), r.Unit("hair_volume"), HairPart);
        if (beard is not null) Lay(part, head, beard, drop, r.Unit("beard_length"), r.Unit("beard_length"), BeardPart, hair is { Swell: true } ? 1.35f : 1);
        if (data.Find("brow", Schema.BrowShapes[r["brow_shape"]]) is { } brows) Lay(part, head, brows, 0, 1, 0.5f, BrowPart, 1 + 0.45f * r.Centred("brows"));
        Lashes.Add(part, body, shaped, data.Tiles.First(t => t.Name == "lash"), data.Tiles.First(t => t.Name == "dense"), r.Unit("lashes"));
        return part;
    }

    /// <summary>The style a record asks for; none for bare heads.</summary>
    public static HairData.Style? HairOf(HairData data, CharacterRecord r) => r["hair"] == 0 ? null : data.Find("hair", Schema.HairStyles[r["hair"]]);

    private readonly System.Collections.Concurrent.ConcurrentDictionary<HairData.Style, float[]> _shades = new();

    /// <summary>The fine hairs and the shade between the drawn strips of a brow, 0 to 1 per point of the head. Painted on the skin, it gives the brow a soft edge.</summary>
    public float[] BrowShade(CharacterRecord r) => data.Find("brow", Schema.BrowShapes[r["brow_shape"]]) is not { } brow ? [] : _shades.GetOrAdd(brow, _ =>
    {
        const float reach = 0.0026f;
        var middles = brow.Strips.Select(s => brow.Points[s.First + s.Count / 2].At).ToArray();
        return [.. body.Face.Home.Select((p, i) => body.Face.Kind[i] != 0 || Math.Abs(p.Y - FaceMap.EyeHeight - 0.02f) > 0.03f || p.Z < 0.08f ? 0
            : 1 - MathF.Exp(-0.42f * middles.Sum(m => MathF.Exp(-Vector3.DistanceSquared(m, p) / (reach * reach)))))];
    });

    private readonly Dictionary<string, HairData.Style> _coily = [];

    /// <summary>The same beard with springs instead of hairs on its short strips.</summary>
    private HairData.Style Coily(HairData.Style beard, int tile)
    {
        lock (_coily)
        {
            if (_coily.TryGetValue(beard.Name, out HairData.Style? known)) return known;
            return _coily[beard.Name] = beard with { Strips = [.. beard.Strips.Select(s => data.Tiles[s.Tile].Name == "beard" ? s with { Tile = tile, Shape = StripShape.Flat } : s)] };
        }
    }

    private void Lay(MeshPart part, HairFit.Head head, HairData.Style style, float drop, float length, float volume, float kind, float wide = 1)
    {
        float keep = style.Swell ? 1 : 0.6f + 0.4f * length;
        float lift = style.Swell ? (0.55f + 0.9f * length) * (0.85f + 0.3f * volume) : 0.65f + 0.7f * volume;
        Vector3[] at = head.Lay(style, lift, out Vector3[] outward, out float[] above);
        Vector3 ride = default;
        HairData.Strip[] leaders = [.. style.Strips.Where(s => s.Cut == StripCut.Leads)];
        foreach (HairData.Strip s in leaders) ride += (Along(at, s, keep) - at[s.First + s.Count - 1]) / leaders.Length;
        for (int i = 0; i < style.Strips.Length; i++)
        {
            HairData.Strip s = style.Strips[i];
            if (Simpler >= 2 && s.Rank > 0 || Simpler == 1 && s.Rank > 1 || s.Rank > 0 && i * 0.618034f % 1 < drop) continue;
            float cut = s.Cut is StripCut.Shortens or StripCut.Leads ? keep : 1;
            Ribbon(part, head, style, s, at, outward, above, cut, s.Cut == StripCut.Rides ? ride : default, kind, style.Swell ? 0.6f + 0.4f * lift : wide);
        }
    }

    private int Across(in HairData.Strip s) => s.Shape switch { StripShape.Flat => 2, StripShape.Arch => Simpler >= 2 ? 2 : 3, _ => Simpler >= 2 ? 4 : Around + 1 };

    private int Triangles(HairData.Strip s) => 2 * (s.Count - 1) * (Across(s) - 1);

    private static Vector3 Along(Vector3[] at, in HairData.Strip s, float t)
    {
        float place = t * (s.Count - 1);
        int k = Math.Min((int)place, s.Count - 2);
        return Vector3.Lerp(at[s.First + k], at[s.First + k + 1], place - k);
    }

    /// <summary>1 where hair ends on the skin, 0 further in: there fewer hairs grow, and each begins at its own place.</summary>
    private static float Thin(Vector3 root, float kind) =>
        kind == HairPart ? FaceMap.Smooth(0.016f, -0.001f, FaceMap.Scalp(root)) : kind == BeardPart ? FaceMap.Smooth(0.95f, 0.25f, FaceMap.Beard(root))
        : 0.8f * Math.Max(FaceMap.Smooth(0.021f, 0.011f, Math.Abs(root.X)), FaceMap.Smooth(0.042f, 0.056f, Math.Abs(root.X)));

    private void Ribbon(MeshPart part, HairFit.Head head, HairData.Style style, in HairData.Strip s, Vector3[] at, Vector3[] outward, float[] above, float cut, Vector3 shift, float kind, float size)
    {
        HairData.Tile tile = data.Tiles[s.Tile];
        bool woven = tile.Name is "braid" or "loc";
        int first = part.Points.Count, across = Across(s);
        bool mirror = s.Seed * 97 % 1 > 0.5f && !woven;
        // a card of coils or of short hairs has no bleached end
        float tips = style.Swell ? 0 : s.Count <= 3 ? 0.5f : 1;
        float run = 0;
        Vector3 last = default;
        // a hair goes where its root goes
        int carrier = kind == HairPart ? 0 : 1 + head.FacePoint(style, s.First);
        float thin = woven ? 0 : Thin(style.Points[s.First].At, kind) * (tile.Name == "baby" ? 0.4f : 1);
        for (int k = 0; k < s.Count; k++)
        {
            float t = k / (s.Count - 1f), place = t * cut * (s.Count - 1);
            int i = Math.Min((int)place, s.Count - 2);
            float f = place - i;
            i += s.First;
            HairData.Point a = style.Points[i], b = style.Points[i + 1];
            Vector3 p = Vector3.Lerp(at[i], at[i + 1], f) + shift, way = at[i + 1] - at[i];
            if (f < 0.01f && i > s.First) way += at[i] - at[i - 1];
            way = way.LengthSquared() > 1e-14f ? Vector3.Normalize(way) : Vector3.UnitY;
            Vector3 side = Vector3.Lerp(a.Side, b.Side, f), up = Vector3.Cross(side, way);
            up = up.LengthSquared() > 1e-10f ? Vector3.Normalize(up) : Vector3.UnitZ;
            side = Vector3.Cross(way, up);
            Vector3 away = Vector3.Normalize(Vector3.Lerp(outward[i], outward[i + 1], f));
            if (k > 0) run += Vector3.Distance(p, last);
            last = p;
            // the width belongs to the place along the whole strip, so a cut strip still has a tip
            float whole = t * (s.Count - 1);
            int w0 = Math.Min((int)whole, s.Count - 2);
            float width = float.Lerp(style.Points[s.First + w0].Width, style.Points[s.First + w0 + 1].Width, whole - w0) * size * (Simpler >= 2 ? 1.35f : 1);
            float light = float.Lerp(a.Light, b.Light, f), v = woven ? s.Seed + run / (width * (tile.Name == "braid" ? 11 : 16)) : t;
            if (s.Shape == StripShape.Tube && !woven) v = 0.05f + 0.6f * t;
            Bind bind = head.BindAt(p);
            // the edges of a lock bend towards the head, but never into it
            float bend = s.Shape == StripShape.Arch ? Math.Min(0.16f * width, 0.75f * float.Lerp(above[i], above[i + 1], f)) : 0, belongs = style.Swell ? 0.93f : s.Shape == StripShape.Arch ? 0.55f : 0.85f;
            for (int c = 0; c < across; c++)
            {
                float u = c / (across - 1f), x = 2 * u - 1;
                Vector3 place3, normal;
                if (s.Shape == StripShape.Tube)
                {
                    float turn = u * MathF.Tau;
                    normal = side * MathF.Cos(turn) + up * MathF.Sin(turn);
                    place3 = p + normal * width * 0.5f;
                    u = 0.14f + 0.72f * (1 - MathF.Abs(x));
                }
                else
                {
                    place3 = p + side * x * width * 0.5f - up * x * x * bend;
                    // light sees a soft round lock that belongs to a round head
                    normal = Vector3.Normalize(Vector3.Lerp(up * MathF.Sign(Vector3.Dot(up, away) + 1e-6f), away, belongs) + side * x * (1.1f - belongs));
                }
                if (mirror) u = 1 - u;
                part.Add(new MeshPoint
                {
                    At = place3, Normal = normal, Bind = bind, Along = way,
                    Uv = woven ? new Vector2(float.Lerp(tile.From.X, tile.To.X, u), v) : new Vector2(float.Lerp(tile.From.X, tile.To.X, u), float.Lerp(tile.From.Y, tile.To.Y, v)),
                    Uv2 = new Vector2(s.Cut == StripCut.Rides ? 0.3f : run, mirror ? -1 - thin : 1 + thin), Paint = new Vector4(s.Seed, kind, t * tips, light), Place = new Vector4(a.At, carrier),
                });
            }
        }
        for (int k = 0; k + 1 < s.Count; k++)
            for (int c = 0; c + 1 < across; c++)
            {
                int i = first + k * across + c;
                part.Quad(i, i + 1, i + across + 1, i + across);
            }
    }
}
