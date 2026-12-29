using static MAO.WorldGen.Noise;

namespace MAO.WorldGen;

public enum Region { Hills, Swamp, Ridge, Glass }

/// <summary>How much each region shapes a place; the four always add up to 1.</summary>
public readonly record struct RegionWeights(double Hills, double Swamp, double Ridge, double Glass)
{
    public Region Strongest =>
        Glass >= Hills && Glass >= Swamp && Glass >= Ridge ? Region.Glass
        : Ridge >= Hills && Ridge >= Swamp ? Region.Ridge
        : Swamp >= Hills ? Region.Swamp : Region.Hills;
}

/// <summary>A meteor strike: the glass field is one of these. Radius is the distance from the centre to the rim.</summary>
internal readonly record struct Crater(double X, double Z, double Radius);

/// <summary>The large shape of the land at one place. Base is the valley floor that every landform rises from.</summary>
internal readonly record struct Macro(double Base, RegionWeights Regions, Crater? Crater, double CraterDistance);

/// <summary>
/// Regions and the broad height of the land, from low-frequency noise. Works in bent coordinates (see <see cref="Bend"/>), so
/// no border is straight. The start is not left to chance: the three lands that open from the station (D128) are anchored
/// about 900 m from the origin in three directions the seed chooses, and gentle hills are kept around the origin.
/// </summary>
internal sealed class Regions
{
    private const double AnchorDistance = 900;
    private const double CraterGrid = 2600;
    private const double CraterReach = 1.9; // in radii: where the thrown-out ground ends

    private readonly ulong _bendX, _bendZ, _base, _ridge, _swamp, _crater, _edge;
    private readonly (double X, double Z) _ridgeAnchor, _swampAnchor;
    private readonly Crater _startCrater;

    public Regions(ulong seed)
    {
        _bendX = Hash.Channel(seed, 0);
        _bendZ = Hash.Channel(seed, 1);
        _base = Hash.Channel(seed, 2);
        _ridge = Hash.Channel(seed, 3);
        _swamp = Hash.Channel(seed, 4);
        _crater = Hash.Channel(seed, 5);
        _edge = Hash.Channel(seed, 6);

        var h = Hash.At(_crater, 0, 0);
        var (c, s) = Direction(h);
        const double turnC = -0.5, turnS = 0.8660254037844386; // 120 degrees
        var second = (X: c * turnC - s * turnS, Z: c * turnS + s * turnC);
        var third = (X: c * turnC + s * turnS, Z: -c * turnS + s * turnC);
        if ((h & 0x8000) != 0) (second, third) = (third, second);
        _ridgeAnchor = (c * AnchorDistance, s * AnchorDistance);
        _swampAnchor = (second.X * AnchorDistance, second.Z * AnchorDistance);
        _startCrater = new Crater(third.X * AnchorDistance, third.Z * AnchorDistance, 190);
    }

    /// <summary>World position to bent position. A gentle, one-to-one distortion shared by regions, landforms and water.</summary>
    public (double X, double Z) Bend(double x, double z) => (
        x + 42 * Noise.At(_bendX, x / 460, z / 460).V + 15 * Noise.At(_bendX, x / 150, z / 150).V + 3 * Noise.At(_bendX, x / 47, z / 47).V,
        z + 42 * Noise.At(_bendZ, x / 460, z / 460).V + 15 * Noise.At(_bendZ, x / 150, z / 150).V + 3 * Noise.At(_bendZ, x / 47, z / 47).V);

    /// <summary>The world position that <see cref="Bend"/> maps to (x, z).</summary>
    public (double X, double Z) Unbend(double x, double z)
    {
        double wx = x, wz = z;
        for (var i = 0; i < 40; i++)
        {
            var (bx, bz) = Bend(wx, wz);
            wx += x - bx;
            wz += z - bz;
        }
        return (wx, wz);
    }

    public Macro At(double x, double z)
    {
        var broad = Noise.At(_base, x / 3800, z / 3800).V;
        var fromStart = Length(x, z);
        var toRidge = Bump(Length(x - _ridgeAnchor.X, z - _ridgeAnchor.Z), 850);
        var toSwamp = Bump(Length(x - _swampAnchor.X, z - _swampAnchor.Z), 800);
        var calm = Bump(fromStart, 800);

        // Ragged edges at two scales, then smooth weights.
        var ragged = 0.30 * Noise.At(_edge, x / 430, z / 430).V + 0.13 * Noise.At(_edge, x / 130, z / 130).V;
        var ridge = Step(0.04, 0.58, Sum(_ridge, x / 2300, z / 2300, 2) * 1.2 + ragged + 0.9 * toRidge - 0.9 * calm - 0.8 * toSwamp);
        var swamp = Step(0.10, 0.34, Sum(_swamp, x / 1900, z / 1900, 2) * 1.2 - 0.25 * broad + ragged + 0.9 * toSwamp - 0.9 * calm - 0.8 * toRidge)
                    * (1 - ridge);

        var (crater, distance) = NearestCrater(x, z);
        var glass = 1 - Step(1.05, 1.55, distance + 0.4 * ragged);
        ridge *= 1 - glass;
        swamp *= 1 - glass;

        // Mostly one very long wave: every extra hollow at this scale would be one more lake without an outlet.
        var height = 95 * broad + 24 * Noise.At(_base + 1, x / 1500, z / 1500).V * (1 - 0.85 * swamp) + 45 * ridge - 12 * swamp;
        return new Macro(height, new RegionWeights(1 - glass - ridge - swamp, swamp, ridge, glass), crater, distance);
    }

    /// <summary>The crater whose thrown-out ground reaches this place, and the distance to its centre in radii.</summary>
    private (Crater?, double) NearestCrater(double x, double z)
    {
        Crater? best = null;
        var bestDistance = CraterReach;
        Span<Crater> near = stackalloc Crater[MostCraters];
        foreach (var c in near[..CratersNear(x, z, near)])
        {
            var d = Length(x - c.X, z - c.Z) / c.Radius;
            if (d < bestDistance) (best, bestDistance) = (c, d);
        }
        return (best, bestDistance);
    }

    public const int MostCraters = 10;

    /// <summary>Every crater that can matter within 1 km of the place. Returns how many were written.</summary>
    public int CratersNear(double x, double z, Span<Crater> found)
    {
        var count = 0;
        found[count++] = _startCrater;
        int cx = (int)Math.Floor(x / CraterGrid), cz = (int)Math.Floor(z / CraterGrid);
        for (var i = cx - 1; i <= cx + 1; i++)
            for (var j = cz - 1; j <= cz + 1; j++)
            {
                var h = Hash.At(_crater, i, j);
                if (Hash.Unit(h) > 0.45) continue;
                double px = (i + 0.2 + 0.6 * Hash.Unit(h, 1)) * CraterGrid, pz = (j + 0.2 + 0.6 * Hash.Unit(h, 2)) * CraterGrid;
                if (Length(px, pz) > 2300) found[count++] = new Crater(px, pz, 140 + 120 * Hash.Unit(h, 3));
            }
        return count;
    }

    /// <summary>Centres of the three opening lands in world coordinates.</summary>
    public (Region Region, double X, double Z)[] OpeningLands()
    {
        var ridge = Unbend(_ridgeAnchor.X, _ridgeAnchor.Z);
        var swamp = Unbend(_swampAnchor.X, _swampAnchor.Z);
        var glass = Unbend(_startCrater.X, _startCrater.Z);
        return [(Region.Ridge, ridge.X, ridge.Z), (Region.Swamp, swamp.X, swamp.Z), (Region.Glass, glass.X, glass.Z)];
    }
}
