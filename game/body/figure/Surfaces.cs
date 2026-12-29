using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Godot;
using MAO.Character;
using N = System.Numerics;

namespace MAO.WorldLab.Figure;

/// <summary>What skin, eyes, lashes and hair take from a record, and the baked pictures they share.</summary>
public static class Surfaces
{
    private static readonly Lazy<HairData> Strips = new(() => new HairData(Godot.FileAccess.GetFileAsBytes("res://body/data/hair.bin")));
    private static readonly System.Collections.Concurrent.ConcurrentDictionary<string, ImageTexture> Pictures = [];

    /// <summary>All hair, read once and shared by all characters.</summary>
    public static HairData HairStrips => Strips.Value;

    /// <summary>A picture from data/textures. It is read directly, without the editor's import, like the other baked data.</summary>
    private static ImageTexture Picture(string name)
    {
        if (Pictures.TryGetValue(name, out ImageTexture? known)) return known;
        var image = new Image();
        Error error = image.LoadPngFromBuffer(Godot.FileAccess.GetFileAsBytes($"res://body/data/textures/{name}.png"));
        if (error != Error.Ok) throw new InvalidOperationException($"data/textures/{name}.png: {error}");
        image.GenerateMipmaps();
        return Pictures[name] = ImageTexture.CreateFromImage(image);
    }

    /// <summary>The strand picture brings its own smaller sizes in a column to its right (tools/character/blender/hair_atlas.py), down to 64 pixels.</summary>
    private static ImageTexture StrandPicture()
    {
        if (Pictures.TryGetValue("hair", out ImageTexture? known)) return known;
        var file = new Image();
        Error error = file.LoadPngFromBuffer(Godot.FileAccess.GetFileAsBytes("res://body/data/textures/hair.png"));
        if (error != Error.Ok) throw new InvalidOperationException($"data/textures/hair.png: {error}");
        file.Convert(Image.Format.Rgba8);
        int w = file.GetWidth() * 2 / 3, h = file.GetHeight(), top = 0;
        var all = new List<byte>(file.GetRegion(new Rect2I(0, 0, w, h)).GetData());
        Image last = file;
        for (int size = 1; w >> size >= 64; top += h >> size, size++) all.AddRange((last = file.GetRegion(new Rect2I(w, top, w >> size, h >> size))).GetData());
        int done = last.GetWidth() * last.GetHeight() * 4;
        last.GenerateMipmaps();
        all.AddRange(last.GetData().AsSpan(done));
        return Pictures["hair"] = ImageTexture.CreateFromImage(Image.CreateFromData(w, h, true, Image.Format.Rgba8, [.. all]));
    }

    private static readonly string[] SkinPictures = ["skin_fine", "skin_grain", "skin_mottle", "head_tone", "head_form", "head_lines", "hand"];

    /// <summary>Reads all pictures ahead of time, on any thread.</summary>
    public static void Read()
    {
        _ = HairStrips;
        Parallel.ForEach(SkinPictures.Append("eye").Append("hair"), name => { if (name == "hair") StrandPicture(); else Picture(name); });
    }

    /// <summary>Moves patches, freckles and moles. Taken from entries of the face, so a face keeps its own when only colours change.</summary>
    private static Vector3 PatchesOf(CharacterRecord r)
    {
        int seed = r["face_one"] * 37 + r["face_two"] * 11 + r["face_mix"];
        return new Vector3(seed * 0.377f % 1, seed * 0.618f % 1, seed * 0.241f % 1);
    }

    /// <summary>The shade a shaved beard leaves on masculine faces.</summary>
    private static float Shaved(CharacterRecord r) => 0.42f * FaceMap.Smooth(0.60f, 0.95f, r.Unit("body_type"));

    /// <summary>Where the skin under a beard is painted dark: upper lip, chin, jaw, cheeks beside the ear.</summary>
    private static Vector4 Shadow(string beard, float shaved) => beard switch
    {
        "none" => new(shaved, shaved, shaved, 0.6f * shaved),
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
        foreach (string picture in SkinPictures) skin.SetShaderParameter(picture, Picture(picture));
        skin.SetShaderParameter("person", PatchesOf(r));
        skin.SetShaderParameter("texture_depth", r.Unit("texture"));
        skin.SetShaderParameter("shine", r.Unit("shine"));
        skin.SetShaderParameter("lines", Wrinkles.OfAge(r).ToGodot());
        skin.SetShaderParameter("lines_give", Wrinkles.Give(r));
        skin.SetShaderParameter("muscle", Shaper.Definition(r).ToGodot());
        skin.SetShaderParameter("darkness", tone);
        skin.SetShaderParameter("scalp_cover", style?.Cover ?? 0.12f);
        skin.SetShaderParameter("brow_cover", 0.55f + 0.45f * r.Unit("brows"));
        skin.SetShaderParameter("beard_cover", Shadow(Schema.Beards[r["beard"]], Shaved(r)));

        foreach (bool left in new[] { true, false })
        {
            (N.Vector3 outer, N.Vector3 inner) = Palette.IrisOf(r, left);
            eyes.SetShaderParameter(left ? "iris_left" : "iris_right", outer.ToColor());
            eyes.SetShaderParameter(left ? "inner_left" : "inner_right", inner.ToColor());
        }
        eyes.SetShaderParameter("picture", Picture("eye"));
        eyes.SetShaderParameter("pattern", r["iris_pattern"]);
        eyes.SetShaderParameter("ring", r.Unit("iris_ring"));
        eyes.SetShaderParameter("age", r.Unit("age"));

        hair.SetShaderParameter("strands", StrandPicture());
        hair.SetShaderParameter("colour", tips);
        hair.SetShaderParameter("roots", roots);
        hair.SetShaderParameter("beard", beard);
        hair.SetShaderParameter("lash", new Color(0.075f, 0.055f, 0.048f).Lerp(beard, 0.18f));
        hair.SetShaderParameter("root_length", r["hair_roots"] == 0 ? 0f : 0.06f * r.Unit("hair_root_length"));
        hair.SetShaderParameter("grey", grey);
        hair.SetShaderParameter("gloss", style is { Swell: true } ? 0.25f : 0.7f);
    }
}
