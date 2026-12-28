using System.Numerics;

namespace MAO.CharacterLab.Model;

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

    /// <summary>Signed distance-like field: above 0 is hair-bearing scalp; the value grows inwards, in metres.</summary>
    public static float Scalp(Vector3 p)
    {
        float x = Math.Abs(p.X), z = p.Z - Skull.Z;
        // the hairline runs over the forehead, dips at the temple, passes in front of and over the ear, then to the nape
        float front = 0.799f - 0.010f * MathF.Exp(-Sq(x / 0.02f)) * 0.2f + 0.004f * Smooth(0.02f, 0.04f, x) - 0.03f * Smooth(0.043f, 0.066f, x);
        float side = 0.746f, back = 0.694f + 0.012f * Smooth(0, 0.05f, x);
        float toFront = Smooth(0.005f, 0.05f, z), toBack = Smooth(-0.012f, -0.055f, z);
        float line = side + (front - side) * toFront + (back - side) * toBack;
        return p.Y - line;
    }

    /// <summary>1 where a beard grows: jaw, chin, upper lip, and a little of the throat.</summary>
    public static float Beard(Vector3 p)
    {
        float x = Math.Abs(p.X);
        float cheekLine = 0.654f + 1.15f * Math.Max(0, x - 0.026f);
        float jaw = Smooth(0.005f, -0.005f, p.Y - cheekLine) * Smooth(0.606f, 0.622f, p.Y - 0.22f * Math.Max(0, 0.105f - p.Z)) * Smooth(0.044f, 0.060f, p.Z);
        float upper = Smooth(0.031f, 0.024f, x) * Smooth(0.6865f, 0.6825f, p.Y + 0.08f * x) * Smooth(0.646f, 0.656f, p.Y) * Smooth(0.12f, 0.13f, p.Z);
        float lips = Smooth(0.92f, 1.12f, MathF.Sqrt(Sq(x / 0.0265f) + Sq((p.Y - 0.6602f) / 0.0125f)));
        return Math.Max(jaw, upper) * lips;
    }

    private static float Sq(float v) => v * v;
}
