using System.Text.Json.Serialization;

namespace MAO.Creatures;

/// <summary>What is remembered about one region that somebody has touched. An untouched region has no state and costs nothing.</summary>
public sealed class Region
{
    [JsonInclude] public RegionId Id { get; internal set; }
    [JsonInclude] public long LastDay { get; internal set; }
    /// <summary>Per species: how many the region can feed.</summary>
    [JsonInclude] public int[] Capacity { get; internal set; } = [];
    /// <summary>Per species: the places where its groups sleep.</summary>
    [JsonInclude] public Vec3[][] Homes { get; internal set; } = [];
    /// <summary>Per species and birth place: the generation born there last, or -1.</summary>
    [JsonInclude] public int[][] Generations { get; internal set; } = [];

    /// <summary>Who lives here now, in id order. Rebuilt after loading.</summary>
    [JsonIgnore] internal SortedDictionary<CreatureId, Creature> Residents { get; } = [];

    public int Count(SpeciesKind kind) => Residents.Keys.Count(id => id.Species == kind);
}

/// <summary>
/// Who lives where, in whole individuals. Regions change once per world day by birth, death and moving to a neighbour.
/// Every chance is a function of seed, individual or region, and day.
/// </summary>
internal sealed class Population(long seed, Surroundings world)
{
    private const int BirthPlacesPerHead = 3;
    private readonly SortedDictionary<RegionId, Region> _regions = [];
    private readonly SortedDictionary<CreatureId, Creature> _creatures = [];

    public IReadOnlyDictionary<RegionId, Region> Regions => _regions;
    public IReadOnlyDictionary<CreatureId, Creature> Creatures => _creatures;

    /// <summary>Called with each individual that dies away from everybody, before it is forgotten.</summary>
    public Action<Creature>? OnDeath { get; set; }

    /// <summary>Start to remember a region, filled to what its land can feed. Does nothing when it is known already.</summary>
    public void Touch(RegionId id, double days)
    {
        if (_regions.ContainsKey(id) || !world.Land.HasRegion(id)) return;
        var region = new Region { Id = id, LastDay = (long)Math.Floor(days) };
        region.Homes = [.. Species.All.Select(s => ChooseHomes(id, s))];
        region.Generations = [.. Species.All.Select(s => Enumerable.Repeat(-1, s.MaxPerRegion * BirthPlacesPerHead).ToArray())];
        region.Capacity = [.. Species.All.Select(s => CapacityOf(id, s, region.LastDay))];
        _regions.Add(id, region);
        foreach (var s in Species.All)
            for (var i = 0; i < region.Capacity[(int)s.Kind]; i++) Birth(region, s);
    }

    /// <summary>Average suitability of a region at the hour the species is awake.</summary>
    public double SuitabilityOf(RegionId id, Species species, long day)
    {
        const int side = 4;
        var size = world.Land.RegionSize;
        var sum = 0.0;
        for (var i = 0; i < side * side; i++)
            sum += species.Suitability(world.Sample((id.X + (i % side + 0.5) / side) * size, (id.Z + (i / side + 0.5) / side) * size, WakingHour(species, day)));
        return sum / (side * side);
    }

    /// <summary>One world day for one region: deaths, then moving out, then births.</summary>
    public void RunDay(Region region)
    {
        var day = ++region.LastDay;
        foreach (var species in Species.All)
        {
            var k = (int)species.Kind;
            region.Capacity[k] = CapacityOf(region.Id, species, day);
            foreach (var c in Residents(region, species))
            {
                var excess = region.Count(species.Kind) > region.Capacity[k];
                if (!c.Placed && Roll(Dice.About.Death, c.Id.Key, day) < (excess ? Lab.StarvePerDay : Lab.DeathPerDay)) Remove(c);
            }
            MoveOut(region, species, day);
            var count = region.Count(species.Kind);
            var room = region.Capacity[k] - count;
            if (room <= 0) continue;
            var chance = count == 0 ? Lab.NewcomerPerDay : Lab.BirthPerDay * count * room / region.Capacity[k];
            if (RollFor(Dice.About.Birth, region, species, day) < chance) Birth(region, species);
        }
    }

    /// <summary>Forget an individual for ever. Its birth place may later hold a new one, with a new id.</summary>
    public void Remove(Creature c)
    {
        OnDeath?.Invoke(c);
        _regions[c.Home].Residents.Remove(c.Id);
        _creatures.Remove(c.Id);
    }

    /// <summary>Put saved regions and creatures back.</summary>
    public void Restore(IEnumerable<Region> regions, IEnumerable<Creature> creatures)
    {
        foreach (var r in regions) _regions.Add(r.Id, r);
        foreach (var c in creatures)
        {
            c.Traits = Traits.Of(seed, c.Id);
            c.SeenAt = c.Position;
            _creatures.Add(c.Id, c);
            _regions[c.Home].Residents.Add(c.Id, c);
        }
    }

    public Vec3 HomeSpot(Creature c)
    {
        var home = _regions[c.Home].Homes[(int)c.Id.Species][c.Group];
        return home + Dice.Disc(seed, c.Id.Key, (long)Dice.About.Spot) * Lab.HomeRadius;
    }

    /// <summary>
    /// Where a creature goes when it is awake. A day creature follows its group, which picks a new place every two hours of
    /// world time; a night creature sits at a place of its own, another one each night.
    /// </summary>
    public Vec3 AwakeSpot(Creature c, long step)
    {
        var home = _regions[c.Home].Homes[(int)c.Id.Species][c.Group];
        if (!c.Species.DayActive)
            return home + Dice.Disc(seed, c.Id.Key ^ (long)Dice.About.Roam, (step + Lab.StepsPerDay / 2) / Lab.StepsPerDay) * Lab.RoamRadius;
        var group = (long)Dice.Hash(c.Home.X, c.Home.Z, (long)c.Id.Species, c.Group, (long)Dice.About.Roam);
        return home + Dice.Disc(seed, group, step / (Lab.StepsPerDay / 12)) * Lab.RoamRadius
                    + Dice.Disc(seed, c.Id.Key, (long)Dice.About.Spot) * Lab.HomeRadius;
    }

    private static double WakingHour(Species s, long day) => day + (s.DayActive ? 0.5 : 0.0);

    private int CapacityOf(RegionId id, Species s, long day) => (int)Math.Round(SuitabilityOf(id, s, day) * s.MaxPerRegion);

    private double Roll(Dice.About about, long key, long day) => Dice.Unit(seed, (long)about, key, day);

    private double RollFor(Dice.About about, Region r, Species s, long day) => Dice.Unit(seed, (long)about, r.Id.X, r.Id.Z, (long)s.Kind, day);

    private static List<Creature> Residents(Region r, Species s) => [.. r.Residents.Values.Where(c => c.Id.Species == s.Kind)];

    /// <summary>The best of a few candidate points; at least the first one, so every region has homes.</summary>
    private Vec3[] ChooseHomes(RegionId id, Species s)
    {
        var size = world.Land.RegionSize;
        var candidates = new List<(double Score, Vec3 At)>();
        for (var i = 0; i < 4 * Lab.HomesPerRegion; i++)
        {
            double Along(int axis) => 0.1 + 0.8 * Dice.Unit(seed, (long)Dice.About.Home, id.X, id.Z, (long)s.Kind, i, axis);
            var at = new Vec3((id.X + Along(0)) * size, 0, (id.Z + Along(1)) * size);
            candidates.Add((s.Suitability(world.Land.Sample(at.X, at.Z, WakingHour(s, 0))), at));
        }
        return [.. candidates.OrderByDescending(c => c.Score).Take(Lab.HomesPerRegion).Select(c => c.At)];
    }

    private void Birth(Region region, Species species)
    {
        var generations = region.Generations[(int)species.Kind];
        for (var i = 0; i < generations.Length; i++)
        {
            // A place is taken while the one born there lives, wherever it lives now.
            if (generations[i] >= 0 && _creatures.ContainsKey(new CreatureId(species.Kind, region.Id.X, region.Id.Z, i, generations[i]))) continue;
            var id = new CreatureId(species.Kind, region.Id.X, region.Id.Z, i, ++generations[i]);
            var c = new Creature
            {
                Id = id, Home = region.Id, Group = i % Lab.HomesPerRegion, Traits = Traits.Of(seed, id),
                Hunger = Lab.RestingNeed, Fatigue = Lab.RestingNeed, Want = Want.Rest
            };
            _creatures.Add(id, c);
            region.Residents.Add(id, c);
            return;
        }
    }

    /// <summary>
    /// A crowded region sends up to a group's worth of creatures to the neighbour with most room; a settled one now and then
    /// sends a single wanderer to an emptier neighbour, which is how emptied land fills again.
    /// </summary>
    private void MoveOut(Region region, Species species, long day)
    {
        var k = (int)species.Kind;
        var count = region.Count(species.Kind);
        var excess = count - region.Capacity[k];
        var wander = excess <= 0 && count > 1 && RollFor(Dice.About.Wander, region, species, day) < Lab.WanderPerDay;
        if (excess <= 0 && !wander) return;

        Region? target = null;
        var most = 0;
        for (var i = 0; i < 9; i++)
        {
            if (!_regions.TryGetValue(new RegionId(region.Id.X + i % 3 - 1, region.Id.Z + i / 3 - 1), out var next) || next == region) continue;
            var room = next.Capacity[k] - next.Count(species.Kind);
            if (room > most) { most = room; target = next; }
        }
        if (target is null || (wander && most <= -excess)) return;

        foreach (var c in Residents(region, species).OrderBy(c => c.Group).Take(wander ? 1 : Math.Min(Math.Min(excess, most), Lab.MaxMovesPerDay)))
        {
            region.Residents.Remove(c.Id);
            target.Residents.Add(c.Id, c);
            c.Home = target.Id;
        }
    }
}
