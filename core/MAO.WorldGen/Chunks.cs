namespace MAO.WorldGen;

/// <summary>
/// One cube of the world at one detail level. A chunk always has <see cref="Cells"/> cells along each side; at level L a cell
/// is 2^L metres, so the chunk covers Cells * 2^L metres. X, Y, Z count chunks of that size from the origin.
/// </summary>
public readonly record struct ChunkId(int X, int Y, int Z, int Level)
{
    public const int Cells = 32;
    /// <summary>The coarsest level: one chunk covers 1024 m.</summary>
    public const int MaxLevel = 5;

    /// <summary>Metres between two sample points.</summary>
    public int Step => 1 << Level;
    /// <summary>Metres along one side.</summary>
    public int Size => Cells << Level;

    internal ChunkId Parent => new(X >> 1, Y >> 1, Z >> 1, Level + 1);
}

/// <summary>A chunk to show, and which of its 26 neighbours are shown one level coarser (see <see cref="ChunkLayout.Bit"/>).</summary>
public readonly record struct ChunkRequest(ChunkId Id, uint CoarserNeighbours);

/// <summary>
/// Which chunks to show around a viewer. A chunk is split into eight finer ones when the viewer is closer to it than 1.5 times
/// its size. Because that distance doubles with the size, touching chunks (corners included) never differ by more than one level.
/// </summary>
public static class ChunkLayout
{
    /// <summary>The bit for the neighbour at offset (dx, dy, dz), each -1, 0 or 1.</summary>
    public static uint Bit(int dx, int dy, int dz) => 1u << ((dz + 1) * 9 + (dy + 1) * 3 + dx + 1);

    /// <param name="finest">No chunk is split below this level: a coarse first picture is ready much sooner.</param>
    public static List<ChunkRequest> Around(double x, double y, double z, double viewDistance, int finest = 0)
    {
        var requests = new List<ChunkRequest>();
        double size = ChunkId.Cells << ChunkId.MaxLevel;
        for (var cx = (int)Math.Floor((x - viewDistance) / size); cx * size < x + viewDistance; cx++)
            for (var cz = (int)Math.Floor((z - viewDistance) / size); cz * size < z + viewDistance; cz++)
                for (var cy = -1; cy <= 0; cy++) // -1024..1024 m holds all generated ground
                    Add(new ChunkId(cx, cy, cz, ChunkId.MaxLevel));
        return requests;

        void Add(ChunkId id)
        {
            if (!IsSplit(id))
            {
                requests.Add(new ChunkRequest(id, Coarser(id)));
                return;
            }
            for (var i = 0; i < 8; i++)
                Add(new ChunkId(id.X * 2 + (i & 1), id.Y * 2 + (i >> 1 & 1), id.Z * 2 + (i >> 2), id.Level - 1));
        }

        uint Coarser(ChunkId id)
        {
            uint mask = 0;
            if (id.Level == ChunkId.MaxLevel) return mask;
            for (var dz = -1; dz <= 1; dz++)
                for (var dy = -1; dy <= 1; dy++)
                    for (var dx = -1; dx <= 1; dx++)
                        if (!IsSplit(new ChunkId(id.X + dx, id.Y + dy, id.Z + dz, id.Level).Parent)) mask |= Bit(dx, dy, dz);
            return mask;
        }

        bool IsSplit(ChunkId id)
        {
            double Gap(int index, double viewer) => Math.Max(Math.Max(index * (double)id.Size - viewer, viewer - (index + 1.0) * id.Size), 0);
            return id.Level > finest && Math.Max(Gap(id.X, x), Math.Max(Gap(id.Y, y), Gap(id.Z, z))) < 1.5 * id.Size;
        }
    }
}
