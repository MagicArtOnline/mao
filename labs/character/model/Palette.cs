using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>Colours of a record as sRGB, 0 to 1. Ramps are hand-set so that every step looks natural in warm and cool light.</summary>
public static class Palette
{
    private static Vector3 Hex(uint rgb) => new Vector3(rgb >> 16 & 255, rgb >> 8 & 255, rgb & 255) / 255f;

    private static readonly Vector3[] SkinRamp = [Hex(0xE6C0A6), Hex(0xDBAF92), Hex(0xCB9B80), Hex(0xB1836A), Hex(0x906651), Hex(0x6E4C3C), Hex(0x513830), Hex(0x3A2A25)];

    private static readonly Vector3[] Hair =
    [
        Hex(0x17130F), Hex(0x251B15), Hex(0x3A281D), Hex(0x573522), Hex(0x6E4A2F), Hex(0x6B5A48), Hex(0x733220), Hex(0x9A4E26),
        Hex(0x93703F), Hex(0xC2A36B), Hex(0x8C8A86), Hex(0xDAD6CC), Hex(0x33475F), Hex(0x4B5C42), Hex(0x5E2B36),
    ];

    private static readonly (Vector3 Outer, Vector3 Inner)[] Iris =
    [
        (Hex(0x3B2416), Hex(0x55351D)), (Hex(0x5E3B20), Hex(0x7F5226)), (Hex(0x8A5A24), Hex(0xA87430)), (Hex(0x6B6A3C), Hex(0x8F6328)),
        (Hex(0x616B3A), Hex(0x83803F)), (Hex(0x6B7F70), Hex(0x8E8A62)), (Hex(0x526B7A), Hex(0x74827C)), (Hex(0x6C8A9C), Hex(0x8E9FA3)),
        (Hex(0x55616B), Hex(0x737C80)), (Hex(0x20150F), Hex(0x332115)),
    ];

    private static readonly Vector3[] Dyes =
    [
        Hex(0xCFC4AC), Hex(0xD9D3C5), Hex(0x7F7D78), Hex(0x5F5044), Hex(0x8A4D40), Hex(0xA0694A),
        Hex(0xB39A5A), Hex(0x6E6D48), Hex(0x56664F), Hex(0x4F667A), Hex(0x34445A), Hex(0x383634),
    ];

    private static readonly Vector3[] InkRamp = [Hex(0x16171A), Hex(0x18263A), Hex(0x4A2018), Hex(0x1C3A2C)];

    public static Vector3 Ramp(Vector3[] ramp, float t)
    {
        float at = Math.Clamp(t, 0, 1) * (ramp.Length - 1);
        int i = Math.Min((int)at, ramp.Length - 2);
        return Vector3.Lerp(ramp[i], ramp[i + 1], at - i);
    }

    public static Vector3 Skin(CharacterRecord r)
    {
        Vector3 c = Ramp(SkinRamp, r.Unit("tone"));
        float warm = r.Centred("undertone");
        return Vector3.Clamp(c * new Vector3(1 + 0.012f * warm, 1 + 0.022f * warm, 1 - 0.09f * warm), Vector3.Zero, Vector3.One);
    }

    /// <summary>Skin where blood shows: redder than the skin, but never far from its own depth.</summary>
    public static Vector3 Blood(CharacterRecord r) => Skin(r) * Vector3.Lerp(new Vector3(0.98f, 0.60f, 0.58f), new Vector3(1.12f, 0.70f, 0.66f), r.Unit("tone"));

    public static Vector3 Lips(CharacterRecord r)
    {
        Vector3 skin = Skin(r), natural = skin * Vector3.Lerp(new Vector3(0.82f, 0.56f, 0.55f), new Vector3(0.96f, 0.73f, 0.74f), r.Unit("tone"));
        float deep = r.Centred("lip_colour");
        return deep < 0 ? Vector3.Lerp(natural, skin * new Vector3(0.98f, 0.86f, 0.84f), -deep) : Vector3.Lerp(natural, natural * new Vector3(0.80f, 0.55f, 0.58f), deep);
    }

    public static Vector3 Palm(CharacterRecord r) => Vector3.Lerp(Skin(r), new Vector3(0.88f, 0.68f, 0.58f), 0.35f + 0.15f * r.Unit("tone"));

    public static Vector3 HairBase(int colour) => Hair[colour];

    public static Vector3 HairOf(CharacterRecord r) => Vector3.Lerp(Hair[r["hair_colour"]], new Vector3(0.72f, 0.71f, 0.69f), 0.55f * r.Unit("grey"));

    public static Vector3 RootOf(CharacterRecord r) => r["hair_roots"] == 0 ? HairOf(r) : Vector3.Lerp(Hair[r["hair_roots"] - 1], new Vector3(0.72f, 0.71f, 0.69f), 0.55f * r.Unit("grey"));

    public static (Vector3 Outer, Vector3 Inner) IrisOf(CharacterRecord r, bool left)
    {
        int colour = left || r["iris_right"] == 0 ? r["iris_left"] : r["iris_right"] - 1;
        float light = 1 + 0.35f * r.Centred("iris_light");
        return (Vector3.Clamp(Iris[colour].Outer * light, Vector3.Zero, Vector3.One), Vector3.Clamp(Iris[colour].Inner * light, Vector3.Zero, Vector3.One));
    }

    public static Vector3 Dye(int dye) => Dyes[dye];

    public static Vector3 Ink(int ink) => InkRamp[ink];
}
