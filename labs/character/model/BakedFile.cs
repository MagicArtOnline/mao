using System.IO.Compression;
using System.Numerics;
using System.Runtime.InteropServices;
using System.Text.Json;

namespace MAO.CharacterLab.Model;

/// <summary>A packed file from tools/: a size, a JSON header with named sections, and their numbers.</summary>
public sealed class BakedFile
{
    public readonly JsonElement Header;
    private readonly byte[] _raw;
    private readonly int _start;

    public BakedFile(byte[] file, string format, string what)
    {
        using var unpacked = new MemoryStream();
        using (var gzip = new GZipStream(new MemoryStream(file), CompressionMode.Decompress)) gzip.CopyTo(unpacked);
        _raw = unpacked.ToArray();
        int size = BitConverter.ToInt32(_raw, 0);
        using JsonDocument document = JsonDocument.Parse(_raw.AsMemory(4, size));
        Header = document.RootElement.Clone();
        _start = 4 + size;
        string has = Header.GetProperty("format").GetString() ?? "";
        if (has != format) throw new FormatException($"{what} data has format '{has}', this build reads '{format}'");
    }

    public T[] Read<T>(string name) where T : struct
    {
        JsonElement section = Header.GetProperty("sections").GetProperty(name);
        int count = section.GetProperty("count").GetInt32();
        return MemoryMarshal.Cast<byte, T>(_raw.AsSpan(_start + section.GetProperty("offset").GetInt32(), count * Marshal.SizeOf<T>())).ToArray();
    }

    public Vector3[] Points(string name)
    {
        float[] v = Read<float>(name);
        var result = new Vector3[v.Length / 3];
        for (int i = 0; i < result.Length; i++) result[i] = new Vector3(v[3 * i], v[3 * i + 1], v[3 * i + 2]);
        return result;
    }

    public string[] Names(string name) => [.. Header.GetProperty(name).EnumerateArray().Select(e => e.GetString()!)];

    public int[] Ints(string name) => [.. Read<ushort>(name).Select(v => (int)v)];

    /// <summary>
    /// Moves of some points for many shapes, stored small: gaps between the points' numbers, and all x, then all y, then all z,
    /// low and high halves apart. Returned per row: the point, and three whole numbers.
    /// </summary>
    public (ushort[] Point, short[] Delta) Moves(string prefix, int[] start)
    {
        ushort[] point = Read<ushort>(prefix + "_index");
        byte[] low = Read<byte>(prefix + "_low");
        sbyte[] high = Read<sbyte>(prefix + "_high");
        var delta = new short[low.Length];
        for (int shape = 0; shape + 1 < start.Length; shape++)
        {
            int first = start[shape], rows = start[shape + 1] - first, at = 0;
            for (int row = 0; row < rows; row++)
            {
                point[first + row] = (ushort)(at += point[first + row]);
                for (int axis = 0; axis < 3; axis++)
                {
                    int from = 3 * first + axis * rows + row;
                    delta[3 * (first + row) + axis] = (short)(high[from] << 8 | low[from]);
                }
            }
        }
        return (point, delta);
    }
}
