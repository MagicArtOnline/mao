using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>What a garment part is made of when it reaches the cloth material.</summary>
public enum Slot { Underwear, Shirt, Trousers, Coat, Boots, Belt, Sole, Button }

/// <summary>
/// A finished garment: its surface, the skin it lets the body leave out (its mask), and the skin that must not be seen
/// while it is worn (what the check looks for; a little larger than the mask). Both are places on the average body.
/// </summary>
public sealed record Garment(Slot Slot, MeshPart Surface, Func<Vector3, bool> Hides, Func<Vector3, bool> Covers);

/// <summary>Makes the clothes for one shaped body. Everything that fits clothes sits behind this, so the way it is done can change.</summary>
public interface IGarmentFitter
{
    IReadOnlyList<Garment> Dress(ShapedBody shaped, CharacterRecord record);
}

/// <summary>
/// Cuts garments from the body's own cloth surface, which has the same shapes and the same skeleton as the body. A garment
/// is a cut (where it ends), an ease (how far it stands off) and a mask written for that garment (which skin it hides).
/// Each kind of garment has its own fixed distance from the body, so a coat always lies over a shirt.
/// </summary>
public sealed class Tailor : IGarmentFitter
{
    private const float TrouserEase = 0.0065f, ShirtEase = 0.008f, ShirtHipEase = 0.0135f, CoatEase = 0.021f, BootEase = 0.010f;
    private const int Sides = 48;

    private readonly BodyData _body;
    private readonly BodyPlan _plan;
    private readonly int[] _triangles;
    /// <summary>For every point of the underwear, the drawn skin beside it on the average body.</summary>
    private readonly int[][] _skinBeside;
    /// <summary>For the band under the chest the skin just below it, and for the waistband the skin just above it.</summary>
    private readonly int[][] _bandSkin;

    public Tailor(BodyData body)
    {
        _body = body;
        _plan = new BodyPlan(body);
        var t = new List<int>();
        for (int q = 0; q < body.ClothQuads.Length; q += 4)
        {
            int a = body.ClothQuads[q] - body.ClothFirst, b = body.ClothQuads[q + 1] - body.ClothFirst, c = body.ClothQuads[q + 2] - body.ClothFirst, d = body.ClothQuads[q + 3] - body.ClothFirst;
            t.AddRange([a, b, c, a, c, d]);
        }
        _triangles = [.. t];
        int[] drawn = [.. body.SkinTriangles.Distinct()];
        _skinBeside = [.. Enumerable.Range(body.UnderwearFirst, body.PointCount - body.UnderwearFirst).Select(u => drawn.Where(s => Vector3.DistanceSquared(body.Reference[u], body.Reference[s]) < 0.0016f).ToArray())];
        int[] below = [.. drawn.Where(s => body.Reference[s].Y is > 0.22f and < 0.285f && _plan.Arm(body.Reference[s]) < 0)];
        int[] above = [.. drawn.Where(s => body.Reference[s].Y is > 0.13f and < 0.18f && _plan.Arm(body.Reference[s]) < 0)];
        _bandSkin = [.. Enumerable.Range(body.UnderwearFirst, body.PointCount - body.UnderwearFirst).Select(u => HemHold(body.Reference[u].Y) <= 0 ? [] : (body.Reference[u].Y > 0.2f ? below : above).OrderBy(s => Vector3.DistanceSquared(body.Reference[u], body.Reference[s])).Take(6).ToArray())];
    }

    public IReadOnlyList<Garment> Dress(ShapedBody shaped, CharacterRecord r)
    {
        ClothMesh whole = Whole(shaped);
        var made = new List<Garment> { Underwear(shaped) };
        bool coat = r["coat"] == 1, boots = r["boots"] == 1;
        float bootTop = BodyPlan.Ankle + 0.035f + 0.30f * r.Unit("boots_height");
        // a loose layer under a coat is held in by it
        float inner = coat ? 0.45f * r.Unit("coat_fit") : 1f;
        // each layer is cut to hold the layers below it
        var worn = new List<(ClothMesh.Point Point, bool Skirt)>();
        if (r["legs_on"] == 1) made.Add(Trousers(whole, r, boots ? bootTop : null, worn));
        if (r["top"] > 0) made.AddRange(Upper(whole, shaped, r, "top", Slot.Shirt, inner, worn));
        if (coat) made.AddRange(Upper(whole, shaped, r, "coat", Slot.Coat, 1, worn));
        if (boots) made.AddRange(Boots(whole, bootTop));
        return made;
    }

    /// <summary>How closely the underwear follows the skin beside its two middle hems, by height on the average body.</summary>
    private static float HemHold(float y) => y > 0.2f ? FaceMap.Smooth(0.40f, 0.27f, y) : FaceMap.Smooth(0.03f, 0.13f, y);

    // --- the cuts ----------------------------------------------------------------------------------------------------

    private Garment Underwear(ShapedBody shaped)
    {
        var part = new MeshPart();
        int first = _body.UnderwearFirst;
        for (int i = first; i < _body.PointCount; i++)
            part.Add(new MeshPoint { At = shaped.Points[i], Place = new Vector4(_body.Reference[i], 1), Bind = BodyMeshes.BindOf(_body, i), Uv = new Vector2(_body.Reference[i].X, _body.Reference[i].Y), Uv2 = new Vector2(1, 1) });
        foreach (int t in _body.UnderwearTriangles) part.Triangles.Add(t - first);
        // the source's cloth surface climbs on a full body; the lower band goes where the skin under it went
        for (int i = 0; i < part.Points.Count; i++)
        {
            Vector3 home = _body.Reference[first + i];
            float held = HemHold(home.Y);
            if (held <= 0 || _bandSkin[i].Length == 0) continue;
            float sum = 0, all = 0;
            foreach (int s in _bandSkin[i])
            {
                float w = 1 / (0.0001f + (_body.Reference[s] - home).LengthSquared());
                sum += w * (shaped.Points[s].Y - _body.Reference[s].Y);
                all += w;
            }
            MeshPoint p = part.Points[i];
            part.Points[i] = p with { At = p.At + Vector3.UnitY * (held * (sum / all - (p.At.Y - home.Y))) };
        }
        part.SetNormals();
        // a strong or full body may push skin past the band; the cloth gives way, and evenly, so that its edges stay clean
        const float thick = 0.0028f;
        var lift = new float[part.Points.Count];
        for (int i = 0; i < lift.Length; i++)
        {
            MeshPoint p = part.Points[i];
            lift[i] = thick;
            foreach (int s in _skinBeside[i])
            {
                Vector3 to = shaped.Points[s] - p.At;
                float d = Vector3.Dot(to, p.Normal);
                if ((to - p.Normal * d).LengthSquared() < 0.0003f) lift[i] = Math.Clamp(d + 0.0018f, lift[i], 0.030f);
            }
        }
        for (int round = 0; round < 6; round++)
        {
            var sum = new float[lift.Length];
            var count = new int[lift.Length];
            for (int t = 0; t < part.Triangles.Count; t++)
            {
                int a = part.Triangles[t], b = part.Triangles[t % 3 == 2 ? t - 2 : t + 1];
                sum[a] += lift[b]; sum[b] += lift[a]; count[a]++; count[b]++;
            }
            for (int i = 0; i < lift.Length; i++) if (count[i] > 0) lift[i] = Math.Max(lift[i], sum[i] / count[i]);
        }
        for (int i = 0; i < lift.Length; i++) part.Points[i] = part.Points[i] with { At = part.Points[i].At + part.Points[i].Normal * lift[i], Paint = SlotPaint(Slot.Underwear) };
        TurnIn(part, 0.0085f, 0.010f, shaped);
        return new Garment(Slot.Underwear, part, _ => false, _ => false);
    }

    /// <summary>Continues every open edge a little way under the skin, so that no view goes between the hem and the body.</summary>
    private void TurnIn(MeshPart part, float depth, float along, ShapedBody shaped)
    {
        var once = new Dictionary<(int, int), int>();
        for (int t = 0; t < part.Triangles.Count; t++)
        {
            int a = part.Triangles[t], b = part.Triangles[t % 3 == 2 ? t - 2 : t + 1], c = part.Triangles[t % 3 == 0 ? t + 2 : t - 1];
            if (!once.Remove((b, a))) once[(a, b)] = c;
        }
        var away = new Dictionary<int, Vector3>();
        foreach (((int a, int b), int c) in once)
        {
            Vector3 edge = Vector3.Normalize(part.Points[b].At - part.Points[a].At), side = part.Points[a].At - part.Points[c].At;
            side -= edge * Vector3.Dot(side, edge);
            if (!float.IsFinite(edge.X) || side.LengthSquared() < 1e-12f) continue;
            foreach (int i in new[] { a, b }) away[i] = away.GetValueOrDefault(i) + Vector3.Normalize(side);
        }
        var inner = new Dictionary<int, int>();
        foreach ((int i, Vector3 off) in away)
        {
            if (off.LengthSquared() < 1e-6f) continue;
            inner[i] = part.Points.Count;
            // where the band spans a hollow (under a full chest) the skin lies deeper
            Vector3 at = part.Points[i].At + Vector3.Normalize(off) * along, normal = part.Points[i].Normal;
            Vector3 to = at - normal * depth;
            if (_skinBeside[i].Length > 0)
            {
                Vector3 skin = _skinBeside[i].Select(s => shaped.Points[s]).MinBy(s => Vector3.DistanceSquared(s, at));
                float d = Vector3.Dot(at - skin, normal);
                if (d is > 0.002f and < 0.05f) to = at - normal * (d + 0.005f);
            }
            part.Add(part.Points[i] with { At = to });
        }
        foreach ((int a, int b) in once.Keys)
            if (inner.TryGetValue(a, out int c) && inner.TryGetValue(b, out int d)) part.Triangles.AddRange([b, a, c, b, c, d]);
    }

    private Garment Trousers(ClothMesh whole, CharacterRecord r, float? bootTop, List<(ClothMesh.Point Point, bool Skirt)> worn)
    {
        float hem = BodyPlan.Knee - 0.03f + (BodyPlan.Ankle - BodyPlan.Knee + 0.02f) * r.Unit("legs_length");
        if (bootTop is { } top) hem = Math.Max(hem, top - 0.08f);
        float loose = r.Unit("legs_fit");
        ClothMesh cut = whole.Cut(p => _plan.Arm(p) > 0 ? -1 : Math.Min(BodyPlan.Waist - p.Y, p.Y - hem));
        Drape(cut, p =>
        {
            float down = FaceMap.Smooth(0.06f, -0.12f, p.Y), knee = MathF.Exp(-Sq((p.Y - BodyPlan.Knee) / 0.09f));
            float tuck = bootTop is { } b ? FaceMap.Smooth(b + 0.07f, b - 0.005f, p.Y) : 0;
            float ease = TrouserEase + loose * (0.007f + 0.020f * down) + 0.002f * knee;
            return ease + (0.0055f - ease) * tuck;
        }, 6 + (int)(18 * loose), p => (0.0012f + 0.0045f * loose) * Folds(p, bootTop is { } b ? b : hem));
        worn.AddRange(cut.Points.Select(p => (p, false)));
        MeshPart part = Finish(cut, Slot.Trousers, null, 0.0025f);
        return new Garment(Slot.Trousers, part, p => p.Y < BodyPlan.Waist - 0.012f && p.Y > hem + 0.020f && _plan.Arm(p) < 0,
            p => p.Y < BodyPlan.Waist - 0.010f && p.Y > hem + 0.020f && _plan.Arm(p) < 0);
    }

    private static float UpperHem(CharacterRecord r, string key) => BodyPlan.TubeStart + 0.03f + (BodyPlan.Ankle + 0.06f - BodyPlan.TubeStart - 0.03f) * r.Unit($"{key}_length");

    private IEnumerable<Garment> Upper(ClothMesh whole, ShapedBody shaped, CharacterRecord r, string key, Slot slot, float looseLimit, List<(ClothMesh.Point Point, bool Skirt)> worn)
    {
        bool coat = slot == Slot.Coat;
        float loose = Math.Min(r.Unit($"{key}_fit"), looseLimit);
        float sleeve = r.Unit($"{key}_sleeve") < 0.08f ? -0.012f : 0.05f + (_plan.ArmLength - 0.055f) * r.Unit($"{key}_sleeve");
        float hem = UpperHem(r, key);
        // a shirt tail that a coat covers anyway would only fight with it
        if (!coat && r["coat"] == 1 && UpperHem(r, "coat") < hem + 0.02f) hem = Math.Max(hem, BodyPlan.TubeStart + 0.004f);
        int collar = r[$"{key}_collar"];
        float neck = (collar == 0 ? 0.086f : 0.070f) + (coat ? 0.008f : 0);
        float gap = coat ? 0.006f + 0.055f * r.Unit("coat_open") : 0;
        float Front(Vector3 p) => gap == 0 || p.Z < 0.03f ? 1 : Math.Abs(p.X) - gap * (0.75f + 0.8f * FaceMap.Smooth(0.10f, 0.55f, Math.Abs(p.Y - 0.12f)));
        float bottom = Math.Max(hem, BodyPlan.TubeStart);
        ClothMesh cut = whole.Cut(p => Math.Min(BodyPlan.Neck(p, neck), Front(p))).Cut(p => sleeve - _plan.Arm(p)).Cut(p => _plan.Arm(p) > 0 ? 1 : p.Y - bottom, hem >= BodyPlan.TubeStart);
        float baseEase = coat ? CoatEase : ShirtEase, hipEase = coat ? CoatEase + 0.004f : ShirtHipEase, armEase = coat ? 0.012f : 0.006f;
        Drape(cut, p =>
        {
            float arm = _plan.Arm(p), hips = FaceMap.Smooth(0.24f, 0.10f, p.Y), ease = baseEase + (hipEase - baseEase) * hips;
            // cloth rests on the shoulders and stands off further down
            ease *= 1 - (coat ? 0.42f : 0.35f) * FaceMap.Smooth(0.40f, 0.49f, p.Y);
            if (arm > 0) return armEase + (ease - armEase) * FaceMap.Smooth(0.06f, 0, arm) + loose * 0.016f * FaceMap.Smooth(0.05f, 0.20f, arm) * (1 - 0.35f * FaceMap.Smooth(_plan.UpperArm, _plan.ArmLength, arm));
            return ease + loose * (0.001f + 0.005f * FaceMap.Smooth(0.49f, 0.42f, p.Y) + 0.010f * FaceMap.Smooth(0.42f, 0.2f, p.Y));
        }, 8 + (int)(16 * loose), p => (coat ? 0.7f : 1f) * (0.0013f + 0.0045f * loose) * Folds(p, bottom),
            // on top of the shoulders cloth lies close and follows their slope
            p => p.Y < 0.42f ? 1 : 0.002f + 0.006f * loose + 0.05f * FaceMap.Smooth(0.50f, 0.42f, p.Y));
        bool long_ = hem < BodyPlan.TubeStart, belted = !coat && r["top"] == 2;
        Fall fall = Falls(cut, shaped, hem, bottom, loose, coat ? 0.012f : 0.007f, coat || r["coat"] == 1 ? 0.05f : 0.085f, worn);
        Hang(cut, fall, 0.25f + 0.6f * loose, belted, long_, coat ? Front : null);
        if (long_) AddTube(cut, shaped, hem, 0.05f + 0.16f * loose, bottom, coat, fall);
        worn.AddRange(cut.Points.Select(p => (p, true)));
        bool Hides(Vector3 p)
        {
            float a = _plan.Arm(p);
            return p.Y < 0.56f && a < sleeve - (a > 0.1f ? 0.045f : 0.014f) && BodyPlan.Neck(p, neck) > 0.022f && Front(p) > 0.02f && (a > 0 || p.Y > (coat && p.Z > 0 && Math.Abs(p.X) < 0.16f ? Math.Max(hem + 0.05f, -0.05f) : p.Y > BodyPlan.TubeStart ? hem + 0.05f : hem + 0.13f));
        }
        // from a corner one looks past the open front at the outer thigh, further round the wider it stands open and the further it hangs from the leg
        float seenThrough = 0.135f + 0.085f * r.Unit("coat_open") + 0.025f * r.Unit("legs_fit");
        bool Covers(Vector3 p)
        {
            float a = _plan.Arm(p);
            return p.Y < 0.56f && a < sleeve - 0.012f && BodyPlan.Neck(p, neck) > 0.016f && Front(p) > 0.012f && (a > 0 || p.Y > Math.Max(hem + 0.02f, Math.Min(BodyPlan.TubeStart, hem + 0.12f))) && (!coat || p.Y > BodyPlan.TubeStart || p.Z < 0 || Math.Abs(p.X) > seenThrough);
        }
        MeshPart surface = Finish(cut, slot, (collar, neck), coat ? 0.0055f : 0.003f);
        AddButtons(surface, cut, slot, coat ? gap * 0.8f + 0.012f : 0, collar);
        yield return new Garment(slot, surface, Hides, Covers);
        if (slot == Slot.Shirt && r["top"] == 2) yield return Belt(cut);
    }

    private Garment Belt(ClothMesh shirt)
    {
        ClothMesh band = shirt.Cut(p => _plan.Arm(p) > 0 ? -1 : 0.021f - Math.Abs(p.Y - 0.150f - 0.010f * Math.Clamp(p.Z / 0.1f, -1, 1)));
        for (int i = 0; i < band.Points.Count; i++)
        {
            ClothMesh.Point p = band.Points[i];
            band.Points[i] = p with { At = p.At + Vector3.Normalize(p.Out with { Y = 0 }) * 0.0045f };
        }
        return new Garment(Slot.Belt, Finish(band, Slot.Belt, null, 0.004f), _ => false, _ => false);
    }

    private IEnumerable<Garment> Boots(ClothMesh whole, float top)
    {
        ClothMesh cut = whole.Cut(p => _plan.Arm(p) > 0 ? -1 : top - p.Y);
        Drape(cut, p => BootEase + 0.004f * FaceMap.Smooth(BodyPlan.Ankle, BodyPlan.Ankle + 0.1f, p.Y), 26,
            p => p.Y > BodyPlan.Ankle - 0.02f ? 0.0022f * MathF.Sin(p.Y * 190 + 2 * MathF.Sin(p.X * 60 + p.Z * 45)) * FaceMap.Smooth(BodyPlan.Ankle + 0.12f, BodyPlan.Ankle + 0.02f, p.Y) : 0);
        for (int i = 0; i < cut.Points.Count; i++)
        {
            // the upper meets the sole flat
            Vector3 at = cut.Points[i].At;
            cut.Points[i] = cut.Points[i] with { At = at with { Y = Math.Max(at.Y, -0.002f) } };
        }
        yield return new Garment(Slot.Boots, Finish(cut, Slot.Boots, null, 0.0045f), p => p.Y < top - 0.02f && _plan.Arm(p) < 0, p => p.Y < top - 0.010f && _plan.Arm(p) < 0);
        var sole = new MeshPart();
        foreach (int side in new[] { 1, -1 }) AddSole(sole, cut, side);
        yield return new Garment(Slot.Sole, sole, _ => false, _ => false);
    }

    // --- shaping cloth -----------------------------------------------------------------------------------------------

    private ClothMesh Whole(ShapedBody shaped)
    {
        var cloth = new ClothMesh();
        Vector3[] normals = MeshPart.Normals(_body.ClothCount, i => shaped.Points[_body.ClothFirst + i], _triangles);
        for (int i = 0; i < _body.ClothCount; i++)
        {
            int p = _body.ClothFirst + i;
            cloth.Points.Add(new ClothMesh.Point { Home = _body.Reference[p], Skin = shaped.Points[p], At = shaped.Points[p], Out = normals[i], Bind = BodyMeshes.BindOf(_body, p), Edge = 1 });
        }
        cloth.Triangles.AddRange(_triangles);
        return cloth;
    }

    /// <summary>Lifts cloth off the skin by its ease, then relaxes it so that it spans hollows, never closer than the ease.</summary>
    private static void Drape(ClothMesh cloth, Func<Vector3, float> ease, int rounds, Func<Vector3, float> fold, Func<Vector3, float>? most = null)
    {
        int n = cloth.Points.Count;
        float[] off = [.. cloth.Points.Select(p => ease(p.Home))];
        float[] cap = [.. cloth.Points.Select((p, i) => off[i] + (most is null ? 1 : most(p.Home)))];
        Vector3[] at = [.. cloth.Points.Select((p, i) => p.Skin + p.Out * off[i])];
        int[][] near = cloth.Neighbours();
        var next = new Vector3[n];
        for (int round = 0; round < rounds; round++)
        {
            for (int i = 0; i < n; i++)
            {
                ClothMesh.Point p = cloth.Points[i];
                if (p.Edge <= 1e-6f || near[i].Length == 0) { next[i] = at[i]; continue; }
                Vector3 mean = default;
                foreach (int j in near[i]) mean += at[j];
                Vector3 to = Vector3.Lerp(at[i], mean / near[i].Length, 0.6f);
                float gap = Vector3.Dot(to - p.Skin, p.Out);
                next[i] = to + p.Out * (Math.Clamp(gap, off[i], cap[i]) - gap);
            }
            (at, next) = (next, at);
        }
        for (int i = 0; i < n; i++)
        {
            ClothMesh.Point p = cloth.Points[i];
            cloth.Points[i] = p with { At = at[i] + p.Out * Math.Max(0, fold(p.Home)) * FaceMap.Smooth(0, 0.03f, p.Edge) };
        }
        cloth.SetOut();
    }

    /// <summary>Fold height from the place on the average body: creases run round bent joints and downwards elsewhere.</summary>
    private float Folds(Vector3 p, float hem)
    {
        float arm = _plan.Arm(p);
        if (arm > 0.02f)
        {
            Vector3 axis = _plan.ArmAxis(p);
            float turn = MathF.Atan2(p.Z - axis.Z, p.Y - axis.Y);
            float bend = MathF.Exp(-Sq((arm - _plan.UpperArm) / 0.07f)) + 0.6f * FaceMap.Smooth(_plan.ArmLength - 0.13f, _plan.ArmLength - 0.01f, arm);
            return (0.35f + bend) * (0.6f + MathF.Sin(arm * 120 + 1.6f * MathF.Sin(turn + arm * 11) + (p.X > 0 ? 0 : 1.3f)));
        }
        if (p.Y < BodyPlan.TubeStart)
        {
            float side = Math.Abs(p.X) - 0.13f, turn = MathF.Atan2(p.Z - 0.02f, side);
            float bend = MathF.Exp(-Sq((p.Y - BodyPlan.Knee) / 0.08f)) + 0.9f * FaceMap.Smooth(hem + 0.13f, hem + 0.02f, p.Y);
            return (0.25f + bend) * (0.6f + MathF.Sin(p.Y * 110 + 1.9f * MathF.Sin(turn + p.Y * 9) + (p.X > 0 ? 0 : 2.1f)));
        }
        float round = MathF.Atan2(p.X, p.Z - 0.02f);
        float down = FaceMap.Smooth(0.36f, 0.06f, p.Y);
        float pull = FaceMap.Smooth(0.30f, 0.44f, p.Y) * FaceMap.Smooth(0.10f, 0.16f, Math.Abs(p.X));
        return down * (0.5f + MathF.Sin(round * 9 + 1.4f * MathF.Sin(round * 2 + p.Y * 7))) + pull * (0.4f + MathF.Sin((p.Y * 0.8f + Math.Abs(p.X)) * 130));
    }

    /// <summary>
    /// The outline cloth hangs in: for every direction round the body, how far out it is at each height. It is the tightest
    /// line that only ever bends inwards from the chest to the hem, so cloth falls straight from the widest point above it
    /// to whatever it must clear below, without a step.
    /// </summary>
    private sealed record Fall(float Top, float Step, float Centre, float[][] Rows, float[][] Inside)
    {
        public float At(float y, float turn) => Of(Rows, y, turn);

        /// <summary>How far out the clothes worn under this one reach.</summary>
        public float Under(float y, float turn) => Of(Inside, y, turn);

        private float Of(float[][] rows, float y, float turn)
        {
            float row = Math.Clamp((Top - y) / Step, 0, Rows.Length - 1.001f), t = row - (int)row;
            return Read(rows[(int)row], turn) * (1 - t) + Read(rows[(int)row + 1], turn) * t;
        }
    }

    private Fall Falls(ClothMesh cloth, ShapedBody shaped, float hem, float start, float loose, float clear, float stride, List<(ClothMesh.Point Point, bool Skirt)> worn)
    {
        const float step = 0.015f;
        var torso = cloth.Points.Where(p => _plan.Arm(p.Home) < 0 && p.Home.Y < 0.44f).ToList();
        float top = torso.Max(p => p.At.Y), edge = torso.Min(p => p.At.Y), centre = torso.Where(p => p.Home.Y < 0.2f).Average(p => p.At.Z);
        float hip = LegHeight(shaped, start), end = Math.Min(edge, Math.Max(0.05f, edge + LegHeight(shaped, hem) - hip));
        int count = (int)((top - end) / step) + 2;
        float[][] reach = [.. Enumerable.Range(0, count).Select(_ => new float[Sides])], inside = [.. Enumerable.Range(0, count).Select(_ => new float[Sides])];
        void Take(float[][] into, Vector3 at, float more)
        {
            float row = (top - at.Y) / step;
            if (row < -1 || row > count) return;
            (float turn, float radius) = Polar(at, centre);
            for (int k = Math.Max(0, (int)row - 1); k <= Math.Min(count - 1, (int)row + 2); k++) into[k][(int)turn % Sides] = Math.Max(into[k][(int)turn % Sides], radius + more);
        }
        // legs swing forwards and back, not sideways, and the calf of the leg behind kicks out furthest
        void Leg(Vector3 at, float more)
        {
            float down = hip - at.Y, swing = stride * FaceMap.Smooth(0.05f, 0.55f, down);
            Take(reach, at, more * FaceMap.Smooth(0, 0.12f, down));
            if (swing <= 0) return;
            Take(reach, new Vector3(at.X * 0.7f, at.Y, at.Z + swing), more);
            Take(reach, new Vector3(at.X * 0.7f, at.Y, at.Z - swing - 0.045f * FaceMap.Smooth(0.30f, 0.62f, down)), more);
        }
        foreach (ClothMesh.Point p in torso) Take(reach, p.At, 0);
        if (hem < start)
            for (int i = 0; i < _body.ClothCount; i++)
                if (_body.Reference[_body.ClothFirst + i] is var home && home.Y <= start && _plan.Arm(home) < 0 && !worn.Any(w => w.Skirt && w.Point.Home.Y < start)) Leg(shaped.Points[_body.ClothFirst + i], clear);
        foreach ((ClothMesh.Point p, bool skirt) in worn)
        {
            if (_plan.Arm(p.Home) > 0 || p.Home.Y > 0.44f) continue;
            Take(inside, p.At, 0);
            // a skirt below already has room for the stride
            if (p.Home.Y < start && hem < start && !skirt) Leg(p.At, clear);
            else Take(reach, p.At, skirt ? 0.009f : 0.005f);
        }
        for (int k = 0; k < count; k++)
        {
            float[] own = inside[k];
            inside[k] = [.. Enumerable.Range(0, Sides).Select(s => Math.Max(own[s], Math.Max(own[(s + 1) % Sides], own[(s + Sides - 1) % Sides])))];
        }
        // cloth spans the hollows round the body ...
        for (int k = 0; k < count; k++)
        {
            float[] own = reach[k];
            reach[k] = [.. Enumerable.Range(0, Sides).Select(s => Enumerable.Range(-Sides / 4, Sides / 2 + 1).Max(o => own[(s + o + Sides) % Sides] * MathF.Cos(o * MathF.Tau / Sides)))];
        }
        // ... and down it
        for (int s = 0; s < Sides; s++)
        {
            var hull = new List<int>();
            for (int k = 0; k < count; k++)
            {
                if (reach[k][s] <= 0) continue;
                while (hull.Count > 1 && (reach[hull[^1]][s] - reach[hull[^2]][s]) * (k - hull[^2]) <= (reach[k][s] - reach[hull[^2]][s]) * (hull[^1] - hull[^2])) hull.RemoveAt(hull.Count - 1);
                hull.Add(k);
            }
            // cloth does not swing back in under its widest place, so the outline never shrinks downwards
            float widest = 0;
            for (int h = 0; h + 1 < hull.Count; h++)
                for (int k = hull[h]; k <= hull[h + 1]; k++)
                {
                    float t = (k - hull[h]) / (float)(hull[h + 1] - hull[h]);
                    if (k > hull[h] && k < hull[h + 1]) reach[k][s] = reach[hull[h]][s] + (reach[hull[h + 1]][s] - reach[hull[h]][s]) * t;
                    float inwards = loose * 0.6f + 0.4f;
                    widest = Math.Max(reach[k][s], widest - step * 0.10f * (1.4f - inwards));
                    reach[k][s] = widest;
                }
            // a waist far narrower than the thighs: the cloth leaves it earlier instead of stepping out
            for (int k = count - 1; k > 0; k--)
                if (reach[k][s] > 0) reach[k - 1][s] = Math.Max(reach[k - 1][s], reach[k][s] - step * 0.55f);
        }
        return new Fall(top, step, centre, reach, inside);
    }

    /// <summary>Below the chest and the belly cloth falls down instead of following the body back in; a belt holds it at the waist.</summary>
    private void Hang(ClothMesh cloth, Fall fall, float share, bool belted, bool goesOn, Func<Vector3, float>? opening)
    {
        for (int i = 0; i < cloth.Points.Count; i++)
        {
            ClothMesh.Point p = cloth.Points[i];
            if (_plan.Arm(p.Home) > 0 || p.Home.Y > 0.44f) continue;
            (float turn, float radius) = Polar(p.At, fall.Centre);
            float much = share * FaceMap.Smooth(0.43f, 0.34f, p.Home.Y);
            // a belt draws the cloth in, but not further than cloth can spread again below it
            float free = fall.At(p.At.Y, turn) - radius;
            if (belted && free > 0) much *= 1 - Math.Min(0.65f, 0.022f / free) * MathF.Exp(-Sq((p.Home.Y - 0.15f) / 0.055f));
            if (goesOn) much += (1 - much) * FaceMap.Smooth(0.20f, BodyPlan.TubeStart + 0.002f, p.Home.Y);
            float reach = Math.Max(radius, radius + free * much);
            reach = Math.Max(reach, fall.Under(p.At.Y, turn) + 0.010f * FaceMap.Smooth(0.44f, 0.40f, p.Home.Y));
            // the edges of an open front rest on what is under them
            float under = fall.Under(p.At.Y, turn);
            if (opening is not null && under > 0 && p.Home.Z > 0.03f)
                reach += (Math.Min(reach, under + 0.007f) - reach) * FaceMap.Smooth(0.06f, 0.01f, opening(p.Home)) * FaceMap.Smooth(0.05f, 0.14f, p.Home.Y) * FaceMap.Smooth(0.44f, 0.38f, p.Home.Y);
            cloth.Points[i] = p with { At = new Vector3(p.At.X * reach / radius, p.At.Y, fall.Centre + (p.At.Z - fall.Centre) * reach / radius) };
        }
        cloth.SetOut();
    }

    private static (float Turn, float Radius) Polar(Vector3 at, float centre) =>
        ((MathF.Atan2(at.X, at.Z - centre) / MathF.Tau + 1) % 1 * Sides, Math.Max(1e-4f, MathF.Sqrt(at.X * at.X + (at.Z - centre) * (at.Z - centre))));

    private static float Read(float[] ring, float turn)
    {
        float at = turn - 0.5f + Sides, t = at - MathF.Floor(at);
        int s = (int)at % Sides;
        return ring[s] + (ring[(s + 1) % Sides] - ring[s]) * t;
    }

    /// <summary>Continues the lower edge of a shirt or coat as a tube of its own, wide enough for both legs.</summary>
    private void AddTube(ClothMesh cloth, ShapedBody shaped, float hem, float flare, float start, bool coat, Fall fall)
    {
        (List<int> chain, bool closed) = cloth.Openings().OrderByDescending(o => o.Chain.Count(i => cloth.Points[i].Home.Y < start + 0.003f && _plan.Arm(cloth.Points[i].Home) < 0)).FirstOrDefault();
        if (chain is null) return;
        if (!closed || chain.Any(i => cloth.Points[i].Home.Y > start + 0.01f)) (chain, closed) = (LowerRun(cloth, chain, start), false);
        if (chain.Count < 6) return;
        float yStart = chain.Average(i => cloth.Points[i].At.Y), yEnd = Math.Max(0.05f, yStart + LegHeight(shaped, hem) - LegHeight(shaped, start)), centre = fall.Centre;
        int rows = Math.Max(2, (int)((yStart - yEnd) / Math.Max(0.037f, (yStart - yEnd) / 18)));
        int thighL = _body.Bone("thigh_l"), thighR = _body.Bone("thigh_r"), pelvis = _body.Bone("pelvis"), calfL = _body.Bone("calf_l"), calfR = _body.Bone("calf_r");
        int[] above = [.. chain];
        float[] reach = [.. chain.Select(i => Polar(cloth.Points[i].At, centre).Radius)];
        // round the seat the edge folds back on itself; further down the cloth hangs in even order
        var turns = new float[chain.Count];
        for (int c = 0; c < chain.Count; c++)
        {
            Vector3 at = cloth.Points[chain[c]].At;
            float turn = MathF.Atan2(at.X, at.Z - centre);
            turns[c] = c == 0 ? turn : turns[c - 1] + MathF.IEEERemainder(turn - turns[c - 1], MathF.Tau);
        }
        float round = closed ? MathF.Round((turns[^1] - turns[0]) / MathF.Tau) * MathF.Tau : 0;
        float[] even = [.. turns];
        for (int pass = 0; pass < 40; pass++)
        {
            float[] was = [.. even];
            for (int c = 0; c < chain.Count; c++)
            {
                if (!closed && (c == 0 || c == chain.Count - 1)) continue;
                float before = c == 0 ? was[^1] - round : was[c - 1], after = c == chain.Count - 1 ? was[0] + round : was[c + 1];
                even[c] = 0.5f * was[c] + 0.25f * (before + after);
            }
        }
        for (int k = 1; k <= rows; k++)
        {
            float t = k / (float)rows, homeY = start + (hem - start) * t, down = Math.Min(yStart - yEnd, LegHeight(shaped, start) - LegHeight(shaped, homeY));
            var ring = new int[chain.Count];
            var wide = new float[chain.Count];
            for (int c = 0; c < chain.Count; c++)
            {
                float angle = turns[c] + (even[c] - turns[c]) * Math.Min(1, k / 3f), y = yStart - down + (cloth.Points[chain[c]].At.Y - yStart) * (1 - t);
                // wide cuts flare in front and behind; at the sides the hands hang
                wide[c] = Math.Max(reach[c], fall.At(y, (angle / MathF.Tau + 2) % 1 * Sides) + flare * down * (0.2f + 0.8f * Math.Abs(MathF.Cos(angle))));
            }
            for (int c = 0; c < chain.Count; c++)
            {
                int before = closed ? (c + chain.Count - 1) % chain.Count : Math.Max(0, c - 1), after = closed ? (c + 1) % chain.Count : Math.Min(chain.Count - 1, c + 1);
                float w = Math.Max(0.5f * wide[c] + 0.25f * (wide[before] + wide[after]), wide[c] - 0.004f);
                reach[c] = w - 0.004f;
                ClothMesh.Point p = cloth.Points[chain[c]];
                float angle = turns[c] + (even[c] - turns[c]) * Math.Min(1, k / 3f);
                float wave = 1 + (0.012f + 0.10f * flare) * t * (1 + MathF.Sin(angle * 11 + 1.2f * MathF.Sin(angle * 3)));
                float half = (coat ? 0.13f : 0.10f) + 0.14f * FaceMap.Smooth(0.05f, 0.45f, down), left = FaceMap.Smooth(-half, half, p.At.X), leg = (coat ? 0.94f : 0.86f) * FaceMap.Smooth(0, coat ? 0.13f : 0.22f, down), low = 0.45f * FaceMap.Smooth(0.42f, 0.75f, down);
                Bind bind = Bind.Mix(p.Bind, new Bind(pelvis, thighL, thighR, 0, 1 - leg, leg * left, leg * (1 - left), 0), FaceMap.Smooth(0, 0.08f, down));
                if (low > 0) bind = Bind.Mix(bind, new Bind(calfL, calfR, 0, 0, left, 1 - left, 0, 0), low);
                ring[c] = cloth.Points.Count;
                cloth.Points.Add(new ClothMesh.Point
                {
                    Home = new Vector3(p.Home.X, homeY, p.Home.Z), Skin = p.Skin, Bind = bind, Edge = k == rows || p.Edge <= 1e-6f ? 0 : Math.Min(p.Edge, homeY - hem),
                    At = new Vector3(MathF.Sin(angle) * w * wave, yStart - down + (p.At.Y - yStart) * (1 - t), centre + MathF.Cos(angle) * w * wave), Out = p.Out,
                });
            }
            for (int c = 0; c + (closed ? 0 : 1) < chain.Count; c++)
            {
                int d = (c + 1) % chain.Count;
                cloth.Triangles.AddRange([above[d], above[c], ring[c], above[d], ring[c], ring[d]]);
            }
            above = ring;
        }
        cloth.SetOut();
    }

    /// <summary>The height on this body that a height on the average body's leg has moved to.</summary>
    private float LegHeight(ShapedBody shaped, float home)
    {
        float above = float.MaxValue, below = float.MinValue, atAbove = 0, atBelow = 0;
        foreach (string name in new[] { "thigh_l", "calf_l", "foot_l" })
        {
            float y = _body.Reference[_body.Joint(name)].Y, at = shaped.Points[_body.Joint(name)].Y;
            if (y >= home && y < above) (above, atAbove) = (y, at);
            if (y < home && y > below) (below, atBelow) = (y, at);
        }
        if (above == float.MaxValue || below == float.MinValue) return below == float.MinValue ? atAbove + home - above : atBelow + home - below;
        return atBelow + (atAbove - atBelow) * (home - below) / (above - below);
    }

    /// <summary>The part of an open edge that runs along the lower cut (a coat's edge also runs up the front).</summary>
    private static List<int> LowerRun(ClothMesh cloth, List<int> chain, float start)
    {
        int n = chain.Count, best = 0, length = 0;
        for (int i = 0; i < n; i++)
        {
            int run = 0;
            while (run < n && cloth.Points[chain[(i + run) % n]].Home.Y < start + 0.004f) run++;
            if (run > length) (best, length) = (i, run);
        }
        return [.. Enumerable.Range(best, length).Select(i => chain[i % n])];
    }

    // --- finishing ---------------------------------------------------------------------------------------------------

    /// <summary>What the cloth material reads from the point colour: the slot, second colour, inside of the cloth.</summary>
    public static Vector4 SlotPaint(Slot slot, float second = 0, float inside = 0) => new(((int)slot + 0.5f) / 8f, second, inside, 1);

    /// <summary>Lays the weave, folds the edges in, adds a collar, and splits points where the weave starts again.</summary>
    private MeshPart Finish(ClothMesh cloth, Slot slot, (int Kind, float Size)? collar, float thick)
    {
        var part = new MeshPart();
        // sleeves and trouser legs are pieces of their own, so the weave can turn at the seam
        if (slot is Slot.Trousers or Slot.Boots)
        {
            Weave(part, cloth.Cut(p => p.X, false), slot, 2);
            Weave(part, cloth.Cut(p => -p.X, false), slot, 2);
        }
        else
        {
            Weave(part, cloth.Cut(p => 0.004f - _plan.Arm(p), false), slot, 0);
            Weave(part, cloth.Cut(p => p.X > 0 ? _plan.Arm(p) - 0.004f : -1, false), slot, 1);
            Weave(part, cloth.Cut(p => p.X < 0 ? _plan.Arm(p) - 0.004f : -1, false), slot, 1);
        }
        foreach ((List<int> chain, bool closed) in cloth.Openings())
        {
            Lip(part, cloth, chain, closed, slot, thick);
            if (collar is { } c) Collar(part, cloth, chain, slot, c.Kind, c.Size);
        }
        return part;
    }

    private void Weave(MeshPart part, ClothMesh mesh, Slot slot, int limb)
    {
        var seen = new Dictionary<(int, int), int>();
        float Around(Vector3 p)
        {
            if (limb == 1)
            {
                Vector3 axis = _plan.ArmAxis(p);
                return MathF.Atan2(p.Z - axis.Z, p.Y - axis.Y) / MathF.Tau + 0.5f;
            }
            return limb == 2 ? MathF.Atan2(Math.Abs(p.X) - 0.13f, p.Z - 0.02f) / MathF.Tau + 0.5f : MathF.Atan2(p.X, p.Z - 0.03f) / MathF.Tau + 0.5f;
        }
        float girth = limb switch { 1 => 0.32f, 2 => 0.52f, _ => 0.88f };
        for (int t = 0; t < mesh.Triangles.Count; t += 3)
        {
            Span<float> u = [Around(mesh.Points[mesh.Triangles[t]].Home), Around(mesh.Points[mesh.Triangles[t + 1]].Home), Around(mesh.Points[mesh.Triangles[t + 2]].Home)];
            float high = Math.Max(u[0], Math.Max(u[1], u[2]));
            for (int k = 0; k < 3; k++)
            {
                int i = mesh.Triangles[t + k], wrap = high - u[k] > 0.5f ? 1 : 0;
                if (!seen.TryGetValue((i, wrap), out int at))
                {
                    ClothMesh.Point p = mesh.Points[i];
                    float arm = _plan.Arm(p.Home);
                    seen[(i, wrap)] = at = part.Add(new MeshPoint
                    {
                        At = p.At, Normal = p.Out, Bind = p.Bind, Uv = new Vector2((u[k] + wrap) * girth, limb == 1 ? arm : p.Home.Y),
                        Uv2 = new Vector2(p.Edge, limb == 2 ? 1 : Math.Abs(arm - 0.004f)), Paint = SlotPaint(slot), Place = new Vector4(p.Home, 1),
                    });
                }
                part.Triangles.Add(at);
            }
        }
    }

    /// <summary>Turns an open edge inwards, so that cloth has a thickness and a dark inside.</summary>
    private static void Lip(MeshPart part, ClothMesh cloth, List<int> chain, bool closed, Slot slot, float thick)
    {
        int first = part.Points.Count, n = chain.Count;
        for (int c = 0; c < n; c++)
        {
            ClothMesh.Point p = cloth.Points[chain[c]];
            Vector3 along = cloth.Points[chain[closed ? (c + 1) % n : Math.Min(c + 1, n - 1)]].At - cloth.Points[chain[closed ? (c + n - 1) % n : Math.Max(c - 1, 0)]].At;
            Vector3 cross = Vector3.Cross(p.Out, along), inward = cross.LengthSquared() > 1e-14f ? Vector3.Normalize(cross) : Vector3.UnitY;
            for (int k = 0; k < 4; k++)
            {
                (float deep, float back, float dark) = k switch { 0 => (0f, 0f, 0f), 1 => (0.45f, -0.35f, 0f), 2 => (1f, 0.1f, 0.25f), _ => (1.15f, 4.5f, 1f) };
                part.Add(new MeshPoint
                {
                    At = p.At - p.Out * thick * deep + inward * thick * back, Bind = p.Bind, Uv = new Vector2(c * 0.01f, p.Home.Y - k * 0.002f), Uv2 = new Vector2(0.001f, 1),
                    Normal = Vector3.Normalize(k switch { 0 => p.Out, 1 => p.Out * 0.2f - inward, 2 => -p.Out - inward * 0.4f, _ => -p.Out }), Paint = SlotPaint(slot, 0, dark), Place = new Vector4(p.Home, 1),
                });
            }
        }
        for (int c = 0; c + (closed ? 0 : 1) < n; c++)
            for (int k = 0; k < 3; k++)
            {
                int d = (c + 1) % n, a = first + c * 4 + k, b = first + d * 4 + k;
                part.Quad(b, a, a + 1, b + 1);
            }
    }

    /// <summary>Raises a collar from the neck opening: rib, band, high or folded down.</summary>
    private void Collar(MeshPart part, ClothMesh cloth, List<int> chain, Slot slot, int kind, float size)
    {
        var ring = chain.Where(i => BodyPlan.Neck(cloth.Points[i].Home, size) < 0.006f && cloth.Points[i].Home.Y > 0.44f).Select(i => cloth.Points[i]).ToList();
        if (ring.Count < 8) return;
        // the coat's opening has no points in front, so the middle is taken from its extent
        var middle = new Vector3(0, ring.Average(p => p.At.Y), (ring.Min(p => p.At.Z) + ring.Max(p => p.At.Z)) / 2);
        // from the front, round one side, back to the front; an open collar leaves a gap there
        ring = [.. ring.OrderBy(p => (MathF.Atan2(p.At.X, p.At.Z - middle.Z) + MathF.Tau) % MathF.Tau)];
        bool open = kind != 0 || slot == Slot.Coat;
        if (open) ring = [.. ring.Where(p => MathF.Abs(MathF.Atan2(p.At.X, p.At.Z - middle.Z)) > (slot == Slot.Coat ? 0.10f : 0.03f))];
        // height, distance outwards, how much of the front point each row takes
        (float Up, float Off, float Point)[] rows = kind switch
        {
            0 => [(0, 0.0005f, 0), (0.004f, 0.0025f, 0), (0.010f, 0.0015f, 0), (0.012f, -0.002f, 0)],
            1 => [(0, 0.001f, 0), (0.012f, 0.002f, 0), (0.026f, 0.0015f, 0), (0.0285f, -0.0005f, 0), (0.026f, -0.003f, 0), (0.008f, -0.003f, 0)],
            2 => [(0, 0.001f, 0), (0.020f, 0.003f, 0), (0.042f, 0.004f, 0), (0.062f, 0.006f, 0), (0.0645f, 0.003f, 0), (0.060f, 0.0005f, 0), (0.020f, -0.002f, 0)],
            _ => [(0.004f, -0.002f, 0), (0.024f, 0.000f, 0), (0.034f, 0.003f, 0), (0.036f, 0.008f, 0), (0.026f, 0.014f, 0.2f), (0.006f, 0.022f, 0.6f), (-0.010f, 0.028f, 1), (-0.0125f, 0.0265f, 1.05f), (-0.008f, 0.022f, 0.9f)],
        };
        float grow = slot == Slot.Coat ? 1.25f : 1;
        int first = part.Points.Count, wide = rows.Length;
        foreach (ClothMesh.Point p in ring)
        {
            Vector3 outward = Vector3.Normalize((p.At - middle) with { Y = 0 });
            float angle = MathF.Abs(MathF.Atan2(p.At.X, p.At.Z - middle.Z)), front = FaceMap.Smooth(1.3f, 0.12f, angle);
            foreach ((float up, float off, float tip) in rows)
            {
                // the neck narrows upwards at the back and sides: follow a part of it
                float lift = up * grow, lean = Math.Max(0, lift) * (0.42f - 0.30f * front);
                Vector3 at = p.At + Vector3.UnitY * lift + outward * (off * grow - lean) + (Vector3.UnitY * -0.022f + outward * 0.012f) * tip * front * grow;
                part.Add(new MeshPoint
                {
                    At = at, Bind = Bind.Mix(p.Bind, Bind.One(_body.Bone("neck_01")), Math.Clamp(lift * 9, 0, 0.55f)), Uv = new Vector2(angle * 0.09f * (p.At.X < 0 ? -1 : 1), up),
                    Uv2 = new Vector2(0.02f, 1), Paint = SlotPaint(slot, 0.6f), Place = new Vector4(p.Home, 1),
                });
            }
        }
        var own = new List<int>();
        for (int c = 0; c + (open ? 1 : 0) < ring.Count; c++)
            for (int k = 0; k + 1 < wide; k++)
            {
                int d = (c + 1) % ring.Count, a = first + c * wide + k, b = first + d * wide + k;
                if (Vector3.Distance(part.Points[a].At, part.Points[b].At) < 0.05f) own.AddRange([a, b, b + 1, a, b + 1, a + 1]);
            }
        AddOwn(part, first, own);
    }

    /// <summary>Adds triangles whose points belong only to them, with their own normals.</summary>
    private static void AddOwn(MeshPart part, int first, List<int> own)
    {
        Vector3[] normals = MeshPart.Normals(part.Points.Count, i => part.Points[i].At, own);
        for (int i = first; i < part.Points.Count; i++) part.Points[i] = part.Points[i] with { Normal = normals[i] };
        part.Triangles.AddRange(own);
    }

    private static void AddButtons(MeshPart part, ClothMesh cloth, Slot slot, float x, int collar)
    {
        float[] heights = slot == Slot.Coat ? [0.44f, 0.36f, 0.28f, 0.20f, 0.12f] : collar == 0 ? [] : [0.475f, 0.435f, 0.395f];
        foreach (float y in heights)
        {
            ClothMesh.Point? best = null;
            float distance = 0.02f;
            foreach (ClothMesh.Point p in cloth.Points)
            {
                float d = p.Home.Z < 0.03f ? 1 : Math.Abs(p.Home.X - x) + Math.Abs(p.Home.Y - y);
                if (d < distance) (best, distance) = (p, d);
            }
            if (best is not { } at) continue;
            const int sides = 10;
            Vector3 right = Vector3.Normalize(Vector3.Cross(Vector3.UnitY, at.Out)), up = Vector3.Cross(at.Out, right), centre = at.At + at.Out * 0.0025f;
            float size = slot == Slot.Coat ? 0.0095f : 0.0055f;
            int first = part.Points.Count;
            foreach ((float r, float h, float slope) in new[] { (1f, 0f, 1f), (0.95f, 0.30f, 0.7f), (0.70f, 0.42f, 0.1f), (0f, 0.30f, 0f) })
                for (int s = 0; s < sides; s++)
                {
                    float a = s * MathF.Tau / sides;
                    Vector3 ray = right * MathF.Cos(a) + up * MathF.Sin(a);
                    part.Add(new MeshPoint { At = centre + ray * r * size + at.Out * h * size, Normal = Vector3.Normalize(ray * slope + at.Out * (1 - slope * 0.6f)), Bind = at.Bind, Uv = new Vector2(MathF.Cos(a), MathF.Sin(a)) * r, Uv2 = new Vector2(1, 1), Paint = SlotPaint(Slot.Button), Place = new Vector4(at.Home, 1) });
                }
            for (int ring = 0; ring < 3; ring++)
                for (int s = 0; s < sides; s++)
                    part.Quad(first + ring * sides + s, first + ring * sides + (s + 1) % sides, first + (ring + 1) * sides + (s + 1) % sides, first + (ring + 1) * sides + s);
        }
    }

    private void AddSole(MeshPart part, ClothMesh boot, int side)
    {
        const int rays = 40;
        List<Vector3> low = [.. boot.Points.Where(p => p.Home.X * side > 0 && p.At.Y < 0.030f).Select(p => p.At)];
        if (low.Count < 8) return;
        // the foot is long, so its outline is taken in a space where it is about round
        float x0 = low.Min(p => p.X), x1 = low.Max(p => p.X), z0 = low.Min(p => p.Z), z1 = low.Max(p => p.Z), stretch = (z1 - z0) / (x1 - x0);
        var centre = new Vector2((x0 + x1) / 2, (z0 + z1) / 2);
        var reach = new float[rays];
        foreach (Vector3 p in low)
        {
            float dx = p.X - centre.X, dz = (p.Z - centre.Y) / stretch, r = MathF.Sqrt(dx * dx + dz * dz);
            int turn = (int)((MathF.Atan2(dx, dz) / MathF.Tau + 1) % 1 * rays);
            for (int s = -1; s <= 1; s++) reach[(turn + s + rays) % rays] = Math.Max(reach[(turn + s + rays) % rays], r * (s == 0 ? 1 : 0.98f));
        }
        float[] soft = [.. Enumerable.Range(0, rays).Select(i => 0.4f * reach[i] + 0.3f * (reach[(i + 1) % rays] + reach[(i + rays - 1) % rays]))];
        Bind foot = Bind.One(_body.Bone(side > 0 ? "foot_l" : "foot_r")), ball = Bind.One(_body.Bone(side > 0 ? "ball_l" : "ball_r"));
        float ballZ = z0 + 0.66f * (z1 - z0);
        int first = part.Points.Count;
        (float Grow, float Y)[] rows = [(0.94f, 0.010f), (1.035f, 0.007f), (1.05f, 0.001f), (1.05f, -0.018f), (1.02f, -0.022f), (0, -0.022f)];
        foreach ((float grow, float y) in rows)
            for (int s = 0; s < rays; s++)
            {
                float a = (s + 0.5f) / rays * MathF.Tau, x = centre.X + MathF.Sin(a) * soft[s] * grow, z = centre.Y + MathF.Cos(a) * soft[s] * grow * stretch;
                float arch = y < -0.01f ? 0.008f * MathF.Exp(-Sq((z - (z0 + 0.38f * (z1 - z0))) / 0.022f)) : 0;
                part.Add(new MeshPoint { At = new Vector3(x, y + arch, z), Bind = Bind.Mix(foot, ball, FaceMap.Smooth(ballZ - 0.02f, ballZ + 0.02f, z)), Uv = new Vector2(s * 0.02f, y), Uv2 = new Vector2(1, 1), Paint = SlotPaint(Slot.Sole), Place = new Vector4(x, y + BodyPlan.Floor, z, 1) });
            }
        var own = new List<int>();
        for (int k = 0; k + 1 < rows.Length; k++)
            for (int s = 0; s < rays; s++)
            {
                int a = first + k * rays + s, b = first + k * rays + (s + 1) % rays, c = b + rays, d = a + rays;
                own.AddRange([a, d, c, a, c, b]);
            }
        AddOwn(part, first, own);
    }

    private static float Sq(float v) => v * v;
}
