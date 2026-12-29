using Godot;

namespace MAO.WorldLab.Body;

/// <summary>
/// The movement of one character: told each step where the body is, how it moves and where its player looks, it chooses, mixes and shows
/// a pose. Everything is made from arithmetic here; there are no recorded animations. It decides nothing about the game.
/// </summary>
public partial class Motion : RefCounted
{
    /// <summary>Things the upper body does on request.</summary>
    public enum Deed { None, Heat, Push, Dig, Fill }

    /// <summary>Seconds until the hand is out: as long as the effect takes to gather (look/fx/heat_fx.gd).</summary>
    public const float Release = 0.08f;
    private const float Hold = 0.30f, Recover = 0.55f, WorkTime = 0.75f;
    /// <summary>After a deed the body keeps facing the aim this long (s).</summary>
    private const float FaceTime = 1.6f;
    private const float FreeTurn = 11, FaceTurn = 30, SitTime = 0.9f;
    /// <summary>A step longer than any speed explains was a jump of the scene, not a movement.</summary>
    private const float Leap = 1.5f;
    /// <summary>Seated breaths a minute, and standing ones.</summary>
    private const float SeatedBreaths = 5.5f, StandingBreaths = 14;

    private Rig _rig = null!;
    private Gait _gait = null!;
    private CharacterBody3D _player = null!;
    private Skeleton3D _skeleton = null!;
    private readonly Spring _weight = new(210, 19), _tilt = new(60, 13);
    private Godot.Collections.Array<Rid> _notGround = [];

    private Vector3 _feet, _aim = Vector3.Forward, _slowVelocity, _look;
    private float _height, _time, _breathTime, _air, _fly, _rise, _speed, _seat, _closely, _facing, _deedTime = 99, _deedWeight, _fallSpeed;
    private Quaternion _lean = Quaternion.Identity;
    private Figure _figure;
    private Deed _deed;
    private bool _started, _grounded = true, _sitting;

    /// <summary>Which way the body faces, degrees about y; 0 looks along -z like the player's own node.</summary>
    public float Heading { get; private set; }
    /// <summary>-1: breathe by yourself. 0..1: how full the chest is.</summary>
    public float Breath { get; set; } = -1;
    public bool LookClosely { get; set; }
    public float Seated => Turns.Ease(0, 1, _seat);
    public float InAir => _air;
    public float Flying => _fly;

    public void Setup(Skeleton3D skeleton, CharacterBody3D player)
    {
        (_skeleton, _player) = (skeleton, player);
        _rig = new Rig(skeleton);
        _gait = new Gait(_rig);
        _notGround = [player.GetRid()];
        // another build in the middle of play goes on in the pose the last one had, so its rest pose is never seen
        if (_started) Pose();
    }

    /// <summary>The body was put somewhere by hand (a load, a reset): it stands there, facing the way its player looks.</summary>
    public void StartAfresh()
    {
        (_started, _sitting, _seat, _deed, _deedWeight, _facing, _air, _fly) = (false, false, 0, Deed.None, 0, 0, 0, 0);
        (_weight.Value, _weight.Speed, _tilt.Value, _tilt.Speed, _slowVelocity) = (Vector3.Zero, Vector3.Zero, Vector3.Zero, Vector3.Zero, Vector3.Zero);
        _gait.Lose();
    }

    public void Sit(bool on) => _sitting = on;

    public void Do(int deed)
    {
        (_deed, _deedTime) = ((Deed)deed, 0);
        _facing = FaceTime;
    }

    // ------------------------------------------------------------------ one step

    /// <summary>
    /// feet is the lowest point of the player's body in the world; face makes the body look along the aim whatever it does, as in first person.
    /// </summary>
    public void Advance(Vector3 feet, Vector3 velocity, bool grounded, bool flying, Vector3 aim, bool face, float delta)
    {
        if (delta <= 0) return;
        _aim = aim.Normalized();
        Follow(feet, velocity, grounded, flying, delta);
        Turn(velocity, face, delta);
        _time += delta;
        _facing = Mathf.Max(_facing - delta, 0);
        _deedTime += delta;
        _breathTime += delta * Mathf.Lerp(StandingBreaths, SeatedBreaths, Seated) * (1 + 0.6f * _gait.Amount) / 60;
        if (_sitting && (velocity.Length() > 0.5f || !grounded || flying)) _sitting = false;
        _seat = Mathf.MoveToward(_seat, _sitting ? 1 : 0, delta / (_sitting ? SitTime : SitTime * 0.5f));
        _closely = Mathf.Lerp(_closely, LookClosely ? 1 : 0, Turns.Share(8, delta));
        _speed = Mathf.Lerp(_speed, (velocity with { Y = 0 }).Length(), Turns.Share(14, delta));
        _slowVelocity = _slowVelocity.Lerp(velocity with { Y = 0 }, Turns.Share(5.5f, delta));
        _grounded = grounded;

        float yaw = Heading + 180, feetYaw = yaw + HipTurn(velocity);
        if (grounded || flying) _air = Mathf.Lerp(_air, 0, Turns.Share(20, delta));
        else _air = Mathf.Lerp(_air, 1, Turns.Share(11, delta));
        _fly = Mathf.Lerp(_fly, flying ? 1 : 0, Turns.Share(7, delta));
        _rise = Mathf.Lerp(_rise, Turns.Ease(-2, 2.5f, velocity.Y), Turns.Share(10, delta));
        if (grounded && !flying) _gait.Advance(Root, yaw, feetYaw, velocity, delta, Ground);
        else _gait.Lose();

        float leaning = _fly * Mathf.Lerp(0, 74, Turns.Ease(1, 24, _speed + Mathf.Max(0, -velocity.Y) * 0.3f));
        Vector3 way = Turns.About(Vector3.Up, -yaw) * _slowVelocity;
        Vector3 across = way.LengthSquared() > 0.01f ? Vector3.Up.Cross(way).Normalized() : Vector3.Zero;
        _tilt.Advance(across * leaning, delta);
        _lean = _tilt.Value.Length() > 0.01f ? Turns.About(_tilt.Value.Normalized(), _tilt.Value.Length()) : Quaternion.Identity;

        _figure = Compose(velocity, yaw, delta);
        Pose();
    }

    private void Pose()
    {
        _rig.Solve(_figure);
        _rig.Show(_lean);
    }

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
        if (grounded && !_grounded && !flying) _weight.Speed += Vector3.Down * Mathf.Clamp(_fallSpeed * 0.55f, 0.6f, 5.5f);
        _fallSpeed = grounded ? 0 : Mathf.Max(0, -velocity.Y);
        // walking up a kerb lifts the body over a few frames; in the air there is nothing to soften
        _height = grounded ? Mathf.Lerp(_height, feet.Y, Turns.Share(18, delta)) : Mathf.Lerp(_height, feet.Y, Turns.Share(45, delta));
        _height = Mathf.Clamp(_height, feet.Y - 0.35f, feet.Y + 0.35f);
        _weight.Advance(Vector3.Zero, delta);
    }

    private void Turn(Vector3 velocity, bool face, float delta)
    {
        float aim = Yaw(_aim);
        Vector3 flat = velocity with { Y = 0 };
        if (face) Heading = aim;
        else if (_facing > 0 || LookClosely) Heading += Gait.Off(Heading, aim) * Turns.Share(FaceTurn, delta);
        else if (flat.Length() > 0.6f) Heading += Gait.Off(Heading, Yaw(flat)) * Turns.Share(FreeTurn, delta);
        Heading = Gait.Off(0, Heading);
    }

    private static float Yaw(Vector3 way) => Mathf.RadToDeg(Mathf.Atan2(-way.X, -way.Z));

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

    private Figure Compose(Vector3 velocity, float yaw, float delta)
    {
        float hang = Mathf.Clamp(_rig.ArmsOut, 0.08f, 0.4f), breath = Breathing;
        Figure f = Poses.Idle(hang, _time, breath);
        if (_air < 0.999f && _fly < 0.999f) f = _gait.Pose(f, Root, yaw, _speed);
        if (_grounded)
        {
            Vector3 pull = Turns.About(Vector3.Up, -yaw) * ((velocity with { Y = 0 }) - _slowVelocity);
            float hips = Gait.Off(0, HipTurn(velocity)) * 0.6f * _gait.Amount;
            f.Hips += new Vector3(pull.Z * 2.0f, hips, -pull.X * 1.6f);
            f.Chest += new Vector3(pull.Z * 0.8f, -hips, 0);
            f.Shift += new Vector3(-pull.X, 0, -pull.Z) * 0.008f - Vector3.Up * (_gait.Drop / _rig.LegLength);
        }
        if (_air > 0.001f) f = Figure.Mix(f, Figure.Mix(Poses.Falling(hang, _time), Poses.Rising(hang), _rise), _air);
        if (_fly > 0.001f) f = Figure.Mix(f, Figure.Mix(Poses.Hover(hang, _time, breath), Poses.Glide(hang, _time), Turns.Ease(1.5f, 9, _speed)), _fly);
        Sink(ref f);
        if (_seat > 0) f = Figure.Mix(f, Poses.Seated(_rig.HipHeight, _rig.LegLength, breath), Seated);
        Look(ref f, yaw, delta);
        if (_closely > 0.001f) f = Figure.Mix(f, Poses.Closely(f, LocalAim(yaw)), _closely);
        return Act(f, yaw, delta);
    }

    /// <summary>The knees take a landing; the trunk and arms follow a little.</summary>
    private void Sink(ref Figure f)
    {
        float down = Mathf.Clamp(-_weight.Value.Y, -0.03f, 0.34f);
        f.Shift.Y -= down / _rig.LegLength;
        f.Hips.X += down * 55;
        f.Chest.X += down * 40;
        f.LeftArm.Hand += new Vector3(0.6f, 0.4f, 0.5f) * Mathf.Max(down, 0);
        f.RightArm.Hand += new Vector3(0.6f, 0.4f, 0.5f) * Mathf.Max(down, 0);
    }

    /// <summary>The head follows the player's look as far as a neck goes, and lets go of what is behind.</summary>
    private void Look(ref Figure f, float yaw, float delta)
    {
        Vector3 aim = _lean.Inverse() * LocalAim(yaw);
        float turn = Mathf.RadToDeg(Mathf.Atan2(aim.X, aim.Z)), nod = -Mathf.RadToDeg(Mathf.Asin(Mathf.Clamp(aim.Y, -1, 1)));
        float care = Turns.Ease(135, 95, Mathf.Abs(turn)) * (1 - 0.85f * Seated);
        Vector3 goal = new Vector3(Mathf.Clamp(nod, -62, 45), Mathf.Clamp(turn, -68, 68), 0) * care;
        _look = _look.Lerp(goal, Turns.Share(12, delta));
        f.Head += _look;
        f.Chest += new Vector3(_look.X * 0.12f, _look.Y * 0.22f, 0);
    }

    private Vector3 LocalAim(float yaw) => Turns.About(Vector3.Up, -yaw) * _aim;

    /// <summary>The aim as an arm may follow it: never behind the body, and undone from the tilt of the flight.</summary>
    private Vector3 ArmAim(float yaw)
    {
        Vector3 aim = LocalAim(yaw);
        aim.Z = Mathf.Max(aim.Z, 0.25f);
        return (_lean.Inverse() * aim.Normalized()).Normalized();
    }

    private Figure Act(in Figure f, float yaw, float delta)
    {
        bool work = _deed is Deed.Dig or Deed.Fill;
        float length = work ? WorkTime : Release + Hold;
        bool on = _deed != Deed.None && _deedTime < length;
        _deedWeight = on ? Mathf.Lerp(_deedWeight, 1, Turns.Share(work ? 14 : 42, delta)) : Mathf.MoveToward(_deedWeight, 0, delta / Recover);
        if (_deedWeight <= 0) return f;
        return Figure.Mix(f, Acting(f, ArmAim(yaw), _deedTime), Turns.Ease(0, 1, _deedWeight));
    }

    private Figure Acting(in Figure f, Vector3 aim, float time)
    {
        // the hand goes out, and gives a little once the spell has left it
        float at = Turns.Ease(-Release, Release, time) - 0.22f * Turns.Ease(Release, Release + 0.12f, time);
        return _deed switch
        {
            Deed.Heat => Poses.Heat(f, aim, at),
            Deed.Push => Poses.Push(f, aim, at),
            Deed.Dig => Poses.Scoop(f, aim, Mathf.Min(time / WorkTime, 1)),
            Deed.Fill => Poses.Press(f, aim, Mathf.Min(time / WorkTime, 1)),
            _ => f,
        };
    }

    // ------------------------------------------------------------------ places on the body

    /// <summary>The middle of a palm in the world, as it was last shown.</summary>
    public Vector3 Hand(bool left) => _skeleton.GlobalTransform * _rig.Palm(left, _lean);

    public Vector3 Chest() => _skeleton.GlobalTransform * _rig.Chest(_lean);

    public Vector3 Head() => _skeleton.GlobalTransform * _rig.Head(_lean);

    /// <summary>Where the hand will be when a spell started now leaves it: the pose of that moment, facing along aim.</summary>
    public Vector3 HandAtRelease(int deed, Vector3 aim)
    {
        (Deed was, Vector3 wasAim) = (_deed, _aim);
        (_deed, _aim) = ((Deed)deed, aim.Normalized());
        float yaw = Yaw(_aim) + 180;
        Figure under = _fly > 0.5f ? Poses.Hover(_rig.ArmsOut, _time, 0) : Poses.Idle(_rig.ArmsOut, _time, 0);
        _rig.Solve(Acting(under, ArmAim(yaw), Release));
        Vector3 at = _rig.Palm(false, _lean);
        if (_deed == Deed.Push) at = (at + _rig.Palm(true, _lean)) / 2;
        (_deed, _aim) = (was, wasAim);
        return Root + Vector3.Up * _rig.Lift + Turns.About(Vector3.Up, yaw) * at;
    }

    public bool FootDown(bool left) => _gait.FootDown(left);
    public Vector3 FootAt(bool left) => _gait.FootAt(left);
}
