using static MAO.WorldGen.Noise;

namespace MAO.WorldGen;

/// <summary>Everything known about the ground at one place, for creature placement, spells and map drawing.</summary>
/// <param name="Height">The highest solid point (y is up, metres).</param>
/// <param name="Water">Level of the water surface, or null on dry land.</param>
/// <param name="Slope">Rise over run: 0 flat, 1 is 45 degrees.</param>
/// <param name="Trail">0..1: 1 on a trodden trail.</param>
/// <param name="Mana">0..1, lab scale.</param>
public readonly record struct Place(
    double Height, double? Water, double Slope, double Trail, RegionWeights Regions, Climate Climate, double Mana, Cover Cover);

/// <summary>Temperature in degrees Celsius; the rest 0..1. Lab numbers.</summary>
public readonly record struct Climate(double Temperature, double Moisture, double Wind, double Smoke);

/// <summary>How much grows or lies here, 0..1 each. The same numbers drive <see cref="World.Scatter"/>.</summary>
public readonly record struct Cover(double Grass, double Trees, double Shrubs, double Rocks);

/// <summary>
/// A generated world: a pure function of <see cref="GeneratorVersion"/> and a <see cref="WorldSpec"/>. Nothing is stored
/// except bounded caches, every query works at any place in any order, and all members may be called from any thread.
/// </summary>
public sealed partial class World
{
    /// <summary>Changes with every change of the output. A saved world keeps the version it was made with.</summary>
    public const int GeneratorVersion = 2;

    /// <summary>
    /// Feeds the random numbers. It stays when GeneratorVersion rises for a better shape of the same land, so that a chosen seed
    /// keeps its rivers, regions and hills; it rises only when every seed should give a new world.
    /// </summary>
    private const int Plan = 1;

    /// <summary>No cave lies deeper than this below the surface; deeper ground is solid until someone digs.</summary>
    public const double DeepestCave = 90;

    private readonly Regions _regions;
    private readonly Rivers _rivers;
    private readonly Landforms _land;
    private readonly Trails _trails;
    private readonly BoundedCache<(int X, int Z, int Level), ColumnGrid> _grids;
    private readonly ulong _hollow, _caveA, _caveB, _chamber, _caveArea, _climate, _mana, _growth;

    public World(WorldSpec spec)
    {
        if (!(spec.HalfSize > 0 && spec.HalfSize <= WorldSpec.LargestHalfSize))
            throw new ArgumentOutOfRangeException(nameof(spec), "the half size must be above 0 and at most WorldSpec.LargestHalfSize");
        Spec = spec;
        var sites = spec.Sites;
        var root = Hash.Channel(spec.Seed, Plan);
        _regions = new Regions(root);
        _rivers = new Rivers(root, _regions, sites);
        _land = new Landforms(root, _regions, _rivers, sites);
        _trails = new Trails(root, _land);
        _grids = new(256, key => new ColumnGrid(this, key.X, key.Z, key.Level));
        _hollow = Hash.Channel(root, 40);
        _caveA = Hash.Channel(root, 41);
        _caveB = Hash.Channel(root, 42);
        _chamber = Hash.Channel(root, 43);
        _caveArea = Hash.Channel(root, 44);
        _climate = Hash.Channel(root, 45);
        _mana = Hash.Channel(root, 46);
        _growth = Hash.Channel(root, 47);
        _things = Hash.Channel(root, 48);
        _landmarks = Hash.Channel(root, 49);
    }

    public WorldSpec Spec { get; }

    /// <summary>The three lands that open from the start, with their centres.</summary>
    public (Region Region, double X, double Z)[] OpeningLands() => _regions.OpeningLands();

    /// <summary>The trail stop nearest to a place; every stop can be reached on foot from the origin.</summary>
    public (double X, double Z) TrailStopNear(double x, double z)
    {
        var (i, j) = _trails.StopNear(x, z);
        return _trails.Stop(i, j);
    }

    /// <summary>Entries held by all caches; bounded for any amount of travel.</summary>
    public int CachedItems => _rivers.CachedTiles + _trails.CachedItems + _grids.Count;

    internal Rivers Rivers => _rivers;
    internal Regions RegionMap => _regions;
    internal ColumnGrid Grid(int chunkX, int chunkZ, int level) => _grids.Get((chunkX, chunkZ, level));

    internal Column ColumnAt(double x, double z) => _trails.Lay(_land.At(x, z), x, z);

    /// <summary>The highest solid point, before overhangs and caves take ground away. The cheapest query.</summary>
    public double Height(double x, double z) => ColumnAt(x, z).Height;

    /// <summary>The world height of a hand-made place's own zero.</summary>
    public double LevelOf(Site site) => _land.LevelOf(site);

    /// <summary>How much each region shapes a place.</summary>
    public RegionWeights RegionsAt(double x, double z) => ColumnAt(x, z).Regions;

    /// <summary>Metres into the ground, roughly: positive is solid, zero is the surface.</summary>
    public double Density(double x, double y, double z) => Density(ColumnAt(x, z), x, y, z);

    /// <summary>The first solid point going down, below any hollow: where something can stand under the open sky.</summary>
    public double Ground(double x, double z) => Ground(ColumnAt(x, z), x, z);

    public Place At(double x, double z)
    {
        var column = ColumnAt(x, z);
        var slope = Steepness(x, z);
        var climate = ClimateAt(column, x, z);
        return new Place(column.Height, column.IsWet ? column.Water : null, slope, column.Trail, column.Regions, climate,
            ManaAt(column, x, z), CoverAt(column, slope, climate.Moisture, x, z));
    }

    private double Steepness(double x, double z) => Length(
        (ColumnAt(x + 1, z).Height - ColumnAt(x - 1, z).Height) / 2,
        (ColumnAt(x, z + 1).Height - ColumnAt(x, z - 1).Height) / 2);

    internal double Density(in Column column, double x, double y, double z)
    {
        var depth = column.Height - y;
        if (depth <= 0 || depth >= DeepestCave) return depth;
        var density = depth;
        if (column.Carve > 0 && depth < 40)
        {
            // Hollows follow the soft layers of a cliff, so harder layers stay as ledges and thin walls open into arches.
            var hollow = 0.75 * Noise.At(_hollow, x / 21, y / 10, z / 21) + 0.3 * Noise.At(_hollow + 1, x / 8, y / 5, z / 8);
            density -= column.Carve * Math.Max(0, hollow - 0.02) * 1.7;
        }
        // Tunnels run where two noises are both near zero; chambers sit where a third is high.
        var area = Step(-0.25, 0.15, Noise.At(_caveArea, x / 420, z / 420).V);
        if (area > 0)
        {
            var open = Lerp(Step(4, 12, depth), 1, column.Mouths) * (1 - Step(DeepestCave - 30, DeepestCave - 5, depth)) * area;
            if (column.Shore > 0) open *= Step(12, 22, depth); // no cave drains a river
            if (open > 0)
            {
                double a = Noise.At(_caveA, x / 62, y / 40, z / 62), b = Noise.At(_caveB, x / 62, y / 40, z / 62);
                density = Math.Min(density, Away(40 * Math.Sqrt(a * a + b * b) - Lerp(-4, 4.2, open)));
                var chamber = Noise.At(_chamber, x / 52, y / 24, z / 52);
                density = Math.Min(density, Away(34 * (0.72 - 0.36 * open * Step(8, 18, depth) - chamber)));
            }
        }
        return density;
    }

    /// <summary>Lets a cave's field grow quickly away from its wall, so it does not bend a steep surface it never opens.</summary>
    private static double Away(double wall) => wall > 0 ? wall * (1 + wall) : wall;

    internal double Ground(in Column column, double x, double z)
    {
        if (column.Carve <= 0 && column.Mouths <= 0) return column.Height;
        const double step = 0.5;
        var y = column.Height - 0.01;
        while (Density(column, x, y, z) <= 0) y -= step;
        double solid = y, open = Math.Min(column.Height, y + step);
        for (var i = 0; i < 6; i++)
        {
            var middle = (solid + open) / 2;
            if (Density(column, x, middle, z) > 0) solid = middle;
            else open = middle;
        }
        return solid;
    }

    private Climate ClimateAt(in Column column, double x, double z)
    {
        var w = column.Regions;
        var temperature = 13 + 4 * Sum(_climate, x / 1700, z / 1700, 2) - 0.045 * column.Height + 5 * w.Swamp - 3 * w.Glass;
        var moisture = Math.Clamp(0.45 + 0.3 * Sum(_climate + 5, x / 900, z / 900, 2) + 0.4 * w.Swamp - 0.3 * w.Glass + 0.25 * column.Shore, 0, 1);
        var wind = Math.Clamp(0.25 + 0.55 * w.Ridge - 0.15 * w.Swamp + 0.003 * column.Height + 0.1 * Noise.At(_climate + 7, x / 300, z / 300).V, 0, 1);
        var smoke = Math.Clamp(w.Swamp * (0.45 + 0.6 * Noise.At(_climate + 8, x / 140, z / 140).V), 0, 1);
        return new Climate(temperature, moisture, wind, smoke);
    }

    /// <summary>Mana gathers in slow veins, in the glass of a strike, and round landmarks.</summary>
    private double ManaAt(in Column column, double x, double z)
    {
        var vein = 1 - Math.Min(1, Math.Abs(Noise.At(_mana, x / 520, z / 520).V) * 5);
        var mana = 0.18 + 0.12 * Noise.At(_mana + 1, x / 1100, z / 1100).V + 0.3 * vein * vein;
        if (column.CraterDistance < 1.2) mana += 0.35 * (1 - Step(0.2, 1.2, column.CraterDistance));
        foreach (var mark in Landmarks(x - 60, z - 60, x + 60, z + 60)) mana += 0.35 * Bump(Length(x - mark.X, z - mark.Z), 60);
        return Math.Clamp(mana, 0, 1);
    }

    private Cover CoverAt(in Column column, double slope, double moisture, double x, double z)
    {
        var w = column.Regions;
        var free = (1 - column.Trail) * (1 - Step(0.8, 1.3, slope));
        foreach (var site in Spec.Sites) free *= Step(site.Radius, site.Radius + site.Blend * 0.5, Length(x - site.X, z - site.Z));
        if (column.IsWet) free = 0;
        var grove = Step(-0.05, 0.4, Sum(_growth, x / 170, z / 170, 2) + 0.5 * (moisture - 0.5));
        var patch = 0.5 + 0.5 * Noise.At(_growth + 3, x / 23, z / 23).V;
        return new Cover(
            Grass: free * (0.55 + 0.45 * patch) * (w.Hills + 0.65 * w.Ridge + 0.45 * w.Swamp) * (1 - Step(0.45, 0.9, slope)),
            Trees: free * (0.75 * grove * w.Hills + 0.16 * w.Ridge * grove + 0.3 * w.Swamp * patch) * (1 - 0.8 * column.Shore * (1 - w.Swamp)),
            Shrubs: free * patch * (0.12 + 0.35 * grove) * (w.Hills + w.Ridge * 0.6 + w.Swamp),
            Rocks: (1 - column.Trail) * (free + 0.3 * Step(0.8, 1.3, slope)) * patch * patch * (0.08 * w.Hills + 0.5 * w.Ridge + 0.03 * w.Swamp + 0.8 * w.Glass));
    }
}
