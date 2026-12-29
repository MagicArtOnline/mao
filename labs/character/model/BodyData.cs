using System.IO.Compression;
using System.Numerics;
using System.Runtime.InteropServices;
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

    public BodyData(byte[] file)
    {
        using var unpacked = new MemoryStream();
        using (var gzip = new GZipStream(new MemoryStream(file), CompressionMode.Decompress)) gzip.CopyTo(unpacked);
        byte[] raw = unpacked.ToArray();
        int headerSize = BitConverter.ToInt32(raw, 0);
        using JsonDocument document = JsonDocument.Parse(raw.AsMemory(4, headerSize));
        JsonElement header = document.RootElement;
        string format = header.GetProperty("format").GetString() ?? "";
        if (format != Format) throw new FormatException($"body data has format '{format}', this build reads '{Format}'");

        T[] Read<T>(string name) where T : struct
        {
            JsonElement section = header.GetProperty("sections").GetProperty(name);
            int count = section.GetProperty("count").GetInt32();
            int offset = 4 + headerSize + section.GetProperty("offset").GetInt32();
            return MemoryMarshal.Cast<byte, T>(raw.AsSpan(offset, count * Marshal.SizeOf<T>())).ToArray();
        }

        static Vector3[] Points(float[] v)
        {
            var result = new Vector3[v.Length / 3];
            for (int i = 0; i < result.Length; i++) result[i] = new Vector3(v[3 * i], v[3 * i + 1], v[3 * i + 2]);
            return result;
        }

        string[] Names(string name) => [.. header.GetProperty(name).EnumerateArray().Select(e => e.GetString()!)];
        int[] Ints(string name) => [.. Read<ushort>(name).Select(v => (int)v)];

        JsonElement counts = header.GetProperty("counts");
        Shapes = Names("shapes");
        for (int i = 0; i < Shapes.Length; i++) _shapeByName[Shapes[i]] = i;
        Bones = Names("bones");
        Joints = Names("joints");
        Parents = [.. header.GetProperty("parents").EnumerateArray().Select(e => e.GetInt32())];
        JointFirst = header.GetProperty("joint_first").GetInt32();
        StoredCount = counts.GetProperty("stored").GetInt32();
        ClothFirst = StoredCount;
        ClothCount = counts.GetProperty("cloth").GetInt32();
        SkirtFirst = ClothFirst + ClothCount;
        SkirtCount = counts.GetProperty("skirt").GetInt32();
        UnderwearFirst = SkirtFirst + SkirtCount;
        PointCount = UnderwearFirst + counts.GetProperty("underwear").GetInt32();
        SkinCount = counts.GetProperty("skin").GetInt32();
        _points = Points(Read<float>("points"));
        Reference = Points(Read<float>("reference"));
        BoneIndex = Read<byte>("bones");
        BoneWeight = [.. Read<ushort>("bone_weights").Select(v => v / 65535f)];
        Region = Read<byte>("region");
        Paint = Read<byte>("paint");
        float[] uv = Read<float>("lash_uv");
        LashUv = new Vector2[StoredCount];
        for (int i = 0; i < StoredCount; i++) LashUv[i] = new Vector2(uv[2 * i], uv[2 * i + 1]);
        SkinTriangles = Ints("skin_triangles");
        UnderwearTriangles = Ints("underwear_triangles");
        ClothQuads = Ints("cloth_quads");
        LashTriangles = Ints("lash_triangles");
        EyeLeft = Ints("eye_left");
        EyeRight = Ints("eye_right");
        (UpperLip, LowerLip) = (Nearest(new(0, 0.6608f, 0.1553f)), Nearest(new(0, 0.6601f, 0.1540f)));
        _opStart = Read<int>("op_start");
        _opIndex = Read<ushort>("op_index");
        _opWeight = Read<float>("op_weight");
        _shapeStart = Read<int>("shape_start");
        _shapeIndex = Read<ushort>("shape_index");
        byte[] low = Read<byte>("shape_low");
        sbyte[] high = Read<sbyte>("shape_high");
        _shapeDelta = new short[low.Length];
        for (int shape = 0; shape + 1 < _shapeStart.Length; shape++)
        {
            // stored as gaps between points, and as all x, then all y, then all z
            int first = _shapeStart[shape], rows = _shapeStart[shape + 1] - first, point = 0;
            for (int row = 0; row < rows; row++)
            {
                _shapeIndex[first + row] = (ushort)(point += _shapeIndex[first + row]);
                for (int axis = 0; axis < 3; axis++)
                {
                    int from = 3 * first + axis * rows + row;
                    _shapeDelta[3 * (first + row) + axis] = (short)(high[from] << 8 | low[from]);
                }
            }
        }
        _shapeScale = Read<float>("shape_scale");
    }

    private Lids? _lids;

    /// <summary>The edges of the eyelids.</summary>
    public Lids Lids => _lids ??= new Lids(this);

    /// <summary>The points on the middle of the two lips where they meet.</summary>
    public readonly int UpperLip, LowerLip;

    /// <summary>The skin point nearest to a place on the average body.</summary>
    public int Nearest(Vector3 home)
    {
        int best = 0;
        for (int i = 1; i < SkinCount; i++) if (Vector3.DistanceSquared(Reference[i], home) < Vector3.DistanceSquared(Reference[best], home)) best = i;
        return best;
    }

    public int Joint(string name) => JointFirst + Array.IndexOf(Joints, name);

    public int Bone(string name) => Array.IndexOf(Bones, name);

    /// <summary>How strongly a shape applies in each part of the body.</summary>
    public readonly record struct Weight(string Shape, float Torso, float Arms, float Legs, float Head)
    {
        public Weight(string shape, float everywhere) : this(shape, everywhere, everywhere, everywhere, everywhere) { }
    }

    /// <summary>All points of the body for the given shape weights, not yet standing on the ground.</summary>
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
