using MAO.Terrain;
using MAO.WorldGen;
using TerrainCell = MAO.Terrain.Cell;

/// <summary>A box of generated land seen through the existing terrain port, whose cells start at 0 on every axis.</summary>
internal sealed class WorldWindow(World world, int originX, int originY, int originZ) : ITerrainBaseline
{
    public string Id => FormattableString.Invariant($"{world.Spec.BaselineId}@{originX},{originY},{originZ}");
    public int SizeX => 32;
    public int SizeY => 32;
    public int SizeZ => 32;
    public int LockedLayers => 0;
    public bool IsSolid(TerrainCell cell) => world.IsSolid(InWorld(cell));
    public MAO.WorldGen.Cell InWorld(TerrainCell cell) => new(cell.X + originX, cell.Y + originY, cell.Z + originZ);
}
