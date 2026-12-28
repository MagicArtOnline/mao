namespace MAO.Creatures;

/// <summary>
/// The experiment's public face. It advances in fixed steps, holds every creature, and tells the adapter what to show through
/// <see cref="TakeEvents"/>. It never reads a clock and never rolls from a shared random stream.
/// </summary>
public sealed class CreatureWorld
{
    private readonly long _seed;
    private readonly Surroundings _world;
    private readonly Population _population;
    private readonly SortedDictionary<int, PlayerView> _players = [];
    private readonly SortedDictionary<int, Thing> _things = [];
    private readonly Queue<Region> _daysDue = new();
    private List<Creature> _placed = [];
    private List<CreatureEvent> _events = [];
    private double _unspentSeconds;

    public CreatureWorld(long seed, IWorldInput land, int budget = Lab.DefaultBudget)
    {
        if (budget < Lab.CostFull + Lab.CostThink) throw new ArgumentOutOfRangeException(nameof(budget), "smaller than one update");
        _seed = seed;
        Budget = budget;
        _world = new Surroundings(land);
        _population = new Population(seed, _world) { OnDeath = ReleaseThings };
    }

    public int Budget { get; }
    /// <summary>Steps done since the world began.</summary>
    public long Step { get; private set; }
    public double Days => (double)Step / Lab.StepsPerDay;
    /// <summary>Work done by the last step, in the units of <see cref="Lab"/>; never more than <see cref="Budget"/>.</summary>
    public int LastCost { get; private set; }

    public IReadOnlyDictionary<CreatureId, Creature> Creatures => _population.Creatures;
    public IReadOnlyDictionary<RegionId, Region> Regions => _population.Regions;
    public IReadOnlyDictionary<int, Thing> Things => _things;
    public IReadOnlyList<ColdSpot> ColdSpots => _world.Events;
    /// <summary>The creatures that have a place in the world now; these are what a view draws.</summary>
    public IEnumerable<Creature> Placed => _placed;

    /// <summary>For the checks: an individual is lost far from everybody, without events.</summary>
    internal void Forget(CreatureId id) => _population.Remove(Creatures[id]);

    /// <summary>For the checks: handle a step's creatures in the opposite order. The result must be the same.</summary>
    internal bool ReverseUpdates { get; set; }

    // ---- What the adapter tells ----

    /// <summary>Where a player is and how noticeable. Call it for every player before each step.</summary>
    public void SetPlayer(PlayerView player) => _players[player.Id] = player;

    public void RemovePlayer(int id) => _players.Remove(id);

    /// <summary>A player enters the game or is moved far away, before their first picture: the land around is filled at once, also close by.</summary>
    public void Arrive(PlayerView player)
    {
        SetPlayer(player);
        foreach (var (id, _) in RegionsAround(player.Position)) _population.Touch(id, Days);
        Review(arriving: player);
    }

    /// <summary>Remember a region without a player, for tools that look at whole maps.</summary>
    public void Touch(RegionId region) => _population.Touch(region, Days);

    public void StartColdSpot(ColdSpot spot) => _world.Events.Add(spot);

    /// <summary>Put or move a loose thing. A thing inside a creature stays there.</summary>
    public void PutThing(int id, Vec3 position, double size)
    {
        if (_things.TryGetValue(id, out var old) && old.HeldBy is not null) return;
        _things[id] = new Thing(id, position, size);
    }

    /// <summary>Take a loose thing out of the world. False when it is not there or inside a creature.</summary>
    public bool TakeThing(int id) => _things.TryGetValue(id, out var t) && t.HeldBy is null && _things.Remove(id);

    /// <summary>Change a creature's temperature by some degrees, whatever the cause.</summary>
    public void Heat(CreatureId id, double degrees)
    {
        if (Present(id) is not { } c) return;
        c.Temperature += degrees;
        if (c.Id.Species == SpeciesKind.Dimlure && c.Conditions.HasFlag(Conditions.Hot)) Empty(c);
    }

    public void Wet(CreatureId id, double amount)
    {
        if (Present(id) is { } c) c.Wetness = Math.Clamp(c.Wetness + amount, 0, 1);
    }

    /// <summary>Push a creature with a speed in metres per second. A floating one is easier to move; a hard push empties a Dimlure.</summary>
    public void Push(CreatureId id, Vec3 speed)
    {
        if (Present(id) is not { } c) return;
        c.Velocity += speed * ((c.Floating ? 1.5 : 1) / c.Traits.Size);
        if (speed.Y > 0) c.Airborne = true;
        c.Alarm = 1;
        c.AlarmFrom = c.Position - speed.Flat();
        if (c.Id.Species == SpeciesKind.Dimlure && speed.Length > 5) Empty(c);
    }

    /// <summary>A creature died near players. It leaves what it holds, once, and never comes back.</summary>
    public void Kill(CreatureId id)
    {
        if (Present(id) is not { } c) return;
        Tell(new(Step, EventKind.Died, c.Id, c.Position));
        Shed(c);
        _population.Remove(c);
        _placed.Remove(c);
    }

    /// <summary>Everything that happened since the last call, oldest first.</summary>
    public IReadOnlyList<CreatureEvent> TakeEvents()
    {
        var taken = _events;
        _events = [];
        return taken;
    }

    // ---- Time ----

    /// <summary>
    /// Spend real time in fixed steps and return how many ran. <paramref name="beforeStep"/> is where the adapter sets the
    /// players for that step, so a slow frame that runs several steps gives the same result as several fast ones.
    /// </summary>
    public int Advance(double seconds, Action<CreatureWorld>? beforeStep = null)
    {
        _unspentSeconds = Math.Min(_unspentSeconds + Math.Max(0, seconds), Lab.MaxStepsPerAdvance * Lab.StepSeconds);
        var done = 0;
        while (_unspentSeconds >= Lab.StepSeconds - 1e-9)
        {
            _unspentSeconds -= Lab.StepSeconds;
            beforeStep?.Invoke(this);
            RunStep();
            done++;
        }
        return done;
    }

    public void RunStep()
    {
        Step++;
        RunRegionDays();
        LastCost = 0;
        if (_players.Count == 0 && _placed.Count == 0) return;
        TouchNewLand();
        if (Step % Lab.ReviewInterval == 0) Review(arriving: null);
        UpdateCreatures();
    }

    private void RunRegionDays()
    {
        if (Step % Lab.StepsPerDay == 0) _world.Events.RemoveAll(e => e.EndDay < Days - 1);
        if (_daysDue.Count == 0 && Step % Lab.StepsPerDay == 0) QueueRegionDays();
        for (var i = 0; i < Lab.RegionDaysPerStep && _daysDue.Count > 0; i++) _population.RunDay(_daysDue.Dequeue());
    }

    private void QueueRegionDays()
    {
        foreach (var r in Regions.Values) if (r.LastDay < Step / Lab.StepsPerDay) _daysDue.Enqueue(r);
    }

    private void TouchNewLand()
    {
        var left = Lab.NewRegionsPerStep;
        foreach (var p in _players.Values)
            foreach (var (id, _) in RegionsAround(p.Position))
            {
                if (Regions.ContainsKey(id)) continue;
                if (left-- == 0) return;
                _population.Touch(id, Days);
            }
    }

    /// <summary>Known or not, the regions a player's surroundings reach into, nearest first.</summary>
    private IEnumerable<(RegionId Id, double Distance)> RegionsAround(Vec3 at)
    {
        var size = _world.Land.RegionSize;
        var centre = RegionId.At(at.X, at.Z, size);
        var reach = (int)Math.Ceiling(Lab.LeaveDistance / size);
        var around = new List<(RegionId Id, double Distance)>();
        for (var x = -reach; x <= reach; x++)
            for (var z = -reach; z <= reach; z++)
            {
                var id = new RegionId(centre.X + x, centre.Z + z);
                var nearest = new Vec3(Math.Clamp(at.X, id.X * size, (id.X + 1) * size), 0, Math.Clamp(at.Z, id.Z * size, (id.Z + 1) * size));
                var distance = at.FlatDistance(nearest);
                if (distance < Lab.LeaveDistance && _world.Land.HasRegion(id)) around.Add((id, distance));
            }
        return around.OrderBy(r => r.Distance).ThenBy(r => r.Id);
    }

    // ---- Levels of detail ----

    /// <summary>Decide who has a place in the world and who is simulated in full. Only changes the level; the individual stays the same.</summary>
    private void Review(PlayerView? arriving)
    {
        foreach (var id in _players.Values.SelectMany(p => RegionsAround(p.Position)).Select(r => r.Id).Distinct().Order())
            if (Regions.TryGetValue(id, out var region))
                foreach (var c in region.Residents.Values)
                    if (!c.Placed) TryPlace(c, arriving);

        foreach (var c in _placed)
        {
            if (NearestPlayer(c.Position) > Lab.LeaveDistance) Unplace(c);
            else if (c.Stuck >= Lab.StuckToGoHome && NearestPlayer(c.Position) > Lab.SeeDistance) Unplace(c); // nobody sees how it got out
        }

        _placed = [.. Creatures.Values.Where(c => c.Placed)];
        var full = _players.Values.SelectMany(NearestFew).ToHashSet();
        foreach (var c in _placed)
        {
            var detail = full.Contains(c) ? Detail.Full : Detail.Mover;
            if (detail == Detail.Mover) Moves.Break(c, Step, Tell);
            c.Detail = detail;
        }
    }

    private void TryPlace(Creature c, PlayerView? arriving)
    {
        var awake = c.Species.DayActive ? _world.Land.Light(Days) : 1 - _world.Land.Light(Days);
        var spot = awake > 0.5 ? _population.RoamSpot(c, Step) : _population.HomeSpot(c);
        var distance = NearestPlayer(spot);
        // Near a player nothing may appear, except around somebody who has not seen their first picture yet.
        var seen = _players.Values.Any(p => p.Id != arriving?.Id && p.Position.FlatDistance(spot) < Lab.SeeDistance);
        if (distance > Lab.PlaceDistance || seen || (arriving is null && distance < Lab.SeeDistance)) return;

        var here = _world.Sample(spot.X, spot.Z, Days);
        Body.CatchUp(c, (Step - c.LastUpdate) * Lab.StepSeconds, here);
        c.Position = c.SeenAt = c.Goal = _world.OnTop(spot.X, spot.Z);
        c.Velocity = default;
        c.Airborne = c.Floating = c.Climbing = false;
        c.Progress = new Progress();
        c.Detail = Detail.Mover;
        c.LastUpdate = Step - (long)((ulong)c.Id.Key % Lab.MoverInterval); // spreads the movers' turns over the steps
        c.LastThink = 0;
        Tell(new(Step, EventKind.Appeared, c.Id, c.Position));
    }

    private void Unplace(Creature c)
    {
        Moves.Break(c, Step, Tell);
        Tell(new(Step, EventKind.Vanished, c.Id, c.Position));
        c.Detail = Detail.Numbers;
    }

    private IEnumerable<Creature> NearestFew(PlayerView p) =>
        _placed.Select(c => (Creature: c, Distance: c.Position.FlatDistance(p.Position)))
            .Where(x => x.Distance < (x.Creature.Detail == Detail.Full ? Lab.FullLeaveDistance : Lab.FullDistance))
            .OrderBy(x => x.Distance).ThenBy(x => x.Creature.Id).Take(Lab.MaxFullPerPlayer).Select(x => x.Creature);

    private double NearestPlayer(Vec3 at) => _players.Count == 0 ? double.MaxValue : _players.Values.Min(p => p.Position.FlatDistance(at));

    // ---- One step of the creatures ----

    /// <summary>
    /// Update those whose turn it is, the most overdue first, until the budget is spent; the rest wait and are first next time.
    /// A creature that waited lives through the missed time in one longer update.
    /// </summary>
    private void UpdateCreatures()
    {
        var chosen = new List<Creature>();
        foreach (var c in _placed.Where(c => DueAt(c) <= Step).OrderBy(DueAt).ThenBy(c => c.Id))
        {
            var cost = c.Detail == Detail.Mover ? Lab.CostMover : Lab.CostFull + (ThinksNow(c) ? Lab.CostThink : 0);
            if (LastCost + cost > Budget) break;
            LastCost += cost;
            chosen.Add(c);
        }
        if (chosen.Count == 0) return;
        if (ReverseUpdates) chosen.Reverse();

        var told = new List<CreatureEvent>();
        var moment = new Moment(_seed, Step, Days, _world.Land.Light(Days), _world, _population, _players.Values, _things.Values, told.Add);
        foreach (var c in chosen)
        {
            var steps = Math.Min(Step - c.LastUpdate, Lab.MaxCatchUpSteps);
            if (c.Detail == Detail.Mover || ThinksNow(c)) Brain.Think(c, moment);
            Moves.Continue(c, moment);
            var floated = c.Floating;
            Body.Update(c, moment, steps * Lab.StepSeconds);
            if (floated && !c.Floating && c.Carries is { } carried) { c.CarryGone = true; told.Add(new(Step, EventKind.Dropped, c.Id, c.Position, carried)); }
            c.LastUpdate = Step;
        }
        foreach (var c in chosen) c.SeenAt = c.Position;
        foreach (var e in told.OrderBy(e => e.Who)) // stable: one creature's events keep their order
            if (e.Kind != EventKind.Swallowed || Swallow(e)) Tell(e);
    }

    private static long DueAt(Creature c) => c.LastUpdate + (c.Detail == Detail.Full ? 1 : Lab.MoverInterval);

    private bool ThinksNow(Creature c) => Step - c.LastThink >= Lab.ThinkInterval;

    // ---- Things and what a creature carries ----

    private bool Swallow(CreatureEvent e)
    {
        if (_things[e.Thing].HeldBy is not null) return false;
        _things[e.Thing] = _things[e.Thing] with { HeldBy = e.Who };
        var c = Creatures[e.Who];
        c.Swallowed.Add(e.Thing);
        c.Hunger = Math.Max(0, c.Hunger - 0.4);
        return true;
    }

    private void Empty(Creature c)
    {
        foreach (var id in c.Swallowed) Tell(new(Step, EventKind.Dropped, c.Id, c.Position, "coughs it up", "wet pop", Thing: id));
        ReleaseThings(c);
    }

    private void ReleaseThings(Creature c)
    {
        var at = c.Placed ? c.Position : _population.HomeSpot(c) is var home ? _world.OnTop(home.X, home.Z) : default;
        foreach (var id in c.Swallowed) _things[id] = _things[id] with { HeldBy = null, Position = at };
        c.Swallowed.Clear();
    }

    /// <summary>Drop everything: what it swallowed and, if it is still there, what it was born carrying.</summary>
    private void Shed(Creature c)
    {
        Empty(c);
        if (c.Carries is not { } carried) return;
        c.CarryGone = true;
        Tell(new(Step, EventKind.Dropped, c.Id, c.Position, carried));
    }

    private Creature? Present(CreatureId id) => Creatures.TryGetValue(id, out var c) && c.Placed ? c : null;

    private void Tell(CreatureEvent e) => _events.Add(e);

    // ---- Saving ----

    /// <summary>The whole state as text. Players are not part of it; the adapter sets them again.</summary>
    public string Save() => SaveFormat.Write(new SaveData(SaveFormat.Version, _seed, Step, [.. ColdSpots], [.. Regions.Values], [.. Creatures.Values], [.. _things.Values]));

    /// <summary>Continue a saved world over the same land. Throws <see cref="FormatException"/> and builds nothing when the text is not a sound save.</summary>
    public static CreatureWorld Load(string text, IWorldInput land, int budget = Lab.DefaultBudget)
    {
        var data = SaveFormat.Read(text);
        var world = new CreatureWorld(data.Seed, land, budget) { Step = data.Step };
        world._world.Events.AddRange(data.ColdSpots);
        world._population.Restore(data.Regions, data.Creatures);
        foreach (var t in data.Things) world._things.Add(t.Id, t);
        world._placed = [.. world.Creatures.Values.Where(c => c.Placed)];
        world.QueueRegionDays();
        return world;
    }
}
