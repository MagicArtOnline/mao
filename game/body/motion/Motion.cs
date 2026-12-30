using Godot;

namespace MAO.WorldLab.Body;

/// <summary>
/// The movement of one character: told each step where the body is, how it moves and where its player looks, it chooses, mixes and shows
/// a pose. Everything is made from arithmetic here; there are no recorded animations. It decides nothing about the game.
/// </summary>
public partial class Motion : RefCounted
{
    /// <summary>After a deed the body keeps facing the aim this long (s).</summary>
    private const float FaceTime = 1.6f;
    private const float FreeTurn = 13, FaceTurn = 30, SitTime = 0.9f, RiseTime = 0.6f, StaggerTime = 0.9f;
    /// <summary>The joints of an arm turn no faster than this (degrees/s), but for a cast; and those of a leg.</summary>
    private const float ArmSpeed = 1500, ArmCast = 3300, LegSpeed = 2150;
    /// <summary>A step longer than any speed explains was a jump of the scene, not a movement.</summary>
    private const float Leap = 1.5f;
    /// <summary>Seated breaths a minute, and standing ones.</summary>
    private const float SeatedBreaths = 5.5f, StandingBreaths = 14;

    private Rig _rig = null!;
    private Gait _gait = null!;
    private CharacterBody3D _player = null!;
    private Skeleton3D _skeleton = null!;
    private Trail _trail = null!;
    private readonly Carried _carried = new();
    private readonly Airborne _airborne = new();
    private readonly MAO.WorldLab.Body.Resting _resting = new();
    private readonly Deeds _deeds = new();
    private readonly Spring _tilt = new(60, 13);
    private Godot.Collections.Array<Rid> _notGround = [];

    private Vector3 _feet, _aim = Vector3.Forward, _look, _eyes;
    private float _height, _time, _breathTime, _fly, _speed, _seat, _closely, _facing, _fallSpeed, _holding, _glance, _hipTurn, _settled, _staggers;
    private Quaternion _lean = Quaternion.Identity;
    private Figure _shown;
    private bool _started, _grounded = true, _onFoot, _sitting, _hold, _lantern, _turnsNext;

    /// <summary>Which way the body faces, degrees about y; 0 looks along -z like the player's own node.</summary>
    public float Heading { get; private set; }
    /// <summary>-1: breathe by yourself. 0..1: how full the chest is.</summary>
    public float Breath { get; set; } = -1;
    public bool LookClosely { get; set; }
    /// <summary>The place the last deed is done at, in the world; not finite for one that goes where the player aims.</summary>
    public Vector3 At { get; set; } = Vector3.Inf;
    public float Seated => Turns.Ease(0, 1, _seat);
    public float InAir => _airborne.Amount;
    /// <summary>0..1: how much of a rare moment of standing is shown.</summary>
    public float Resting => _resting.Amount;
    public float Flying => _fly;

    public void Setup(Skeleton3D skeleton, CharacterBody3D player)
    {
        (_skeleton, _player) = (skeleton, player);
        _rig = new Rig(skeleton);
        _gait = new Gait(_rig);
        _trail = new Trail(skeleton);
        _notGround = [player.GetRid()];
        (_started, _onFoot) = (false, false);
    }

    /// <summary>The body was put somewhere by hand (a load, a reset): it stands there, facing the way its player looks.</summary>
    public void StartAfresh()
    {
        (_started, _onFoot, _sitting, _seat, _facing, _fly, _look, _eyes, _hipTurn, _settled, _staggers) = (false, false, false, 0, 0, 0, Vector3.Zero, Vector3.Zero, 0, 0, 0);
        (_tilt.Value, _tilt.Speed) = (Vector3.Zero, Vector3.Zero);
        _carried.StartAfresh();
        _airborne.StartAfresh();
        _resting.StartAfresh();
        _deeds.StartAfresh();
        (At, _turnsNext) = (Vector3.Inf, false);
        _trail.StartAfresh();
        _gait.Lose();
        _rig.StartAfresh();
    }

    public void Sit(bool on) => _sitting = on;

    public void Do(int deed)
    {
        _deeds.Start((Deed)deed);
        _facing = FaceTime;
    }

    /// <summary>A thing in the hand: a lantern in the left, held up; a tool in the right. The arm keeps it while the legs do what they like.</summary>
    public void Hold(bool on, bool lantern)
    {
        if (on && _holding > 0.01f && lantern != _lantern) _holding = 0;
        // whoever took something into the hand goes on the way his player looks, wherever he faced while he stood
        _turnsNext = on && (!_hold || lantern != _lantern);
        if (on) _lantern = lantern;
        _hold = on;
    }

    /// <summary>He is pushed: speed is what the push gave him (m/s).</summary>
    public void Shove(Vector3 speed)
    {
        _carried.Shove(speed);
        _staggers = StaggerTime * Turns.Ease(0.5f, 4, speed.Length());
    }

    /// <summary>The feet that came down since the last call: x, y, z of the foot and how hard (0..1) as w, first the left, then the right; w is 0 for none.</summary>
    public Vector4 TakeStep(bool left) => _gait.TakeStep(left);

    // ------------------------------------------------------------------ one step

    /// <summary>
    /// feet is the lowest point of the player's body in the world; face makes the body look along the aim whatever it does, as in first person.
    /// </summary>
    public void Advance(Vector3 feet, Vector3 velocity, bool grounded, bool flying, Vector3 aim, bool face, float delta)
    {
        if (delta <= 0) return;
        _aim = aim.Normalized();
        bool fresh = !_started;
        Follow(feet, velocity, grounded, flying, delta);
        Turn(velocity, face, delta);
        _time += delta;
        _facing = Mathf.Max(_facing - delta, 0);
        _deeds.Advance(delta);
        _breathTime += delta * Mathf.Lerp(StandingBreaths, SeatedBreaths, Seated) * (1 + 0.6f * _gait.Amount) / 60;
        if (_sitting && (velocity.Length() > 0.5f || !grounded || flying)) _sitting = false;
        _seat = Mathf.MoveToward(_seat, _sitting ? 1 : 0, delta / (_sitting ? SitTime : RiseTime));
        _closely = Mathf.Lerp(_closely, LookClosely ? 1 : 0, Turns.Share(8, delta));
        _holding = Mathf.MoveToward(_holding, _hold ? 1 : 0, delta / 0.25f);
        _speed = Mathf.Lerp(_speed, (velocity with { Y = 0 }).Length(), Turns.Share(14, delta));

        bool onFoot = grounded && !flying;
        _hipTurn = Mathf.Lerp(_hipTurn, HipTurn(velocity), Turns.Share(16, delta));
        float yaw = Heading + 180, feetYaw = yaw + _hipTurn;
        if (onFoot && !_onFoot && !fresh) _gait.Catch(Seen(true, yaw), Seen(false, yaw), _shown, feetYaw, Ground);
        _onFoot = onFoot;
        if (!onFoot && !flying && _grounded) _airborne.Leave(_gait.LeftLeads, _speed);
        _airborne.Advance(!grounded && !flying, velocity, delta);
        _carried.Advance(velocity, onFoot, delta);
        _resting.Advance(onFoot && _speed < 0.1f && _seat <= 0 && !LookClosely && !_deeds.Busy && !_hold && _airborne.Crouch <= 0, delta);
        _grounded = grounded;
        _fly = Mathf.Lerp(_fly, flying ? 1 : 0, Turns.Share(7, delta));
        _gait.Lunge = _deeds.Lunge;
        _gait.Wide = 0.9f * _airborne.Crouch;
        if (onFoot)
        {
            _gait.Advance(Root, yaw, feetYaw, velocity, delta, Ground);
            if (_gait.Struck > 0) _carried.Step(_gait.Struck);
        }
        else _gait.Lose();

        float leaning = _fly * Mathf.Lerp(0, 74, Turns.Ease(1, 24, _speed + Mathf.Max(0, -velocity.Y) * 0.3f));
        Vector3 way = Turns.About(Vector3.Up, -yaw) * _carried.Slow;
        Vector3 across = way.LengthSquared() > 0.01f ? Vector3.Up.Cross(way).Normalized() : Vector3.Zero;
        _tilt.Advance(across * leaning, delta);
        _lean = _tilt.Value.Length() > 0.01f ? Turns.About(_tilt.Value.Normalized(), _tilt.Value.Length()) : Quaternion.Identity;

        _shown = Compose(yaw, delta);
        _rig.Solve(_shown, (_deeds.Quick ? ArmCast : ArmSpeed) * delta, LegSpeed * delta);
        _rig.Show(_lean);
    }

    /// <summary>Lets hair and cloth follow; to be called once the picture of the body stands at Place.</summary>
    public void Hang(float delta) => _trail.Advance(delta);

    private Vector3 Root => new(_feet.X, _height, _feet.Z);

    /// <summary>Where the picture of the body stands: the player's place, with small steps of the ground made soft.</summary>
    public Transform3D Place => new(new Basis(Turns.About(Vector3.Up, Heading + 180)), Root);

    private void Follow(Vector3 feet, Vector3 velocity, bool grounded, bool flying, float delta)
    {
        Vector3 moved = feet - _feet;
        if (!_started)
        {
            (_height, _started) = (feet.Y, true);
            Heading = _player.GlobalRotationDegrees.Y;
        }
        else if (moved.Length() > Leap + velocity.Length() * delta)
        {
            _gait.Shift(moved);
            _height += moved.Y;
        }
        _feet = feet;
        if (grounded && !_grounded && !flying) 
        {
            _carried.Land(_fallSpeed);
            _airborne.Land(_fallSpeed);
            _gait.Land(_fallSpeed);
        }
        _fallSpeed = grounded ? 0 : Mathf.Max(0, -velocity.Y);
        // walking up a kerb lifts the body over a few frames; in the air there is nothing to soften
        _height = grounded ? Mathf.Lerp(_height, feet.Y, Turns.Share(18, delta)) : Mathf.Lerp(_height, feet.Y, Turns.Share(45, delta));
        _height = Mathf.Clamp(_height, feet.Y - 0.35f, feet.Y + 0.35f);
    }

    private void Turn(Vector3 velocity, bool face, float delta)
    {
        float aim = Yaw(_aim);
        Vector3 flat = velocity with { Y = 0 };
        _staggers = Mathf.Max(_staggers - delta, 0);
        bool moves = flat.Length() > 0.6f;
        if (moves && At.IsFinite()) (At, _facing) = (Vector3.Inf, 0);
        if (moves && _turnsNext) (_turnsNext, _facing) = (false, FaceTime);
        if (face) Heading = aim;
        else if (_staggers > 0) return;
        else if (_facing > 0 || LookClosely) Heading += Gait.Off(Heading, At.IsFinite() ? Yaw(At - _feet) : aim) * Turns.Share(FaceTurn, delta);
        else if (moves) Heading += Gait.Off(Heading, Yaw(flat)) * Turns.Share(FreeTurn, delta);
        Heading = Gait.Off(0, Heading);
    }

    private static float Yaw(Vector3 way) => Mathf.RadToDeg(Mathf.Atan2(-way.X, -way.Z));

    /// <summary>The ball of a foot in the world as the last step showed it.</summary>
    private Vector3 Seen(bool left, float yaw) => Root + Turns.About(Vector3.Up, yaw) * _rig.Ball(left, _lean);

    /// <summary>Hips and feet of a body that moves another way than it faces: they turn as far as is natural, and walk backwards beyond that.</summary>
    private float HipTurn(Vector3 velocity)
    {
        Vector3 flat = velocity with { Y = 0 };
        if (flat.Length() < 0.5f) return 0;
        float off = Gait.Off(Heading, Yaw(flat));
        if (Mathf.Abs(off) > 100) off = Gait.Off(180, off);
        return Mathf.Clamp(off, -55, 55);
    }

    private (Vector3, Vector3)? Ground(Vector3 near)
    {
        var query = PhysicsRayQueryParameters3D.Create(near + Vector3.Up * 0.55f, near + Vector3.Down * 0.55f, uint.MaxValue, _notGround);
        var hit = _player.GetWorld3D().DirectSpaceState.IntersectRay(query);
        if (hit.Count == 0) return null;
        var normal = (Vector3)hit["normal"];
        return ((Vector3)hit["position"], normal.Y > 0.5f ? normal : Vector3.Up);
    }

    // ------------------------------------------------------------------ the pose of this moment

    private float Breathing => Breath >= 0 ? Breath : 0.5f - 0.5f * Mathf.Cos(Mathf.Tau * _breathTime);

    /// <summary>
    /// One layer over the other: standing, the legs' work, the weight above them, the air, sitting, the head, and last the hands.
    /// </summary>
    private Figure Compose(float yaw, float delta)
    {
        float hang = Mathf.Clamp(_rig.ArmsOut - 0.03f, 0.06f, 0.4f), breath = Breathing, air = _airborne.Amount;
        Figure f = Poses.Idle(hang, _time, breath);
        f.Shift.Y += Mathf.Clamp(_rig.Slack, 0, 0.05f);
        if (air < 0.999f && _fly < 0.999f) f = _gait.Pose(f, Root, yaw, _speed);
        if (_grounded)
        {
            float hips = _hipTurn * 0.6f * _gait.Amount;
            f.Hips.Y += hips;
            f.Chest.Y -= hips;
            f.Shift.Y -= _gait.Drop / _rig.LegLength;
        }
        if (_airborne.Crouch > 0) f = Figure.Mix(f, Poses.Crouched(f), _airborne.Crouch);
        _resting.On(ref f);
        if (air > 0.001f) 
        {
            // on the ground the feet stand at once; only the rest of the body still comes out of the air
            (Leg left, Leg right) = (f.LeftLeg, f.RightLeg);
            f = Figure.Mix(f, _airborne.Pose(hang, _time), air);
            if (_onFoot) (f.LeftLeg, f.RightLeg) = (left, right);
        }
        if (_fly > 0.001f) f = Figure.Mix(f, Figure.Mix(Poses.Hover(hang, _time, breath), Poses.Glide(hang, _time), Turns.Ease(1.5f, 9, _speed)), _fly);
        _carried.On(ref f, yaw, _rig.LegLength);
        if (_seat > 0) f = Sitting(f, breath);
        Carry(ref f);
        Look(ref f, yaw, delta);
        if (_closely > 0.001f) f = Figure.Mix(f, Acts.Closely(f, LocalAim(yaw)), _closely);
        _deeds.On(ref f, ArmAim(yaw), _hold && !_lantern);
        if (_onFoot && _seat <= 0) Settle(ref f, delta);
        return f;
    }

    /// <summary>Whatever the layers want, the hips stay low enough for the feet that stand.</summary>
    private void Settle(ref Figure f, float delta)
    {
        float need = Mathf.Max(FootDown(true) ? _rig.TooHigh(f, true) : 0, FootDown(false) ? _rig.TooHigh(f, false) : 0);
        _settled = Mathf.Lerp(_settled, need, Turns.Share(need > _settled ? 40 : 12, delta));
        f.Shift.Y -= _settled / _rig.LegLength;
    }

    /// <summary>Down over crossing legs first, then onto the ground; and the same way up.</summary>
    private Figure Sitting(in Figure f, float breath)
    {
        Figure low = Poses.Lowering(_rig.HipHeight, _rig.LegLength);
        return _seat < 0.5f ? Figure.Mix(f, low, Turns.Ease(0, 0.55f, _seat)) : Figure.Mix(low, Poses.Seated(_rig.HipHeight, _rig.LegLength, breath), Turns.Ease(0.45f, 1, _seat));
    }

    private void Carry(ref Figure f)
    {
        float share = Turns.Ease(0, 1, _holding) * (1 - Seated);
        if (share <= 0) return;
        float swing = _gait.Swing * _gait.Amount;
        if (_lantern) f.LeftArm = Arm.Mix(f.LeftArm, Poses.Holding(true, -swing), share);
        else f.RightArm = Arm.Mix(f.RightArm, Poses.Holding(false, swing), share);
    }

    /// <summary>The head follows the player's look as far as a neck goes, the eyes before it, and both let go of what is behind.</summary>
    private void Look(ref Figure f, float yaw, float delta)
    {
        Vector3 aim = _lean.Inverse() * LocalAim(yaw);
        float turn = Mathf.RadToDeg(Mathf.Atan2(aim.X, aim.Z)), nod = -Mathf.RadToDeg(Mathf.Asin(Mathf.Clamp(aim.Y, -1, 1)));
        float care = Turns.Ease(135, 95, Mathf.Abs(turn)) * (1 - 0.85f * Seated) * (1 - _resting.Amount) * (1 - 0.7f * _airborne.Crouch);
        Vector3 goal = new Vector3(Mathf.Clamp(nod, -62, 45), Mathf.Clamp(turn, -68, 68), 0) * care;
        _look = _look.Lerp(goal, Turns.Share(10, delta));
        // small looks aside, so that a still face is not a mask
        _glance = Mathf.Sin(_time * 0.9f) + Mathf.Sin(_time * 1.7f + 2) > 1.35f ? 7 : 0;
        Vector3 lead = goal - _look + new Vector3(0, _glance * (1 - _gait.Amount), 0);
        _eyes = _eyes.Lerp(new Vector3(Mathf.Clamp(lead.X, -14, 14), Mathf.Clamp(lead.Y, -24, 24), 0), Turns.Share(28, delta));
        f.Eyes = _eyes;
        f.Head += _look;
        f.Chest += new Vector3(_look.X * 0.12f, _look.Y * 0.26f, 0);
    }

    private Vector3 LocalAim(float yaw) => Turns.About(Vector3.Up, -yaw) * _aim;

    /// <summary>The aim as an arm may follow it: never behind the body, and undone from the tilt of the flight.</summary>
    private Vector3 ArmAim(float yaw)
    {
        Vector3 aim = At.IsFinite() && At.DistanceTo(_feet) > 0.1f ? Turns.About(Vector3.Up, -yaw) * (At - _feet - Vector3.Up * 1.3f).Normalized() : LocalAim(yaw);
        aim.Z = Mathf.Max(aim.Z, 0.25f);
        return (_lean.Inverse() * aim.Normalized()).Normalized();
    }

    // ------------------------------------------------------------------ places on the body

    /// <summary>The middle of a palm in the world, as it was last shown.</summary>
    public Vector3 Hand(bool left) => _skeleton.GlobalTransform * _rig.Palm(left, _lean);

    /// <summary>Where a thing sits in a closed hand, in the world: y up out of the fist, z the way the fingers point.</summary>
    public Transform3D Grip(bool left) => _skeleton.GlobalTransform * _rig.Grip(left, _lean);

    public Vector3 Chest() => _skeleton.GlobalTransform * _rig.Chest(_lean);

    public Vector3 Head() => _skeleton.GlobalTransform * _rig.Head(_lean);

    /// <summary>Where the hand will be when a spell started now leaves it: the pose of that moment, facing along aim.</summary>
    public Vector3 HandAtRelease(int deed, Vector3 aim)
    {
        Vector3 was = _aim;
        _aim = aim.Normalized();
        float yaw = Yaw(_aim) + 180;
        Figure under = _fly > 0.5f ? Poses.Hover(_rig.ArmsOut, _time, 0) : Poses.Idle(_rig.ArmsOut, _time, 0);
        _rig.Solve(Deeds.Show((Deed)deed, under, ArmAim(yaw), Deeds.Release));
        Vector3 at = _rig.Palm(false, _lean);
        if ((Deed)deed is Deed.Push or Deed.Both) at = (at + _rig.Palm(true, _lean)) / 2;
        _aim = was;
        return Root + Vector3.Up * _rig.Lift + Turns.About(Vector3.Up, yaw) * at;
    }

    public bool FootDown(bool left) => _gait.FootDown(left);
    public Vector3 FootAt(bool left) => _gait.FootAt(left);
}
