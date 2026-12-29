using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Godot;
using MAO.Character;

namespace MAO.WorldLab.Figure;

/// <summary>The four materials of a character, set from its record.</summary>
public sealed class Materials
{
    public readonly ShaderMaterial Skin = Make("skin"), Eyes = Make("eye"), Cloth = Make("cloth"), Hair = Make("hair");

    private static ShaderMaterial Make(string name) => new() { Shader = GD.Load<Shader>($"res://body/shaders/{name}.gdshader") };

    public ShaderMaterial[] All => [Skin, Eyes, Cloth, Hair];

    /// <summary>The material of a surface by its name in the mesh.</summary>
    public ShaderMaterial Of(string surface) => surface switch { "skin" => Skin, "eyes" => Eyes, "cloth" => Cloth, "hair" => Hair, _ => throw new ArgumentException(surface) };

    public void Set(CharacterRecord r, BodyData body)
    {
        Surfaces.Set(Skin, Eyes, Hair, r);
        SetMarks(r, body);
        SetCloth(r);
        ClothPictures.Set(Cloth, r);
    }

    /// <summary>In first person the head would hide the view, so its surfaces are left out.</summary>
    public void SetFirstPerson(bool on)
    {
        foreach (ShaderMaterial m in new[] { Skin, Eyes, Hair }) m.SetShaderParameter("first_person", on);
    }

    private void SetMarks(CharacterRecord r, BodyData body)
    {
        Skin.SetShaderParameter("mark_count", r.Marks.Count);
        if (r.Marks.Count == 0) return;
        var frames = new Godot.Collections.Array();
        var shape = new Vector4[CharacterRecord.MaxMarks];
        var ink = new Vector4[CharacterRecord.MaxMarks];
        var pictures = new Godot.Collections.Array<Image>();
        for (int i = 0; i < CharacterRecord.MaxMarks; i++)
        {
            Mark mark = r.Marks[Math.Min(i, r.Marks.Count - 1)];
            MarkPlacer.Frame f = MarkPlacer.Of(body, mark);
            var axes = new Transform3D(f.Right.ToGodot(), f.Up.ToGodot(), f.Out.ToGodot(), f.Origin.ToGodot());
            frames.Add(new Projection(axes.AffineInverse()));
            shape[i] = new Vector4(f.OnArm ? f.Radius : -f.Radius, f.Size, mark.Turn / (float)Schema.SliderMax * Mathf.Tau, (int)mark.Kind);
            float fade = mark.Fade / (float)Schema.SliderMax;
            Color c = Palette.Ink(mark.Ink).ToColor();
            ink[i] = new Vector4(c.R, c.G, c.B, mark.Kind == MarkKind.Scar ? 1 - fade : 0.94f - 0.55f * fade);
            if (i >= r.Marks.Count) continue;
            IReadOnlyList<PenLine> lines = mark.Kind == MarkKind.Scar ? Designs.Scars[mark.Design].Lines : mark.Design == Designs.Own ? r.Drawing : Designs.Tattoos[mark.Design].Lines;
            Image picture = Image.CreateFromData(Designs.Size, Designs.Size, false, Image.Format.R8, Designs.Draw(lines));
            picture.GenerateMipmaps();
            pictures.Add(picture);
        }
        var all = new Texture2DArray();
        all.CreateFromImages(pictures);
        Skin.SetShaderParameter("designs", all);
        Skin.SetShaderParameter("mark_frame", frames);
        Skin.SetShaderParameter("mark_shape", shape);
        Skin.SetShaderParameter("mark_ink", ink);
    }

    private void SetCloth(CharacterRecord r)
    {
        var dye = new Color[8];
        var dye2 = new Color[8];
        var kind = new Vector4[8];
        void Row(Slot slot, System.Numerics.Vector3 a, System.Numerics.Vector3 b, float fabric, float pattern, float wear)
        {
            dye[(int)slot] = a.ToColor();
            dye2[(int)slot] = b.ToColor();
            kind[(int)slot] = new Vector4(fabric, pattern, wear, 0);
        }
        void FromRecord(Slot slot, string key) => Row(slot, Palette.Dye(r[$"{key}_dye"]), Palette.Dye(r[$"{key}_dye2"]), r[$"{key}_fabric"], r[$"{key}_pattern"], r.Unit($"{key}_wear"));
        FromRecord(Slot.Shirt, "top");
        FromRecord(Slot.Trousers, "legs");
        FromRecord(Slot.Coat, "coat");
        Row(Slot.Underwear, Palette.Dye(2), default, 0, 0, 0);
        Row(Slot.Boots, Palette.Dye(r["boots_dye"]) * 0.85f, default, 5, 0, r.Unit("boots_wear"));
        Row(Slot.Sole, new(0.17f, 0.14f, 0.12f), default, 5, 0, r.Unit("boots_wear"));
        Row(Slot.Belt, Palette.Dye(r["boots_dye"]) * 0.7f, default, 5, 0, 0.3f);
        Row(Slot.Button, new(0.33f, 0.25f, 0.18f), default, 5, 0, 0);
        Cloth.SetShaderParameter("dye", dye);
        Cloth.SetShaderParameter("dye2", dye2);
        Cloth.SetShaderParameter("kind", kind);
    }
}
