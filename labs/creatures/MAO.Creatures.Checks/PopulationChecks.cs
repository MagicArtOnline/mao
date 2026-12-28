using MAO.Creatures;

/// <summary>Whole maps over many days, with nobody near.</summary>
static class PopulationChecks
{
    private const int Days = 200;
    private static readonly long[] Seeds = [1, 2, 3, 4, 5, 6];

    public static void Run(Harness h)
    {
        bool alive = true, bounded = true, settled = true, back = true, slow = true, steady = true;
        foreach (var seed in Seeds)
        {
            var land = new FakeWorld(seed);
            var world = new CreatureWorld(seed, land);
            Scene.TouchAll(world, land);
            var start = Species.All.Select(s => Scene.Count(world, s.Kind)).ToArray();
            var capacity = Species.All.Select(s => world.Regions.Values.Sum(r => r.Capacity[(int)s.Kind])).ToArray();
            for (var day = 0; day < Days; day++)
            {
                Scene.Run(world, Lab.StepsPerDay);
                foreach (var s in Species.All)
                {
                    var n = Scene.Count(world, s.Kind);
                    alive &= n > 0;
                    bounded &= n <= capacity[(int)s.Kind];
                    steady &= day < 30 || n >= 0.6 * capacity[(int)s.Kind];
                }
                settled &= world.Creatures.Values.All(c => world.Regions[c.Home].Residents.ContainsKey(c.Id));
            }
            // Lose nine of ten, then wait.
            var k = SpeciesKind.Swellhop;
            var before = Scene.Count(world, k);
            foreach (var c in world.Creatures.Values.Where(c => c.Id.Species == k).Where((_, i) => i % 10 != 0).ToList()) world.Forget(c.Id);
            Scene.Run(world, 3 * Lab.StepsPerDay);
            slow &= Scene.Count(world, k) < before / 2;
            Scene.Run(world, 150 * Lab.StepsPerDay);
            back &= Scene.Count(world, k) > 0.6 * before;
            Console.WriteLine($"     seed {seed}: capacity {capacity[0]}/{capacity[1]}, start {start[0]}/{start[1]}, swellhops before loss {before}, 153 days after {Scene.Count(world, k)}");
        }
        h.Check(alive, $"no species dies out in {Days} days on {Seeds.Length} seeds");
        h.Check(bounded, "no species ever exceeds what the land can feed");
        h.Check(steady, "after 30 days both stay above 60 percent of what the land can feed");
        h.Check(settled, "every individual is listed in exactly the region it lives in");
        h.Check(slow, "a hunted species is not back after three days");
        h.Check(back, "a hunted species comes back over world time");

        ColdSpot(h);
        Untouched(h);
    }

    private static void ColdSpot(Harness h)
    {
        var land = new FakeWorld(2);
        var world = new CreatureWorld(2, land);
        Scene.TouchAll(world, land);
        Scene.Run(world, 20 * Lab.StepsPerDay);
        // Warm land with plenty of cover and little mana of its own.
        var centre = new RegionId(3, 3);
        var spot = new ColdSpot((centre.X + 0.5) * land.RegionSize, (centre.Z + 0.5) * land.RegionSize, 260, 21, 41, Drain: 24, ManaGain: 0.7);
        int Near(SpeciesKind k) => world.Creatures.Values.Count(c => c.Id.Species == k && Math.Abs(c.Home.X - centre.X) <= 1 && Math.Abs(c.Home.Z - centre.Z) <= 1);
        var before = (Near(SpeciesKind.Swellhop), Near(SpeciesKind.Dimlure));
        var ids = world.Creatures.Keys.ToHashSet();
        world.StartColdSpot(spot);
        Scene.Run(world, 18 * Lab.StepsPerDay);
        var during = (Near(SpeciesKind.Swellhop), Near(SpeciesKind.Dimlure));
        var moved = world.Creatures.Values.Count(c => ids.Contains(c.Id) && (c.Home.X != c.Id.X || c.Home.Z != c.Id.Z));
        Scene.Run(world, 80 * Lab.StepsPerDay);
        var after = (Near(SpeciesKind.Swellhop), Near(SpeciesKind.Dimlure));
        Console.WriteLine($"     nine regions under the cold spot, swellhop/dimlure: before {before}, during {during}, 60 days after {after}, moved {moved}");
        h.Check(during.Item1 < 0.7 * before.Item1, "the cold spot drives the warmth-loving species out");
        h.Check(during.Item2 >= 2 * before.Item2, "the cold spot gathers the species that lives on mana");
        h.Check(moved > 0, "some individuals moved home and stayed the same individuals");
        h.Check(after.Item1 > during.Item1 && after.Item2 < during.Item2, "after the cold spot both drift back");
        h.Check(world.ColdSpots.Count == 0, "an event that is over is forgotten");
    }

    private static void Untouched(Harness h)
    {
        var world = new CreatureWorld(1, new FakeWorld(1, 64));
        world.Arrive(Scene.Quiet(new Vec3(3000, 0, 3000)));
        var known = world.Regions.Count;
        Scene.Run(world, 2 * Lab.StepsPerDay);
        h.Check(known < 50 && world.Regions.Count == known, "land nobody touches is never simulated");
    }
}
