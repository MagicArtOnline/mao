using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>
/// The baked head (data/face.bin, format mao.lab.face/1): skin above the neck, the inside of the mouth, faces and expressions.
/// Every point is tied to the old, coarse head, which carries all body and face sliders. Numbers in triangles count from the
/// body's first point; all other point numbers here count from the head's first one.
/// </summary>
public sealed class FaceData
{
    public const string Format = "mao.lab.face/1";

    public readonly int First, PointCount, SkinCount, Modes;
    /// <summary>Where each point lies on the old average head: hair, paint and marks are placed there.</summary>
    public readonly Vector3[] Home;
    /// <summary>From there to its place on the new average head.</summary>
    public readonly Vector3[] Offset;
    /// <summary>What a point is: 0 skin, 1 gums and walls of the mouth, 2 teeth, 3 tongue.</summary>
    public readonly byte[] Kind;
    /// <summary>0 at the seam round the neck to 1 on the head.</summary>
    public readonly float[] Fade;
    public readonly byte[] Paint, BoneIndex;
    public readonly float[] BoneWeight;
    public readonly int[] ShareStart;
    public readonly ushort[] ShareIndex;
    public readonly float[] ShareWeight;
    /// <summary>The body's own skin below the seam; the head at three distances, and a light one to be seen
    /// close on people whose clothes and hair leave little room; and the whole skin, only for soft light.</summary>
    public readonly int[] BodyTriangles, Near, Light, Middle, Far, Full;
    /// <summary>Centre (x, y, z) and radius of the left and the right eyeball.</summary>
    public readonly Vector4[] Eyes;
    public readonly string[] Expressions;

    /// <summary>A line outwards over a lid: on the eye's edge, where lashes grow, and further out. Numbers count from First.</summary>
    public readonly record struct LidColumn(bool Left, bool Upper, int Edge, int Lash, int Out);
    public readonly LidColumn[] LidColumns;
    /// <summary>Per skin point three columns, and how far it goes along with each when a lid is moved.</summary>
    public readonly byte[] LidIndex;
    public readonly float[] LidShare;
    public readonly (int Upper, int Lower)[] LipPairs;
    /// <summary>Per skin point two pairs, and how far it goes along when the lips are closed; below 0 for the lower lip.</summary>
    public readonly byte[] LipIndex;
    public readonly float[] LipShare;

    private readonly float[] _fineScale, _smallScale, _eyeFaces;
    private readonly short[] _fine;
    private readonly sbyte[] _small;
    private readonly int[] _moveStart;
    private readonly ushort[] _movePoint;
    private readonly short[] _moveDelta;
    private readonly float _moveStep;

    public FaceData(byte[] file)
    {
        var baked = new BakedFile(file, Format, "face");
        var counts = baked.Header.GetProperty("counts");
        First = baked.Header.GetProperty("first").GetInt32();
        PointCount = counts.GetProperty("points").GetInt32();
        SkinCount = counts.GetProperty("skin").GetInt32();
        Modes = counts.GetProperty("faces").GetInt32();
        Home = baked.Points("home");
        Offset = baked.Points("offset");
        Kind = baked.Read<byte>("kind");
        Fade = Shares(baked.Read<byte>("fade"));
        Paint = baked.Read<byte>("paint");
        BoneIndex = baked.Read<byte>("bones");
        BoneWeight = [.. baked.Read<ushort>("bone_weights").Select(v => v / 65535f)];
        ShareStart = baked.Read<int>("share_start");
        ShareIndex = baked.Read<ushort>("share_index");
        ShareWeight = [.. baked.Read<ushort>("share_weight").Select(v => v / 65535f)];
        BodyTriangles = baked.Ints("body_triangles");
        (Near, Light, Middle, Far, Full) = (baked.Ints("triangles_near"), baked.Ints("triangles_light"), baked.Ints("triangles_middle"), baked.Ints("triangles_far"), [.. baked.Ints("triangles_full"), .. baked.Ints("triangles_inside")]);
        float[] eyes = baked.Read<float>("eyes");
        Eyes = [new(eyes[0], eyes[1], eyes[2], eyes[3]), new(eyes[4], eyes[5], eyes[6], eyes[7])];
        _eyeFaces = baked.Read<float>("eye_faces");
        _fineScale = baked.Read<float>("faces_fine_scale");
        _smallScale = baked.Read<float>("faces_small_scale");
        byte[] low = baked.Read<byte>("faces_fine_low");
        sbyte[] high = baked.Read<sbyte>("faces_fine_high");
        _fine = [.. low.Select((v, i) => (short)(high[i] << 8 | v))];
        _small = baked.Read<sbyte>("faces_small");
        Expressions = baked.Names("expressions");
        _moveStart = baked.Read<int>("move_start");
        (_movePoint, _moveDelta) = baked.Moves("move", _moveStart);
        _moveStep = (float)baked.Header.GetProperty("move_step").GetDouble();
        byte[] side = baked.Read<byte>("lid_side");
        int[] lid = baked.Ints("lid_points"), lip = baked.Ints("lip_points");
        LidColumns = [.. Enumerable.Range(0, side.Length / 2).Select(i => new LidColumn(side[2 * i] == 0, side[2 * i + 1] == 1, lid[3 * i], lid[3 * i + 1], lid[3 * i + 2]))];
        LidIndex = baked.Read<byte>("lid_index");
        LidShare = Shares(baked.Read<byte>("lid_share"));
        LipPairs = [.. Enumerable.Range(0, lip.Length / 2).Select(i => (lip[2 * i], lip[2 * i + 1]))];
        LipIndex = baked.Read<byte>("lip_index");
        LipShare = baked.Read<float>("lip_share");
    }

    private static float[] Shares(byte[] v) => [.. v.Select(b => b / 255f)];

    /// <summary>One face as moves away from the average one: a mix of the source's measured differences between people.</summary>
    public Vector3[] FaceOf(float[] mix, out Vector4[] eyes)
    {
        var sum = new float[3 * PointCount];
        for (int m = 0; m < mix.Length; m++)
        {
            int fine = _fineScale.Length;
            float share = mix[m] * (m < fine ? _fineScale[m] : _smallScale[m - fine]);
            int from = 3 * PointCount * (m < fine ? m : m - fine);
            if (m < fine) for (int i = 0; i < sum.Length; i++) sum[i] += share * _fine[from + i];
            else for (int i = 0; i < sum.Length; i++) sum[i] += share * _small[from + i];
        }
        eyes = new Vector4[2];
        for (int m = 0; m < mix.Length; m++)
            for (int e = 0; e < 2; e++)
                eyes[e] += mix[m] * new Vector4(_eyeFaces[8 * m + 4 * e], _eyeFaces[8 * m + 4 * e + 1], _eyeFaces[8 * m + 4 * e + 2], _eyeFaces[8 * m + 4 * e + 3]);
        return [.. Enumerable.Range(0, PointCount).Select(i => new Vector3(sum[i], sum[PointCount + i], sum[2 * PointCount + i]))];
    }

    /// <summary>The moves of one expression at its full strength, point by point.</summary>
    public IEnumerable<(int Point, Vector3 Move)> Moves(int expression)
    {
        for (int row = _moveStart[expression]; row < _moveStart[expression + 1]; row++)
            yield return (_movePoint[row], new Vector3(_moveDelta[3 * row], _moveDelta[3 * row + 1], _moveDelta[3 * row + 2]) * _moveStep);
    }

    /// <summary>What a skin point gets of numbers given per lid column; 1 away from the lids.</summary>
    public float AlongLids(int point, float[] columns)
    {
        float sum = 1;
        for (int k = 3 * point; k < 3 * point + 3; k++) sum += LidShare[k] * (columns[LidIndex[k]] - 1);
        return sum;
    }

    private readonly Dictionary<string, Vector3[]> _whole = [];

    /// <summary>An expression by its source name, as moves of all points.</summary>
    public Vector3[] Expression(string name)
    {
        lock (_whole)
        {
            if (_whole.TryGetValue(name, out Vector3[]? known)) return known;
            var all = new Vector3[PointCount];
            int index = Array.IndexOf(Expressions, name);
            if (index < 0) throw new ArgumentException($"no expression '{name}'");
            foreach ((int p, Vector3 move) in Moves(index)) all[p] = move;
            return _whole[name] = all;
        }
    }
}
