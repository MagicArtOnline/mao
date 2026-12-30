using Godot;

namespace MAO.WorldLab.Body;

/// <summary>Things the upper body does on request. The numbers are the ones avatar.gd sends.</summary>
public enum Deed { None, Heat, Push, Dig, Fill, Both, Refused, PickUp, PutDown }

/// <summary>What the hands are doing: when a deed is out, how long it holds and how it is let go, over any pose of the legs.</summary>
public sealed class Deeds
{
    /// <summary>Seconds until the hand is out: as long as the effect takes to gather (look/fx/heat_fx.gd).</summary>
    public const float Release = 0.08f;
    private const float Hold = 0.30f, Recover = 0.55f, WorkTime = 0.75f, RefusedTime = 0.62f, PickUpTime = 0.95f, PutDownTime = 0.75f;

    private float _time = 99, _weight;
    private Deed _deed;

    public void StartAfresh() => (_deed, _time, _weight) = (Deed.None, 99, 0);

    public void Start(Deed deed) => (_deed, _time) = (deed, 0);

    /// <summary>A cast is on its way out.</summary>
    public bool Quick => _deed is Deed.Heat or Deed.Push or Deed.Both && _time < Release + 0.05f;
    /// <summary>How far a cast wants the body to step into it.</summary>
    public float Lunge => _deed is Deed.Heat or Deed.Push or Deed.Both ? Turns.Ease(0.25f, 1, _weight) : 0;
    public bool Busy => _weight > 0.01f;

    private static float Length(Deed deed) => deed switch
    {
        Deed.Dig or Deed.Fill => WorkTime, Deed.Refused => RefusedTime, Deed.PickUp => PickUpTime, Deed.PutDown => PutDownTime, _ => Release + Hold,
    };

    public void Advance(float delta)
    {
        _time += delta;
        bool cast = _deed is Deed.Heat or Deed.Push or Deed.Both;
        if (_deed != Deed.None && _time < Length(_deed)) _weight = Mathf.Lerp(_weight, 1, Turns.Share(cast ? 42 : 17, delta));
        else _weight = Mathf.MoveToward(_weight, 0, delta / Recover);
    }

    /// <summary>tool: his right hand holds one, and digging is done with it.</summary>
    public void On(ref Figure f, Vector3 aim, bool tool)
    {
        if (_weight > 0) f = Figure.Mix(f, Show(_deed, f, aim, _time, tool), Turns.Ease(0, 1, _weight));
    }

    /// <summary>A deed at a moment of it, over a pose.</summary>
    public static Figure Show(Deed deed, in Figure f, Vector3 aim, float time, bool tool = false)
    {
        // the hand goes out, a little too far, and gives once the spell has left it
        float at = Turns.Ease(-Release, Release, time) - 0.26f * Turns.Ease(Release, Release + 0.10f, time) + 0.10f * Turns.Ease(Release + 0.10f, Release + Hold, time);
        float through = Mathf.Min(time / Length(deed), 1);
        return deed switch
        {
            Deed.Heat => Acts.Heat(f, aim, at),
            Deed.Push => Acts.Push(f, aim, at),
            Deed.Both => Acts.Both(f, aim, at),
            Deed.Dig or Deed.Fill when tool => Acts.Spade(f, through, deed == Deed.Fill),
            Deed.Dig => Acts.Scoop(f, aim, through),
            Deed.Fill => Acts.Press(f, aim, through),
            Deed.Refused => Acts.Refused(f, aim, through),
            Deed.PickUp => Acts.PickUp(f, aim, through),
            // the same way backwards: from the chest down to the ground, the hand opens, and up without it
            Deed.PutDown => Acts.PickUp(f, aim, 1 - through),
            _ => f,
        };
    }
}
