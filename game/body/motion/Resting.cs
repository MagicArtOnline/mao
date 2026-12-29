using Godot;

namespace MAO.WorldLab.Body;

/// <summary>Someone who is left standing does something now and then. Two moments, in turn, rare, and gone at once when he is needed.</summary>
public sealed class Resting
{
    /// <summary>Seconds of standing before the first one, and what is added to it by turns so that they never come like a clock.</summary>
    private const float Wait = 9;
    private static readonly float[] More = [0, 7, 3, 10];
    private const float HandTime = 4.2f, ShoulderTime = 3.4f;

    private float _still, _time = 99, _weight;
    private int _count;

    /// <summary>0..1: how much of a moment is shown. The head then follows it and not the aim.</summary>
    public float Amount => Turns.Ease(0, 1, _weight);
    private bool Hand => _count % 2 == 1;
    private float Length => Hand ? HandTime : ShoulderTime;

    public void StartAfresh() => (_still, _time, _weight, _count) = (0, 99, 0, 0);

    public void Advance(bool still, float delta)
    {
        _still = still ? _still + delta : 0;
        _time += delta;
        if (_still > Wait + More[_count % More.Length]) (_count, _still, _time) = (_count + 1, 0, 0);
        bool on = still && _count > 0 && _time < Length - 0.45f;
        _weight = Mathf.MoveToward(_weight, on ? 1 : 0, delta / (on ? 0.55f : still ? 0.5f : 0.16f));
    }

    public void On(ref Figure f)
    {
        if (_weight <= 0) return;
        float at = Mathf.Min(_time / Length, 1);
        f = Figure.Mix(f, Hand ? Poses.LookAtHand(f, at) : Poses.RollShoulder(f, at), Amount);
    }
}
