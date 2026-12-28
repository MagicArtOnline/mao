namespace MAO.WorldGen;

/// <summary>
/// Everything that decides a world, besides the version of the generator. Two machines with an equal spec and version make the
/// same world to the last bit, so an official map is one spec written down, and a player's own map is another.
/// </summary>
/// <param name="HalfSize">
/// Metres from the centre to each edge of the square world, at most <see cref="LargestHalfSize"/>. What happens at the edge is
/// not decided, so the land simply goes on past it and <see cref="Contains"/> tells the game where the world ends.
/// </param>
/// <param name="Sites">Hand-made places, at fixed positions.</param>
public sealed record WorldSpec(ulong Seed, double HalfSize, params Site[] Sites)
{
    /// <summary>About the size of the Earth: 40,000 km across.</summary>
    public const double EarthHalfSize = 20_000_000;

    /// <summary>Farther out the 32-bit lattice indices would no longer be safe.</summary>
    public const double LargestHalfSize = 50_000_000;

    public bool Contains(double x, double z) => Math.Abs(x) <= HalfSize && Math.Abs(z) <= HalfSize;

    /// <summary>Names exactly this land. Saved changes are recorded against it, like the baseline name of the terrain delta.</summary>
    public string BaselineId => FormattableString.Invariant(
        $"worldgen/{World.GeneratorVersion}:{Seed}:{HalfSize:0}:{string.Join('+', Sites.Select(s => s.Id))}");
}
