using static MAO.WorldGen.Noise;

namespace MAO.WorldGen;

/// <summary>What the ground is made of. The numbers are the order of the eight weights in <see cref="ChunkMesh.Materials"/>.</summary>
public enum Material { Grass, Heath, Earth, Mud, Gravel, Rock, Glass, Ash }

internal static class Materials
{
    public const int Count = 8;

    /// <summary>
    /// Adds share times the material mix of a point to the weights. Depth is metres below the original surface, up is the
    /// upward part of the surface normal. The top follows region, water and slope; a cut shows earth, then rock.
    /// </summary>
    public static void Add(Span<double> weights, in Column column, double depth, double up, double share)
    {
        var w = column.Regions;
        var steep = 1 - Step(0.55, 0.8, up);
        var skin = (1 - Step(0.3, 1.1, depth)) * (1 - steep);
        var soil = 1 - Step(1.5, 4.5, depth + 3.2 * steep + 2 * w.Ridge);
        var glassy = 1 - Step(0.8, 1.3, column.CraterDistance);

        var top = share * skin;
        weights[(int)Material.Earth] += top * column.Trail;
        top *= 1 - column.Trail;
        weights[(int)Material.Mud] += top * column.Shore * w.Swamp;
        weights[(int)Material.Gravel] += top * column.Shore * (1 - w.Swamp);
        top *= 1 - column.Shore;
        weights[(int)Material.Grass] += top * w.Hills;
        weights[(int)Material.Heath] += top * w.Ridge;
        weights[(int)Material.Mud] += top * w.Swamp * 0.6;
        weights[(int)Material.Ash] += top * (w.Swamp * 0.4 + w.Glass * (1 - glassy));
        weights[(int)Material.Glass] += top * w.Glass * glassy;

        var under = share * (1 - skin);
        var glass = w.Glass * glassy * (1 - Step(4, 8, depth));
        weights[(int)Material.Glass] += under * glass;
        under *= 1 - glass;
        weights[(int)Material.Earth] += under * soil * (1 - w.Swamp);
        weights[(int)Material.Mud] += under * soil * w.Swamp;
        weights[(int)Material.Rock] += under * (1 - soil);
    }
}

public sealed partial class World
{
    /// <summary>The material with the largest share at a point in the ground (or on its surface).</summary>
    public Material MaterialAt(double x, double y, double z)
    {
        Span<double> weights = stackalloc double[Materials.Count];
        weights.Clear();
        var column = ColumnAt(x, z);
        var slope = Steepness(x, z);
        Materials.Add(weights, column, column.Height - y, 1 / Math.Sqrt(1 + slope * slope), 1);
        var best = 0;
        for (var i = 1; i < weights.Length; i++)
            if (weights[i] > weights[best]) best = i;
        return (Material)best;
    }
}
