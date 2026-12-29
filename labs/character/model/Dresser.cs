using System.Numerics;

namespace MAO.CharacterLab.Model;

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

    public Dresser(BodyData body, int[] clothTriangles, ShapedBody shaped, IReadOnlyList<float[]> forms)
    {
        _body = body;
        _skin = [.. shaped.Points.Skip(body.ClothFirst).Take(body.ClothCount)];
        _out = MeshPart.Normals(body.ClothCount, i => _skin[i], clothTriangles);
        _shares = DressForms.Shares(DressForms.Measure(body, shaped), forms);
        _worn = new float[body.ClothCount];
    }

    /// <param name="ease">1 as it was sewn; less draws the cloth to the body, more lets it out.</param>
    /// <param name="gap">Metres that must stay free under the cloth.</param>
    /// <param name="most">Under a coat cloth is pressed flat: it never stands off further than about this.</param>
    public SewnCloth PutOn(GarmentData g, float ease, float gap, float most = float.MaxValue)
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
            float high = Vector3.Dot(off, normal), to = high > 0 ? high * ease : high;
            if (to > 0 && most < 1) to /= 1 + to / most;
            at[i] = middle + off + normal * (to - high);
        }
        Clear(g, at, gap);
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
}
