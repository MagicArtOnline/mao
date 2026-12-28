namespace MAO.Creatures;

/// <summary>What the land is like at one place and time. All values are 0..1 except Warmth (degrees) and Slope (rise over run).</summary>
public readonly record struct WorldSample(double Warmth, double Mana, double Cover, double Water, double Slope, double Disturbance);

/// <summary>
/// The only way the creatures see the land. An adapter or a generator implements it; the answers must depend on nothing but
/// the arguments and the terrain edits made so far. Time is counted in world days: 0.0 is midnight, 0.5 is noon.
/// </summary>
public interface IWorldInput
{
    /// <summary>Side of a square region in metres. Region (x, z) covers x*size to (x+1)*size.</summary>
    double RegionSize { get; }

    /// <summary>False outside the edge of a bounded world.</summary>
    bool HasRegion(RegionId region);

    WorldSample Sample(double x, double z, double days);

    /// <summary>Daylight: 0 at night, 1 at noon.</summary>
    double Light(double days);

    /// <summary>Height of the first surface at or below a point. Inside solid ground it returns the height that was asked.</summary>
    double FloorBelow(Vec3 from);

    bool IsSolid(Vec3 at);
}

/// <summary>A place that drains heat for a while and gathers mana. It grows and fades over <see cref="Lab.EventRampDays"/>.</summary>
public sealed record ColdSpot(double X, double Z, double Radius, double StartDay, double EndDay, double Drain, double ManaGain)
{
    public double Strength(double x, double z, double days)
    {
        var ramp = Math.Clamp(Math.Min(days - StartDay, EndDay - days) / Lab.EventRampDays, 0, 1);
        var d2 = ((x - X) * (x - X) + (z - Z) * (z - Z)) / (Radius * Radius);
        return d2 >= 1 ? 0 : ramp * (1 - d2) * (1 - d2);
    }
}

/// <summary>The land with the running world events laid over it.</summary>
internal sealed class Surroundings(IWorldInput land)
{
    private const double Sky = 10_000;

    public IWorldInput Land => land;
    public List<ColdSpot> Events { get; } = [];

    public WorldSample Sample(double x, double z, double days)
    {
        var s = land.Sample(x, z, days);
        foreach (var e in Events)
        {
            var strength = e.Strength(x, z, days);
            if (strength > 0) s = s with { Warmth = s.Warmth - e.Drain * strength, Mana = Math.Min(1, s.Mana + e.ManaGain * strength) };
        }
        return s;
    }

    public Vec3 OnTop(double x, double z) => new(x, land.FloorBelow(new Vec3(x, Sky, z)), z);

    /// <summary>True when nothing solid lies between two points (checked every half metre).</summary>
    public bool ClearBetween(Vec3 a, Vec3 b)
    {
        var steps = (int)((b - a).Length / 0.5) + 1;
        for (var i = 1; i < steps; i++)
            if (land.IsSolid(a + (b - a) * ((double)i / steps))) return false;
        return true;
    }
}
