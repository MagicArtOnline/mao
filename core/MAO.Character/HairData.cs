using System.IO.Compression;
using System.Numerics;
using System.Runtime.InteropServices;
using System.Text.Json;

namespace MAO.Character;

/// <summary>How a strip is laid out across its line of points.</summary>
public enum StripShape { Flat, Arch, Tube }

/// <summary>What the length slider does to a strip: nothing, shorten it, carry it along with the shortened end of the leaders, or both shorten it and lead.</summary>
public enum StripCut { Stays, Shortens, Rides, Leads }

/// <summary>
/// All hair made by tools/character/blender/hair.py (data/hair.bin, format mao.lab.hair/1): strips on the average head, as lines of
/// points. Nothing here depends on how the body's surface is divided; HairFit lays the strips on a shaped head.
/// </summary>
public sealed class HairData
{
    public const string Format = "mao.lab.hair/1";

    public readonly record struct Tile(string Name, Vector2 From, Vector2 To);

    /// <summary>One strip: Count points from First on. Rank 0 is what remains longest when hair is simplified.</summary>
    public readonly record struct Strip(int Tile, StripShape Shape, float Seed, int Rank, int First, int Count, StripCut Cut);

    public readonly record struct Point(Vector3 At, Vector3 Side, float Light, float Width);

    /// <summary>Swell: the length slider lifts the whole shape instead of cutting strips. Cover: how much hair colour the scalp itself shows.</summary>
    public sealed record Style(string Group, string Name, bool Swell, float Cover, Strip[] Strips, Point[] Points);

    public readonly Tile[] Tiles;
    public readonly IReadOnlyList<Style> Styles;

    [StructLayout(LayoutKind.Sequential, Pack = 1)]
    private struct StripRow { public byte Tile, Shape, Seed, Rank, Count, Cut; }

    [StructLayout(LayoutKind.Sequential, Pack = 1)]
    private struct PointRow { public short X, Y, Z; public sbyte Sx, Sy, Sz; public byte Light; public ushort Width; }

    public HairData(byte[] file)
    {
        using var unpacked = new MemoryStream();
        using (var gzip = new GZipStream(new MemoryStream(file), CompressionMode.Decompress)) gzip.CopyTo(unpacked);
        byte[] raw = unpacked.ToArray();
        int start = 4 + BitConverter.ToInt32(raw, 0);
        using JsonDocument document = JsonDocument.Parse(raw.AsMemory(4, start - 4));
        JsonElement header = document.RootElement;
        string format = header.GetProperty("format").GetString() ?? "";
        if (format != Format) throw new FormatException($"hair data has format '{format}', this build reads '{Format}'");
        float step = header.GetProperty("step").GetSingle();
        Tiles = [.. header.GetProperty("tiles").EnumerateArray().Select(t => new Tile(t[0].GetString()!, new(t[1].GetSingle(), t[2].GetSingle()), new(t[3].GetSingle(), t[4].GetSingle())))];
        Styles = [.. header.GetProperty("styles").EnumerateArray().Select(Read)];

        Style Read(JsonElement e)
        {
            int at = start + e.GetProperty("offset").GetInt32(), n = e.GetProperty("strips").GetInt32(), size = Marshal.SizeOf<StripRow>(), first = 0;
            var strips = new Strip[n];
            ReadOnlySpan<StripRow> rows = MemoryMarshal.Cast<byte, StripRow>(raw.AsSpan(at, n * size));
            for (int i = 0; i < n; i++)
            {
                strips[i] = new(rows[i].Tile, (StripShape)rows[i].Shape, rows[i].Seed / 255f, rows[i].Rank, first, rows[i].Count, (StripCut)rows[i].Cut);
                first += rows[i].Count;
            }
            var points = new Point[first];
            ReadOnlySpan<PointRow> places = MemoryMarshal.Cast<byte, PointRow>(raw.AsSpan(at + n * size, first * Marshal.SizeOf<PointRow>()));
            for (int i = 0; i < first; i++)
            {
                PointRow p = places[i];
                points[i] = new(new Vector3(p.X, p.Y, p.Z) * step, Vector3.Normalize(new Vector3(p.Sx, p.Sy, p.Sz)), p.Light / 255f, p.Width * 1e-5f);
            }
            return new(e.GetProperty("group").GetString()!, e.GetProperty("name").GetString()!, e.GetProperty("swell").GetBoolean(), e.GetProperty("cover").GetSingle(), strips, points);
        }
    }

    public Style? Find(string group, string name) => Styles.FirstOrDefault(s => s.Group == group && s.Name == name);
}
