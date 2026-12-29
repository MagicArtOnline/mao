using Godot;
using MAO.CharacterLab.Model;

namespace MAO.CharacterLab.View;

/// <summary>The baked garments and their pictures of folds, read once and shared by all characters.</summary>
public static class ClothPictures
{
    private static readonly Lazy<ClothesData> Data = new(() => new ClothesData(Godot.FileAccess.GetFileAsBytes("res://data/clothes.bin")));
    private static readonly Lazy<Texture2DArray> Folds = new(Load);

    public static ClothesData Clothes => Data.Value;

    private static Texture2DArray Load()
    {
        var pictures = new Godot.Collections.Array<Image>();
        foreach (GarmentData g in Clothes.Garments)
        {
            string path = $"res://data/textures/cloth_{g.Name}.webp";
            var image = new Image();
            Error error = image.LoadWebpFromBuffer(Godot.FileAccess.GetFileAsBytes(path));
            if (error != Error.Ok) throw new InvalidOperationException($"{path}: {error}");
            image.Convert(Image.Format.Rgb8);
            image.GenerateMipmaps();
            pictures.Add(image);
        }
        var all = new Texture2DArray();
        all.CreateFromImages(pictures);
        return all;
    }

    /// <summary>Tells the cloth material which picture each slot shows and how large it is.</summary>
    public static void Set(ShaderMaterial cloth, CharacterRecord r)
    {
        var sheet = new Vector2[8];
        for (int slot = 0; slot < sheet.Length; slot++)
            sheet[slot] = Wardrobe.Choice((Slot)slot, r) is { } name ? new Vector2(Clothes.IndexOf(name), Clothes[name].Sheet) : new Vector2(-1, 1);
        cloth.SetShaderParameter("sheet", sheet);
        cloth.SetShaderParameter("folds", Folds.Value);
    }
}
