namespace MAO.WorldGen;

/// <summary>
/// Integer hashing. Everything random in the world comes from here: a value depends only on (seed, coordinates), never on
/// call order, thread or platform.
/// </summary>
internal static class Hash
{
    /// <summary>The splitmix64 finaliser.</summary>
    public static ulong Mix(ulong h)
    {
        h = (h ^ (h >> 30)) * 0xBF58476D1CE4E5B9UL;
        h = (h ^ (h >> 27)) * 0x94D049BB133111EBUL;
        return h ^ (h >> 31);
    }

    /// <summary>An independent stream of the same world (one per use, so adding a use does not shift the others).</summary>
    public static ulong Channel(ulong seed, uint channel) => Mix(seed + (channel + 1UL) * 0x9E3779B97F4A7C15UL);

    public static uint At(ulong seed, int x, int z) =>
        (uint)(Mix(seed ^ ((uint)x * 0x9E3779B185EBCA87UL) ^ ((uint)z * 0xC2B2AE3D27D4EB4FUL)) >> 32);

    public static uint At(ulong seed, int x, int y, int z) =>
        (uint)(Mix(seed ^ ((uint)x * 0x9E3779B185EBCA87UL) ^ ((uint)y * 0x165667B19E3779F9UL) ^ ((uint)z * 0xC2B2AE3D27D4EB4FUL)) >> 32);

    /// <summary>[0, 1).</summary>
    public static double Unit(uint h) => h * (1.0 / 4294967296.0);

    /// <summary>The i-th independent number in [0, 1) derived from one hash.</summary>
    public static double Unit(uint h, uint i) => Unit((uint)(Mix(h + ((ulong)i << 32)) >> 32));
}

/// <summary>A noise value with its slope along x and z.</summary>
internal readonly record struct Slope(double V, double Dx, double Dz);

/// <summary>
/// Gradient noise, roughly -1..1. Uses only + - * / floor and sqrt on doubles. IEEE 754 fixes those results exactly, so they
/// are equal on every platform; sin, exp and pow are not fixed and are used nowhere in this library.
/// </summary>
internal static class Noise
{
    private const int Directions = 64;
    private static readonly double[] DirX = new double[Directions], DirZ = new double[Directions];

    static Noise()
    {
        // Unit vectors from the rational circle ((1-t²)/(1+t²), 2t/(1+t²)), one quarter at a time.
        for (var i = 0; i < Directions; i++)
        {
            var t = (i % 16 + 0.5) / 16;
            var c = (1 - t * t) / (1 + t * t);
            var s = 2 * t / (1 + t * t);
            (DirX[i], DirZ[i]) = (i / 16) switch { 0 => (c, s), 1 => (-s, c), 2 => (-c, -s), _ => (s, -c) };
        }
    }

    /// <summary>A direction chosen by a hash, as a unit vector.</summary>
    public static (double X, double Z) Direction(uint h) => (DirX[h % Directions], DirZ[h % Directions]);

    public static Slope At(ulong seed, double x, double z)
    {
        double fx = Math.Floor(x), fz = Math.Floor(z);
        int ix = (int)fx, iz = (int)fz;
        x -= fx;
        z -= fz;
        uint ha = Hash.At(seed, ix, iz) % Directions, hb = Hash.At(seed, ix + 1, iz) % Directions;
        uint hc = Hash.At(seed, ix, iz + 1) % Directions, hd = Hash.At(seed, ix + 1, iz + 1) % Directions;
        double ax = DirX[ha], az = DirZ[ha], bx = DirX[hb], bz = DirZ[hb], cx = DirX[hc], cz = DirZ[hc], dx = DirX[hd], dz = DirZ[hd];
        var a = ax * x + az * z;
        var b = bx * (x - 1) + bz * z;
        var c = cx * x + cz * (z - 1);
        var d = dx * (x - 1) + dz * (z - 1);
        double u = Fade(x), v = Fade(z), du = FadeSlope(x), dv = FadeSlope(z);
        var k = a - b - c + d;
        const double scale = 1.5;
        return new Slope(
            scale * (a + u * (b - a) + v * (c - a) + u * v * k),
            scale * (ax + u * (bx - ax) + v * (cx - ax) + u * v * (ax - bx - cx + dx) + du * (b - a + v * k)),
            scale * (az + u * (bz - az) + v * (cz - az) + u * v * (az - bz - cz + dz) + dv * (c - a + u * k)));
    }

    /// <summary>Plain sum of octaves, each turned so the lattice never shows.</summary>
    public static double Sum(ulong seed, double x, double z, int octaves)
    {
        double sum = 0, amplitude = 1, total = 0;
        for (var i = 0; i < octaves; i++)
        {
            sum += amplitude * At(seed + (ulong)i, x, z).V;
            total += amplitude;
            amplitude *= 0.5;
            (x, z) = Turn(x, z);
        }
        return sum / total;
    }

    /// <summary>Octaves that fade where the ground is already steep: smooth valleys, worn slopes and detailed crests.</summary>
    public static double Eroded(ulong seed, double x, double z, int octaves)
    {
        double sum = 0, amplitude = 0.5, dx = 0, dz = 0;
        for (var i = 0; i < octaves; i++)
        {
            var n = At(seed + (ulong)i, x, z);
            dx += n.Dx * 0.6;
            dz += n.Dz * 0.6;
            sum += amplitude * n.V / (1 + dx * dx + dz * dz);
            amplitude *= 0.5;
            (x, z) = Turn(x, z);
        }
        return sum;
    }

    /// <summary>0..1 with sharp crests; each octave is strongest on the crests of the one before.</summary>
    public static double Ridged(ulong seed, double x, double z, int octaves)
    {
        double sum = 0, amplitude = 0.55, weight = 1;
        for (var i = 0; i < octaves; i++)
        {
            var crest = Math.Max(0, 1 - Math.Abs(At(seed + (ulong)i, x, z).V) * 1.3);
            crest *= crest * weight;
            sum += amplitude * crest;
            weight = Math.Min(1, crest * 1.8);
            amplitude *= 0.5;
            (x, z) = Turn(x, z);
        }
        return sum;
    }

    public static double At(ulong seed, double x, double y, double z)
    {
        double fx = Math.Floor(x), fy = Math.Floor(y), fz = Math.Floor(z);
        int ix = (int)fx, iy = (int)fy, iz = (int)fz;
        x -= fx;
        y -= fy;
        z -= fz;
        double u = Fade(x), v = Fade(y), w = Fade(z);
        double Row(int j, int k) => Lerp(
            Corner(Hash.At(seed, ix, iy + j, iz + k), x, y - j, z - k),
            Corner(Hash.At(seed, ix + 1, iy + j, iz + k), x - 1, y - j, z - k), u);
        return Lerp(Lerp(Row(0, 0), Row(1, 0), v), Lerp(Row(0, 1), Row(1, 1), v), w);
    }

    /// <summary>Dot product with one of the twelve cube-edge directions (four of them twice).</summary>
    private static double Corner(uint h, double x, double y, double z)
    {
        h &= 15;
        var a = h < 8 ? x : y;
        var b = h < 4 ? y : h is 12 or 14 ? x : z;
        return ((h & 1) == 0 ? a : -a) + ((h & 2) == 0 ? b : -b);
    }

    private static (double, double) Turn(double x, double z) => (1.62 * x - 1.21 * z + 17.3, 1.21 * x + 1.62 * z - 9.1);

    private static double Fade(double t) => t * t * t * (t * (t * 6 - 15) + 10);
    private static double FadeSlope(double t) => 30 * t * t * (t * (t - 2) + 1);

    public static double Lerp(double a, double b, double t) => a + (b - a) * t;

    /// <summary>0 at or below from, 1 at or above to, smooth between.</summary>
    public static double Step(double from, double to, double x)
    {
        var t = Math.Clamp((x - from) / (to - from), 0, 1);
        return t * t * (3 - 2 * t);
    }

    /// <summary>1 at the centre, 0 at the radius and beyond, smooth.</summary>
    public static double Bump(double distance, double radius)
    {
        var t = Math.Max(0, 1 - distance * distance / (radius * radius));
        return t * t;
    }

    public static double Length(double x, double z) => Math.Sqrt(x * x + z * z);
}
