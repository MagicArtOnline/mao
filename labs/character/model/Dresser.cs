using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>How a garment is worn. All functions get a place on the average body.</summary>
public sealed record Fit
{
    /// <summary>1 as it was sewn; less draws the cloth to the body, more lets it out.</summary>
    public required Func<Vector3, float> Ease { get; init; }
    /// <summary>Metres that must stay free under the cloth.</summary>
    public float Gap { get; init; } = 0.004f;
    /// <summary>Under a coat or in a boot cloth is pressed flat: it stands off no further than about this.</summary>
    public Func<Vector3, float>? Most { get; init; }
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

    public Dresser(BodyData body, int[] clothTriangles, ShapedBody shaped, IReadOnlyList<float[]> forms)
    {
        _body = body;
        _skin = [.. shaped.Points.Skip(body.ClothFirst).Take(body.ClothCount)];
        _out = MeshPart.Normals(body.ClothCount, i => _skin[i], clothTriangles);
        _shares = DressForms.Shares(DressForms.Measure(body, shaped), forms);
        _worn = new float[body.ClothCount];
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
            for (int f = 0; f < _shares.Length; f++) off += _shares[f] * g.Off[f][i];
            normal = Vector3.Normalize(normal);
            float high = Vector3.Dot(off, normal), to = high > 0 ? high * fit.Ease(g.Home[i]) : high;
            if (to > 0 && fit.Most is { } most) to /= 1 + to / most(g.Home[i]);
            at[i] = middle + off + normal * (to - high);
            if (fit.Turned?.Invoke(g.Part[i], g.Home[i]) is { } turn && turn != 0) at[i] = Vector3.Transform(at[i] - _axis, Quaternion.CreateFromAxisAngle(Vector3.UnitY, turn)) + _axis;
        }
        Clear(g, at, fit.Gap);
        Remember(g, at);
        SewnCloth cloth = SewnCloth.Of(g, at);
        cloth.SetOut();
        return cloth;
    }

    /// <summary>Lifts points that lie too deep, and their neighbours a little less, so that no dent or spike is left.</summary>
    private void Clear(GarmentData g, Vector3[] at, float gap)
    {
        const int holds = ClothesData.Holds;
        int wholes = g.Whole.Max() + 1;
        for (int round = 0; round < 3; round++)
        {
            var lift = new float[wholes];
            var way = new Vector3[at.Length];
            for (int i = 0; i < at.Length; i++)
            {
                float worst = 0, near = float.MaxValue;
                for (int k = holds * i; k < holds * (i + 1); k++)
                {
                    int s = g.Hold[k];
                    Vector3 to = at[i] - _skin[s];
                    float high = Vector3.Dot(to, _out[s]), aside = (to - _out[s] * high).LengthSquared();
                    if (aside < near) (near, way[i]) = (aside, _out[s]);
                    if (aside < 0.0004f) worst = Math.Max(worst, _worn[s] + gap - high);
                }
                lift[g.Whole[i]] = Math.Max(lift[g.Whole[i]], worst);
            }
            if (lift.Max() < 0.0002f) return;
            for (int pass = 0; pass < 3; pass++)
            {
                var soft = (float[])lift.Clone();
                for (int t = 0; t < g.Triangles.Length; t++)
                {
                    int a = g.Whole[g.Triangles[t]], b = g.Whole[g.Triangles[t % 3 == 2 ? t - 2 : t + 1]];
                    soft[a] = Math.Max(soft[a], 0.55f * lift[b]);
                    soft[b] = Math.Max(soft[b], 0.55f * lift[a]);
                }
                lift = soft;
            }
            var whole = new Vector3[wholes];
            for (int i = 0; i < at.Length; i++) whole[g.Whole[i]] += way[i];
            for (int i = 0; i < at.Length; i++)
                if (lift[g.Whole[i]] > 0) at[i] += Vector3.Normalize(whole[g.Whole[i]]) * lift[g.Whole[i]];
        }
    }

    private void Remember(GarmentData g, Vector3[] at)
    {
        for (int i = 0; i < at.Length; i++)
            for (int k = ClothesData.Holds * i; k < ClothesData.Holds * (i + 1); k++)
            {
                int s = g.Hold[k];
                Vector3 to = at[i] - _skin[s];
                float high = Vector3.Dot(to, _out[s]);
                if ((to - _out[s] * high).LengthSquared() < 0.0006f) _worn[s] = Math.Max(_worn[s], Math.Min(high, 0.09f));
            }
    }

    /// <summary>A ring round the clothes already worn, at a height of the average body: evenly spread from the front over the left side.</summary>
    public (Vector3 At, Vector3 Out, Vector3 Home, Bind Bind)[] Ring(BodyPlan plan, float height, int count)
    {
        var near = new List<(float Turn, float Far, int Point)>();
        float level = 0;
        for (int s = 0; s < _skin.Length; s++)
        {
            Vector3 home = _body.Reference[_body.ClothFirst + s];
            if (Math.Abs(home.Y - height) > 0.022f || plan.Arm(home) > 0) continue;
            Vector3 p = _skin[s] + _out[s] * _worn[s] - _axis;
            near.Add((MathF.Atan2(p.X, p.Z), new Vector2(p.X, p.Z).Length(), s));
            level += _skin[s].Y;
        }
        level /= near.Count;
        var far = new float[count];
        for (int c = 0; c < count; c++)
        {
            float turn = c * MathF.Tau / count, sum = 0, all = 0;
            foreach ((float t, float f, _) in near)
            {
                float d = MathF.IEEERemainder(t - turn, MathF.Tau), w = MathF.Exp(-d * d / 0.02f);
                (sum, all) = (sum + w * f, all + w);
            }
            far[c] = sum / all;
        }
        return [.. Enumerable.Range(0, count).Select(c =>
        {
            float turn = c * MathF.Tau / count;
            var way = new Vector3(MathF.Sin(turn), 0, MathF.Cos(turn));
            int s = near.MinBy(n => Math.Abs(MathF.IEEERemainder(n.Turn - turn, MathF.Tau))).Point;
            return (_axis with { Y = level } + way * far[c], way, _body.Reference[_body.ClothFirst + s], BodyMeshes.BindOf(_body, _body.ClothFirst + s));
        })];
    }
}
