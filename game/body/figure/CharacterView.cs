using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Godot;
using MAO.Character;
using N = System.Numerics;

namespace MAO.WorldLab.Figure;

/// <summary>One character in the scene: a skeleton and one mesh with a surface per material. Rebuilt when the record changes.</summary>
public partial class CharacterView : Node3D
{
    private readonly BodyData _body;
    private readonly IGarmentFitter _tailor;
    private readonly Hairdresser _hairdresser;
    private readonly Materials _materials = new();
    public readonly Skeleton3D Skeleton = new();
    private readonly MeshInstance3D _mesh = new();

    private Pose? _pose;
    private readonly LivingFace _face;
    private float _clock;

    public CharacterMeshes? Meshes { get; private set; }
    /// <summary>Mood, look and speech of the face.</summary>
    public FaceLife Life => _face.Life;
    public void Feel(Mood mood) => Life.Feel(mood, _clock);
    public void Say(string text) => Life.Say(text, _clock);
    public Motion Motion { get; set; } = Motion.Idle;
    /// <summary>Fixed time for pictures; below 0 the clock runs.</summary>
    public float FixedTime { get; set; } = -1;

    public bool FirstPerson { set => _materials.SetFirstPerson(value); }

    public CharacterView(BodyData body)
    {
        _body = body;
        _tailor = new Tailor(body);
        _hairdresser = new Hairdresser(body, Surfaces.HairStrips);
        _face = new LivingFace(body, _materials);
        AddChild(Skeleton);
        Skeleton.AddChild(_mesh);
        for (int i = 0; i < body.Bones.Length; i++) Skeleton.AddBone(body.Bones[i]);
        foreach (string eye in BodyMeshes.ExtraBones) Skeleton.SetBoneParent(Skeleton.AddBone(eye), body.Bone("head"));
        for (int i = 0; i < body.Bones.Length; i++)
            if (body.Parents[i] >= 0) Skeleton.SetBoneParent(i, body.Parents[i]);
    }

    /// <summary>Entries that only change a material; all others need the meshes to be made again.</summary>
    private static readonly HashSet<string> Paint =
    [
        "tone", "undertone", "flush", "freckles", "shine", "lines", "lip_colour", "iris_left", "iris_right", "iris_pattern", "iris_light", "iris_ring",
        "hair_colour", "hair_roots", "hair_root_length", "grey", "beard_colour", "texture", "boots_dye", "boots_wear",
        .. new[] { "top", "legs", "coat" }.SelectMany(k => new[] { "_fabric", "_dye", "_dye2", "_pattern", "_wear" }.Select(e => k + e)),
    ];

    private static string ShapeOf(CharacterRecord r) => string.Join(' ', Schema.Fields.Where(f => !Paint.Contains(f.Key)).Select(f => r[f.Key]));

    private string _shown = "";
    private CharacterRecord? _wanted;
    private Task<(CharacterRecord Record, CharacterMeshes Made)>? _work;

    public bool Busy => _work is not null || _wanted is not null;

    /// <summary>Raised when new meshes are in place.</summary>
    public event Action? Changed;

    /// <summary>Shows a record as soon as it is ready. Colours change at once; shapes are made on another thread, always for the latest wish.</summary>
    public void ShowSoon(CharacterRecord record)
    {
        _wanted = record.Copy();
        if (ShapeOf(record) != _shown) return;
        _wanted = _work is null ? null : _wanted;
        _materials.Set(record, _body);
    }

    private void LookAfterWork()
    {
        if (_work is { IsCompleted: true })
        {
            (CharacterRecord record, CharacterMeshes made) = _work.Result;
            _work = null;
            if (_wanted is not null && ShapeOf(_wanted) == ShapeOf(record)) (record, _wanted) = (_wanted, null);
            Put(record, made);
            Changed?.Invoke();
        }
        if (_work is null && _wanted is { } next)
        {
            _wanted = null;
            _work = Task.Run(() => (next, CharacterMeshes.Build(_body, _tailor, _hairdresser, next)));
        }
    }

    public void Show(CharacterRecord record) => Put(record, CharacterMeshes.Build(_body, _tailor, _hairdresser, record));

    private void Put(CharacterRecord record, CharacterMeshes made)
    {
        Meshes = made;
        _shown = ShapeOf(record);
        // bones rest without rotation: the rest pose is only the joints' places, so all axes are the figure's own
        var skin = new Skin();
        Skeleton.ResetBonePoses();
        N.Vector3 Place(int bone) => bone < _body.Bones.Length ? made.Body.Points[_body.JointFirst + bone]
            : BodyMeshes.Eye(made.Body, bone == _body.Bones.Length).Centre;
        for (int i = 0; i < Skeleton.GetBoneCount(); i++)
        {
            int parent = Skeleton.GetBoneParent(i);
            Vector3 at = Place(i).ToGodot(), from = parent < 0 ? Vector3.Zero : Place(parent).ToGodot();
            Skeleton.SetBoneRest(i, new Transform3D(Basis.Identity, at - from));
            Skeleton.SetBonePosePosition(i, at - from);
            skin.AddBind(i, new Transform3D(Basis.Identity, -at));
        }
        Position = Position with { Y = made.Lift };
        _materials.Set(record, _body);
        var mesh = new ArrayMesh();
        GodotMesh.AddSurface(mesh, made.Skin, "skin", _materials.Skin);
        GodotMesh.AddSurface(mesh, made.Eyes, "eyes", _materials.Eyes);
        GodotMesh.AddSurface(mesh, made.Cloth, "cloth", _materials.Cloth);
        GodotMesh.AddSurface(mesh, made.Hair, "hair", _materials.Hair);
        _mesh.Mesh = mesh;
        _mesh.Skin = skin;
        _mesh.Skeleton = new NodePath("..");
        _face.Set(made.Body);
        _pose = new Pose(_body, made.Body, made.Cloth);
        Apply(0);
    }

    public override void _Process(double delta)
    {
        LookAfterWork();
        Apply((float)delta);
    }

    private void Apply(float delta)
    {
        if (_pose is null) return;
        _clock += delta;
        _pose.Set(Motion, FixedTime >= 0 ? FixedTime : _clock);
        for (int i = 0; i < _body.Bones.Length; i++)
        {
            N.Quaternion q = _pose.Local[i];
            Skeleton.SetBonePoseRotation(i, new Quaternion(q.X, q.Y, q.Z, q.W));
        }
        int pelvis = _body.Bone("pelvis");
        Skeleton.SetBonePosePosition(pelvis, Skeleton.GetBoneRest(pelvis).Origin + _pose.PelvisShift.ToGodot());
        _face.Move(Skeleton, FixedTime >= 0 ? FixedTime : _clock);
    }

    /// <summary>The place a page of the creator looks at, in the scene, for the person as it stands now.</summary>
    public Vector3 PlaceOf(Part part) => Skeleton.GlobalTransform * (Skeleton.GetBoneGlobalPose(Skeleton.FindBone(part.Bone)) * (part.Look - _body.Reference[_body.Joint(part.Bone)]).ToGodot());

    /// <summary>Where a point of the body is now, in the scene.</summary>
    public Vector3 PointPlace(int point)
    {
        if (Meshes is not { } made) return Vector3.Zero;
        Vector3 at = Vector3.Zero;
        for (int i = 4 * point; i < 4 * point + 4; i++)
        {
            int bone = _body.BoneIndex[i];
            at += _body.BoneWeight[i] * (Skeleton.GetBoneGlobalPose(bone) * (made.Body.Points[point] - made.Body.Points[_body.JointFirst + bone]).ToGodot());
        }
        return Skeleton.GlobalTransform * at;
    }

    /// <summary>Where a bone is now, in the scene.</summary>
    public Vector3 BonePlace(string bone) => Skeleton.GlobalTransform * Skeleton.GetBoneGlobalPose(Skeleton.FindBone(bone)).Origin;
}
