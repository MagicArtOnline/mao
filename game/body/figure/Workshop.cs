using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Godot;
using MAO.Character;
using N = System.Numerics;

namespace MAO.WorldLab.Figure;

/// <summary>One person, finished but for its colours: nothing here is changed any more, so several views may show it.</summary>
/// <param name="Joints">Where every bone of the skeleton rests.</param>
/// <param name="Build">What the animation has to know about a body besides its joints (body/motion/Rig.cs).</param>
public sealed record Made(CharacterRecord Record, CharacterMeshes Meshes, ArrayMesh Mesh, Skin Skin, Vector3[] Joints, Pose Pose, IReadOnlyDictionary<string, float> Build);

/// <summary>Makes people on other threads. What all people share (the baked files) is read once, by whoever needs it first.</summary>
public static class Workshop
{
    /// <summary>How many finished people are kept: the one in the world, and the one the creator shows beside it.</summary>
    private const int Kept = 2;

    private static readonly Lazy<BodyData> SharedBody = new(() => new BodyData(FileAccess.GetFileAsBytes("res://body/data/body.bin"), FileAccess.GetFileAsBytes("res://body/data/face.bin")));
    private static readonly Lazy<IGarmentFitter> Tailor = new(() => new Wardrobe(Body, ClothPictures.Clothes));
    private static readonly Lazy<Hairdresser> Hairdresser = new(() => new Hairdresser(Body, Surfaces.HairStrips));
    private static readonly List<(string Code, Task<Made> Work)> Shelf = [];
    private static readonly object Bench = new();

    public static BodyData Body => SharedBody.Value;

    /// <summary>The work on a person, begun now or earlier.</summary>
    public static Task<Made> Soon(CharacterRecord record)
    {
        string code = RecordFormat.ToCode(record);
        lock (Shelf)
        {
            int at = Shelf.FindIndex(s => s.Code == code && !s.Work.IsFaulted);
            (string, Task<Made> Work) found = at >= 0 ? Shelf[at] : (code, Begin(record.Copy()));
            if (at >= 0) Shelf.RemoveAt(at);
            Shelf.Add(found);
            if (Shelf.Count > Kept) Shelf.RemoveAt(0);
            return found.Work;
        }
    }

    private static Task<Made> Begin(CharacterRecord record) => Task.Run(() =>
    {
        // one after the other: each uses several cores already
        lock (Bench)
        {
            Surfaces.Read();
            ClothPictures.Read();
            LivingFace.Read(Body.Face);
            return Make(record);
        }
    });

    private static Made Make(CharacterRecord record)
    {
        CharacterMeshes meshes = CharacterMeshes.Build(Body, Tailor.Value, Hairdresser.Value, record);
        var joints = new Vector3[Body.Bones.Length + BodyMeshes.ExtraBones.Length];
        var skin = new Skin();
        for (int i = 0; i < joints.Length; i++)
        {
            joints[i] = (i < Body.Bones.Length ? meshes.Body.Points[Body.JointFirst + i] : BodyMeshes.Eye(meshes.Body, i == Body.Bones.Length).Centre).ToGodot();
            skin.AddBind(i, new Transform3D(Basis.Identity, -joints[i]));
        }
        var mesh = new ArrayMesh();
        foreach ((string name, MeshPart part) in new[] { ("skin", meshes.Skin), ("eyes", meshes.Eyes), ("cloth", meshes.Cloth), ("hair", meshes.Hair) }) GodotMesh.AddSurface(mesh, part, name);
        var pose = new Pose(Body, meshes.Body, meshes.Cloth, record);
        return new Made(record, meshes, mesh, skin, joints, pose, BuildOf(meshes, pose));
    }

    private static Dictionary<string, float> BuildOf(CharacterMeshes meshes, Pose pose)
    {
        pose.Set(Motion.Idle, 0);
        N.Vector3[] at = pose.Places();
        N.Vector3 arm = at[Body.Bone("hand_l")] - at[Body.Bone("upperarm_l")];
        return new() { ["height"] = meshes.Body.Height, ["lift"] = meshes.Lift, ["arms_out"] = arm.X / arm.Length(), ["feet_apart"] = at[Body.Bone("foot_l")].X };
    }
}
