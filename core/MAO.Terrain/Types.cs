using System;

namespace MAO.Terrain
{
    /// <summary>Integer cell coordinate in site space. Ordering is (X, Y, Z), used for canonical export.</summary>
    public readonly struct Cell : IEquatable<Cell>, IComparable<Cell>
    {
        public int X { get; }
        public int Y { get; }
        public int Z { get; }
        public Cell(int x, int y, int z) { X = x; Y = y; Z = z; }
        public bool Equals(Cell o) => X == o.X && Y == o.Y && Z == o.Z;
        public override bool Equals(object? obj) => obj is Cell c && Equals(c);
        public override int GetHashCode() => unchecked((X * 73856093) ^ (Y * 19349663) ^ (Z * 83492791));
        public int CompareTo(Cell o)
        {
            var c = X.CompareTo(o.X);
            if (c != 0) return c;
            c = Y.CompareTo(o.Y);
            return c != 0 ? c : Z.CompareTo(o.Z);
        }
        public override string ToString() => $"({X},{Y},{Z})";
    }

    public readonly struct Vec3
    {
        public double X { get; }
        public double Y { get; }
        public double Z { get; }
        public Vec3(double x, double y, double z) { X = x; Y = y; Z = z; }
    }

    /// <summary>Result of a ray/segment query. Position is the entry point on the solid cell's surface.</summary>
    public readonly struct RayHit
    {
        public Vec3 Position { get; }
        public Cell Cell { get; }
        /// <summary>The empty cell the ray came from (where a placement would go).</summary>
        public Cell Previous { get; }
        public RayHit(Vec3 position, Cell cell, Cell previous) { Position = position; Cell = cell; Previous = previous; }
    }

    /// <summary>Implemented by an engine adapter (physics ray against the engine's collision) or by the built-in grid walker.</summary>
    public interface ITerrainRayProvider
    {
        /// <summary>
        /// Segment from..to; null when nothing solid is hit. A start point inside solid ground reports no hit from that solid (like a closed trimesh).
        /// A coordinate that is NaN, infinite or larger than 1e12 in magnitude is a miss (null), never an exception; a start far outside the site
        /// still finds the ground the segment reaches. Adapters implementing this port should answer the same way.
        /// </summary>
        RayHit? Raycast(Vec3 from, Vec3 to);
    }

    public enum EditStatus { Ok, NoChange, OutsideSite, FoundationLocked, InvalidVolume, VolumeTooLarge }

    public enum ImportStatus
    {
        Ok, Malformed, VersionMismatch, BaselineMismatch, TooManyEdits,
        OutOfBounds, FoundationLocked, RedundantEdit, DuplicateEdit
    }

    public sealed class EditResult
    {
        public EditStatus Status { get; }
        /// <summary>Cells whose solidity actually changed, ascending (X,Y,Z). Empty unless Status is Ok. Engine adapters apply exactly these.</summary>
        public System.Collections.Generic.IReadOnlyList<Cell> Changed { get; }
        public EditResult(EditStatus status, System.Collections.Generic.IReadOnlyList<Cell>? changed = null)
        {
            Status = status;
            Changed = changed ?? Array.Empty<Cell>();
        }
    }

    public sealed class ImportResult
    {
        public ImportStatus Status { get; }
        public string Detail { get; }
        public bool Accepted => Status == ImportStatus.Ok;
        /// <summary>
        /// Cells whose solidity differs between the state before the import and the state after it, ascending (X,Y,Z).
        /// Empty unless Status is Ok. An adapter that applies exactly these cells ends up with the imported state.
        /// </summary>
        public System.Collections.Generic.IReadOnlyList<Cell> Changed { get; }
        public ImportResult(ImportStatus status, string detail = "", System.Collections.Generic.IReadOnlyList<Cell>? changed = null)
        {
            Status = status; Detail = detail; Changed = changed ?? Array.Empty<Cell>();
        }
    }

    /// <summary>
    /// Which chunk of a regular grid a cell falls in: floor(coordinate / size) on every axis. A pure address, not a
    /// representation: the terrain stores no chunks, and a view may pick any size (or ignore the key).
    /// </summary>
    public readonly struct ChunkKey : IEquatable<ChunkKey>, IComparable<ChunkKey>
    {
        public long X { get; }
        public long Y { get; }
        public long Z { get; }
        public ChunkKey(long x, long y, long z) { X = x; Y = y; Z = z; }

        /// <summary>Floor division in 64-bit arithmetic, so a negative cell and any int size never overflow. size must be positive.</summary>
        public static ChunkKey Of(Cell cell, int size)
        {
            if (size <= 0) throw new ArgumentOutOfRangeException(nameof(size), "chunk size must be positive");
            return new ChunkKey(FloorDiv(cell.X, size), FloorDiv(cell.Y, size), FloorDiv(cell.Z, size));
        }

        private static long FloorDiv(long a, long b)
        {
            var q = a / b;
            return (a % b != 0 && (a < 0) != (b < 0)) ? q - 1 : q;
        }

        public bool Equals(ChunkKey o) => X == o.X && Y == o.Y && Z == o.Z;
        public override bool Equals(object? obj) => obj is ChunkKey k && Equals(k);
        public override int GetHashCode() => unchecked((int)(X * 73856093) ^ (int)(Y * 19349663) ^ (int)(Z * 83492791));
        public int CompareTo(ChunkKey o)
        {
            var c = X.CompareTo(o.X);
            if (c != 0) return c;
            c = Y.CompareTo(o.Y);
            return c != 0 ? c : Z.CompareTo(o.Z);
        }
        public override string ToString() => $"[{X},{Y},{Z}]";
    }

    /// <summary>One saved edit: the cell's solidity differs from the baseline.</summary>
    public readonly struct DeltaEdit
    {
        public Cell Cell { get; }
        public bool Solid { get; }
        public DeltaEdit(Cell cell, bool solid) { Cell = cell; Solid = solid; }
    }

    /// <summary>Our own versioned delta list against a named baseline. The single source of truth for saved terrain edits.</summary>
    public sealed class TerrainDelta
    {
        public const int CurrentVersion = 1;
        public long Version { get; }
        public string Baseline { get; }
        public System.Collections.Generic.IReadOnlyList<DeltaEdit> Edits { get; }
        public TerrainDelta(long version, string baseline, System.Collections.Generic.IReadOnlyList<DeltaEdit> edits)
        {
            Version = version; Baseline = baseline; Edits = edits;
        }
    }

    /// <summary>What the delta list is expressed against. Engine independent: no meshes, no chunks.</summary>
    public interface ITerrainBaseline
    {
        string Id { get; }
        int SizeX { get; }
        int SizeY { get; }
        int SizeZ { get; }
        /// <summary>Cells with Y below this are never editable (lab foundation policy).</summary>
        int LockedLayers { get; }
        bool IsSolid(Cell cell);
    }

    /// <summary>The Terrain port. Engine adapters (Voxel Tools, hand-made, heightmap+volumes) implement the same behaviour.</summary>
    public interface ITerrain : ITerrainRayProvider
    {
        bool IsSolid(Cell cell);
        /// <summary>What <see cref="Edit"/> would answer for this cell, without changing anything (lets a caller check a precondition of its own after the terrain rules and before it commits).</summary>
        EditStatus Validate(Cell cell, bool solid);
        EditResult Edit(Cell cell, bool solid);
        EditResult EditBox(Cell min, Cell maxInclusive, bool solid);
        TerrainDelta Export();
        string ExportJson();
        ImportResult ImportJson(string json);
        ImportResult Import(TerrainDelta delta);
        int EditCount { get; }
        /// <summary>The saved edits that fall in one chunk of the given size, in the canonical order and with the same version and baseline as <see cref="Export"/>.</summary>
        TerrainDelta ExportChunk(ChunkKey key, int chunkSize);
        /// <summary>Every chunk that holds at least one saved edit, ascending by key. Their edits together are exactly <see cref="Export"/>.</summary>
        System.Collections.Generic.IReadOnlyList<ChunkKey> EditedChunks(int chunkSize);
    }
}
