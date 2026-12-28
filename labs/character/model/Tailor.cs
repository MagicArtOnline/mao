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
    }

    public IReadOnlyList<Garment> Dress(ShapedBody shaped, CharacterRecord r)
    {
        ClothMesh whole = Whole(shaped);
        var made = new List<Garment> { Underwear(shaped) };
        bool coat = r["coat"] == 1, boots = r["boots"] == 1;
        float bootTop = BodyPlan.Ankle + 0.035f + 0.30f * r.Unit("boots_height");
        // a loose layer under a coat is held in by it
        float inner = coat ? 0.45f * r.Unit("coat_fit") : 1f;
        if (r["legs_on"] == 1) made.Add(Trousers(whole, r, boots ? bootTop : null));
        if (r["top"] > 0) made.AddRange(Upper(whole, shaped, r, "top", Slot.Shirt, inner));
        if (coat) made.AddRange(Upper(whole, shaped, r, "coat", Slot.Coat, 1));
        if (boots) made.AddRange(Boots(whole, bootTop));
        return made;
    }

    // --- the cuts ----------------------------------------------------------------------------------------------------

    private Garment Underwear(ShapedBody shaped)
    {
        var part = new MeshPart();
        int first = _body.UnderwearFirst;
        for (int i = first; i < _body.PointCount; i++)
            part.Add(new MeshPoint { At = shaped.Points[i], Place = new Vector4(_body.Reference[i], 1), Bind = BodyMeshes.BindOf(_body, i), Uv = new Vector2(_body.Reference[i].X, _body.Reference[i].Y), Uv2 = new Vector2(1, 1) });
        foreach (int t in _body.UnderwearTriangles) part.Triangles.Add(t - first);
        part.SetNormals();
        for (int i = 0; i < part.Points.Count; i++) part.Points[i] = part.Points[i] with { At = part.Points[i].At + part.Points[i].Normal * 0.0028f, Paint = SlotPaint(Slot.Underwear) };
        TurnIn(part, 0.0085f, 0.010f);
        return new Garment(Slot.Underwear, part, _ => false, _ => false);
    }

    /// <summary>Continues every open edge a little way under the skin, so that no view goes between the hem and the body.</summary>
    private static void TurnIn(MeshPart part, float depth, float along)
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
            part.Add(part.Points[i] with { At = part.Points[i].At - part.Points[i].Normal * depth + Vector3.Normalize(off) * along });
        }
        foreach ((int a, int b) in once.Keys)
            if (inner.TryGetValue(a, out int c) && inner.TryGetValue(b, out int d)) part.Triangles.AddRange([b, a, c, b, c, d]);
    }

    private Garment Trousers(ClothMesh whole, CharacterRecord r, float? bootTop)
    {
        float hem = BodyPlan.Knee - 0.03f + (BodyPlan.Ankle - BodyPlan.Knee + 0.02f) * r.Unit("legs_length");
        if (bootTop is { } top) hem = Math.Max(hem, top - 0.05f);
        float loose = r.Unit("legs_fit");
        ClothMesh cut = whole.Cut(p => _plan.Arm(p) > 0 ? -1 : Math.Min(BodyPlan.Waist - p.Y, p.Y - hem));
        Drape(cut, p =>
        {
            float down = FaceMap.Smooth(0.06f, -0.12f, p.Y), knee = MathF.Exp(-Sq((p.Y - BodyPlan.Knee) / 0.09f));
            float tuck = bootTop is { } b ? FaceMap.Smooth(b + 0.07f, b - 0.005f, p.Y) : 0;
            float ease = TrouserEase + loose * (0.007f + 0.020f * down) + 0.002f * knee;
            return ease + (0.0055f - ease) * tuck;
        }, 6 + (int)(18 * loose), p => (0.0012f + 0.0045f * loose) * Folds(p, bootTop is { } b ? b : hem));
        MeshPart part = Finish(cut, Slot.Trousers, null, 0.0025f);
        return new Garment(Slot.Trousers, part, p => p.Y < BodyPlan.Waist - 0.012f && p.Y > hem + 0.030f && _plan.Arm(p) < 0,
            p => p.Y < BodyPlan.Waist - 0.010f && p.Y > hem + 0.020f && _plan.Arm(p) < 0);
    }

    private static float UpperHem(CharacterRecord r, string key) => BodyPlan.TubeStart + 0.03f + (BodyPlan.Ankle + 0.06f - BodyPlan.TubeStart - 0.03f) * r.Unit($"{key}_length");

    private IEnumerable<Garment> Upper(ClothMesh whole, ShapedBody shaped, CharacterRecord r, string key, Slot slot, float looseLimit)
    {
        bool coat = slot == Slot.Coat;
        float loose = Math.Min(r.Unit($"{key}_fit"), looseLimit);
        float sleeve = r.Unit($"{key}_sleeve") < 0.08f ? -0.012f : 0.05f + (_plan.ArmLength - 0.055f) * r.Unit($"{key}_sleeve");
        float hem = UpperHem(r, key);
        // a shirt tail that a coat covers anyway would only fight with it
        if (!coat && r["coat"] == 1 && UpperHem(r, "coat") < hem + 0.02f) hem = Math.Max(hem, BodyPlan.TubeStart + 0.004f);
        int collar = r[$"{key}_collar"];
        float neck = (collar == 0 ? 0.088f : 0.076f) + (coat ? 0.008f : 0);
        float gap = coat ? 0.006f + 0.055f * r.Unit("coat_open") : 0;
        float Front(Vector3 p) => gap == 0 || p.Z < 0.03f ? 1 : Math.Abs(p.X) - gap * (0.75f + 0.8f * FaceMap.Smooth(0.10f, 0.55f, Math.Abs(p.Y - 0.12f)));
        float bottom = Math.Max(hem, BodyPlan.TubeStart);
        ClothMesh cut = whole.Cut(p => Math.Min(BodyPlan.Neck(p, neck), Front(p))).Cut(p => sleeve - _plan.Arm(p)).Cut(p => _plan.Arm(p) > 0 ? 1 : p.Y - bottom, hem >= BodyPlan.TubeStart);
        float baseEase = coat ? CoatEase : ShirtEase, hipEase = coat ? CoatEase + 0.004f : ShirtHipEase, armEase = coat ? 0.012f : 0.006f;
        Drape(cut, p =>
        {
            float arm = _plan.Arm(p), hips = FaceMap.Smooth(0.24f, 0.10f, p.Y), ease = baseEase + (hipEase - baseEase) * hips;
            if (arm > 0) return armEase + (ease - armEase) * FaceMap.Smooth(0.06f, 0, arm) + loose * 0.016f * FaceMap.Smooth(0, 0.12f, arm) * (1 - 0.35f * FaceMap.Smooth(_plan.UpperArm, _plan.ArmLength, arm));
            return ease + loose * (0.006f + 0.010f * FaceMap.Smooth(0.42f, 0.2f, p.Y));
        }, 8 + (int)(16 * loose), p => (coat ? 0.7f : 1f) * (0.0013f + 0.0045f * loose) * Folds(p, bottom));
        Hang(cut, 0.35f + 0.6f * loose, coat ? 0.55f : r["top"] == 2 ? 0.15f : 0.3f);
        if (hem < BodyPlan.TubeStart) AddTube(cut, shaped, hem, 0.05f + 0.16f * loose, (coat ? 0.020f : 0.012f) + (r["legs_on"] == 1 ? 0.010f + 0.034f * r.Unit("legs_fit") : 0), bottom, coat);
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
    private static void Drape(ClothMesh cloth, Func<Vector3, float> ease, int rounds, Func<Vector3, float> fold)
    {
        int n = cloth.Points.Count;
        float[] off = [.. cloth.Points.Select(p => ease(p.Home))];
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
                next[i] = gap < off[i] ? to + p.Out * (off[i] - gap) : to;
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

    /// <summary>Below the chest and the belly cloth falls down instead of following the body back in.</summary>
    private void Hang(ClothMesh cloth, float fall, float follow)
    {
        int[] torso = [.. Enumerable.Range(0, cloth.Points.Count).Where(i => _plan.Arm(cloth.Points[i].Home) < 0 && cloth.Points[i].Home.Y < 0.44f).OrderByDescending(i => cloth.Points[i].At.Y)];
        if (torso.Length == 0) return;
        var widest = new float[Sides];
        float last = cloth.Points[torso[0]].At.Y, centre = torso.Average(i => cloth.Points[i].At.Z);
        // from the top down: the widest cloth so far in each direction, shrinking slowly, is where the cloth hangs
        const float row = 0.012f;
        int from = 0;
        while (from < torso.Length)
        {
            float y = cloth.Points[torso[from]].At.Y;
            int to = from;
            while (to < torso.Length && cloth.Points[torso[to]].At.Y > y - row) to++;
            float drop = (last - y) * follow * 1.2f;
            for (int s = 0; s < Sides; s++) widest[s] = Math.Max(0, widest[s] - drop);
            last = y;
            for (int k = from; k < to; k++)
            {
                (float turn, float radius) = Polar(cloth.Points[torso[k]].At, centre);
                widest[(int)turn % Sides] = Math.Max(widest[(int)turn % Sides], radius);
            }
            var soft = new float[Sides];
            for (int s = 0; s < Sides; s++) soft[s] = 0.5f * widest[s] + 0.25f * (widest[(s + 1) % Sides] + widest[(s + Sides - 1) % Sides]);
            for (int k = from; k < to; k++)
            {
                ClothMesh.Point p = cloth.Points[torso[k]];
                (float turn, float radius) = Polar(p.At, centre);
                float reach = Math.Max(radius, radius + (Read(soft, turn) - radius) * fall * FaceMap.Smooth(0.43f, 0.36f, p.Home.Y));
                cloth.Points[torso[k]] = p with { At = new Vector3(p.At.X * reach / radius, p.At.Y, centre + (p.At.Z - centre) * reach / radius) };
            }
            from = to;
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
    private void AddTube(ClothMesh cloth, ShapedBody shaped, float hem, float flare, float clear, float start, bool coat)
    {
        (List<int> chain, bool closed) = cloth.Openings().OrderByDescending(o => o.Chain.Count(i => cloth.Points[i].Home.Y < start + 0.003f && _plan.Arm(cloth.Points[i].Home) < 0)).FirstOrDefault();
        if (chain is null) return;
        if (!closed || chain.Any(i => cloth.Points[i].Home.Y > start + 0.01f)) (chain, closed) = (LowerRun(cloth, chain, start), false);
        if (chain.Count < 6) return;
        // how far the legs reach in every direction, row by row, on this body
        float yStart = chain.Average(i => cloth.Points[i].At.Y), yEnd = Math.Max(0.05f, yStart + LegHeight(shaped, hem) - LegHeight(shaped, start));
        float centre = chain.Average(i => cloth.Points[i].At.Z);
        int rows = Math.Max(2, (int)((yStart - yEnd) / 0.035f));
        var legs = new float[rows + 1][];
        for (int k = 0; k <= rows; k++) legs[k] = new float[Sides];
        for (int i = 0; i < _body.ClothCount; i++)
        {
            Vector3 at = shaped.Points[_body.ClothFirst + i], home = _body.Reference[_body.ClothFirst + i];
            if (home.Y > start + 0.02f || _plan.Arm(home) > 0) continue;
            float row = (yStart - at.Y) / (yStart - yEnd) * rows;
            if (row < -1 || row > rows + 1) continue;
            (float turn, float radius) = Polar(at, centre);
            for (int k = Math.Max(0, (int)row - 1); k <= Math.Min(rows, (int)row + 2); k++)
                for (int s = -3; s <= 3; s++)
                {
                    int side = ((int)turn + s + Sides) % Sides;
                    legs[k][side] = Math.Max(legs[k][side], radius * MathF.Cos(s * MathF.Tau / Sides * 0.8f));
                }
        }
        // the skirt spans the space between and around the legs, so that they stay inside when they close or swing
        for (int k = 0; k <= rows; k++)
        {
            float[] own = legs[k];
            legs[k] = [.. Enumerable.Range(0, Sides).Select(s => Enumerable.Range(0, Sides).Max(o => own[o] * MathF.Cos((o - s) * MathF.Tau / Sides)))];
        }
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
                wide[c] = Math.Max(reach[c] + flare * (yStart - yEnd) / rows, Read(legs[k], Polar(cloth.Points[chain[c]].At, centre).Turn) + clear + 0.01f * t + ((coat ? 0.05f : 0.095f) * FaceMap.Smooth(0.25f, 0.65f, down) * Math.Abs(Vector3.Normalize(cloth.Points[chain[c]].At with { Y = 0 }).Z))
                    // the calf of the leg behind kicks out furthest
                    + 0.045f * FaceMap.Smooth(0.30f, 0.62f, down) * Math.Max(0, -Vector3.Normalize(cloth.Points[chain[c]].At with { Y = 0 }).Z));
            for (int c = 0; c < chain.Count; c++)
            {
                int before = closed ? (c + chain.Count - 1) % chain.Count : Math.Max(0, c - 1), after = closed ? (c + 1) % chain.Count : Math.Min(chain.Count - 1, c + 1);
                float w = Math.Max(0.5f * wide[c] + 0.25f * (wide[before] + wide[after]), wide[c] - 0.004f);
                reach[c] = w;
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
            Vector3 right = Vector3.Normalize(Vector3.Cross(Vector3.UnitY, at.Out)), up = Vector3.Cross(at.Out, right), centre = at.At + at.Out * 0.0005f;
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
