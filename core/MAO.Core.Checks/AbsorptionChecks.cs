using System.Text.Json.Nodes;
using MAO.Core;

/// <summary>
/// Mana from the world (DESIGN 3.8): every grain has a source, a full store takes nothing, a place fills and training enlarges, and
/// snapshot version 6 continues exactly where it stopped while every older version still loads.
/// </summary>
static class AbsorptionChecks
{
    static readonly Env On = new(true, true);

    static string State(MagicModel m) => SnapshotJson.ToJson(m.Snapshot()).ToJsonString();

    static MagicModel Emptied(SourceProfile source = SourceProfile.Pool)
    {
        var m = new MagicModel(SchedulerProfile.Boundary1, source);
        while (m.Mana > 0) if (!m.TrySpend(1)) m.Advance(m.Beat + 1, On); // a paced source gives so much in a beat
        return m;
    }

    static void Sit(MagicModel m, int ticks, bool breath = false, string place = "open", int reach = 0)
    {
        for (var i = 0; i < ticks; i++) m.Absorb(place, reach, Posture.Focused, breath);
    }

    static int TicksToFill(string place, Posture posture)
    {
        var m = Emptied();
        var n = 0;
        while (m.Mana < Tunables.MaxMana && n < 1_000_000) { m.Absorb(place, 100, posture); n++; if (m.Capacity > Tunables.MaxMana) break; }
        return n;
    }

    static MagicSnapshot With(MagicSnapshot s, AbsorptionSnapshot? a, int? version = null, int? mana = null) =>
        new(version ?? s.Version, mana ?? s.Mana, s.CastCount, s.Targets, s.Beat, s.NextInstanceId, s.Instances ?? Array.Empty<InstanceInfo>(), s.Zones, s.Source, s.Bodies, a);

    public static bool Run()
    {
        var h = new Harness("ABSORPTION");

        // ---- where the mana comes from
        var full = new MagicModel();
        var before = State(full);
        for (var i = 0; i < 1000; i++) full.Absorb("frost", 100, Posture.Moving);
        h.Check(full.Mana == Tunables.MaxMana && State(full) == before && full.Snapshot().Version == MagicModel.Version, "a full store takes nothing, and a model that took nothing keeps snapshot version 1");
        var drained = Emptied();
        h.Check(drained.Mana == 0 && TicksToFill("open", Posture.Moving) == Tunables.MaxMana * Tunables.GrainsPerMana / Tunables.OpenGroundGrains,
            "from an empty store ordinary ground alone brings it back, at exactly its rate");
        var walk = TicksToFill("open", Posture.Moving);
        h.Check(walk > TicksToFill("open", Posture.Resting) && TicksToFill("open", Posture.Resting) > TicksToFill("open", Posture.Focused), "rest recovers faster than moving, concentration faster than rest");
        h.Check(TicksToFill("open", Posture.Resting) > 2 * TicksToFill("roots", Posture.Resting) && TicksToFill("roots", Posture.Resting) > TicksToFill("frost", Posture.Resting), "strong places are much faster than ordinary ground, the shard fastest");
        var near = Emptied(); var far = Emptied(); var outside = Emptied(); var plain = Emptied();
        for (var i = 0; i < 600; i++) { near.Absorb("frost", 100, Posture.Resting); far.Absorb("frost", 40, Posture.Resting); outside.Absorb("frost", -5, Posture.Resting); plain.Absorb("no such place", 100, Posture.Resting); }
        h.Check(near.Mana > far.Mana && far.Mana > outside.Mana && outside.Mana == plain.Mana, "a place fades with its reach down to ordinary ground, and an unknown place is ordinary ground");
        foreach (var (place, reach) in new[] { ("open", 0), ("roots", 60), ("frost", 100) })
        {
            var tick = Emptied();
            tick.Absorb(place, reach, Posture.Resting);
            h.Check(tick.Mana * Tunables.GrainsPerMana + tick.Remainder == MagicModel.Flow(place, reach, Posture.Resting), $"the rate shown for {place} is what a tick brings");
        }

        foreach (var source in new[] { SourceProfile.Pool, SourceProfile.LedgerPaced, SourceProfile.LedgerNarrow })
        {
            // A long mixed day: the account must close to the grain.
            var m = new MagicModel(SchedulerProfile.Boundary1, source);
            var rng = new Random(7);
            var places = new[] { "open", "roots", "frost" };
            long spent = 0; var closed = true; var bounded = true;
            for (var i = 0; i < 20_000; i++)
            {
                m.Absorb(places[rng.Next(3)], rng.Next(-10, 120), (Posture)rng.Next(3), rng.Next(2) == 0);
                if (rng.Next(40) == 0 && m.Mana > 0) { var amount = rng.Next(1, Math.Min(m.Mana, 5) + 1); if (m.TrySpend(amount)) spent += amount; }
                if (rng.Next(200) == 0) foreach (var row in m.Cast(new[] { SpellAction.Push }, "amber", true)) spent += row.ManaCost;
                if (rng.Next(20) == 0) m.Advance(m.Beat + 1, On);
                var taken = m.Snapshot().Absorption?.Taken.Values.Sum() ?? 0;
                if ((Tunables.MaxMana - spent) * Tunables.GrainsPerMana + taken != (long)m.Mana * Tunables.GrainsPerMana + m.Remainder) closed = false;
                if (m.Mana < 0 || m.Mana > m.Capacity) bounded = false;
            }
            h.Check(closed && spent > 100, $"{source}: opening store + taken from places - spent = store, to the grain, after 20000 mixed ticks");
            h.Check(bounded, $"{source}: the store never leaves 0..capacity");
        }
        var refused = Emptied();
        h.Check(refused.Cast(new[] { SpellAction.Heat }, "amber", true)[0].Status == CastStatus.InsufficientMana && refused.Mana == 0 && refused.Remainder == 0, "a refused cast gives nothing back");

        // ---- training
        var rest = new MagicModel();
        for (var i = 0; i < 50_000; i++) rest.Absorb("frost", 100, Posture.Resting);
        h.Check(rest.Capacity == Tunables.MaxMana, "a strong place fills the store but never enlarges it");
        var still = new MagicModel(); var breath = new MagicModel();
        Sit(still, 900); Sit(breath, 900, true);
        h.Check(still.Capacity > Tunables.MaxMana && breath.Capacity >= still.Capacity, "sitting still trains without any rhythm; a steady breath is only a shorter way there");
        h.Check(new MagicModel() is var open && new MagicModel() is var strong && Same(open, strong), "training is the same anywhere: the place does not train");
        h.Check(still.Mana <= still.Capacity && still.Mana >= Tunables.MaxMana, "a larger store starts empty at the top and is filled by absorbing");
        var grower = new MagicModel();
        var costs = new List<int>(); var since = 0;
        for (var i = 0; i < 200_000; i++) { since++; if (grower.Absorb("open", 0, Posture.Focused, true).Grew) { costs.Add(since); since = 0; } }
        h.Check(costs.Count == Tunables.MaxCapacityGain && grower.Capacity == Tunables.MaxMana + Tunables.MaxCapacityGain, "training stops at its cap");
        h.Check(costs.Skip(1).Zip(costs.Skip(2)).All(p => p.Second > p.First), "every further step is dearer than the one before");
        var broken = new MagicModel();
        Sit(broken, Tunables.DeepCalm - 1);
        broken.Absorb("open", 0, Posture.Moving);
        h.Check(broken.Calm == 0 && broken.Capacity == Tunables.MaxMana, "getting up ends the concentration");
        Sit(broken, 800);
        var kept = broken.Snapshot().Absorption!.Progress + broken.Capacity;
        broken.Absorb("open", 0, Posture.Moving);
        h.Check(broken.Snapshot().Absorption!.Progress + broken.Capacity == kept, "getting up never takes training away");

        // ---- snapshot version 6
        foreach (var source in new[] { SourceProfile.Pool, SourceProfile.LedgerPaced })
        {
            var a = Emptied(source);
            a.Spawn(GraphJson.Parse(JsonNode.Parse("""
                {"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1","params":{"id":"amber"}},{"id":"w","kind":"wait@1","params":{"beats":5}},{"id":"h","kind":"heat@1"}],
                 "edges":[{"from":"start.out","to":"w.in"},{"from":"w.out","to":"h.in"},{"from":"f.target","to":"h.target"}]}
                """))!, null, On);
            Sit(a, 777, true, "roots", 63);
            var saved = SnapshotJson.ToJson(a.Snapshot());
            var b = new MagicModel(SchedulerProfile.Boundary1, source);
            h.Check(a.Snapshot().Version == MagicModel.SnapshotVersion6 && b.TryRestore(SnapshotJson.Parse(JsonNode.Parse(saved.ToJsonString()))) && State(b) == State(a),
                $"{source}: capacity, training, calm and the remainder come back exactly");
            for (var i = 0; i < 3000; i++)
            {
                foreach (var m in new[] { a, b }) { m.Absorb("frost", i % 101, i % 700 < 500 ? Posture.Focused : Posture.Moving, i % 3 == 0); if (i % 300 == 0) m.Advance(m.Beat + 1, On); if (i % 90 == 0) m.TrySpend(2); }
            }
            h.Check(State(a) == State(b), $"{source}: a loaded model goes on exactly like the one that was saved");
        }

        var old = new MagicModel();
        old.Cast(new[] { SpellAction.Heat }, "crate", true);
        var v5 = old.Snapshot();
        var loaded = new MagicModel();
        h.Check(v5.Version == MagicModel.SnapshotVersion5 && loaded.TryRestore(v5) && loaded.Capacity == Tunables.MaxMana && State(loaded) == State(old), "a version 5 save opens with an untrained store and is written unchanged");
        Sit(loaded, 10);
        h.Check(loaded.Snapshot().Version == MagicModel.SnapshotVersion6 && loaded.Snapshot().Bodies.ContainsKey("crate") && loaded.TryRestore(v5) && State(loaded) == State(old), "the next change writes version 6 with the bodies kept, and the old save still opens over it");

        // ---- damaged saves
        var good = Emptied();
        Sit(good, 700);
        var s = good.Snapshot();
        var g = s.Absorption!;
        var live = State(good);
        void Refused(string label, MagicSnapshot bad) => h.Check(!good.TryRestore(bad) && State(good) == live, "refused, nothing changed: " + label);
        AbsorptionSnapshot Block(int? remainder = null, int? gain = null, int? progress = null, int? calm = null, Dictionary<string, long>? taken = null) =>
            new(remainder ?? g.Remainder, gain ?? g.CapacityGain, progress ?? g.Progress, calm ?? g.Calm, taken ?? new Dictionary<string, long>(g.Taken));
        Refused("version 6 without its block", With(s, null));
        Refused("version 6 with an empty block", With(s, new AbsorptionSnapshot(0, 0, 0, 0, new Dictionary<string, long>())));
        Refused("the block in version 5", With(s, g, 5));
        Refused("version 7", With(s, g, 7));
        Refused("more mana than the store", With(s, g, null, Tunables.MaxMana + g.CapacityGain + 1));
        Refused("a gain above the cap", With(s, Block(gain: Tunables.MaxCapacityGain + 1, progress: 0)));
        Refused("a negative gain", With(s, Block(gain: -1)));
        Refused("training beyond the next step", With(s, Block(progress: Absorption.TrainingCost(g.CapacityGain))));
        Refused("training left over at the cap", With(s, Block(gain: Tunables.MaxCapacityGain, progress: 1)));
        Refused("a whole mana in the remainder", With(s, Block(remainder: Tunables.GrainsPerMana)));
        Refused("a remainder in a full store", With(s, Block(remainder: 1), null, Tunables.MaxMana + g.CapacityGain));
        Refused("too deep a calm", With(s, Block(calm: Tunables.DeepCalm + 1)));
        Refused("an unknown place", With(s, Block(taken: new() { ["moon"] = 5 })));
        Refused("a negative amount taken", With(s, Block(taken: new() { ["open"] = -5 })));
        Refused("an impossible amount taken", With(s, Block(taken: new() { ["open"] = long.MaxValue })));
        Refused("a remainder that came from nowhere", With(s, Block(remainder: 5, taken: new())));
        return h.Report();
    }

    static bool Same(MagicModel open, MagicModel strong)
    {
        Sit(open, 2000); Sit(strong, 2000, false, "frost", 100);
        return open.Capacity == strong.Capacity && open.Snapshot().Absorption!.Progress == strong.Snapshot().Absorption!.Progress;
    }
}
