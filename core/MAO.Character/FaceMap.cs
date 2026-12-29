using System.Numerics;

namespace MAO.Character;

/// <summary>
/// Where hair, beard and blood-rich skin sit, as soft fields over the reference body (metres). They follow every shape,
/// because the reference point of a skin point never changes.
/// </summary>
public static class FaceMap
{
    public const float EyeHeight = 0.7284f, EyeX = 0.0308f, HeadTop = 0.849f;
    /// <summary>The middle of the skull; hair grows away from it.</summary>
    public static readonly Vector3 Skull = new(0, 0.752f, 0.045f);

    public static float Smooth(float low, float high, float v)
    {
        float t = Math.Clamp((v - low) / (high - low), 0, 1);
        return t * t * (3 - 2 * t);
    }

    /// <summary>The hairline: height by the angle round the skull, from the middle of the forehead over the temple, down in front
    /// of the ear, over it, and to the nape. tools/character/blender/head.py has the same numbers.</summary>
    private static readonly (float Turn, float Height)[] Hairline =
    [
        (0, 0.7975f), (0.30f, 0.7985f), (0.55f, 0.7960f), (0.75f, 0.7880f), (0.90f, 0.7760f), (1.00f, 0.7600f), (1.06f, 0.7380f), (1.12f, 0.7120f),
        (1.24f, 0.7080f), (1.30f, 0.7380f), (1.40f, 0.7460f), (1.75f, 0.7460f), (1.90f, 0.7280f), (2.05f, 0.7080f), (2.30f, 0.6940f), (2.80f, 0.6860f), (3.15f, 0.6880f),
    ];

    /// <summary>Signed distance-like field: above 0 is hair-bearing scalp; the value grows inwards, in metres.</summary>
    public static float Scalp(Vector3 p)
    {
        float turn = MathF.Atan2(Math.Abs(p.X), p.Z - Skull.Z);
        int i = 0;
        while (i < Hairline.Length - 2 && Hairline[i + 1].Turn < turn) i++;
        float t = Math.Clamp((turn - Hairline[i].Turn) / (Hairline[i + 1].Turn - Hairline[i].Turn), 0, 1);
        return p.Y - float.Lerp(Hairline[i].Height, Hairline[i + 1].Height, t);
    }

    /// <summary>1 where a beard grows: jaw, chin, upper lip, and a little of the throat.</summary>
    public static float Beard(Vector3 p)
    {
        float x = Math.Abs(p.X);
        float cheekLine = 0.654f + 1.15f * Math.Max(0, x - 0.026f);
        float jaw = Smooth(0.005f, -0.005f, p.Y - cheekLine) * Smooth(0.606f, 0.622f, p.Y - 0.22f * Math.Max(0, 0.105f - p.Z)) * Smooth(0.044f, 0.060f, p.Z);
        float upper = Smooth(0.034f, 0.024f, x) * Smooth(0.6865f, 0.6825f, p.Y + 0.36f * x) * Smooth(0.646f, 0.656f, p.Y) * Smooth(0.12f, 0.13f, p.Z);
        float lips = Smooth(0.92f, 1.12f, MathF.Sqrt(Sq(x / 0.0265f) + Sq((p.Y - 0.6602f) / 0.0125f)));
        return Math.Max(jaw, upper) * lips;
    }

    private static float Sq(float v) => v * v;
}
