namespace MAO.Creatures;

/// <summary>
/// A stand-in land for the lab: smooth hills, wet hollows, patches of cover and mana, a warm noon and a cool night, and a
/// terrain that can be dug and walled. The real land comes from elsewhere through <see cref="IWorldInput"/>.
/// </summary>
public sealed class FakeWorld(long seed, int regionsPerSide = 8) : IWorldInput
{
    private readonly Dictionary<(int X, int Z), double> _edits = [];

    public double RegionSize => 96;
    public int RegionsPerSide => regionsPerSide;
    /// <summary>Places people disturb: centre, radius and strength.</summary>
    public List<(double X, double Z, double Radius, double Strength)> Disturbances { get; } = [];

    public bool HasRegion(RegionId r) => r.X >= 0 && r.Z >= 0 && r.X < regionsPerSide && r.Z < regionsPerSide;

    public WorldSample Sample(double x, double z, double days)
    {
        var height = Natural(x, z);
        var dx = Natural(x + 1, z) - height;
        var dz = Natural(x, z + 1) - height;
        var water = Math.Clamp((9 - height) / 6 + 0.3 * Noise(5, x, z, 90), 0, 1);
        var warmth = 24 - 0.35 * height + 8 * (Noise(2, x, z, 420) - 0.5) + 10 * (Light(days) - 0.6);
        var cover = Math.Clamp(1.7 * Noise(3, x, z, 130) - 0.35, 0, 1) * (1 - 0.5 * water);
        var mana = Math.Clamp(1.9 * Noise(4, x, z, 240) - 0.4, 0, 1);
        var disturbance = 0.0;
        foreach (var d in Disturbances)
            disturbance = Math.Max(disturbance, d.Strength * Math.Clamp(1 - Math.Sqrt((x - d.X) * (x - d.X) + (z - d.Z) * (z - d.Z)) / d.Radius, 0, 1));
        return new WorldSample(warmth, mana, cover, water, Math.Sqrt(dx * dx + dz * dz), disturbance);
    }

    public double Light(double days)
    {
        var fromNoon = Math.Abs(days - Math.Floor(days) - 0.5); // 0 at noon, 0.5 at midnight
        return Smooth(Math.Clamp((0.31 - fromNoon) / 0.12, 0, 1));
    }

    public double FloorBelow(Vec3 from) => Math.Min(from.Y, Height(from.X, from.Z));

    public bool IsSolid(Vec3 at) => at.Y < Height(at.X, at.Z);

    /// <summary>Set the ground level of every one-metre column whose centre lies in a rectangle: a pit, a wall or a fill.</summary>
    public void Dig(double x0, double z0, double x1, double z1, double level)
    {
        for (var x = (int)Math.Floor(x0); x < x1; x++)
            for (var z = (int)Math.Floor(z0); z < z1; z++) _edits[(x, z)] = level;
    }

    public double Height(double x, double z) =>
        _edits.Count > 0 && _edits.TryGetValue(((int)Math.Floor(x), (int)Math.Floor(z)), out var level) ? level : Natural(x, z);

    private double Natural(double x, double z) => 26 * Noise(0, x, z, 260) + 5 * Noise(1, x, z, 70);

    /// <summary>Value noise 0..1 with features about <paramref name="scale"/> metres wide.</summary>
    private double Noise(int layer, double x, double z, double scale)
    {
        double gx = Math.Floor(x / scale), gz = Math.Floor(z / scale);
        double fx = Smooth(x / scale - gx), fz = Smooth(z / scale - gz);
        double At(int i, int j) => Dice.Unit(seed, layer, (long)gx + i, (long)gz + j);
        var near = At(0, 0) + (At(1, 0) - At(0, 0)) * fx;
        var far = At(0, 1) + (At(1, 1) - At(0, 1)) * fx;
        return near + (far - near) * fz;
    }

    private static double Smooth(double t) => t * t * (3 - 2 * t);
}
