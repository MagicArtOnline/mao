using System.Numerics;
using MAO.WorldGen;

/// <summary>
/// Compares seeds, to help a person choose one. The scores only sort the sheet: they measure what can be counted in the 4 km
/// around the start and say nothing about beauty.
/// </summary>
internal static class Candidates
{
    private const double Side = 4096;
    private const int Pixels = 256, Columns = 6, Gap = 8, Label = 26;

    /// <param name="Variety">How evenly the four regions share the land.</param>
    /// <param name="Walk">Share of the land within 1 km of the start that is dry and not steep.</param>
    /// <param name="Rivers">Water cover, best between 4 and 12 percent.</param>
    /// <param name="Views">How far one sees from the trail stops, and how high the skyline stands.</param>
    private readonly record struct Score(double Variety, double Walk, double Rivers, double Views)
    {
        public double Total => (Variety + Walk + Rivers + Views) / 4;
    }

    public static Picture Sheet(ulong first, ulong last, Func<ulong, World> make)
    {
        var all = new List<(ulong Seed, Score Score, Picture Map)>();
        for (var seed = first; seed <= last; seed++)
        {
            var world = make(seed);
            var places = Maps.Survey(world, Side, Pixels);
            all.Add((seed, Rate(world, places), Maps.Draw(world, places, Side).Relief));
        }
        var ranked = all.OrderByDescending(c => c.Score.Total).ThenBy(c => c.Seed).ToList();

        var rows = (ranked.Count + Columns - 1) / Columns;
        var sheet = new Picture(Columns * (Pixels + Gap) + Gap, rows * (Pixels + Label + Gap) + Gap);
        Console.WriteLine("rank  seed  total  variety  walk  rivers  views");
        for (var n = 0; n < ranked.Count; n++)
        {
            var (seed, s, map) = ranked[n];
            Console.WriteLine($"{n + 1,4}  {seed,4}  {s.Total,5:0.00}  {s.Variety,7:0.00}  {s.Walk,4:0.00}  {s.Rivers,6:0.00}  {s.Views,5:0.00}");
            int left = Gap + n % Columns * (Pixels + Gap), top = Gap + n / Columns * (Pixels + Label + Gap);
            Write(sheet, left, top + 3, seed);
            for (var y = 0; y < Pixels; y++)
                for (var x = 0; x < Pixels; x++) sheet[left + x, top + Label + y] = map[x, y];
        }
        return sheet;
    }

    private static Score Rate(World world, Place[,] places)
    {
        double wet = 0, near = 0, walkable = 0;
        var shares = new double[4];
        for (var i = 0; i < Pixels; i++)
            for (var j = 0; j < Pixels; j++)
            {
                var p = places[i, j];
                if (p.Water is not null) wet++;
                shares[0] += p.Regions.Hills;
                shares[1] += p.Regions.Swamp;
                shares[2] += p.Regions.Ridge;
                shares[3] += p.Regions.Glass;
                double x = (i + 0.5) * Side / Pixels - Side / 2, z = (j + 0.5) * Side / Pixels - Side / 2;
                if (x * x + z * z > 1e6) continue;
                near++;
                if (p.Water is null && p.Slope < 0.6) walkable++;
            }
        const double count = Pixels * Pixels;
        var variety = -shares.Sum(s => s > 0 ? s / count * Math.Log(s / count) : 0) / Math.Log(4);
        var rivers = Math.Clamp(wet / count / 0.04, 0, 1) * Math.Clamp(1 - (wet / count - 0.12) / 0.2, 0, 1);
        return new Score(variety, walkable / near, rivers, Views(world, places));
    }

    /// <summary>Sight lines over the surveyed heights: 24 directions from each of 13 trail stops.</summary>
    private static double Views(World world, Place[,] places)
    {
        double Height(double x, double z) => places[Pixel(x), Pixel(z)].Height;
        double total = 0;
        var lines = 0;
        for (var n = 0; n < 13; n++)
        {
            var turn = n * Math.Tau / 12;
            var (x, z) = n == 12 ? (0, 0) : world.TrailStopNear(900 * Math.Cos(turn), 900 * Math.Sin(turn));
            var eye = Height(x, z) + 2;
            for (var d = 0; d < 24; d++, lines++)
            {
                double dx = Math.Cos(d * Math.Tau / 24), dz = Math.Sin(d * Math.Tau / 24), skyline = -1, farthest = 0;
                for (var way = 32.0; way < 2000 && Inside(x + dx * way) && Inside(z + dz * way); way += 16)
                {
                    var rise = (Height(x + dx * way, z + dz * way) - eye) / way;
                    if (rise <= skyline) continue;
                    (skyline, farthest) = (rise, way);
                }
                total += 0.6 * Math.Min(1, farthest / 1000) + 0.4 * Math.Clamp(skyline / 0.2, 0, 1);
            }
        }
        return total / lines;
    }

    private static bool Inside(double v) => Math.Abs(v) < Side / 2 - 16;
    private static int Pixel(double v) => Math.Clamp((int)((v + Side / 2) / Side * Pixels), 0, Pixels - 1);

    // Digits as 3 x 5 dots, five rows of three bits each.
    private static readonly int[] Digits =
    [
        0b111_101_101_101_111, 0b010_110_010_010_111, 0b111_001_111_100_111, 0b111_001_111_001_111, 0b101_101_111_001_001,
        0b111_100_111_001_111, 0b111_100_111_101_111, 0b111_001_010_010_010, 0b111_101_111_101_111, 0b111_101_111_001_111,
    ];

    private static void Write(Picture picture, int left, int top, ulong number)
    {
        foreach (var digit in number.ToString())
        {
            for (var n = 0; n < 15 * 16; n++)
                if ((Digits[digit - '0'] >> (14 - n / 16) & 1) != 0)
                    picture[left + n / 16 % 3 * 4 + n % 4, top + n / 48 * 4 + n % 16 / 4] = new Vector3(0.95f);
            left += 16;
        }
    }
}
