using System;
using System.Collections.Generic;
using System.Threading;
using Godot;
using MAO.WorldGen;
using Material = Godot.Material;

namespace MAO.WorldLab;

/// <summary>A finished job: plain arrays, ready to be handed to the engine without further work.</summary>
internal sealed class MadeLand
{
    public Godot.Collections.Array? Ground, Water;
    /// <summary>What the player can touch, in parts small enough to be handed over one at a time.</summary>
    public List<Vector3[]> Faces = [];
    private const int PartTriangles = 256;
    public int GroundVertices, WaterVertices;
    /// <summary>Steep enough to throw a shadow worth drawing.</summary>
    public bool Shadow;
    /// <summary>Nothing but caves deep under the surface, which only someone close by can see.</summary>
    public bool Buried;
    public List<LandPatch> Patches = [];

    /// <summary>Runs on a worker. hole is a rectangle of the world that belongs to a hand-made place.</summary>
    public static MadeLand Of(World world, ILandDress dress, LandJob job, Rect2 hole, CancellationToken cancel)
    {
        var id = job.Request.Id;
        var mesh = world.Mesh(job.Request, Edits.None, cancel);
        var made = new MadeLand();
        if (mesh.IsEmpty) return made;
        double cornerX = id.X * (double)id.Size + 0.5, cornerZ = id.Z * (double)id.Size + 0.5;
        float minX = (float)(hole.Position.X - cornerX), minZ = (float)(hole.Position.Y - cornerZ), maxX = (float)(hole.End.X - cornerX), maxZ = (float)(hole.End.Y - cornerZ);
        if (id.Level <= 1) mesh = Cutout.Without(mesh, minX, minZ, maxX, maxZ);
        else Sink(mesh, minX, minZ, maxX, maxZ);
        made.Patches = dress.Grow(world, mesh, job.Layer, cancel);
        cancel.ThrowIfCancellationRequested();
        if (job.Layer == LandLayer.Solid && mesh.Indices.Length > 0)
        {
            var triangles = new int[mesh.Indices.Length / 3];
            for (var i = 0; i < triangles.Length; i++) triangles[i] = i;
            Split(mesh, triangles, 0, made.Faces);
        }
        if (job.Layer != LandLayer.Picture) return made;
        if (mesh.Indices.Length > 0)
        {
            var count = made.GroundVertices = mesh.Positions.Length / 3;
            byte[] first = new byte[count * 4], second = new byte[count * 4];
            for (var i = 0; i < count; i++)
                for (var k = 0; k < 4; k++)
                    (first[i * 4 + k], second[i * 4 + k]) = (mesh.Materials[i * 8 + k], mesh.Materials[i * 8 + 4 + k]);
            made.Ground = Arrays(mesh.Positions, mesh.Indices);
            var steep = 0;
            made.Buried = true;
            for (var i = 0; i < count; i++)
            {
                if (mesh.Normals[i * 3 + 1] < 0.6f) steep++;
                if (i % 16 != 0 || !made.Buried) continue;
                var p = Point(mesh.Positions, i);
                made.Buried = world.Height(cornerX + p.X, cornerZ + p.Z) - (id.Y * (double)id.Size + 0.5 + p.Y) > 3 + id.Step;
            }
            made.Shadow = id.Level <= 1 && !made.Buried && steep > count / 12;
            made.Ground[(int)Mesh.ArrayType.Normal] = Points(mesh.Normals);
            made.Ground[(int)Mesh.ArrayType.Custom0] = first;
            made.Ground[(int)Mesh.ArrayType.Custom1] = second;
        }
        if (mesh.WaterIndices.Length > 0)
        {
            var count = made.WaterVertices = mesh.WaterPositions.Length / 3;
            var colours = new Color[count];
            var places = new Vector2[count];
            var up = new Vector3[count];
            var cornerY = id.Y * (double)id.Size + 0.5;
            for (var i = 0; i < count; i++)
            {
                var p = Point(mesh.WaterPositions, i);
                double x = cornerX + p.X, z = cornerZ + p.Z;
                var tint = dress.WaterTint(world.RegionsAt(x, z));
                colours[i] = new Color((float)System.Math.Clamp(cornerY + p.Y - world.Height(x, z), 0, 1), tint.R, tint.G, tint.B);
                places[i] = new Vector2((float)(x % LandStream.Shift), (float)(z % LandStream.Shift));
                up[i] = Vector3.Up;
            }
            made.Water = Arrays(mesh.WaterPositions, mesh.WaterIndices);
            made.Water[(int)Mesh.ArrayType.Normal] = up;
            made.Water[(int)Mesh.ArrayType.Color] = colours;
            made.Water[(int)Mesh.ArrayType.TexUV] = places;
        }
        return made;
    }

    /// <summary>Halves the triangles by place, along x and z in turn, until every part is small.</summary>
    private static void Split(ChunkMesh mesh, Span<int> triangles, int axis, List<Vector3[]> parts)
    {
        if (triangles.Length > PartTriangles)
        {
            triangles.Sort((a, b) => mesh.Positions[mesh.Indices[a * 3] * 3 + axis].CompareTo(mesh.Positions[mesh.Indices[b * 3] * 3 + axis]));
            Split(mesh, triangles[..(triangles.Length / 2)], 2 - axis, parts);
            Split(mesh, triangles[(triangles.Length / 2)..], 2 - axis, parts);
            return;
        }
        var faces = new Vector3[triangles.Length * 3];
        for (var i = 0; i < faces.Length; i++) faces[i] = Point(mesh.Positions, mesh.Indices[triangles[i / 3] * 3 + i % 3]);
        parts.Add(faces);
    }

    /// <summary>From afar the hand-made ground is drawn over coarse land, which must not poke through it.</summary>
    private static void Sink(ChunkMesh mesh, float minX, float minZ, float maxX, float maxZ)
    {
        for (var i = 0; i < mesh.Positions.Length; i += 3)
            if (mesh.Positions[i] > minX && mesh.Positions[i] < maxX && mesh.Positions[i + 2] > minZ && mesh.Positions[i + 2] < maxZ) mesh.Positions[i + 1] -= 0.75f * mesh.Id.Step;
    }

    private static Godot.Collections.Array Arrays(float[] positions, int[] indices)
    {
        var arrays = new Godot.Collections.Array();
        arrays.Resize((int)Mesh.ArrayType.Max);
        arrays[(int)Mesh.ArrayType.Vertex] = Points(positions);
        arrays[(int)Mesh.ArrayType.Index] = indices;
        return arrays;
    }

    private static Vector3 Point(float[] numbers, int i) => new(numbers[i * 3], numbers[i * 3 + 1], numbers[i * 3 + 2]);

    private static Vector3[] Points(float[] numbers) => System.Runtime.InteropServices.MemoryMarshal.Cast<float, Vector3>(numbers).ToArray();
}

/// <summary>The nodes of one chunk. They are used again for other chunks; the meshes are not.</summary>
internal sealed class LandPiece
{
    private const Mesh.ArrayFormat Weights = (Mesh.ArrayFormat)(((long)Mesh.ArrayCustomFormat.Rgba8Unorm << (int)Mesh.ArrayFormat.FormatCustom0Shift) | ((long)Mesh.ArrayCustomFormat.Rgba8Unorm << (int)Mesh.ArrayFormat.FormatCustom1Shift));

    public readonly Node3D Root = new() { Visible = false };
    public MeshInstance3D? Ground, Water;
    public StaticBody3D? Body;
    private readonly List<MultiMeshInstance3D> _patches = [];
    private readonly List<ConcavePolygonShape3D> _shapes = [];
    /// <summary>Where the chunk's corner is, in metres of the world.</summary>
    public double X, Y, Z;
    /// <summary>Steps of the hand-over that are still to come.</summary>
    public int Missing;
    /// <summary>Physics frame in which the body was added; the piece carries the player a little later.</summary>
    public ulong Since = ulong.MaxValue;

    public void Place(ChunkId id)
    {
        (X, Y, Z) = (id.X * (double)id.Size + 0.5, id.Y * (double)id.Size + 0.5, id.Z * (double)id.Size + 0.5);
        Missing = 0;
        Since = ulong.MaxValue;
    }

    public void SetGround(Godot.Collections.Array arrays, Material material, bool shadow, float reach)
    {
        Ground ??= Child<MeshInstance3D>();
        Ground.Mesh = MeshOf(arrays, Weights);
        Ground.MaterialOverride = material;
        Ground.CastShadow = shadow ? GeometryInstance3D.ShadowCastingSetting.On : GeometryInstance3D.ShadowCastingSetting.Off;
        Ground.VisibilityRangeEnd = reach;
        Ground.Visible = true;
    }

    public void SetWater(Godot.Collections.Array arrays, Material material)
    {
        Water ??= Child<MeshInstance3D>();
        Water.Mesh = MeshOf(arrays, 0);
        Water.MaterialOverride = material;
        Water.CastShadow = GeometryInstance3D.ShadowCastingSetting.Off;
        Water.Visible = true;
    }

    public void AddFaces(Vector3[] faces)
    {
        if (Body == null)
        {
            Body = new StaticBody3D();
            Body.CreateShapeOwner(Body);
            Root.AddChild(Body);
        }
        var shape = new ConcavePolygonShape3D { Data = faces };
        Body.ShapeOwnerAddShape(0, shape);
        _shapes.Add(shape);
        Since = Engine.GetPhysicsFrames();
    }

    public void AddPatch(LandPatch patch, LandKind kind)
    {
        var node = new MultiMeshInstance3D
        {
            Multimesh = new MultiMesh { TransformFormat = MultiMesh.TransformFormatEnum.Transform3D, UseCustomData = kind.Custom, Mesh = kind.Mesh, InstanceCount = patch.Rows.Length / (kind.Custom ? 16 : 12), Buffer = patch.Rows },
            CustomAabb = patch.Box,
            MaterialOverride = kind.Material,
            CastShadow = kind.Shadow ? GeometryInstance3D.ShadowCastingSetting.On : GeometryInstance3D.ShadowCastingSetting.Off,
            VisibilityRangeEnd = kind.Reach,
        };
        _patches.Add(node);
        Root.AddChild(node);
    }

    public int Nodes => Root.GetChildCount() + 1;

    /// <summary>Lets go of everything but the nodes that are used again. The engine's memory is freed now, not when .NET gets to it.</summary>
    public void Clear()
    {
        Root.Visible = false;
        foreach (var node in new[] { Ground, Water })
        {
            if (node?.Mesh == null) continue;
            // .NET lets go first: then the engine never has to hand the mesh over to it, which it now and then fails at
            node.Mesh.Dispose();
            node.Mesh = null;
            node.Visible = false;
        }
        if (Body != null)
        {
            foreach (var shape in _shapes) shape.Dispose();
            Body.ShapeOwnerClearShapes(0);
            _shapes.Clear();
        }
        foreach (var node in _patches)
        {
            node.Multimesh.Dispose();
            node.Free();
        }
        _patches.Clear();
    }

    // Kept, not left out: for a missing one the binding makes an empty array of its own, and the collector can free that
    // while the engine still reads it. A long journey ended the game that way.
    private static readonly Godot.Collections.Array<Godot.Collections.Array> NoShapes = [];
    private static readonly Godot.Collections.Dictionary NoLods = [];

    private static ArrayMesh MeshOf(Godot.Collections.Array arrays, Mesh.ArrayFormat flags)
    {
        var mesh = new ArrayMesh();
        mesh.AddSurfaceFromArrays(Mesh.PrimitiveType.Triangles, arrays, NoShapes, NoLods, flags);
        arrays.Dispose();
        return mesh;
    }

    private T Child<T>() where T : Node, new()
    {
        var node = new T();
        Root.AddChild(node);
        return node;
    }
}
