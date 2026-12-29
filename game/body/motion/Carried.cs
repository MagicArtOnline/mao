using Godot;

namespace MAO.WorldLab.Body;

/// <summary>
/// The weight of the body above its feet. Speed changes at once in this game; here the hips, the trunk and the arms take the time that the
/// player's shape does not: they stay behind at a start, run on at a stop, lean into a turn, sink at a landing and reel from a shove.
/// All vectors are in the world; Lean and the rest hand them over in the axes of the figure.
/// </summary>
public sealed class Carried
{
    /// <summary>What one m/s of change does: to the hips (m/s), to the arms (arm lengths/s), and to the lean (degrees).</summary>
    private const float HipKick = 0.40f, ArmKick = 0.62f, LeanAhead = 2.9f, LeanAside = 3.4f;
    private const float LeanMost = 19, HipMost = 0.10f, ArmMost = 0.42f;
    /// <summary>A shove of 1 m/s starts a reel of this many degrees a second.</summary>
    private const float ShoveKick = 62;
    private const float SlowRate = 6.5f;

    private readonly Spring _hips = new(130, 15), _arms = new(75, 8.5f), _reel = new(85, 10), _sink = new(210, 17);
    private Vector3 _velocity, _slow;

    /// <summary>The way he has been going lately (m/s, flat).</summary>
    public Vector3 Slow => _slow;
    /// <summary>How far the knees give (m), and how fast the body is going down in them.</summary>
    public float Sunk => Mathf.Clamp(-_sink.Value.Y, -0.05f, 0.34f);

    public void StartAfresh()
    {
        foreach (Spring spring in new[] { _hips, _arms, _reel, _sink }) (spring.Value, spring.Speed) = (Vector3.Zero, Vector3.Zero);
        (_velocity, _slow) = (Vector3.Zero, Vector3.Zero);
    }

    public void Land(float speed) => _sink.Speed += Vector3.Down * Mathf.Clamp(speed * 0.62f, 0.7f, 4.6f);

    /// <summary>A foot comes down at a run: a small give of the knee.</summary>
    public void Step(float strength) => _sink.Speed += Vector3.Down * 0.28f * strength;

    public void Shove(Vector3 speed)
    {
        Vector3 flat = (speed with { Y = 0 }).LimitLength(8);
        _reel.Speed += Vector3.Up.Cross(flat) * ShoveKick;
        _hips.Speed += flat * 0.08f;
        _arms.Speed -= flat * 0.8f;
        _sink.Speed += Vector3.Down * flat.Length() * 0.16f;
    }

    public void Advance(Vector3 velocity, bool grounded, float delta)
    {
        Vector3 flat = velocity with { Y = 0 }, change = flat - _velocity;
        _velocity = flat;
        if (grounded) _hips.Speed -= change * HipKick;
        _arms.Speed -= change * ArmKick;
        _slow = _slow.Lerp(flat, Turns.Share(SlowRate, delta));
        foreach (Spring spring in new[] { _hips, _arms, _reel, _sink }) spring.Advance(Vector3.Zero, delta);
    }

    /// <summary>Puts it all on a pose. yaw: the way the figure faces, in degrees.</summary>
    public void On(ref Figure f, float yaw, float legLength)
    {
        Quaternion back = Turns.About(Vector3.Up, -yaw);
        Vector3 pull = back * (_velocity - _slow), hips = back * _hips.Value.LimitLength(HipMost), arms = back * _arms.Value.LimitLength(ArmMost), reel = back * _reel.Value;
        float ahead = Mathf.Clamp(pull.Z * LeanAhead, -LeanMost, LeanMost), aside = Mathf.Clamp(-pull.X * LeanAside, -LeanMost, LeanMost);
        f.Hips += new Vector3(ahead * 0.65f, 0, aside * 0.7f) + reel.LimitLength(24) * 0.45f;
        f.Chest += new Vector3(ahead * 0.5f, 0, aside * 0.35f) + reel.LimitLength(24) * 0.65f;
        f.Shift += hips / legLength;
        float down = Sunk;
        f.Shift.Y -= down / legLength;
        f.Hips.X += down * 70;
        f.Chest.X += down * 45;
        // arms keep the way they had, whatever the trunk does
        Vector3 thrown = new(0.7f * Mathf.Max(down, 0), 0.9f * Mathf.Max(down, 0), 0);
        f.LeftArm.Hand += new Vector3(arms.X, 0, arms.Z) + thrown;
        f.RightArm.Hand += new Vector3(-arms.X, 0, arms.Z) + thrown;
    }
}
