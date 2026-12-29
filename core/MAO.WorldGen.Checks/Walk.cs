using MAO.WorldGen;

/// <summary>Where someone gets on foot: no jumping, no climbing, no digging, no magic.</summary>
internal static class Walk
{
    public const double Step = 2;
    private const double SteepestStep = 0.7; // rise over run, about 35 degrees
    private const double DeepestFord = 0.5;

    /// <summary>
    /// The share of the targets reached from the origin, and of all land within the distance. Ground that hollows or caves could
    /// open is counted as not walkable, so the answer errs on the safe side.
    /// </summary>
    public static (int Targets, double Land) Reach(World world, double distance, (double X, double Z)[] targets)
    {
        var side = 2 * (int)(distance / Step) + 1;
        var height = new float[side * side]; // NaN where nobody can stand
        Parallel.For(0, side, k =>
        {
            for (var i = 0; i < side; i++)
            {
                var column = world.ColumnAt((i - side / 2) * Step, (k - side / 2) * Step);
                var stands = column is { Carve: 0, Mouths: < 0.05 } && !(column.Water - column.Height > DeepestFord);
                height[k * side + i] = stands ? (float)column.Height : float.NaN;
            }
        });
        var reached = new bool[height.Length];
        var next = new Stack<int>();
        void Visit(int i)
        {
            if (reached[i]) return;
            reached[i] = true;
            next.Push(i);
        }
        Visit(side / 2 * side + side / 2);
        while (next.TryPop(out var here))
        {
            int x = here % side, z = here / side;
            foreach (var (dx, dz) in new[] { (1, 0), (-1, 0), (0, 1), (0, -1) })
            {
                if (x + dx < 0 || x + dx >= side || z + dz < 0 || z + dz >= side) continue;
                var there = here + dz * side + dx;
                if (Math.Abs(height[there] - height[here]) <= SteepestStep * Step) Visit(there);
            }
        }
        // A target counts when a reached point lies within three metres.
        var found = targets.Count(t =>
        {
            int x = (int)Math.Round(t.X / Step) + side / 2, z = (int)Math.Round(t.Z / Step) + side / 2;
            for (var n = 0; n < 9; n++)
                if (reached[(z + n / 3 - 1) * side + x + n % 3 - 1]) return true;
            return false;
        });
        return (found, reached.Count(r => r) / (double)reached.Length);
    }
}
