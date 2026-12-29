using System.Numerics;
using System.Text.Json;

namespace MAO.CharacterLab.Model;

/// <summary>
/// The baked body (data/body.bin, format mao.lab.body/2): one topology, its skeleton and every shape. Read once, shared
/// by all characters. "Stored" points carry shape deltas; "finer" points (cloth surface, skirt, underwear) are fixed
/// mixes of stored points, so every shape carries over to them. Lengths are metres.
/// </summary>
public sealed class BodyData
{
    public const string Format = "mao.lab.body/2";

    public readonly string[] Shapes, Bones, Joints;
    public readonly int[] Parents;
    public readonly int StoredCount, ClothFirst, ClothCount, SkirtFirst, SkirtCount, UnderwearFirst, SkinCount, PointCount, JointFirst;
    /// <summary>The average body, before any choice. Garments, hair and marks are placed on it, so they follow every shape.</summary>
    public readonly Vector3[] Reference;
    public readonly byte[] BoneIndex, Region, Paint;
    public readonly float[] BoneWeight;
    public readonly Vector2[] LashUv;
    public readonly int[] SkinTriangles, UnderwearTriangles, ClothQuads, LashTriangles, EyeLeft, EyeRight;

    private readonly Vector3[] _points;
    private readonly int[] _opStart, _shapeStart;
    private readonly ushort[] _opIndex, _shapeIndex;
    private readonly float[] _opWeight, _shapeScale;
    private readonly short[] _shapeDelta;
    private readonly Dictionary<string, int> _shapeByName = [];

    /// <summary>The new head, whose points follow after the body's own from FaceFirst on. The old head stays below it as an unseen carrier.</summary>
    public readonly FaceData Face;
    public readonly int FaceFirst;
    /// <summary>The points that are drawn as skin, in order.</summary>
    public readonly int[] SkinPoints;

    public BodyData(byte[] file, byte[] face)
    {
        var baked = new BakedFile(file, Format, "body");
        JsonElement counts = baked.Header.GetProperty("counts");
        Shapes = baked.Names("shapes");
        for (int i = 0; i < Shapes.Length; i++) _shapeByName[Shapes[i]] = i;
        Bones = baked.Names("bones");
        Joints = baked.Names("joints");
        Parents = [.. baked.Header.GetProperty("parents").EnumerateArray().Select(e => e.GetInt32())];
        JointFirst = baked.Header.GetProperty("joint_first").GetInt32();
        StoredCount = counts.GetProperty("stored").GetInt32();
        ClothFirst = StoredCount;
        ClothCount = counts.GetProperty("cloth").GetInt32();
        SkirtFirst = ClothFirst + ClothCount;
        SkirtCount = counts.GetProperty("skirt").GetInt32();
        UnderwearFirst = SkirtFirst + SkirtCount;
        PointCount = UnderwearFirst + counts.GetProperty("underwear").GetInt32();
        SkinCount = counts.GetProperty("skin").GetInt32();
        _points = baked.Points("points");
        Reference = baked.Points("reference");
        BoneIndex = baked.Read<byte>("bones");
        BoneWeight = [.. baked.Read<ushort>("bone_weights").Select(v => v / 65535f)];
        Region = baked.Read<byte>("region");
        Paint = baked.Read<byte>("paint");
        float[] uv = baked.Read<float>("lash_uv");
        LashUv = new Vector2[StoredCount];
        for (int i = 0; i < StoredCount; i++) LashUv[i] = new Vector2(uv[2 * i], uv[2 * i + 1]);
        SkinTriangles = baked.Ints("skin_triangles");
        UnderwearTriangles = baked.Ints("underwear_triangles");
        ClothQuads = baked.Ints("cloth_quads");
        LashTriangles = baked.Ints("lash_triangles");
        EyeLeft = baked.Ints("eye_left");
        EyeRight = baked.Ints("eye_right");
        _opStart = baked.Read<int>("op_start");
        _opIndex = baked.Read<ushort>("op_index");
        _opWeight = baked.Read<float>("op_weight");
        _shapeStart = baked.Read<int>("shape_start");
        (_shapeIndex, _shapeDelta) = baked.Moves("shape", _shapeStart);
        _shapeScale = baked.Read<float>("shape_scale");
        Face = new FaceData(face);
        FaceFirst = PointCount;
        if (Face.First != FaceFirst) throw new FormatException("face data belongs to another body");
        Reference = [.. Reference, .. Face.Home];
        BoneIndex = [.. Filled(BoneIndex, 4 * PointCount), .. Face.BoneIndex];
        BoneWeight = [.. Filled(BoneWeight, 4 * PointCount), .. Face.BoneWeight];
        Paint = [.. Filled(Paint, 4 * PointCount), .. Face.Paint];
        Region = [.. Filled(Region, 3 * PointCount), .. Enumerable.Range(0, 3 * Face.PointCount).Select(i => (byte)(i % 3 == 2 ? 255 : 0))];
        SkinTriangles = [.. Face.BodyTriangles, .. Face.Near];
        SkinPoints = [.. SkinTriangles.Distinct().Order()];
    }

    /// <summary>The older lists stop where their points have no such value.</summary>
    private static T[] Filled<T>(T[] list, int count) => [.. list, .. new T[count - list.Length]];

    private Lids? _lids;

    /// <summary>The edges of the eyelids.</summary>
    public Lids Lids => _lids ??= new Lids(this);

    public int Joint(string name) => JointFirst + Array.IndexOf(Joints, name);

    public int Bone(string name) => Array.IndexOf(Bones, name);

    /// <summary>How strongly a shape applies in each part of the body.</summary>
    public readonly record struct Weight(string Shape, float Torso, float Arms, float Legs, float Head)
    {
        public Weight(string shape, float everywhere) : this(shape, everywhere, everywhere, everywhere, everywhere) { }
    }

    /// <summary>All points of the body, without the new head, for the given shape weights, not yet standing on the ground.</summary>
    public Vector3[] Shape(IEnumerable<Weight> weights)
    {
        var at = new Vector3[PointCount];
        _points.CopyTo(at, 0);
        int skull = Joint("head");
        Vector3 carried = default;
        foreach (Weight w in weights)
        {
            if (w.Torso == 0 && w.Arms == 0 && w.Legs == 0 && w.Head == 0) continue;
            int shape = _shapeByName[w.Shape];
            float scale = _shapeScale[shape];
            bool even = w.Torso == w.Arms && w.Torso == w.Legs && w.Torso == w.Head;
            for (int row = _shapeStart[shape]; row < _shapeStart[shape + 1]; row++)
            {
                int p = _shapeIndex[row];
                float amount = w.Torso;
                if (!even)
                {
                    float arm = Region[3 * p] / 255f, leg = Region[3 * p + 1] / 255f, head = Region[3 * p + 2] / 255f;
                    amount = w.Torso * Math.Max(0, 1 - arm - leg - head) + w.Arms * arm + w.Legs * leg + w.Head * head;
                }
                amount *= scale;
                // a face may change the head but not where it sits on the neck
                if (p == skull) carried += new Vector3(_shapeDelta[3 * row], _shapeDelta[3 * row + 1], _shapeDelta[3 * row + 2]) * ((w.Head - w.Torso) * scale);
                at[p] += new Vector3(_shapeDelta[3 * row] * amount, _shapeDelta[3 * row + 1] * amount, _shapeDelta[3 * row + 2] * amount);
            }
        }
        for (int p = 0; p < StoredCount; p++) at[p] -= carried * (Region[3 * p + 2] / 255f);
        for (int i = 0; i + 1 < _opStart.Length; i++)
        {
            Vector3 sum = default;
            for (int k = _opStart[i]; k < _opStart[i + 1]; k++) sum += at[_opIndex[k]] * _opWeight[k];
            at[StoredCount + i] = sum;
        }
        return at;
    }
}
