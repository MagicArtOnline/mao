using Godot;

namespace MAO.WorldLab.Body;

/// <summary>A jump or a fall from leaving the ground to standing again: which pose, how much of it, and how hard the landing was.</summary>
public sealed class Airborne
{
    /// <summary>From this speed (m/s) a landing goes down on a hand, and at this one as deep and long as it gets.</summary>
    private const float HardFrom = 7.5f, HardFull = 12;
    private const float Hold = 0.16f, HoldMore = 0.24f, Rise = 0.55f, Drop = 0.07f;
    /// <summary>Seconds of falling after which the body spreads against the wind.</summary>
    private const float LongFall = 0.75f, LongFull = 1.4f;

    private float _time, _fall, _up, _run, _crouchTime = 99, _hard;
    private bool _mirrored;

    /// <summary>0..1: how much of the pose is in the air, and how much is a hard landing.</summary>
    public float Amount { get; private set; }
    public float Crouch { get; private set; }

    public void StartAfresh() => (Amount, Crouch, _crouchTime, _hard, _time, _fall) = (0, 0, 99, 0, 0, 0);

    public void Leave(bool leftLeads, float speed) => (_mirrored, _run, _time, _crouchTime) = (!leftLeads, Turns.Ease(1, 5, speed), 0, 99);

    public void Land(float speed)
    {
        _hard = Turns.Ease(HardFrom, HardFull, speed);
        if (speed > HardFrom) (_crouchTime, _hard) = (0, 0.55f + 0.45f * _hard);
    }

    public void Advance(bool inAir, Vector3 velocity, float delta)
    {
        Amount = Mathf.Lerp(Amount, inAir ? 1 : 0, Turns.Share(inAir ? 19 : 17, delta));
        if (inAir)
        {
            _time += delta;
            _up = Mathf.Lerp(_up, velocity.Y, Turns.Share(16, delta));
            _fall = velocity.Y < -1 ? _fall + delta : 0;
        }
        bool leaves = inAir || (velocity with { Y = 0 }).Length() > 1;
        // whoever wants to walk on is let up sooner
        _crouchTime += delta * (leaves && _crouchTime > 0.12f ? 2.6f : 1);
        float over = Drop + Hold + HoldMore * _hard;
        Crouch = _crouchTime > 90 ? 0 : _hard * Turns.Ease(0, Drop, _crouchTime) * Turns.Ease(over + Rise, over, _crouchTime);
    }

    public Figure Pose(float hang, float time)
    {
        Figure down = Poses.Falling(hang, time, Turns.Ease(LongFall, LongFull, _fall)), top = Poses.Floating(hang, _run), up = Poses.Rising(hang, _run);
        Figure f = Figure.Mix(Figure.Mix(down, top, Turns.Ease(-3.4f, -0.6f, _up)), up, Turns.Ease(0.4f, 2.8f, _up));
        return _mirrored ? f.Mirrored() : f;
    }
}
