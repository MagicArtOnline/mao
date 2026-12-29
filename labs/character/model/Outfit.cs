namespace MAO.CharacterLab.Model;

/// <summary>Everything that is drawn for one character, before it reaches an engine: five surfaces, one per material.</summary>
public sealed class CharacterMeshes
{
    public const float SoleThickness = 0.022f;

    public required ShapedBody Body { get; init; }
    public required MeshPart Skin { get; init; }
    public required MeshPart Eyes { get; init; }
    public required MeshPart Lashes { get; init; }
    public required MeshPart Cloth { get; init; }
    public required MeshPart Hair { get; init; }
    /// <summary>How far the figure stands above the ground on its soles.</summary>
    public required float Lift { get; init; }

    public required IReadOnlyList<Garment> Outfit { get; init; }

    public int Triangles => (Skin.Triangles.Count + Eyes.Triangles.Count + Lashes.Triangles.Count + Cloth.Triangles.Count + Hair.Triangles.Count) / 3;

    public static CharacterMeshes Build(BodyData body, IGarmentFitter fitter, Hairdresser hairdresser, CharacterRecord record)
    {
        ShapedBody shaped = Shaper.Build(body, record);
        IReadOnlyList<Garment> outfit = fitter.Dress(shaped, record);
        var cloth = new MeshPart();
        for (int i = 0; i < outfit.Count; i++) cloth.Append(Uncovered(outfit[i], [.. outfit.Skip(i + 1)]));
        return new CharacterMeshes
        {
            Body = shaped,
            Outfit = outfit,
            Skin = BodyMeshes.Skin(body, shaped, p => outfit.Any(g => g.Hides(p))),
            Eyes = BodyMeshes.Eyes(body, shaped),
            Lashes = BodyMeshes.Lashes(body, shaped),
            Cloth = cloth,
            Hair = hairdresser.Dress(shaped, cloth, record),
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
