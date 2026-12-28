using static MAO.WorldGen.Noise;

namespace MAO.WorldGen;

/// <summary>One point of a river or trail line: where, at what level, and how far the flat or wet part reaches to each side.</summary>
internal readonly record struct StripPoint(double X, double Z, double Level, double Half);

/// <summary>
/// A piece of a line that shapes the ground around it. A round pool is a piece whose two ends are the same point.
/// Depth is how far the bed lies below the level in the middle.
/// </summary>
internal readonly record struct Strip(StripPoint A, StripPoint B, double Depth)
{
    /// <summary>Distance from the middle line, level and half width at the nearest point of the piece.</summary>
    public (double Distance, double Level, double Half) Nearest(double x, double z)
    {
        double dx = B.X - A.X, dz = B.Z - A.Z;
        var length = dx * dx + dz * dz;
        var t = length > 0 ? Math.Clamp(((x - A.X) * dx + (z - A.Z) * dz) / length, 0, 1) : 0;
        return (Length(x - A.X - dx * t, z - A.Z - dz * t), Lerp(A.Level, B.Level, t), Lerp(A.Half, B.Half, t));
    }

    public bool Touches(double minX, double minZ, double maxX, double maxZ, double reach)
    {
        reach += Math.Max(A.Half, B.Half);
        return Math.Max(A.X, B.X) > minX - reach && Math.Min(A.X, B.X) < maxX + reach
            && Math.Max(A.Z, B.Z) > minZ - reach && Math.Min(A.Z, B.Z) < maxZ + reach;
    }
}

/// <summary>What the strips around a place add up to. Edge is the distance outside the nearest edge (0 inside).</summary>
internal readonly record struct StripField(double Edge, double Level, double Bed)
{
    public static readonly StripField None = new(double.PositiveInfinity, 0, 0);

    /// <summary>
    /// Every strip within reach takes part, weighted by nearness, so the level has no step where two lines meet and a strip
    /// that leaves reach fades out first. Bed is the depth below the level (0 outside).
    /// </summary>
    public static StripField Of(Strip[] strips, double x, double z, double reach)
    {
        double edge = double.PositiveInfinity, bed = 0, sum = 0, weights = 0;
        foreach (var strip in strips)
        {
            var (distance, level, half) = strip.Nearest(x, z);
            var outside = Math.Max(0, distance - half);
            if (outside >= reach) continue;
            edge = Math.Min(edge, outside);
            var inside = Math.Max(0, 1 - distance / half * (distance / half));
            bed = Math.Max(bed, strip.Depth * inside);
            var fade = 1 - outside / reach;
            var weight = fade * fade / (outside * outside + 0.05);
            sum += weight * level;
            weights += weight;
        }
        return weights > 0 ? new StripField(edge, sum / weights, bed) : None;
    }
}
