using System.Numerics;
using System.Runtime.InteropServices;

namespace MAO.WorldGen;

/// <summary>
/// Drops vertices that flat ground does not need. Marching tetrahedra make about eight triangles per ground cell; most of them
/// lie in one plane. A vertex is moved onto a neighbour when the surface there is flat, the material is the same and no
/// triangle would fold over. Vertices on the chunk's border never move, so the seams stay exact and a chunk still depends on
/// nothing but its own samples.
/// </summary>
internal sealed class Simplifier
{
    private const int Rounds = 4;
    private const float OutOfPlane = 0.2f;   // in cells
    private const float SameDirection = 0.9f;
    private const int SameMaterial = 80;      // largest difference of one weight, of 255
    private const float LongestEdge = 7f;     // in cells

    // Kept by each thread for its next chunk, for the same reason as the mesher's; they may be longer than this chunk needs.
    private Vector3[] _positions = [], _normals = [];
    private byte[] _materials = [];
    private int[] _indices = [];              // a dropped triangle has -1 in its first place
    private int[] _place = [];
    private readonly List<List<int>> _around = []; // triangles at each vertex
    private readonly List<int> _near = new(8), _nearOther = new(8);
    private float _cell;
    private int _vertices, _corners;

    [ThreadStatic] private static Simplifier? _own;

    private void Take(List<float> positions, List<float> normals, List<byte> materials, List<int> indices, float cell)
    {
        (_vertices, _corners, _cell) = (positions.Count / 3, indices.Count, cell);
        Copy(MemoryMarshal.Cast<float, Vector3>(CollectionsMarshal.AsSpan(positions)), ref _positions);
        Copy(MemoryMarshal.Cast<float, Vector3>(CollectionsMarshal.AsSpan(normals)), ref _normals);
        Copy(CollectionsMarshal.AsSpan(materials), ref _materials);
        Copy(CollectionsMarshal.AsSpan(indices), ref _indices);
        while (_around.Count < _vertices) _around.Add(new(8));
        for (var v = 0; v < _vertices; v++) _around[v].Clear();
        for (var i = 0; i < _corners; i++) _around[_indices[i]].Add(i / 3);
    }

    private static void Copy<T>(Span<T> from, ref T[] to)
    {
        if (to.Length < from.Length) to = new T[from.Length + from.Length / 2];
        from.CopyTo(to);
    }

    /// <summary>The same surface with fewer triangles; vertices that are no longer used are removed.</summary>
    public static ChunkMesh Run(ChunkId id, List<float> positions, List<float> normals, List<byte> materials, List<int> indices, float[] water, int[] waterIndices)
    {
        var work = _own ??= new Simplifier();
        work.Take(positions, normals, materials, indices, id.Step);
        for (var round = 0; round < Rounds; round++)
            for (var v = 0; v < work._vertices; v++)
                if (work._around[v].Count > 0 && !work.IsOnBorder(v, id.Size)) work.TryDrop(v);
        return work.Pack(id, water, waterIndices);
    }

    private bool IsOnBorder(int v, float size)
    {
        var p = _positions[v];
        return p.X == 0 || p.Y == 0 || p.Z == 0 || p.X == size || p.Y == size || p.Z == size;
    }

    private void TryDrop(int v)
    {
        var best = -1;
        var least = float.MaxValue;
        var neighbours = Neighbours(v, _near);
        foreach (var u in neighbours)
        {
            var distance = Square(_positions[v] - _positions[u]);
            if (distance < least && CanMove(v, u, neighbours)) (best, least) = (u, distance);
        }
        if (best < 0) return;
        foreach (var t in _around[v])
        {
            var corners = _indices.AsSpan(t * 3, 3);
            if (corners.Contains(best))
            {
                foreach (var c in corners)
                    if (c != v) _around[c].Remove(t);
                corners[0] = -1;
                continue;
            }
            corners[corners.IndexOf(v)] = best;
            _around[best].Add(t);
        }
        _around[v].Clear();
    }

    // Spelled out because the library versions may add in another order, or with other rounding, on another processor.
    private static float Dot(Vector3 a, Vector3 b) => a.X * b.X + a.Y * b.Y + a.Z * b.Z;
    private static float Square(Vector3 a) => Dot(a, a);
    private static Vector3 Cross(Vector3 a, Vector3 b) => new(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X);

    /// <summary>The vertices joined to v by an edge, in the order they are met.</summary>
    private List<int> Neighbours(int v, List<int> found)
    {
        found.Clear();
        foreach (var t in _around[v])
            for (var c = 0; c < 3; c++)
                if (_indices[t * 3 + c] is var u && u != v && !found.Contains(u)) found.Add(u);
        return found;
    }

    private bool CanMove(int v, int u, List<int> neighbours)
    {
        var step = _positions[u] - _positions[v];
        if (Math.Abs(Dot(step, _normals[v])) > OutOfPlane * _cell || Math.Abs(Dot(step, _normals[u])) > OutOfPlane * _cell
            || Dot(_normals[v], _normals[u]) < SameDirection) return false;
        for (var m = 0; m < Materials.Count; m++)
            if (Math.Abs(_materials[v * Materials.Count + m] - _materials[u * Materials.Count + m]) > SameMaterial) return false;

        // The two ends of an edge may share only the two vertices beside it, or the surface would be pinched.
        var shared = 0;
        foreach (var n in Neighbours(u, _nearOther))
            if (neighbours.Contains(n)) shared++;
        if (shared != 2) return false;

        foreach (var t in _around[v])
        {
            var corners = _indices.AsSpan(t * 3, 3);
            if (corners.Contains(u)) continue;
            var i = corners.IndexOf(v);
            int a = corners[(i + 1) % 3], b = corners[(i + 2) % 3];
            Vector3 toA = _positions[a] - _positions[u], toB = _positions[b] - _positions[u];
            if (Math.Max(Square(toA), Square(toB)) > LongestEdge * LongestEdge * _cell * _cell) return false;
            // Triangles are stored clockwise, so the cross product points into the ground.
            var normal = Cross(toB, toA);
            if (Dot(normal, _normals[v]) <= 0.7f * MathF.Sqrt(Square(normal)) || Square(normal) < 1e-6f * _cell * _cell * _cell * _cell) return false;
        }
        return true;
    }

    private ChunkMesh Pack(ChunkId id, float[] water, int[] waterIndices)
    {
        if (_place.Length < _vertices) _place = new int[_vertices + _vertices / 2];
        Array.Fill(_place, -1);
        int vertices = 0, corners = 0;
        for (var i = 0; i < _corners; i++)
        {
            if (_indices[i - i % 3] < 0) continue;
            corners++;
            ref var place = ref _place[_indices[i]];
            if (place < 0) place = vertices++;
        }
        var positions = new float[vertices * 3];
        var normals = new float[vertices * 3];
        var materials = new byte[vertices * Materials.Count];
        var indices = new int[corners];
        for (var v = 0; v < _vertices; v++)
        {
            if (_place[v] is not (>= 0 and var to)) continue;
            _positions[v].CopyTo(positions, to * 3);
            _normals[v].CopyTo(normals, to * 3);
            _materials.AsSpan(v * Materials.Count, Materials.Count).CopyTo(materials.AsSpan(to * Materials.Count));
        }
        corners = 0;
        for (var i = 0; i < _corners; i++)
            if (_indices[i - i % 3] >= 0) indices[corners++] = _place[_indices[i]];
        return new ChunkMesh(id, positions, normals, materials, indices, water, waterIndices);
    }
}
