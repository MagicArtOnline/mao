namespace MAO.Creatures;

public enum SpeciesKind { Swellhop, Dimlure }

/// <summary>What a creature may want. The species lists which of them it considers.</summary>
public enum Want { Rest, Feed, Roam, Avoid, Comfort, Lure }

/// <summary>Scores 0 outside Min..Max, 1 between Low and High, and a straight line in between.</summary>
public readonly record struct Band(double Min, double Low, double High, double Max)
{
    public double Score(double v) =>
        v <= Min || v >= Max ? 0 : v < Low ? (v - Min) / (Low - Min) : v > High ? (Max - v) / (Max - High) : 1;
}

/// <summary>A move with three parts: a wind-up everybody can see and hear, the act, and a pause afterwards.</summary>
public sealed record Move(string Name, string Motion, string Sound, int WindUpSteps, int RecoverSteps, double Reach);

/// <summary>One species as data. LAB VALUES, working names.</summary>
public sealed class Species
{
    public required SpeciesKind Kind { get; init; }
    public required bool DayActive { get; init; }
    public required int MaxPerRegion { get; init; }
    public required Band Warmth { get; init; }
    public required Band Mana { get; init; }
    public required Band Cover { get; init; }
    public required Band Water { get; init; }
    public required Band Slope { get; init; }
    /// <summary>Degrees it can stand at any hour; wider than <see cref="Warmth"/>, which is where it chooses to live.</summary>
    public required (double Low, double High) Bears { get; init; }
    public required double WalkSpeed { get; init; }
    public required double Fear { get; init; }
    public required double SightRange { get; init; }
    public required double HearingRange { get; init; }
    public required double WarmthRange { get; init; }
    public required double ManaRange { get; init; }
    public required Want[] Wants { get; init; }
    public required Move Move { get; init; }
    /// <summary>What an individual may carry; null means nothing. Each entry is equally likely.</summary>
    public required string?[] Carries { get; init; }

    /// <summary>Degrees by which a place is too cold or too hot to stay in.</summary>
    public double Unbearable(double warmth) => Math.Max(0, Math.Max(Bears.Low - warmth, warmth - Bears.High));

    /// <summary>How well a place suits this species, 0..1.</summary>
    public double Suitability(in WorldSample s) =>
        Warmth.Score(s.Warmth) * Mana.Score(s.Mana) * Cover.Score(s.Cover) * Water.Score(s.Water) * Slope.Score(s.Slope)
        * (1 - Math.Clamp(s.Disturbance, 0, 1));

    /// <summary>Daytime grazer: swells and hops away when approached; hot air inside makes it float.</summary>
    public static readonly Species Swellhop = new()
    {
        Kind = SpeciesKind.Swellhop, DayActive = true, MaxPerRegion = 6,
        Warmth = new(6, 14, 28, 38), Mana = new(-1, 0, 1, 2), Cover = new(-0.5, 0.1, 0.5, 0.95),
        Water = new(-0.3, 0.1, 0.4, 0.7), Slope = new(-1, 0, 0.35, 0.9),
        Bears = (3, 42), WalkSpeed = 1.6, Fear = 1.0, SightRange = 26, HearingRange = 20, WarmthRange = 4, ManaRange = 6,
        Wants = [Want.Rest, Want.Feed, Want.Roam, Want.Avoid, Want.Comfort],
        Move = new("hop away", "swells up and leans back", "rising creak", WindUpSteps: 8, RecoverSteps: 12, Reach: 1.5),
        Carries = [null, null, "burr seed", "striped husk", "clear bead"]
    };

    /// <summary>Night creature: sits still, lures with a light, swallows small objects that come within reach.</summary>
    public static readonly Species Dimlure = new()
    {
        Kind = SpeciesKind.Dimlure, DayActive = false, MaxPerRegion = 4,
        Warmth = new(-8, -4, 12, 24), Mana = new(0.2, 0.6, 1, 2), Cover = new(0.05, 0.4, 1, 2),
        Water = new(-0.3, 0, 0.5, 0.75), Slope = new(-1, 0, 0.5, 1.2),
        Bears = (-11, 32), WalkSpeed = 0.9, Fear = 0.45, SightRange = 14, HearingRange = 16, WarmthRange = 10, ManaRange = 22,
        Wants = [Want.Rest, Want.Lure, Want.Avoid, Want.Comfort],
        Move = new("snap", "its light sinks and flickers", "two low clicks", WindUpSteps: 10, RecoverSteps: 30, Reach: 1.8),
        Carries = [null, "glow thread", "smooth stone"]
    };

    public static readonly IReadOnlyList<Species> All = [Swellhop, Dimlure];
    public static Species Of(SpeciesKind kind) => All[(int)kind];
}

/// <summary>What an individual is born with. Never saved and never rolled twice: it is computed from the seed and the id.</summary>
public sealed record Traits(double Size, double Boldness, double Speed, double Hue, string? Carries)
{
    public static Traits Of(long seed, CreatureId id)
    {
        double Roll(int n) => Dice.Unit(seed, id.Key, (long)Dice.About.Trait, n);
        var carries = Species.Of(id.Species).Carries;
        var pick = (int)(Dice.Unit(seed, id.Key, (long)Dice.About.Carry) * carries.Length);
        return new Traits(0.8 + 0.4 * Roll(0), Roll(1), 0.85 + 0.3 * Roll(2), Roll(3), carries[pick]);
    }
}
