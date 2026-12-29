using Godot;

namespace MAO.WorldLab.Body;

/// <summary>The ground under a point: its height and which way it faces, or null when there is none near.</summary>
public delegate (Vector3 At, Vector3 Normal)? FindGround(Vector3 near);

/// <summary>
/// Legs on the ground, from standing to running. A foot that stands stays where it stands in the world until it is lifted; a lifted foot
/// goes to where it will be needed. So feet do not slide at any speed, direction or turn, and they find slopes and steps by themselves.
/// </summary>
public sealed class Gait(Rig rig)
{
    /// <summary>Under this speed (m/s) the body stands and only puts its feet right.</summary>
    private const float Moving = 0.35f;
    /// <summary>A standing foot is put right when it is this far (m) or this much turned (degrees) from where it belongs.</summary>
    private const float FootOff = 0.14f, FootTurned = 32;
    private const float StepTime = 0.26f;
    /// <summary>The leg length the strides were set for, and the share of the ground covered on a foot that lies ahead of the hips.</summary>
    private const float UsualLeg = 0.85f, Lead = 0.40f;

    private sealed class Foot
    {
        public bool Left, Down = true, Stepping;
        public Vector3 At, From, Normal = Vector3.Up;
        public float Yaw, FromYaw, Time, Pitch, Toes, Lift;
    }

    private readonly Foot _left = new() { Left = true }, _right = new();
    private float _phase;
    private bool _moving, _placed;

    /// <summary>How much of the pose is walking or running (0..1), and how far the hips have to come down for the lower foot (m).</summary>
    public float Amount { get; private set; }
    public float Drop { get; private set; }
    /// <summary>Where the ball of each foot is, for tests.</summary>
    public Vector3 FootAt(bool left) => (left ? _left : _right).At;
    public bool FootDown(bool left) => (left ? _left : _right).Down;

    private static float Stride(float speed) => speed < 4 ? 0.6f + 0.525f * speed : 2.7f + 0.5f * (speed - 4);
    private static float Duty(float speed) => speed < 4 ? Mathf.Lerp(0.64f, 0.36f, Turns.Ease(1.4f, 4, speed)) : Mathf.Lerp(0.36f, 0.27f, Turns.Ease(4, 7, speed));
    private static float LiftHeight(float speed) => Mathf.Lerp(0.07f, 0.34f, Turns.Ease(1, 7, speed));

    /// <summary>The body was put somewhere else: the feet come along, or start afresh.</summary>
    public void Shift(Vector3 by)
    {
        foreach (Foot foot in new[] { _left, _right }) (foot.At, foot.From) = (foot.At + by, foot.From + by);
    }

    /// <summary>In the air the feet have no place. They get one again at the first Advance after this.</summary>
    public void Lose() => _placed = false;

    public void Advance(Vector3 root, float yaw, float feetYaw, Vector3 velocity, float delta, FindGround ground)
    {
        Vector3 flat = velocity with { Y = 0 };
        float speed = flat.Length(), scale = rig.LegLength / UsualLeg;
        if (!_placed)
        {
            foreach (Foot foot in new[] { _left, _right }) Place(foot, Home(foot, root, yaw), feetYaw, ground);
            _placed = true;
            _moving = false;
        }
        bool moving = speed > Moving;
        float duty = Duty(speed), rate = speed / (Stride(speed) * scale);
        if (moving && !_moving) _phase = Behind(flat) ? duty : duty + 0.5f;
        if (moving) _phase = Mathf.PosMod(_phase + rate * delta, 1);
        _moving = moving;
        Amount = Mathf.Lerp(Amount, moving ? 1 : 0, Turns.Share(moving ? 14 : 9, delta));
        foreach (Foot foot in new[] { _left, _right })
        {
            Vector3 home = Home(foot, root, yaw);
            if (moving) Cycle(foot, Mathf.PosMod(_phase + (foot.Left ? 0 : 0.5f), 1), home, feetYaw, flat, speed, duty, rate, ground);
            else Stand(foot, foot.Left ? _right : _left, home, feetYaw, delta, ground);
        }
        float lowest = Mathf.Min(_left.At.Y - _left.Lift, _right.At.Y - _right.Lift) - root.Y;
        Drop = Mathf.Lerp(Drop, Mathf.Clamp(-lowest, 0, 0.4f), Turns.Share(14, delta));
    }

    /// <summary>True when the left foot is the one further back along the way, which is the one to lift first.</summary>
    private bool Behind(Vector3 way) => (_left.At - _right.At).Dot(way) <= 0;

    private Vector3 Home(Foot foot, Vector3 root, float yaw) => root + Turns.About(Vector3.Up, yaw) * rig.Home(foot.Left);

    private void Cycle(Foot foot, float phase, Vector3 home, float yaw, Vector3 velocity, float speed, float duty, float rate, FindGround ground)
    {
        float quick = Turns.Ease(1.5f, 4, speed);
        Vector3 ahead = velocity * (duty / rate * Lead);
        foot.Stepping = false;
        if (phase < duty)
        {
            // too far for the leg, after a sharp turn or a push: this step is over
            bool lost = foot.Down && (foot.At - home with { Y = foot.At.Y }).Length() > rig.LegLength * 0.95f;
            if (!foot.Down || lost) Place(foot, home + ahead * (1 - phase / duty / Lead * 0.5f), yaw, ground);
            float t = phase / duty;
            float strike = Mathf.Lerp(-16, -4, Turns.Ease(4, 7, speed)) * Turns.Ease(0.16f, 0, t), off = Mathf.Lerp(34, 48, quick) * Turns.Ease(0.45f, 1, t);
            (foot.Pitch, foot.Toes, foot.Lift) = (strike + off, off * 0.8f, 0);
            return;
        }
        if (foot.Down) (foot.Down, foot.From, foot.FromYaw) = (false, foot.At, foot.Yaw);
        float s = (phase - duty) / (1 - duty);
        Vector3 goal = home + velocity * ((1 - duty) * (1 - s) / rate) + ahead;
        var found = ground(goal);
        if (found is { } there) (goal, foot.Normal) = (there.At, foot.Normal.Lerp(there.Normal, 0.2f).Normalized());
        float go = s * s * (3 - 2 * s) * 0.55f + s * 0.45f;
        foot.Lift = LiftHeight(speed) * rig.LegLength * Mathf.Sin(Mathf.Pi * Mathf.Pow(s, 0.75f));
        foot.At = foot.From.Lerp(goal, go) + Vector3.Up * foot.Lift;
        foot.Yaw = Between(foot.FromYaw, yaw, s);
        float leave = Mathf.Lerp(34, 48, quick), high = Mathf.Lerp(40, 82, Turns.Ease(2, 7, speed)), strikeAt = Mathf.Lerp(-16, -4, Turns.Ease(4, 7, speed));
        foot.Pitch = Mathf.Lerp(Mathf.Lerp(leave, high, Turns.Ease(0, 0.3f, s)), strikeAt, Turns.Ease(0.3f, 0.95f, s));
        foot.Toes = leave * 0.8f * Turns.Ease(0.3f, 0, s);
    }

    private void Stand(Foot foot, Foot other, Vector3 home, float yaw, float delta, FindGround ground)
    {
        if (!foot.Stepping)
        {
            bool off = (foot.At - home with { Y = foot.At.Y }).Length() > FootOff || Mathf.Abs(Off(foot.Yaw, yaw)) > FootTurned;
            if (foot.Down && (!off || other.Stepping || !other.Down)) { Settle(foot, delta); return; }
            (foot.Stepping, foot.Down, foot.From, foot.FromYaw, foot.Time) = (true, false, foot.At, foot.Yaw, 0);
        }
        foot.Time = Mathf.Min(foot.Time + delta / StepTime, 1);
        Vector3 goal = home;
        if (ground(home) is { } there) (goal, foot.Normal) = (there.At, there.Normal);
        float go = Turns.Ease(0, 1, foot.Time);
        // a foot that was already in the air when the body stopped only comes down
        foot.Lift = Mathf.Sin(Mathf.Pi * go) * 0.06f;
        foot.At = foot.From.Lerp(goal, go) + Vector3.Up * foot.Lift;
        foot.Yaw = Between(foot.FromYaw, yaw, go);
        Settle(foot, delta);
        if (foot.Time >= 1) (foot.Stepping, foot.Down, foot.Lift, foot.At) = (false, true, 0, goal);
    }

    private static void Settle(Foot foot, float delta)
    {
        float share = Turns.Share(14, delta);
        (foot.Pitch, foot.Toes) = (Mathf.Lerp(foot.Pitch, 0, share), Mathf.Lerp(foot.Toes, 0, share));
    }

    private static void Place(Foot foot, Vector3 at, float yaw, FindGround ground)
    {
        (foot.Down, foot.Stepping, foot.Yaw, foot.At, foot.Lift) = (true, false, yaw, at, 0);
        if (ground(at) is { } there) (foot.At, foot.Normal) = (there.At, there.Normal);
        else foot.Normal = Vector3.Up;
    }

    /// <summary>Degrees from one heading to another, the short way.</summary>
    public static float Off(float from, float to) => Mathf.PosMod(to - from + 180, 360) - 180;

    private static float Between(float from, float to, float t) => from + Off(from, to) * t;

    /// <summary>The trunk, arms and legs of this moment over the pose of standing.</summary>
    public Figure Pose(in Figure standing, Vector3 root, float yaw, float speed)
    {
        Figure f = Figure.Mix(standing, Stride(standing, speed), Amount);
        Legs(ref f, root, yaw);
        return f;
    }

    private Figure Stride(in Figure standing, float speed)
    {
        float run = Turns.Ease(1.6f, 4, speed), fast = Turns.Ease(4, 7, speed), duty = Duty(speed);
        float swing = Mathf.Cos(Mathf.Tau * _phase);
        // twice in a stride: lowest a little after a foot lands when running, highest over the standing leg when walking
        float beat = Mathf.Cos(2 * Mathf.Tau * (_phase - duty * 0.5f)), over = Mathf.Sin(Mathf.Tau * (_phase + (0.25f - duty * 0.5f)));
        float bob = Mathf.Lerp(0.018f, -0.042f, run) * beat;
        Figure f = standing;
        f.Shift = new Vector3(Mathf.Lerp(0.03f, 0.018f, run) * over, bob - Mathf.Lerp(0.02f, 0.055f, run) - 0.01f * fast, 0);
        f.Hips = new Vector3(Mathf.Lerp(1, 6, run) + 4 * fast, -Mathf.Lerp(5, 9, run) * swing, Mathf.Lerp(3, 4, run) * over);
        f.Chest = new Vector3(Mathf.Lerp(1, 5, run) + 3 * fast, Mathf.Lerp(9, 19, run) * swing, -Mathf.Lerp(3, 5, run) * over);
        f.Head = new Vector3(Mathf.Lerp(0, 2, run) + 1.5f * run * beat, 0, 0);
        f.LeftArm = SwingArm(standing.LeftArm, -swing, run, fast);
        f.RightArm = SwingArm(standing.RightArm, swing, run, fast);
        return f;
    }

    private static Arm SwingArm(in Arm hanging, float swing, float run, float fast)
    {
        Arm walk = hanging, jog = hanging;
        walk.Hand += new Vector3(-0.02f * swing, 0.05f * swing * swing, 0.26f * swing + 0.05f);
        float t = swing * 0.5f + 0.5f, reach = 1 + 0.18f * fast;
        // forward and in towards the middle, back and out past the hip, through a low middle
        Vector3 front = new(0.02f, -0.26f + 0.10f * fast, 0.50f * reach), low = new(0.24f, -0.56f, 0.16f), back = new(0.24f, -0.58f, -0.20f * reach);
        jog.Hand = back * ((1 - t) * (1 - t)) + low * (2 * t * (1 - t)) + front * (t * t);
        jog.Elbow = new Vector3(0.22f, -0.55f, -1);
        (jog.Fingers, jog.Palm) = (new Vector3(-0.3f, 0.15f + 0.3f * swing, 1), new Vector3(-1, -0.25f, -0.2f));
        (jog.Held, jog.Curl, jog.Raise, jog.Forward) = (0.85f, 1.9f, 3, 6 * swing);
        return Arm.Mix(walk, jog, run);
    }

    private void Legs(ref Figure f, Vector3 root, float yaw)
    {
        f.LeftLeg = LegOf(_left, f.LeftLeg, root, yaw);
        f.RightLeg = LegOf(_right, f.RightLeg, root, yaw);
    }

    private Leg LegOf(Foot foot, Leg leg, Vector3 root, float yaw)
    {
        Quaternion back = Turns.About(Vector3.Up, -yaw);
        int side = foot.Left ? 1 : -1;
        float turned = Off(yaw, foot.Yaw) + side * leg.Yaw * (1 - Amount * 0.7f);
        Vector3 normal = back * foot.Normal;
        leg.Foot = rig.FootWish(foot.Left, back * (foot.At - root), foot.Pitch, turned, normal);
        (leg.Pitch, leg.Yaw, leg.Toes) = (foot.Pitch, side * turned, foot.Toes);
        leg.Ground = new Vector3(side * normal.X, normal.Y, normal.Z);
        Vector3 knee = Turns.About(Vector3.Up, turned * 0.7f) * Vector3.Back;
        leg.Knee = new Vector3(side * knee.X + 0.08f, 0, knee.Z);
        return leg;
    }
}
