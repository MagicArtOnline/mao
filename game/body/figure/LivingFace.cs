using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Godot;
using MAO.Character;
using N = System.Numerics;

namespace MAO.WorldLab.Figure;

/// <summary>Hands the moving face to the materials: once the moves of all muscle groups, then for every picture which of them work.</summary>
public sealed class LivingFace
{
    /// <summary>Points in one row of the pictures (FACE_WIDE in shaders/face.gdshaderinc).</summary>
    private const int Wide = 2048;

    private readonly BodyData _body;
    private readonly Materials _materials;
    private readonly bool[] _isBlink;
    private N.Vector4[] _eyes = [];
    private Vector3 _head;
    private LidEdges? _edges;
    private readonly Wrinkles _wrinkles;
    public readonly FaceLife Life;

    public LivingFace(BodyData body, Materials materials)
    {
        (_body, _materials) = (body, materials);
        Life = new FaceLife(body.Face);
        _wrinkles = new Wrinkles(body.Face.Expressions);
        _isBlink = [.. body.Face.Expressions.Select(e => e.StartsWith("eyeBlink"))];
        Read(body.Face);
        (ImageTexture moves, ImageTexture turns) = Pictures(body.Face);
        foreach (ShaderMaterial m in new[] { materials.Skin, materials.Hair })
        {
            m.SetShaderParameter("face_moves", moves);
            m.SetShaderParameter("face_turns", turns);
            m.SetShaderParameter("face_rows", Rows(body.Face));
        }
    }

    private static int Rows(FaceData face) => (face.PointCount + Wide - 1) / Wide;

    private static (ImageTexture, ImageTexture)? _made;

    /// <summary>Makes the shared pictures ahead of time, on any thread.</summary>
    public static void Read(FaceData face)
    {
        lock (Making) Pictures(face);
    }

    private static readonly object Making = new();

    /// <summary>All characters share the two pictures.</summary>
    private static (ImageTexture Moves, ImageTexture Turns) Pictures(FaceData face)
    {
        if (_made is { } known) return known;
        int rows = Rows(face), count = face.Expressions.Length;
        var moves = new Half[Wide * rows * count * 4];
        var turns = new byte[Wide * rows * count * 4];
        N.Vector3[] rest = [.. face.Home.Zip(face.Offset, (h, o) => h + o)];
        int[] triangles = [.. face.Full.Select(p => p - face.First)];
        // the ring that belongs to the body does not move
        triangles = [.. triangles.Chunk(3).Where(t => t.All(p => p >= 0)).SelectMany(t => t)];
        N.Vector3[] straight = MeshPart.Normals(rest.Length, i => rest[i], triangles);
        Parallel.For(0, count, e =>
        {
            N.Vector3[] move = face.Expression(face.Expressions[e]), turned = MeshPart.Normals(rest.Length, i => rest[i] + move[i], triangles);
            for (int i = 0; i < rest.Length; i++)
            {
                int at = 4 * (e * rows * Wide + i);
                N.Vector3 turn = move[i] == default ? default : turned[i] - straight[i];
                for (int k = 0; k < 3; k++)
                {
                    moves[at + k] = (Half)move[i][k];
                    turns[at + k] = (byte)Math.Clamp(MathF.Round(127 + 63.5f * turn[k]), 0, 255);
                }
            }
        });
        byte[] raw = System.Runtime.InteropServices.MemoryMarshal.AsBytes(moves.AsSpan()).ToArray();
        _made = (ImageTexture.CreateFromImage(Image.CreateFromData(Wide, rows * count, false, Image.Format.Rgbah, raw)),
            ImageTexture.CreateFromImage(Image.CreateFromData(Wide, rows * count, false, Image.Format.Rgba8, turns)));
        return _made.Value;
    }

    /// <summary>A new person: where its eyes and lids are at rest.</summary>
    public void Set(ShapedBody shaped)
    {
        _eyes = shaped.Eyes;
        _head = shaped.Points[_body.Joint("head")].ToGodot();
        _edges = new LidEdges(_body, shaped);
        var balls = new Vector4[] { Ball(0), Ball(1) };
        foreach (ShaderMaterial m in new[] { _materials.Skin, _materials.Hair }) m.SetShaderParameter("eye_ball", balls);
        Vector4 Ball(int e) => new(_eyes[e].X, _eyes[e].Y, _eyes[e].Z, _eyes[e].W);
    }

    public void Move(Skeleton3D skeleton, float time)
    {
        if (_edges is null) return;
        Life.Set(time);
        Quaternion[] eyes = [Turn(Life.LeftEye), Turn(Life.RightEye)];
        skeleton.SetBonePoseRotation(skeleton.FindBone(BodyMeshes.ExtraBones[BodyMeshes.EyeLeftBone]), eyes[0]);
        skeleton.SetBonePoseRotation(skeleton.FindBone(BodyMeshes.ExtraBones[BodyMeshes.EyeRightBone]), eyes[1]);
        Transform3D head = skeleton.GetBoneGlobalPose(_body.Bone("head")) * new Transform3D(Basis.Identity, -_head);
        Vector3[] front = [.. eyes.Select(q => q * Vector3.Back)];

        var acts = new Vector4[FaceLife.Most];
        int count = 0;
        foreach (int e in Enumerable.Range(0, Life.Weights.Length).Where(e => Life.Weights[e] > 0.004f).OrderByDescending(e => Life.Weights[e]).Take(FaceLife.Most))
            acts[count++] = new Vector4(e, Life.Weights[e], _isBlink[e] ? 1 : 0, 0);
        foreach (ShaderMaterial m in new[] { _materials.Skin, _materials.Hair })
        {
            m.SetShaderParameter("face_acts", acts);
            m.SetShaderParameter("face_act_count", count);
            m.SetShaderParameter("head_now", new Projection(head));
            m.SetShaderParameter("head_back", new Projection(head.AffineInverse()));
            m.SetShaderParameter("eye_front", front);
        }
        (N.Vector4 left, N.Vector4 right, N.Vector2 nose) = _wrinkles.Of(Life.Weights);
        _materials.Skin.SetShaderParameter("lines_left", left.ToGodot());
        _materials.Skin.SetShaderParameter("lines_right", right.ToGodot());
        _materials.Skin.SetShaderParameter("lines_nose", new Vector2(nose.X, nose.Y));
        _materials.Eyes.SetShaderParameter("lid_edges", _edges.At(Life.Weights, Plain(front[0]), Plain(front[1])).Select(v => new Vector4(v.X, v.Y, v.Z, v.W)).ToArray());
        _materials.Eyes.SetShaderParameter("eye_in_head", Turns(q => new Basis(q)));
        _materials.Eyes.SetShaderParameter("eye_now", Turns(q => head.Basis * new Basis(q)));

        Godot.Collections.Array Turns(Func<Quaternion, Basis> of) => [new Projection(new Transform3D(of(eyes[0]), Vector3.Zero)), new Projection(new Transform3D(of(eyes[1]), Vector3.Zero))];
        static N.Vector3 Plain(Vector3 v) => new(v.X, v.Y, v.Z);
    }

    private static Quaternion Turn(N.Vector2 look) => new Quaternion(Vector3.Up, look.X) * new Quaternion(Vector3.Right, -look.Y);
}
