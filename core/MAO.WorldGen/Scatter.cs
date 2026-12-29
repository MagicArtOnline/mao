namespace MAO.WorldGen;

public enum ThingKind { Tree, Shrub, Rock }

/// <summary>
/// One scattered thing. X and Z are metres from the corner of its tile (so they stay exact far from the origin), Y is the world
/// height it stands at. Turn is 0..1 of a full circle; Size is a factor around 1.
/// </summary>
public readonly record struct Thing(ThingKind Kind, float X, float Y, float Z, double Turn, double Size, Region Region);

/// <summary>Lab names for the points worth walking to; the real list is a design question.</summary>
public enum LandmarkKind { OldStones, SmokeVent, WindGate, GlassSpire }

public readonly record struct Landmark(LandmarkKind Kind, double X, double Y, double Z);

public sealed partial class World
{
    /// <summary>No two landmarks are closer than this.</summary>
    public const double LandmarkSpacing = 260;

    private readonly ulong _things, _landmarks;

    /// <summary>No two things of one kind are closer than this.</summary>
    public static double Spacing(ThingKind kind) => kind switch { ThingKind.Tree => 4.2, ThingKind.Shrub => 2.6, _ => 3.4 };

    /// <summary>Metres along one side of a scatter tile: a stack of level 0 chunks.</summary>
    public const int ScatterTile = ChunkId.Cells;

    /// <summary>All things in one tile. Neighbouring tiles share none and miss none.</summary>
    public List<Thing> Scatter(int tileX, int tileZ)
    {
        double minX = (double)tileX * ScatterTile, minZ = (double)tileZ * ScatterTile;
        var things = new List<Thing>();
        foreach (var kind in Enum.GetValues<ThingKind>())
            foreach (var (x, z, h) in Spread(_things + (ulong)kind, Spacing(kind), minX, minZ, minX + ScatterTile, minZ + ScatterTile))
            {
                var column = ColumnAt(x, z);
                if (column.IsWet || column.Trail > 0) continue;
                var cover = CoverAt(column, Steepness(x, z), ClimateAt(column, x, z).Moisture, x, z);
                var chance = kind switch { ThingKind.Tree => cover.Trees, ThingKind.Shrub => cover.Shrubs, _ => cover.Rocks };
                if (Hash.Unit(h, 3) >= chance) continue;
                var y = Ground(column, x, z);
                if (y < column.Height - 1.5) continue; // the ground here is the floor of a hollow
                var size = Hash.Unit(h, 5);
                things.Add(new Thing(kind, (float)(x - minX), (float)y, (float)(z - minZ), Hash.Unit(h, 4), kind == ThingKind.Rock ? 0.5 + 1.8 * size * size * size : 0.7 + 0.6 * size, column.Regions.Strongest));
            }
        return things;
    }

    /// <summary>All landmarks in [minX, maxX) x [minZ, maxZ).</summary>
    public List<Landmark> Landmarks(double minX, double minZ, double maxX, double maxZ)
    {
        var marks = new List<Landmark>();
        foreach (var (x, z, _) in Spread(_landmarks, LandmarkSpacing, minX, minZ, maxX, maxZ))
        {
            if (Spec.Sites.Any(s => Noise.Length(x - s.X, z - s.Z) < s.Radius + s.Blend)) continue;
            var column = ColumnAt(x, z);
            if (column.IsWet || column.Trail > 0) continue;
            var kind = column.Regions.Strongest switch
            {
                Region.Swamp => LandmarkKind.SmokeVent,
                Region.Ridge => LandmarkKind.WindGate,
                Region.Glass => LandmarkKind.GlassSpire,
                _ => LandmarkKind.OldStones,
            };
            marks.Add(new Landmark(kind, x, Ground(column, x, z), z));
        }
        return marks;
    }

    /// <summary>
    /// Points with a guaranteed distance and no visible grid: each cell offers one point anywhere inside it, and a point stays
    /// only if no point within the spacing has a higher hash. Looks one cell around, so it is the same from any side.
    /// </summary>
    private static IEnumerable<(double X, double Z, uint Hash)> Spread(ulong seed, double spacing, double minX, double minZ, double maxX, double maxZ)
    {
        (double X, double Z, uint H) Offer(int i, int j)
        {
            var h = Hash.At(seed, i, j);
            return ((i + Hash.Unit(h, 1)) * spacing, (j + Hash.Unit(h, 2)) * spacing, h);
        }
        for (var i = (int)Math.Floor(minX / spacing); i * spacing < maxX; i++)
            for (var j = (int)Math.Floor(minZ / spacing); j * spacing < maxZ; j++)
            {
                var (x, z, h) = Offer(i, j);
                if (x < minX || x >= maxX || z < minZ || z >= maxZ) continue;
                var stays = true;
                for (var k = 0; k < 9 && stays; k++)
                {
                    if (k == 4) continue;
                    var (ox, oz, other) = Offer(i + k % 3 - 1, j + k / 3 - 1);
                    stays = other < h || Noise.Length(ox - x, oz - z) >= spacing;
                }
                if (stays) yield return (x, z, h);
            }
    }
}
