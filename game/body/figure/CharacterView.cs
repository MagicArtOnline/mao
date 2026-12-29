using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Godot;
using MAO.Character;
using N = System.Numerics;

namespace MAO.WorldLab.Figure;

/// <summary>
/// One character in the scene: a skeleton and one mesh with a surface per material. Rebuilt when the record changes. It knows two
/// simple movements of its own (OwnPose), for pictures and the creator screen; in the game body/motion moves the bones instead.
/// </summary>
public partial class CharacterView : Node3D
{
    /// <summary>The skeleton rests in another shape now: whoever poses it has to look at it again.</summary>
    [Signal] public delegate void ReshapedEventHandler();

    private readonly BodyData _body = Workshop.Body;
    private readonly Materials _materials = new();
    public Skeleton3D Skeleton { get; } = new();
    public MeshInstance3D Surface { get; } = new();

    private Pose? _pose;
    private readonly LivingFace _face;
    private float _clock;

    public CharacterMeshes? Meshes { get; private set; }
    /// <summary>The record that is shown, as a share code; "" before the first.</summary>
    public string Code { get; private set; } = "";
    /// <summary>Mood, look and speech of the face.</summary>
    public FaceLife Life => _face.Life;
    public void Feel(Mood mood) => Life.Feel(mood, _clock);
    public void Say(string text) => Life.Say(text, _clock);
    public Motion Motion { get; set; } = Motion.Idle;
    public bool OwnPose { get; set; } = true;
    /// <summary>Without it the face stands still, which costs nothing.</summary>
    public bool FaceMoves { get; set; } = true;
    /// <summary>Fixed time for pictures; below 0 the clock runs.</summary>
    public float FixedTime { get; set; } = -1;

    public bool FirstPerson { set => _materials.SetFirstPerson(value); }

    public CharacterView()
    {
        _face = new LivingFace(_body, _materials);
        AddChild(Skeleton);
        Skeleton.AddChild(Surface);
        Surface.Skeleton = new NodePath("..");
        for (int i = 0; i < _body.Bones.Length; i++) Skeleton.AddBone(_body.Bones[i]);
        foreach (string eye in BodyMeshes.ExtraBones) Skeleton.SetBoneParent(Skeleton.AddBone(eye), _body.Bone("head"));
        for (int i = 0; i < _body.Bones.Length; i++)
            if (_body.Parents[i] >= 0) Skeleton.SetBoneParent(i, _body.Parents[i]);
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
    private Task<Made>? _work;

    public bool Busy => _work is not null || _wanted is not null;

    /// <summary>Raised when new meshes are in place.</summary>
    public event Action? Changed;

    /// <summary>Shows a record as soon as it is ready. Colours change at once; shapes are made on another thread, always for the latest wish.</summary>
    public void ShowSoon(CharacterRecord record)
    {
        _wanted = record.Copy();
        if (ShapeOf(record) != _shown) return;
        _wanted = _work is null ? null : _wanted;
        Colour(record);
    }

    private void Colour(CharacterRecord record)
    {
        Code = RecordFormat.ToCode(record);
        _materials.Set(record, _body);
    }

    private void LookAfterWork()
    {
        if (_work is { IsCompleted: true })
        {
            Made made = _work.Result;
            CharacterRecord record = made.Record;
            _work = null;
            if (_wanted is not null && ShapeOf(_wanted) == ShapeOf(record)) (record, _wanted) = (_wanted, null);
            Put(record, made);
            Changed?.Invoke();
        }
        if (_work is null && _wanted is { } next)
        {
            _wanted = null;
            _work = Workshop.Soon(next);
        }
    }

    public void Show(CharacterRecord record)
    {
        _wanted = null;
        Put(record, Workshop.Soon(record).Result);
    }

    private void Put(CharacterRecord record, Made made)
    {
        Meshes = made.Meshes;
        _shown = ShapeOf(record);
        // bones rest without rotation: the rest pose is only the joints' places, so all axes are the figure's own
        Skeleton.ResetBonePoses();
        for (int i = 0; i < Skeleton.GetBoneCount(); i++)
        {
            int parent = Skeleton.GetBoneParent(i);
            Vector3 from = parent < 0 ? Vector3.Zero : made.Joints[parent];
            Skeleton.SetBoneRest(i, new Transform3D(Basis.Identity, made.Joints[i] - from));
            Skeleton.SetBonePosePosition(i, made.Joints[i] - from);
        }
        Position = Position with { Y = made.Meshes.Lift };
        Colour(record);
        Surface.Mesh = made.Mesh;
        Surface.Skin = made.Skin;
        for (int i = 0; i < made.Mesh.GetSurfaceCount(); i++) Surface.SetSurfaceOverrideMaterial(i, _materials.Of(made.Mesh.SurfaceGetName(i)));
        _face.Set(made.Meshes.Body);
        _pose = made.Pose;
        foreach ((string name, float value) in made.Build) Skeleton.SetMeta(name, value);
        Apply(0);
        EmitSignal(SignalName.Reshaped);
    }

    // ------------------------------------------------------------------ for the game's scripts, which know people only as share codes

    /// <summary>Begins to make a person, so that Wear or WearSoon later finds it ready.</summary>
    public static void Prepare(string code)
    {
        if (Read(code) is { } record) _ = Workshop.Soon(record);
    }

    public static bool Prepared(string code) => Read(code) is not { } record || Workshop.Soon(record).IsCompleted;

    /// <summary>Why a code is not a person this build can show; "" when it is one.</summary>
    public static string Refusal(string code)
    {
        try { RecordFormat.FromCode(code); return ""; }
        catch (RecordException e) { return e.Message; }
    }

    private static CharacterRecord? Read(string code)
    {
        try { return RecordFormat.FromCode(code); }
        catch (RecordException) { return null; }
    }

    /// <summary>Shows a person at once and waits for it if need be. False, and no change, when the code is none.</summary>
    public bool Wear(string code)
    {
        if (Read(code) is not { } record) return false;
        Show(record);
        return true;
    }

    /// <summary>Shows a person as soon as it is ready; what is seen until then stays.</summary>
    public bool WearSoon(string code)
    {
        if (Read(code) is not { } record) return false;
        ShowSoon(record);
        return true;
    }

    /// <summary>Hands values to every material, the way the look lights the world.</summary>
    public void Give(Godot.Collections.Dictionary values)
    {
        foreach (ShaderMaterial m in _materials.All)
            foreach ((Variant key, Variant value) in values) m.SetShaderParameter(key.AsStringName(), value);
    }

    /// <summary>Turns the eyes towards a direction in the world, as far as eyes go.</summary>
    public void LookAlong(Vector3 way)
    {
        Vector3 seen = (Skeleton.GlobalBasis * Skeleton.GetBoneGlobalPose(_body.Bone("head")).Basis).Inverse() * way.Normalized();
        // whoever looks far to the side turns the head, not the eyes
        float share = Mathf.SmoothStep(-0.2f, 0.5f, seen.Z);
        Life.Look = new N.Vector2(Mathf.Atan2(seen.X, Mathf.Max(seen.Z, 0.01f)), Mathf.Asin(Mathf.Clamp(seen.Y, -1, 1))) * share;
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
        if (OwnPose) Stand(_pose);
        if (FaceMoves) _face.Move(Skeleton, FixedTime >= 0 ? FixedTime : _clock);
    }

    private void Stand(Pose pose)
    {
        pose.Set(Motion, FixedTime >= 0 ? FixedTime : _clock);
        for (int i = 0; i < _body.Bones.Length; i++)
        {
            N.Quaternion q = pose.Local[i];
            Skeleton.SetBonePoseRotation(i, new Quaternion(q.X, q.Y, q.Z, q.W));
        }
        int pelvis = _body.Bone("pelvis");
        Skeleton.SetBonePosePosition(pelvis, Skeleton.GetBoneRest(pelvis).Origin + pose.PelvisShift.ToGodot());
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
