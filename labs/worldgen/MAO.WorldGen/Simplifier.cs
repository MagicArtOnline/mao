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
    private const float OutOfPlane = 0.05f;   // in cells
    private const float SameDirection = 0.985f;
    private const int SameMaterial = 40;      // largest difference of one weight, of 255
    private const float LongestEdge = 5f;     // in cells

    private readonly Vector3[] _positions, _normals;
    private readonly byte[] _materials;
    private readonly int[] _indices;          // a dropped triangle has -1 in its first place
    private readonly List<int>[] _around;     // triangles at each vertex
    private readonly float _cell;

    private Simplifier(float[] positions, float[] normals, byte[] materials, int[] indices, float cell)
    {
        _positions = Vectors(positions);
        _normals = Vectors(normals);
        _materials = materials;
        _indices = indices;
        _cell = cell;
        _around = new List<int>[_positions.Length];
        for (var v = 0; v < _around.Length; v++) _around[v] = [];
        for (var i = 0; i < indices.Length; i++) _around[indices[i]].Add(i / 3);
    }

    private static Vector3[] Vectors(float[] values) => MemoryMarshal.Cast<float, Vector3>(values).ToArray();

    /// <summary>The same surface with fewer triangles; vertices that are no longer used are removed.</summary>
    public static ChunkMesh Run(ChunkMesh mesh)
    {
        var work = new Simplifier(mesh.Positions, mesh.Normals, mesh.Materials, (int[])mesh.Indices.Clone(), mesh.Id.Step);
        for (var round = 0; round < Rounds; round++)
            for (var v = 0; v < work._around.Length; v++)
                if (work._around[v].Count > 0 && !work.IsOnBorder(v, mesh.Id.Size)) work.TryDrop(v);
        return work.Pack(mesh);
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
        var neighbours = Neighbours(v);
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
    private List<int> Neighbours(int v)
    {
        var found = new List<int>(8);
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
        foreach (var n in Neighbours(u))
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
            if (Dot(normal, _normals[v]) <= 0.9f * MathF.Sqrt(Square(normal)) || Square(normal) < 1e-6f * _cell * _cell * _cell * _cell) return false;
        }
        return true;
    }

    private ChunkMesh Pack(ChunkMesh mesh)
    {
        var place = new int[_positions.Length];
        Array.Fill(place, -1);
        var positions = new List<float>();
        var normals = new List<float>();
        var materials = new List<byte>();
        var indices = new List<int>();
        for (var i = 0; i < _indices.Length; i++)
        {
            if (_indices[i - i % 3] < 0) continue;
            var v = _indices[i];
            if (place[v] < 0)
            {
                place[v] = positions.Count / 3;
                positions.AddRange(mesh.Positions.AsSpan(v * 3, 3));
                normals.AddRange(mesh.Normals.AsSpan(v * 3, 3));
                materials.AddRange(mesh.Materials.AsSpan(v * Materials.Count, Materials.Count));
            }
            indices.Add(place[v]);
        }
        return mesh with { Positions = [.. positions], Normals = [.. normals], Materials = [.. materials], Indices = [.. indices] };
    }
}
