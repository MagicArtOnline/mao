using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>How a garment is worn. All functions get a place on the average body.</summary>
public sealed record Fit
{
    /// <summary>1 as it was sewn; less draws the cloth to the body, more lets it out.</summary>
    public required Func<Vector3, float> Ease { get; init; }
    /// <summary>Metres that must stay free under the cloth.</summary>
    public float Gap { get; init; } = 0.004f;
    /// <summary>More of that round the legs, for a step.</summary>
    public float Stride { get; init; }
    /// <summary>More of that in places, as at the knee, where a full leg swells when it bends.</summary>
    public Func<Vector3, float>? Room { get; init; }
    /// <summary>Under a coat or in a boot cloth is pressed flat: it stands off no further than about this.</summary>
    public Func<Vector3, float>? Most { get; init; }
    /// <summary>Where the clothes below are hidden for certain and need no room, as trousers deep in a boot.</summary>
    public Func<Vector3, bool>? Swallows { get; init; }
    /// <summary>It bends exactly where the skin under it does.</summary>
    public bool Close { get; init; }
    /// <summary>What must fit under it in the stance, not only at rest: the hanging arms, for a cloak.</summary>
    public Girth? Over { get; init; }
    /// <summary>Turns a part of the garment round the body by this angle, as when a coat is opened.</summary>
    public Func<byte, Vector3, float>? Turned { get; init; }
}

/// <summary>
/// Puts baked garments on one shaped body. For every point: the places of the body's surface it goes with are averaged softly, and the distances
/// it had from that average on the dress forms are mixed by how similar this body is to each form. Then two plain corrections: no point may lie
/// inside the body, and none inside a garment put on before. No cage or proxy surface is built or stored.
/// </summary>
public sealed class Dresser
{
    private readonly BodyData _body;
    private readonly Vector3[] _skin, _out;
    private readonly float[] _shares;
    /// <summary>How far the clothes already worn stand off each point of the body's cloth surface.</summary>
    private readonly float[] _worn;
    private readonly Vector3 _axis;
    private readonly int[] _triangles;
    /// <summary>The same below the crotch, round both legs.</summary>
    private readonly Girth _round;
    /// <summary>The dress forms are of middle height; folds and room grow with a person.</summary>
    private readonly float _size;
    private readonly BodyPlan _plan;

    public Dresser(BodyData body, int[] clothTriangles, ShapedBody shaped, IReadOnlyList<float[]> forms)
    {
        _body = body;
        _skin = [.. shaped.Points.Skip(body.ClothFirst).Take(body.ClothCount)];
        _out = MeshPart.Normals(body.ClothCount, i => _skin[i], clothTriangles);
        _shares = DressForms.Shares(DressForms.Measure(body, shaped), forms);
        _worn = new float[body.ClothCount];
        _triangles = clothTriangles;
        _plan = new BodyPlan(body);
        _size = shaped.Height / DressForms.Height;
        Vector3 pelvis = shaped.Points[body.Joint("pelvis")], thigh = shaped.Points[body.Joint("thigh_l")];
        _round = new Girth(thigh.Y, pelvis.Z);
        _axis = shaped.Points[body.Joint("spine_01")] with { X = 0 };
    }

    public SewnCloth PutOn(GarmentData g, Fit fit)
    {
        const int holds = ClothesData.Holds;
        int n = g.Home.Length;
        var at = new Vector3[n];
        for (int i = 0; i < n; i++)
        {
            Vector3 middle = default, normal = default, off = default;
            for (int k = holds * i; k < holds * (i + 1); k++)
            {
                middle += g.Share[k] * _skin[g.Hold[k]];
                normal += g.Share[k] * _out[g.Hold[k]];
            }
            for (int f = 0; f < _shares.Length; f++) off += _shares[f] * _size * g.Off[f][i];
            normal = Vector3.Normalize(normal);
            float high = Vector3.Dot(off, normal), to = high > 0 ? high * fit.Ease(g.Home[i]) : high;
            if (to > 0 && fit.Most is { } most) to /= 1 + to / most(g.Home[i]);
            at[i] = middle + off + normal * (to - high);
            if (fit.Turned?.Invoke(g.Part[i], g.Home[i]) is { } turn && turn != 0) at[i] = Vector3.Transform(at[i] - _axis, Quaternion.CreateFromAxisAngle(Vector3.UnitY, turn)) + _axis;
        }
        Clear(g, at, fit);
        Remember(g, at);
        SewnCloth cloth = SewnCloth.Of(g, at);
        if (fit.Close) for (int i = 0; i < n; i++) cloth.Points[i] = cloth.Points[i] with { Bind = Under(g, i, at[i]) };
        cloth.SetOut();
        return cloth;
    }

    /// <summary>The bones of the skin that lies under a point on this body. Cloth sags on a full one, away from the places it was sewn over.</summary>
    private Bind Under(GarmentData g, int i, Vector3 at)
    {
        int[] holds = g.Hold[(ClothesData.Holds * i)..(ClothesData.Holds * (i + 1))].Select(h => (int)h).OrderBy(s => Vector3.DistanceSquared(_skin[s], at)).ToArray();
        float near = Vector3.DistanceSquared(_skin[holds[0]], at), all = 1;
        Bind bind = BodyMeshes.BindOf(_body, _body.ClothFirst + holds[0]);
        foreach (int s in holds.Skip(1))
        {
            float w = MathF.Exp((near - Vector3.DistanceSquared(_skin[s], at)) / 0.0002f);
            all += w;
            bind = Bind.Mix(bind, BodyMeshes.BindOf(_body, _body.ClothFirst + s), w / all);
        }
        return bind;
    }

    /// <summary>Lifts points that lie too deep, and their neighbours a little less, so that no dent or spike is left.</summary>
    private void Clear(GarmentData g, Vector3[] at, Fit fit)
    {
        const int holds = ClothesData.Holds;
        int wholes = g.Whole.Max() + 1;
        for (int round = 0; round < 3; round++)
        {
            var lift = new float[wholes];
            var way = new Vector3[at.Length];
            for (int i = 0; i < at.Length; i++)
            {
                float gap = fit.Gap + (fit.Room?.Invoke(g.Home[i]) ?? 0) + (g.Part[i] == ClothPart.Cord ? 0.0035f : 0);
                bool swallows = fit.Swallows?.Invoke(g.Home[i]) ?? false;
                float worst = 0, near = float.MaxValue, below = 0;
                float Under(int s) => swallows ? 0 : _worn[s];
                for (int k = holds * i; k < holds * (i + 1); k++)
                {
                    int s = g.Hold[k];
                    Vector3 to = at[i] - _skin[s];
                    float high = Vector3.Dot(to, _out[s]), aside = (to - _out[s] * high).LengthSquared();
                    if (aside < near) (near, way[i], below) = (aside, _out[s], aside < 0.0012f ? Under(s) + gap - high : 0);
                    if (aside < 0.0004f) worst = Math.Max(worst, Under(s) + gap - high);
                }
                if (_round.Inside(at[i]) + gap + fit.Stride * FaceMap.Smooth(-0.06f, -0.20f, g.Home[i].Y) is var inside && inside > gap && inside > Math.Max(worst, below) && Hangs(g, i)) (worst, way[i]) = (inside, _round.Way(at[i]));
                if (fit.Over is { } over && over.Inside(at[i]) + gap is var into && into > gap && into > Math.Max(worst, below)) (worst, way[i]) = (into, over.Way(at[i]));
                lift[g.Whole[i]] = Math.Max(lift[g.Whole[i]], Math.Max(worst, below));
            }
            if (lift.Max() < 0.0002f) return;
            // skirts and coats are pushed out in a wide, soft bow
            bool wide = g.Name is "skirt" or "coat";
            float keep = wide ? 0.70f : 0.55f;
            for (int pass = 0; pass < (wide ? 6 : 3); pass++)
            {
                var soft = (float[])lift.Clone();
                for (int t = 0; t < g.Triangles.Length; t++)
                {
                    int a = g.Whole[g.Triangles[t]], b = g.Whole[g.Triangles[t % 3 == 2 ? t - 2 : t + 1]];
                    soft[a] = Math.Max(soft[a], keep * lift[b]);
                    soft[b] = Math.Max(soft[b], keep * lift[a]);
                }
                lift = soft;
            }
            var whole = new Vector3[wholes];
            for (int i = 0; i < at.Length; i++) whole[g.Whole[i]] += way[i];
            for (int i = 0; i < at.Length; i++)
                if (lift[g.Whole[i]] > 0) at[i] += Vector3.Normalize(whole[g.Whole[i]]) * lift[g.Whole[i]];
        }
    }

    /// <summary>Round the legs, and not a sleeve or a foot.</summary>
    private bool Hangs(GarmentData g, int i) => g.Name is not ("boots" or "shoes" or "trousers") && _plan.Arm(g.Home[i]) < 0;

    private void Remember(GarmentData g, Vector3[] at)
    {
        _round.Add(at, [.. g.Triangles.Select(t => (int)t)], i => _plan.Arm(g.Home[i]) < 0);
        for (int i = 0; i < at.Length; i++)
            for (int k = ClothesData.Holds * i; k < ClothesData.Holds * (i + 1); k++)
            {
                int s = g.Hold[k];
                Vector3 to = at[i] - _skin[s];
                float high = Vector3.Dot(to, _out[s]);
                if ((to - _out[s] * high).LengthSquared() < 0.0006f) _worn[s] = Math.Max(_worn[s], Math.Min(high, 0.09f));
            }
        // the points of cloth and body do not lie on each other: what lies between two covered places is covered too
        for (int round = 0; round < 2; round++)
        {
            var wide = (float[])_worn.Clone();
            for (int t = 0; t < _triangles.Length; t++)
            {
                int a = _triangles[t], b = _triangles[t % 3 == 2 ? t - 2 : t + 1];
                if (_worn[a] == 0) wide[a] = Math.Max(wide[a], 0.9f * _worn[b]);
                if (_worn[b] == 0) wide[b] = Math.Max(wide[b], 0.9f * _worn[a]);
            }
            wide.CopyTo(_worn, 0);
        }
    }

    /// <summary>A ring round a garment at a height of the average body, evenly spread from the front over the left side. The cloth is drawn in below it.</summary>
    public (Vector3 At, Vector3 Out, Vector3 Home, Bind Bind)[] Gird(MeshPart cloth, float height, float half, int count)
    {
        int[] waist = [.. Enumerable.Range(0, _skin.Length).Where(s => Math.Abs(_body.Reference[_body.ClothFirst + s].Y - height) < 0.022f && _plan.Arm(_body.Reference[_body.ClothFirst + s]) <= 0)];
        Vector3 middle = _axis with { Y = waist.Average(s => _skin[s].Y) };
        (float Turn, float Far) Round(Vector3 p) => (MathF.Atan2(p.X - middle.X, p.Z - middle.Z), new Vector2(p.X - middle.X, p.Z - middle.Z).Length());
        int[] trunk = [.. Enumerable.Range(0, cloth.Points.Count).Where(i => cloth.Points[i].Place is var h && _plan.Arm(new(h.X, h.Y, h.Z)) <= 0 && Math.Abs(cloth.Points[i].At.Y - middle.Y) < half + 0.13f)];
        var near = trunk.Where(i => Math.Abs(cloth.Points[i].At.Y - middle.Y) < half + 0.008f && cloth.Points[i].Paint.Z == 0).Select(i => Round(cloth.Points[i].At)).ToArray();
        var far = new float[count];
        for (int c = 0; c < count; c++)
        {
            float turn = c * MathF.Tau / count, sum = 0, all = 0;
            foreach ((float t, float f) in near)
            {
                // a strap lies on the folds rather than on their mean
                float d = MathF.IEEERemainder(t - turn, MathF.Tau), w = MathF.Exp(-d * d / 0.03f + f * 60);
                (sum, all) = (sum + w * f, all + w);
            }
            far[c] = sum / all;
        }
        float Far(float turn)
        {
            float at = (turn + MathF.Tau) % MathF.Tau / MathF.Tau * count;
            int c = (int)at;
            return far[c % count] + (far[(c + 1) % count] - far[c % count]) * (at - c);
        }
        foreach (int i in trunk)
        {
            MeshPoint p = cloth.Points[i];
            (float turn, float f) = Round(p.At);
            float most = Far(turn) + Math.Max(0, Math.Abs(p.At.Y - middle.Y) - half - 0.003f) * 0.55f;
            if (f > most) cloth.Points[i] = p with { At = p.At - new Vector3(MathF.Sin(turn), 0, MathF.Cos(turn)) * (f - most) };
        }
        return [.. Enumerable.Range(0, count).Select(c =>
        {
            float turn = c * MathF.Tau / count;
            var way = new Vector3(MathF.Sin(turn), 0, MathF.Cos(turn));
            int s = waist.MinBy(n => Math.Abs(MathF.IEEERemainder(Round(_skin[n]).Turn - turn, MathF.Tau)));
            return (middle + way * far[c], way, _body.Reference[_body.ClothFirst + s], BodyMeshes.BindOf(_body, _body.ClothFirst + s));
        })];
    }
}
