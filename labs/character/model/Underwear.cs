using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>What everyone wears below everything else. It is part of the body's own surface, not one of the baked garments, and cannot be taken off.</summary>
public sealed class Underwear
{
    private readonly BodyData _body;
    /// <summary>For every point of the underwear, the drawn skin beside it on the average body.</summary>
    private readonly int[][] _skinBeside;
    /// <summary>For the band under the chest the skin just below it, and for the waistband the skin just above it.</summary>
    private readonly int[][] _bandSkin;

    public Underwear(BodyData body)
    {
        _body = body;
        var plan = new BodyPlan(body);
        int[] drawn = [.. body.SkinTriangles.Distinct()];
        _skinBeside = [.. Enumerable.Range(body.UnderwearFirst, body.PointCount - body.UnderwearFirst).Select(u => drawn.Where(s => Vector3.DistanceSquared(body.Reference[u], body.Reference[s]) < 0.0016f).ToArray())];
        int[] below = [.. drawn.Where(s => body.Reference[s].Y is > 0.22f and < 0.285f && plan.Arm(body.Reference[s]) < 0)];
        int[] above = [.. drawn.Where(s => body.Reference[s].Y is > 0.13f and < 0.18f && plan.Arm(body.Reference[s]) < 0)];
        _bandSkin = [.. Enumerable.Range(body.UnderwearFirst, body.PointCount - body.UnderwearFirst).Select(u => HemHold(body.Reference[u].Y) <= 0 ? [] : (body.Reference[u].Y > 0.2f ? below : above).OrderBy(s => Vector3.DistanceSquared(body.Reference[u], body.Reference[s])).Take(6).ToArray())];
    }

    /// <summary>How closely the underwear follows the skin beside its two middle hems, by height on the average body.</summary>
    private static float HemHold(float y) => y > 0.2f ? FaceMap.Smooth(0.40f, 0.27f, y) : FaceMap.Smooth(0.03f, 0.13f, y);

    public Garment Make(ShapedBody shaped)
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
        for (int i = 0; i < lift.Length; i++) part.Points[i] = part.Points[i] with { At = part.Points[i].At + part.Points[i].Normal * lift[i], Paint = Trims.Paint(Slot.Underwear) };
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
}
