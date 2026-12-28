using System.Buffers.Binary;
using System.IO.Compression;

readonly record struct Ink(byte R, byte G, byte B)
{
    public static Ink Hex(int rgb) => new((byte)(rgb >> 16), (byte)(rgb >> 8), (byte)rgb);
    public static Ink Mix(Ink a, Ink b, double t)
    {
        byte Part(byte x, byte y) => (byte)Math.Round(x + (y - x) * Math.Clamp(t, 0, 1));
        return new(Part(a.R, b.R), Part(a.G, b.G), Part(a.B, b.B));
    }
}

/// <summary>A picture drawn in code: soft-edged dots and lines, small block letters, and a PNG writer. No library and no font file.</summary>
sealed class Picture
{
    private readonly Ink[] _pixels;
    public int Width { get; }
    public int Height { get; }

    public Picture(int width, int height, Ink background)
    {
        (Width, Height) = (width, height);
        _pixels = new Ink[width * height];
        Array.Fill(_pixels, background);
    }

    public void Set(int x, int y, Ink ink) => Blend(x, y, ink, 1);

    public void Box(double x0, double y0, double x1, double y1, Ink ink)
    {
        for (var y = (int)y0; y < y1; y++) for (var x = (int)x0; x < x1; x++) Set(x, y, ink);
    }

    public void Dot(double cx, double cy, double radius, Ink ink)
    {
        for (var y = (int)(cy - radius - 1); y <= cy + radius + 1; y++)
            for (var x = (int)(cx - radius - 1); x <= cx + radius + 1; x++)
                Blend(x, y, ink, radius + 0.5 - Math.Sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy)));
    }

    /// <summary>A dot with a light rim, so that touching dots stay apart.</summary>
    public void RimmedDot(double x, double y, double radius, Ink ink, Ink rim) { Dot(x, y, radius + 1.5, rim); Dot(x, y, radius, ink); }

    public void Ring(double cx, double cy, double radius, double width, Ink ink)
    {
        for (var y = (int)(cy - radius - width); y <= cy + radius + width; y++)
            for (var x = (int)(cx - radius - width); x <= cx + radius + width; x++)
                Blend(x, y, ink, width / 2 + 0.5 - Math.Abs(Math.Sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy)) - radius));
    }

    public void Line(double x0, double y0, double x1, double y1, double width, Ink ink)
    {
        double dx = x1 - x0, dy = y1 - y0, length2 = Math.Max(1e-9, dx * dx + dy * dy);
        for (var y = (int)(Math.Min(y0, y1) - width - 1); y <= Math.Max(y0, y1) + width + 1; y++)
            for (var x = (int)(Math.Min(x0, x1) - width - 1); x <= Math.Max(x0, x1) + width + 1; x++)
            {
                var t = Math.Clamp(((x - x0) * dx + (y - y0) * dy) / length2, 0, 1);
                double ex = x - x0 - t * dx, ey = y - y0 - t * dy;
                Blend(x, y, ink, width / 2 + 0.5 - Math.Sqrt(ex * ex + ey * ey));
            }
    }

    /// <summary>Block capitals, 3 by 5 dots each. Unknown characters stay blank.</summary>
    public void Text(double x, double y, string text, Ink ink, int size = 3)
    {
        foreach (var letter in text.ToUpperInvariant())
        {
            if (Letters.TryGetValue(letter, out var rows))
                for (var i = 0; i < 15; i++)
                    if (rows[i] == '#') Box(x + i % 3 * size, y + i / 3 * size, x + (i % 3 + 1) * size, y + (i / 3 + 1) * size, ink);
            x += 4 * size;
        }
    }

    public void Save(string path)
    {
        using var file = File.Create(path);
        file.Write([137, 80, 78, 71, 13, 10, 26, 10]);
        var header = new byte[13];
        BinaryPrimitives.WriteInt32BigEndian(header, Width);
        BinaryPrimitives.WriteInt32BigEndian(header.AsSpan(4), Height);
        header[8] = 8; // bits per channel
        header[9] = 2; // plain RGB
        Chunk(file, "IHDR", header);
        using var packed = new MemoryStream();
        using (var zip = new ZLibStream(packed, CompressionLevel.SmallestSize, leaveOpen: true))
            for (var y = 0; y < Height; y++)
            {
                zip.WriteByte(0); // row stored without a filter
                for (var x = 0; x < Width; x++) { var p = _pixels[y * Width + x]; zip.Write([p.R, p.G, p.B]); }
            }
        Chunk(file, "IDAT", packed.ToArray());
        Chunk(file, "IEND", []);
    }

    private void Blend(int x, int y, Ink ink, double cover)
    {
        if (cover <= 0 || x < 0 || y < 0 || x >= Width || y >= Height) return;
        _pixels[y * Width + x] = Ink.Mix(_pixels[y * Width + x], ink, cover);
    }

    private static void Chunk(Stream file, string name, byte[] data)
    {
        var body = new byte[data.Length + 4];
        for (var i = 0; i < 4; i++) body[i] = (byte)name[i];
        data.CopyTo(body, 4);
        var number = new byte[4];
        BinaryPrimitives.WriteInt32BigEndian(number, data.Length);
        file.Write(number);
        file.Write(body);
        var crc = 0xFFFFFFFFu;
        foreach (var b in body)
        {
            crc ^= b;
            for (var i = 0; i < 8; i++) crc = (crc >> 1) ^ ((crc & 1) * 0xEDB88320u);
        }
        BinaryPrimitives.WriteUInt32BigEndian(number, ~crc);
        file.Write(number);
    }

    private static readonly Dictionary<char, string> Letters = new()
    {
        ['A'] = ".#.#.#####.##.#", ['B'] = "##.#.###.#.###.", ['C'] = ".###..#..#...##", ['D'] = "##.#.##.##.###.", ['E'] = "####..##.#..###",
        ['F'] = "####..##.#..#..", ['G'] = ".###..#.##.#.##", ['H'] = "#.##.#####.##.#", ['I'] = "###.#..#..#.###", ['J'] = "..#..#..##.#.#.",
        ['K'] = "#.##.###.#.##.#", ['L'] = "#..#..#..#..###", ['M'] = "#.########.##.#", ['N'] = "##.#.##.##.##.#", ['O'] = ".#.#.##.##.#.#.",
        ['P'] = "##.#.###.#..#..", ['Q'] = ".#.#.##.###..##", ['R'] = "##.#.###.#.##.#", ['S'] = ".###...#...###.", ['T'] = "###.#..#..#..#.",
        ['U'] = "#.##.##.##.####", ['V'] = "#.##.##.##.#.#.", ['W'] = "#.##.########.#", ['X'] = "#.##.#.#.#.##.#", ['Y'] = "#.##.#.#..#..#.",
        ['Z'] = "###..#.#.#..###", ['0'] = "####.##.##.####", ['1'] = ".#.##..#..#.###", ['2'] = "##...#.#.#..###", ['3'] = "##...#.#...###.",
        ['4'] = "#.##.####..#..#", ['5'] = "####..##...###.", ['6'] = ".###..####.####", ['7'] = "###..#.#..#..#.", ['8'] = "####.#####.####",
        ['9'] = "####.####..###.", ['.'] = ".............#.", [','] = "..........#.#..", [':'] = "....#.....#....", ['-'] = "......###......",
        ['%'] = "#.#..#.#.#..#.#", ['/'] = "..#..#.#.#..#..", ['+'] = "....#.###.#...."
    };
}
