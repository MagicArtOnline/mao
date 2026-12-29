using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Godot;

using MAO.Character;
using N = System.Numerics;

namespace MAO.WorldLab.Figure;

/// <summary>From the engine-free model to Godot types.</summary>
public static class GodotMesh
{
    public static Vector3 ToGodot(this N.Vector3 v) => new(v.X, v.Y, v.Z);

    public static Vector4 ToGodot(this N.Vector4 v) => new(v.X, v.Y, v.Z, v.W);

    public static Color ToColor(this N.Vector3 v, float a = 1) => new(v.X, v.Y, v.Z, a);

    /// <summary>Adds a finished surface to a mesh. The model winds triangles the other way round from Godot.</summary>
    public static void AddSurface(ArrayMesh mesh, MeshPart part, string name, Material material)
    {
        if (part.Triangles.Count == 0) return;
        int n = part.Points.Count;
        var at = new Vector3[n];
        var normal = new Vector3[n];
        var uv = new Vector2[n];
        var uv2 = new Vector2[n];
        var paint = new Color[n];
        var place = new float[4 * n];
        float[]? along = part.Points[0].Along == default ? null : new float[4 * n];
        var bones = new int[4 * n];
        var weights = new float[4 * n];
        for (int i = 0; i < n; i++)
        {
            MeshPoint p = part.Points[i];
            at[i] = p.At.ToGodot();
            normal[i] = p.Normal.ToGodot();
            uv[i] = new Vector2(p.Uv.X, p.Uv.Y);
            uv2[i] = new Vector2(p.Uv2.X, p.Uv2.Y);
            paint[i] = new Color(p.Paint.X, p.Paint.Y, p.Paint.Z, p.Paint.W);
            (place[4 * i], place[4 * i + 1], place[4 * i + 2], place[4 * i + 3]) = (p.Place.X, p.Place.Y, p.Place.Z, p.Place.W);
            if (along is not null) (along[4 * i], along[4 * i + 1], along[4 * i + 2], along[4 * i + 3]) = (p.Along.X, p.Along.Y, p.Along.Z, 1);
            (bones[4 * i], bones[4 * i + 1], bones[4 * i + 2], bones[4 * i + 3]) = (p.Bind.A, p.Bind.B, p.Bind.C, p.Bind.D);
            (weights[4 * i], weights[4 * i + 1], weights[4 * i + 2], weights[4 * i + 3]) = (p.Bind.Wa, p.Bind.Wb, p.Bind.Wc, p.Bind.Wd);
        }
        int[] index = Turned(part.Triangles);
        var farther = new Godot.Collections.Dictionary();
        foreach ((float error, int[] triangles) in part.Farther) farther[error] = Turned(triangles);
        var arrays = new Godot.Collections.Array();
        arrays.Resize((int)Mesh.ArrayType.Max);
        arrays[(int)Mesh.ArrayType.Vertex] = at;
        arrays[(int)Mesh.ArrayType.Normal] = normal;
        if (along is not null) arrays[(int)Mesh.ArrayType.Tangent] = along;
        arrays[(int)Mesh.ArrayType.TexUV] = uv;
        arrays[(int)Mesh.ArrayType.TexUV2] = uv2;
        arrays[(int)Mesh.ArrayType.Color] = paint;
        arrays[(int)Mesh.ArrayType.Custom0] = place;
        arrays[(int)Mesh.ArrayType.Bones] = bones;
        arrays[(int)Mesh.ArrayType.Weights] = weights;
        arrays[(int)Mesh.ArrayType.Index] = index;
        var format = (Mesh.ArrayFormat)((long)Mesh.ArrayCustomFormat.RgbaFloat << (int)Mesh.ArrayFormat.FormatCustom0Shift);
        mesh.AddSurfaceFromArrays(Mesh.PrimitiveType.Triangles, arrays, null, farther, format);
        mesh.SurfaceSetName(mesh.GetSurfaceCount() - 1, name);
        mesh.SurfaceSetMaterial(mesh.GetSurfaceCount() - 1, material);
    }

    private static int[] Turned(IReadOnlyList<int> triangles)
    {
        var index = new int[triangles.Count];
        for (int t = 0; t < index.Length; t += 3)
            (index[t], index[t + 1], index[t + 2]) = (triangles[t], triangles[t + 2], triangles[t + 1]);
        return index;
    }
}
