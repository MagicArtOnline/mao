using Godot;
using MAO.CharacterLab.Model;
using N = System.Numerics;

namespace MAO.CharacterLab.View;

/// <summary>What skin, eyes, lashes and hair take from a record, and the baked pictures they share.</summary>
public static class Surfaces
{
    private static readonly Lazy<HairData> Strips = new(() => new HairData(Godot.FileAccess.GetFileAsBytes("res://data/hair.bin")));
    private static readonly Dictionary<string, ImageTexture> Pictures = [];

    /// <summary>All hair, read once and shared by all characters.</summary>
    public static HairData HairStrips => Strips.Value;

    /// <summary>A picture from data/textures. It is read directly, without the editor's import, like the other baked data.</summary>
    private static ImageTexture Picture(string name)
    {
        if (Pictures.TryGetValue(name, out ImageTexture? known)) return known;
        var image = new Image();
        Error error = image.LoadPngFromBuffer(Godot.FileAccess.GetFileAsBytes($"res://data/textures/{name}.png"));
        if (error != Error.Ok) throw new InvalidOperationException($"data/textures/{name}.png: {error}");
        image.GenerateMipmaps();
        return Pictures[name] = ImageTexture.CreateFromImage(image);
    }

    /// <summary>Where the skin under a beard is painted dark: upper lip, chin, jaw, cheeks beside the ear.</summary>
    private static Vector4 Shadow(string beard) => beard switch
    {
        "none" => default,
        "stubble" => new(0.75f, 0.75f, 0.75f, 0.75f),
        "goatee" => new(0.9f, 0.9f, 0, 0),
        "moustache" or "long moustache" => new(0.9f, 0, 0, 0),
        "chin strap" => new(0, 0.3f, 0.6f, 0.6f),
        "sideburns" => new(0, 0, 0, 0.9f),
        _ => new(0.9f, 0.9f, 0.9f, 0.9f),
    };

    public static void Set(ShaderMaterial skin, ShaderMaterial eyes, ShaderMaterial hair, CharacterRecord r)
    {
        float tone = r.Unit("tone"), grey = r.Unit("grey");
        HairData.Style? style = Hairdresser.HairOf(HairStrips, r);
        Color Aged(int colour) => N.Vector3.Lerp(Palette.HairBase(colour), new N.Vector3(0.50f, 0.49f, 0.47f), 0.45f * grey * grey).ToColor();
        Color tips = Aged(r["hair_colour"]), roots = r["hair_roots"] == 0 ? tips : Aged(r["hair_roots"] - 1), beard = r["beard_colour"] == 0 ? roots : Aged(r["beard_colour"] - 1);

        skin.SetShaderParameter("skin", Palette.Skin(r).ToColor());
        skin.SetShaderParameter("blood", Palette.Blood(r).ToColor());
        skin.SetShaderParameter("lips", Palette.Lips(r).ToColor());
        skin.SetShaderParameter("palm", Palette.Palm(r).ToColor());
        var white = new Color(0.70f, 0.69f, 0.67f);
        skin.SetShaderParameter("hair", roots.Lerp(white, 0.8f * grey));
        skin.SetShaderParameter("beard", beard.Lerp(white, 0.8f * grey));
        skin.SetShaderParameter("flush", r.Unit("flush"));
        skin.SetShaderParameter("freckles", r.Unit("freckles"));
        skin.SetShaderParameter("fine", Picture("skin"));
        skin.SetShaderParameter("face", Picture("face"));
        skin.SetShaderParameter("texture_depth", r.Unit("texture"));
        skin.SetShaderParameter("shine", r.Unit("shine"));
        skin.SetShaderParameter("lines", r.Unit("lines") * (0.25f + 1.6f * r.Unit("age")));
        skin.SetShaderParameter("muscle", Shaper.Definition(r).ToGodot());
        skin.SetShaderParameter("darkness", tone);
        skin.SetShaderParameter("scalp_cover", style?.Cover ?? 0.12f);
        skin.SetShaderParameter("brow_cover", 0.55f + 0.45f * r.Unit("brows"));
        skin.SetShaderParameter("beard_cover", Shadow(Schema.Beards[r["beard"]]));

        foreach (bool left in new[] { true, false })
        {
            (N.Vector3 outer, N.Vector3 inner) = Palette.IrisOf(r, left);
            eyes.SetShaderParameter(left ? "iris_left" : "iris_right", outer.ToColor());
            eyes.SetShaderParameter(left ? "inner_left" : "inner_right", inner.ToColor());
        }
        eyes.SetShaderParameter("pattern", r["iris_pattern"]);
        eyes.SetShaderParameter("ring", r.Unit("iris_ring"));
        eyes.SetShaderParameter("age", r.Unit("age"));

        hair.SetShaderParameter("strands", Picture("hair"));
        hair.SetShaderParameter("colour", tips);
        hair.SetShaderParameter("roots", roots);
        hair.SetShaderParameter("beard", beard);
        hair.SetShaderParameter("lash", new Color(0.075f, 0.055f, 0.048f).Lerp(beard, 0.18f));
        hair.SetShaderParameter("root_length", r["hair_roots"] == 0 ? 0f : 0.06f * r.Unit("hair_root_length"));
        hair.SetShaderParameter("grey", grey);
        hair.SetShaderParameter("gloss", style is { Swell: true } ? 0.25f : 0.7f);
    }
}
