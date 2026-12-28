using MAO.WorldGen;

/// <summary>Exact surface comparison: positions in whole 1/1024 m, so two chunks agree on a vertex only if every bit agrees.</summary>
internal static class Seams
{
    private const int Units = 1024;

    private readonly record struct Point(long X, long Y, long Z);

    /// <summary>
    /// Net count of every directed edge. In a surface without cracks each edge is walked once in each direction, so everything
    /// cancels except on the outer sides of the block of chunks. Returns the edges left over inside.
    /// </summary>
    public static (int Open, int Triangles) OpenEdges(World world, double x, double y, double z, double viewDistance, Edits edits)
    {
        var requests = ChunkLayout.Around(x, y, z, viewDistance);
        var meshes = requests.AsParallel().Select(r => world.Mesh(r, edits, CancellationToken.None)).ToList();
        const long size = (long)(ChunkId.Cells << ChunkId.MaxLevel) * Units;
        long minX = requests.Min(r => r.Id.X * (long)r.Id.Size) * Units, minZ = requests.Min(r => r.Id.Z * (long)r.Id.Size) * Units;
        long maxX = requests.Max(r => (r.Id.X + 1L) * r.Id.Size) * Units, maxZ = requests.Max(r => (r.Id.Z + 1L) * r.Id.Size) * Units;
        if (maxX - minX < size) throw new InvalidOperationException("the block is smaller than one coarse chunk");

        var net = new Dictionary<(Point, Point), int>();
        var triangles = 0;
        foreach (var mesh in meshes)
        {
            triangles += mesh.Indices.Length / 3;
            Point At(int i) => new(
                mesh.Id.X * (long)mesh.Id.Size * Units + (long)(mesh.Positions[i * 3] * (double)Units),
                mesh.Id.Y * (long)mesh.Id.Size * Units + (long)(mesh.Positions[i * 3 + 1] * (double)Units),
                mesh.Id.Z * (long)mesh.Id.Size * Units + (long)(mesh.Positions[i * 3 + 2] * (double)Units));
            for (var t = 0; t < mesh.Indices.Length; t += 3)
                for (var e = 0; e < 3; e++)
                {
                    Point a = At(mesh.Indices[t + e]), b = At(mesh.Indices[t + (e + 1) % 3]);
                    if (a == b) continue;
                    var forward = (a.X, a.Y, a.Z).CompareTo((b.X, b.Y, b.Z)) < 0;
                    var key = forward ? (a, b) : (b, a);
                    net[key] = net.GetValueOrDefault(key) + (forward ? 1 : -1);
                }
        }
        bool Outer(Point a, Point b) =>
            (a.X == b.X && (a.X == minX || a.X == maxX)) || (a.Z == b.Z && (a.Z == minZ || a.Z == maxZ));
        return (net.Count(e => e.Value != 0 && !Outer(e.Key.Item1, e.Key.Item2)), triangles);
    }

    /// <summary>Border vertices that two neighbours of one level share but light or paint differently.</summary>
    public static int UnequalBorders(World world, ChunkId id)
    {
        var bad = 0;
        var here = Surface(world, id);
        foreach (var (dx, dy, dz, axis) in new[] { (1, 0, 0, 0), (0, 1, 0, 1), (0, 0, 1, 2) })
        {
            var there = Surface(world, id with { X = id.X + dx, Y = id.Y + dy, Z = id.Z + dz });
            var ours = Border(here, axis, id.Size);
            var theirs = Border(there, axis, 0);
            bad += ours.Except(theirs).Count() + theirs.Except(ours).Count();
        }
        return bad;
    }

    private static ChunkMesh Surface(World world, ChunkId id) => world.Mesh(new ChunkRequest(id, 0), Edits.None, CancellationToken.None);

    private static HashSet<(float, float, float, float, float, ulong)> Border(ChunkMesh mesh, int axis, float at)
    {
        var found = new HashSet<(float, float, float, float, float, ulong)>();
        foreach (var i in mesh.Indices)
            if (mesh.Positions[i * 3 + axis] == at)
                found.Add((mesh.Positions[i * 3 + (axis + 1) % 3], mesh.Positions[i * 3 + (axis + 2) % 3],
                    mesh.Normals[i * 3], mesh.Normals[i * 3 + 1], mesh.Normals[i * 3 + 2], BitConverter.ToUInt64(mesh.Materials, i * 8)));
        return found;
    }
}
