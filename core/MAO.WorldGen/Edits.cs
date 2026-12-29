using System.Collections.Immutable;

namespace MAO.WorldGen;

/// <summary>A cubic metre from (X, Y, Z) to (X+1, Y+1, Z+1). Its solidity is the sign of the density at its centre.</summary>
public readonly record struct Cell(int X, int Y, int Z);

/// <summary>
/// The changes made to a world: for each changed cell, whether it is now solid. The same meaning as the edits of the terrain
/// delta in core/MAO.Terrain ([x, y, z, solid] against a named baseline). Immutable, so a mesh job can keep the set it was
/// started with while the game digs on.
/// </summary>
public sealed class Edits
{
    private const int BlockBits = 4;
    public static readonly Edits None = new(ImmutableDictionary<Cell, ImmutableDictionary<Cell, bool>>.Empty);

    private readonly ImmutableDictionary<Cell, ImmutableDictionary<Cell, bool>> _blocks;
    private Edits(ImmutableDictionary<Cell, ImmutableDictionary<Cell, bool>> blocks) => _blocks = blocks;

    public IEnumerable<KeyValuePair<Cell, bool>> All => _blocks.Values.SelectMany(b => b);

    /// <summary>The set with one cell made solid or empty. A cell put back to its generated state is forgotten.</summary>
    public Edits With(World world, Cell cell, bool solid)
    {
        var key = Block(cell);
        var block = _blocks.GetValueOrDefault(key, ImmutableDictionary<Cell, bool>.Empty);
        block = solid == world.IsSolid(cell) ? block.Remove(cell) : block.SetItem(cell, solid);
        return new Edits(block.IsEmpty ? _blocks.Remove(key) : _blocks.SetItem(key, block));
    }

    public bool IsSolid(World world, Cell cell) =>
        _blocks.TryGetValue(Block(cell), out var block) && block.TryGetValue(cell, out var solid) ? solid : world.IsSolid(cell);

    /// <summary>
    /// The chunks of one level whose mesh a change of this cell can alter: normally one, more near a border. The mesher reads
    /// two samples past its border, and a change also softens the cells that touch it.
    /// </summary>
    public static IEnumerable<ChunkId> Touched(Cell cell, int level)
    {
        int step = 1 << level, size = ChunkId.Cells * step, reach = 2 * step + 1;
        int Chunk(int v) => (int)Math.Floor((double)v / size);
        for (var x = Chunk(cell.X - reach); x <= Chunk(cell.X + reach); x++)
            for (var y = Chunk(cell.Y - reach); y <= Chunk(cell.Y + reach); y++)
                for (var z = Chunk(cell.Z - reach); z <= Chunk(cell.Z + reach); z++)
                    yield return new ChunkId(x, y, z, level);
    }

    /// <summary>Changed cells inside a box, ends included.</summary>
    internal List<KeyValuePair<Cell, bool>> Within(Cell min, Cell max)
    {
        var found = new List<KeyValuePair<Cell, bool>>();
        Cell first = Block(min), last = Block(max);
        foreach (var (key, block) in _blocks)
            if (Inside(key, first, last))
                foreach (var edit in block)
                    if (Inside(edit.Key, min, max)) found.Add(edit);
        return found;
    }

    private static Cell Block(Cell c) => new(c.X >> BlockBits, c.Y >> BlockBits, c.Z >> BlockBits);

    private static bool Inside(Cell c, Cell min, Cell max) =>
        c.X >= min.X && c.Y >= min.Y && c.Z >= min.Z && c.X <= max.X && c.Y <= max.Y && c.Z <= max.Z;
}

public sealed partial class World
{
    /// <summary>Whether a cell is solid in the untouched world.</summary>
    public bool IsSolid(Cell cell) => Density(cell.X + 0.5, cell.Y + 0.5, cell.Z + 0.5) > 0;
}
