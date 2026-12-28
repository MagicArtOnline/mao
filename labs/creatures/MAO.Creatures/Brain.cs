namespace MAO.Creatures;

/// <summary>Everything a creature may look at during one step. Nothing in it changes until every creature is done.</summary>
internal sealed record Moment(long Seed, long Step, double Days, double Light, Surroundings World, Population Population,
    IReadOnlyCollection<PlayerView> Players, IReadOnlyCollection<Thing> Things, Action<CreatureEvent> Tell);

/// <summary>
/// Chooses between a few wants by comparing scores, then sets a goal. The scores read needs, body state and senses only; a
/// spell is never named, so anything that heats, wets or pushes a creature gets the same answer.
/// </summary>
internal static class Brain
{
    private const double KeepCurrentWant = 0.1;
    private const double StartMoveAlarm = 0.45;
    private const double StartMoveDistance = 9;
    private const double RefugeDistance = 14;
    private const double ComfortProbe = 14;
    public const int StomachPlaces = 2;
    public const double LargestSwallow = 0.45;

    public static void Think(Creature c, Moment m)
    {
        c.LastThink = m.Step;
        if (c.Conditions.HasFlag(Conditions.Frozen)) return;
        if (c.Detail == Detail.Full) Listen(c, m);

        var here = m.World.Sample(c.Position.X, c.Position.Z, m.Days);
        var best = double.MinValue;
        var chosen = c.Want;
        foreach (var want in c.Species.Wants)
        {
            var score = Score(want, c, here, m.Light) + (want == c.Want ? KeepCurrentWant : 0);
            if (score > best) { best = score; chosen = want; }
        }
        c.Want = chosen;
        c.Goal = GoalOf(chosen, c, m);
        if (c.Detail == Detail.Full && c.Phase == MovePhase.None && WantsMove(c, m)) Moves.Begin(c, m);
    }

    private static double Score(Want want, Creature c, in WorldSample here, double light)
    {
        var awake = c.Species.DayActive ? light : 1 - light;
        return want switch
        {
            Want.Rest => 0.7 * (1 - awake) + 0.5 * c.Fatigue,
            Want.Feed => awake * (0.2 + c.Hunger),
            Want.Roam => 0.45 * awake,
            Want.Avoid => c.Alarm * (1.6 - 0.8 * c.Traits.Boldness),
            Want.Comfort => 1.5 * (1 - c.Species.Warmth.Score(here.Warmth)) * (1 - here.Mana * (c.Species.DayActive ? 0 : 0.5)),
            Want.Lure => awake * (0.4 + 0.6 * c.Hunger),
            _ => 0
        };
    }

    private static Vec3 GoalOf(Want want, Creature c, Moment m) => want switch
    {
        Want.Rest => m.Population.HomeSpot(c),
        Want.Avoid => c.Position + AwayFrom(c, c.AlarmFrom) * RefugeDistance,
        Want.Comfort => BestNearby(c, m),
        Want.Lure => m.Population.HomeSpot(c),
        _ => m.Population.RoamSpot(c, m.Step)
    };

    /// <summary>Straight away from a point; when standing exactly on it, the way it faces.</summary>
    public static Vec3 AwayFrom(Creature c, Vec3 from)
    {
        var away = (c.Position - from).FlatDirection();
        return away == default ? c.Facing : away;
    }

    /// <summary>Update the alarm from the players it can notice. A quiet player may come much nearer than a loud one.</summary>
    private static void Listen(Creature c, Moment m)
    {
        var range = Math.Max(c.Species.SightRange, c.Species.HearingRange);
        foreach (var p in m.Players)
        {
            if (Senses.Notice(c, p, m.World, m.Days) == Sense.None) continue;
            var near = Math.Max(0, 1 - c.Position.FlatDistance(p.Position) / range);
            var alarm = Math.Min(1, near * c.Species.Fear * (0.45 + 0.9 * p.Noise));
            if (alarm > c.Alarm) { c.Alarm = alarm; c.AlarmFrom = p.Position; }
        }
    }

    private static bool WantsMove(Creature c, Moment m)
    {
        if (c.Airborne || c.Floating) return false;
        if (c.Id.Species == SpeciesKind.Swellhop)
            return c.Want == Want.Avoid && c.Alarm > StartMoveAlarm && c.Position.FlatDistance(c.AlarmFrom) < StartMoveDistance;
        return c.Want == Want.Lure && c.Light > 0.3
            && (ThingInReach(c, m.Things) is not null || Moves.PlayersInReach(c, m).Any());
    }

    public static Thing? ThingInReach(Creature c, IEnumerable<Thing> things) =>
        c.Swallowed.Count >= StomachPlaces ? null
        : things.Where(t => t.HeldBy is null && t.Size <= LargestSwallow && (t.Position - c.Position).Length < c.Species.Move.Reach)
                .OrderBy(t => (t.Position - c.Position).Length).ThenBy(t => t.Id).FirstOrDefault();

    /// <summary>The best of eight places around it by warmth (and mana, for a creature that lives on it).</summary>
    private static Vec3 BestNearby(Creature c, Moment m)
    {
        var best = c.Position;
        var bestScore = double.MinValue;
        for (var i = 0; i < 9; i++)
        {
            var at = c.Position + new Vec3(i % 3 - 1, 0, i / 3 - 1) * ComfortProbe;
            var s = m.World.Sample(at.X, at.Z, m.Days);
            var band = c.Species.Warmth;
            var score = -Math.Max(0, Math.Max(band.Low - s.Warmth, s.Warmth - band.High)) + (c.Species.DayActive ? 0 : 4 * s.Mana);
            if (score > bestScore) { bestScore = score; best = at; }
        }
        return best;
    }
}

/// <summary>
/// The one dangerous move of each species. It can only happen after its wind-up, which is told as a motion and a sound, and the
/// targets are looked up when it lands, so somebody who read the warning and stepped away is not hit.
/// </summary>
internal static class Moves
{
    private const double HopSpeed = 6;
    private const double HopLift = 4.5;

    public static IEnumerable<PlayerView> PlayersInReach(Creature c, Moment m) =>
        m.Players.Where(p => (p.Position - c.Position).Length < c.Species.Move.Reach);

    public static void Begin(Creature c, Moment m)
    {
        var move = c.Species.Move;
        c.Phase = MovePhase.WindUp;
        c.PhaseEnds = m.Step + move.WindUpSteps;
        m.Tell(new(m.Step, EventKind.WindUp, c.Id, c.Position, move.Motion, move.Sound));
    }

    /// <summary>End a wind-up without the act: frozen, lifted, thrown, or no longer watched.</summary>
    public static void Break(Creature c, long step, Action<CreatureEvent> tell)
    {
        if (c.Phase == MovePhase.WindUp) tell(new(step, EventKind.MoveBroken, c.Id, c.Position, c.Species.Move.Name));
        c.Phase = MovePhase.None;
    }

    public static void Continue(Creature c, Moment m)
    {
        if (c.Phase == MovePhase.None) return;
        if (c.Conditions.HasFlag(Conditions.Frozen) || c.Floating || (c.Phase == MovePhase.WindUp && c.Airborne)) { Break(c, m.Step, m.Tell); return; }
        if (m.Step < c.PhaseEnds) return;
        if (c.Phase == MovePhase.Recover)
        {
            if (!c.Airborne) c.Phase = MovePhase.None;
            return;
        }

        c.Phase = MovePhase.Recover;
        c.PhaseEnds = m.Step + c.Species.Move.RecoverSteps;
        m.Tell(new(m.Step, EventKind.Act, c.Id, c.Position, c.Species.Move.Name, "thump"));
        foreach (var p in PlayersInReach(c, m)) m.Tell(new(m.Step, EventKind.Struck, c.Id, p.Position, c.Species.Move.Name, Player: p.Id));
        if (c.Id.Species == SpeciesKind.Swellhop)
        {
            // Wet skin does not stretch, so a wet one hops less far.
            var power = c.Traits.Speed * (1 - 0.5 * c.Wetness);
            c.Facing = Brain.AwayFrom(c, c.AlarmFrom);
            c.Velocity = (c.Facing * HopSpeed).Up(HopLift) * power;
            c.Airborne = true;
        }
        else if (Brain.ThingInReach(c, m.Things) is { } thing)
        {
            // Two mouths may close on one thing in the same step; the simulation decides who has it.
            m.Tell(new(m.Step, EventKind.Swallowed, c.Id, thing.Position, Thing: thing.Id));
        }
    }
}
