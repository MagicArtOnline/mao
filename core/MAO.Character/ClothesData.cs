using System.Numerics;
using System.Text;

namespace MAO.Character;

/// <summary>The parts of a garment that are treated in their own way (TAGS in tools/character/dressing/bake.py).</summary>
public static class ClothPart
{
    public const byte Plain = 0, Sole = 1, Cord = 2, Band = 3, FrontLeft = 4, FrontRight = 5, Hood = 6;
}

/// <summary>One garment as it was sewn and draped on the dress forms (tools/dressing).</summary>
public sealed class GarmentData
{
    public required string Name { get; init; }
    /// <summary>Side of the square its pieces lie on, in metres. Its picture shows the same square.</summary>
    public required float Sheet { get; init; }
    /// <summary>Points sewn together have the same number.</summary>
    public required ushort[] Whole { get; init; }
    /// <summary>What each point belongs to, one of <see cref="ClothPart"/>.</summary>
    public required byte[] Part { get; init; }
    /// <summary>Place on the average body, and on the sheet in metres.</summary>
    public required Vector3[] Home { get; init; }
    public required Vector2[] Sheeted { get; init; }
    /// <summary>Metres to the nearest open edge and to the nearest seam.</summary>
    public required float[] Edge { get; init; }
    public required float[] Seam { get; init; }
    public required Bind[] Bind { get; init; }
    /// <summary>For every point <see cref="ClothesData.Holds"/> places of the body's cloth surface it goes with, and their shares.</summary>
    public required ushort[] Hold { get; init; }
    public required float[] Share { get; init; }
    /// <summary>For every dress form, how far each point lies from the average of its places.</summary>
    public required Vector3[][] Off { get; init; }
    public required ushort[] Triangles { get; init; }
}

/// <summary>Reads data/clothes.bin.</summary>
public sealed class ClothesData
{
    public const int Holds = 8;

    public IReadOnlyList<GarmentData> Garments { get; }

    public GarmentData this[string name] => Garments.First(g => g.Name == name);

    public int IndexOf(string name) => Garments.ToList().FindIndex(g => g.Name == name);

    public ClothesData(byte[] file)
    {
        using var reader = new BinaryReader(new MemoryStream(file), Encoding.UTF8);
        if (Encoding.ASCII.GetString(reader.ReadBytes(4)) != "MCLO" || reader.ReadInt32() != 1) throw new InvalidDataException("data/clothes.bin is not a file this version can read");
        int count = reader.ReadInt32(), forms = reader.ReadInt32(), holds = reader.ReadInt32();
        if (forms != DressForms.All.Count || holds != Holds) throw new InvalidDataException("data/clothes.bin was made for other dress forms; run tools/dressing again");
        Garments = [.. Enumerable.Range(0, count).Select(_ => Read(reader, forms))];
    }

    private static GarmentData Read(BinaryReader r, int forms)
    {
        string name = Encoding.UTF8.GetString(r.ReadBytes(r.ReadByte()));
        int n = r.ReadInt32(), triangles = r.ReadInt32();
        float sheet = r.ReadSingle();
        T[] Many<T>(int count, Func<T> one) => [.. Enumerable.Range(0, count).Select(_ => one())];
        Vector3 Place() => new Vector3(r.ReadInt16(), r.ReadInt16(), r.ReadInt16()) / 20000f;
        ushort[] whole = Many(n, r.ReadUInt16);
        byte[] part = r.ReadBytes(n);
        Vector3[] home = Many(n, Place);
        Vector2[] sheeted = Many(n, () => new Vector2(r.ReadUInt16(), r.ReadUInt16()) * (sheet / 65535f));
        ushort[] far = Many(2 * n, r.ReadUInt16);
        byte[] bone = r.ReadBytes(4 * n), weight = r.ReadBytes(4 * n);
        ushort[] hold = Many(Holds * n, r.ReadUInt16);
        float[] share = Many(Holds * n, () => r.ReadUInt16() / 65535f);
        return new GarmentData
        {
            Name = name, Sheet = sheet, Whole = whole, Part = part, Home = home, Sheeted = sheeted,
            Edge = [.. Enumerable.Range(0, n).Select(i => far[2 * i] / 50000f)], Seam = [.. Enumerable.Range(0, n).Select(i => far[2 * i + 1] / 50000f)],
            Bind = [.. Enumerable.Range(0, n).Select(i => new Bind(bone[4 * i], bone[4 * i + 1], bone[4 * i + 2], bone[4 * i + 3], weight[4 * i] / 255f, weight[4 * i + 1] / 255f, weight[4 * i + 2] / 255f, weight[4 * i + 3] / 255f))],
            Hold = hold, Share = share, Off = Many(forms, () => Many(n, Place)), Triangles = Many(3 * triangles, r.ReadUInt16),
        };
    }
}
