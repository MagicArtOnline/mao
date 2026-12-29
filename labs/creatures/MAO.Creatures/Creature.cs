using System.Text.Json.Serialization;

namespace MAO.Creatures;

/// <summary>
/// How much of a creature is simulated. Numbers: it is only counted with its region and has no place in the world. Mover: it has
/// a place and walks, cheaply. Full: it also senses players and uses its moves.
/// </summary>
public enum Detail { Numbers, Mover, Full }

/// <summary>The physical conditions, named and limited the same way for a creature as for a player.</summary>
[Flags]
public enum Conditions { None = 0, Hot = 1, Wet = 2, Frozen = 4 }

public enum MovePhase { None, WindUp, Recover }

/// <summary>One individual. Everything with a [JsonInclude] is saved; the rest is computed again after loading.</summary>
public sealed class Creature
{
    [JsonInclude] public CreatureId Id { get; internal set; }
    [JsonInclude] public RegionId Home { get; internal set; }
    /// <summary>Which of the region's homes it shares with others; a group rests and roams together.</summary>
    [JsonInclude] public int Group { get; internal set; }
    [JsonInclude] public Detail Detail { get; internal set; }

    [JsonInclude] public Vec3 Position { get; internal set; }
    [JsonInclude] public Vec3 Velocity { get; internal set; }
    [JsonInclude] public Vec3 Facing { get; internal set; } = new(1, 0, 0);
    [JsonInclude] public bool Airborne { get; internal set; }
    [JsonInclude] public bool Floating { get; internal set; }
    [JsonInclude] public bool Climbing { get; internal set; }
    [JsonInclude] internal double ClimbTo { get; set; }

    [JsonInclude] public double Temperature { get; internal set; }
    [JsonInclude] public double Wetness { get; internal set; }
    [JsonInclude] public double Hunger { get; internal set; }
    [JsonInclude] public double Fatigue { get; internal set; }
    [JsonInclude] public double Alarm { get; internal set; }
    [JsonInclude] public Vec3 AlarmFrom { get; internal set; }

    [JsonInclude] public Want Want { get; internal set; }
    [JsonInclude] public Vec3 Goal { get; internal set; }
    [JsonInclude] public MovePhase Phase { get; internal set; }
    [JsonInclude] public long PhaseEnds { get; internal set; }
    /// <summary>How far a Swellhop is blown up, 0..1.</summary>
    [JsonInclude] public double Swell { get; internal set; }
    /// <summary>How bright a Dimlure's light is, 0..1.</summary>
    [JsonInclude] public double Light { get; internal set; }

    /// <summary>True once the thing it was born carrying has left it. It is never filled again.</summary>
    [JsonInclude] public bool CarryGone { get; internal set; }
    /// <summary>Ids of the world's small things it has swallowed.</summary>
    [JsonInclude] public List<int> Swallowed { get; internal set; } = [];

    internal const long NeverPlaced = -1;
    [JsonInclude] internal long LastUpdate { get; set; } = NeverPlaced;
    [JsonInclude] internal long LastThink { get; set; }
    [JsonInclude] internal Progress Progress { get; set; } = new();

    [JsonIgnore] public Traits Traits { get; internal set; } = null!;
    [JsonIgnore] public Species Species => Species.Of(Id.Species);
    [JsonIgnore] public Conditions Conditions => ConditionsOf(Temperature, Wetness);
    [JsonIgnore] public bool Placed => Detail != Detail.Numbers;
    [JsonIgnore] public string? Carries => CarryGone ? null : Traits.Carries;
    /// <summary>How often in a row it failed to get nearer to its goal; 0 when it moves freely.</summary>
    [JsonIgnore] public int Stuck => Progress.Stuck;

    /// <summary>Where the others see it: its place when the step began, so the order of updates cannot matter.</summary>
    [JsonIgnore] internal Vec3 SeenAt { get; set; }

    public static Conditions ConditionsOf(double temperature, double wetness) =>
        (temperature >= Lab.HotAbove ? Conditions.Hot : 0) | (wetness >= Lab.WetAbove ? Conditions.Wet : 0)
        | (temperature <= Lab.FrozenBelow ? Conditions.Frozen : 0);
}

/// <summary>What the navigation remembers to notice that a creature is not getting anywhere.</summary>
internal sealed class Progress
{
    [JsonInclude] public Vec3 Goal { get; internal set; }
    [JsonInclude] public double Best { get; internal set; } = double.MaxValue;
    [JsonInclude] public long JudgeAt { get; internal set; }
    [JsonInclude] public int Stuck { get; internal set; }
    [JsonInclude] public int Side { get; internal set; } = 1;
    [JsonInclude] public Vec3? Detour { get; internal set; }
}

/// <summary>A small loose object of the world. It exists once: on the ground, or inside the creature that swallowed it.</summary>
public sealed record Thing(int Id, Vec3 Position, double Size, CreatureId? HeldBy = null);

/// <summary>What the adapter tells about a player at each step. Noise and Mana are 0..1, Warmth in degrees.</summary>
public sealed record PlayerView(int Id, Vec3 Position, double Noise = 0.5, double Warmth = 30, double Mana = 0);

public enum EventKind { Appeared, Vanished, WindUp, MoveBroken, Act, Struck, Swallowed, Dropped, DugOut, Died }

/// <summary>Something an adapter shows or plays. <see cref="What"/> names the motion or object, <see cref="Sound"/> the sound to play, if any.</summary>
public sealed record CreatureEvent(long Step, EventKind Kind, CreatureId Who, Vec3 Where, string What = "", string Sound = "", int Player = -1, int Thing = -1);
