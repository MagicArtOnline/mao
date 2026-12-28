using static MAO.WorldGen.Noise;

namespace MAO.WorldGen;

/// <summary>
/// Everything about one vertical line of the world that the third dimension needs. Height is the highest solid point:
/// overhangs and caves only take ground away, so nothing is ever solid above it.
/// </summary>
/// <param name="Water">Level of the water surface here and a little past the shore; NaN far from water.</param>
/// <param name="Carve">How deep, in metres, hollows may eat into this place (cliffs only).</param>
/// <param name="Mouths">0..1: how freely caves may break through the surface here.</param>
/// <param name="Shore">0..1: closeness to water, for gravel, mud and reeds.</param>
/// <param name="Trail">0..1: 1 on a trodden trail.</param>
internal readonly record struct Column(
    double Height, double Water, double Carve, double Mouths, double Shore, double Trail,
    RegionWeights Regions, double CraterDistance)
{
    public bool IsWet => Water > Height;
}

/// <summary>The ground before trails: landforms of the four regions, cut by valleys, with hand-made places set in.</summary>
internal sealed class Landforms
{
    private const double WindX = 0.8, WindZ = 0.6; // the ridges' long axis, a unit vector

    private readonly Regions _regions;
    private readonly Rivers _rivers;
    private readonly (Site Site, double Level)[] _sites;
    private readonly ulong _hills, _ridge, _terrace, _swamp, _glass, _detail;

    public Landforms(ulong seed, Regions regions, Rivers rivers, IReadOnlyList<Site> sites)
    {
        _regions = regions;
        _rivers = rivers;
        _hills = Hash.Channel(seed, 20);
        _ridge = Hash.Channel(seed, 21);
        _terrace = Hash.Channel(seed, 22);
        _swamp = Hash.Channel(seed, 23);
        _glass = Hash.Channel(seed, 24);
        _detail = Hash.Channel(seed, 25);
        _sites = [];
        // A site stands on the average of the land it replaces, so its rim needs the least cutting and filling.
        _sites = sites.Select(s => (s, Enumerable.Range(0, 25).Average(
            k => At(s.X + (k % 5 - 2) * 0.5 * s.Radius, s.Z + (k / 5 - 2) * 0.5 * s.Radius).Height))).ToArray();
    }

    public Column At(double x, double z)
    {
        var (bx, bz) = _regions.Bend(x, z);
        var macro = _regions.At(bx, bz);
        var w = macro.Regions;

        double rise = 0, cliff = 0;
        var high = w.Hills + w.Ridge;
        if (high > 0)
        {
            if (w.Hills > 0) rise += w.Hills * Hills(bx, bz);
            if (w.Ridge > 0) rise += w.Ridge * Ridge(bx, bz);
            (rise, cliff) = Terrace(rise, bx, bz, w);
        }
        if (w.Swamp > 0) rise += w.Swamp * (0.5 + 0.9 * Noise.At(_swamp, bx / 34, bz / 34).V + 0.35 * Noise.At(_swamp, bx / 8, bz / 8).V);
        if (macro.Crater is { } crater) rise += Strike(bx, bz, crater, macro.CraterDistance);
        rise += (0.5 * Noise.At(_detail, x / 17, z / 17).V + 0.16 * Noise.At(_detail, x / 5, z / 5).V) * (1 - 0.6 * w.Swamp);

        var height = macro.Base + rise;
        var water = double.NaN;
        double shore = 0, dry = 1;
        var field = _rivers.At(bx, bz);
        if (field.Edge < Rivers.Reach)
        {
            // Flat valley floor beside the water, then a slope up to the natural land.
            var width = 95 * w.Hills + 62 * w.Ridge + 48 * w.Swamp + 70 * w.Glass;
            dry = Step(0, width, field.Edge);
            var floor = field.Level + Math.Min(0.9, field.Edge * 0.22) + 0.02 * field.Edge - field.Bed;
            var land = height + Math.Max(0, field.Level + 0.9 - height) * (1 - dry);
            height = Lerp(floor, land, dry);
            shore = Math.Min(1, (1 - Step(0.5, 9, field.Edge)) * (0.8 + 0.4 * Noise.At(_detail, x / 13, z / 13).V));
            if (field.Edge < 5) water = field.Level;
        }

        var carve = cliff * 20 * Step(0.15, 0.6, dry);
        var mouths = Math.Max(cliff, 0.55 * w.Ridge) * Step(0.3, 0.8, dry);
        foreach (var (site, level) in _sites)
        {
            var outside = Step(site.Radius, site.Radius + site.Blend, Length(x - site.X, z - site.Z));
            if (outside >= 1) continue;
            height = Lerp(level + site.ReliefAt(x, z), height, outside);
            carve *= outside;
            mouths *= Step(0.6, 1, outside);
        }
        return new Column(height, water, carve, mouths, shore, 0, w, macro.CraterDistance);
    }

    public double LevelOf(Site site) => _sites.First(s => s.Site == site).Level;

    /// <summary>0 inside a hand-made place, 1 a few metres outside it.</summary>
    public double Movable(double x, double z)
    {
        var free = 1.0;
        foreach (var (site, _) in _sites) free *= Step(site.Radius, site.Radius + 12, Length(x - site.X, z - site.Z));
        return free;
    }

    private double Hills(double x, double z)
    {
        var lift = 0.5 + 0.5 * Noise.At(_hills + 9, x / 900, z / 900).V;
        var s = Math.Clamp(0.45 + 1.15 * Eroded(_hills, x / 390, z / 390, 6), 0, 1.3);
        return 3 + (22 + 68 * lift) * s * s;
    }

    /// <summary>Long crests along the wind with slate fins on them.</summary>
    private double Ridge(double x, double z)
    {
        double along = (x * WindX + z * WindZ) / 2.1, across = z * WindX - x * WindZ;
        var crest = Ridged(_ridge, along / 520, across / 520, 5);
        var fins = Ridged(_ridge + 9, along / 74, across / 46, 2);
        var worn = Math.Max(0, 0.4 + 1.1 * Eroded(_ridge + 20, x / 300, z / 300, 5));
        return 8 + 135 * crest * (0.65 + 0.5 * crest) + 42 * worn + 15 * fins * Step(0.25, 0.7, crest);
    }

    /// <summary>Bends slopes into benches and cliffs where the rock is hard. The second result is 1 on a cliff.</summary>
    private (double, double) Terrace(double rise, double x, double z, RegionWeights w)
    {
        var hard = Step(0.08, 0.45, Noise.At(_terrace, x / 480, z / 480).V) * (0.75 * w.Hills + w.Ridge);
        if (hard <= 0) return (rise, 0);
        var bench = 24 + 8 * Noise.At(_terrace + 1, x / 900, z / 900).V;
        var layer = (rise + 7 * Noise.At(_terrace + 2, x / 190, z / 190).V) / bench;
        var whole = Math.Floor(layer);
        var part = layer - whole;
        var stepped = 0.22 * part + 0.78 * Step(0.38, 0.62, part);
        return (rise + (stepped - part) * bench * hard, hard * Step(0.36, 0.44, part) * (1 - Step(0.62, 0.8, part)));
    }

    /// <summary>A meteor strike: bowl, broken rim, thrown-out ground, and a floor of tilted glass plates.</summary>
    private double Strike(double x, double z, Crater crater, double distance)
    {
        distance += 0.13 * Noise.At(_glass + 1, x / 120, z / 120).V;
        var broken = 0.55 + 0.6 * Noise.At(_glass, x / 95, z / 95).V;
        var bowl = -17 * (1 - Step(0.15, 0.92, distance)) + 7 * Bump(distance, 0.24);
        var rim = 27 * broken * (distance < 1 ? Step(0.62, 1, distance) : 1 - Step(1, 1.85, distance));
        var plates = Plates(x, z) * (1 - Step(0.85, 1.35, distance));
        return bowl + rim + plates;
    }

    private double Plates(double x, double z)
    {
        const double size = 19;
        int cx = (int)Math.Floor(x / size), cz = (int)Math.Floor(z / size);
        double nearest = double.MaxValue, second = double.MaxValue, height = 0;
        for (var i = cx - 1; i <= cx + 1; i++)
            for (var j = cz - 1; j <= cz + 1; j++)
            {
                var h = Hash.At(_glass, i, j);
                double dx = x - (i + Hash.Unit(h, 1)) * size, dz = z - (j + Hash.Unit(h, 2)) * size;
                var d = dx * dx + dz * dz;
                if (d >= nearest)
                {
                    second = Math.Min(second, d);
                    continue;
                }
                (second, nearest) = (nearest, d);
                var (tx, tz) = Direction(h);
                height = 0.2 + 2.4 * Hash.Unit(h, 3) + 0.24 * Hash.Unit(h, 4) * (dx * tx + dz * tz);
            }
        // Fine ground fills the gaps between plates.
        return height * Step(0, 3.2, Math.Sqrt(second) - Math.Sqrt(nearest));
    }
}
