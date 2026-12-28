namespace MAO.WorldGen;

/// <summary>
/// A hand-made place reserved in the generated land. Inside Radius the ground is exactly the relief on top of the natural
/// level at the centre; over the next Blend metres it turns into generated land. Rivers go round it; caves, scatter and
/// points of interest stay out. Id carries its own version: changing the relief needs a new Id, because saved changes are
/// recorded against the land they were made in.
/// </summary>
/// <param name="Relief">Square grid of heights (row by row along x, rows along z) spanning -Radius..Radius.</param>
public sealed record Site(string Id, double X, double Z, double Radius, double Blend, float[] Relief)
{
    /// <summary>Height above the site's level at a world position, constant beyond the edge of the relief.</summary>
    internal double ReliefAt(double x, double z)
    {
        var n = (int)Math.Sqrt(Relief.Length);
        var gx = Math.Clamp((x - X + Radius) / (2 * Radius), 0, 1) * (n - 1);
        var gz = Math.Clamp((z - Z + Radius) / (2 * Radius), 0, 1) * (n - 1);
        int i = Math.Min((int)gx, n - 2), j = Math.Min((int)gz, n - 2);
        double Row(int k) => Noise.Lerp(Relief[k * n + i], Relief[k * n + i + 1], gx - i);
        return Noise.Lerp(Row(j), Row(j + 1), gz - j);
    }
}
