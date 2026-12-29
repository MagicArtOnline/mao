using MAO.Creatures;

/// <summary>Repeatability, saving, levels of detail, what players may see, and the work per step, on hilly land with several players.</summary>
static class SimulationChecks
{
    private static readonly long[] Seeds = [1, 2, 3];

    public static void Run(Harness h)
    {
        Repeatable(h);
        SaveAndLoad(h);
        LeaveAndReturn(h);
        LootOnce(h);
        NothingPops(h);
        Budget(h);
    }

    /// <summary>Two players walk in different corners; now and then something heats, wets or pushes the creature nearest to the first.</summary>
    private static void Script(CreatureWorld w)
    {
        w.SetPlayer(Walker(1, w.Step, 200, 200));
        w.SetPlayer(Walker(2, w.Step, 600, 560));
        if (w.Step % 50 != 0) return;
        var at = Walker(1, w.Step, 200, 200).Position;
        if (w.Placed.OrderBy(c => c.Position.FlatDistance(at)).ThenBy(c => c.Id).FirstOrDefault() is not { } c) return;
        w.PutThing((int)(w.Step / 50), c.Position + new Vec3(0.5, 0, 0), 0.3);
        switch (w.Step / 50 % 4)
        {
            case 0: w.Heat(c.Id, 50); break;
            case 1: w.Wet(c.Id, 0.7); break;
            case 2: w.Push(c.Id, new Vec3(3, 2, -4)); break;
            default: w.Heat(c.Id, -40); break;
        }
    }

    /// <summary>A player going back and forth over 160 m at 5 m/s.</summary>
    private static PlayerView Walker(int id, long step, double x, double z, double speed = 5)
    {
        const double length = 160;
        var way = step * Lab.StepSeconds * speed % (2 * length);
        return new PlayerView(id, new Vec3(x + (way < length ? way : 2 * length - way), 15, z), Noise: 0.6);
    }

    private static CreatureWorld Scripted(long seed, bool reverse = false)
    {
        var w = Scene.At(0.4, new FakeWorld(seed), seed);
        w.ReverseUpdates = reverse;
        foreach (var id in reverse ? new[] { 2, 1 } : [1, 2]) w.Arrive(Walker(id, w.Step, id == 1 ? 200 : 600, id == 1 ? 200 : 560));
        w.TakeEvents(); // two arrivals are told in the order they are made
        return w;
    }

    private static void Repeatable(Harness h)
    {
        const int steps = 3000;
        bool same = true, order = true, frames = true;
        var saves = new List<string>();
        foreach (var seed in Seeds)
        {
            var first = Scripted(seed);
            Scene.Run(first, steps, Script);
            var save = first.Save();
            saves.Add(save);

            var second = Scripted(seed);
            Scene.Run(second, steps, Script);
            same &= second.Save() == save;

            var backwards = Scripted(seed, reverse: true);
            Scene.Run(backwards, steps, Script);
            order &= backwards.Save() == save && backwards.TakeEvents().SequenceEqual(first.TakeEvents());

            foreach (var fps in new[] { 144.0, 30.0, 7.0 })
            {
                var played = Scripted(seed);
                var end = played.Step + steps;
                while (played.Step < end) played.Advance(1 / fps, w => { if (w.Step < end) Script(w); });
                // A slow frame may run past the end by a step or two; compare a world that did the same number of plain steps.
                var plain = Scripted(seed);
                Scene.Run(plain, (int)(played.Step - plain.Step), w => { if (w.Step < end) Script(w); });
                frames &= played.Save() == plain.Save();
            }
        }
        h.Check(same, "the same seed and inputs give the same world to the last bit");
        h.Check(saves.Distinct().Count() == Seeds.Length, "different seeds give different worlds");
        h.Check(order, "the order in which creatures are updated or players join does not matter");
        h.Check(frames, "7, 30 or 144 pictures a second give the same world");

        var stalled = Scripted(1);
        h.Check(stalled.Advance(10) == Lab.MaxStepsPerAdvance, "a long stall does not run away");
    }

    private static void SaveAndLoad(Harness h)
    {
        var w = Scripted(1);
        w.StartColdSpot(new ColdSpot(200, 200, 150, 0.3, 1.5, 15, 0.5));
        Scene.Run(w, 1503, Script); // in the middle of moves, falls and climbs
        var text = w.Save();
        var loaded = CreatureWorld.Load(text, new FakeWorld(1));
        h.Check(loaded.Save() == text, "saving a loaded world gives the same text");
        Scene.Run(w, 2000, Script);
        Scene.Run(loaded, 2000, Script);
        h.Check(loaded.Save() == w.Save(), "a loaded world goes on exactly as if it had never stopped");

        bool Refused(string bad)
        {
            try { CreatureWorld.Load(bad, new FakeWorld(1)); return false; }
            catch (FormatException) { return true; }
        }
        var twice = text.Replace("\"Creatures\":[", "\"Creatures\":[" + FirstObject(text, "\"Creatures\":["));
        h.Check(Refused("{}") && Refused("no") && Refused(text.Replace("creature-lab/1", "creature-lab/9")) && Refused(twice),
            "an unknown version, broken text or a doubled individual is refused");
    }

    private static string FirstObject(string text, string after)
    {
        var start = text.IndexOf(after, StringComparison.Ordinal) + after.Length;
        var depth = 0;
        for (var i = start; ; i++)
        {
            depth += text[i] == '{' ? 1 : text[i] == '}' ? -1 : 0;
            if (depth == 0) return text[start..(i + 1)] + ",";
        }
    }

    private static void LeaveAndReturn(Harness h)
    {
        var w = Scene.At(0.45, new FakeWorld(2), 2);
        var near = Scene.Quiet(new Vec3(150, 0, 150));
        var far = Scene.Quiet(new Vec3(650, 0, 650));
        w.Arrive(near);
        Scene.Run(w, 200);
        var one = w.Placed.First(c => c.Position.FlatDistance(near.Position) < 60);
        w.Heat(one.Id, 10);
        var who = w.Creatures.Values.Select(c => (c.Id, c.Traits, c.Carries, c.Home)).ToList();
        var regions = w.Regions.Keys.ToHashSet();

        w.Arrive(far);
        Scene.Run(w, 5);
        var needs = (one.Hunger, one.Fatigue);
        h.Check(one.Detail == Detail.Numbers, "left behind, a creature is only counted");
        Scene.Run(w, 1500);
        h.Check(needs == (one.Hunger, one.Fatigue) && w.Creatures[one.Id] == one, "changing its level changes neither the individual nor its needs");
        w.Arrive(near);
        var again = w.Creatures.Values.Where(c => regions.Contains(c.Home)).Select(c => (c.Id, c.Traits, c.Carries, c.Home)).ToList();
        h.Check(one.Placed && who.SequenceEqual(again), "after leaving and returning the same individuals carry the same things");

        var fresh = new CreatureWorld(2, new FakeWorld(2));
        foreach (var r in regions.Reverse()) fresh.Touch(r);
        h.Check(fresh.Creatures.Values.Select(c => (c.Id, c.Traits, c.Carries)).SequenceEqual(who.Select(x => (x.Id, x.Traits, x.Carries))),
            "who lives in a region does not depend on when or in what order it is entered");
    }

    private static void LootOnce(Harness h)
    {
        var w = Scene.At(0.45, new FakeWorld(3), 3);
        w.Arrive(Scene.Quiet(new Vec3(300, 0, 300)));
        var near = Scene.Quiet(w.Placed.First(c => c.Id.Species == SpeciesKind.Dimlure).Position);
        var far = Scene.Quiet(new Vec3(700, 0, 700));
        var born = new Dictionary<CreatureId, string?>();
        var dropped = new List<CreatureId>();
        var wrong = 0;
        var gone = new HashSet<CreatureId>();
        int things = 0, swallowed = 0, keptOver = 0;
        for (var round = 0; round < 12; round++)
        {
            w.Arrive(near);
            foreach (var c in w.Placed) if (!born.TryAdd(c.Id, c.Traits.Carries) && born[c.Id] != c.Traits.Carries) wrong++;
            foreach (var c in w.Placed.Where(c => c.Id.Species == SpeciesKind.Dimlure)) w.PutThing(things++, c.Position, 0.2);
            // Float some down without harm, kill others, and leave in the middle of it.
            foreach (var c in w.Placed.Where(c => c.Id.Species == SpeciesKind.Swellhop).Take(4)) w.Heat(c.Id, 40);
            Scene.Run(w, 700);
            foreach (var c in w.Placed.Skip(round).Take(3).ToList()) { w.Kill(c.Id); w.Kill(c.Id); gone.Add(c.Id); }
            var events = w.TakeEvents();
            swallowed += events.Count(e => e.Kind == EventKind.Swallowed);
            foreach (var e in events.Where(e => e.Kind == EventKind.Dropped && e.Thing < 0))
            {
                dropped.Add(e.Who);
                if (e.What != born[e.Who]) wrong++;
            }
            keptOver += w.Creatures.Values.Sum(c => c.Swallowed.Count);
            if (round % 2 == 0) w = CreatureWorld.Load(w.Save(), new FakeWorld(3));
            w.Arrive(far);
            Scene.Run(w, Lab.StepsPerDay / 5);
        }
        var held = w.Creatures.Values.Sum(c => c.Swallowed.Count);
        Console.WriteLine($"     {born.Count} met, {dropped.Count} gave up what they carried, {gone.Count} killed, {things} things put down, {swallowed} swallowed, {held} still inside");
        h.Check(dropped.Count > 10 && dropped.Distinct().Count() == dropped.Count && wrong == 0, "nobody gives up a thing twice or a different one, over visits, saves and loads");
        h.Check(gone.All(id => !w.Creatures.ContainsKey(id)), "the dead stay dead");
        h.Check(swallowed > 2 && keptOver > 0 && w.Things.Count == things && held == w.Things.Values.Count(t => t.HeldBy is not null), "swallowed things are neither lost nor doubled");
        h.Check(w.Creatures.Values.Where(c => dropped.Contains(c.Id)).All(c => c.Carries is null) && dropped.Any(id => !gone.Contains(id)), "things can be had without killing");
    }

    private static void NothingPops(Harness h)
    {
        bool apart = true, smooth = true, counted = true;
        var changes = 0;
        var perSpeed = new List<int>();
        var nearest = double.MaxValue;
        foreach (var speed in new[] { 0.0, 5, 12, 40, 400 })
        {
            var w = Scene.At(0.2, new FakeWorld(2), 2);
            PlayerView P(int id, long step) => id == 1 ? Walker(1, step, 120, 300, speed) : Walker(2, step, 480, 620, speed);
            w.Arrive(P(1, w.Step));
            w.Arrive(P(2, w.Step));
            var before = w.Placed.ToDictionary(c => c.Id, c => (At: c.Position, Step: c.LastUpdate));
            var all = w.Creatures.Count;
            Scene.Run(w, 6000, x => { x.SetPlayer(P(1, x.Step)); x.SetPlayer(P(2, x.Step)); }, x =>
            {
                double Closest(Vec3 at) => Math.Min(at.FlatDistance(P(1, x.Step - 1).Position), at.FlatDistance(P(2, x.Step - 1).Position));
                var now = x.Placed.ToDictionary(c => c.Id, c => (At: c.Position, Step: c.LastUpdate));
                foreach (var (id, c) in now)
                {
                    if (before.TryGetValue(id, out var old)) smooth &= Scene.Walked(old.At, c.At, c.Step - old.Step);
                    else { changes++; nearest = Math.Min(nearest, Closest(c.At)); }
                }
                foreach (var (id, c) in before) if (!now.ContainsKey(id)) { changes++; nearest = Math.Min(nearest, Closest(c.At)); }
                before = now;
                counted &= x.Creatures.Count == x.Regions.Values.Sum(r => r.Residents.Count);
            });
            counted &= w.Creatures.Count >= all;
            perSpeed.Add(changes - perSpeed.Sum());
        }
        apart &= nearest >= Lab.SeeDistance - 5; // a step's own walking on top of the rule
        Console.WriteLine($"     {string.Join("/", perSpeed)} appearances and disappearances standing/walking/running/racing/thrown far for 10 minutes each, the nearest {nearest:F0} m from a player");
        h.Check(changes > 50 && apart, "nothing appears or disappears near any of two players, standing, walking, racing or thrown far");
        h.Check(smooth, "a creature somebody could see never jumps");
        h.Check(counted, "the totals per region always add up");
    }

    private static void Budget(Harness h)
    {
        // Four players far apart; then the same with a budget much too small for them.
        (int Cost, long Wait, int Full, double Share) Crowd(int budget)
        {
            var w = Scene.At(0.4, new FakeWorld(3, 16), 3, budget);
            var at = new[] { new Vec3(200, 0, 200), new Vec3(1300, 0, 200), new Vec3(200, 0, 1300), new Vec3(1300, 0, 1300) };
            for (var i = 0; i < at.Length; i++) w.Arrive(Scene.Quiet(at[i], i));
            Scene.Run(w, 100);
            var cost = 0;
            var wait = 0L;
            var share = 1.0;
            Scene.Run(w, 1000, after: x =>
            {
                cost = Math.Max(cost, x.LastCost);
                wait = Math.Max(wait, x.Placed.Max(c => x.Step - c.LastUpdate));
            });
            var waits = at.Select(p => w.Placed.Where(c => c.Position.FlatDistance(p) < 210).Average(c => (double)(w.Step - c.LastUpdate))).ToList();
            share = waits.Min() / waits.Max();
            Console.WriteLine($"     budget {budget}: {w.Placed.Count()} creatures placed, {w.Placed.Count(c => c.Detail == Detail.Full)} in full, most work {cost}, longest wait {wait} steps");
            return (cost, wait, w.Placed.Count(c => c.Detail == Detail.Full), share);
        }
        var normal = Crowd(Lab.DefaultBudget);
        h.Check(normal.Cost <= Lab.DefaultBudget && normal.Wait <= Lab.MoverInterval, "four players far apart fit the budget and nobody waits");
        h.Check(normal.Full > 4, "each has creatures in full detail");
        var starved = Crowd(24);
        h.Check(starved.Cost <= 24, "a budget much too small is still kept");
        h.Check(starved.Wait <= 60 && starved.Share > 0.3, "and then everybody waits a little instead of somebody for ever");
    }
}
