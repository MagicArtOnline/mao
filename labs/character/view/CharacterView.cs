using Godot;
using MAO.CharacterLab.Model;
using N = System.Numerics;

namespace MAO.CharacterLab.View;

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
    private float _clock;

    public CharacterMeshes? Meshes { get; private set; }
    public Motion Motion { get; set; } = Motion.Idle;
    /// <summary>Fixed time for pictures; below 0 the clock runs.</summary>
    public float FixedTime { get; set; } = -1;

    public bool FirstPerson { set => _materials.SetFirstPerson(value); }

    public CharacterView(BodyData body)
    {
        _body = body;
        _tailor = new Tailor(body);
        _hairdresser = new Hairdresser(body);
        AddChild(Skeleton);
        Skeleton.AddChild(_mesh);
        for (int i = 0; i < body.Bones.Length; i++) Skeleton.AddBone(body.Bones[i]);
        foreach (string eye in BodyMeshes.ExtraBones) Skeleton.SetBoneParent(Skeleton.AddBone(eye), body.Bone("head"));
        for (int i = 0; i < body.Bones.Length; i++)
            if (body.Parents[i] >= 0) Skeleton.SetBoneParent(i, body.Parents[i]);
    }

    public void Show(CharacterRecord record)
    {
        CharacterMeshes made = CharacterMeshes.Build(_body, _tailor, _hairdresser, record);
        Meshes = made;
        // bones rest without rotation: the rest pose is only the joints' places, so all axes are the figure's own
        var skin = new Skin();
        Skeleton.ResetBonePoses();
        N.Vector3 Place(int bone) => bone < _body.Bones.Length ? made.Body.Points[_body.JointFirst + bone]
            : BodyMeshes.Eye(_body, made.Body, bone == _body.Bones.Length).Centre;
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
        GodotMesh.AddSurface(mesh, made.Lashes, "lashes", _materials.Lashes);
        GodotMesh.AddSurface(mesh, made.Cloth, "cloth", _materials.Cloth);
        GodotMesh.AddSurface(mesh, made.Hair, "hair", _materials.Hair);
        _mesh.Mesh = mesh;
        _mesh.Skin = skin;
        _mesh.Skeleton = new NodePath("..");
        _pose = new Pose(_body, made.Body);
        Apply(0);
    }

    public override void _Process(double delta) => Apply((float)delta);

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
    }

    /// <summary>Where a bone is now, in the scene.</summary>
    public Vector3 BonePlace(string bone) => Skeleton.GlobalTransform * Skeleton.GetBoneGlobalPose(Skeleton.FindBone(bone)).Origin;
}
