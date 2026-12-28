using System;
using System.Collections.Generic;
using MAO.WorldGen;

namespace MAO.WorldLab;

/// <summary>
/// Takes a rectangle (seen from above) out of a chunk, where a hand-made place draws and carries its own ground. Triangles across the
/// edge are cut along it, so the edge is exact whatever size the triangles have.
/// </summary>
internal static class Cutout
{
    private readonly record struct Corner(float X, float Y, float Z, float Nx, float Ny, float Nz, float[] Weights)
    {
        public static Corner Between(in Corner a, in Corner b, float t)
        {
            float Mix(float p, float q) => p + (q - p) * t;
            var weights = new float[8];
            for (var i = 0; i < 8; i++) weights[i] = Mix(a.Weights[i], b.Weights[i]);
            return new(Mix(a.X, b.X), Mix(a.Y, b.Y), Mix(a.Z, b.Z), Mix(a.Nx, b.Nx), Mix(a.Ny, b.Ny), Mix(a.Nz, b.Nz), weights);
        }
    }

    /// <summary>The rectangle in metres from the chunk's corner.</summary>
    public static ChunkMesh Without(ChunkMesh mesh, float minX, float minZ, float maxX, float maxZ)
    {
        if (minX >= mesh.Id.Size || minZ >= mesh.Id.Size || maxX <= 0 || maxZ <= 0) return mesh;
        var positions = new List<float>(mesh.Positions);
        var normals = new List<float>(mesh.Normals);
        var materials = new List<byte>(mesh.Materials);
        var indices = new List<int>(mesh.Indices.Length);
        // distance into the rectangle past each of its four sides
        Func<Corner, float>[] sides = [c => c.X - minX, c => maxX - c.X, c => c.Z - minZ, c => maxZ - c.Z];
        for (var i = 0; i < mesh.Indices.Length; i += 3)
        {
            int a = mesh.Indices[i], b = mesh.Indices[i + 1], c = mesh.Indices[i + 2];
            List<Corner> rest = [At(a), At(b), At(c)];
            if (Array.Exists(sides, side => rest.TrueForAll(corner => side(corner) <= 0)))
            {
                indices.AddRange([a, b, c]);
                continue;
            }
            foreach (var side in sides)
            {
                Add(Part(rest, side, -1));
                rest = Part(rest, side, 1);
                if (rest.Count < 3) break;
            }
        }
        return mesh with { Positions = [.. positions], Normals = [.. normals], Materials = [.. materials], Indices = [.. indices] };

        Corner At(int v)
        {
            var weights = new float[8];
            for (var i = 0; i < 8; i++) weights[i] = mesh.Materials[v * 8 + i];
            return new(mesh.Positions[v * 3], mesh.Positions[v * 3 + 1], mesh.Positions[v * 3 + 2], mesh.Normals[v * 3], mesh.Normals[v * 3 + 1], mesh.Normals[v * 3 + 2], weights);
        }

        void Add(List<Corner> polygon)
        {
            if (polygon.Count < 3) return;
            var first = positions.Count / 3;
            foreach (var corner in polygon)
            {
                positions.AddRange([corner.X, corner.Y, corner.Z]);
                normals.AddRange([corner.Nx, corner.Ny, corner.Nz]);
                foreach (var weight in corner.Weights) materials.Add((byte)(weight + 0.5f));
            }
            for (var i = 2; i < polygon.Count; i++) indices.AddRange([first, first + i - 1, first + i]);
        }
    }

    /// <summary>The part of a convex polygon on one side of a line: sign 1 keeps where side is positive.</summary>
    private static List<Corner> Part(List<Corner> polygon, Func<Corner, float> side, int sign)
    {
        var part = new List<Corner>();
        for (var i = 0; i < polygon.Count; i++)
        {
            Corner here = polygon[i], next = polygon[(i + 1) % polygon.Count];
            float h = side(here) * sign, n = side(next) * sign;
            if (h >= 0) part.Add(here);
            if (h > 0 != n > 0 && h != 0 && n != 0) part.Add(Corner.Between(here, next, h / (h - n)));
        }
        return part;
    }
}
