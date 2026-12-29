namespace MAO.CharacterLab.Model;

/// <summary>Everything that is drawn for one character, before it reaches an engine: five surfaces, one per material.</summary>
public sealed class CharacterMeshes
{
    public const float SoleThickness = 0.022f;
    /// <summary>From here on the head is drawn with fewer triangles: long coats and long hair have taken the room.</summary>
    public const int MostTriangles = 80_000;

    public required ShapedBody Body { get; init; }
    public required MeshPart Skin { get; init; }
    public required MeshPart Eyes { get; init; }
    public required MeshPart Cloth { get; init; }
    public required MeshPart Hair { get; init; }
    /// <summary>How far the figure stands above the ground on its soles.</summary>
    public required float Lift { get; init; }

    public required IReadOnlyList<Garment> Outfit { get; init; }

    public int Triangles => (Skin.Triangles.Count + Eyes.Triangles.Count + Cloth.Triangles.Count + Hair.Triangles.Count) / 3;

    public static CharacterMeshes Build(BodyData body, IGarmentFitter fitter, Hairdresser hairdresser, CharacterRecord record)
    {
        ShapedBody shaped = Shaper.Build(body, record);
        IReadOnlyList<Garment> outfit = fitter.Dress(shaped, record);
        var cloth = new MeshPart();
        for (int i = 0; i < outfit.Count; i++) cloth.Append(Uncovered(outfit[i], [.. outfit.Skip(i + 1)]));
        MeshPart eyes = BodyMeshes.Eyes(body, shaped), hair = hairdresser.Dress(shaped, cloth, record);
        MeshPart Skin(bool light) => BodyMeshes.Skin(body, shaped, p => outfit.Any(g => g.Hides(p)), hairdresser.BrowShade(record), light);
        MeshPart skin = Skin(false);
        if ((skin.Triangles.Count + eyes.Triangles.Count + cloth.Triangles.Count + hair.Triangles.Count) / 3 > MostTriangles) skin = Skin(true);
        return new CharacterMeshes
        {
            Body = shaped,
            Outfit = outfit,
            Skin = skin,
            Eyes = eyes,
            Cloth = cloth,
            Hair = hair,
            Lift = record["boots"] == 1 ? SoleThickness : 0,
        };
    }

    /// <summary>A garment without the parts that lie well inside the garments worn over it.</summary>
    private static MeshPart Uncovered(Garment garment, IReadOnlyList<Garment> over)
    {
        if (over.Count == 0) return garment.Surface;
        MeshPart all = garment.Surface;
        // only trousers go into a boot; a long shirt or coat hangs over it
        bool[] hidden = [.. all.Points.Select(p => over.Any(g => (g.Slot != Slot.Boots || garment.Slot == Slot.Trousers) && g.Hides(new(p.Place.X, p.Place.Y, p.Place.Z))))];
        var left = new MeshPart();
        left.Points.AddRange(all.Points);
        for (int t = 0; t < all.Triangles.Count; t += 3)
            if (!(hidden[all.Triangles[t]] && hidden[all.Triangles[t + 1]] && hidden[all.Triangles[t + 2]]))
                left.Triangle(all.Triangles[t], all.Triangles[t + 1], all.Triangles[t + 2]);
        return BodyMeshes.Compact(left);
    }
}
