using System.Buffers.Binary;
using System.IO.Compression;
using System.Numerics;

/// <summary>An RGB picture with colours 0..1, saved as PNG.</summary>
internal sealed class Picture(int width, int height)
{
    private readonly Vector3[] _pixels = new Vector3[width * height];

    public int Width => width;
    public int Height => height;
    public ref Vector3 this[int x, int y] => ref _pixels[y * width + x];

    /// <summary>Averages blocks of factor x factor pixels.</summary>
    public Picture Shrink(int factor)
    {
        var small = new Picture(width / factor, height / factor);
        for (var y = 0; y < small.Height; y++)
            for (var x = 0; x < small.Width; x++)
            {
                var sum = Vector3.Zero;
                for (var i = 0; i < factor * factor; i++) sum += this[x * factor + i % factor, y * factor + i / factor];
                small[x, y] = sum / (factor * factor);
            }
        return small;
    }

    public void Dot(double x, double y, int radius, Vector3 colour)
    {
        for (var j = -radius; j <= radius; j++)
            for (var i = -radius; i <= radius; i++)
            {
                int px = (int)x + i, py = (int)y + j;
                if (i * i + j * j <= radius * radius && px >= 0 && py >= 0 && px < width && py < height) this[px, py] = colour;
            }
    }

    public void Save(string path)
    {
        using var file = File.Create(path);
        file.Write([0x89, (byte)'P', (byte)'N', (byte)'G', 0x0D, 0x0A, 0x1A, 0x0A]);
        var header = new byte[13];
        BinaryPrimitives.WriteInt32BigEndian(header, width);
        BinaryPrimitives.WriteInt32BigEndian(header.AsSpan(4), height);
        header[8] = 8; // bits per channel
        header[9] = 2; // RGB
        Chunk(file, "IHDR", header);
        using var data = new MemoryStream();
        using (var packed = new ZLibStream(data, CompressionLevel.Optimal, leaveOpen: true))
        {
            var row = new byte[1 + width * 3];
            for (var y = 0; y < height; y++)
            {
                for (var x = 0; x < width; x++)
                    for (var c = 0; c < 3; c++)
                        row[1 + x * 3 + c] = (byte)(Math.Clamp(this[x, y][c], 0, 1) * 255 + 0.5f);
                packed.Write(row);
            }
        }
        Chunk(file, "IDAT", data.ToArray());
        Chunk(file, "IEND", []);
    }

    private static void Chunk(Stream file, string name, byte[] data)
    {
        byte[] body = [.. System.Text.Encoding.ASCII.GetBytes(name), .. data];
        var number = new byte[4];
        BinaryPrimitives.WriteInt32BigEndian(number, data.Length);
        file.Write(number);
        file.Write(body);
        BinaryPrimitives.WriteUInt32BigEndian(number, Checksum(body));
        file.Write(number);
    }

    private static uint Checksum(byte[] data)
    {
        var crc = uint.MaxValue;
        foreach (var b in data)
        {
            crc ^= b;
            for (var i = 0; i < 8; i++) crc = (crc & 1) != 0 ? 0xEDB88320 ^ (crc >> 1) : crc >> 1;
        }
        return ~crc;
    }
}
