using MAO.Creatures;

/// <summary>Small builders and measurements shared by the checks.</summary>
static class Scene
{
    public const double Noon = 0.5, Midnight = 1.0;

    /// <summary>A world that nobody has entered, moved on to a time of day.</summary>
    public static CreatureWorld At(double days, IWorldInput land, long seed = 1, int budget = Lab.DefaultBudget)
    {
        var world = new CreatureWorld(seed, land, budget);
        Run(world, (int)(days * Lab.StepsPerDay));
        return world;
    }

    public static void Run(CreatureWorld world, int steps, Action<CreatureWorld>? before = null, Action<CreatureWorld>? after = null)
    {
        for (var i = 0; i < steps; i++) { before?.Invoke(world); world.RunStep(); after?.Invoke(world); }
    }

    public static void TouchAll(CreatureWorld world, FakeWorld land)
    {
        for (var x = 0; x < land.RegionsPerSide; x++)
            for (var z = 0; z < land.RegionsPerSide; z++) world.Touch(new RegionId(x, z));
    }

    /// <summary>
    /// A flat, mild, open place with one species next to a silent player, so a check controls everything that happens there.
    /// The player stands <paramref name="away"/> metres from the returned creature.
    /// </summary>
    public static (CreatureWorld World, FlatLand Land, Creature One) Meet(SpeciesKind kind, double away = 20, double days = -1, int budget = Lab.DefaultBudget)
    {
        var land = new FlatLand(kind);
        var world = At(days >= 0 ? days : kind == SpeciesKind.Swellhop ? Noon : Midnight, land, budget: budget);
        world.Arrive(Quiet(new Vec3(48, 0, 48)));
        var one = world.Placed.Where(c => c.Id.Species == kind).OrderBy(c => c.Position.FlatDistance(new Vec3(48, 0, 48))).First();
        world.SetPlayer(Quiet(one.Position + new Vec3(away, 0, 0)));
        Run(world, 5);
        world.TakeEvents();
        return (world, land, one);
    }

    /// <summary>Whether a creature got from one place to another with a speed a body can have (metres per second).</summary>
    public static bool Walked(Vec3 from, Vec3 to, long steps, double fastest = 8) =>
        (to - from).Length <= 0.6 + fastest * steps * Lab.StepSeconds;

    public static PlayerView Quiet(Vec3 at, int id = 1) => new(id, at, Noise: 0, Warmth: 15);

    public static int Count(CreatureWorld w, SpeciesKind kind) => w.Creatures.Keys.Count(id => id.Species == kind);
}

/// <summary>Flat ground that suits one species everywhere, with pits, walls and warm places on demand. The two regions a side keep it small.</summary>
sealed class FlatLand(SpeciesKind kind) : IWorldInput
{
    private readonly Dictionary<(int X, int Z), double> _edits = [];
    public double Warmth { get; set; } = kind == SpeciesKind.Swellhop ? 20 : 8;
    public double Water { get; set; } = 0.2;
    public double Cover { get; set; } = 0.5;

    public double RegionSize => 96;
    public bool HasRegion(RegionId r) => r.X is >= -1 and <= 1 && r.Z is >= -1 and <= 1;
    public WorldSample Sample(double x, double z, double days) => new(Warmth, 0.7, Cover, Water, 0, 0);
    public double Light(double days) => Math.Abs(days - Math.Floor(days) - 0.5) < 0.25 ? 1 : 0;
    public double FloorBelow(Vec3 from) => Math.Min(from.Y, Level(from));
    public bool IsSolid(Vec3 at) => at.Y < Level(at);

    /// <summary>Set the ground level of the square ring or block around a point: outer and inner half-width in whole metres.</summary>
    public void Shape(Vec3 centre, int outer, int inner, double level)
    {
        int cx = (int)Math.Floor(centre.X), cz = (int)Math.Floor(centre.Z);
        for (var x = -outer; x <= outer; x++)
            for (var z = -outer; z <= outer; z++)
                if (Math.Max(Math.Abs(x), Math.Abs(z)) > inner) _edits[(cx + x, cz + z)] = level;
    }

    private double Level(Vec3 at) => _edits.TryGetValue(((int)Math.Floor(at.X), (int)Math.Floor(at.Z)), out var l) ? l : 0;
}
