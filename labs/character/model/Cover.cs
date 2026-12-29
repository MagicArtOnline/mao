using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>Which skin a garment covers, found on the average body: the skin beside cloth that is not near one of its open edges.</summary>
public sealed class Cover
{
    private const float Cell = 0.03f, Reach = 0.030f;
    private readonly Dictionary<(int, int, int), List<(Vector3 Home, float Edge)>> _cells = [];

    public Cover(SewnCloth cloth)
    {
        foreach (SewnCloth.Point p in cloth.Points)
        {
            (int, int, int) key = Of(p.Home);
            if (!_cells.TryGetValue(key, out var list)) _cells[key] = list = [];
            list.Add((p.Home, p.Edge));
        }
    }

    private static (int, int, int) Of(Vector3 p) => ((int)MathF.Floor(p.X / Cell), (int)MathF.Floor(p.Y / Cell), (int)MathF.Floor(p.Z / Cell));

    /// <summary>Metres from the nearest open edge of the cloth over this place, or -1 where there is none.</summary>
    public float Inside(Vector3 home)
    {
        (int x, int y, int z) = Of(home);
        float near = Reach * Reach, edge = -1;
        for (int i = x - 1; i <= x + 1; i++)
            for (int j = y - 1; j <= y + 1; j++)
                for (int k = z - 1; k <= z + 1; k++)
                    if (_cells.TryGetValue((i, j, k), out var list))
                        foreach ((Vector3 at, float e) in list)
                            if (Vector3.DistanceSquared(at, home) is var d && d < near) (near, edge) = (d, e);
        return edge;
    }
}
