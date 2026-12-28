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
    public Vector3[]? Faces;
    public int GroundVertices, WaterVertices;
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
            made.Faces = new Vector3[mesh.Indices.Length];
            for (var i = 0; i < made.Faces.Length; i++) made.Faces[i] = Point(mesh.Positions, mesh.Indices[i]);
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

    public void SetGround(Godot.Collections.Array arrays, Material material, bool shadow)
    {
        Ground ??= Child<MeshInstance3D>();
        Ground.Mesh = MeshOf(arrays, Weights);
        Ground.MaterialOverride = material;
        Ground.CastShadow = shadow ? GeometryInstance3D.ShadowCastingSetting.On : GeometryInstance3D.ShadowCastingSetting.Off;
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

    public void SetBody(Vector3[] faces)
    {
        if (Body == null)
        {
            Body = new StaticBody3D();
            Body.AddChild(new CollisionShape3D());
            Root.AddChild(Body);
        }
        Body.GetChild<CollisionShape3D>(0).Shape = new ConcavePolygonShape3D { Data = faces };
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
            var mesh = node.Mesh;
            node.Mesh = null;
            node.Visible = false;
            mesh.Dispose();
        }
        if (Body != null)
        {
            var holder = Body.GetChild<CollisionShape3D>(0);
            var shape = holder.Shape;
            holder.Shape = null;
            shape?.Dispose();
        }
        foreach (var node in _patches)
        {
            var many = node.Multimesh;
            node.Free();
            many.Dispose();
        }
        _patches.Clear();
    }

    private static ArrayMesh MeshOf(Godot.Collections.Array arrays, Mesh.ArrayFormat flags)
    {
        var mesh = new ArrayMesh();
        mesh.AddSurfaceFromArrays(Mesh.PrimitiveType.Triangles, arrays, null, null, flags);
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
