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
    private const float StepTime = 0.26f, CatchTime = 0.13f;
    /// <summary>A stop from more than this speed (m/s) is caught on a foot set out ahead, this long (s) and this far (leg lengths) at a full run.</summary>
    private const float CatchFrom = 2.4f, CatchHold = 0.17f, CatchFar = 0.36f;
    /// <summary>The leg length the strides were set for, and the share of the ground covered on a foot that lies ahead of the hips.</summary>
    private const float UsualLeg = 0.85f, Lead = 0.48f;
    /// <summary>A swinging foot is never quicker than this (m/s) and turns its sole no faster than this (degrees/s).</summary>
    private const float FootSpeed = 17, SoleSpeed = 960;
    /// <summary>How much sooner than along its way a foot goes up to a higher place, and how much later down to a lower one.</summary>
    private const float UpFirst = 3, DownLast = 0.4f;
    /// <summary>Steps get shorter up and down a hill: by this share of its steepness (rise over way), which counts up to a limit.</summary>
    private const float Shorter = 0.8f, Steepest = 0.6f;
    /// <summary>A foot in the air keeps over the ground this many of its frames ahead.</summary>
    private const float Before = 1.5f;
    /// <summary>How far (degrees) a standing foot and one in the air may point away from the way of the hips.</summary>
    private const float TwistDown = 30, TwistUp = 10;
    /// <summary>The share of its time on the ground that the standing foot has behind it when the other one takes the first step.</summary>
    private const float FirstStep = 0.35f;

    private sealed class Foot
    {
        public bool Left, Down = true, Stepping;
        public Vector3 At, Normal = Vector3.Up;
        public float Yaw, Time, Rest, Done, Pitch, Toes, Lift, Strength;
    }

    private readonly Foot _left = new() { Left = true }, _right = new();
    private float _phase, _last, _catch, _steep, _high;
    private Vector3 _way;
    private bool _moving, _placed, _again, _leftCatches;
    /// <summary>After a sharp turn the legs begin anew; hips and arms come after them over this much of a stride.</summary>
    private float _behind;
    private float Shown => Mathf.PosMod(_phase + _behind, 1);

    /// <summary>How much of the pose is walking or running (0..1), and how far the hips have to come down for the lower foot (m).</summary>
    public float Amount { get; private set; }
    public float Drop { get; private set; }
    /// <summary>1 with the right foot ahead .. -1 with the left: what the arms answer.</summary>
    public float Swing => Mathf.Cos(Mathf.Tau * (Shown - 0.03f));
    /// <summary>Whether the left leg is the one that swings forward now, and so leads a jump.</summary>
    public bool LeftLeads => _moving ? !_left.Down || _phase > 0.5f : true;
    /// <summary>How hard a running foot came down in this step, 0 for none.</summary>
    public float Struck { get; private set; }
    /// <summary>0..1: the left foot goes forward for a cast.</summary>
    public float Lunge { get; set; }
    /// <summary>Feet further apart than usual, as a share of it.</summary>
    public float Wide { get; set; }
    /// <summary>Where the ball of each foot is, for tests.</summary>
    public Vector3 FootAt(bool left) => (left ? _left : _right).At;
    public bool FootDown(bool left) => (left ? _left : _right).Down;

    private static float Stride(float speed) => speed < 4 ? 0.6f + 0.525f * speed : 2.7f + 0.5f * (speed - 4);
    private static float Duty(float speed) => speed < 4 ? Mathf.Lerp(0.62f, 0.33f, Turns.Ease(1.4f, 4, speed)) : Mathf.Lerp(0.33f, 0.25f, Turns.Ease(4, 7, speed));
    private static float LiftHeight(float speed) => Mathf.Lerp(0.07f, 0.42f, Turns.Ease(1, 7, speed));

    /// <summary>The body was put somewhere else: the feet come along, or start afresh.</summary>
    public void Shift(Vector3 by)
    {
        foreach (Foot foot in new[] { _left, _right }) foot.At += by;
    }

    /// <summary>The body came down with this speed (m/s): both feet are heard.</summary>
    public void Land(float speed) => _left.Strength = _right.Strength = Mathf.Clamp(speed / 10, 0.35f, 1);

    /// <summary>Where a foot came down and how hard (w, 0..1), told once; w is 0 when it did not.</summary>
    public Vector4 TakeStep(bool left)
    {
        Foot foot = left ? _left : _right;
        float strength = foot.Strength;
        foot.Strength = 0;
        return new Vector4(foot.At.X, foot.At.Y, foot.At.Z, strength);
    }

    /// <summary>In the air the feet have no place. They get one again at the first Advance after this.</summary>
    public void Lose() => _placed = false;

    /// <summary>The feet touch the ground: they stand where they were seen in the air.</summary>
    public void Catch(Vector3 left, Vector3 right, in Figure shown, float yaw, FindGround ground)
    {
        foreach (Foot foot in new[] { _left, _right })
        {
            Vector3 seen = foot.Left ? left : right;
            Leg leg = foot.Left ? shown.LeftLeg : shown.RightLeg;
            foot.Lift = 0;
            Place(foot, seen, yaw, ground);
            (foot.Pitch, foot.Toes) = (leg.Pitch, leg.Toes);
            foot.Rest = Mathf.Clamp(seen.Y - foot.At.Y, 0, 0.5f);
        }
        (_placed, _moving) = (true, false);
    }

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
        Climb(root, speed, moving, delta);
        float duty = Duty(speed), rate = speed / (Stride(speed) * scale * (1 - Shorter * _steep));
        bool back = _moving && flat.Dot(_way) < -0.3f * speed;
        _again = moving && (!_moving || back);
        if (_again)
        {
            float was = Shown;
            _phase = duty * FirstStep + (Behind(flat) ? 0.5f : 0);
            _behind = _moving ? Mathf.PosMod(was - _phase + 0.5f, 1) - 0.5f : 0;
        }
        _behind = Mathf.Lerp(_behind, 0, Turns.Share(9, delta));
        if (moving) (_phase, _last, _way, _catch) = (Mathf.PosMod(_phase + rate * delta, 1), speed, flat / speed, 0);
        else if (_moving && _last > CatchFrom)
        {
            _catch = CatchHold;
            // the foot in the air is the one that can still be set out ahead
            _leftCatches = _left.Down != _right.Down ? !_left.Down : !Behind(_way);
        }
        bool caught = _catch > 0;
        _catch -= delta;
        Struck = 0;
        _moving = moving;
        Amount = Mathf.Lerp(Amount, moving ? 1 : 0, Turns.Share(moving ? 14 : 9, delta));
        foreach (Foot foot in new[] { _left, _right })
        {
            Vector3 home = Home(foot, root, yaw);
            foot.Rest = Mathf.MoveToward(foot.Rest, 0, delta * 5);
            if (moving) Cycle(foot, Mathf.PosMod(_phase + (foot.Left ? 0 : 0.5f), 1), home, feetYaw, flat, speed, duty, rate, delta, ground);
            else
            {
                Foot other = foot.Left ? _right : _left;
                // running into a stop, one foot is set down further ahead and the other one waits behind
                Vector3 goal = caught ? home + _way * (rig.LegLength * CatchFar * Turns.Ease(1, 7, _last) * (foot.Left == _leftCatches ? 1 : -0.7f)) : home;
                Stand(foot, other, goal, feetYaw - (foot.Left ? 0 : 38 * Lunge), delta, caught, ground);
            }
        }
        // running, the foot in the air has no say: it only reaches for the ground
        float left = _left.At.Y - _left.Lift, right = _right.At.Y - _right.Lift;
        float lowest = (speed < 1.5f || _left.Down == _right.Down ? Mathf.Min(left, right) : _left.Down ? left : right) - root.Y;
        Drop = Mathf.Lerp(Drop, Mathf.Clamp(-lowest, 0, 0.4f), Turns.Share(14, delta));
    }

    /// <summary>How steeply the way goes up or down, over the last few steps.</summary>
    private void Climb(Vector3 root, float speed, bool moving, float delta)
    {
        float now = moving && _moving ? Mathf.Min(Mathf.Abs(root.Y - _high) / (speed * delta), Steepest) : 0;
        _steep = Mathf.Lerp(_steep, now, Turns.Share(8, delta));
        _high = root.Y;
    }

    /// <summary>True when the left foot is the one further back along the way, which is the one to lift first.</summary>
    private bool Behind(Vector3 way) => (_left.At - _right.At).Dot(way) <= 0;

    private Vector3 Home(Foot foot, Vector3 root, float yaw) => root + Turns.About(Vector3.Up, yaw) * (rig.Home(foot.Left) * new Vector3(1 + Wide, 1, 1) + Ease(foot) * (1 - Amount) + Set(foot) * (Lunge * (1 - Amount)));

    /// <summary>The stance of a cast: the left foot out ahead, the right one braced behind.</summary>
    private static Vector3 Set(Foot foot) => foot.Left ? new Vector3(0.02f, 0, 0.32f) : new Vector3(-0.08f, 0, -0.24f);

    /// <summary>At ease the right foot, which carries less, stands a little out and ahead.</summary>
    private static Vector3 Ease(Foot foot) => foot.Left ? new Vector3(-0.015f, 0, -0.015f) : new Vector3(-0.045f, 0, 0.075f);

    private void Cycle(Foot foot, float phase, Vector3 home, float yaw, Vector3 velocity, float speed, float duty, float rate, float delta, FindGround ground)
    {
        float quick = Turns.Ease(1.5f, 4, speed), downhill = Mathf.Clamp(foot.Normal.Dot(velocity) / speed, 0, 0.45f);
        Vector3 ahead = velocity * (duty / rate * Lead);
        foot.Stepping = false;
        Pivot(foot, yaw, delta);
        // too far for the leg, after a sharp turn or a push: this step is over
        if (foot.Down && Flat(foot.At - home).Length() > rig.LegLength * Mathf.Lerp(0.42f, 0.66f, Turns.Ease(1.5f, 4.5f, speed))) Raise(foot);
        float leave = Mathf.Lerp(34, 57, quick), strike = Mathf.Lerp(-16, -4, Turns.Ease(4, 7, speed));
        if (phase < duty)
        {
            float t = phase / duty, off = leave * Turns.Ease(0.45f, 1, t);
            Sole(foot, strike * Turns.Ease(0.16f, 0, t) + off, off * 0.8f, delta);
            if (foot.Down) return;
            // late, because the way has changed: set down as soon as it is near
            Vector3 wanted = home + ahead * (1 - t / Lead);
            foot.Time += delta;
            if (Flat(foot.At - wanted).Length() > rig.LegLength * 0.22f || foot.Time < 0.1f) { Carry(foot, wanted, 0.5f, 0.05f, delta, ground); foot.Yaw = Around(foot.Yaw, yaw, 0.4f, delta); return; }
            (Struck, foot.Strength) = (Turns.Ease(1.5f, 7, speed), Mathf.Lerp(0.2f, 0.85f, Turns.Ease(1, 7, speed)));
            float high = foot.Lift;
            Place(foot, foot.At, yaw, ground);
            foot.Rest = Mathf.Min(high, 0.12f);
            return;
        }
        bool fresh = foot.Down || _again;
        if (foot.Down) Raise(foot);
        float s = (phase - duty) / (1 - duty), go = Going(s);
        if (fresh) foot.Done = Going(Mathf.Max(s - rate * delta / (1 - duty), 0));
        // the part of the way that is left, so that the foot arrives in time and yet follows every change of the way
        float share = foot.Done < 0.999f ? Mathf.Clamp((go - foot.Done) / (1 - foot.Done), 0, 1) : 1;
        foot.Done = go;
        foot.Time += delta;
        Carry(foot, home + velocity * ((1 - duty) * (1 - s) / rate) + ahead, share, LiftHeight(speed) * (1 - 0.7f * Wide) * (1 - 1.5f * downhill) * rig.LegLength * Mathf.Sin(Mathf.Pi * Mathf.Pow(s, 0.75f)), delta, ground);
        foot.Yaw = Around(foot.Yaw, yaw, share, delta);
        float kick = Mathf.Lerp(40, 82, Turns.Ease(2, 7, speed));
        Sole(foot, Mathf.Lerp(Mathf.Lerp(leave, kick, Turns.Ease(0, 0.3f, s)), strike, Turns.Ease(0.3f, 0.95f, s)), leave * 0.8f * Turns.Ease(0.3f, 0, s), delta);
    }

    /// <summary>The share of its way a foot has behind it at a share of its time in the air.</summary>
    private static float Going(float s) => s * s * (3 - 2 * s) * 0.55f + s * 0.45f;

    private static Vector3 Flat(Vector3 v) => v with { Y = 0 };

    private static void Raise(Foot foot) => (foot.Down, foot.Stepping, foot.Done, foot.Time) = (false, false, 0, 0);

    /// <summary>Carries a foot a share of the way to its goal, at a height over the ground there.</summary>
    private static void Carry(Foot foot, Vector3 goal, float share, float lift, float delta, FindGround ground)
    {
        if (ground(goal) is { } there) (goal, foot.Normal) = (there.At, foot.Normal.Lerp(there.Normal, 0.2f).Normalized());
        Vector3 low = foot.At - Vector3.Up * foot.Lift;
        Vector3 by = (goal - low) * share;
        // over an edge a foot goes up first and comes down last
        by.Y = goal.Y > low.Y ? (goal.Y - low.Y) * Mathf.Min(share * UpFirst, 1) : by.Y * Mathf.Lerp(DownLast, 1, share);
        low += by.LimitLength(FootSpeed * delta);
        if (ground(low + by * Before) is { } under) low.Y = Mathf.Max(low.Y, under.At.Y);
        foot.Lift = Mathf.MoveToward(foot.Lift, lift, 4.5f * Quickly(foot) * delta);
        foot.At = low + Vector3.Up * foot.Lift;
    }

    /// <summary>A foot leaves the ground and comes to speed; it does not start at it.</summary>
    private static float Quickly(Foot foot) => foot.Down ? 1 : Mathf.Min(0.3f + foot.Time * 11, 1);

    private static void Sole(Foot foot, float pitch, float toes, float delta)
    {
        foot.Pitch = Mathf.MoveToward(foot.Pitch, pitch, SoleSpeed * Quickly(foot) * delta);
        foot.Toes = Mathf.MoveToward(foot.Toes, toes, SoleSpeed * Quickly(foot) * delta);
    }

    private void Stand(Foot foot, Foot other, Vector3 home, float yaw, float delta, bool caught, FindGround ground)
    {
        if (!foot.Stepping)
        {
            bool off = (foot.At - home with { Y = foot.At.Y }).Length() > FootOff || Mathf.Abs(Off(foot.Yaw, yaw)) > FootTurned;
            if (foot.Down && (!off || caught || (other.Stepping || !other.Down) && Lunge < 0.5f)) { Settle(foot, delta); return; }
            if (foot.Down) Raise(foot);
            (foot.Stepping, foot.Time, foot.Done) = (true, 0, 0);
        }
        foot.Time = Mathf.Min(foot.Time + delta / (caught || Lunge > 0.5f ? CatchTime : StepTime), 1);
        float go = Turns.Ease(0, 1, foot.Time), share = foot.Done < 0.999f ? (go - foot.Done) / (1 - foot.Done) : 1;
        foot.Done = go;
        // a foot that was already in the air when the body stopped only comes down
        Carry(foot, home, share, Mathf.Sin(Mathf.Pi * go) * 0.06f, delta, ground);
        foot.Yaw = Around(foot.Yaw, yaw, share, delta);
        Settle(foot, delta);
        if (foot.Time < 1) return;
        float left = foot.Lift;
        Place(foot, foot.At, foot.Yaw, ground);
        (foot.Rest, foot.Strength) = (left, caught ? 0.6f : 0.15f);
    }

    /// <summary>A hip twists only so far; beyond that the foot turns with the body, on its ball when it stands.</summary>
    private static void Pivot(Foot foot, float yaw, float delta)
    {
        float off = Off(yaw, foot.Yaw), most = foot.Down ? TwistDown : TwistUp;
        if (Mathf.Abs(off) > most) foot.Yaw = Around(foot.Yaw, yaw + Mathf.Sign(off) * most, 1, delta);
    }

    private static void Settle(Foot foot, float delta)
    {
        float share = Turns.Share(14, delta);
        (foot.Pitch, foot.Toes) = (Mathf.Lerp(foot.Pitch, 0, share), Mathf.Lerp(foot.Toes, 0, share));
    }

    private static void Place(Foot foot, Vector3 at, float yaw, FindGround ground)
    {
        (foot.Down, foot.Stepping, foot.Yaw, foot.At, foot.Lift) = (true, false, yaw, at with { Y = at.Y - foot.Lift }, 0);
        if (ground(foot.At) is { } there) (foot.At, foot.Normal) = (there.At, there.Normal);
        else foot.Normal = Vector3.Up;
    }

    /// <summary>Degrees from one heading to another, the short way.</summary>
    public static float Off(float from, float to) => Mathf.PosMod(to - from + 180, 360) - 180;

    private static float Around(float from, float to, float share, float delta) => from + Mathf.Clamp(Off(from, to) * share, -SoleSpeed * delta, SoleSpeed * delta);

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
        // hips first, the chest a moment later, the hands last
        float phase = Shown, hips = Mathf.Cos(Mathf.Tau * phase), chest = Swing, arms = Mathf.Cos(Mathf.Tau * (phase - 0.06f));
        // twice in a stride: lowest a little after a foot lands when running, highest over the standing leg when walking
        float beat = Mathf.Cos(2 * Mathf.Tau * (phase - duty * 0.5f)), over = Mathf.Sin(Mathf.Tau * (phase + (0.25f - duty * 0.5f)));
        float bob = Mathf.Lerp(0.020f, -0.055f, run) * beat;
        Figure f = standing;
        f.Shift = new Vector3(Mathf.Lerp(0.034f, 0.020f, run) * over, bob - Mathf.Lerp(0.015f, 0.045f, run) - 0.02f * fast, 0);
        f.Hips = new Vector3(Mathf.Lerp(1, 8, run) + 9 * fast, -Mathf.Lerp(6, 12, run) * hips, Mathf.Lerp(4, 5, run) * over);
        f.Chest = new Vector3(Mathf.Lerp(-1, 6, run) + 5 * fast + 2.5f * run * beat, Mathf.Lerp(11, 25, run) * chest, -Mathf.Lerp(5, 7, run) * over);
        f.Head = new Vector3(Mathf.Lerp(0, 3, run) + 5 * fast + 2 * run * beat, 0, 0);
        f.LeftArm = SwingArm(standing.LeftArm, -arms, run, fast);
        f.RightArm = SwingArm(standing.RightArm, arms, run, fast);
        return f;
    }

    private static Arm SwingArm(in Arm hanging, float swing, float run, float fast)
    {
        Arm walk = hanging, jog = hanging;
        walk.Hand += new Vector3(-0.03f * swing, 0.07f * swing * swing, 0.32f * swing + 0.05f);
        walk.Fingers.Z += 0.35f * swing;
        float t = swing * 0.5f + 0.5f;
        // forward and in towards the middle, back and out past the hip, through a low middle
        Vector3 front = new(0.0f, -0.16f + 0.14f * fast, 0.54f + 0.08f * fast), low = new(0.24f, -0.60f, 0.12f), back = new(0.25f, -0.76f + 0.08f * fast, -0.18f - 0.18f * fast);
        jog.Hand = back * ((1 - t) * (1 - t)) + low * (2 * t * (1 - t)) + front * (t * t);
        jog.Elbow = new Vector3(0.24f, -0.50f, -1);
        (jog.Fingers, jog.Palm) = (new Vector3(-0.25f, 0.30f + 0.45f * swing, 1), new Vector3(-1, -0.25f, -0.2f));
        (jog.Held, jog.Curl, jog.Raise, jog.Forward) = (0.85f, 3.4f, 4, 10 * swing);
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
        leg.Foot = rig.FootWish(foot.Left, back * (foot.At + Vector3.Up * foot.Rest - root), foot.Pitch, turned, normal);
        (leg.Pitch, leg.Yaw, leg.Toes) = (foot.Pitch, side * turned, foot.Toes);
        leg.Ground = new Vector3(side * normal.X, normal.Y, normal.Z);
        Vector3 knee = Turns.About(Vector3.Up, turned * 0.7f) * Vector3.Back;
        leg.Knee = new Vector3(side * knee.X + 0.08f, 0, knee.Z);
        return leg;
    }
}
