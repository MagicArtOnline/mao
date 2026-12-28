namespace MAO.Creatures;

/// <summary>
/// A point or direction in metres; Y is up. The library uses only + - * / and square roots, which give the same bits on every
/// platform; sine, exponent and similar functions do not promise that.
/// </summary>
public readonly record struct Vec3(double X, double Y, double Z)
{
    public static Vec3 operator +(Vec3 a, Vec3 b) => new(a.X + b.X, a.Y + b.Y, a.Z + b.Z);
    public static Vec3 operator -(Vec3 a, Vec3 b) => new(a.X - b.X, a.Y - b.Y, a.Z - b.Z);
    public static Vec3 operator *(Vec3 a, double k) => new(a.X * k, a.Y * k, a.Z * k);
    public Vec3 Up(double metres) => this with { Y = Y + metres };
    internal Vec3 Flat() => this with { Y = 0 };
    internal double Length => Math.Sqrt(X * X + Y * Y + Z * Z);
    internal double FlatDistance(Vec3 other) => (this - other).Flat().Length;
    internal Vec3 FlatDirection() { var l = Flat().Length; return l < 1e-9 ? default : Flat() * (1 / l); }
}

public readonly record struct RegionId(int X, int Z) : IComparable<RegionId>
{
    public static RegionId At(double x, double z, double size) => new((int)Math.Floor(x / size), (int)Math.Floor(z / size));
    public int CompareTo(RegionId o) => (X, Z).CompareTo((o.X, o.Z));
}

/// <summary>
/// Who an individual is, for ever: species, the region it was born in, its place in that region's list, and how many held that
/// place before it. Everything it is born with is computed from this and the world seed, so it cannot be rolled again.
/// </summary>
public readonly record struct CreatureId(SpeciesKind Species, int X, int Z, int Index, int Generation) : IComparable<CreatureId>
{
    internal long Key => (long)Dice.Hash((long)Species, X, Z, Index, Generation);
    public int CompareTo(CreatureId o) =>
        ((int)Species, X, Z, Index, Generation).CompareTo(((int)o.Species, o.X, o.Z, o.Index, o.Generation));
    public override string ToString() => $"{Species}({X},{Z})#{Index}.{Generation}";
}

/// <summary>Chance without a stream: every roll is a function of what it is about, so no roll depends on what was rolled before.</summary>
internal static class Dice
{
    public static ulong Hash(params ReadOnlySpan<long> parts)
    {
        var h = 0x9E3779B97F4A7C15UL;
        foreach (var p in parts)
        {
            h = unchecked((h ^ (ulong)p) * 0xBF58476D1CE4E5B9UL);
            h ^= h >> 29;
            h = unchecked(h * 0x94D049BB133111EBUL);
            h ^= h >> 32;
        }
        return h;
    }

    /// <summary>0 (included) to 1 (excluded).</summary>
    public static double Unit(params ReadOnlySpan<long> parts) => (Hash(parts) >> 11) * (1.0 / (1UL << 53));

    /// <summary>A flat point in the unit circle, evenly spread.</summary>
    public static Vec3 Disc(long a, long b, long c)
    {
        for (var i = 0; ; i++)
        {
            var p = new Vec3(Unit(a, b, c, i, 0) * 2 - 1, 0, Unit(a, b, c, i, 1) * 2 - 1);
            if (p.Length <= 1) return p;
        }
    }

    /// <summary>What a roll is about; part of every roll's key, so two different questions never share an answer.</summary>
    public enum About { Trait = 1, Carry, Home, Spot, Roam, Detour, Death, Wander, Birth }
}
