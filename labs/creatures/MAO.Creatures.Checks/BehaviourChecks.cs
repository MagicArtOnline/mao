using MAO.Creatures;

/// <summary>Senses, wants, moves and body states of single creatures on flat ground.</summary>
static class BehaviourChecks
{
    public static void Run(Harness h)
    {
        SensesHaveLimits(h);
        Swellhops(h);
        Dimlures(h);
        Warnings(h);
        DayAndNight(h);
    }

    private static void SensesHaveLimits(Harness h)
    {
        var (_, land, c) = Scene.Meet(SpeciesKind.Swellhop);
        var world = new Surroundings(land);
        Sense Notice(double away, double noise = 0, double mana = 0, double warmth = 20) =>
            Senses.Notice(c, new PlayerView(1, c.Position + new Vec3(away, 0, 0), noise, warmth, mana), world, Scene.Noon);

        land.Cover = 0;
        h.Check(Notice(15) == Sense.Sight && Notice(40, 1, 1) == Sense.None, "a silent player is seen near and not noticed far away");
        land.Cover = 1;
        h.Check(Notice(15) == Sense.None, "a silent player in cover is not seen at the same distance");
        land.Cover = 0;
        land.Shape(c.Position + new Vec3(4, 0, 0), 1, -1, 5);
        h.Check(Notice(9) == Sense.None, "a wall blocks sight");
        h.Check(Notice(9, noise: 1) == Sense.Hearing && Notice(15, noise: 1) == Sense.None, "hearing passes the wall at half the range");
        h.Check(Notice(5.8, mana: 1) == Sense.Mana, "mana is felt through the wall");

        var (_, dark, d) = Scene.Meet(SpeciesKind.Dimlure);
        dark.Cover = 1;
        var warm = Senses.Notice(d, new PlayerView(1, d.Position + new Vec3(8, 0, 0), 0, 38), new Surroundings(dark), Scene.Midnight);
        var cold = Senses.Notice(d, new PlayerView(1, d.Position + new Vec3(8, 0, 0), 0, 8), new Surroundings(dark), Scene.Midnight);
        h.Check(warm == Sense.Warmth && cold == Sense.None, "a night hunter feels a warm body that it cannot see");
    }

    private static void Swellhops(Harness h)
    {
        var (world, land, c) = Scene.Meet(SpeciesKind.Swellhop);
        void Stay(CreatureWorld w) => w.SetPlayer(Scene.Quiet(new Vec3(c.Position.X + 30, 0, c.Position.Z)));

        // Approach: it swells, then hops away.
        var from = c.Position;
        var player = new PlayerView(1, from + new Vec3(4, 0, 0), Noise: 0.8);
        var swell = 0.0;
        Scene.Run(world, 40, w => w.SetPlayer(player), _ => swell = Math.Max(swell, c.Swell));
        var said = world.TakeEvents().Where(e => e.Who == c.Id).ToList();
        h.Check(said.Any(e => e.Kind == EventKind.WindUp) && said.Any(e => e.Kind == EventKind.Act) && swell > 0.9, "approached, a swellhop swells and then hops");
        h.Check(c.Position.FlatDistance(player.Position) > 7, "it ends up further away");

        // Heat of any origin makes it float; cooling brings it down.
        (world, land, c) = Scene.Meet(SpeciesKind.Swellhop, away: 30);
        world.Heat(c.Id, 60);
        Scene.Run(world, 60, Stay);
        var high = c.Position.Y;
        h.Check(c.Floating && high > 3 && c.Conditions.HasFlag(Conditions.Hot), "heated, it floats");
        world.Push(c.Id, new Vec3(0, 0, 4));
        var z = c.Position.Z;
        Scene.Run(world, 30, Stay);
        h.Check(c.Position.Z - z > 5, "pushed while floating, it drifts far");
        Scene.Run(world, 900, Stay);
        h.Check(!c.Floating && c.Position.Y < 0.5, "it comes down as it cools");

        (world, land, c) = Scene.Meet(SpeciesKind.Swellhop, away: 30);
        land.Warmth = 90;
        Scene.Run(world, 400, Stay);
        h.Check(c.Floating, "hot air alone does the same, so the cause does not matter");

        double HeightAfter(double wet)
        {
            (world, land, c) = Scene.Meet(SpeciesKind.Swellhop, away: 30);
            world.Heat(c.Id, 45);
            world.Wet(c.Id, wet);
            Scene.Run(world, 40, Stay);
            return c.Position.Y;
        }
        h.Check(HeightAfter(wet: 0) > 3 && HeightAfter(wet: 1) < 1.5, "a wet one hardly rises with the same heat");

        // Where the cold cannot be borne it walks off to better ground, long before it freezes.
        var valley = new FakeWorld(2);
        var hills = Scene.At(Scene.Noon, valley, 2);
        hills.Arrive(Scene.Quiet(new Vec3(350, 0, 350)));
        var one = hills.Placed.Where(x => x.Id.Species == SpeciesKind.Swellhop).OrderBy(x => x.Position.FlatDistance(new Vec3(350, 0, 350))).First();
        var spot = new ColdSpot(one.Position.X + 10, one.Position.Z, 60, hills.Days - 1, hills.Days + 1, Drain: 32, ManaGain: 0);
        hills.StartColdSpot(spot);
        var coldest = 99.0;
        Scene.Run(hills, 400, after: _ => coldest = Math.Min(coldest, one.Temperature));
        double WarmthAt(Vec3 at) => valley.Sample(at.X, at.Z, hills.Days).Warmth - spot.Drain * spot.Strength(at.X, at.Z, hills.Days);
        h.Check(WarmthAt(new Vec3(spot.X, 0, spot.Z)) < -3 && WarmthAt(one.Position) > 0 && coldest > 5, "it leaves the middle of a cold spot long before it freezes");

        (world, land, c) = Scene.Meet(SpeciesKind.Swellhop, away: 30);
        world.Heat(c.Id, -60);
        Scene.Run(world, 10, Stay);
        from = c.Position;
        Scene.Run(world, 50, w => w.SetPlayer(player with { Position = from + new Vec3(2, 0, 0) }));
        h.Check(c.Conditions == Conditions.Frozen && c.Position == from && c.Phase == MovePhase.None, "frozen, it neither walks nor hops");
        world.Push(c.Id, new Vec3(5, 0, 0));
        Scene.Run(world, 30, Stay);
        h.Check(c.Position.X - from.X > 3, "frozen, it slides when pushed");
        Scene.Run(world, 1800, Stay);
        h.Check(c.Conditions == Conditions.None && c.Position.FlatDistance(from) > 3, "it thaws and lives on");
    }

    private static void Dimlures(Harness h)
    {
        var (world, _, c) = Scene.Meet(SpeciesKind.Dimlure, away: 25);
        void Stay(CreatureWorld w) => w.SetPlayer(Scene.Quiet(new Vec3(c.Position.X + 25, 0, c.Position.Z)));
        Scene.Run(world, 300, Stay);
        h.Check(c.Want == Want.Lure && c.Light > 0.5, "at night a dimlure sits with its light on");

        world.PutThing(1, c.Position + new Vec3(1, 0, 0), 0.3);
        world.PutThing(2, c.Position + new Vec3(0, 0, 1), 0.9);
        var darkest = 1.0;
        Scene.Run(world, 60, Stay, _ => darkest = Math.Min(darkest, c.Light));
        h.Check(world.Things[1].HeldBy == c.Id && c.Swallowed.SequenceEqual([1]) && world.Things[2].HeldBy is null, "it swallows the small thing and leaves the large one");
        h.Check(darkest < 0.1, "its light sinks before it snaps");
        world.PutThing(1, default, 0.3);
        h.Check(!world.TakeThing(1) && world.Things[1].HeldBy == c.Id, "a swallowed thing cannot be taken or placed a second time");

        world.Push(c.Id, new Vec3(7, 0, 0));
        h.Check(world.Things[1].HeldBy is null && c.Swallowed.Count == 0 && world.TakeThing(1), "a hard push makes it give the thing back, alive");

        Scene.Run(world, 200, Stay);
        world.Heat(c.Id, -60);
        Scene.Run(world, 30, Stay);
        h.Check(c.Light < 0.05 && c.Conditions.HasFlag(Conditions.Frozen), "frozen, its light goes out");
    }

    private static void Warnings(Harness h)
    {
        // Players who crowd both species and never step back, for two minutes each.
        var warned = true;
        var dangers = 0;
        foreach (var kind in new[] { SpeciesKind.Swellhop, SpeciesKind.Dimlure })
        {
            var (world, _, c) = Scene.Meet(kind);
            var announced = new Dictionary<CreatureId, CreatureEvent>();
            Scene.Run(world, 1200, w => w.SetPlayer(new PlayerView(1, c.Position + new Vec3(1, 0, 0), Noise: 0.4)), w =>
            {
                foreach (var e in w.TakeEvents())
                {
                    if (e.Kind == EventKind.WindUp) { announced[e.Who] = e; warned &= e.What != "" && e.Sound != ""; }
                    if (e.Kind is not (EventKind.Act or EventKind.Struck or EventKind.Swallowed)) continue;
                    if (e.Kind == EventKind.Struck) dangers++;
                    var wait = Species.Of(kind).Move.WindUpSteps;
                    warned &= announced.TryGetValue(e.Who, out var a) && e.Step - a.Step >= wait && e.Step - a.Step <= wait + Lab.MaxCatchUpSteps;
                }
            });
        }
        h.Check(dangers >= 2 && warned, "every dangerous move follows its own motion and sound by the full wind-up");

        var (still, _, one) = Scene.Meet(SpeciesKind.Dimlure);
        Scene.Run(still, 300, w => w.SetPlayer(Scene.Quiet(one.Position + new Vec3(25, 0, 0))));
        still.TakeEvents();
        Scene.Run(still, 100, w => w.SetPlayer(Scene.Quiet(one.Position + new Vec3(one.Phase == MovePhase.WindUp ? 4 : 1.2, 0, 0))));
        var events = still.TakeEvents();
        h.Check(events.Any(e => e.Kind == EventKind.Act) && events.All(e => e.Kind != EventKind.Struck), "a player who steps back during the warning is never hit");

        var (cold, _, two) = Scene.Meet(SpeciesKind.Swellhop);
        var frozen = false;
        Scene.Run(cold, 60, w => w.SetPlayer(new PlayerView(1, frozen ? two.Position + new Vec3(20, 0, 0) : two.Position + new Vec3(3, 0, 0), Noise: 0.8)), w =>
        {
            if (!frozen && two.Phase == MovePhase.WindUp) { w.Heat(two.Id, -60); frozen = true; }
        });
        events = [.. cold.TakeEvents().Where(e => e.Who == two.Id)];
        h.Check(frozen && events.Any(e => e.Kind == EventKind.MoveBroken) && events.All(e => e.Kind != EventKind.Act), "freezing it during the wind-up breaks the move");
    }

    private static void DayAndNight(Harness h)
    {
        var land = new FakeWorld(1);
        var world = Scene.At(0, land);
        world.Arrive(Scene.Quiet(new Vec3(384, 0, 384)));
        double Awake(SpeciesKind k)
        {
            var all = world.Placed.Where(c => c.Id.Species == k).ToList();
            return all.Count(c => c.Want != Want.Rest) / (double)all.Count;
        }
        Scene.Run(world, 600);
        var night = (Awake(SpeciesKind.Swellhop), Awake(SpeciesKind.Dimlure));
        Scene.Run(world, Lab.StepsPerDay / 2);
        var day = (Awake(SpeciesKind.Swellhop), Awake(SpeciesKind.Dimlure));
        Console.WriteLine($"     awake, swellhop/dimlure: night {night.Item1:P0}/{night.Item2:P0}, day {day.Item1:P0}/{day.Item2:P0}");
        h.Check(night.Item1 < 0.2 && night.Item2 > 0.8 && day.Item1 > 0.8 && day.Item2 < 0.2, "one species is up by day, the other by night");
    }
}
