namespace MAO.WorldGen;

/// <summary>
/// A finished chunk as plain arrays. Positions are metres from the chunk's own corner (three floats per vertex), so they are
/// as exact far from the origin as near it. The corner lies at chunk index * chunk size + 0.5 m on each axis, for every level.
/// Materials holds eight bytes per vertex in the order of <see cref="Material"/>, adding up to about 255. Triangles are
/// clockwise seen from the open side. The water surface is a separate sheet, meant for its own see-through material.
/// </summary>
public sealed record ChunkMesh(
    ChunkId Id, float[] Positions, float[] Normals, byte[] Materials, int[] Indices, float[] WaterPositions, int[] WaterIndices)
{
    public bool IsEmpty => Indices.Length == 0 && WaterIndices.Length == 0;
}

/// <summary>The columns under one stack of chunks, two samples wider than the chunk on every side.</summary>
internal sealed class ColumnGrid
{
    public const int Side = ChunkId.Cells + 5;

    private readonly Column[] _columns = new Column[Side * Side];
    public double Lowest { get; } = double.MaxValue;
    public double Highest { get; } = double.MinValue;

    public ColumnGrid(World world, int chunkX, int chunkZ, int level)
    {
        for (var k = 0; k < Side; k++)
            for (var i = 0; i < Side; i++)
            {
                var column = world.ColumnAt(Mesher.At(chunkX, i, level), Mesher.At(chunkZ, k, level));
                _columns[k * Side + i] = column;
                Lowest = Math.Min(Lowest, column.Height);
                Highest = Math.Max(Highest, column.Height);
            }
    }

    public ref readonly Column this[int i, int k] => ref _columns[k * Side + i];
}

/// <summary>
/// Turns density into a smooth surface by marching tetrahedra: every cube of eight samples is cut into six tetrahedra along
/// the same diagonal, and the surface is flat inside each.
///
/// Why there are no cracks. Two chunks of one level read the same samples on their shared border and so make the same
/// vertices. Towards a coarser neighbour, the samples the neighbour lacks are replaced by the average of the two it has. The
/// cut into tetrahedra looks the same at every scale, so that average is exactly the neighbour's own surface, and the finer
/// border line lies on the coarser one. The extra vertices along it are then moved to the coarser line's ends, and the
/// triangles that lose their area are dropped: both sides share the same vertices and the same edges.
/// </summary>
internal sealed class Mesher
{
    private const int Cells = ChunkId.Cells;
    private const int Side = ColumnGrid.Side;
    private const int Margin = 2;

    // The six walks from corner 0 to corner 7 of a cube, one axis at a time (bits: 1 = x, 2 = y, 4 = z).
    private static readonly (int First, int Second, bool Mirrored)[] Tetrahedra =
        [(1, 3, false), (2, 6, false), (4, 5, false), (2, 3, true), (1, 5, true), (4, 6, true)];

    // The other three corners of a tetrahedron, in the order that turns the same way for every first corner.
    private static readonly (int A, int B, int C)[] Others = [(1, 2, 3), (0, 3, 2), (0, 1, 3), (0, 2, 1)];

    private readonly ChunkId _id;
    private readonly uint _coarser;
    private readonly ColumnGrid _columns;
    private readonly float[] _raw;
    private float[] _density; // raw, except where a border has to match a coarser neighbour

    private readonly Dictionary<int, int> _vertices;
    private readonly List<float> _positions, _normals;
    private readonly List<byte> _materials;
    private readonly List<int> _indices;

    /// <summary>
    /// Working memory that each thread uses again for every chunk. Chunks are made by the thousand while someone travels, and memory
    /// thrown away on the worker threads stops the whole program, the picture included, when it is collected.
    /// </summary>
    private sealed class Scratch
    {
        public readonly float[] Raw = new float[Side * Side * Side], Density = new float[Side * Side * Side];
        public readonly Dictionary<int, int> Vertices = [];
        public readonly List<float> Positions = [], Normals = [];
        public readonly List<byte> Materials = [];
        public readonly List<int> Indices = [];
    }

    [ThreadStatic] private static Scratch? _scratch;

    /// <summary>World coordinate of sample i (counted with the margin). Samples are cell centres; level L uses every 2^L-th of level 0.</summary>
    public static double At(int chunk, int i, int level) => (((long)chunk * Cells + i - Margin) << level) + 0.5;

    private static int Index(int i, int j, int k) => (k * Side + j) * Side + i;
    private static (int I, int J, int K) Place(int sample) => (sample % Side, sample / Side % Side, sample / (Side * Side));

    private Mesher(ChunkId id, uint coarser, ColumnGrid columns)
    {
        _id = id;
        _coarser = coarser;
        _columns = columns;
        var own = _scratch ??= new Scratch();
        (_raw, _vertices, _positions, _normals, _materials, _indices) = (own.Raw, own.Vertices, own.Positions, own.Normals, own.Materials, own.Indices);
        _vertices.Clear();
        _positions.Clear();
        _normals.Clear();
        _materials.Clear();
        _indices.Clear();
        _density = _raw;
    }

    public static ChunkMesh Build(World world, ChunkRequest request, Edits edits, CancellationToken cancel)
    {
        var id = request.Id;
        cancel.ThrowIfCancellationRequested();
        var columns = world.Grid(id.X, id.Z, id.Level);
        cancel.ThrowIfCancellationRequested();

        int First(int chunk) => (chunk * Cells - Margin) * id.Step;
        const int last = Side - 1;
        var min = new Cell(First(id.X), First(id.Y), First(id.Z));
        var max = new Cell(min.X + last * id.Step, min.Y + last * id.Step, min.Z + last * id.Step);
        var changes = edits.Within(new Cell(min.X - 1, min.Y - 1, min.Z - 1), new Cell(max.X + 1, max.Y + 1, max.Z + 1));

        var mesher = new Mesher(id, request.CoarserNeighbours, columns);
        var hasSurface = min.Y <= columns.Highest && max.Y + 1 >= columns.Lowest - World.DeepestCave;
        if (hasSurface || changes.Count > 0)
        {
            mesher.Sample(world, cancel);
            mesher.Apply(changes, min);
            mesher.MatchCoarserNeighbours();
            for (var k = 0; k < Cells; k++)
            {
                cancel.ThrowIfCancellationRequested();
                for (var j = 0; j < Cells; j++)
                    for (var i = 0; i < Cells; i++)
                        mesher.Cube(i + Margin, j + Margin, k + Margin);
            }
        }
        var (water, waterIndices) = mesher.Water();
        cancel.ThrowIfCancellationRequested();
        if (mesher._indices.Count == 0) return new ChunkMesh(id, [], [], [], [], water, waterIndices);
        return Simplifier.Run(id, mesher._positions, mesher._normals, mesher._materials, mesher._indices, water, waterIndices);
    }

    private void Sample(World world, CancellationToken cancel)
    {
        for (var k = 0; k < Side; k++)
        {
            cancel.ThrowIfCancellationRequested();
            var z = At(_id.Z, k, _id.Level);
            for (var i = 0; i < Side; i++)
            {
                var x = At(_id.X, i, _id.Level);
                ref readonly var column = ref _columns[i, k];
                for (var j = 0; j < Side; j++)
                    _raw[Index(i, j, k)] = (float)world.Density(column, x, At(_id.Y, j, _id.Level), z);
            }
        }
    }

    /// <summary>
    /// A changed cell counts as one metre inside or outside. Cells touching it are limited to one metre too, so the new surface
    /// runs about halfway between a dug cell and its solid neighbour however deep it lies.
    /// </summary>
    private void Apply(List<KeyValuePair<Cell, bool>> changes, Cell min)
    {
        foreach (var (cell, _) in changes)
            for (var n = 0; n < 27; n++)
                if (Sampled(new Cell(cell.X + n % 3 - 1, cell.Y + n / 3 % 3 - 1, cell.Z + n / 9 - 1), min) is int near)
                    _raw[near] = Math.Clamp(_raw[near], -1, 1);
        foreach (var (cell, solid) in changes)
            if (Sampled(cell, min) is int here) _raw[here] = solid ? 1 : -1;
    }

    /// <summary>The sample at a cell's centre, or null when this level has none there.</summary>
    private int? Sampled(Cell cell, Cell min)
    {
        int x = cell.X - min.X, y = cell.Y - min.Y, z = cell.Z - min.Z;
        if (((x | y | z) & (_id.Step - 1)) != 0 || (x | y | z) < 0) return null;
        (x, y, z) = (x >> _id.Level, y >> _id.Level, z >> _id.Level);
        return x < Side && y < Side && z < Side ? Index(x, y, z) : null;
    }

    private void MatchCoarserNeighbours()
    {
        if (_coarser == 0) return;
        _density = _scratch!.Density;
        _raw.CopyTo(_density, 0);
        for (var k = Margin; k <= Cells + Margin; k++)
            for (var j = Margin; j <= Cells + Margin; j++)
                for (var i = Margin; i <= Cells + Margin; i++)
                {
                    var sample = Index(i, j, k);
                    if (((i | j | k) & 1) == 0 || (Touching(sample) & _coarser) == 0) continue;
                    var (a, b) = Between(sample);
                    _density[sample] = 0.5f * (_raw[a] + _raw[b]);
                }
    }

    /// <summary>The neighbours (as mask bits) whose closed box contains a sample.</summary>
    private static uint Touching(int sample)
    {
        var (i, j, k) = Place(sample);
        static int Low(int v) => v == Margin ? -1 : 0;
        static int High(int v) => v == Margin + Cells ? 1 : 0;
        uint mask = 0;
        for (var z = Low(k); z <= High(k); z++)
            for (var y = Low(j); y <= High(j); y++)
                for (var x = Low(i); x <= High(i); x++)
                    mask |= ChunkLayout.Bit(x, y, z);
        return mask;
    }

    /// <summary>The two coarser samples a sample lies halfway between (itself twice when the coarser level has it).</summary>
    private static (int A, int B) Between(int sample)
    {
        var (i, j, k) = Place(sample);
        var half = Index(i & 1, j & 1, k & 1);
        return (sample - half, sample + half);
    }

    private void Cube(int i, int j, int k)
    {
        var origin = Index(i, j, k);
        Span<int> corners = stackalloc int[8];
        var solid = 0;
        for (var c = 0; c < 8; c++)
        {
            corners[c] = origin + Index(c & 1, c >> 1 & 1, c >> 2);
            if (_density[corners[c]] > 0) solid++;
        }
        if (solid is 0 or 8) return;
        foreach (var (first, second, mirrored) in Tetrahedra)
            Cut([corners[0], corners[first], corners[second], corners[7]], mirrored);
    }

    private void Cut(ReadOnlySpan<int> t, bool mirrored)
    {
        int solid = 0, count = 0;
        for (var c = 0; c < 4; c++)
            if (_density[t[c]] > 0)
            {
                solid |= 1 << c;
                count++;
            }
        if (count is 0 or 4) return;
        if (count == 2)
        {
            // The solid pair p, q and the open pair r, s, ordered to turn the same way in every case.
            var (p, q, r, s) = solid switch
            {
                0b0011 => (0, 1, 2, 3), 0b0101 => (0, 2, 3, 1), 0b1001 => (0, 3, 1, 2),
                0b0110 => (1, 2, 0, 3), 0b1010 => (1, 3, 2, 0), _ => (2, 3, 0, 1),
            };
            int pr = Vertex(t[p], t[r]), ps = Vertex(t[p], t[s]), qs = Vertex(t[q], t[s]), qr = Vertex(t[q], t[r]);
            Triangle(pr, ps, qs, mirrored);
            Triangle(pr, qs, qr, mirrored);
            return;
        }
        // One corner differs from the other three.
        var alone = System.Numerics.BitOperations.TrailingZeroCount(count == 1 ? solid : ~solid & 15);
        var (a, b, d) = Others[alone];
        Triangle(Vertex(t[alone], t[a]), Vertex(t[alone], t[b]), Vertex(t[alone], t[d]), mirrored ^ (count == 3));
    }

    /// <summary>Adds a triangle given counter-clockwise from the open side (clockwise when flipped); stored clockwise.</summary>
    private void Triangle(int a, int b, int c, bool flip)
    {
        if (a == b || b == c || a == c) return;
        _indices.Add(a);
        _indices.Add(flip ? b : c);
        _indices.Add(flip ? c : b);
    }

    /// <summary>The vertex on the line between two samples, one of them solid; shared by every triangle that needs it.</summary>
    private int Vertex(int a, int b)
    {
        if (a > b) (a, b) = (b, a);
        var onCoarserBorder = _coarser != 0 && (Touching(a) & Touching(b) & _coarser) != 0;
        if (onCoarserBorder) (a, b) = CoarserEdge(a, b);
        var stride = onCoarserBorder ? 2 : 1;
        var (i, j, k) = Place((b - a) / stride); // each 0 or 1
        var key = (a * 8 + k * 4 + j * 2 + i) * 2 + stride - 1;
        if (_vertices.TryGetValue(key, out var index)) return index;
        index = _positions.Count / 3;
        _vertices.Add(key, index);
        Emit(a, b, stride);
        return index;
    }

    /// <summary>
    /// The edge of the coarser neighbour's surface that a border vertex moves to. The samples around the finer edge span one
    /// line or one triangle of the coarser grid; a triangle has two crossed edges, and the nearer crossing is taken.
    /// </summary>
    private (int, int) CoarserEdge(int a, int b)
    {
        var (a0, a1) = Between(a);
        var (b0, b1) = Between(b);
        Span<int> corners = [a0, a1, b0, b1];
        corners.Sort(); // index order is the order along the diagonal walk
        var count = 1;
        for (var i = 1; i < 4; i++)
            if (corners[i] != corners[count - 1]) corners[count++] = corners[i];
        if (count == 2) return (corners[0], corners[1]);

        var here = Point(a, b, Crossing(_density[a], _density[b]));
        (int, int) best = default;
        var least = double.MaxValue;
        for (var i = 0; i < 2; i++)
            for (var j = i + 1; j < 3; j++)
            {
                float di = _raw[corners[i]], dj = _raw[corners[j]];
                if (di > 0 == dj > 0) continue;
                var there = Point(corners[i], corners[j], Crossing(di, dj));
                double x = there.X - here.X, y = there.Y - here.Y, z = there.Z - here.Z;
                var distance = x * x + y * y + z * z;
                if (distance < least) (best, least) = ((corners[i], corners[j]), distance);
            }
        return best;
    }

    /// <summary>
    /// Where the density crosses zero, in 1/1024 steps. With so few bits every position is exact in a float, so two chunks
    /// that share a vertex agree on it to the last bit although each counts from its own corner.
    /// </summary>
    private static double Crossing(float da, float db) => Math.Round(1024.0 * da / ((double)da - db)) / 1024;

    /// <summary>A point between two samples, counted in samples from the chunk's corner.</summary>
    private static (double X, double Y, double Z) Point(int a, int b, double t)
    {
        var (ai, aj, ak) = Place(a);
        var (bi, bj, bk) = Place(b);
        return (ai - Margin + (bi - ai) * t, aj - Margin + (bj - aj) * t, ak - Margin + (bk - ak) * t);
    }

    // AddRange with a list in brackets would make an array each time.
    private static void Add(List<float> to, float x, float y, float z)
    {
        to.Add(x);
        to.Add(y);
        to.Add(z);
    }

    private void Emit(int a, int b, int stride)
    {
        var values = stride == 2 ? _raw : _density;
        var t = Crossing(values[a], values[b]);
        var (x, y, z) = Point(a, b, t);
        Add(_positions, (float)(x * _id.Step), (float)(y * _id.Step), (float)(z * _id.Step));

        // The normal points down the density. It is measured at the scale of the edge, so both sides of a border agree on it.
        double Fall(int axis)
        {
            var step = axis * stride;
            return Noise.Lerp(_raw[a - step] - _raw[a + step], _raw[b - step] - _raw[b + step], t);
        }
        double nx = Fall(1), ny = Fall(Side), nz = Fall(Side * Side);
        var length = Math.Sqrt(nx * nx + ny * ny + nz * nz);
        if (length == 0) (ny, length) = (1, 1);
        Add(_normals, (float)(nx / length), (float)(ny / length), (float)(nz / length));

        Span<double> weights = stackalloc double[Materials.Count];
        weights.Clear();
        var height = _id.Y * (double)_id.Size + y * _id.Step + 0.5;
        ref readonly var from = ref _columns[Place(a).I, Place(a).K];
        ref readonly var to = ref _columns[Place(b).I, Place(b).K];
        Materials.Add(weights, from, from.Height - height, ny / length, 1 - t);
        Materials.Add(weights, to, to.Height - height, ny / length, t);
        foreach (var weight in weights) _materials.Add((byte)(weight * 255 + 0.5));
    }

    /// <summary>The water sheet of this chunk: one quad per cell that is wet at a corner and has a level at all four.</summary>
    private (float[], int[]) Water()
    {
        var positions = new List<float>();
        var indices = new List<int>();
        var vertices = new Dictionary<int, int>();
        var bottom = _id.Y * (double)_id.Size + 0.5;
        for (var k = Margin; k < Cells + Margin; k++)
            for (var i = Margin; i < Cells + Margin; i++)
            {
                ref readonly var a = ref _columns[i, k];
                ref readonly var b = ref _columns[i + 1, k];
                ref readonly var c = ref _columns[i, k + 1];
                ref readonly var d = ref _columns[i + 1, k + 1];
                if (!(a.IsWet || b.IsWet || c.IsWet || d.IsWet) || double.IsNaN(a.Water + b.Water + c.Water + d.Water)) continue;
                // The chunk that holds the first corner's level owns the quad.
                if (a.Water < bottom || a.Water >= bottom + _id.Size) continue;
                int va = Corner(i, k, a.Water), vb = Corner(i + 1, k, b.Water), vc = Corner(i, k + 1, c.Water), vd = Corner(i + 1, k + 1, d.Water);
                indices.AddRange([va, vb, vc, vb, vd, vc]);
            }
        return ([.. positions], [.. indices]);

        int Corner(int i, int k, double level)
        {
            if (vertices.TryGetValue(k * Side + i, out var index)) return index;
            index = positions.Count / 3;
            vertices.Add(k * Side + i, index);
            positions.AddRange([(i - Margin) * _id.Step, (float)(level - bottom), (k - Margin) * _id.Step]);
            return index;
        }
    }
}

public sealed partial class World
{
    /// <summary>
    /// Builds one chunk. Pure and thread-safe: call it from any worker thread, in any order. Throws
    /// <see cref="OperationCanceledException"/> soon after the token is cancelled.
    /// </summary>
    public ChunkMesh Mesh(ChunkRequest request, Edits edits, CancellationToken cancel) => Mesher.Build(this, request, edits, cancel);
}
