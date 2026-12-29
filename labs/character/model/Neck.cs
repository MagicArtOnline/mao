using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>The neck of one body as a collar sees it: how far the skin is from the middle, by height and direction.</summary>
public sealed class Neck
{
    private const int Turns = 24, Levels = 16;
    private const float Low = 0.42f, High = 0.62f;
    private readonly float[,] _far = new float[Levels, Turns];
    private readonly float _bottom, _top;
    private readonly Vector3 _low, _high;

    public Neck(BodyData body, ShapedBody shaped, BodyPlan plan)
    {
        int[] near = [.. body.SkinTriangles.Distinct().Where(i => body.Reference[i] is var h && h.Y is > Low - 0.02f and < High + 0.02f && Math.Abs(h.X) < 0.13f && plan.Arm(h) < 0)];
        (_low, _high) = (shaped.Points[body.Joint("neck_01")], shaped.Points[body.Joint("head")]);
        (_bottom, _top) = (near.Min(i => shaped.Points[i].Y), near.Max(i => shaped.Points[i].Y));
        for (int level = 0; level < Levels; level++)
            for (int turn = 0; turn < Turns; turn++)
            {
                float y = _bottom + (_top - _bottom) * level / (Levels - 1), a = turn * MathF.Tau / Turns, sum = 0, all = 1e-9f;
                foreach (int i in near)
                {
                    Vector3 p = shaped.Points[i];
                    float d = MathF.IEEERemainder(Turn(p) - a, MathF.Tau), e = (p.Y - y) / 0.010f, w = MathF.Exp(-d * d / 0.05f - e * e);
                    Vector3 to = p - Middle(p.Y);
                    (sum, all) = (sum + w * new Vector2(to.X, to.Z).Length(), all + w);
                }
                _far[level, turn] = sum / all;
            }
    }

    private Vector3 Middle(float y) => (_low + (_high - _low) * ((y - _low.Y) / (_high.Y - _low.Y))) with { X = 0, Y = y };

    public float Turn(Vector3 at)
    {
        Vector3 to = at - Middle(at.Y);
        return MathF.Atan2(to.X, to.Z);
    }

    public Vector3 Way(float turn) => new(MathF.Sin(turn), 0, MathF.Cos(turn));

    private float Far(float y, float turn)
    {
        float l = Math.Clamp((y - _bottom) / (_top - _bottom), 0, 1) * (Levels - 1), t = (turn / MathF.Tau + 1) % 1 * Turns;
        int l0 = Math.Min((int)l, Levels - 2), t0 = (int)t % Turns, t1 = (t0 + 1) % Turns;
        float u = l - l0, v = t - MathF.Floor(t);
        return (_far[l0, t0] * (1 - v) + _far[l0, t1] * v) * (1 - u) + (_far[l0 + 1, t0] * (1 - v) + _far[l0 + 1, t1] * v) * u;
    }

    /// <summary>A place above a point of the neck opening that comes closer to the skin the higher it lies.</summary>
    public Vector3 Beside(Vector3 from, float lift, float off, float room)
    {
        Vector3 to = from - Middle(from.Y);
        float turn = Turn(from), start = new Vector2(to.X, to.Z).Length(), y = from.Y + lift;
        float skin = Far(y, turn) + room, t = FaceMap.Smooth(0, 0.026f, Math.Max(0, lift));
        return Middle(y) + Way(turn) * (Math.Max(start * (1 - t) + skin * t, skin) + off);
    }
}
